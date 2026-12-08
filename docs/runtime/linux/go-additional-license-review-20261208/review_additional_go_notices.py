#!/usr/bin/env python3
"""Compare four authenticated source archives without invoking Go or executing code."""
import argparse
import collections
import hashlib
import json
import pathlib
import re
import zipfile

PATTERNS = [
    "permission is hereby granted", "permission to use", "redistribution and use",
    "spdx-license-identifier:", "gnu general public license",
    "gnu lesser general public license", "gnu affero", "public domain",
    "mozilla public license", "artistic license", "boost software license",
    "isc license", "zlib license", "lucent",
]
BINARY_SUFFIXES = (".dll", ".a", ".so", ".exe", ".dylib", ".o")


def sha(data):
    return hashlib.sha256(data).hexdigest()


def read_json(path):
    return json.loads(path.read_text())


def write_json(path, value):
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(value, indent=2, sort_keys=True) + "\n")


def checked_file(path, expected_sha, expected_bytes, limit):
    if path.is_symlink() or not path.is_file() or path.stat().st_size > limit:
        raise ValueError("invalid or oversized input: " + str(path))
    raw = path.read_bytes()
    if len(raw) != expected_bytes or sha(raw) != expected_sha:
        raise ValueError("input identity mismatch: " + str(path))
    return raw


