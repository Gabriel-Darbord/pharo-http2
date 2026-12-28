#!/usr/bin/env -S uv run --script
# /// script
# requires-python = ">=3.10"
# dependencies = ["httpx[http2]==0.29.0", "h2==4.4.1"]
# ///
"""Uses an H2CheckServer with httpx, as an application would.

    httpx_client.py PLAIN_PORT TLS_PORT CERTIFICATE

It speaks HTTP/2, then HTTP/1.1 with the same ports. It ends with an error when an answer is
not the one expected, or came over the other protocol.
"""

import asyncio
import os
import ssl
import sys

import httpx


async def check(url, version, **options):
    is_new = version == "HTTP/2"
    async with httpx.AsyncClient(base_url=url, http1=not is_new, http2=is_new, timeout=30, **options) as client:

        async def ask(method, path, **more):
            response = await client.request(method, path, **more)
            assert response.http_version == version, response.http_version
            assert response.status_code == 200, response.status_code
            return response

        assert (await ask("GET", "/")).text == "Hello"
        head = await ask("HEAD", "/bytes/1000")
        assert head.content == b"" and head.headers["content-length"] == "1000"
        # Over HTTP/1.1 it reads nothing before it has sent all, and /echo reads no more then.
        for size in (0, 1, 16384, 65535, 65536, *([10_000_000] if is_new else [])):
            body = os.urandom(size)
            answer = await ask("POST", "/echo", content=body, headers={"x-size": str(size)})
            assert answer.content == body and answer.headers["x-size"] == str(size), size
        answers = await asyncio.gather(*(ask("GET", f"/bytes/{size}") for size in range(500)))
        assert [len(each.content) for each in answers] == list(range(500))
    print(f"httpx {httpx.__version__}, {url.split(':')[0]}, {version}: GET, HEAD, POST up to {size / 1e6:.2g} MB, 500 requests at the same time")


async def main(plain, secure, certificate):
    for version in "HTTP/2", "HTTP/1.1":
        await check(f"http://127.0.0.1:{plain}", version)
        await check(f"https://localhost:{secure}", version, verify=ssl.create_default_context(cafile=certificate))


if __name__ == "__main__":
    asyncio.run(main(*sys.argv[1:]))
