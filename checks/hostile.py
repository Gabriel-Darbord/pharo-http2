#!/usr/bin/env -S uv run --script
# /// script
# requires-python = ">=3.10"
# dependencies = ["h2==4.4.1", "hpack==4.2.0"]
# ///
"""Strangers who do not follow the rules.

    hostile.py clients PLAIN_PORT TLS_PORT COUNT PROCESS_ID [SEED]
    hostile.py attacks PLAIN_PORT WHOLE_PORT PROCESS_ID
    hostile.py server [SEED]

clients opens COUNT connections to an H2CheckServer. Each sends a correct conversation
in which some bytes were changed, left out or added. One of four speaks HTTP/1.1, the
others HTTP/2. One of ten does that to the bytes of TLS, the others below it. Then the server must still answer, and hold no
connection, no stream and no process of those that have gone.

attacks does what is known to have hurt other servers, one attack after the other. Each
must end with the end of its connection, and another client must be served meanwhile. The
server at WHOLE_PORT gives its handlers whole bodies, and must not keep room for bodies
that were only promised.

server listens on a free port and says which. It gives each client an answer with the same
kinds of errors, for H2HostileServers.

PROCESS_ID is the one of the server, to watch its memory.
"""

import asyncio
import errno
import json
import platform
import random
import ssl
import struct
import subprocess
import sys
import time

import hpack
import h2.errors

import python_h2

HOST = "127.0.0.1"
PREFACE = b"PRI * HTTP/2.0\r\n\r\nSM\r\n\r\n"
DATA, HEADERS, PRIORITY, RST_STREAM, SETTINGS, PUSH_PROMISE, PING, GOAWAY, WINDOW_UPDATE, CONTINUATION = range(10)
END_STREAM = ACK = 1
END_HEADERS = 4
MEGABYTE = 1 << 20


def frame(kind, flags=0, stream=0, payload=b""):
    return struct.pack(">I", len(payload))[1:] + struct.pack(">BBI", kind, flags, stream) + payload


def request(path, method="GET", more=()):
    return hpack.Encoder().encode(
        [(":method", method), (":scheme", "http"), (":authority", "localhost"), (":path", path), *more]
    )


# --- Conversations with errors


def client_frames(rng):
    """What a correct client could send, in frames."""
    encoder = hpack.Encoder()
    frames = [frame(SETTINGS, payload=struct.pack(">HIHI", 1, 4096, 4, rng.choice([0, 100, 65535, 1_000_000])))]
    frames.append(frame(WINDOW_UPDATE, payload=struct.pack(">I", rng.randrange(1, 1 << 20))))
    for index in range(rng.randrange(1, 6)):
        stream = 2 * index + 1
        path = rng.choice(["/", "/echo", "/bytes/1000", "/echo", "/slow"])
        fields = [(f"x-{name}", python_h2.NOISE[name : name + 20].hex()) for name in range(rng.randrange(8))]
        block = encoder.encode(
            [(":method", "POST"), (":scheme", "http"), (":authority", "localhost"), (":path", path), *fields]
        )
        cut = rng.randrange(len(block))
        if rng.random() < 0.3:
            frames.append(frame(HEADERS, 0, stream, block[:cut]))
            frames.append(frame(CONTINUATION, END_HEADERS, stream, block[cut:]))
        else:
            frames.append(frame(HEADERS, END_HEADERS, stream, block))
        for _ in range(rng.randrange(4)):
            frames.append(frame(DATA, 0, stream, python_h2.NOISE[: rng.randrange(3000)]))
        if rng.random() < 0.3:
            frames.append(frame(HEADERS, END_HEADERS | END_STREAM, stream, encoder.encode([("x-sum", "1")])))
        else:
            frames.append(frame(DATA, END_STREAM, stream, b"end"))
        frames.append(
            rng.choice(
                [
                    frame(PING, payload=b"12345678"),
                    frame(PRIORITY, 0, stream, b"\0\0\0\0\x10"),
                    frame(WINDOW_UPDATE, 0, stream, struct.pack(">I", 1000)),
                    frame(RST_STREAM, 0, stream, struct.pack(">I", 8)),
                    frame(SETTINGS, ACK),
                    frame(200, 0, stream, b"unknown"),
                ]
            )
        )
    return frames


