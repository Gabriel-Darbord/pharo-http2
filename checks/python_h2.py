#!/usr/bin/env -S uv run --script
# /// script
# requires-python = ">=3.10"
# dependencies = ["h2==4.4.1"]
# ///
"""The other side of an exchange, written with Python's h2.

    python_h2.py server CERTIFICATE KEY
    python_h2.py client PLAIN_PORT TLS_PORT COUNT [SEED]

The server answers what H2CheckServer answers on /echo: the same body, headers and
trailers. On /limits?stream=10&connection=70000 it takes the windows for the next
connections. It says on which ports of this machine it listens, and runs until it is
stopped. Each connection has frames and a header table of random sizes.

The client sends COUNT random requests to an H2CheckServer and compares what comes
back. Some are cancelled, and some ask the server to give up. It ends with an error
when anything differs.
"""

import asyncio
import math
import random
import ssl
import sys
import urllib.parse

import h2.config
import h2.connection
import h2.errors
import h2.events
import h2.exceptions
import h2.settings
import h2.stream
import h2.windows

HOST = "127.0.0.1"
MAXIMUM_SIZE = 10_000_000
NOISE = random.Random(1).randbytes(1_048_583) * 11
VISIBLE = [chr(code) for code in range(33, 127)]


class WindowManager(h2.windows.WindowManager):
    """A new INITIAL_WINDOW_SIZE can make a window negative. h2 then ends the connection even for
    an empty DATA frame, which can always end a stream (RFC 9113, 6.9.1)."""

    def window_consumed(self, size):
        if size > 0:
            super().window_consumed(size)


h2.connection.WindowManager = h2.stream.WindowManager = WindowManager


def log_uniform(rng, smallest, largest):
    """As often between 1 and 2 as between 1000 and 2000."""
    return round(math.exp(rng.uniform(math.log(smallest), math.log(largest))))


class Stream:
    def __init__(self, identifier):
        self.identifier = identifier
        self.headers = []
        self.trailers = []
        self.body = bytearray()
        self.out = bytearray()
        self.out_ended = False
        self.out_trailers = []
        self.abort_after = None
        self.has_trailers = False
        self.sent = 0
        self.reset_code = None
        self.over = asyncio.Event()


