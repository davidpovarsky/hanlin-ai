#!/usr/bin/env python3
"""Read-only immutable-commit comparison of an observed official upstream refresh."""
import concurrent.futures
import datetime
import hashlib
import json
from pathlib import Path
import re
import subprocess
import urllib.request
import zipfile

ROOT = Path(__file__).resolve().parent
REPO = ROOT.parent / "swipterm-upstream-gate"
OLD = "3ddefa0506f162e45c7191497f959726c9530334"
FIRST = "38b73c3728fe9d0da9b58e7d2bb76df1fc721ece"
NEW = "9b6bfa2dd81067757c0c2b771ced948a5cda1ec6"
PRODUCER = "7a52d5dc55677c5a41e33265e63a30bd2bd986d6"
PREVIOUS_PRODUCER = "05619decd1b7af167232d589cbd9081931d2ad51"
API = "https://api.github.com/repos/swipt-automation/SwiptermKit"


def now():
    return datetime.datetime.now(datetime.timezone.utc).isoformat()


def sha(data):
    return hashlib.sha256(data).hexdigest()


def git(*args):
    return subprocess.check_output(["git", *args], cwd=REPO, timeout=40)


def write_json(path, value):
    path.write_text(json.dumps(value, indent=2, sort_keys=True) + "\n")


def request(url):
    with urllib.request.urlopen(urllib.request.Request(url, headers={"User-Agent": "Hanlin-Upstream-ReadOnly-Audit", "Accept": "application/vnd.github+json"}), timeout=60) as response:
        return response.read(), {k: v for k, v in response.headers.items() if k.lower() in ("date", "etag", "last-modified", "content-length", "content-type")}


def api(name, endpoint):
    started = now()
    data, headers = request(API + endpoint)
    (ROOT / (name + ".json")).write_bytes(data)
    return name, {"url": API + endpoint, "started_at": started, "finished_at": now(), "raw_sha256": sha(data), "headers": headers}


def zip_members(path):
    with zipfile.ZipFile(path) as archive:
        return {info.filename: {"size_bytes": info.file_size, "sha256": sha(archive.read(info.filename))}
                for info in archive.infolist() if not info.is_dir()}


def download_asset(name, url, expected):
    started = now()
    data, headers = request(url)
    path = ROOT / "binaries" / (name + ".xcframework.zip")
    path.parent.mkdir(exist_ok=True)
    path.write_bytes(data)
    actual = sha(data)
    result = {"url": url, "started_at": started, "finished_at": now(), "size_bytes": len(data),
              "expected_sha256": expected, "actual_sha256": actual, "matches_captured_manifest": actual == expected,
              "headers": headers, "members": zip_members(path)}
    old_path = ROOT.parent / "swipterm-upstream-gate-artifacts" / path.name
    old_members = zip_members(old_path)
    result["old_archive_sha256"] = sha(old_path.read_bytes())
    result["old_members"] = old_members
    result["member_comparison"] = {member: ("added" if member not in old_members else
                                              "unchanged" if detail["sha256"] == old_members[member]["sha256"] else "changed")
                                    for member, detail in result["members"].items()}
    result["removed_members"] = sorted(set(old_members) - set(result["members"]))
    return name, result