def old_requests(rng):
    """What a correct client could send over HTTP/1.1, in pieces."""
    pieces = []
    for _ in range(rng.randrange(1, 5)):
        body = python_h2.NOISE[: rng.choice([0, 1, 10, 3000])]
        path = rng.choice(["/", "/echo", "/bytes/1000", "/slow"])
        head = f"{rng.choice(['GET', 'POST', 'PUT', 'HEAD'])} {path} HTTP/1.{rng.choice([1, 1, 1, 0])}\r\nHost: localhost\r\n"
        head += "".join(f"X-{name}: {python_h2.NOISE[name : name + 20].hex()}\r\n" for name in range(rng.randrange(8)))
        head += rng.choice(["", "", "Expect: 100-continue\r\n", "Connection: close\r\n", "Upgrade: h2c\r\n"])
        if rng.random() < 0.5:
            pieces += [f"{head}Content-Length: {len(body)}\r\n\r\n".encode(), body]
        else:
            pieces.append(f"{head}Transfer-Encoding: chunked\r\n\r\n".encode())
            if body:
                pieces.append(b"%x\r\n%b\r\n" % (len(body), body))
            pieces.append(rng.choice([b"0\r\n\r\n", b"0\r\nX-Sum: 1\r\n\r\n"]))
    return pieces


def server_frames(rng):
    """What a correct server could answer to one or two requests."""
    encoder = hpack.Encoder()
    frames = [frame(SETTINGS, payload=struct.pack(">HI", 3, 100)), frame(SETTINGS, ACK)]
    for stream in (1, 3):
        frames.append(
            frame(HEADERS, END_HEADERS, stream, encoder.encode([(":status", "200"), ("content-length", "5")]))
        )
        frames.append(frame(DATA, rng.choice([0, END_STREAM]), stream, b"Hello"))
        frames.append(
            rng.choice(
                [
                    frame(PING, payload=b"12345678"),
                    frame(HEADERS, 5, stream, encoder.encode([("x", "y")])),
                    frame(GOAWAY, payload=bytes(8)),
                ]
            )
        )
    return frames


def with_errors(frames, rng, start=b""):
    """One to four of them."""
    if rng.random() < 0.3:
        first, second = rng.randrange(len(frames)), rng.randrange(len(frames))
        if rng.random() < 0.5:
            frames[first], frames[second] = frames[second], frames[first]
        else:
            frames.insert(first, frames[second])
    data = bytearray(start + b"".join(frames))
    for _ in range(rng.randrange(1, 4)):
        damage(data, rng)
    return bytes(data)


def damage(data, rng):
    if not data:
        return
    place = rng.randrange(len(data))
    match rng.randrange(5):
        case 0:
            data[place] ^= 1 << rng.randrange(8)
        case 1:
            data[place] = rng.randrange(256)
        case 2:
            del data[place : place + rng.randrange(1, 20)]
        case 3:
            data[place:place] = rng.randbytes(rng.randrange(1, 20))
        case 4:
            del data[place:]


# --- Clients


async def open_connection(port):
    """More clients than the system keeps in its queue can come before the server takes the first
    one. macOS then refuses the others, and Linux lets them wait. A port of a client that has gone
    is free again after some time: 30 seconds on macOS, which has 16,384 of them, and 60 on Linux."""
    refusals, end = 0, time.monotonic() + 120
    while refusals < 50 and time.monotonic() < end:
        try:
            return await asyncio.open_connection(HOST, port)
        except OSError as error:
            # macOS says EINVAL when the connection was refused after it had opened.
            if isinstance(error, ConnectionError) or error.errno == errno.EINVAL:
                refusals += 1
                open_connection.refused += 1
                await asyncio.sleep(0.1)
            elif error.errno == errno.EADDRNOTAVAIL:
                open_connection.waited = True
                await asyncio.sleep(1)
            else:
                raise
    raise ConnectionError("The server takes no more connections, or the system has no free port")


