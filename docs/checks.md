# Tests and checks

The tests need nothing but the image. The checks run the library against other programs,
and measure it.

## Tests

Load the group `tests`, then run the packages `HTTP2-HPACK-Tests` and `HTTP2-Tests` in the
test runner. They use servers in the same image only, and files that they make themselves.

## Checks

```sh
checks/run.sh                    # all of them, on Pharo 14
PHARO=130 checks/run.sh h2spec   # one of them, on Pharo 13
```

It runs on Linux, on macOS, and on Windows in Git Bash. The head of [the script](../checks/run.sh) says which programs
it needs and what can be set. It downloads the newest image of that Pharo, loads this
checkout, and starts the client and the server as two processes. It ends with an error when
one check fails, and then says where the logs are.

| Check | What it does |
| --- | --- |
| `hpack` | Reads the cases of [hpack-test-case](https://github.com/http2jp/hpack-test-case), which several other programs wrote. Then Python's `hpack` reads what Pharo writes. |
| `h2spec` | Runs [h2spec](https://github.com/summerwind/h2spec) against the server, in strict mode, with TLS and without. No case may fail or be left out. |
| `peers` | Uses the server with `curl` (nghttp2) and Python's `httpx`. Both speak HTTP/2 and HTTP/1.1 on the same ports, and have to get the same answers. |
| `nginx` | Uses the client with nginx: files in both directions, a server that ends the connection every 100 requests, and one that only knows HTTP/1.1. |
| `random` | Exchanges random messages with Python's `h2`, as client and as server, with TLS and without. |
| `hostile` | Sends broken bytes and known attacks to the server, and broken answers to the client. |
| `timing` | Compares HTTP/2 with Zinc, see [HTTP/2 or Zinc](zinc.md). |
| `memory` | Sends many requests and looks at the memory of both sides ten times. |

Three more run only when they are named. `sites` needs the Internet:

| Check | What it does |
| --- | --- |
| `tests` | Runs the tests of the image. |
| `sites` | Asks the client and the `curl` of the system about 100 known sites and the bad certificates of [badssl.com](https://badssl.com). Both have to trust the same ones. [The list](../checks/sites.txt) gives the reason for each difference, and one without a reason is a failure. |
| `trust` | Adds an authority to the system, distrusts it and removes it again, and looks each time whether the client accepts a server of that authority. It changes whom the computer trusts, so it runs only in CI, on Windows. macOS lets nobody change that without a dialog, so this is not checked there. |

The versions of h2spec, nginx, the Python packages and the test cases are pinned in the
scripts. Nothing of them is in this repository.

### Random exchanges

A body has between no byte and 10 MB, as often a small size as a large one. The windows of
both sides go from one byte to a megabyte. Half of the requests have trailers. Some are
cancelled by the client, and some are ended by the server in the middle. All others must
come back with the same bytes, headers and trailers.

`SEED` begins the random numbers, and `EXCHANGES` says how many. The time at which things
happen is not the same in each run, so a failure may not come again with the same seed.

### Hostile input

Most connections begin with a correct conversation, in which some bytes are changed, left
out or added. Some speak HTTP/1.1. One of ten does that to the bytes of TLS. After all of them, the server must
still answer, and hold no connection, no stream and no process of them.

Then come the attacks in the table of [Limits](limits.md). Each must end with the end of its
connection, and another client must be served meanwhile. A connection that only announces
large bodies breaks no rule, so it stays, and another client must still get its body through.

The other direction has a server that gives the client broken answers. Each request must end
with an answer or an `H2Error`.

## In CI

CI runs the tests and all checks on Linux, for each version of Pharo that the README names.
On Windows it runs the tests for the same versions, and the checks that depend on the system. On
macOS it runs the tests. The check `sites` runs on both. It and the jobs for Pharo 15, the
development version, do not hold a merge, because something else than this repository can
break them.
