# What the RFC has

What [RFC 9113](https://www.rfc-editor.org/rfc/rfc9113) (HTTP/2) and
[RFC 7541](https://www.rfc-editor.org/rfc/rfc7541) (HPACK) have, and what this library
does with it.

## Left out

| Section | Subject | What happens |
| --- | --- | --- |
| 9113, 8.4 | Server push | The client says that it accepts none, and ends a connection that pushes. The server never pushes. |
| 9113, 8.5 | CONNECT, for tunnels | The server answers 501. The client cannot send it. |
| 9113, 5.3 | Priorities | Read and ignored, as the RFC allows. Never sent. All streams take turns. |
| 9113, 3.1 | The change from HTTP/1.1 to HTTP/2 with `Upgrade` | Not offered. The RFC has made it obsolete. The server ignores it and answers in HTTP/1.1. |
| 9113, 9.1.1 | One connection for several hosts | An `H2Client` speaks with one host. An answer 421 is an answer like others. |
| 9113, 10.7 | Padding against guesses from the size | Read, never sent. |
| 9113, 4.2 | Frames larger than 16,384 bytes | Not accepted, and not sent when the other side accepts them. |
| 9113, 8.1 | Interim answers, 100 to 199 | The client drops them. The server sends 100 when the client waits for it, and no other. |
| 9113, 8.1 | Trailers over HTTP/1.1 | The client does not send them when it falls back. |
| 7541, 4.2 | A table larger than 4096 bytes | Neither side uses one. Smaller ones are used when the other side asks. |

These extensions of HTTP/2 are left out too: WebSocket
([RFC 8441](https://www.rfc-editor.org/rfc/rfc8441)), the priorities of
[RFC 9218](https://www.rfc-editor.org/rfc/rfc9218), and the frames ALTSVC and ORIGIN.
Frames that are not known are ignored, as the RFC asks.

## There

| Section | Subject | Where |
| --- | --- | --- |
| 9113, 3.2 and 3.3 | HTTP/2 over TLS with ALPN, and without TLS when that is known | `H2TLSTransport`, `H2SocketTransport` |
| 9113, 3.4 | The first bytes and the first SETTINGS | `H2Connection` |
| 9112 | HTTP/1.1, on the server | `H1ServerConnection`, `H1RequestReader`, `H1AnswerWriter` |
| 9113, 4 and 6 | All ten kinds of frames, with the checks of each | `H2Frame` and its subclasses |
| 9113, 5.1 | The states of a stream, and frames that come after its end | `H2Stream`, `H2ClosedStreams` |
| 9113, 5.2 and 6.9 | Flow control in both directions | `H2Stream`, `H2Connection` |
| 9113, 5.4 and 7 | Errors of a stream and of a connection, with their codes | `H2StreamError`, `H2ConnectionError`, `H2ErrorCode` |
| 9113, 6.8 | GOAWAY, in two steps when a server stops | `H2ServerConnection` |
| 9113, 8.1 to 8.3 | Messages: which headers are right, trailers, the length of a body | `H2HeaderList`, `H2Trailers` |
| 9113, 8.7 | Requests that can be sent again | `H2Exchange` |
| 9113, 9.2 | TLS 1.2 or later, and which ciphers | `H2TLSContext` |
| 9113, 10.5 | Limits for what the other side can ask | `H2Limits`, see [Limits](limits.md) |
| 7541 | Both tables, the Huffman code, changes of the size, and headers that must never be indexed | `HPACKEncoder`, `HPACKDecoder` |

The server passes all 147 cases of [h2spec](https://github.com/summerwind/h2spec) 2.6.0,
strict mode included, with TLS and without. See [Checks](checks.md).
