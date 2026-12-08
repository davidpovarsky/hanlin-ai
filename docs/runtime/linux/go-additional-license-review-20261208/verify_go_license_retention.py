#!/usr/bin/env python3
"""Verify the publishable text payloads and, optionally, private source archives."""
import argparse
import hashlib
import json
import pathlib
import stat


def checked_path(root, relative):
    candidate = pathlib.PurePosixPath(relative)
    if candidate.is_absolute() or any(p in (".", "..") for p in candidate.parts):
        raise ValueError("invalid manifest-relative path")
    path = root.joinpath(*candidate.parts)
    if root.resolve() not in path.resolve().parents:
        raise ValueError("manifest path escapes evidence root")
    return path


def check_payload(path, row, *, text_only):
    info = path.lstat()
    if not stat.S_ISREG(info.st_mode) or info.st_size != row["bytes"]:
        raise ValueError("payload size/type mismatch: " + str(path))
    maximum = 4 * 1024 * 1024 if text_only else 8 * 1024 * 1024
    if info.st_size > maximum:
        raise ValueError("payload exceeds finite retention bound: " + str(path))
    digest = hashlib.sha256()
    if text_only:
        data = path.read_bytes()
        if b"\x00" in data:
            raise ValueError("binary byte in publishable payload: " + str(path))
        data.decode("utf-8")
        digest.update(data)
    else:
        with path.open("rb") as handle:
            for chunk in iter(lambda: handle.read(256 * 1024), b""):
                digest.update(chunk)
    if digest.hexdigest() != row["sha256"]:
        raise ValueError("payload hash mismatch: " + str(path))


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--review-root", required=True, type=pathlib.Path)
    parser.add_argument("--verify-private", action="store_true")
    args = parser.parse_args()
    root = args.review_root
    manifest_path = root / "manifest.json"
    if manifest_path.is_symlink() or manifest_path.stat().st_size > 512 * 1024:
        raise ValueError("invalid/oversized manifest")
    raw_manifest = manifest_path.read_bytes()
    manifest = json.loads(raw_manifest)
    if manifest["schema_version"] != 2 or manifest["git_payloads_are_text_only"] is not True:
        raise ValueError("unexpected publication manifest schema")
    expected = set()
    for row in manifest["files"]:
        if row["path"] in expected:
            raise ValueError("duplicate Git payload")
        expected.add(row["path"])
        if row.get("retention") != "GIT_TEXT_PAYLOAD":
            raise ValueError("Git payload not explicitly classified")
        check_payload(checked_path(root, row["path"]), row, text_only=True)
    actual = {p.relative_to(root).as_posix() for p in root.rglob("*") if p.is_file()
              and "__pycache__" not in p.parts and p.suffix != ".pyc"}
    if actual != expected | {"manifest.json"}:
        raise ValueError("unmanifested or missing evidence payloads")
    private = manifest["private_archives"]
    if len(private) != 4 or len({r["path"] for r in private}) != 4:
        raise ValueError("expected exactly four distinct private archives")
    for row in private:
        if row["retention"] != "PRIVATE_PINNED_WORKSPACE_ONLY" or row["public_git_included"] is not False:
            raise ValueError("archive retention classification drift")
        if (root / row["path"]).exists() or row["path"] in expected:
            raise ValueError("complete private archive appeared in publication directory")
        if args.verify_private:
            check_payload(pathlib.Path(row["private_absolute_path"]), row, text_only=False)
    if manifest["file_count"] != len(expected) or manifest["payload_bytes"] != sum(r["bytes"] for r in manifest["files"]):
        raise ValueError("Git payload totals mismatch")
    print(json.dumps({
        "git_payloads_verified": len(expected),
        "git_payload_bytes": manifest["payload_bytes"],
        "git_payloads_utf8_without_binary_nul": True,
        "complete_archive_files_in_publication_directory": 0,
        "private_archives_verified": 4 if args.verify_private else 0,
        "private_archive_status": "EXACT_BYTES_VERIFIED" if args.verify_private else "NOT_READ",
        "private_archive_bytes": sum(r["bytes"] for r in private),
        "manifest_sha256": hashlib.sha256(raw_manifest).hexdigest(),
        "distribution_accepted": False,
    }, indent=2))


if __name__ == "__main__":
    main()
