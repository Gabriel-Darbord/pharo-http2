# TLS

With `https`, client and server agree on HTTP/2 while TLS begins (ALPN,
[RFC 7301](https://www.rfc-editor.org/rfc/rfc7301)). TLS 1.2 is the oldest version that
is accepted, with the ciphers that HTTP/2 allows.

The library calls OpenSSL itself, because the TLS classes of Pharo do not offer ALPN. It
takes OpenSSL 3 or 1.1:

- On Linux, the one of the system first, because the system keeps it up to date.
- On Windows, OpenSSL 3 when it is beside the virtual machine or installed in
  `C:\Program Files`. Else the one that the virtual machine brings.

All files are PEM. They are read when they are first needed, and again when they have
changed. So you can renew a certificate while the image runs. A change is seen by the
time, the size and the number (inode) of the file. Only a file that is written again in its
own place, in the same second and with the same size, looks unchanged.

A certificate and its key can also come from memory, for example from a vault:

```smalltalk
settings certificatePem: aString keyPem: anotherString
```

Both sides know these messages. The next section says where a secret stays.

## Keys and passwords in an image

An image that is saved writes all its objects to a file. So take care of what they hold:

- The password of `certificateFile:keyFile:password:` is one of these objects.
- A key from `certificatePem:keyPem:` is not. It is in the memory of OpenSSL.
- A password in an `H2TLSSecret` is not either:

```smalltalk
settings
	certificateFile: 'server.pem'
	keyFile: 'server.key'
	secret: (H2TLSSecret from: password)
```

After the image was started again, give such a key or secret again. Until then the
settings signal an `H2TLSError` that says so. The string that you gave is still yours: do not
keep it.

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

### Whom the system trusts

When you give no file, the system decides:

- **Linux**: OpenSSL checks the certificate, with the file of authorities that the system
  keeps.
- **macOS**: macOS itself checks it, as it does for Safari. So the keychain counts: an
  authority that you or your administrator added is trusted, and one that you distrust is
  refused. macOS also refuses a certificate that it knows to be revoked.
- **Windows**: Windows itself checks it, as it does for Edge. So its certificate store counts,
  with what you or your administrator trust and distrust. Windows also asks whether the
  certificate was revoked. When it cannot find out, the certificate is accepted.
- **`SSL_CERT_FILE` and `SSL_CERT_DIR`** come first everywhere. When one of them is set,
  OpenSSL checks the certificate with the authorities that it names.

The rules for the name of the server are the same on all systems. Only the alternative names
of the certificate count, and a star stands for one whole part of a name.

macOS and Windows can use the network before they answer, for example to fetch a certificate that
the server did not send. The image goes on meanwhile. The time counts for the time limit of the
connection.

They check before any data goes to the server. A server that is refused sees a connection
that ends, and does not hear why. With TLS 1.3 it has not seen the certificate of your client
either. With TLS 1.2 it has, if you gave one. With a file of authorities, OpenSSL checks earlier
in the handshake, and tells the server why.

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

A wrong file is an error of `start`.

Clients that only know HTTP/1.1 are served too, see
[the server](server.md#http2-and-http11-on-one-port).

### Renewing the certificate

Replace the two files while the server runs. It looks at them every second, and waits until
they no longer change. New connections then get the new certificate. Those that are open keep
the old one. A change by a message to `tlsSettings` counts for the next connection.

When the new files cannot be used, the server goes on with the old ones and tells why:

```smalltalk
server onCertificateError: [ :error | Transcript show: error messageText; cr ]
```

`reloadCertificate` reads the files at once. It signals an `H2TLSError` when they cannot be
used, and the server keeps what it has.

### Certificates of clients

A server can ask its clients for a certificate:

```smalltalk
settings := H2ServerTLSSettings new
	certificateFile: 'server.pem' keyFile: 'server.key';
	requireClientCertificatesOf: 'authorities-of-clients.pem';
	yourself.
server := H2Server on: 8443.
server tlsSettings: settings.
server onRequest: [ :request |
	ZnResponse ok: (ZnEntity text: H2CurrentStream value clientCertificate subject) ]
```

- `requireClientCertificatesOf:` lets only clients connect that show a certificate of these
  authorities.
- `askForClientCertificatesOf:` also lets clients connect that show none.
  `clientCertificate` is then `nil`, and the handler decides.
- `requireClientCertificatesOfPem:` and `askForClientCertificatesOfPem:` take the text of the
  authorities instead of a file.

An `H2TLSCertificate` has the `subject`, the names (`dnsNames`, `uris`, `emailAddresses`,
`ipAddresses`), the `fingerprint`, and the certificate itself as `bytes`. When the authority
signs for others too, check the name. It is not enough that there is a certificate.

Such a server gives no tickets to continue an earlier TLS session. So each connection shows
its certificate again, and an authority that you take away counts at once for new
connections.

### Stronger keys only

```smalltalk
settings securityLevel: 2
```

This is the security level of OpenSSL. With 2, RSA keys have at least 2048 bits, and nothing
is signed with SHA-1. Without it, the level is the one that OpenSSL was built with.

### Failed handshakes

Nobody is told when a client cannot begin TLS, because strangers can cause as many such
errors as they like. To find out why your own client fails:

```smalltalk
server onHandshakeError: [ :error :connection |
	Transcript show: error messageText; cr ]
```

### Trying it

To try a server on your own machine, make a certificate for it. Then give `server.pem`
to `certificateAuthoritiesFile:` of the client:

```sh
openssl req -x509 -newkey rsa:2048 -nodes -days 30 -subj /CN=localhost \
	-addext subjectAltName=DNS:localhost -keyout server.key -out server.pem
```

The server has one certificate for all names. Put a proxy in front of it when you need more.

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

## TLS without HTTP/2

The group `TLS` loads only the packages `HTTP2-TLS` and `HTTP2-Transport`. A program that
speaks another protocol can use them:

```smalltalk
transport := H2TLSTransport
	connectTo: 'pharo.org'
	port: 443
	settings: H2ClientTLSSettings new
	speaking: 'http/1.1'
	within: 10.
request := ('GET / HTTP/1.1' , String crlf , 'Host: pharo.org' , String crlf , String crlf) asByteArray.
transport send: request count: request size within: 10.
buffer := ByteArray new: 16384.
[ (count := transport receiveInto: buffer startingAt: 1) = 0 and: [ transport isOpen ] ]
	whileTrue: [ transport waitForInput: 1000 ].
transport close.
(buffer first: count) asString
```

`receiveInto:startingAt:` never waits. It answers 0 when no data has come yet. TLS also sends
messages of its own, so ask again after `waitForInput:`. For a transport of
your own, an `H2TLSSession` only turns bytes into other bytes, and knows no network.
