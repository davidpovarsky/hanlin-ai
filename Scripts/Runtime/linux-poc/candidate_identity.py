"""Identity gates for an explicit, internal candidate run of the existing POC.

This module performs only input/receipt checks. The original Swift workload and
original public package remain the sole runtime under test.
"""
import datetime
import hashlib
import json
import os
from pathlib import Path, PurePosixPath
import re
import stat
import subprocess
import urllib.request
import zipfile

REPOSITORY = "https://github.com/swipt-automation/SwiptermKit.git"
API = "https://api.github.com/repos/swipt-automation/SwiptermKit"
NAMES = ("LibSwipterm", "LibSwiptermKernel")


def require(condition, message):
    if not condition:
        raise RuntimeError("Candidate identity gate: " + message)


def digest(path):
    value = hashlib.sha256()
    with path.open("rb") as stream:
        for chunk in iter(lambda: stream.read(1024 * 1024), b""):
            value.update(chunk)
    return value.hexdigest()


def utc():
    return datetime.datetime.now(datetime.timezone.utc).isoformat()


def save(path, value):
    path.write_text(json.dumps(value, indent=2, sort_keys=True) + "\n")


def load_spec(path, swift_source, phase):
    return validate_spec(json.loads(path.read_text()), swift_source, phase)


def validate_spec(spec, swift_source, phase):
    if phase == "rehearsal":
        require(spec.get("purpose") == "internal-update-rollback-rehearsal", "rehearsal requires an explicit fixture-only purpose")
    else:
        require(phase == "all" and spec.get("purpose") != "internal-update-rollback-rehearsal",
                "candidate input is allowed only for the unchanged all-phase workload")
    require(spec.get("schema") == 1 and spec.get("repository") == REPOSITORY, "unsupported candidate schema/repository")
    for key in ("revision", "producer_revision"):
        require(re.fullmatch(r"[0-9a-f]{40}", spec.get(key, "")) is not None, "invalid immutable " + key)
    for key in ("upstream_manifest_sha256", "canonical_main_sha256"):
        require(re.fullmatch(r"[0-9a-f]{64}", spec.get(key, "")) is not None, "invalid " + key)
    require(re.fullmatch(r"0\.2\.[0-9]{10}", spec.get("release_tag", "")) is not None, "invalid release tag")
    require(re.fullmatch(r"binary\.[0-9a-f]{12}", spec.get("binary_tag", "")) is not None, "invalid binary tag")
    require(digest(swift_source) == spec["canonical_main_sha256"], "canonical Swift workload changed")
    require(set(spec.get("assets", {})) == set(NAMES), "expected exactly the two original framework archives")
    for name, asset in spec["assets"].items():
        expected_url = "https://github.com/swipt-automation/SwiptermKit/releases/download/" + spec["binary_tag"] + "/" + name + ".xcframework.zip"
        require(asset.get("url") == expected_url, "unexpected official asset URL")
        require(re.fullmatch(r"[0-9a-f]{64}", asset.get("sha256", "")) is not None, "invalid archive SHA-256")
        require(type(asset.get("bytes")) is int and 0 < asset["bytes"] <= 100 * 1024 ** 2, "invalid bounded asset size")
    return spec


def command(args, cwd):
    result = subprocess.run(args, cwd=cwd, capture_output=True, text=True, timeout=30)
    require(result.returncode == 0, "command failed: " + " ".join(args) + ": " + result.stderr)
    return {"command": args, "exit": result.returncode, "stdout": result.stdout, "stderr": result.stderr}


def fetch(url, destination, limit):
    request = urllib.request.Request(url, headers={"User-Agent": "Hanlin-Original-Upstream-Candidate-POC"})
    count = 0
    with urllib.request.urlopen(request, timeout=60) as response, destination.open("xb") as output:
        while True:
            chunk = response.read(1024 * 1024)
            if not chunk:
                break
            count += len(chunk)
            require(count <= limit, "download exceeds bounded input size")
            output.write(chunk)
    return {"url": url, "bytes": count, "sha256": digest(destination)}


def remote_identity(workspace, spec, label):
    refs = command(["git", "ls-remote", REPOSITORY, "refs/tags/" + spec["release_tag"],
                    "refs/tags/" + spec["binary_tag"]], workspace)
    observed = {line.split()[1]: line.split()[0] for line in refs["stdout"].splitlines() if line.strip()}
    result = {"observed_at": utc(), "refs": refs}
    save(workspace / "receipts" / ("candidate-refs-" + label + ".json"), result)
    require(observed == {"refs/tags/" + spec["release_tag"]: spec["revision"],
                         "refs/tags/" + spec["binary_tag"]: spec["producer_revision"]},
            "release or producer ref moved; no automatic retry or relabeling")
    metadata_path = workspace / "receipts" / ("candidate-release-" + label + ".json")
    metadata = fetch(API + "/releases/tags/" + spec["binary_tag"], metadata_path, 2 * 1024 ** 2)
    release = json.loads(metadata_path.read_text())
    assets = {asset["name"]: asset for asset in release.get("assets", [])}
    result["release_metadata"] = metadata
    for name, expected in spec["assets"].items():
        asset = assets.get(name + ".xcframework.zip", {})
        require(asset.get("digest") == "sha256:" + expected["sha256"] and asset.get("size") == expected["bytes"],
                "public asset digest/size moved: " + name)
    result["verified"] = True
    save(workspace / "receipts" / ("candidate-refs-" + label + ".json"), result)
    return result