class Peer:
    """One connection. A task reads, and another one writes."""

    next_windows = 65536, 1_048_576

    def __init__(self, reader, writer, rng, client_side, window, connection_window):
        self.reader, self.writer, self.rng = reader, writer, rng
        self.client_side = client_side
        self.h2 = h2.connection.H2Connection(
            h2.config.H2Configuration(client_side=client_side, header_encoding="utf-8")
        )
        self.window, self.connection_window = window, connection_window
        self.streams = {}
        self.wake = asyncio.Event()
        self.has_changed_settings = False
        self.is_over = False

    async def run(self):
        self.h2.initiate_connection()
        self.h2.increment_flow_control_window(self.connection_window - 65535)
        writing = asyncio.create_task(self.write())
        try:
            while data := await self.reader.read(65536):
                for event in self.h2.receive_data(data):
                    try:
                        self.handle(event)
                    except (h2.exceptions.StreamClosedError, h2.exceptions.StreamIDTooLowError):
                        pass  # A later frame of the same data has closed it, so h2 cannot answer.
                self.wake.set()
        except (ConnectionError, ssl.SSLError):
            pass
        finally:
            self.is_over = True
            for stream in self.streams.values():
                stream.over.set()
            self.wake.set()
            await writing
            self.writer.close()

    def change_settings(self):
        """Once the first SETTINGS frame is acknowledged. When there are two on their way, h2 takes
        the first acknowledgment for both, and then refuses what the other side may still send."""
        if self.has_changed_settings:
            return
        self.has_changed_settings = True
        settings = h2.settings.SettingCodes
        self.h2.update_settings(
            {
                settings.INITIAL_WINDOW_SIZE: self.window,
                settings.MAX_FRAME_SIZE: log_uniform(self.rng, 16384, 2**24 - 1),
                settings.HEADER_TABLE_SIZE: self.rng.choice([0, 100, 4096, 65536]),
            }
        )

    def handle(self, event):
        match event:
            case h2.events.SettingsAcknowledged():
                self.change_settings()
            case h2.events.RequestReceived() | h2.events.ResponseReceived():
                stream = self.streams.setdefault(event.stream_id, Stream(event.stream_id))
                stream.headers = event.headers
                if not self.client_side:
                    self.begin_echo(stream)
            case h2.events.DataReceived():
                if stream := self.streams.get(event.stream_id):
                    (stream.body if self.client_side else stream.out).extend(event.data)
                self.give_credit(event)
            case h2.events.TrailersReceived():
                if stream := self.streams.get(event.stream_id):
                    stream.trailers = event.headers
            case h2.events.StreamEnded():
                if stream := self.streams.get(event.stream_id):
                    if self.client_side:
                        stream.over.set()
                    else:
                        stream.out_ended = True
                        stream.out_trailers = stream.trailers
            case h2.events.StreamReset():
                if stream := self.streams.pop(event.stream_id, None):
                    stream.reset_code = event.error_code
                    stream.over.set()

    def give_credit(self, event):
        """acknowledge_received_data() keeps small amounts back until more data comes. None comes
        when the sender has already used more than the window that the settings then gave it."""
        if count := event.flow_controlled_length:
            self.h2.increment_flow_control_window(count)
            try:
                self.h2.increment_flow_control_window(count, event.stream_id)
            except (h2.exceptions.StreamClosedError, KeyError):
                pass  # h2 has already forgotten the stream.

    def begin_echo(self, stream):
        path = dict(stream.headers)[":path"]
        if path.startswith("/limits?"):
            query = urllib.parse.parse_qs(urllib.parse.urlsplit(path).query)
            Peer.next_windows = int(query["stream"][0]), int(query["connection"][0])
        for name, value in stream.headers:
            if name == "x-abort-after":
                stream.abort_after = int(value)
            if name == "trailer":
                stream.has_trailers = True
        self.h2.send_headers(
            stream.identifier,
            [(":status", "200")] + [each for each in stream.headers if each[0].startswith("x-")],
        )

    async def write(self):
        while True:
            self.wake.clear()
            try:
                moved = self.write_some()
            except h2.exceptions.ProtocolError:
                if self.h2.state_machine.state != h2.connection.ConnectionState.CLOSED:
                    raise
                self.is_over, moved = True, False  # The GOAWAY still has to go.
            if data := self.h2.data_to_send():
                self.writer.write(data)
            try:
                await self.writer.drain()
            except (ConnectionError, ssl.SSLError):
                return
            if self.is_over:
                return
            if not moved:
                await self.wake.wait()

    def write_some(self):
        """One frame of each stream that has something to say and room for it."""
        moved = False
        for stream in list(self.streams.values()):
            try:
                moved |= self.write_frame(stream)
            except h2.exceptions.StreamClosedError:
                self.streams.pop(stream.identifier, None)
        return moved

    def must_abort(self, stream):
        """h2 ends the connection when trailers come for a stream that it has just reset. So the
        announced ones must be here first."""
        if stream.abort_after is None or stream.has_trailers and not stream.out_ended:
            return False
        return stream.sent >= stream.abort_after or stream.out_ended and not stream.out

    def write_frame(self, stream):
        if self.must_abort(stream):
            self.h2.reset_stream(stream.identifier, h2.errors.ErrorCodes.INTERNAL_ERROR)
            del self.streams[stream.identifier]
            return True
        if not stream.out:
            if not stream.out_ended:
                return False
            stream.out_ended = False
            if stream.out_trailers:
                self.h2.send_headers(stream.identifier, stream.out_trailers, end_stream=True)
            else:
                self.h2.end_stream(stream.identifier)
            if not self.client_side:
                del self.streams[stream.identifier]
            return True
        room = min(
            self.h2.local_flow_control_window(stream.identifier),
            self.h2.max_outbound_frame_size,
            65536,
        )
        padding = self.rng.randrange(256) if self.rng.random() < 0.1 and room > 1000 else None
        count = min(len(stream.out), room - (0 if padding is None else padding + 1))
        if count <= 0:
            return False
        self.h2.send_data(stream.identifier, bytes(stream.out[:count]), pad_length=padding)
        del stream.out[:count]
        stream.sent += count
        return True


# --- The server


async def serve(certificate, key):
    seeds = random.Random(1)

    async def connected(reader, writer):
        try:
            await Peer(reader, writer, random.Random(seeds.random()), False, *Peer.next_windows).run()
        except h2.exceptions.ProtocolError as error:
            print("protocol error:", repr(error), flush=True)

    tls = ssl.create_default_context(ssl.Purpose.CLIENT_AUTH)
    tls.load_cert_chain(certificate, key)
    tls.set_alpn_protocols(["h2"])
    plain_server = await asyncio.start_server(connected, HOST, 0)
    tls_server = await asyncio.start_server(connected, HOST, 0, ssl=tls)
    ports = [each.sockets[0].getsockname()[1] for each in (plain_server, tls_server)]
    print("listening plain={} tls={}".format(*ports), flush=True)
    await asyncio.Event().wait()


# --- The client


