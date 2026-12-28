# Limits

The other side of a connection is a stranger. It can send anything, or nothing at all. So
everything that it can fill has a limit, and every wait has an end. Reaching a limit ends
the stream or the connection, never the image.

```smalltalk
server := H2Server on: 8080.
server limits
	maximumConnections: 50;
	maximumStreams: 20;
	maximumHeaderListSize: 16384
```

`H2Client>>limits` answers the same object without the values of the server. Changes count
for the next connection. The class comments of `H2Limits` and `H2ServerLimits` say what
each one means.

## Defaults

What the other side can fill:

| Limit | Default | When it is reached |
| --- | --- | --- |
| `maximumStreams` | 100 | the stream is refused |
| `maximumHeaderListSize` | 65,536 bytes | the stream ends, or the client gets the answer of `H2Server>>largeHeadersAnswer:` |
| `maximumContinuations` | 64 frames for one block of headers | the connection ends |
| `maximumSettings` | 32 entries in one SETTINGS frame | the connection ends |
| `streamWindow` | 262,144 bytes | the other side has to wait; the connection or the stream ends if it does not |
| `connectionWindow` | 1,048,576 bytes | the same |
| `sendBufferSize` | 65,536 bytes for each stream | your process that writes waits |

What the other side can do now and then, but not all the time:

| Limit | Default | When it is reached |
| --- | --- | --- |
| `nuisances` | 1000 at once, then 100 in each second (`nuisancesPerSecond`) | the connection ends |
| `smallFrames` | 10,000 at once, then 1000 in each second (`smallFramesPerSecond`) | the connection ends |

How long it can take:

| Limit | Default | When it is reached |
| --- | --- | --- |
| `handshakeSeconds` | 10 | the connection ends |
| `transferSeconds` | 20, for the rest of a frame | the connection ends |
| `stallSeconds` | 120 with too little progress, see below | the stream ends when its window lets too little go or its body comes too slowly, the connection when the network takes too little |
| `stallBytes` | 16,384 bytes on the server, one byte on the client: what is enough progress in `stallSeconds` | |
| `keepAliveSeconds` | 60 on the server, 15 on the client; then a PING asks | |
| `keepAliveAnswerSeconds` | 20, for the answer to that PING | the connection ends |
| `idleSeconds` | 300 without a stream | the connection ends |

A client has to take at least `stallBytes` of the answers in each `stallSeconds`, or all
that waits for it. All streams of a connection count together, except one whose own window
is closed: that one counts alone. A client also has to send as much of a body that the
server keeps whole. So one byte now and then does not hold the memory of the server.
After `streamsBodies: true` every byte of a body is enough, because the handler can talk
with its client for a long time.

`stallSeconds` is long for a reason. The system keeps hundreds of kilobytes on their way to
a slow reader. It can take nothing more from the server for a minute, although the other
side reads all the time. For the same reason the answer to a PING gets `stallSeconds` when
much was sent before it. So a client that reads 10 KB in each second keeps its connection.
One that reads less than about 4 KB in each second can still look like one that has gone.
Raise `stallSeconds` when you have such clients.

Only for a server, in `H2ServerLimits`:

| Limit | Default | When it is reached |
| --- | --- | --- |
| `maximumConnections` | 256 | the new connection is closed |
| `maximumBodyBytes` | 268,435,456 bytes, the bodies of all requests together | a new request with a body is refused and can be sent again later; one whose body is coming gets 503 |
| `maximumConnectionBodyBytes` | a quarter of `maximumBodyBytes`, the bodies of one connection | the same; a body that is larger gets 413 |
| `stopSeconds` | 10 | `stop` ends what still runs |

The length that a client announces counts for its own connection only. The others lose room
only for bytes that have come. A compressed body stays packed, and counts so, until all of it has
come. Then it counts with what it becomes, until its request is over. After
`streamsBodies: true` only the bytes that wait for the handler count, and a stream whose
bytes find no room ends.

The limits of Zinc work too: `maximumEntitySize:` for the body of one request, and
`maximumNumberOfDictionaryEntries:` for the number of headers.

## With HTTP/1.1

The same limits hold for a client of the server that speaks HTTP/1.1. Some of them look
different there:

- A connection has one request at a time. But a handler can go on after its answer, and counts for
  `maximumStreams` until it ends. The next request then waits, where HTTP/2 refuses it.
