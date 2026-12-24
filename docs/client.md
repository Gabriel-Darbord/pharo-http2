# The client

An `H2Client` speaks with one server. All its requests share one connection, from
however many processes they come.

The examples on this page use this server, so that you can run them:

```smalltalk
server := H2Server on: 8080.
server onRequest: [ :request |
	ZnResponse ok: (request hasEntity
		ifTrue: [ request entity ]
		ifFalse: [ ZnEntity text: 'Hello' ]) ].
server start.
client := H2Client to: 'http://localhost:8080'
```

## Requests

```smalltalk
client get: '/items'.
client post: '/items' contents: 'some text'.
client put: '/items/1' contents: #[ 1 2 3 ].
client delete: '/items/1'.
client head: '/items'
```

Each of them waits for the whole answer, a `ZnResponse`. A status such as 404 is an
answer and not an error. The body is a `String`, a `ByteArray` or any `ZnEntity`.

Any `ZnRequest` will do. Its URL has to name the server of this client:

```smalltalk
request := client request: #POST path: '/items' contents: (ZnEntity json: '{}').
request headers at: 'X-Tenant' put: 'blue'.
client execute: request
```

`headerAt:put:` sets a header for all requests:

```smalltalk
client headerAt: 'Authorization' put: 'Bearer abc'
```

## Many at the same time

The messages that end in `Async:` answer at once, with an `H2Exchange`. Its message
`value` waits for the answer, or signals the error.

```smalltalk
exchanges := (1 to: 50) collect: [ :i | client getAsync: '/items/' , i asString ].
exchanges collect: [ :each | each value contents ]
```

The server says how many streams it accepts at the same time. When you ask for more,
the others wait in their order.

You can also use one client from many processes. They do not wait for each other.

## Bodies as streams

`response` waits only for the headers of the answer. Its entity is then a
`ZnStreamingEntity`, and who reads it gets the body piece by piece. Memory holds only
what fits in the window, see [Limits](limits.md). Use `response` or `value` for an
exchange, not both.

```smalltalk
exchange := client postAsync: '/items' contents: (ByteArray new: 1000000).
stream := exchange response entity stream.
total := 0.
[ stream atEnd ] whileFalse: [ total := total + (stream next: 10000) size ].
total
```

To send a body that is not known before, use an `H2WritingEntity`. Its block writes
while the request is on its way. `flush` sends what was written so far.

```smalltalk
entity := H2WritingEntity type: 'application/octet-stream' writing: [ :out |
	1 to: 3 do: [ :i |
		out nextPutAll: ('line ' , i asString , String lf) utf8Encoded; flush ] ].
(client post: '/items' contents: entity) contents
```

A body that is a file or a stream works too, with `ZnStreamingEntity`. Such a body can
be read only once, so its request is never sent a second time.

## Trailers

Trailers are headers that come after the body. A block makes those to send, and runs once
the body is written. `trailers` answers those of the server. Read the body first. The
server of this page sends none, so the answer is empty.

```smalltalk
exchange := client exchangeFor: (client request: #POST path: '/items' contents: 'some text').
exchange trailers: [ { 'x-checksum' -> '90150983' } ].
exchange start.
exchange value.
exchange trailers
```

## Cancelling and time limits

```smalltalk
exchange := client getAsync: '/items'.
exchange cancel
```

The server learns that nobody needs the answer. Who waits for it gets an
`H2StreamEnded`. The other requests go on.

```smalltalk
client timeout: 10.
client timeLimit: 60
```

- `timeout:` is how many seconds the server can do nothing while you wait for it. It is
  also the time to connect. A request that waits because the server allows no more streams
  has it too. Its time begins again each time the server does something for another
  request of the same connection, so a long answer can make it wait for long. Use
  `timeLimit:` for a hard limit.
- `timeLimit:` is for a whole exchange, from its start to the end of its answer. There
  is none unless you set it. An exchange can also have its own, with
  `H2Exchange>>timeLimit:` before `start`.

Both signal an `H2Timeout`. `nil` means no limit.

## When the connection ends

A server can end a connection at any time, and many do after some number of requests.
The next request makes a new connection.

Requests that were on their way are sent again by themselves in two cases:

- the server says that it did nothing with them;
- they got no answer, and their method can be repeated without harm: GET, HEAD, PUT,
  DELETE, OPTIONS and TRACE.

Otherwise you get an `H2StreamEnded`. Its message `isUnprocessed` says whether the
server surely did nothing. A body that can be read only once is never sent again, and a
request is sent in vain at most five times. A request is sent again when somebody asks
for its `value` or `response`.

`close` lets the requests on their way finish. `closeNow` does not. A client that is
closed connects again with its next request.

```smalltalk
client close.
server stop
```

## Without TLS

The scheme `http` stands for HTTP/2 without TLS. The client starts with HTTP/2 at once
and does not ask whether the server knows it. Use it for a server that you know. For
servers with `https` see [TLS](tls.md).

## What it does not do

It follows no redirect, keeps no cookies and uses no proxy. A body that the server
compresses with gzip is read as with `ZnClient`.
