#!/usr/bin/env python3
"""Authenticate the genuine full original App resolver output and checkouts.

One outer unchanged owner/DescendantMonitor owns this helper and its finite
read-only Git children. It never resolves, downloads, modifies a checkout or
creates a lock. The old and current expected tables are separately pinned.
"""
from __future__ import annotations
import argparse
import configparser
import json
import os
from pathlib import Path
import re
import stat
import subprocess
import time
from urllib.parse import urlsplit

from original_application_test_hooks import file_ref, new_json, read_whole, require, sha, stable


def canonical(url):
    value = urlsplit(url)
    require(value.scheme == "https" and value.hostname == "github.com" and value.username is None
            and value.password is None and not value.query and not value.fragment,
            "Dependency remote is not a public credential-free original GitHub URL")
    return url.rstrip("/").removesuffix(".git")


def origin(path, packages, pin):
    """The already-reviewed direct-remote or owned SwiftPM shared-mirror chain."""
    git = path / ".git"
    identities = []
    for directory in (packages, packages / "checkouts", path, git):
        observed = directory.lstat()
        require(stat.S_ISDIR(observed.st_mode) and not stat.S_ISLNK(observed.st_mode)
                and observed.st_uid == os.getuid(), "Checkout origin directory is not owned")
        identities.append((directory, stable(observed)))
    raw = read_whole(git / "config", 65536)
    config = configparser.RawConfigParser()
    config.read_string(raw.decode())
    require(not any(section.lower() == "include" or section.lower().startswith("includeif ")
                    for section in config.sections()), "Checkout origin includes are not admitted")
    value = config.get('remote "origin"', "url")
    result = {"checkoutConfig": file_ref(git / "config", 65536),
              "originValueSHA256": sha(value.encode()), "identity": pin["identity"]}
    if value.startswith("https://"):
        require(canonical(value) == canonical(pin["location"]), "Checkout remote differs from the actual pin")
        result.update(route="DIRECT_PINNED_REMOTE", origin=value)
    else:
        mirror = Path(value)
        repositories = packages / "repositories"
        require(mirror.is_absolute() and mirror.parent == repositories and str(mirror) == value
                and mirror.name not in ("", ".", ".."), "Checkout origin is not the owned shared mirror")
        for directory in (repositories, mirror, mirror / "objects", git / "objects", git / "objects/info"):
            observed = directory.lstat()
            require(stat.S_ISDIR(observed.st_mode) and not stat.S_ISLNK(observed.st_mode)
                    and observed.st_uid == os.getuid(), "Mirror origin directory is not owned")
            identities.append((directory, stable(observed)))
        mirror_raw = read_whole(mirror / "config", 65536)
        mirror_config = configparser.RawConfigParser()
        mirror_config.read_string(mirror_raw.decode())
        require(not any(section.lower() == "include" or section.lower().startswith("includeif ")
                        for section in mirror_config.sections()), "Mirror includes are not admitted")
        require(mirror_config.getboolean("core", "bare")
                and canonical(mirror_config.get('remote "origin"', "url")) == canonical(pin["location"]),
                "SwiftPM shared mirror differs from the exact pinned remote")
        alternates = read_whole(git / "objects/info/alternates", 65536)
        require(alternates.decode().splitlines() == [str(mirror / "objects")],
                "Checkout alternates differ from the authenticated owned mirror")
        result.update(route="OWNED_SWIFTPM_SHARED_MIRROR", origin=value,
                      mirrorConfig=file_ref(mirror / "config", 65536),
                      alternates=file_ref(git / "objects/info/alternates", 65536))
        require(read_whole(mirror / "config", 65536) == mirror_raw
                and read_whole(git / "objects/info/alternates", 65536) == alternates,
                "Mirror configuration changed during observation")
    require(read_whole(git / "config", 65536) == raw
            and all(stable(directory.lstat()) == observed for directory, observed in identities),
            "Checkout origin identity changed during observation")
    result["status"] = "PASS_AUTHENTICATED_ORIGINAL_ORIGIN"
    return result


