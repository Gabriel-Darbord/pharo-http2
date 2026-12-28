# The server

`H2Server` is a Zinc server that speaks HTTP/2 and HTTP/1.1. The delegates, the authenticators, the
sessions, the options and the log events of Zinc work with it.

```smalltalk
server := H2Server on: 8080.
server onRequest: [ :request | ZnResponse ok: (ZnEntity text: 'Hello') ].
server start
```

A delegate that was written for `ZnServer` runs without change:

```smalltalk
server delegate: ZnDefaultServerDelegate new
```

A browser can open `http://localhost:8080/`, and speaks HTTP/1.1 then. Browsers speak HTTP/2
only over TLS, and need a server with a certificate, see [TLS](tls.md). Without TLS, try
HTTP/2 with `curl --http2-prior-knowledge http://localhost:8080/`.

## HTTP/2 and HTTP/1.1 on one port

The client decides what is spoken:

- With TLS, the client says in the handshake what it knows (ALPN). The server takes HTTP/2
  when it can. A client that says nothing gets HTTP/1.1. One that offers only other protocols
  is refused.
- Without TLS, a client that knows that the server has HTTP/2 begins with it. Every other one
  gets HTTP/1.1. The server ignores a request to change to HTTP/2 (`Upgrade: h2c`), and answers
  it in HTTP/1.1.

A server with TLS that runs while you load a new version of this library goes on as before.
Stop it and start it again when the old version had no HTTP/1.1.

The same handlers answer both, and the same [limits](limits.md) hold. All that this page says
is true for both, with these differences for HTTP/1.1:

- One connection has one request at a time. The next one waits for the answer.
- Trailers of an answer leave only when its body goes out in chunks. So an answer with trailers
  has no `content-length`. A client of HTTP/1.0 gets no trailers.
- There is no error for one request alone. When nothing of the answer has left, the client gets
  a status such as 503. After that, only the end of the connection can say that the answer is
  not complete.
- The server refuses a request that breaks a rule, without asking a handler: with 400, with 431
  when its headers are too large, with 501 when it has a form that is not known, and with 505 for
  another version. Then the connection ends. A client whose first line does not name HTTP gets
  no answer.
- When a client closes its side of the connection, it has gone, and its request is cancelled.
- After an answer to HTTP/1.0 the connection ends.

`H2CurrentStream value` is there for both. A handler cannot see which one the client speaks, and
does not need to.

## Handlers

Each request runs in a process of its own. So a slow handler does not hold the others. With
HTTP/2 it does not even hold those of the same connection. A handler that uses an object together with
others has to protect it, as with `ZnMultiThreadedServer`.

When a client cancels a request, its handler runs until it reads or writes the next
time, or until it ends. It counts for the limit of streams all that time. A handler that
never ends stays for ever: the library cannot know that it is stuck.

### When nobody waits for the answer

A handler with long work can ask to be told, and end at once:

```smalltalk
server onRequest: [ :request |
	| handler |
	handler := Processor activeProcess.
	H2CurrentStream value whenAbandoned: [ :reason | handler terminate ].
	10 seconds wait.
	ZnResponse ok: (ZnEntity text: 'Done') ]
```

The block runs once, in a process of its own, when the client has cancelled, when the
connection has ended, or when a time limit is over. It gets the `H2StreamEnded` that says why.
`terminate` runs the `ensure:` blocks of the handler. The block never starts after the handler
has ended. The handler has not ended while the server still writes the `ZnResponse` that the
block of `onRequest:` gave.

### Time limits

`H2CurrentStream value timeLimit: 5000` ends the stream 5000 milliseconds after it began. The
client then gets no complete answer.

To give it one, another process can end the answer:

```smalltalk
stream
	interruptWithHeaders: { HPACKHeader name: ':status' value: '504' }
	trailers: { HPACKHeader name: 'x-reason' value: 'time is over' }
```

- When nothing of the answer has left, the client gets these headers and no body. What
  `sendTogether:` still gathers has not left.
- When the answer has begun, it ends with these trailers.
- The stream is reset when the client could take a part of the answer for all of it. This is so
  without trailers, when a part of the body still waits to leave, and when the answer has a
  `content-length`.
- An answer that was already complete leaves as it is.

What the handler sends afterwards signals `H2StreamEnded`.

## Bodies as streams

