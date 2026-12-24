# /// script
# requires-python = ">=3.10"
# dependencies = ["hpack==4.2.0"]
# ///
"""Read the header blocks that HPACKStories>>writeEncodedTo: wrote.

    uv run checks/hpack_read.py FOLDER

Each block goes through Python's hpack, and has to give the headers of its case.
"""

import json
import pathlib
import sys

from hpack import Decoder


def check(story: pathlib.Path) -> tuple[int, int, int]:
    decoder = Decoder()
    cases = failures = size = 0
    for case in json.loads(story.read_text("utf-8"))["cases"]:
        if "header_table_size" in case:
            decoder.max_allowed_table_size = case["header_table_size"]
        expected = [pair for header in case["headers"] for pair in header.items()]
        block = bytes.fromhex(case["wire"])
        found = [(str(name), str(value)) for name, value in decoder.decode(block)]
        cases += 1
        size += len(block)
        if found != expected:
            failures += 1
            print(f"{story.name}, case {case['seqno']}: {found} is not {expected}")
    return cases, failures, size


def main() -> None:
    stories = sorted(pathlib.Path(sys.argv[1]).glob("story_*.json"))
    results = [check(story) for story in stories]
    cases, failures, size = (sum(column) for column in zip(*results))
    print(f"{cases} blocks of {len(stories)} stories, {size} bytes, {failures} failures")
    sys.exit(1 if failures or not cases else 0)


if __name__ == "__main__":
    main()