open_connection.refused = 0
open_connection.waited = False


async def talk(port, data, rng):
    """Sends it, in one piece or two, then reads until the server ends or says nothing more."""
    reader, writer = await open_connection(port)
    try:
        cut = rng.randrange(len(data) + 1) if rng.random() < 0.3 else len(data)
        writer.write(data[:cut])
        await writer.drain()
        if cut < len(data):
            await asyncio.sleep(0.002)
            writer.write(data[cut:])
        return await read_all(reader)
    except ConnectionError:
        return b"", True
    finally:
        writer.transport.abort()


async def read_all(reader, patience=0.05):
    received = bytearray()
    while True:
        try:
            piece = await asyncio.wait_for(reader.read(65536), patience)
        except TimeoutError:
            return bytes(received), False
        except ConnectionError:
            return bytes(received), True
        if not piece:
            return bytes(received), True
        received += piece


async def talk_tls(port, data, rng):
    """The errors are in the bytes of TLS: in the handshake, or after it."""
    context = ssl.create_default_context()
    context.check_hostname, context.verify_mode = False, ssl.CERT_NONE
    context.set_alpn_protocols(["h2" if data.startswith(PREFACE) else "http/1.1"])
    incoming, outgoing = ssl.MemoryBIO(), ssl.MemoryBIO()
    tls = context.wrap_bio(incoming, outgoing)
    reader, writer = await open_connection(port)
    bad_flight, flight, is_connected = rng.randrange(3), 0, False
    try:
        while True:
            try:
                if not is_connected:
                    tls.do_handshake()
                    is_connected = True
                    tls.write(data)
                tls.read(65536)
            except ssl.SSLWantReadError:
                pass
            if sent := bytearray(outgoing.read()):
                if flight == bad_flight:
                    damage(sent, rng)
                flight += 1
                writer.write(bytes(sent))
                await writer.drain()
            piece = await asyncio.wait_for(reader.read(65536), 0.05)
            if not piece:
                return b"", True
            incoming.write(piece)
    except TimeoutError:
        return b"", False
    except (ConnectionError, ssl.SSLError):
        return b"", True
    finally:
        writer.transport.abort()


async def open_all(plain, secure, count, process, seed):
    rng = random.Random(seed)
    before = await state(plain)
    slots = asyncio.Semaphore(40)
    ended = 0

    async def one(own):
        nonlocal ended
        async with slots:
            start, pieces = (b"", old_requests(own)) if own.random() < 0.25 else (PREFACE, client_frames(own))
            if own.random() < 0.1:
                _, over = await talk_tls(secure, start + b"".join(pieces), own)
            else:
                received, over = await talk(plain, with_errors(pieces, own, start), own)
                over = over or start == PREFACE and end_code(received) is not None
            ended += over

    peak = 0
    for start in range(0, count, 1000):
        await asyncio.gather(*(one(random.Random(rng.random())) for _ in range(min(1000, count - start))))
        peak = max(peak, resident_memory(process))
    if open_connection.waited:
        await asyncio.sleep(60)  # The next check needs ports too.
    after = await quiet_state(plain, before)
    print(
        f"{count} connections with errors: the server ended {ended} of them, the others were still correct enough. "
        f"Now {describe(before, after)}; at most {peak} MB resident. "
        f"The system refused {open_connection.refused} at first, for want of room in its queue"
    )
    check_quiet(before, after)


async def state(port):
    """What the server holds, without the connection that asks."""
    peer, task = await python_h2.connect(port, None, random.Random(1), 65536)
    stream = await python_h2.get(peer, "/state", "http")
    peer.writer.close()
    await task
    result = json.loads(bytes(stream.body))
    return result


async def quiet_state(port, before=None):
    """Ends that are still on their way get some seconds. A process may end a moment after its
    connection. So the number of processes must come back to the one before, or not change any more."""
    last = before and before["processes"]
    for _ in range(40):
        now = await state(port)
        if now["connections"] <= 1 and now["processes"] == last:
            break
        if before is None:
            last = now["processes"]
        await asyncio.sleep(0.5)
    return now


