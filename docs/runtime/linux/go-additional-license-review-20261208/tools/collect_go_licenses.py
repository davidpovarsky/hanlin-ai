#!/usr/bin/env python3
"""Read retained, exact Go module archives; preserve license evidence, not clearance.

This finite audit helper neither downloads dependencies nor runs/builds their code.
Archive bytes and Go h1 content digests are different identities; retain both.
The h1 algorithm is reviewed against the pinned x/mod/sumdb/dirhash source.
"""

import argparse
import base64
import datetime
import hashlib
import json
import pathlib
import re
import stat
import zipfile


MAX_ARCHIVE_BYTES = 128 * 1024 * 1024
MAX_MODULE_BYTES = 512 * 1024 * 1024
MAX_FILE_BYTES = 64 * 1024 * 1024
MAX_FILES = 30000
MAX_LICENSE_BYTES = 2 * 1024 * 1024
HEADER_BYTES = 65536
LICENSE_NAME = re.compile(
    r"(^|[._-])(licen[cs]e[sd]?|copying|copyright|notice|patents|unlicense)([._-]|$)",
    re.IGNORECASE,
)
SPDX = re.compile(r"SPDX-License-Identifier:\s*([^\r\n]+)")


def sha256_file(path):
    digest = hashlib.sha256()
    with path.open("rb") as source:
        for chunk in iter(lambda: source.read(1024 * 1024), b""):
            digest.update(chunk)
    return digest.hexdigest()


def json_write(path, value):
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(value, indent=2, ensure_ascii=False) + "\n")


def expected_modules(go_mod, go_sum):
    requirements = []
    in_require = False
    for raw in go_mod.splitlines():
        line = raw.strip()
        if line == "require (":
            in_require = True
        elif in_require and line == ")":
            in_require = False
        elif in_require and line and not line.startswith("//"):
            parts = line.split()
            if len(parts) < 2 or not parts[1].startswith("v"):
                raise ValueError("unexpected pinned require syntax")
            requirements.append({"module": parts[0], "version": parts[1],
                                 "indirect": "// indirect" in line})
    sums = {}
    for raw in go_sum.splitlines():
        module, version, digest = raw.split()
        key = (module, version)
        if key in sums:
            raise ValueError("duplicate go.sum key")
        sums[key] = digest
    if len(requirements) != 24 or len({r['module'] for r in requirements}) != 24:
        raise ValueError("this receipt is scoped to the original 24-module producer")
    for row in requirements:
        row["go_sum_h1"] = sums[(row["module"], row["version"])]
        row["go_mod_sum_h1"] = sums[(row["module"], row["version"] + "/go.mod")]
    return requirements, sums


