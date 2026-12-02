#!/usr/bin/env python3
"""Read-only, source-bound SDK06 metadata support qualification, version 1.

This module cannot prepare, build, publish, install, or dispatch anything.
The original producer, exporter, old donor guard and installer stay unchanged.
A passing relation below is not native, UI, device, or TestFlight acceptance.
"""
from __future__ import annotations

import argparse
import copy
import hashlib
import io
import json
import os
from pathlib import Path, PurePosixPath
import re
import stat
import subprocess
import sys
import zipfile

SCHEMA = "hanlin-sdk06-metadata-resources-v1"
ORIGINAL_SHA = "bfdfb6b0c077b38950d0a85827907ce42cb27792"
REPAIR_SHA = "5e78c697d77ef5cea5104abd0dc4d46635b2adf3"
WRAPPER = "Scripts/NativeScript/build-step-metadata-generator-wrapper.py"
SUPPORT = "HanlinNativeScriptHostSupport"
MEMBER = (SUPPORT + "/Scripts/NativeScript/node_modules/@nativescript/ios/framework/"
          "internal/metadata-generator-arm64/bin/build-step-metadata-generator.py")
NEW_FILES = (
    "Scripts/ProductSplit/sdk06_metadata_resources_v1.py",
    "Scripts/ProductSplit/sdk06_metadata_resources_v1.json",
    "Scripts/ProductSplit/Tests/test_sdk06_metadata_resources_v1.py",
)
MAX_SOURCE_BYTES = 2 * 1024**2
MAX_CATALOG_BYTES = 256 * 1024


class Rejection(ValueError):
    """The exact reviewed source/artifact relationship was not established."""


def require(condition, message):
    if not condition:
        raise Rejection(message)


def sha(data):
    return hashlib.sha256(data).hexdigest()


def canonical(value):
    return json.dumps(value, sort_keys=True, separators=(",", ":"),
                      ensure_ascii=True).encode()


def strict_json(data):
    def unique(pairs):
        result = {}
        for key, value in pairs:
            require(key not in result, "Duplicate JSON key: " + key)
            result[key] = value
        return result
    try:
        return json.loads(data, object_pairs_hook=unique)
    except (UnicodeError, json.JSONDecodeError) as error:
        raise Rejection("Invalid JSON: " + str(error)) from error


def stamp(value):
    return (value.st_dev, value.st_ino, value.st_mode, value.st_uid,
            value.st_nlink, value.st_size, value.st_mtime_ns, value.st_ctime_ns)


def regular_file(path, maximum, *, retain=False):
    """Hash a bounded regular file without following a final symlink or races."""
    path = Path(path)
    before = path.lstat()
    require(stat.S_ISREG(before.st_mode), "Expected regular file: " + str(path))
    require(0 <= before.st_size <= maximum, "File bound exceeded: " + str(path))
    fd = os.open(path, os.O_RDONLY | getattr(os, "O_NOFOLLOW", 0))
    chunks = [] if retain else None
    total = 0
    digest = hashlib.sha256()
    with os.fdopen(fd, "rb") as stream:
        require(stamp(os.fstat(stream.fileno())) == stamp(before),
                "File identity changed before read: " + str(path))
        while block := stream.read(min(1024**2, maximum + 1 - total)):
            total += len(block)
            require(total <= maximum, "File grew past bound: " + str(path))
            digest.update(block)
            if chunks is not None:
                chunks.append(block)
        require(stamp(os.fstat(stream.fileno())) == stamp(before),
                "File changed during read: " + str(path))
    require(total == before.st_size and stamp(path.lstat()) == stamp(before),
            "File identity changed after read: " + str(path))
    return {"bytes": total, "sha256": digest.hexdigest(),
            "mode": format(stat.S_IMODE(before.st_mode), "04o"),
            "identity": list(stamp(before))}, (b"".join(chunks) if chunks is not None else None)


def safe_relative(name):
    require(isinstance(name, str) and name and "\\" not in name
            and all(ord(character) >= 32 and ord(character) != 127 for character in name),
            "Invalid relative path")
    path = PurePosixPath(name)
    require(path.parts and not path.is_absolute() and ".." not in path.parts
            and ":" not in path.parts[0] and str(path) == name,
            "Unsafe or non-canonical relative path: " + name)
    return path


