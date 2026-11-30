#!/usr/bin/env python3
"""Download the exact original published native inputs for a fresh App build.

The original native_artifacts module validates and downloads every catalog
record. Installation, source validation and signature verification remain the
original callers; this finite helper only retains their actual download inputs.
"""
from __future__ import annotations
import argparse
import importlib.util
import json
import os
from pathlib import Path

from original_application_test_hooks import file_ref, new_json, read_whole, require, sha


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--native-source", type=Path, required=True)
    parser.add_argument("--native-sha256", required=True)
    parser.add_argument("--catalog", type=Path, required=True)
    parser.add_argument("--catalog-sha256", required=True)
    parser.add_argument("--output", type=Path, required=True)
    args = parser.parse_args()
    require(sha(read_whole(args.native_source, 1048576)) == args.native_sha256,
            "Original native helper differs")
    require(sha(read_whole(args.catalog, 131072)) == args.catalog_sha256,
            "Exact published original catalog differs")
    spec = importlib.util.spec_from_file_location("original_full_application_native", args.native_source)
    native = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(native)
    catalog = native.load_catalog(args.catalog)
    records = catalog["artifacts"] + catalog["supportArtifacts"]
    require(catalog["state"] == "published" and len(catalog["artifacts"]) == 15
            and len(catalog["supportArtifacts"]) == 5
            and sum(row["bytes"] for row in records) == 289407168,
            "The complete exact current native publication is required")
    args.output.mkdir(mode=0o700, parents=False, exist_ok=False)
    cache, assets = args.output / "cache", args.output / "assets"
    cache.mkdir(mode=0o700)
    assets.mkdir(mode=0o700)
    rows = []
    for record in records:
        archive = native.download(record, cache)
        require(archive.stat().st_size == record["bytes"] and native.digest(archive) == record["checksum"],
                "Actual downloaded native archive differs")
        # The original preservation helper consumes flat basenames, whereas the
        # original installer consumes checksum-prefixed cache names. These are
        # two explicit names for the same immutable archive, not two downloads.
        target = assets / record["archive"]
        os.link(archive, target, follow_symlinks=False)
        require(target.stat().st_ino == archive.stat().st_ino
                and target.stat().st_dev == archive.stat().st_dev
                and target.stat().st_nlink == archive.stat().st_nlink == 2,
                "Native archive alias is not one owned immutable file")
        rows.append({"target": record["target"], "archive": str(target),
                     "cache": str(archive), "bytes": record["bytes"], "sha256": record["checksum"],
                     "links": 2, "sameInode": True})
    reference = new_json(args.output / "downloads.original.json",
        {"schema": "hanlin-original-application-native-downloads-v1",
         "status": "DOWNLOADED_ORIGINAL_INPUTS_NOT_INSTALLATION_OR_ACCEPTANCE",
         "catalog": file_ref(args.catalog, 131072), "nativeSource": file_ref(args.native_source),
         "records": rows, "logicalArchiveBytes": 289407168,
         "downloads": 20, "testsExecuted": 0, "nativeRuntimeBuilt": False})
    print(json.dumps(reference, sort_keys=True), flush=True)


if __name__ == "__main__":
    main()