def describe(before, after):
    return "{} connections, {} streams, {} processes beside the one that asks, {:+.1f} MB of objects".format(
        after["connections"] - 1,
        after["streams"] - 1,
        after["processes"] - before["processes"],
        (after["memory"] - before["memory"]) / MEGABYTE,
    )


def check_quiet(before, after):
    assert after["connections"] == 1 and after["streams"] == 1, "connections or streams are left behind"
    assert after["processes"] == before["processes"], (
        f"{after['processes'] - before['processes']} processes are left behind"
    )
    assert after["memory"] - before["memory"] < 20 * MEGABYTE, "memory is left behind"


def resident_memory(process):
    if platform.system() == "Windows":
        said = subprocess.check_output(["tasklist", "/FI", f"PID eq {process}", "/FO", "CSV", "/NH"], text=True, errors="replace")
        return int("".join(filter(str.isdigit, said.rsplit('","', 1)[1]))) // 1024
    return int(subprocess.check_output(["ps", "-o", "rss=", "-p", str(process)])) // 1024


# --- Attacks

BEGIN = PREFACE + frame(SETTINGS)
OPEN_WINDOW = frame(WINDOW_UPDATE, payload=struct.pack(">I", 1 << 30))


def odd_streams():
    return range(1, 1 << 31, 2)


def rapid_reset():
    """CVE-2023-44487: a stream that is opened and reset at once."""
    block = request("/slow")
    yield BEGIN
    for stream in odd_streams():
        yield frame(HEADERS, END_HEADERS | END_STREAM, stream, block) + frame(
            RST_STREAM, 0, stream, struct.pack(">I", 8)
        )


def made_you_reset():
    """CVE-2025-8671: the client makes the server reset the streams."""
    block = request("/slow")
    yield BEGIN
    for stream in odd_streams():
        yield frame(HEADERS, END_HEADERS | END_STREAM, stream, block) + frame(WINDOW_UPDATE, 0, stream, bytes(4))


def endless_headers():
    """CVE-2024-27316: headers that never end."""
    yield BEGIN + frame(HEADERS, 0, 1, request("/"))
    while True:
        yield frame(CONTINUATION, 0, 1, hpack.Encoder().encode([("x-more", "y" * 4000)]))


def endless_empty_headers():
    yield BEGIN + frame(HEADERS, 0, 1, request("/"))
    while True:
        yield frame(CONTINUATION, 0, 1)


def header_bomb():
    """CVE-2016-6581: one byte for each copy of a large header."""
    yield BEGIN
    encoder = hpack.Encoder()
    first = encoder.encode(
        [(":method", "GET"), (":scheme", "http"), (":authority", "a"), (":path", "/"), ("x", "y" * 4000)]
    )
    for stream in odd_streams():
        yield frame(
            HEADERS, END_HEADERS | END_STREAM, stream, (first if stream == 1 else b"\x82\x86\x84") + b"\xbe" * 12000
        )


def settings_flood():
    """CVE-2019-9515"""
    yield BEGIN
    while True:
        yield frame(SETTINGS)


def moving_windows():
    """Each SETTINGS frame changes the windows of all streams, for its last value is not the one before."""
    yield BEGIN
    for stream in range(1, 200, 2):
        yield frame(HEADERS, END_HEADERS, stream, request("/echo", "POST"))
    while True:
        for last in (60000, 65535):
            yield frame(SETTINGS, payload=struct.pack(">HIHI", 4, 65534, 4, last) * 16)


def large_settings():
    """CVE-2020-11080: a SETTINGS frame that is full of entries."""
    yield BEGIN
    while True:
        yield frame(SETTINGS, payload=struct.pack(">HIHI", 4, 65535, 4, 65534) * 1365)


def ping_flood():
    """CVE-2019-9512"""
    yield BEGIN
    while True:
        yield frame(PING, payload=b"12345678")


def empty_frames():
    """CVE-2019-9518"""
    yield BEGIN + frame(HEADERS, END_HEADERS, 1, request("/echo", "POST"))
    while True:
        yield frame(DATA, 0, 1)