def inside(root, name):
    path = safe_relative(name)
    root = Path(root).resolve(strict=True)
    result = root.joinpath(*path.parts)
    current = root
    for part in path.parts:
        current /= part
        require(not current.is_symlink(), "Symlink in owned input path: " + str(current))
    require(result.resolve(strict=False).is_relative_to(root), "Input path escaped root")
    return result


def load_policy():
    _, raw = regular_file(Path(__file__).with_suffix(".json"), MAX_CATALOG_BYTES, retain=True)
    policy = strict_json(raw)
    require(policy["schema"] == SCHEMA and policy["execution"] == "READ_ONLY",
            "Unknown qualification policy")
    require(tuple(policy["qualificationSourcePaths"]) == NEW_FILES,
            "Qualification source scope changed")
    require(len(policy["nativeInputs"]) == 16 and WRAPPER in policy["nativeInputs"],
            "Complete original sixteen native inputs required")
    require(policy["originalCatalog"]["state"] == "published"
            and policy["support"]["target"] == SUPPORT
            and policy["support"]["changedMember"] == MEMBER,
            "Original catalog/support scope changed")
    require(policy["originalSource"]["commit"] == ORIGINAL_SHA
            and policy["repairSource"]["commit"] == REPAIR_SHA,
            "Version 1 requires the exact bfdf to 5e78 prerequisites")
    for name in set(policy["nativeInputs"]) | set(policy["repairFiles"]) | set(policy["unchangedSource"]):
        safe_relative(name)
    return policy


def validate_lineage(values, repair_diff, candidate_diff, policy, expected_head):
    require(re.fullmatch(r"[a-f0-9]{40}", expected_head or "") is not None,
            "An exact externally admitted source SHA is required")
    require(len(values) == 5, "Incomplete source identities")
    head, tree, parent, original_tree, repair_tree = values
    require(head == expected_head and head not in
            (policy["originalSource"]["commit"], policy["repairSource"]["commit"]),
            "Candidate source does not match the admitted SHA")
    require(parent == policy["repairSource"]["commit"],
            "Qualification candidate must be the exact direct child of 5e78")
    require(original_tree == policy["originalSource"]["tree"]
            and repair_tree == policy["repairSource"]["tree"],
            "Original source/tree prerequisites changed")
    require(repair_diff == sorted("M\t" + name for name in policy["repairFiles"]),
            "bfdf to 5e78 must retain exactly the accepted two-file repair")
    require(candidate_diff == sorted("A\t" + name for name in NEW_FILES),
            "Only the three new versioned qualification files may change")
    require(re.fullmatch(r"[a-f0-9]{40}", tree) is not None, "Invalid candidate tree")
    return {"commit": head, "tree": tree, "parent": parent}


def git_reader(root, commands):
    env = dict(os.environ, GIT_NO_LAZY_FETCH="1", GIT_TERMINAL_PROMPT="0")
    def run(args, data=None):
        argv = ["git", "-c", "safe.directory=" + str(root), "-C", str(root), *args]
        result = subprocess.run(argv, input=data, stdout=subprocess.PIPE,
                                stderr=subprocess.PIPE, env=env, timeout=30)
        row = {"argv": argv, "exit": result.returncode,
               "stdoutBytes": len(result.stdout), "stdoutSHA256": sha(result.stdout),
               "stderr": result.stderr.decode("utf-8", "replace")}
        if data is None:
            row["stdout"] = result.stdout.decode("utf-8", "replace")
        else:
            row["inputSHA256"] = sha(data)
        commands.append(row)
        require(result.returncode == 0, "Read-only Git command failed: " + " ".join(args[:2]))
        return result.stdout
    return run


