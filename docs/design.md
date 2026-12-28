# How it works

## Packages

| Package | What it has |
| --- | --- |
| `HTTP2-HPACK` | The compression of headers. It needs nothing else. |
| `HTTP2-Transport` | The bytes of a connection over a socket, the errors, and the lock. It needs nothing else. |
| `HTTP2-Core` | Frames, streams, connections, limits, and the messages of Zinc on a stream |
| `HTTP2-TLS` | TLS with OpenSSL. It needs only `HTTP2-Transport`, so other protocols can use it. |
| `HTTP2-Client` | `H2Client` and its side of a connection |
| `HTTP2-Server` | `H2Server` and its side of a connection |
| `HTTP2-Tools` | The pane of the inspector |
| `HTTP2-HPACK-Tests`, `HTTP2-Tests` | The tests |
| `HTTP2-Checks` | What `checks/run.sh` runs, see [Checks](checks.md) |

## A connection

An `H2Connection` has two processes. One reads frames and gives them to the streams. The
other one writes: first what concerns the connection, then one frame of each stream in
turn. So a large body does not hold up the small ones.

One lock protects the connection and all its streams. Nothing waits while it is held, and
no code of a user runs then. An `H2Lock` goes to the processes in the order in which they
came. With a `Semaphore`, the process that gives it back can take it again before the others
run, and a busy connection makes them wait.

The process that writes is woken when there is something to send. An answer has headers, a
body and sometimes trailers. `sendTogether:` gathers them, so that it wakes that process once,
and the network gets one piece. A message of Zinc does this by itself when its body is in
memory. A body that a block or a stream gives can take its time, so its headers go first. The
same is true when a block gives the trailers.

On a client, the numbers of the streams must follow the order in which their headers leave. So
a stream gets its number when it stops gathering. The connection knows the stream before that: its
time limit counts, and it fails when the connection ends. A connection that drains waits for it.

A process that sends a body puts bytes in the queue of its stream, and waits when the
queue is full. A process that reads takes them from another queue, and only then the other
side may send more. So neither side can fill the memory of the other. The window of the
whole connection opens again at once, and not when bodies are read. Otherwise one stream
that nobody reads would stop the others.

## HTTP/1.1 on the server

When a connection begins, the server hears what the client speaks: from the handshake of TLS,
or from the first bytes. For HTTP/1.1, the `H2ServerConnection` gives its transport to an
`H1ServerConnection`, which is a kind of it. `H2Server` asks for this with `acceptHTTP11`, on its
TLS settings and on each connection. A server of your own that uses these classes without it
speaks HTTP/2 only, and refuses every other client.

An `H1RequestReader` reads a request and answers the frames that the same request is in HTTP/2.
An `H1AnswerWriter` writes the answer as HTTP/1.1. All between them is the same code for both
protocols: the streams, the bodies, the time limits, the memory that they may take, and the call
of the handler. So a limit cannot be forgotten for one of them. The server of Zinc takes a part
in this only where it did before, between the request and the handler. Its own reading of
a request from a socket has none of these limits.

There is one stream at a time, and no window to tell to the client. The connection stops reading
when the window would be empty, and the network then holds the client.

A request that two programs can read in two ways is a danger behind a proxy: a stranger could
hide a second request in it. So the reader refuses what is not clear, such as two lengths, a
length together with chunks, or a line that does not end with CR LF.

## TLS

OpenSSL never sees the socket. It reads from memory and writes to memory, and Pharo moves
the bytes to the network. So a call of OpenSSL never waits, and the image goes on while
the network is slow.

The other side can change its keys as often as it likes, and each change costs this side more
than the other one. So an `H2TLSRecordCount` compares the records that came with those that had
data. A connection with too many records without data ends.

`H2TLSSettings` say what to use, and a context of OpenSSL is made of them. It serves many
connections, because reading the authorities of the system takes longer than a small request.
On a server, `H2ServerCertificates` hold the context, look at the files every second, and read
them when they have changed and then stayed the same between two looks. So they do not read a
file that is only half written. They also make a new context once a day.

On macOS and Windows the system judges the certificate of a server, when the handshake is
finished. `H2MacTrust` and `H2WindowsTrust` ask it. It can wait for the network, so the question
runs in a thread of its own, and the image goes on.

## With Zinc

Zinc is not modified. An `H2MessageWriter` lets the entity of a Zinc message write itself
on a stream. An `H2EntityReader` lets Zinc read an entity from one. `H2Server` is a
subclass of `ZnMultiThreadedServer` that replaces the part between the socket and the
handler.

## Where the code comes from

Some of it began in [grpc-pharo](https://github.com/Gabriel-Darbord/grpc-pharo), which has
HTTP/2 for gRPC only. It has the same author and the same licence, MIT, with the notice that
is in [LICENSE](../LICENSE).

From commit [a376627](https://github.com/Gabriel-Darbord/grpc-pharo/tree/a376627):

- `HTTP2-HPACK`: the tree of the Huffman code and the first shape of the classes, from
  `GRPC-HTTP2`.
- `HTTP2-TLS`: how OpenSSL is found and called, and the authorities of the system, from
  `GRPC-HTTP2`.
- `HTTP2-Core`: the ideas of the allowance and of the streams that are remembered after
  their end, from `GRPC-Server`.

From commit [de98faf](https://github.com/Gabriel-Darbord/grpc-pharo/tree/de98faf), with their
tests:

- `HTTP2-TLS`: the certificates of clients, the count of the records, the reading of PEM
  files and of PEM from memory, the secrets, and the certificates that are renewed while the
  server runs, from `GRPC-HTTP2` and `GRPC-Server`.

The rest was written for this library.

The data of the checks is not in this repository. `checks/run.sh` downloads it at a pinned
version, see [Checks](checks.md).