def priority_flood():
    """CVE-2019-9513"""
    yield BEGIN
    while True:
        for stream in range(1, 2000, 2):
            yield frame(PRIORITY, 0, stream, struct.pack(">IB", 0, stream % 256))


def window_flood():
    """Cheap for the server, but it has no time for others while they come."""
    yield BEGIN
    while True:
        yield frame(WINDOW_UPDATE, payload=struct.pack(">I", 1))


def unknown_flood():
    yield BEGIN
    while True:
        yield frame(200)


def tiny_windows():
    """CVE-2019-9511: a large answer in pieces of one byte."""
    settings = frame(SETTINGS, payload=struct.pack(">HI", 4, 1))
    yield PREFACE + settings
    for stream in range(1, 100, 2):
        yield frame(HEADERS, END_HEADERS | END_STREAM, stream, request("/bytes/1000000"))
    while True:
        for stream in range(1, 100, 2):
            yield frame(WINDOW_UPDATE, 0, stream, struct.pack(">I", 1))


def tiny_connection_window():
    """The same with the window that all streams share."""
    yield PREFACE + frame(SETTINGS, payload=struct.pack(">HI", 4, (1 << 31) - 1))
    for stream in range(1, 100, 2):
        yield frame(HEADERS, END_HEADERS | END_STREAM, stream, request("/bytes/1000000"))
    while True:
        yield frame(WINDOW_UPDATE, payload=struct.pack(">I", 1))


def unread_answers():
    """CVE-2019-9517: large answers, open windows, and nobody who reads."""
    yield PREFACE + frame(SETTINGS, payload=struct.pack(">HI", 4, (1 << 31) - 1)) + OPEN_WINDOW
    for stream in range(1, 200, 2):
        yield frame(HEADERS, END_HEADERS | END_STREAM, stream, request("/bytes/10000000"))


def unfinished_requests():
    """More streams than allowed, all of them without an end."""
    block = request("/echo", "POST")
    yield BEGIN
    for stream in odd_streams():
        yield frame(HEADERS, END_HEADERS, stream, block)


def too_much_data():
    """More than the windows allow."""
    yield BEGIN + frame(HEADERS, END_HEADERS, 1, request("/echo", "POST"))
    while True:
        yield frame(DATA, 0, 1, bytes(16384))


def old_head(path, method="GET", more=""):
    return f"{method} {path} HTTP/1.1\r\nHost: localhost\r\n{more}".encode()


def old_endless_line():
    yield b"GET /"
    while True:
        yield b"a" * 4000


def old_endless_headers():
    yield old_head("/")
    while True:
        yield b"X-More: " + b"y" * 4000 + b"\r\n"


def old_empty_lines():
    """A server has to accept one before a request."""
    while True:
        yield b"\r\n"


OLD_CHUNKS = "Transfer-Encoding: chunked\r\n\r\n"


def old_tiny_chunks():
    """A body as others, only a costly one: a program that talks through its body sends such chunks."""
    yield old_head("/echo", "POST", OLD_CHUNKS)
    while True:
        yield b"1\r\na\r\n"


def old_endless_chunk_line():
    yield old_head("/echo", "POST", OLD_CHUNKS)
    yield b"1"
    while True:
        yield b";a=b" * 100


def old_endless_trailers():
    yield old_head("/echo", "POST", OLD_CHUNKS) + b"0\r\n"
    while True:
        yield b"X-More: y\r\n"


def old_unread_answers():
    """Requests that do not wait for the answer to the one before, and nobody who reads."""
    for _ in range(100):
        yield old_head("/bytes/10000000", more="\r\n")


ENDING = [
    rapid_reset, made_you_reset, endless_headers, endless_empty_headers, header_bomb, settings_flood, moving_windows,
    large_settings, ping_flood, empty_frames, priority_flood, unknown_flood, window_flood, tiny_windows,
    tiny_connection_window, unfinished_requests, too_much_data,
    old_endless_line, old_endless_headers, old_empty_lines, old_endless_chunk_line, old_endless_trailers,
]  # fmt: skip


