# TLS

With `https`, client and server agree on HTTP/2 while TLS begins (ALPN,
[RFC 7301](https://www.rfc-editor.org/rfc/rfc7301)). TLS 1.2 is the oldest version that
is accepted, with the ciphers that HTTP/2 allows.

The library calls OpenSSL itself, because the TLS classes of Pharo do not offer ALPN. It
takes OpenSSL 3 or 1.1. On Linux it takes the one of the system first, because the system
keeps it up to date.

All files are PEM. They are read when they are first needed, and again when they have
changed. So you can renew a certificate while the image runs. A change is seen by the
time and the size of the file: two changes in the same second with the same size look
like one.

## The client

A server is accepted when its certificate comes from an authority that the system
trusts, is valid today, and names the host of the URL.

For a server with an authority of its own, give the file:

```smalltalk
client := H2Client to: 'https://localhost:8443'.
client tlsSettings certificateAuthoritiesFile: 'authority.pem'
```

- `certificateFile:keyFile:` is the certificate that the client shows, when the server
  asks for one.
- `serverName:` is the name to expect, when you reach the server by another one.
- `acceptAnyServerCertificate` turns the check off. Then anybody on the way can read and
  change what is sent. A server with a certificate of its own does not need it: give
  that certificate to `certificateAuthoritiesFile:`.

The authorities of the system are those of `SSL_CERT_FILE` and `SSL_CERT_DIR`, if set.
Otherwise they are those of the usual file on macOS and Linux, and of the certificate
store on Windows. The Windows part has never been run.

## The server

```smalltalk
server := H2Server on: 8443 certificate: 'server.pem' key: 'server.key'
```

The first file has the certificate of the server, then those between it and its
authority. For a key with a password:

```smalltalk
server tlsSettings: (H2ServerTLSSettings new
	certificateFile: 'server.pem' keyFile: 'server.key' password: 'secret';
	yourself)
```

A wrong file is an error of `start`. Later, when new files cannot be used, the server
goes on with the old ones.

To try a server on your own machine, make a certificate for it. Then give `server.pem`
to `certificateAuthoritiesFile:` of the client:

```sh
openssl req -x509 -newkey rsa:2048 -nodes -days 30 -subj /CN=localhost \
	-addext subjectAltName=DNS:localhost -keyout server.key -out server.pem
```

The server does not ask clients for a certificate, and it has one certificate for all
names. Put a proxy in front of it when you need more.

## Servers that only know HTTP/1.1

The client signals `H2NotSupported`:

```smalltalk
[ (H2Client to: 'https://example.com') get: '/' ]
	on: H2NotSupported
	do: [ :error | ZnClient new get: 'https://example.com/' ]
```

Or ask it to use HTTP/1.1 with such a server:

```smalltalk
client := H2Client to: 'https://example.com'.
client fallBackToZinc.
client get: '/'
```

It then writes and reads the messages with Zinc, over the same kind of TLS and with the
same check of the certificate. It remembers what the server knows. Each request has a
connection of its own, so many requests at once open many connections. Trailers are not
sent. When you read the body as a stream, close that stream at the end.

It uses HTTP/1.1 too when the server refuses a request with `HTTP_1_1_REQUIRED`, and when
a server without TLS answers with HTTP/1.1.