def inspect_source(root, expected_head, policy):
    require(re.fullmatch(r"[a-f0-9]{40}", expected_head or "") is not None,
            "An exact externally admitted source SHA is required before any Git command")
    root = Path(root).resolve(strict=True)
    require(root.stat().st_uid == os.geteuid(), "Source checkout owner differs")
    require((root / NEW_FILES[0]).resolve(strict=True) == Path(__file__).resolve(strict=True),
            "Execute the versioned runner from the admitted source checkout")
    commands = []
    git = git_reader(root, commands)
    base = policy["originalSource"]["commit"]
    repair = policy["repairSource"]["commit"]
    values = git(["rev-parse", "HEAD", "HEAD^{tree}", "HEAD^1",
                  base + "^{tree}", repair + "^{tree}"]).decode().splitlines()
    old_diff = git(["diff", "--no-renames", "--name-status", base, repair]).decode().splitlines()
    new_diff = git(["diff", "--no-renames", "--name-status", repair, expected_head]).decode().splitlines()
    identity = validate_lineage(values, sorted(old_diff), sorted(new_diff), policy, expected_head)
    require(not git(["status", "--porcelain=v1", "--untracked-files=normal"]).strip(),
            "Source inspection requires a clean frozen checkout")
    current_paths = sorted(set(policy["nativeInputs"]) | set(policy["repairFiles"])
                           | set(policy["unchangedSource"]) | set(NEW_FILES))
    requests = [(expected_head, name) for name in current_paths]
    for name in sorted(policy["repairFiles"]):
        requests.extend([(base, name), (repair, name)])
    raw = git(["cat-file", "--batch"],
              ("\n".join(commit + ":" + name for commit, name in requests) + "\n").encode())
    stream = io.BytesIO(raw)
    blobs = {}
    for commit, name in requests:
        header = stream.readline().split()
        require(len(header) == 3 and header[1] == b"blob" and header[2].isdigit(),
                "Missing exact Git source blob: " + name)
        length = int(header[2])
        require(length <= MAX_SOURCE_BYTES, "Source blob bound exceeded: " + name)
        body = stream.read(length)
        require(len(body) == length and stream.read(1) == b"\n", "Truncated source blob")
        blobs[(commit, name)] = body
    require(not stream.read(), "Extra bytes in source batch")
    current_inputs = dict(policy["nativeInputs"])
    current_inputs[WRAPPER] = policy["repairFiles"][WRAPPER]["afterSHA256"]
    files = []
    snapshots = {}
    for name in current_paths:
        body = blobs[(expected_head, name)]
        record, materialized = regular_file(inside(root, name), MAX_SOURCE_BYTES, retain=True)
        require(body == materialized, "Working source differs from exact Git blob: " + name)
        expected = current_inputs.get(name, policy["unchangedSource"].get(name))
        if name in policy["repairFiles"]:
            expected = policy["repairFiles"][name]["afterSHA256"]
        if expected is not None:
            require(record["sha256"] == expected, "Pinned source changed: " + name)
        files.append({"path": name, "bytes": record["bytes"], "sha256": record["sha256"]})
        snapshots[name] = record["identity"]
    for name, pin in policy["repairFiles"].items():
        require(sha(blobs[(base, name)]) == pin["beforeSHA256"]
                and sha(blobs[(repair, name)]) == pin["afterSHA256"],
                "Accepted source repair prerequisite changed: " + name)
    return {"schema": SCHEMA, "status": "EXACT_SOURCE_VERIFIED", "source": identity,
            "nativeInputs": current_inputs, "files": files, "commands": commands,
            "directReadOnlyGitCommands": len(commands), "snapshots": snapshots,
            "nativeExecution": "NOT_RUN"}


def source_unchanged(root, proof):
    for name, expected in proof["snapshots"].items():
        require(list(stamp(inside(root, name).lstat())) == expected,
                "Qualified source changed during evidence inspection: " + name)
    commands = []
    head = git_reader(Path(root).resolve(strict=True), commands)(["rev-parse", "HEAD"]).decode().strip()
    require(head == proof["source"]["commit"], "Source ref changed during qualification")
    return commands