def main():
    started = now()
    refs = git("ls-remote", "origin", "refs/heads/main", "refs/tags/0.2.2026120801", "refs/tags/0.2.2026120802", "refs/tags/binary.2efe5362f42b", "refs/tags/binary.ac4d23dd3c3e")
    (ROOT / "refs-start.txt").write_bytes(refs)
    manifests = {}
    for label, revision in (("baseline-0801", OLD), ("first-observed-0802", FIRST), ("later-observed-0802", NEW)):
        data = git("show", revision + ":Package.swift")
        (ROOT / (label + "-Package.swift")).write_bytes(data)
        manifests[label] = {"revision": revision, "tree": git("rev-parse", revision + "^{tree}").decode().strip(), "package_sha256": sha(data)}
    for label, left, right in (("release-old-to-new", OLD, NEW), ("release-0802-moved", FIRST, NEW),
                               ("producer-old-to-new", PREVIOUS_PRODUCER, PRODUCER)):
        for option, suffix in (("--stat", "stat.txt"), ("--full-index", "diff")):
            (ROOT / (label + "." + suffix)).write_bytes(git("diff", option, left, right))
    api_jobs = (("latest-release", "/releases/latest"), ("binary-release", "/releases/tags/binary.ac4d23dd3c3e"),
                ("first-release-commit", "/commits/" + FIRST), ("new-release-commit", "/commits/" + NEW),
                ("new-producer-commit", "/commits/" + PRODUCER))
    with concurrent.futures.ThreadPoolExecutor(max_workers=3) as executor:
        api_receipts = dict(executor.map(lambda value: api(*value), api_jobs))
    source_paths = git("ls-tree", "-r", "--name-only", PRODUCER).decode().splitlines()
    kept = [path for path in source_paths if path in ("LICENSE", "go.mod", "go.sum", ".github/workflows/release.yml") or
            path.startswith("Build/") or path in ("Sources/SwiptermKit/LinuxRuntime.swift", "internal/netstack/device_pairing.go")]
    source = {}
    for path in kept:
        data = git("show", PRODUCER + ":" + path)
        dest = ROOT / "producer-files" / path
        dest.parent.mkdir(parents=True, exist_ok=True)
        dest.write_bytes(data)
        old = git("show", PREVIOUS_PRODUCER + ":" + path) if path in git("ls-tree", "-r", "--name-only", PREVIOUS_PRODUCER).decode().splitlines() else None
        source[path] = {"sha256": sha(data), "baseline_sha256": sha(old) if old is not None else None,
                        "unchanged": old == data}
    manifest = (ROOT / "later-observed-0802-Package.swift").read_text()
    assets = re.findall(r'name: "(LibSwipterm(?:Kernel)?)",\s*url: "([^"]+)",\s*checksum: "([0-9a-f]{64})"', manifest)
    assert len(assets) == 2
    with concurrent.futures.ThreadPoolExecutor(max_workers=2) as executor:
        asset_receipts = dict(executor.map(lambda value: download_asset(*value), assets))
    final_refs = git("ls-remote", "origin", "refs/heads/main", "refs/tags/0.2.2026120801", "refs/tags/0.2.2026120802", "refs/tags/binary.2efe5362f42b", "refs/tags/binary.ac4d23dd3c3e")
    (ROOT / "refs-finish.txt").write_bytes(final_refs)
    report = {"started_at": started, "finished_at": now(), "scope": "read-only official source/artifact freshness audit; no build or execution",
              "baseline_revision": OLD, "first_observed_new_revision": FIRST, "later_observed_new_revision": NEW,
              "new_producer_revision": PRODUCER, "previous_producer_revision": PREVIOUS_PRODUCER,
              "manifests": manifests, "api_receipts": api_receipts, "source_files": source, "assets": asset_receipts,
              "refs_stable_during_this_audit": refs == final_refs,
              "baseline_native_receipts_remain_bound_to_0801": True,
              "candidate_admitted": False, "candidate_functionally_tested": False, "candidate_security_cleared": False,
              "no_advisory_resolution_inference": "Changed archive bytes and one Go module pin do not establish that any prior advisory is fixed."}
    write_json(ROOT / "upstream-refresh-audit.json", report)
    print(json.dumps({"receipt": str(ROOT / "upstream-refresh-audit.json"), "sha256": sha((ROOT / "upstream-refresh-audit.json").read_bytes()),
                      "assets": {k: {f: v[f] for f in ("size_bytes", "expected_sha256", "actual_sha256", "matches_captured_manifest", "member_comparison")} for k,v in asset_receipts.items()},
                      "refs_stable_during_this_audit": refs == final_refs}, sort_keys=True))


if __name__ == "__main__":
    main()