def prepare(workspace, spec):
    result = {"started_at": utc(), "verified": False, "revision": spec["revision"]}
    try:
        result["remote_identity"] = remote_identity(workspace, spec, "before-build")
        inputs = workspace / "verified-candidate-inputs"
        inputs.mkdir()
        manifest = inputs / "Package.swift"
        result["manifest"] = fetch("https://raw.githubusercontent.com/swipt-automation/SwiptermKit/" + spec["revision"] + "/Package.swift", manifest, 128 * 1024)
        require(result["manifest"]["sha256"] == spec["upstream_manifest_sha256"], "immutable upstream manifest differs")
        result["assets"] = {}
        for name, expected in spec["assets"].items():
            asset = fetch(expected["url"], inputs / (name + ".xcframework.zip"), expected["bytes"])
            result["assets"][name] = asset
            require(asset["sha256"] == expected["sha256"] and asset["bytes"] == expected["bytes"], "downloaded archive differs: " + name)
        result["verified"] = True
        return result
    except Exception as error:
        result["error"] = str(error)
        raise
    finally:
        result["finished_at"] = utc()
        save(workspace / "receipts/candidate-inputs.json", result)


def verify_consumed(workspace, spec, binary, historical_rehearsal=False):
    if historical_rehearsal:
        require(spec.get("purpose") == "internal-update-rollback-rehearsal", "historical identity is limited to the explicit fixture rehearsal")
    result = {"started_at": utc(), "verified": False, "revision": spec["revision"]}
    try:
        resolved = json.loads((workspace / "Package.resolved").read_text())
        pins = resolved.get("pins", [])
        require(len(pins) == 1 and pins[0].get("identity") == "swiptermkit" and
                pins[0].get("location") == REPOSITORY and pins[0].get("state", {}).get("revision") == spec["revision"],
                "actual SwiftPM resolved dependency differs")
        checkout = workspace / "build/checkouts/SwiptermKit"
        result["checkout_head"] = command(["git", "rev-parse", "HEAD"], checkout)
        result["checkout_status"] = command(["git", "status", "--porcelain"], checkout)
        require(result["checkout_head"]["stdout"].strip() == spec["revision"] and not result["checkout_status"]["stdout"].strip(),
                "actual dependency checkout is changed or not the expected revision")
        result["resolved_sha256"] = digest(workspace / "Package.resolved")
        result["consumed_manifest_sha256"] = digest(checkout / "Package.swift")
        require(result["consumed_manifest_sha256"] == spec["upstream_manifest_sha256"], "consumed upstream manifest differs")
        result["archive_members"] = {}
        for name, expected in spec["assets"].items():
            archive_path = workspace / "verified-candidate-inputs" / (name + ".xcframework.zip")
            require(digest(archive_path) == expected["sha256"], "retained verified archive changed")
            extracted_parent = workspace / "build/artifacts/swiptermkit" / name
            members = {}
            with zipfile.ZipFile(archive_path) as archive:
                require(archive.testzip() is None, "archive CRC validation failed")
                for entry in archive.infolist():
                    relative = PurePosixPath(entry.filename)
                    require(not relative.is_absolute() and ".." not in relative.parts and relative.parts[0] == name + ".xcframework",
                            "unsafe archive member path")
                    if entry.is_dir():
                        continue
                    path = extracted_parent.joinpath(*relative.parts)
                    expected_bytes = archive.read(entry)
                    if stat.S_ISLNK(entry.external_attr >> 16):
                        require(path.is_symlink(), "expected consumed symlink missing")
                        actual_bytes = os.readlink(path).encode()
                    else:
                        require(path.is_file() and not path.is_symlink(), "expected consumed regular file missing")
                        actual_bytes = path.read_bytes()
                    require(actual_bytes == expected_bytes, "consumed framework bytes differ: " + entry.filename)
                    members[entry.filename] = {"bytes": len(actual_bytes), "sha256": hashlib.sha256(actual_bytes).hexdigest()}
            result["archive_members"][name] = members
        if historical_rehearsal:
            result["remote_identity"] = {"checked": False, "policy": "explicit immutable historical package and authenticated artifact hashes; public tags are not followed"}
            result["scope"] = "fixture-only historical update/rollback rehearsal"
        else:
            result["remote_identity"] = remote_identity(workspace, spec, "before-native")
        result["binary_sha256"] = digest(binary)
        result["verified"] = True
        return result
    except Exception as error:
        result["error"] = str(error)
        raise
    finally:
        result["finished_at"] = utc()
        save(workspace / "receipts/candidate-consumed-identity.json", result)


def verify_native_rows(rows):
    expected = ["jitless", "rootfs", "native_boot", "concurrent_process_barrier", "process_pty_exit",
                "file_roundtrip", "host_mount_boundary", "guest_loopback", "cancel_process", "suspend_resume", "shutdown", "poc"]
    require([row.get("check") for row in rows] == expected and all(row.get("status") == "passed" for row in rows),
            "canonical all-phase native rows are incomplete or failed")
    require(rows[0].get("enabled") is False and rows[0].get("prepared") is False, "native JIT invariant failed")
    require(rows[4].get("termination") == "exited(7)" and "6.12.120-swipterm" in rows[4].get("output", ""),
            "native exit/kernel identity mismatch")
    require(rows[3].get("count") == 8 and rows[3].get("all_ready_before_release") is True, "native concurrency barrier missing")