- `maximumConnections` counts the connections of both protocols together.
- Where HTTP/2 refuses a stream, the client gets 503, and the connection ends.
- `maximumHeaderListSize` counts the lines as they come, those for the connection too, with
  32 bytes more for each. Then it counts the headers that the same request has in HTTP/2. When
  one of the two is too large, the client gets 431, or the answer of `largeHeadersAnswer:`.
- `streamWindow` says how much of a body waits for its handler. The server reads no more then.
- `handshakeSeconds` is the time until the first request is asked for, `transferSeconds` the time
  for the rest of its headers, and `idleSeconds` the time between two requests. A request that
  waits for the handler of the one before does not count as silence.
- There is no PING, so `keepAliveSeconds` has no meaning.
- A body can come in chunks of one byte, as it can come in DATA frames of one byte. No limit
  ends such a body: it takes no memory. A connection that sends without a pause stops reading now
  and then, so the handlers of the other clients get their turn.

## Known attacks

| Attack | What stops it |
| --- | --- |
| Streams that are opened and cancelled at once ([CVE-2023-44487](https://nvd.nist.gov/vuln/detail/CVE-2023-44487)) | `nuisances`. A handler that still runs counts for `maximumStreams` even after its stream was cancelled |
| Mistakes that make the server cancel the streams ([CVE-2025-8671](https://nvd.nist.gov/vuln/detail/CVE-2025-8671)) | the same |
| Headers that never end ([CVE-2024-27316](https://nvd.nist.gov/vuln/detail/CVE-2024-27316)) | `maximumContinuations`, and the size of a block |
| A few bytes that stand for many headers ([CVE-2016-6581](https://nvd.nist.gov/vuln/detail/CVE-2016-6581)) | `maximumHeaderListSize`, counted while the block is read |
| Tiny windows ([CVE-2019-9511](https://nvd.nist.gov/vuln/detail/CVE-2019-9511)) | `smallFrames` |
| WINDOW_UPDATE frames without an end | `nuisances`, after ten of them for each stream and each DATA frame that was sent |
| Floods of PING, SETTINGS, RST_STREAM, PRIORITY and empty DATA ([CVE-2019-9512](https://nvd.nist.gov/vuln/detail/CVE-2019-9512), [9513](https://nvd.nist.gov/vuln/detail/CVE-2019-9513), [9515](https://nvd.nist.gov/vuln/detail/CVE-2019-9515), [9518](https://nvd.nist.gov/vuln/detail/CVE-2019-9518)) | `nuisances`. One PING for each DATA frame that was sent is free, for some clients measure the network so |
| SETTINGS frames full of entries ([CVE-2020-11080](https://nvd.nist.gov/vuln/detail/CVE-2020-11080)) | `maximumSettings`, and `nuisances` for those that move the windows of all streams |
| Changes of the keys of TLS without an end | the records without data are counted. A connection with too many of them ends |
| Requests that a proxy and this server would read in two ways ("request smuggling") | the server refuses what is not clear, and closes the connection |
| Answers that nobody reads ([CVE-2019-9517](https://nvd.nist.gov/vuln/detail/CVE-2019-9517)) | `sendBufferSize`, `stallSeconds` and `stallBytes` |
| Large bodies that are announced and never come | `maximumConnectionBodyBytes` |
| Silence, or one byte now and then | the times above, and `stallBytes` |
| A small compressed body that becomes a large one | `maximumEntitySize:`, and it is unpacked only once it is complete |

`checks/run.sh hostile` runs these attacks against the server, see [Checks](checks.md).

## How much memory

The limits multiply. This is the most that strangers can make a server hold, beside what
your handlers hold:

- the bodies of requests: `maximumBodyBytes`, and what is on its way. Several connections
  together can still fill it. They have to send these bytes, and go on with `stallBytes`
  in each `stallSeconds`. A compressed body takes more than was sent, but only while its
  handler runs. Requests with a body are refused until there is room again;
- the answers that nobody reads: `maximumConnections` × `maximumStreams` ×
  `sendBufferSize`. With the defaults that is more than one gigabyte. A client that takes
  nothing holds its part for `stallSeconds`. One that takes `stallBytes` in each
  `stallSeconds` holds it until it has everything.

A server that is open to everybody should have lower limits than the defaults, or a proxy
in front of it. `maximumStreams` is the first one to lower. An `H2Client` that wants more
streams at the same time waits for a place, as long as the server does something for its
other requests, see [its `timeout:`](client.md).