def support_inventory(raw, expected_count, expected_decoded):
    result = []
    names = set()
    decoded = 0
    try:
        with zipfile.ZipFile(io.BytesIO(raw)) as packed:
            infos = packed.infolist()
            require(len(infos) == expected_count, "Support member count changed")
            for item in infos:
                name = item.filename.rstrip("/") if item.is_dir() else item.filename
                path = safe_relative(name)
                require(path.parts[0] == SUPPORT and len(path.parts) > 1,
                        "Support member escaped its original root")
                require(item.filename not in names, "Duplicate support member")
                names.add(item.filename)
                mode = item.external_attr >> 16
                kind = stat.S_IFMT(mode)
                require(not item.flag_bits & 1, "Encrypted support member")
                require(kind == (stat.S_IFDIR if item.is_dir() else stat.S_IFREG),
                        "Only original regular files and directories are allowed")
                require(item.compress_type == zipfile.ZIP_DEFLATED,
                        "Support compression method changed")
                decoded += item.file_size
                require(decoded <= expected_decoded, "Support decoded-byte bound exceeded")
                digest = hashlib.sha256()
                count = 0
                with packed.open(item) as contents:
                    while chunk := contents.read(1024**2):
                        count += len(chunk)
                        require(count <= item.file_size, "Support member expanded past declaration")
                        digest.update(chunk)
                require(count == item.file_size, "Support member size differs")
                result.append({"member": item.filename, "bytes": count,
                               "sha256": digest.hexdigest(), "crc32": item.CRC,
                               "mode": mode, "directory": item.is_dir(),
                               "compression": item.compress_type,
                               "creator": item.create_system, "flags": item.flag_bits,
                               "timestamp": list(item.date_time),
                               "commentSHA256": sha(item.comment)})
    except (zipfile.BadZipFile, RuntimeError, EOFError) as error:
        raise Rejection("Invalid complete support archive: " + str(error)) from error
    require(decoded == expected_decoded, "Support decoded total changed")
    return result


def qualify_support(old_raw, new_raw, wrapper, policy):
    pin = policy["support"]
    require(len(old_raw) == pin["bytes"] and sha(old_raw) == pin["sha256"],
            "Genuine original support archive does not match")
    require(len(wrapper) == pin["newWrapperBytes"] and sha(wrapper) == pin["newWrapperSHA256"],
            "Whole candidate wrapper does not match accepted 5e78 source")
    require(0 < len(new_raw) <= pin["bytes"] + pin["maximumCompressedGrowthBytes"],
            "Corrected support ZIP bound exceeded")
    original = support_inventory(old_raw, pin["members"], pin["decodedBytes"])
    current = support_inventory(new_raw, pin["members"], pin["newDecodedBytes"])
    require([row["member"] for row in original] == [row["member"] for row in current],
            "Support membership/order changed")
    require(sum(not row["directory"] for row in original) == pin["regularFiles"],
            "Original support regular-file inventory changed")
    changed = []
    for before, after in zip(original, current):
        if before != after:
            changed.append(before["member"])
            require(before["member"] == pin["changedMember"],
                    "Unapproved support member changed: " + before["member"])
            stable = set(before) - {"bytes", "sha256", "crc32"}
            require(all(before[key] == after[key] for key in stable)
                    and not before["directory"], "Wrapper metadata/permissions changed")
    require(changed == [pin["changedMember"]], "Exactly one whole wrapper change is required")
    with zipfile.ZipFile(io.BytesIO(new_raw)) as packed:
        require(packed.read(pin["changedMember"]) == wrapper,
                "Current archive wrapper differs from the whole tracked source")
    return {"status": "COMPLETE_SUPPORT_RELATION_VERIFIED", "oldSHA256": sha(old_raw),
            "newSHA256": sha(new_raw), "newBytes": len(new_raw),
            "changedMembers": changed, "unchangedRegularFiles": pin["regularFiles"] - 1,
            "originalInventorySHA256": sha(canonical(original)),
            "currentInventorySHA256": sha(canonical(current)),
            "originalMembers": original, "currentMembers": current,
            "nativeExecution": "NOT_RUN"}


def record_list(catalog):
    records = catalog["artifacts"] + catalog["supportArtifacts"]
    require(len(records) == 20 and len({row["target"] for row in records}) == 20,
            "The complete original 15+5 catalog is required")
    require(len(catalog["artifacts"]) == 15 and len(catalog["supportArtifacts"]) == 5
            and catalog["scope"] == "full" and catalog["missingTargets"] == [],
            "Selected or incomplete catalog cannot qualify")
    return records


