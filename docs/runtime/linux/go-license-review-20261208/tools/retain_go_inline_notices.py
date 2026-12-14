#!/usr/bin/env python3
"""Retain exact bounded source notice prefixes from the already verified archives."""
import argparse
import hashlib
import json
import pathlib
import re
import shutil
import zipfile


def digest(data):
    return hashlib.sha256(data).hexdigest()


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--artifact-root", required=True, type=pathlib.Path)
    parser.add_argument("--review-root", required=True, type=pathlib.Path)
    args = parser.parse_args()
    root = args.review_root
    review = json.loads((root / "archives/archive-review.json").read_text())
    scan_bytes = (root / "source-notice-scan.json").read_bytes()
    scan = json.loads(scan_bytes)
    modules = {m["module"]: m for m in review["modules"]}
    output = root / "inline-notices"
    if output.exists():
        raise ValueError("refuse to replace prior notice evidence")
    output.mkdir()
    rows = []
    for group in scan["modules"]:
        module = modules[group["module"]]
        if group["version"] != module["version"]:
            raise ValueError("scan source identity drift")
        members = json.loads((root / "archives" / module["member_inventory_path"]).read_text())
        members = {f["path"]: f for f in members}
        module_id = digest((module["module"] + "@" + module["version"]).encode())[:16]
        with zipfile.ZipFile(args.artifact_root / module["retained_archive_relative_path"]) as archive:
            for finding in group["matches"]:
                relative = finding["path"]
                member = members[relative]
                if member["bytes"] > 2 * 1024 * 1024:
                    raise ValueError("notice source exceeds finite review limit")
                name = module["module"] + "@" + module["version"] + "/" + relative
                if archive.getinfo(name).file_size != member["bytes"]:
                    raise ValueError("notice source ZIP member size drift")
                raw = archive.read(name)
                if len(raw) != member["bytes"] or digest(raw) != member["sha256"]:
                    raise ValueError("notice source differs from verified module member")
                if digest(raw[:65536]) != finding["first_65536_bytes_sha256"]:
                    raise ValueError("notice scan prefix differs from original source")
                end = len(raw)
                if relative.endswith(".go"):
                    match = re.search(rb"^package\s+", raw, flags=re.MULTILINE)
                    if match:
                        end = match.start()
                elif relative.endswith((".c", ".s")):
                    match = re.search(rb"^#include\s+", raw, flags=re.MULTILINE)
                    if match:
                        end = match.start()
                excerpt = raw[:end]
                destination = pathlib.Path("inline-notices") / module_id / (relative + ".txt")
                target = root / destination
                target.parent.mkdir(parents=True, exist_ok=True)
                target.write_bytes(excerpt)
                rows.append({"module": module["module"], "version": module["version"],
                    "source_path": relative, "source_bytes": len(raw), "source_sha256": digest(raw),
                    "retained_path": destination.as_posix(), "retained_bytes": len(excerpt),
                    "retained_sha256": digest(excerpt), "retained_byte_range": [0, end],
                    "entire_file_retained": end == len(raw),
                    "scope": "exact source prefix; applicability assessed separately; no code executed"})
    reference = modules["golang.org/x/mod"]
    with zipfile.ZipFile(args.artifact_root / reference["retained_archive_relative_path"]) as archive:
        name = "golang.org/x/mod@" + reference["version"] + "/sumdb/dirhash/hash.go"
        if archive.getinfo(name).file_size > 65536:
            raise ValueError("hash implementation source exceeds finite review limit")
        raw = archive.read(name)
    (root / "tools/original-xmod-dirhash.go.txt").write_bytes(raw)
    records = {"schema_version": 1, "scan_sha256": digest(scan_bytes),
               "scope": "exact prefixes selected by the recorded bounded literal phrase scan",
               "rows": rows, "files_retained": len(rows),
               "bytes_retained": sum(r["retained_bytes"] for r in rows),
               "original_hash_implementation": {"module": "golang.org/x/mod", "version": reference["version"],
                   "path": "sumdb/dirhash/hash.go", "retained_path": "tools/original-xmod-dirhash.go.txt",
                   "bytes": len(raw), "sha256": digest(raw)}}
    (root / "inline-notices.json").write_text(json.dumps(records, indent=2) + "\n")
    for filename in ["receipt.json", "preflight.json"]:
        shutil.copyfile(args.artifact_root / filename, root / ("ci-" + filename))
    shutil.copyfile(args.artifact_root.parent / "native-download.json", root / "ci-native-download.json")
    print(json.dumps({k: records[k] for k in ("files_retained", "bytes_retained")}))


if __name__ == "__main__":
    main()