async def attack(port, frames, reads=True, seconds=30):
    """Answers how many pieces went, whether the server has ended the connection, and with which error."""
    reader, writer = await asyncio.open_connection(HOST, port)
    received = bytearray()

    async def read():
        while piece := await reader.read(65536):
            received.extend(piece)

    reading = asyncio.create_task(read()) if reads else None
    count, start = 0, time.monotonic()
    try:
        for each in frames:
            if writer.is_closing() or reading and reading.done() or time.monotonic() - start > seconds:
                break
            writer.write(each)
            count += 1
            if count % 50 == 0:
                await asyncio.wait_for(writer.drain(), 30)
                await asyncio.sleep(0)
    except ConnectionError:
        pass
    if reading:
        await asyncio.wait([reading], timeout=5)
    has_ended = reading is None or reading.done()
    if reading and reading.done():
        reading.exception()  # A reset is an end too.
    return count, has_ended, end_code(received), writer


def end_code(received):
    """The error of the last GOAWAY, or the status of HTTP/1.1."""
    if received.startswith(b"HTTP/1.1 "):
        return bytes(received[9 : received.find(b"\r\n")]).decode()
    code, place = None, 0
    while place + 9 <= len(received):
        size = int.from_bytes(received[place : place + 3], "big")
        if received[place + 3] == GOAWAY and place + 9 + 8 <= len(received):
            code = h2.errors.ErrorCodes(int.from_bytes(received[place + 13 : place + 17], "big")).name
        place += 9 + size
    return code


async def attack_all(port, whole, process):
    failures = []
    for each in ENDING:
        before = await quiet_state(port)
        start = time.monotonic()
        attacking = asyncio.create_task(attack(port, each()))
        slowest = await slowest_answer(port, attacking)
        count, has_ended, code, writer = await attacking
        seconds = time.monotonic() - start
        answer = await asyncio.wait_for(state(port), 10)
        writer.transport.abort()
        after = await quiet_state(port, before)
        name = each.__name__.replace("_", " ")
        print(
            f"{name}: {'ended' if has_ended else 'NOT ENDED'} with {code} after {count} pieces and {seconds:.1f} s, "
            f"others waited {slowest:.2f} s at most, "
            f"{(answer['memory'] - before['memory']) / MEGABYTE:+.1f} MB then; {resident_memory(process)} MB resident",
            flush=True,
        )
        if not has_ended:
            failures.append(name)
        check_quiet(before, after)
    await attack_with_tiny_chunks(port, process)
    await attack_without_reading(port, process, unread_answers)
    await attack_without_reading(port, process, old_unread_answers)
    await attack_with_silence(port, process)
    await attack_with_promises(port, whole)
    if failures:
        sys.exit("The server did not end: " + ", ".join(failures))


async def slowest_answer(port, attacking):
    """Another client asks for something small, again and again, as long as the attack goes on."""
    slowest = 0
    while not attacking.done():
        start = time.monotonic()
        await asyncio.wait_for(state(port), 20)
        slowest = max(slowest, time.monotonic() - start)
        await asyncio.sleep(0.05)
    return slowest


async def attack_with_tiny_chunks(port, process):
    """The server lets it go on, as with DATA frames of one byte. It must cost no memory, and nobody else may wait."""
    before = await quiet_state(port)
    attacking = asyncio.create_task(attack(port, old_tiny_chunks(), seconds=10))
    slowest = await slowest_answer(port, attacking)
    count, _, _, writer = await attacking
    during = await asyncio.wait_for(state(port), 10)
    more = (during["memory"] - before["memory"]) / MEGABYTE
    print(
        f"old tiny chunks: {count} pieces, others waited {slowest:.2f} s at most, "
        f"{more:+.1f} MB then; {resident_memory(process)} MB resident",
        flush=True,
    )
    assert slowest < 2 and more < 5, "Tiny chunks cost too much"
    writer.transport.abort()
    check_quiet(before, await quiet_state(port, before))