def qualify_catalog(old_raw, current_raw, prepared_assets, support_proof, source, policy):
    pin = policy["originalCatalog"]
    require(len(old_raw) == pin["bytes"] and sha(old_raw) == pin["sha256"],
            "Original current bfdf catalog does not match")
    original = strict_json(old_raw)
    current = strict_json(current_raw)
    require(original["sourceCommit"] == policy["originalSource"]["commit"]
            and original["state"] == "published"
            and original["releaseTag"] == pin["releaseTag"], "Original catalog provenance changed")
    old_records = record_list(original)
    old_support = next(item for item in old_records if item["target"] == SUPPORT)
    require(old_support["checksum"] == policy["support"]["sha256"] == support_proof["oldSHA256"]
            and old_support["bytes"] == policy["support"]["bytes"],
            "Original support and complete catalog provenance do not join")
    record_list(current)
    expected_inputs = dict(policy["nativeInputs"])
    expected_inputs[WRAPPER] = policy["support"]["newWrapperSHA256"]
    require(source["nativeInputs"] == expected_inputs, "Whole current sixteen-input map differs")
    expected = copy.deepcopy(original)
    expected.update(state="prepared", sourceCommit=source["source"]["commit"],
                    inputSHA256=expected_inputs)
    actual_assets = []
    for item in record_list(expected):
        maximum = item["bytes"]
        if item["target"] == SUPPORT:
            item["bytes"] = support_proof["newBytes"]
            item["checksum"] = support_proof["newSHA256"]
            maximum = policy["support"]["bytes"] + policy["support"]["maximumCompressedGrowthBytes"]
        checked, _ = regular_file(inside(prepared_assets, item["archive"]), maximum)
        require(checked["bytes"] == item["bytes"] and checked["sha256"] == item["checksum"],
                "Prepared whole archive differs: " + item["target"])
        actual_assets.append({"target": item["target"], "archive": item["archive"],
                              "bytes": checked["bytes"], "sha256": checked["sha256"]})
    identity = sha(canonical({item["target"]: item["checksum"] for item in record_list(expected)}))
    expected["contentSHA256"] = identity
    expected["releaseTag"] = "sdk-native-v1-" + identity
    require(expected["releaseTag"] != original["releaseTag"], "Corrected publication identity did not change")
    for item in record_list(expected):
        item["url"] = ("https://github.com/" + original["repository"] + "/releases/download/"
                       + expected["releaseTag"] + "/" + item["archive"])
    require(current == expected,
            "Current catalog changed outside exact source/state/URLs/whole corrected support")
    old_by_target = {item["target"]: item for item in old_records}
    require(sum(item["sha256"] == old_by_target[item["target"]]["checksum"]
                for item in actual_assets) == 19, "Nineteen unchanged full ZIPs required")
    return {"status": "COMPLETE_CATALOG_RELATION_VERIFIED", "source": source["source"],
            "catalogSHA256": sha(current_raw), "catalogBytes": len(current_raw),
            "releaseTag": expected["releaseTag"], "archives": actual_assets,
            "unchangedWholeArchives": 19, "changedArchiveTargets": [SUPPORT],
            "publisherExecuted": False, "installerExecuted": False,
            "nativeExecution": "NOT_RUN"}


