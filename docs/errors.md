# Finding errors

## The errors

All errors of the library are kinds of `H2Error`:

| Error | Meaning |
| --- | --- |
| `H2StreamEnded` | The request ended before its answer was complete. Its message says why. `isUnprocessed` is true when the server surely did nothing with it. |
| `H2Timeout` | The other side took too long. It is a kind of `H2StreamEnded`. |
| `H2TransportError` | There is no connection, or it was cut. |
| `H2TLSError` | TLS failed, for example because of the certificate. |
| `H2NotSupported` | The server does not speak HTTP/2. |
| `H2MalformedMessage` | The headers that you want to send break a rule of HTTP. |

## The inspector

Inspect a client, a connection, a server or one of its connections:

```smalltalk
client inspect
```

The pane `HTTP/2` shows what is known about the connection, its open streams, and its last
frames in both directions. Select streams to see only their frames. The pane stands still
until you press Refresh.

![The pane, with four open streams and the last frames](connection.png)

The same without a window:

```smalltalk
client connection recentFrames
```

Neither of them shows a header or a piece of a body.

## The log

```smalltalk
client log: H2FrameLog onTranscript.
client get: '/'
```

```
10:05:00.884674 client 1 -> HEADERS stream 1, 38 bytes, end of stream
```

An arrow to the right is a frame that this side has sent. A server has a `log:` too. A log
can also write to a file or any other stream of characters, with `H2FrameLog on:`.

Headers and bodies can hold passwords and private texts, so the log does not show them. Ask
for them when you need them:

```smalltalk
client log: (H2FrameLog onTranscript showHeaders; showBodies; yourself)
```

Headers such as `Authorization` keep their value for themselves even then.

The connection waits while the log writes. `client log: nil` turns it off.

The log events of Zinc work with the server as with `ZnServer`. They show requests and
answers, not frames.
