# How it works

## Packages

| Package | What it has |
| --- | --- |
| `HTTP2-HPACK` | The compression of headers. It needs nothing else. |
| `HTTP2-Core` | Frames, streams, connections, limits, and the messages of Zinc on a stream |
| `HTTP2-TLS` | TLS with OpenSSL |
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
no code of a user runs then.

A process that sends a body puts bytes in the queue of its stream, and waits when the
queue is full. A process that reads takes them from another queue, and only then the other
side may send more. So neither side can fill the memory of the other. The window of the
whole connection opens again at once, and not when bodies are read. Otherwise one stream
that nobody reads would stop the others.

## TLS

OpenSSL never sees the socket. It reads from memory and writes to memory, and Pharo moves
the bytes to the network. So a call of OpenSSL never waits, and the image goes on while
the network is slow.

## With Zinc

Zinc is not modified. An `H2MessageWriter` lets the entity of a Zinc message write itself
on a stream. An `H2EntityReader` lets Zinc read an entity from one. `H2Server` is a
subclass of `ZnMultiThreadedServer` that replaces the part between the socket and the
handler.

## Where the code comes from

Some of it began in [grpc-pharo](https://github.com/Gabriel-Darbord/grpc-pharo), at commit
[a376627](https://github.com/Gabriel-Darbord/grpc-pharo/tree/a376627), which has HTTP/2
for gRPC only. It has the same author and the same licence, MIT, with the notice that is
in [LICENSE](../LICENSE):

- `HTTP2-HPACK`: the tree of the Huffman code and the first shape of the classes, from
  `GRPC-HTTP2`.
- `HTTP2-TLS`: how OpenSSL is found and called, and the authorities of the system, from
  `GRPC-HTTP2`. The server side of TLS is new.
- `HTTP2-Core`: the ideas of the allowance and of the streams that are remembered after
  their end, from `GRPC-Server`.

The rest was written for this library.

The data of the checks is not in this repository. `checks/run.sh` downloads it at a pinned
version, see [Checks](checks.md).
