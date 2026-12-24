# Changelog

## Unreleased

- A client, `H2Client`: many requests from many processes on one connection. Bodies
  as streams in both directions, trailers, cancelling, and time limits. A new
  connection follows one that has ended, and requests that the server did nothing
  with are sent again.
- A server, `H2Server`: handlers of `ZnServer` run on it without change, each
  request in a process of its own. Stopping lets the running requests finish.
- TLS with OpenSSL, for both. HTTP/2 is chosen during the handshake (ALPN). The
  client can use HTTP/1.1 when the server knows nothing else.
- HTTP/2 without TLS, when the client knows that the server speaks it.
- HPACK, the compression of headers, as a package that loads alone.
- Limits with defaults for what the other side can ask, against the attacks that
  are known.
- An inspector pane for a connection, its streams and its last frames, and a log of
  frames.
