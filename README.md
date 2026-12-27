# HTTP/2 for Pharo

[![Pharo](https://img.shields.io/badge/Pharo-12--15-%23aac9ff.svg)](https://github.com/pharo-project/pharo)
[![CI](https://github.com/Gabriel-Darbord/pharo-http2/actions/workflows/ci.yml/badge.svg?branch=main&event=push)](https://github.com/Gabriel-Darbord/pharo-http2/actions/workflows/ci.yml?query=branch%3Amain+event%3Apush)

A client and a server for HTTP/2. With HTTP/1.1, each request that runs at the
same time needs a connection of its own. With HTTP/2, all of them share one
connection, and their headers are compressed.

The requests, answers and entities are those of
[Zinc](https://github.com/svenvc/zinc), which every Pharo image has. A handler
that was written for `ZnServer` runs on this server without change.

## Example

A server that needs 100 ms for each answer, and a client that asks it for 50 of
them at once:

```smalltalk
server := H2Server on: 8080.
server onRequest: [ :request |
	100 milliSeconds wait.
	ZnResponse ok: (ZnEntity text: 'Hello ' , request uri lastPathSegment) ].
server start.

client := H2Client to: 'http://localhost:8080'.
answers := (1 to: 50) collect: [ :i | client getAsync: '/' , i asString ].
answers := answers collect: [ :each | each value contents ].

client close.
server stop.
answers
```

It answers `'Hello 1'` to `'Hello 50'` in a little more than 100 ms, over one
connection.

Servers on the web speak HTTP/2 over TLS. The client needs nothing more for
that, and the server needs a certificate:

```smalltalk
(H2Client to: 'https://example.com') get: '/'.
H2Server on: 8443 certificate: 'server.pem' key: 'server.key'
```

## Install

```smalltalk
Metacello new
	githubUser: 'Gabriel-Darbord' project: 'pharo-http2' commitish: 'main' path: 'src';
	baseline: 'HTTP2';
	load
```

This loads the client, the server and the tools of the inspector, without the
tests. The other groups are `client`, `server`, `hpack` (the compression of
headers alone), `TLS` (connections with TLS, for a program that speaks another
protocol), `tests`, `checks` and `all`.

TLS uses OpenSSL 3 or 1.1. The virtual machine of Pharo brings one. On Linux,
the one of the system is used first.

## When Zinc is enough

Often. Use `ZnClient` for one request after the other, and `ZnServer` for a few
clients on a network that you know. HTTP/2 is worth it when many requests run at
the same time, when an answer comes little by little, or when the other side
accepts nothing else. [HTTP/2 or Zinc](docs/zinc.md) has the measurements.

## What it does not do

- **Server push.** Browsers have removed it.
- **HTTP/3, and WebSocket over HTTP/2.**
- **HTTP/1.1 on the port of the server.** A client that knows no HTTP/2 is
  refused. Run a `ZnServer` beside it, or a proxy in front of it.
- **Redirects, cookies and proxies** in the client. `ZnClient` has them.
- [The table of the RFC](docs/rfc.md) says what else is left out.

It was not run on Windows. The code for Windows is there, but nobody has checked
it.

## Documentation

- [Client](docs/client.md): requests, bodies as streams, trailers, cancelling,
  time limits, and connections that end
- [Server](docs/server.md): handlers, bodies as streams, streams without Zinc,
  stopping, and what is different from `ZnServer`
- [TLS](docs/tls.md): certificates of servers and of clients, their renewal,
  authorities, and servers that only know HTTP/1.1
- [Limits](docs/limits.md): what a stranger can ask of your image, and the
  defaults
- [HTTP/2 or Zinc](docs/zinc.md): when HTTP/1.1 is enough, with measurements
- [Finding errors](docs/errors.md): the errors, the inspector, and the log of
  frames
- [What the RFC has](docs/rfc.md), and what this library does with it
- [How it works](docs/design.md), and where some of the code comes from
- [Tests and checks](docs/checks.md): h2spec, curl, nginx, Python, and hostile
  input
- [Changelog](CHANGELOG.md)

## License

[MIT](LICENSE)