def safe_archive(path, module, version, output):
    if not stat.S_ISREG(path.lstat().st_mode) or path.stat().st_size > MAX_ARCHIVE_BYTES:
        raise ValueError("archive is not a bounded regular file: " + str(path))
    module_id = hashlib.sha256((module + "@" + version).encode()).hexdigest()[:16]
    prefix = module + "@" + version + "/"
    result = {"zip_bytes": path.stat().st_size, "zip_sha256": sha256_file(path),
              "license_files": [], "source_spdx_headers": [],
              "source_header_scan_bytes_per_file": HEADER_BYTES}
    h1 = hashlib.sha256()
    members = []
    with zipfile.ZipFile(path) as archive:
        entries = archive.infolist()
        if len(entries) > MAX_FILES or sum(i.file_size for i in entries) > MAX_MODULE_BYTES:
            raise ValueError("module exceeds finite audit limit")
        names = [i.filename for i in entries]
        if len(names) != len(set(names)):
            raise ValueError("duplicate ZIP member")
        if len(names) != len({n.casefold() for n in names}):
            raise ValueError("case-fold collision in ZIP member names")
        for entry in sorted(entries, key=lambda i: i.filename):
            name = entry.filename
            relative = name[len(prefix):]
            if (not name.startswith(prefix) or not relative or "\n" in name or
                    "\r" in name or "\\" in name or "\x00" in name or
                    any(p in (".", "..", "") for p in relative.split("/"))):
                raise ValueError("invalid module ZIP member path: " + name)
            if entry.is_dir() or stat.S_ISLNK(entry.external_attr >> 16):
                raise ValueError("non-file ZIP member: " + name)
            if entry.file_size > MAX_FILE_BYTES:
                raise ValueError("ZIP member exceeds finite audit limit: " + name)
            parts = pathlib.PurePosixPath(relative).parts
            is_license = (bool(LICENSE_NAME.search(parts[-1])) or
                          any(p.lower() in ("licenses", "licences") for p in parts[:-1]) or
                          (len(parts) == 1 and parts[-1].upper() in ("AUTHORS", "CONTRIBUTORS")))
            if is_license and entry.file_size > MAX_LICENSE_BYTES:
                raise ValueError("license text exceeds audit limit: " + name)
            digest = hashlib.sha256()
            header = bytearray()
            captured = bytearray() if is_license or relative == "go.mod" else None
            observed = 0
            with archive.open(entry) as stream:
                for chunk in iter(lambda: stream.read(1024 * 1024), b""):
                    observed += len(chunk)
                    if observed > entry.file_size:
                        raise ValueError("ZIP member size mismatch")
                    digest.update(chunk)
                    if len(header) < HEADER_BYTES:
                        header.extend(chunk[:HEADER_BYTES - len(header)])
                    if captured is not None:
                        captured.extend(chunk)
            if observed != entry.file_size:
                raise ValueError("truncated ZIP member")
            file_digest = digest.hexdigest()
            h1.update((file_digest + "  " + name + "\n").encode("utf-8"))
            members.append({"path": relative, "bytes": observed, "sha256": file_digest})
            expressions = sorted(set(m.group(1).strip().rstrip("*/ ")
                                     for m in SPDX.finditer(header.decode("utf-8", errors="replace"))))
            if expressions:
                result["source_spdx_headers"].append({"path": relative,
                    "sha256": file_digest, "expressions_verbatim": expressions})
            if relative == "go.mod":
                mod_hash = hashlib.sha256()
                mod_hash.update((file_digest + "  go.mod\n").encode())
                result["archive_go_mod_h1"] = "h1:" + base64.b64encode(mod_hash.digest()).decode()
            if is_license:
                destination = pathlib.Path("licenses") / module_id / relative
                target = output / destination
                target.parent.mkdir(parents=True, exist_ok=True)
                target.write_bytes(captured)
                result["license_files"].append({"source_path": relative, "bytes": observed,
                    "sha256": file_digest, "retained_path": destination.as_posix(),
                    "scope": "module_root" if len(parts) == 1 else "nested"})
    result["recomputed_go_h1"] = "h1:" + base64.b64encode(h1.digest()).decode()
    result["archive_files"] = len(members)
    result["archive_uncompressed_bytes"] = sum(m["bytes"] for m in members)
    members_path = pathlib.Path("members") / (module_id + ".json")
    json_write(output / members_path, members)
    result["member_inventory_path"] = members_path.as_posix()
    return result


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--artifact-root", required=True, type=pathlib.Path)
    parser.add_argument("--inputs", required=True, type=pathlib.Path)
    parser.add_argument("--output", required=True, type=pathlib.Path)
    parser.add_argument("--ci-run", required=True)
    args = parser.parse_args()
    if args.output.exists():
        raise ValueError("output must be new; immutable evidence is never overwritten")
    args.output.mkdir(parents=True)
    go_mod = (args.inputs / "go.mod").read_bytes()
    go_sum = (args.inputs / "go.sum").read_bytes()
    expected_input = {"go.mod": "7e1615518dbeb510adf9fd6f82013b718805b10909508ae05c0d04fc4b02bf29",
                      "go.sum": "3670cde086c3f93c00695adb387c1aa407ebc8af94c304193ce120d384621f18"}
    for name, raw in [("go.mod", go_mod), ("go.sum", go_sum)]:
        if hashlib.sha256(raw).hexdigest() != expected_input[name]:
            raise ValueError("source input digest mismatch: " + name)
        (args.output / name).write_bytes(raw)
    requirements, sums = expected_modules(go_mod.decode(), go_sum.decode())
    required_keys = {(r['module'], r['version']) for r in requirements}
    metadata_path = args.artifact_root / "source/go-modules.json"
    if not metadata_path.is_file() or metadata_path.stat().st_size > 2 * 1024 * 1024:
        raise ValueError("retained source inventory is missing or unbounded")
    metadata_bytes = metadata_path.read_bytes()
    metadata = json.loads(metadata_bytes)
    if not isinstance(metadata, list) or len(metadata) > 128:
        raise ValueError("invalid retained source inventory")
    archives = {}
    for item in metadata:
        if not isinstance(item, dict):
            raise ValueError("invalid retained source inventory item")
        key = (item["path"], item["version"])
        if key in archives:
            raise ValueError("duplicate retained source inventory identity")
        archives[key] = item
    (args.output / "ci-go-modules.json").write_bytes(metadata_bytes)
    receipt = {"schema_version": 1, "observed_at": datetime.datetime.now(datetime.timezone.utc).isoformat(),
               "source_revision": "05619decd1b7af167232d589cbd9081931d2ad51",
               "source_inputs_sha256": expected_input, "ci_run": args.ci_run,
               "ci_module_inventory_sha256": hashlib.sha256(metadata_bytes).hexdigest(),
               "scope": "24 root go.mod requirements; archive content and retained legal-file inventory",
               "legal_clearance": "NOT_ESTABLISHED", "full_build_graph_license_closure": "NOT_ESTABLISHED",
               "header_scan_limit": "SPDX strings in first 65536 bytes of each archive member; not legal interpretation",
               "go_sum_only_entries": [{"module": m, "version": v, "h1": h}
                   for (m, v), h in sorted(sums.items()) if (m, v.removesuffix('/go.mod')) not in required_keys],
               "modules": []}
    for row in requirements:
        metadata_row = archives.get((row["module"], row["version"]))
        if metadata_row is None:
            row["status"] = "ARCHIVE_NOT_RETAINED"
        else:
            relative = pathlib.PurePosixPath(metadata_row["archive"])
            if relative.is_absolute() or any(p in (".", "..") for p in relative.parts):
                raise ValueError("retained archive path escapes artifact")
            path = args.artifact_root / relative
            if args.artifact_root.resolve() not in path.resolve().parents:
                raise ValueError("retained archive path escapes artifact")
            row["retained_archive_relative_path"] = relative.as_posix()
            result = safe_archive(path, row["module"], row["version"], args.output)
            row.update(result)
            row["ci_archive_identity_matches"] = (row["zip_sha256"] == metadata_row["sha256"] and
                                                  row["zip_bytes"] == metadata_row["sizeBytes"])
            row["ci_module_sums_match_producer"] = (metadata_row.get("goSum") == row["go_sum_h1"] and
                                                    metadata_row.get("goModSum") == row["go_mod_sum_h1"])
            row["go_h1_matches_producer_go_sum"] = row["recomputed_go_h1"] == row["go_sum_h1"]
            row["go_mod_h1_matches_producer_go_sum"] = row.get("archive_go_mod_h1") == row["go_mod_sum_h1"]
            row["status"] = "HASH_VERIFIED_AWAITING_LICENSE_REVIEW" if all(row[field] for field in (
                "ci_archive_identity_matches", "ci_module_sums_match_producer",
                "go_h1_matches_producer_go_sum", "go_mod_h1_matches_producer_go_sum")) else "HASH_MISMATCH"
        receipt["modules"].append(row)
    receipt["summary"] = {"declared_modules": len(requirements),
        "archives_present": sum("zip_sha256" in r for r in requirements),
        "hash_verified": sum(r["status"] == "HASH_VERIFIED_AWAITING_LICENSE_REVIEW" for r in requirements),
        "candidate_legal_files_retained": sum(len(r.get("license_files", [])) for r in requirements)}
    json_write(args.output / "archive-review.json", receipt)
    print(json.dumps(receipt["summary"], sort_keys=True))
    if any(r["status"] == "HASH_MISMATCH" for r in requirements):
        raise SystemExit(2)


if __name__ == "__main__":
    main()