async def attack_without_reading(port, process, requests):
    before = await quiet_state(port)
    attackers = [await attack(port, requests(), reads=False) for _ in range(5)]
    await asyncio.sleep(2)
    during = await asyncio.wait_for(state(port), 10)
    print(
        f"{requests.__name__.replace('_', ' ')}: 5 connections ask for 100 times 10 MB each and read nothing, "
        f"{(during['memory'] - before['memory']) / MEGABYTE:+.1f} MB then; {resident_memory(process)} MB resident",
        flush=True,
    )
    for *_, writer in attackers:
        writer.transport.abort()
    check_quiet(before, await quiet_state(port, before))


async def attack_with_silence(port, process):
    """Connections that say nothing, or stop in the middle of the first frame or of the first header."""
    before = await quiet_state(port)
    connections = []
    for index in range(300):
        connections.append(await asyncio.open_connection(HOST, port))
        begin = old_head("/") if index % 3 == 0 else PREFACE + frame(SETTINGS)
        connections[-1][1].write(begin[: index % 30])
        await asyncio.sleep(0.001)  # More at once than the system lets wait would be refused there.
    start = time.monotonic()
    during = await state(port)
    await asyncio.gather(*(asyncio.wait_for(read_all(reader, 30), 30) for reader, _ in connections))
    print(
        f"silence: 300 connections ended after {time.monotonic() - start:.1f} s, "
        f"{(during['memory'] - before['memory']) / MEGABYTE:+.1f} MB then; {resident_memory(process)} MB resident"
    )
    for _, writer in connections:
        writer.transport.abort()
    check_quiet(before, await quiet_state(port, before))


async def attack_with_promises(port, whole):
    """One connection says that large bodies will come, as many as fit, and sends nothing of them."""
    before = await quiet_state(port)
    _, writer = await asyncio.open_connection(HOST, whole)
    block = request("/", "POST", [("content-length", str(16 * MEGABYTE))])
    writer.write(BEGIN + b"".join(frame(HEADERS, END_HEADERS, stream, block) for stream in range(1, 200, 2)))
    await writer.drain()
    await asyncio.sleep(1)
    start = time.monotonic()
    kinds = await asyncio.wait_for(post(whole, b"Hello"), 20)
    print(f"promises: 1600 MB were promised, and another client sent a body and waited {time.monotonic() - start:.2f} s")
    assert HEADERS in kinds and RST_STREAM not in kinds, "the body of another client was refused"
    writer.transport.abort()
    check_quiet(before, await quiet_state(port, before))


async def post(port, body):
    """The kinds of the frames that the server sends for the stream, until it ends."""
    reader, writer = await asyncio.open_connection(HOST, port)
    writer.write(BEGIN + frame(HEADERS, END_HEADERS, 1, request("/", "POST")) + frame(DATA, END_STREAM, 1, body))
    kinds = []
    while True:
        head = await reader.readexactly(9)
        await reader.readexactly(int.from_bytes(head[:3], "big"))
        if int.from_bytes(head[5:], "big") == 1:
            kinds.append(head[3])
            if head[3] == RST_STREAM or head[4] & END_STREAM:
                writer.transport.abort()
                return kinds


# --- A server


async def serve(seed):
    seeds = random.Random(seed)

    async def connected(reader, writer):
        rng = random.Random(seeds.random())
        try:
            await reader.read(65536)
            writer.write(with_errors(server_frames(rng), rng))
            await writer.drain()
            if rng.random() < 0.5:
                await read_all(reader)
        except ConnectionError:
            pass
        finally:
            writer.close()

    server = await asyncio.start_server(connected, HOST, 0)
    print(f"listening plain={server.sockets[0].getsockname()[1]}", flush=True)
    await asyncio.Event().wait()


if __name__ == "__main__":
    command, *arguments = sys.argv[1], *map(int, sys.argv[2:])
    match command:
        case "clients":
            asyncio.run(open_all(*arguments[:4], arguments[4] if len(arguments) > 4 else 1))
        case "attacks":
            asyncio.run(attack_all(*arguments))
        case "server":
            asyncio.run(serve(arguments[0] if arguments else 1))
