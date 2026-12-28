# Changelog

## Unreleased

- A client, `H2Client`: many requests from many processes on one connection. Bodies
  as streams in both directions, trailers, cancelling, and time limits. A new
  connection follows one that has ended, and requests that the server did nothing
  with are sent again.
- A server, `H2Server`: handlers of `ZnServer` run on it without change, each
  request in a process of its own. Stopping lets the running requests finish.
- The server speaks HTTP/1.1 on the same port, with clients that do not know HTTP/2. The same
  handlers answer them, and the same limits hold.
- TLS with OpenSSL, for both. HTTP/2 is chosen during the handshake (ALPN). The
  client can use HTTP/1.1 when the server knows nothing else.
- On macOS and Windows, the system checks the certificate of a server. So the client trusts
  and distrusts what the keychain or the certificate store does. `SSL_CERT_FILE` and
  `SSL_CERT_DIR` still come first.
- On Windows, an installed OpenSSL 3 is found.
- HTTP/2 without TLS, when the client knows that the server speaks it.
- A server can ask clients for a certificate, and require it. A handler reads it with
  `clientCertificate`.
- A server takes a renewed certificate while it runs, and tells `onCertificateError:` when
  the new one cannot be used. `reloadCertificate` takes it at once.
- Certificates and keys can come from memory, with `certificatePem:keyPem:`. A key from
  memory, and a password in an `H2TLSSecret`, are never in a saved image.
- An image that is saved in the middle of a call of OpenSSL starts again. That call ends with
  an `H2TLSError`.
- `securityLevel:` of the TLS settings of a server says how strong keys and signatures
  must be.
- The other side of a TLS connection cannot send changes of keys without an end.
- The group `TLS` loads the connections with TLS alone, for other protocols.
- `H2Server>>onStream:` gives each stream to a block, for a protocol of its own on top of
  HTTP/2. No Zinc takes part.
- A handler can hear that nobody waits for its answer, with `whenAbandoned:`. Another
  process can end an answer, with `interruptWithHeaders:trailers:`.
- `H2Server>>largeHeadersAnswer:` gives an answer to requests whose headers are too large.
- `H2Server>>onHandshakeError:` tells why a client could not begin TLS.
- Small requests and answers of Zinc go to the network in one write.
  `H2Stream>>sendTogether:` does this for what a program writes itself.
- The processes that wait for the lock of a connection get it in their order. Before, a
  busy connection could make them wait for long.
- A server accepts one PING for each DATA frame that it sends. Before, it ended the
  connections of clients that measure the network in this way, such as those of grpc-go.
- HPACK, the compression of headers, as a package that loads alone.
- Limits with defaults for what the other side can ask, against the attacks that
  are known.
- An inspector pane for a connection, its streams and its last frames, and a log of
  frames.
- It runs on Pharo 12 and later, on Linux, macOS and Windows.