def verify_installed_support(installed_root, support_proof, policy):
    """Additional whole-file check; does not replace original installer/source guards."""
    root = Path(installed_root).resolve(strict=True)
    expected_paths = {row["member"].removeprefix(SUPPORT + "/").rstrip("/")
                      for row in support_proof["currentMembers"]}

    def census():
        found = {}
        stack = [inside(root, name) for name in policy["support"]["installPaths"]]
        while stack:
            path = stack.pop()
            relative = path.relative_to(root).as_posix()
            value = path.lstat()
            require(stat.S_ISREG(value.st_mode) or stat.S_ISDIR(value.st_mode),
                    "Unexpected installed support file type: " + relative)
            require(relative not in found, "Overlapping installed support roots")
            found[relative] = list(stamp(value))
            require(len(found) <= len(expected_paths), "Extra installed support member")
            if stat.S_ISDIR(value.st_mode):
                stack.extend(sorted(path.iterdir()))
        require(set(found) == expected_paths, "Installed support membership differs")
        return found

    before = census()
    rows = []
    for member in support_proof["currentMembers"]:
        relative = member["member"].removeprefix(SUPPORT + "/").rstrip("/")
        path = inside(root, relative)
        if member["directory"]:
            value = path.lstat()
            require(stat.S_ISDIR(value.st_mode) and value.st_mode == member["mode"],
                    "Installed support directory differs: " + relative)
            continue
        actual, _ = regular_file(path, member["bytes"])
        require(actual["bytes"] == member["bytes"] and actual["sha256"] == member["sha256"]
                and int(actual["mode"], 8) == stat.S_IMODE(member["mode"]),
                "Installed support file differs from complete current archive: " + relative)
        rows.append({"path": relative, "bytes": actual["bytes"], "sha256": actual["sha256"]})
    require(len(rows) == policy["support"]["regularFiles"], "Installed support count differs")
    require(census() == before, "Installed support changed during complete inspection")
    return {"status": "EXACT_INSTALLED_SUPPORT_FILES_VERIFIED", "files": rows,
            "installerAcceptanceClaimed": False, "nativeExecution": "NOT_RUN"}


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("operation", choices=("inspect-source", "qualify-prepared"))
    parser.add_argument("--root", required=True, type=Path)
    parser.add_argument("--expected-head", required=True)
    parser.add_argument("--original-catalog", type=Path)
    parser.add_argument("--prepared-catalog", type=Path)
    parser.add_argument("--original-support", type=Path)
    parser.add_argument("--prepared-assets", type=Path)
    args = parser.parse_args(argv)
    try:
        policy = load_policy()
        proof = inspect_source(args.root, args.expected_head, policy)
        output = {"schema": SCHEMA, "sourceProof": proof, "producerExecuted": False,
                  "assetWrites": 0, "builds": 0, "nativeExecution": "NOT_RUN"}
        if args.operation == "qualify-prepared":
            require(all((args.original_catalog, args.prepared_catalog,
                         args.original_support, args.prepared_assets)),
                    "All four exact original/prepared paths are required")
            _, old_catalog = regular_file(args.original_catalog, MAX_CATALOG_BYTES, retain=True)
            _, new_catalog = regular_file(args.prepared_catalog, MAX_CATALOG_BYTES, retain=True)
            _, old_support = regular_file(args.original_support, policy["support"]["bytes"], retain=True)
            new_path = inside(args.prepared_assets, SUPPORT + ".zip")
            _, new_support = regular_file(new_path, policy["support"]["bytes"]
                                          + policy["support"]["maximumCompressedGrowthBytes"], retain=True)
            _, wrapper = regular_file(inside(args.root, WRAPPER), MAX_SOURCE_BYTES, retain=True)
            relation = qualify_support(old_support, new_support, wrapper, policy)
            output["support"] = relation
            output["catalog"] = qualify_catalog(old_catalog, new_catalog, args.prepared_assets,
                                                relation, proof, policy)
            output["status"] = "PREPARED_RELATIONS_VERIFIED_NOT_NATIVE_ACCEPTANCE"
        else:
            output["status"] = "SOURCE_ONLY_VERIFIED"
        output["finalSourceReadCommands"] = source_unchanged(args.root, proof)
        output["actualReadOnlyGitCommands"] = len(proof["commands"]) + len(output["finalSourceReadCommands"])
        print(json.dumps(output, sort_keys=True))
        return 0
    except (Rejection, OSError, KeyError, TypeError, ValueError, subprocess.TimeoutExpired) as error:
        print(json.dumps({"schema": SCHEMA, "status": "REJECTED", "reason": str(error),
                          "producerExecuted": False, "assetWrites": 0,
                          "nativeExecution": "NOT_RUN"}))
        return 2


if __name__ == "__main__":
    sys.exit(main())