class Exchange:
    """One random request. run() answers how it ended, and fails when the answer is wrong."""

    def __init__(self, rng, maximum_size):
        self.rng = rng
        self.fields = self.random_fields(10)
        self.trailers = self.random_fields(3) if rng.random() < 0.5 else []
        self.abort_after = None
        size = 0
        if rng.random() > 0.1:
            size = rng.randrange(maximum_size) if rng.random() < 0.05 else log_uniform(rng, 1, maximum_size)
        start = rng.randrange(1_048_583)
        self.body = NOISE[start : start + size]
        if rng.random() < 0.05:
            self.abort_after = rng.randrange(size + 1)

    def random_fields(self, maximum):
        return [
            (
                "x-{}-{}".format(index, self.rng.randrange(10**9)),
                "".join(self.rng.choices(VISIBLE, k=log_uniform(self.rng, 1, 3000))),
            )
            for index in range(self.rng.randrange(maximum + 1))
        ]

    async def run(self, peer, scheme):
        stream = Stream(peer.h2.get_next_available_stream_id())
        stream.out += self.body
        stream.out_ended = True
        stream.out_trailers = self.trailers
        headers = [(":method", "POST"), (":scheme", scheme), (":authority", "localhost"), (":path", "/echo")]
        headers += self.fields
        if self.abort_after is not None:
            headers.append(("x-abort-after", str(self.abort_after)))
        peer.h2.send_headers(stream.identifier, headers)
        peer.streams[stream.identifier] = stream
        peer.wake.set()
        if self.rng.random() < 0.1:
            return await self.cancel(peer, stream)
        await asyncio.wait_for(stream.over.wait(), 120)
        peer.streams.pop(stream.identifier, None)
        if self.abort_after is not None:
            assert stream.reset_code is not None, "the server did not abort"
            return "aborted"
        assert stream.reset_code is None, f"the server reset the stream: {stream.reset_code}"
        assert not peer.is_over, "the server ended the connection"
        self.compare(stream)
        return "complete"

    async def cancel(self, peer, stream):
        await asyncio.sleep(self.rng.random() * 0.02)
        if peer.streams.pop(stream.identifier, None) and not stream.over.is_set():
            try:
                peer.h2.reset_stream(stream.identifier, h2.errors.ErrorCodes.CANCEL)
            except h2.exceptions.StreamClosedError:
                pass
            peer.wake.set()
        return "cancelled"

    def compare(self, stream):
        assert dict(stream.headers)[":status"] == "200", stream.headers
        assert bytes(stream.body) == self.body, "the body is another one"
        for name, sent, received in [
            ("headers", self.fields, stream.headers),
            ("trailers", self.trailers, stream.trailers),
        ]:
            received = [each for each in received if each[0].startswith("x-")]
            assert sorted(received) == sorted(sent), f"the {name} are others"


async def connect(port, tls, rng, window):
    reader, writer = await asyncio.open_connection(HOST, port, ssl=tls)
    peer = Peer(reader, writer, rng, True, window, 65535 + log_uniform(rng, 1, 1_048_576))
    task = asyncio.create_task(peer.run())
    await asyncio.sleep(0)
    return peer, task


async def get(peer, path, scheme):
    """The stream of the answer, once it is complete."""
    identifier = peer.h2.get_next_available_stream_id()
    stream = peer.streams[identifier] = Stream(identifier)
    peer.h2.send_headers(
        identifier,
        [(":method", "GET"), (":scheme", scheme), (":authority", "localhost"), (":path", path)],
        end_stream=True,
    )
    peer.wake.set()
    await asyncio.wait_for(stream.over.wait(), 30)
    return stream


async def ask_for_windows(port, tls, stream, connection):
    """The next connections of the server have these windows."""
    peer, task = await connect(port, tls, random.Random(1), 65536)
    await get(peer, f"/limits?stream={stream}&connection={connection}", "https" if tls else "http")
    peer.writer.close()
    await task


async def request_all(ports, count, seed):
    rng = random.Random(seed)
    outcomes, failures, size = {}, [], 0
    tls = ssl.create_default_context()
    tls.check_hostname, tls.verify_mode = False, ssl.CERT_NONE
    tls.set_alpn_protocols(["h2"])
    for index in range(count // 50):
        port, context = (ports[1], tls) if index % 2 else (ports[0], None)
        smallest = rng.choice([1, 65536])
        server_window = log_uniform(rng, smallest, 1_048_576)
        await ask_for_windows(port, context, server_window, 65535 + log_uniform(rng, 1, 1_048_576))
        window = log_uniform(rng, smallest, 1_048_576)
        peer, task = await connect(port, context, rng, window)
        maximum_size = min(min(server_window, window) * 100, MAXIMUM_SIZE)
        exchanges = [Exchange(random.Random(rng.random()), maximum_size) for _ in range(50)]
        slots = asyncio.Semaphore(rng.randint(1, 20))

        async def run(exchange):
            async with slots:
                try:
                    outcome = await exchange.run(peer, "https" if context else "http")
                    outcomes[outcome] = outcomes.get(outcome, 0) + 1
                except Exception as error:
                    failures.append(repr(error))

        await asyncio.gather(*(run(each) for each in exchanges))
        size += sum(len(each.body) for each in exchanges)
        peer.writer.close()
        await task
    print(
        "{} exchanges complete, {} cancelled by the client, {} aborted by the server, {} failures; "
        "{} MB of bodies each way".format(
            *(outcomes.get(each, 0) for each in ("complete", "cancelled", "aborted")),
            len(failures),
            size // 1_000_000,
        )
    )
    if failures:
        sys.exit("\n".join(failures[:10]))


if __name__ == "__main__":
    if sys.argv[1] == "server":
        asyncio.run(serve(sys.argv[2], sys.argv[3]))
    else:
        plain, secure, count, *seed = map(int, sys.argv[2:])
        asyncio.run(request_all((plain, secure), count, seed[0] if seed else 1))