def git_status(path, output, events):
    """One bounded owned child, inherited outer group, complete literal stdout."""
    argv = ["git", "-C", str(path), "-c", "core.fsmonitor=false", "status",
            "--porcelain=v2", "--branch", "-z", "--untracked-files=all"]
    event = {"argv": argv, "startedUnix": time.time(), "signals": []}
    events.append(event)
    child = None
    try:
        with output.open("xb") as stream:
            child = subprocess.Popen(argv, stdin=subprocess.DEVNULL, stdout=stream,
                                     stderr=subprocess.STDOUT, start_new_session=False)
            event.update(pid=child.pid, observedPGID=os.getpgid(child.pid))
            deadline = time.monotonic() + 30
            while child.poll() is None:
                require(time.monotonic() < deadline and output.stat().st_size <= 65536,
                        "Read-only checkout observation exceeded its fixed bound")
                time.sleep(0.05)
            event["exitCode"] = child.wait()
            require(event["exitCode"] == 0 and output.stat().st_size <= 65536,
                    "Original checkout observation failed")
    finally:
        if child is not None:
            if child.poll() is None:
                # This is the exact unreaped direct Popen child; no PID lookup,
                # descendant adoption or group signal is introduced here.
                child.kill()
                event["signals"].append(9)
            event["exitCode"] = child.wait(timeout=5)
            event["directChildReaped"] = True
        event["finishedUnix"] = time.time()
        if output.exists():
            event["original"] = file_ref(output, 65536)
    raw = read_whole(output, 65536)
    fields = raw.split(b"\0")
    require(fields[-1] == b"", "Git status is not the complete original NUL output")
    lines = [part.decode() for part in fields[:-1]]
    require(all(line.startswith("# branch.") for line in lines), "A resolved dependency checkout is dirty")
    revisions = [line[len("# branch.oid "):] for line in lines if line.startswith("# branch.oid ")]
    require(len(revisions) == 1 and re.fullmatch(r"[0-9a-f]{40}", revisions[0]),
            "Actual checkout revision is absent or ambiguous")
    return revisions[0]


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--repository", type=Path, required=True)
    parser.add_argument("--packages", type=Path, required=True)
    parser.add_argument("--lock", type=Path, required=True)
    parser.add_argument("--pins", type=Path, required=True)
    parser.add_argument("--pins-sha256", required=True)
    parser.add_argument("--source-snapshot", type=Path, required=True)
    parser.add_argument("--output", type=Path, required=True)
    args = parser.parse_args()
    require(args.repository.resolve(strict=True) == args.repository
            and args.packages == args.repository / "build/SourcePackages",
            "The original full-App package root is required")
    raw_pins = read_whole(args.pins, 131072)
    require(sha(raw_pins) == args.pins_sha256, "Exact full-App expected pin table differs")
    pins = json.loads(raw_pins)["pins"]
    source_raw = read_whole(args.source_snapshot, 16 * 1024**2)
    source = json.loads(source_raw)
    require(source["schema"] == "hanlin-original-application-effective-source-v1",
            "Actual complete effective source snapshot is required")
    require(len(pins) == len({row["identity"] for row in pins}) == 41, "Complete original41 closure required")
    actual_lock = read_whole(args.lock, 131072)
    lock = json.loads(actual_lock)
    require(lock["version"] == 3 and isinstance(lock.get("originHash"), str) and lock["originHash"],
            "The genuine original resolver lock has no actual originHash")
    require(sorted(lock["pins"], key=lambda row: row["identity"]) == sorted(pins, key=lambda row: row["identity"]),
            "Genuine full-App resolution differs from the exact reviewed41 states")
    args.output.mkdir(mode=0o700, exist_ok=False)
    report = {"schema": "hanlin-original-application-full-graph-v1", "status": "FAIL",
              "actualResolvedLock": file_ref(args.lock, 131072), "expectedPins": file_ref(args.pins, 131072),
              "sourceSnapshot": file_ref(args.source_snapshot, 16 * 1024**2),
              "commands": [], "checkouts": [], "sourceGraphIsNotRuntimeAcceptance": True}
    error = None
    try:
        workspace = args.packages / "workspace-state.json"
        report["workspaceState"] = file_ref(workspace, 1048576)
        state = json.loads(read_whole(workspace, 1048576))
        dependencies = state["object"]["dependencies"]
        require(isinstance(dependencies, list) and len(dependencies) <= 80, "Unexpected workspace dependency structure")
        remote = [row for row in dependencies if row["packageRef"]["kind"] == "remoteSourceControl"]
        require(len(remote) == 41 and {row["packageRef"]["identity"] for row in remote} ==
                {row["identity"] for row in pins}, "Workspace remote membership differs from the full lock")
        by_identity = {row["identity"]: row for row in pins}
        expected_paths = set()
        for row in sorted(remote, key=lambda item: item["packageRef"]["identity"]):
            identity = row["packageRef"]["identity"]
            pin = by_identity[identity]
            require(canonical(row["packageRef"]["location"]) == canonical(pin["location"])
                    and row["state"]["name"] == "sourceControlCheckout"
                    and row["state"]["checkoutState"]["revision"] == pin["state"]["revision"],
                    "Workspace dependency state differs from its actual resolved pin")
            relative = row["subpath"]
            require(isinstance(relative, str) and relative not in ("", ".", "..")
                    and "/" not in relative and "\\" not in relative, "Checkout subpath is not one original basename")
            path = args.packages / "checkouts" / relative
            require(path not in expected_paths, "Aliased dependency checkout")
            expected_paths.add(path)
            revision = git_status(path, args.output / (identity + "-status.original"), report["commands"])
            require(revision == pin["state"]["revision"], "Physical dependency checkout revision differs")
            manifests = []
            for manifest in sorted(path.iterdir()):
                if manifest.name == "Package.swift" or re.fullmatch(r"Package@swift-[0-9.]+\.swift", manifest.name):
                    manifests.append(file_ref(manifest, 1048576))
            require(manifests, "Physical package manifest is absent")
            report["checkouts"].append({"identity": identity, "path": str(path), "pin": pin,
                                         "originalStatus": report["commands"][-1],
                                         "origin": origin(path, args.packages, pin), "manifests": manifests})
        require(set((args.packages / "checkouts").iterdir()) == expected_paths,
                "Physical checkout membership differs from all41 admitted packages")
        report["localWorkspaceDependencies"] = [row for row in dependencies if row not in remote]
        for row in report["localWorkspaceDependencies"]:
            require(row["packageRef"]["kind"] in ("fileSystem", "localSourceControl"),
                    "Unknown local workspace dependency kind")
            path = Path(row["packageRef"]["location"])
            require(path.is_absolute() and path.resolve(strict=True) == path
                    and path.is_relative_to(args.repository) and (path / "Package.swift").is_file(),
                    "Local package escapes the actual authenticated source checkout")
            manifest = path / "Package.swift"
            relative = manifest.relative_to(args.repository).as_posix()
            actual = read_whole(manifest, 1048576)
            require(relative in source["rows"] and source["rows"][relative]["bytes"] == len(actual)
                    and source["rows"][relative]["sha256"] == sha(actual),
                    "A local package is absent from the complete authenticated source snapshot")
        require(read_whole(args.lock, 131072) == actual_lock,
                "The genuine resolved lock changed while checkouts were authenticated")
        report["status"] = "PASS_GENUINE_FULL41_LOCK_AND_CHECKOUTS"
    except BaseException as caught:
        error = caught
        report["failure"] = {"type": type(caught).__name__, "message": str(caught)}
    finally:
        new_json(args.output / "receipt.original.json", report)
    if error is not None:
        raise error


if __name__ == "__main__":
    main()
