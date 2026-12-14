"""Assemble a source-only command fixture; never launches a runtime or compiler."""
import argparse
import hashlib
import json
from pathlib import Path


def main():
    here = Path(__file__).resolve().parent
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--source", type=Path, default=here / "Sources/HanlinLinuxUpstreamPOC/main.swift")
    parser.add_argument("--fixture", type=Path, default=here / "testdata/command-lifecycle-fixture.swift")
    parser.add_argument("--output", type=Path, required=True)
    args = parser.parse_args()
    source = args.source.read_bytes()
    text = source.decode("utf-8")
    begin = "private func seconds("
    end = "\n@main struct HanlinLinuxUpstreamPOC"
    if text.count(begin) != 1 or text.count(end) != 1:
        raise ValueError("Expected the exact original helper source boundaries")
    first, last = text.index(begin), text.index(end)
    if first >= last:
        raise ValueError("Original helper source boundaries are out of order")
    helpers = text[first:last]
    if helpers.count("private actor Bytes") != 1 or helpers.count("private func command(") != 1:
        raise ValueError("Expected the original Bytes and command helpers")
    fixture = args.fixture.read_bytes()
    placeholder = "// ORIGINAL_HELPERS_INSERTION_POINT"
    template = fixture.decode("utf-8")
    if template.count(placeholder) != 1:
        raise ValueError("Expected one fixture insertion point")
    assembled = template.replace(placeholder, helpers).encode("utf-8")
    with args.output.open("xb") as stream:
        stream.write(assembled)
    print(json.dumps({
        "source_sha256": hashlib.sha256(source).hexdigest(),
        "helpers_sha256": hashlib.sha256(helpers.encode("utf-8")).hexdigest(),
        "helpers_bytes": len(helpers.encode("utf-8")),
        "fixture_sha256": hashlib.sha256(fixture).hexdigest(),
        "assembled_sha256": hashlib.sha256(assembled).hexdigest(),
        "assembled_bytes": len(assembled),
        "output": str(args.output),
        "compiler_started": False,
        "engine_started": False,
    }, sort_keys=True))


if __name__ == "__main__":
    main()