A handler gets the whole body of a request, as with `ZnServer`. After
`streamsBodies: true` it starts as soon as the headers have come. The entity is then a
`ZnStreamingEntity`, and the client can send only what the handler reads.

An `H2WritingEntity` writes an answer piece by piece. When the client reads slowly, the
block waits.

This server sends back what it reads, while it still comes:

```smalltalk
server streamsBodies: true.
server onRequest: [ :request |
	ZnResponse ok: (H2WritingEntity type: 'application/octet-stream' writing: [ :out |
		request hasEntity ifTrue: [
			[ request entity stream atEnd ] whileFalse: [
				out nextPutAll: (request entity stream next: 1000); flush ] ] ]) ].
client := H2Client to: 'http://localhost:8080'.
(client post: '/' contents: 'some text') contents
```

`next: 1000` waits until 1000 bytes are here, or the body ends. Use `nextAvailable` to
get what has come so far.

## Trailers

`H2CurrentStream value` is the stream of the request that a handler works on. It has the
trailers of both sides:

```smalltalk
server streamsBodies: false.
server onRequest: [ :request |
	| stream |
	stream := H2CurrentStream value.
	stream trailersToSend: [ { 'x-had-trailers' -> stream trailers isNotNil } ].
	ZnResponse ok: (ZnEntity text: 'Hello') ].
exchange := client getAsync: '/'.
exchange value.
exchange trailers
```

## Streams without Zinc

Another protocol on top of HTTP needs no `ZnRequest` and no `ZnResponse`. A block can get
the `H2ServerStream` of each request, and do all with it:

```smalltalk
server onStream: [ :stream |
	| buffer count |
	stream sendHeaders: { HPACKHeader name: ':status' value: '200' } endStream: false.
	buffer := ByteArray new: 1000.
	[ (count := stream readInto: buffer startingAt: 1 count: 1000) > 0 ] whileTrue: [
		stream write: (buffer first: count) ].
	stream finishSendingWithTrailers: { HPACKHeader name: 'x-result' value: 'good' } ].
client := H2Client to: 'http://localhost:8080'.
(client post: '/' contents: 'some text') contents utf8Decoded
```

- The block runs as soon as the headers have come, in a process of its own. `stream request`
  has them.
- It can answer before the request ends. It can also answer with headers alone, with
  `sendHeaders:endStream: true`.
- `sendTogether:` gathers what its block sends. A small answer is then one write to the
  network and not three.
- `resetWith:` ends the stream with an error code. HTTP/1.1 ends the connection instead.
- When the block ends without a whole answer, the stream is reset.
- The delegate, the authenticator and the log of requests of Zinc take no part.

`server onStream: nil` goes back to requests of Zinc.

## Headers that are too large

A request with headers larger than `maximumHeaderListSize` is reset, and gets 431 over
HTTP/1.1. The server can also answer it, without a handler. It ignores the body and the
trailers of such a request:

```smalltalk
server largeHeadersAnswer: { HPACKHeader name: ':status' value: '431' }
```

## Stopping

```smalltalk
client close.
server stop
```

`stop` takes no new connection and no new request, and lets the running requests finish.
After the seconds of `H2ServerLimits>>stopSeconds:` it ends what is left. `stopNow` ends
all at once. A handler that sends `stop` to its own server waits for itself, so it waits
all these seconds. Fork it there.

## Limits

`server limits` says what one client, and all clients together, can ask of your image.
See [Limits](limits.md). Set them before `start`.

## What is different from ZnServer

- The option `reader:` has no effect. Use `streamsBodies:`.
- A request says `HTTP/1.1` as its version, for Zinc has no name for HTTP/2.
- The headers of HTTP/1.1 that concern a connection, such as `Connection` and
  `Transfer-Encoding`, are left out of the requests and the answers. So are those that
  `Connection` names, also among the trailers of a request. The server writes its own.
- A handler cannot answer a status below 200, so it cannot change to WebSocket. The server sends 100 by itself when the
  client waits for it and somebody reads the body.
- When a request has the same header twice with equal values, Zinc keeps one of them.
- `maximumEntitySize:` counts for the body of one request. `H2ServerLimits` adds limits
  for the bodies of one connection, and of all requests together.
- At its start, the server makes the table of semaphores of the virtual machine larger,
  because each connection needs three of them.