def member_bytes(archive, row, prefix):
    name = prefix + row["path"]
    info = archive.getinfo(name)
    if info.file_size != row["bytes"] or info.file_size > 8 * 1024 * 1024:
        raise ValueError("member size drift: " + name)
    raw = archive.read(name)
    if len(raw) != row["bytes"] or sha(raw) != row["sha256"]:
        raise ValueError("member identity drift: " + name)
    return raw


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--review-root", required=True, type=pathlib.Path)
    parser.add_argument("--old-review-root", required=True, type=pathlib.Path)
    parser.add_argument("--old-artifact-root", required=True, type=pathlib.Path)
    args = parser.parse_args()
    root, old_root = args.review_root, args.old_review_root
    new = read_json(root / "archive-review.json")
    old_raw = (old_root / "archives/archive-review.json").read_bytes()
    old = json.loads(old_raw)
    old_by = {m["module"]: m for m in old["modules"]}
    if len(new["modules"]) != 4:
        raise ValueError("scope must remain the four assigned exact module versions")
    if (root / "inline-notices").exists():
        raise ValueError("refuse to replace prior notice evidence")
    comparisons, scans, notices, embedded, contributing = [], [], [], [], []
    for module in new["modules"]:
        previous = old_by[module["module"]]
        current_inventory = read_json(root / module["member_inventory_path"])
        previous_inventory = read_json(old_root / "archives" / previous["member_inventory_path"])
        current = {r["path"]: r for r in current_inventory}
        prior = {r["path"]: r for r in previous_inventory}
        if len(current) != len(current_inventory) or len(prior) != len(previous_inventory):
            raise ValueError("duplicate inventory paths")
        archive_path = root / "downloads" / (str(module["index"]) + ".zip")
        old_archive_path = args.old_artifact_root / previous["retained_archive_relative_path"]
        checked_file(archive_path, module["zip_sha256"], module["zip_bytes"], 8 * 1024 * 1024)
        checked_file(old_archive_path, previous["zip_sha256"], previous["zip_bytes"], 8 * 1024 * 1024)
        named = {r["source_path"]: r for r in module["license_files"]}
        old_named = {r["source_path"]: r for r in previous["license_files"]}
        legal = []
        for path in sorted(named.keys() | old_named.keys()):
            n, o = named.get(path), old_named.get(path)
            legal.append({"path": path, "new": n, "previous": o,
                          "same_bytes": bool(n and o and n["sha256"] == o["sha256"] and n["bytes"] == o["bytes"])})
        new_spdx = {r["path"]: r for r in module["source_spdx_headers"]}
        old_spdx = {r["path"]: r for r in previous["source_spdx_headers"]}
        spdx = []
        for path in sorted(new_spdx.keys() | old_spdx.keys()):
            n, o = new_spdx.get(path), old_spdx.get(path)
            spdx.append({"path": path, "new": n, "previous": o,
                         "same_source_bytes": bool(n and o and n["sha256"] == o["sha256"]),
                         "same_verbatim_expressions": bool(n and o and n["expressions_verbatim"] == o["expressions_verbatim"])})
        added = sorted(current.keys() - prior.keys())
        removed = sorted(prior.keys() - current.keys())
        changed = sorted(p for p in current.keys() & prior.keys() if current[p]["sha256"] != prior[p]["sha256"])
        module_id = sha((module["module"] + "@" + module["version"]).encode())[:16]
        prefix = module["module"] + "@" + module["version"] + "/"
        old_prefix = previous["module"] + "@" + previous["version"] + "/"
        found = []
        with zipfile.ZipFile(archive_path) as archive, zipfile.ZipFile(old_archive_path) as old_archive:
            for path in sorted(current):
                entry = current[path]
                raw = member_bytes(archive, entry, prefix)
                if path.lower().endswith(BINARY_SUFFIXES):
                    previous_entry = prior.get(path)
                    embedded.append({"module": module["module"], "version": module["version"],
                                     **entry, "previous_version": previous["version"],
                                     "previous_sha256": previous_entry["sha256"] if previous_entry else None,
                                     "same_bytes_as_previously_reviewed": bool(previous_entry and previous_entry["sha256"] == entry["sha256"]),
                                     "detection": "filename extension candidate; not a target selection or execution claim"})
                if path in named:
                    continue
                sample = raw[:65536]
                text = sample.decode("utf-8", errors="replace")
                matches = []
                for lineno, line in enumerate(text.splitlines(), 1):
                    patterns = [p for p in PATTERNS if p in line.lower()]
                    if patterns:
                        matches.append({"line": lineno, "text": line, "patterns": patterns})
                if path == "CONTRIBUTING.md":
                    destination = pathlib.Path("contributing-notes") / module_id / path
                    (root / destination).parent.mkdir(parents=True, exist_ok=True)
                    (root / destination).write_bytes(raw)
                    previous_entry = prior.get(path)
                    contributing.append({"module": module["module"], "version": module["version"],
                                         **entry, "retained_path": destination.as_posix(),
                                         "same_bytes_as_previously_reviewed": bool(previous_entry and previous_entry["sha256"] == entry["sha256"]),
                                         "scope": "contribution guidance; applicability of license references assessed separately"})
                if not matches:
                    continue
                found.append({"path": path, "matches": matches, "file_bytes": len(raw),
                              "file_sha256": sha(raw), "first_65536_bytes_sha256": sha(sample),
                              "scanned_bytes": len(sample)})
                end = min(len(raw), 65536)
                if path.endswith(".go"):
                    match = re.search(rb"^package\s+", sample, flags=re.MULTILINE)
                    if match and all(m["line"] <= sample[:match.start()].count(b"\n") for m in matches):
                        end = match.start()
                excerpt = raw[:end]
                previous_entry = prior.get(path)
                old_excerpt = None
                if previous_entry:
                    old_raw_member = member_bytes(old_archive, previous_entry, old_prefix)
                    old_end = min(len(old_raw_member), 65536)
                    if path.endswith(".go"):
                        match = re.search(rb"^package\s+", old_raw_member[:65536], flags=re.MULTILINE)
                        if match:
                            old_end = match.start()
                    old_excerpt = old_raw_member[:old_end]
                destination = pathlib.Path("inline-notices") / module_id / (path + ".txt")
                (root / destination).parent.mkdir(parents=True, exist_ok=True)
                (root / destination).write_bytes(excerpt)
                notices.append({"module": module["module"], "version": module["version"],
                                "source_path": path, "source_bytes": len(raw), "source_sha256": sha(raw),
                                "retained_path": destination.as_posix(), "retained_bytes": len(excerpt),
                                "retained_sha256": sha(excerpt), "retained_byte_range": [0, end],
                                "entire_file_retained": end == len(raw),
                                "previous_version": previous["version"],
                                "previous_notice_sha256": sha(old_excerpt) if old_excerpt is not None else None,
                                "same_retained_notice_bytes_as_previous": old_excerpt == excerpt,
                                "scope": "literal source prefix; not whole-module license classification"})
        scans.append({"module": module["module"], "version": module["version"], "matches": found})
        comparisons.append({"module": module["module"], "version": module["version"],
                            "previous_version": previous["version"],
                            "zip_sha256": module["zip_sha256"], "previous_zip_sha256": previous["zip_sha256"],
                            "direction": "candidate revision versus baseline" if module["index"] == 0 else "prospective original bootstrap version versus previously reviewed newer root requirement",
                            "new_member_count": len(current), "previous_member_count": len(prior),
                            "added": [current[p] for p in added], "removed": [prior[p] for p in removed],
                            "changed": [{"path": p, "new": current[p], "previous": prior[p]} for p in changed],
                            "named_legal_candidates": legal, "source_spdx_comparison": spdx})
    evidence = {"schema_version": 1,
                "old_review_commit": "2fd54ff72c0ceaa7d16f6497416f0f3a7a76c374",
                "old_archive_review_sha256": sha(old_raw),
                "scope": "four exact source versions only; no original 24-module re-audit; no build or runtime execution",
                "modules": comparisons}
    write_json(root / "delta-comparison.json", evidence)
    write_json(root / "source-notice-scan.json", {
        "scope": "case-insensitive literal phrase scan of first 65536 bytes/member; named legal candidates excluded; no complete legal text detection claim",
        "patterns": PATTERNS, "modules": scans})
    write_json(root / "inline-notices.json", {"rows": notices, "files_retained": len(notices),
               "all_retained_notice_bytes_match_previous": all(r["same_retained_notice_bytes_as_previous"] for r in notices)})
    write_json(root / "embedded-content-inventory.json", {"rows": embedded,
               "scope": "extension-selected archive members; no execution or target-selected package evidence"})
    write_json(root / "contributing-notes.json", {"rows": contributing})
    print(json.dumps({"modules": [{"module": m["module"], "added": len(m["added"]),
          "removed": len(m["removed"]), "changed": len(m["changed"]),
          "all_named_candidates_same": all(r["same_bytes"] for r in m["named_legal_candidates"]),
          "spdx_count": len(m["source_spdx_comparison"]),
          "all_spdx_sources_same": all(r["same_source_bytes"] for r in m["source_spdx_comparison"])} for m in comparisons],
          "inline_notices_retained": len(notices),
          "all_inline_notices_same": all(r["same_retained_notice_bytes_as_previous"] for r in notices),
          "binary_candidates": len(embedded),
          "changed_binary_candidates": [r["path"] for r in embedded if not r["same_bytes_as_previously_reviewed"]],
          "additional_inline_candidates": [{"module": r["module"], "path": r["source_path"]} for r in notices if r["module"] != "github.com/sagernet/sing-tun"]}))


if __name__ == "__main__":
    main()
