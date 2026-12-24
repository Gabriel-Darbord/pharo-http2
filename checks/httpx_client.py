#!/usr/bin/env -S uv run --script
# /// script
# requires-python = ">=3.10"
# dependencies = ["httpx[http2]==0.29.0", "h2==4.4.1"]
# ///
"""Uses an H2CheckServer with httpx, as an application would.

    httpx_client.py PLAIN_PORT TLS_PORT CERTIFICATE

It ends with an error when an answer is not the one expected, or came over HTTP/1.1.
"""

import asyncio
import os
import ssl
import sys

import httpx


async def check(url, **options):
    async with httpx.AsyncClient(base_url=url, http1=False, http2=True, timeout=30, **options) as client:

        async def ask(method, path, **more):
            response = await client.request(method, path, **more)
            assert response.http_version == "HTTP/2", response.http_version
            assert response.status_code == 200, response.status_code
            return response

        assert (await ask("GET", "/")).text == "Hello"
        head = await ask("HEAD", "/bytes/1000")
        assert head.content == b"" and head.headers["content-length"] == "1000"
        for size in (0, 1, 16384, 65535, 65536, 10_000_000):
            body = os.urandom(size)
            answer = await ask("POST", "/echo", content=body, headers={"x-size": str(size)})
            assert answer.content == body and answer.headers["x-size"] == str(size), size
        answers = await asyncio.gather(*(ask("GET", f"/bytes/{size}") for size in range(500)))
        assert [len(each.content) for each in answers] == list(range(500))
    print(f"httpx {httpx.__version__}, {url.split(':')[0]}: GET, HEAD, POST up to 10 MB, 500 requests at the same time")


async def main(plain, secure, certificate):
    await check(f"http://127.0.0.1:{plain}")
    await check(f"https://localhost:{secure}", verify=ssl.create_default_context(cafile=certificate))


if __name__ == "__main__":
    asyncio.run(main(*sys.argv[1:]))
