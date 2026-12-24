# The server

`H2Server` is a Zinc server that speaks HTTP/2. The delegates, the authenticators, the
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

A client can try it with `curl --http2-prior-knowledge http://localhost:8080/`. Browsers
speak HTTP/2 only over TLS, and need a server with a certificate, see [TLS](tls.md).

## Handlers

Each request runs in a process of its own. So a slow handler does not hold the others,
not even those of the same connection. A handler that uses an object together with
others has to protect it, as with `ZnMultiThreadedServer`.

When a client cancels a request, its handler runs until it reads or writes the next
time, or until it ends. It counts for the limit of streams all that time. A handler that
never ends stays for ever: the library cannot know that it is stuck.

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

- A client that speaks HTTP/1.1 is refused.
- The option `reader:` has no effect. Use `streamsBodies:`.
- A request says `HTTP/1.1` as its version, for Zinc has no name for HTTP/2.
- The headers of HTTP/1.1 that concern a connection, such as `Connection` and
  `Transfer-Encoding`, are left out of the answers.
- A handler cannot answer a status below 200. The server sends 100 by itself when the
  client waits for it and somebody reads the body.
- When a request has the same header twice with equal values, Zinc keeps one of them.
- `maximumEntitySize:` counts for the body of one request. `H2ServerLimits` adds a limit
  for the bodies of all requests together.
- The log events of Zinc do not show the size of an answer.
- At its start, the server makes the table of semaphores of the virtual machine larger,
  because each connection needs three of them.
