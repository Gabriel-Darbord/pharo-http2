# HTTP/2 or Zinc

Every Pharo image has Zinc, which speaks HTTP/1.1. This page says when that is enough.
`H2Server` speaks HTTP/1.1 too, so a server does not have to choose for its clients.

## What the difference is

A connection of HTTP/1.1 carries one request at a time. The next request waits until the
answer has come, or takes another connection. A connection of HTTP/2 carries many requests
at the same time.

So the time that a server needs for one answer decides. When it is short and the requests
come one after the other, HTTP/2 brings nothing. When requests wait for a database or for
another service, they can wait together.

## Measurements

1000 small requests to a server that needs 20 ms for each. Client and server are two images
on the same computer, without TLS.

| 1000 requests, 20 ms each | Connections | Seconds |
| --- | --- | --- |
| HTTP/2 | 1 | 0.38 |
| HTTP/1.1 (Zinc) | 1 | 32.15 |
| HTTP/1.1 (Zinc) | 6 | 5.02 |
| HTTP/1.1 (Zinc) | 30 | 1.03 |

This was Pharo 14 on a Mac with an ARM processor. The server allows 100 requests at the
same time on one connection, which is its default. To measure on your computer:

```sh
checks/run.sh timing memory
```

`memory` sends 100,000 requests and shows the memory of client and server ten times. In the
same run it stayed at 81 MB on both sides, which is the size of the image.

## Use Zinc when

- your program sends one request after the other,
- the clients of your server are few, or a proxy such as nginx stands in front of it: nginx
  speaks HTTP/2 to the browsers and HTTP/1.1 to your image,
- you need redirects, cookies or a proxy in the client: `ZnClient` has them,
- your server changes to another protocol, such as WebSocket.

## Use HTTP/2 when

- many requests to the same server run at the same time,
- the other side limits the number of connections, or each connection costs much, as with TLS
  to a server far away,
- an answer comes little by little, or goes both ways at the same time,
- you need trailers,
- the other side accepts nothing else.

## Both

`H2Client` can use Zinc for a server that only knows HTTP/1.1, when you ask for it, see
[TLS](tls.md). A handler written for `ZnServer` runs on `H2Server` without change, and answers
clients of [both protocols](server.md#http2-and-http11-on-one-port) on one port.
