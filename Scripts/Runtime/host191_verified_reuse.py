#!/usr/bin/env python3
"""Reuse one fully authenticated Host191 execution; never run or relabel tests.

The original validator and archive policy remain unchanged. The new receipt
distinguishes current input admission from the original EXECUTED_PASS result.
"""
from pathlib import Path, PurePosixPath
import argparse
import copy
import hashlib
import importlib.util
import json
import os
import shutil
import stat
import sys
import time
import zipfile

sys.dont_write_bytecode = True
ROOT = Path(__file__).resolve().parents[2]
ORIGIN = {"repository": "davidpovarsky/hanlin-ai", "runID": "46291525373",
          "runAttempt": "1", "jobID": 141435987203,
          "sourceCommit": "2aeabcff4035ae1c2b2171a884e977faea7005c5",
          "sourceTree": "a9a6dcd11a25e09175d1b3592abbf0b46eee50d0",
          "artifactID": 15323220233}
ARTIFACT = {"bytes": 77398215,
            "sha256": "84d304fcf2eee3edbccba4a4acc44c53521ed05e205b2f3c14c450b79d1e95a5"}
INPUT_SHA = "51929eda52d31bce18601044f8311e8247bc1e3623e67b19c8d9f7d2aed2fdbb"
PINS = json.loads(r'''{
  "app-split-evidence/composition-prepare.receipt.json": {
    "bytes": 113029,
    "sha256": "b5c9e00f1c972f0bac508ae92b476b4a21ecfc8fcd67a202dfeb5f4b5ca5f487"
  },
  "app-split-evidence/composition-inputs.receipt.json": {
    "bytes": 153170,
    "sha256": "82417e2eb343c117abb480c76db9a2c2ba6afb617f4054117244d244987aeb0f"
  },
  "app-split-evidence/composition-current-host-copies.json": {
    "bytes": 16471,
    "sha256": "d57dfe101dcff378423d30a4b25515c4173713f43c9a65d26c3cd0afb9ab1691"
  },
  "app-split-evidence/composition-current-runtime-artifact-preparation.json": {
    "bytes": 8241,
    "sha256": "d40eda5d84497ba8e277d690ac44c9e9cdeb00169d87dd0bfcedb70a68df76e2"
  },
  "app-split-evidence/composition-prepare-current-original-host191.command.json": {
    "bytes": 754,
    "sha256": "e66e781091a45ebfe31e917804dd3c2c9d48c23519b830d82a8ede695315f371"
  },
  "app-split-evidence/composition-prepare-current-original-host191.log": {
    "bytes": 22702,
    "sha256": "a6cc3222bd9727ee854370858e9cb115f094255fd596b191d8d6d02af076a466"
  },
  "app-split-evidence/composition-prepare-current-host191-copy-verification.command.json": {
    "bytes": 779,
    "sha256": "acc3905970330d1d6686a332415f99f6ef5ce2f7b21e148263229a14ea3a2f76"
  },
  "app-split-evidence/composition-prepare-current-host191-copy-verification.log": {
    "bytes": 826,
    "sha256": "663decefaa17ad2e433343dcc2562fd457476e96d4075522dc3ab7de70a84d56"
  },
  "app-split-evidence/composition-prepare-current-host191-after-original-core.command.json": {
    "bytes": 827,
    "sha256": "25e0c3751af796e65d0927b304751aa43ad1a7e829d521cde1cc83c14ca61d2b"
  },
  "app-split-evidence/composition-prepare-current-host191-after-original-core.log": {
    "bytes": 826,
    "sha256": "663decefaa17ad2e433343dcc2562fd457476e96d4075522dc3ab7de70a84d56"
  },
  "app-split-evidence/host-test-evidence.json": {
    "bytes": 52481,
    "sha256": "507190a45cb18f180f1cb3c3fdf59bbb7bdd6d6c05a8a11d3c18bf31abba2d3b"
  },
  "app-split-evidence/host-tests-current.log": {
    "bytes": 19403,
    "sha256": "8f65e406ba1dbec24def9ea5ab2f18bfcff25d6693e87245862030c3b96b7dc9"
  },
  "app-split-evidence/package-lifecycle.log": {
    "bytes": 896,
    "sha256": "41c2ea2ad176fd42051f8f058c7a1391108f24a500fbf49009098d560a46512c"
  },
  "app-split-evidence/miniapp-cli-relocation.log": {
    "bytes": 221,
    "sha256": "a8a456d3f8f58d3e24257428a88b23e8d07132ed857811fc68687851d054a619"
  },
  "runtime-host/RuntimeHostResources.zip": {
    "bytes": 81951119,
    "sha256": "f4a6908c32709a7b5602ebed00ce62c83d6d232ade9e70818513100972112e99"
  },
  "runtime-host/host-metadata.json": {
    "bytes": 584,
    "sha256": "4478f08897b75342a921fb440a5fb76c494d52aa040c5f753756c747aec50080"
  },
  "runtime-host/runtime-host.sha256": {
    "bytes": 91,
    "sha256": "efcf437dac4e812ce40de88fb68c9b1c73596de48616cc2791dc38434ff1f271"
  }
}''')
DOCUMENTS = json.loads(r'''{
  "docs/miniapp-sdk/MANIFEST_REFERENCE.md": {
    "bytes": 146477,
    "sha256": "ed56ae4e9700572287b05b7e814ba98439e33f9fd3fd264718d5b0e588da261e"
  },
  "docs/miniapp-sdk/extension-reachability.json": {
    "bytes": 236449,
    "sha256": "b10b915141ab657c29b6c606753401668bf5a6102bd69bac1ee65a6c853d09e3"
  },
  "docs/miniapp-sdk/extension-reachability.md": {
    "bytes": 41379,
    "sha256": "5ae81f03702903cd5c1a898a15826f5d11bc728cab2bfc1a540a1a072ef9fae4"
  },
  "docs/miniapp-sdk/source-inventory.json": {
    "bytes": 571227,
    "sha256": "17050062096157dd0272c25aa5afbcb842592a5f79cbc9e4469eb01cd908cb2c"
  }
}''')
VALIDATORS = json.loads(r'''[
  {
    "path": "Scripts/Runtime/host_test_proof_sdk_mini.py",
    "bytes": 29896,
    "sha256": "3f268aab18d79c80fbe14dc7f6c3251700bffeb7d4abe32a1fc8c0d4f28c7593"
  },
  {
    "path": "docs/ci/HOST_TEST_PROOF_SDK_MINI_191.md",
    "bytes": 1958,
    "sha256": "e3a952fce744e4dcf54c6685d83973deda58d8711da2ca63597b2c15149df43e"
  }
]''')
MODE = "host191-verified-reuse-v1"
STATUS = "REUSED_VERIFIED_PASS"
LOGS = (("host", "host-tests-current.log", 191),
        ("lifecycle", "package-lifecycle.log", 7),
        ("relocatedCLI", "miniapp-cli-relocation.log", 1))


def require(value, message):
    if not value:
        raise ValueError(message)


def live():
    require(time.time() < float(os.environ["COMPOSITION_ROUTE_STARTED_UNIX"]) + 12480,
            "Original finite job clock exhausted")
    require(shutil.disk_usage(ROOT).free >= 1024**3, "Original 1GiB live floor")


def stable(value):
    return tuple(getattr(value, "st_" + key) for key in
                 ("dev", "ino", "size", "mtime_ns", "ctime_ns", "mode", "uid", "gid", "nlink"))


def physical(path):
    path = Path(path).absolute()
    require(path.resolve(strict=False) == path and not path.is_symlink(), "Aliased proof path")
    return path


def reference(path, maximum=128 * 1024**2):
    path = physical(path)
    descriptor = os.open(path, os.O_RDONLY | os.O_NOFOLLOW)
    try:
        before = os.fstat(descriptor)
        require(stat.S_ISREG(before.st_mode) and before.st_uid == os.geteuid()
                and before.st_nlink == 1 and 0 <= before.st_size <= maximum,
                "Bounded owned regular proof file required")
        whole = hashlib.sha256()
        count = 0
        while True:
            live()
            block = os.read(descriptor, 1024**2)
            if not block:
                break
            count += len(block)
            require(count <= before.st_size, "Proof file grew during read")
            whole.update(block)
        require(count == before.st_size and stable(before) == stable(os.fstat(descriptor)),
                "Proof file changed during read")
    finally:
        os.close(descriptor)
    return {"bytes": count, "sha256": whole.hexdigest()}


def checked(path, pin):
    path = physical(path)
    descriptor = os.open(path, os.O_RDONLY | os.O_NOFOLLOW)
    try:
        before = os.fstat(descriptor)
        require(stat.S_ISREG(before.st_mode) and before.st_uid == os.geteuid()
                and before.st_nlink == 1 and before.st_size == pin["bytes"],
                "Exact bounded owned original proof required")
        blocks = []
        count = 0
        whole = hashlib.sha256()
        while True:
            live()
            block = os.read(descriptor, 1024**2)
            if not block:
                break
            count += len(block)
            require(count <= pin["bytes"], "Original proof grew")
            whole.update(block)
            blocks.append(block)
        require(count == pin["bytes"] and whole.hexdigest() == pin["sha256"]
                and stable(before) == stable(os.fstat(descriptor)),
                "Whole original proof pin/identity differs: " + str(path))
        return b"".join(blocks)
    finally:
        os.close(descriptor)


def create(path, data):
    path = physical(path)
    path.parent.mkdir(parents=True, exist_ok=True)
    descriptor = os.open(path, os.O_WRONLY | os.O_CREAT | os.O_EXCL | os.O_NOFOLLOW, 0o644)
    try:
        view = memoryview(data)
        while view:
            live()
            count = os.write(descriptor, view)
            require(count > 0, "Proof write made no progress")
            view = view[count:]
        os.fchmod(descriptor, 0o644)
        os.fsync(descriptor)
    finally:
        os.close(descriptor)
    expected = {"bytes": len(data), "sha256": hashlib.sha256(data).hexdigest()}
    require(reference(path, len(data)) == expected, "Whole proof readback differs")
    return expected


def copy_exact(source, destination, pin):
    checked(source, pin)
    source, destination = physical(source), physical(destination)
    require(not destination.exists(), "Reuse destination already exists")
    destination.parent.mkdir(parents=True, exist_ok=True)
    before = source.stat()
    with source.open("rb") as reader, destination.open("xb") as writer:
        while True:
            live()
            block = reader.read(1024**2)
            if not block:
                break
            writer.write(block)
        writer.flush()
        os.fsync(writer.fileno())
        os.fchmod(writer.fileno(), 0o644)
    require(stable(before) == stable(source.stat()), "Original changed during copy")
    checked(source, pin)
    checked(destination, pin)


def original_reader():
    for row in VALIDATORS:
        checked(ROOT / row["path"], {key: row[key] for key in ("bytes", "sha256")})
    # Imports use the genuine current repository. No source, runtime, current
    # binding or validator function is monkeypatched to an earlier execution.
    sys.path.insert(0, str(ROOT / "Scripts/Runtime"))
    spec = importlib.util.spec_from_file_location(
        "original_sdk_mini_host_validator", ROOT / VALIDATORS[0]["path"])
    result = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(result)
    return result


def archive_policy():
    spec = importlib.util.spec_from_file_location(
        "original_host_archive_policy", ROOT / "Scripts/Runtime/runtime_host_archive.py")
    result = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(result)
    return result


def origin_root():
    return physical(Path(os.environ["SPLIT_EVIDENCE"]) / "host191-original-46291525373")


def original_file(name):
    return origin_root() / name


def verify_origin(reader):
    for name, pin in PINS.items():
        checked(original_file(name), pin)
    prior = json.loads(original_file("app-split-evidence/composition-prepare.receipt.json").read_text())
    initial = json.loads(original_file("app-split-evidence/composition-inputs.receipt.json").read_text())
    require(prior["status"] == "FAIL" and prior["failure"] == {
        "type": "ValueError",
        "message": "A declared unchanged native/support archive changed: ReactNativeHeaders"},
        "Literal preparation failure must remain unchanged")
    require(prior["allKnownGroupsClosed"] is True and len(prior["commands"]) == 46
            and initial["status"] == "PASS_CURRENT_INPUTS"
            and initial["allKnownGroupsClosed"] is True and len(initial["commands"]) == 9,
            "Complete original preparation/input closure is required")
    require(all(row["closed"] is True and row["exitCode"] == 0 and not row["signals"]
                for row in prior["commands"] + initial["commands"]),
            "An original command was not positively closed")
    result = json.loads(original_file("app-split-evidence/host-test-evidence.json").read_text())
    old = result["currentSourceBinding"]
    require(result["schemaVersion"] == 2 and result["cohort"] == "sdk-mini-191-v1"
            and result["status"] == "EXECUTED_PASS"
            and result["executedCurrentHostTests"] is True
            and result["validatorSources"] == VALIDATORS
            and {key: old[key] for key in ("sourceCommit", "sourceTree", "runID", "runAttempt")}
                == {key: ORIGIN[key] for key in ("sourceCommit", "sourceTree", "runID", "runAttempt")}
            and len(old["sourceInputs"]) == 151 and old["inputSHA256"] == INPUT_SHA
            and reader.identity(old["sourceInputs"]) == INPUT_SHA,
            "Original Host source/execution identity differs")
    for key, name, count in LOGS:
        pin = PINS["app-split-evidence/" + name]
        require(result["currentLogs"][name] == {"path": "build/app-split-evidence/" + name, **pin},
                "Original log reference changed")
        observed = reader.summary(checked(original_file("app-split-evidence/" + name), pin).decode(), count)
        require(observed == result["results"][key], "Original case order, count or result changed")
    for suffix in ("current-original-host191", "current-host191-copy-verification",
                   "current-host191-after-original-core"):
        name = "composition-prepare-" + suffix
        command = json.loads(original_file("app-split-evidence/" + name + ".command.json").read_text())
        log = original_file("app-split-evidence/" + name + ".log")
        require(command in prior["commands"] and command["closed"] is True
                and command["exitCode"] == 0 and not command["signals"]
                and {key: command["original"][key] for key in ("bytes", "sha256")} == reference(log),
                "Original Host/validation command or positive closure changed")
        if suffix != "current-original-host191":
            verified = json.loads(log.read_text())
            require(verified["status"] == "EXECUTED_PASS"
                    and verified["currentSourceCommit"] == ORIGIN["sourceCommit"]
                    and verified["currentRunID"] == ORIGIN["runID"]
                    and verified["sourceInputSHA256"] == INPUT_SHA
                    and verified["counts"] == {key: item["counts"] for key, item in result["results"].items()}
                    and verified["packedArchiveValidation"] == "EXECUTED_PASS"
                    and verified["packedJitless"] == "EXECUTED_PASS",
                    "Original packed/Host verification did not pass")
    metadata = json.loads(original_file("runtime-host/host-metadata.json").read_text())
    require(metadata["tests"] == "passed" and metadata["jitlessArchiveSmoke"] == "passed"
            and metadata["hostTests"] == "EXECUTED_PASS"
            and metadata["hostTestEvidence"] == {
                "path": "build/app-split-evidence/host-test-evidence.json",
                **PINS["app-split-evidence/host-test-evidence.json"]}
            and metadata["archiveSha256"] == PINS["runtime-host/RuntimeHostResources.zip"]["sha256"],
            "Original Host metadata/payload join differs")
    return result, metadata


def same_sdk_inputs(reader, original, current):
    # Keep the original four-path documentation policy exactly. Source-input
    # records also have to match outside that existing allowlist.
    reader.same_sdk(original, current)
    def inputs(value):
        rows = value["sourceInputs"]
        result = {row["path"]: row["sha256"] for row in rows}
        require(len(result) == len(rows), "Duplicate SDK source-input record")
        return result
    before, after = inputs(original), inputs(current)
    require(before.keys() == after.keys()
            and all(before[name] == after[name] for name in before
                    if name not in reader.DOCUMENTATION_DRIFT),
            "SDK source-input drift extends beyond the original documentation policy")
    return sorted(name for name in before if before[name] != after[name])


def current_admission(reader, original, metadata, archive):
    require(os.environ.get("HOST_PROOF_MODE") == MODE
            and os.environ.get("HOST_PROOF_RUN_ID") == ORIGIN["runID"],
            "Explicit original Host reuse mode/identity required")
    current = reader.current_binding()
    require(current["sourceCommit"] == os.environ["GITHUB_SHA"]
            and current["sourceCommit"] != ORIGIN["sourceCommit"]
            and current["runID"] != ORIGIN["runID"]
            and current["sourceInputs"] == original["currentSourceBinding"]["sourceInputs"]
            and current["inputSHA256"] == INPUT_SHA
            and reader.validators() == original["validatorSources"],
            "Current complete Host source or original validator changed")
    actual_runtime = reader.runtime()
    require(actual_runtime == original["runtime"],
            "Actual Node/Python/Darwin/architecture/Xcode runtime differs; no test fallback")
    inventory = json.loads(checked(ROOT / "docs/miniapp-sdk/source-inventory.json",
                                   reference(ROOT / "docs/miniapp-sdk/source-inventory.json", 8 * 1024**2)))
    require(inventory["sourceCommit"] == os.environ["GITHUB_SHA"],
            "The current SDK audit must come from the genuine current source")
    policy = archive_policy()
    source = ROOT / reader.HOST
    fingerprint = policy.input_hash(source, json.dumps(actual_runtime["node"]))
    require(fingerprint == metadata["sourceInputsHash"],
            "Current dependency/SDK/input fingerprint changed; no test fallback")
    errors = policy.validate_archive(archive, source, check_sources=True)
    require(not errors, "Original complete Host/archive/source policy refused reuse: " + repr(errors))
    return {"currentSourceBinding": current, "runtime": actual_runtime,
            "sourceInputsHash": fingerprint,
            "validatorSources": original["validatorSources"]}


def sdk_installation_roots():
    """Bind installation locations to original commands and this exact owner role."""
    prior_name = "app-split-evidence/composition-prepare.receipt.json"
    prior = json.loads(checked(original_file(prior_name), PINS[prior_name]))
    old_root = "/Users/runner/work/_temp/hanlin-sdk-mini-composition-46291525373-1/current-producer"
    for engine in ("expo", "nativescript"):
        argv = ["node", "Scripts/MiniApps/install-tooling.mjs",
                "--engine=" + engine, "--ignore-scripts"]
        commands = [row for row in prior["commands"] if row["argv"] == argv]
        require(len(commands) == 1 and commands[0]["cwd"] == old_root
                and commands[0]["exitCode"] == 0 and commands[0]["closed"] is True
                and commands[0]["signals"] == [],
                "Original exact npm producer/root/closure differs")
    run_id, attempt = os.environ["GITHUB_RUN_ID"], os.environ["GITHUB_RUN_ATTEMPT"]
    require(all(value.isascii() and value.isdecimal() and int(value) > 0
                for value in (run_id, attempt)) and run_id != ORIGIN["runID"],
            "Fresh actual run/attempt identity required for SDK relocation")
    temporary = physical(Path(os.environ["RUNNER_TEMP"]))
    producer = physical(temporary / ("hanlin-sdk-mini-composition-" + run_id + "-" + attempt)
                        / "current-producer")
    workspace = physical(Path(os.environ["GITHUB_WORKSPACE"]))
    require(ROOT in (producer, workspace) and producer.is_dir(),
            "Current SDK producer must be the original controller's physical run role")
    return {"originalProducer": old_root, "currentProducer": str(producer),
            "originalRunID": ORIGIN["runID"], "originalRunAttempt": ORIGIN["runAttempt"],
            "currentRunID": run_id, "currentRunAttempt": attempt}


def same_sdk_after_installation_relocation(reader, original, current, roots):
    """Only two authenticated npm --prefix operands are location provenance."""
    require(set(original["engines"]) == set(current["engines"])
            == {"expo", "nativescript", "scriptwidget"},
            "The exact original three SDK engines are required")
    before = copy.deepcopy(original)
    relocations = []
    for engine, folder in (("expo", "Expo"), ("nativescript", "NativeScript")):
        old_prefix = roots["originalProducer"] + "/Scripts/" + folder
        new_prefix = roots["currentProducer"] + "/Scripts/" + folder
        for prefix in (old_prefix, new_prefix):
            value = PurePosixPath(prefix)
            require(value.is_absolute() and str(value) == prefix
                    and ".." not in value.parts,
                    "Installation prefix must be an exact canonical absolute path")
        expected = ["npm", "ci", "--ignore-scripts", "--no-audit", "--no-fund", "--prefix"]
        old_command = original["engines"][engine]["installation"]["command"]
        new_command = current["engines"][engine]["installation"]["command"]
        require(old_prefix != new_prefix and old_command == expected + [old_prefix]
                and new_command == expected + [new_prefix],
                "Only the exact original/current npm installation prefix may relocate")
        # Comparison-only copy. The two raw manifests and shipping bytes are never rewritten.
        before["engines"][engine]["installation"]["command"] = list(new_command)
        relocations.append({"engine": engine, "field": "installation.command[6]",
                            "original": old_prefix, "current": new_prefix})
    changes = same_sdk_inputs(reader, before, current)
    return {"documentationChanges": changes, "installationRelocations": relocations,
            "allOtherContractFieldsUnchanged": True}


def retain_sdk_manifest_pair(old_bytes, current_bytes):
    """Retain raw complete objects before either contract comparison can refuse."""
    old_pin = {"bytes": 5272483,
               "sha256": "80204c5b4041bbcb1529cb2178fc402a4bc3f124ebf8649ee62bc79154deba57"}
    require(len(old_bytes) == old_pin["bytes"]
            and hashlib.sha256(old_bytes).hexdigest() == old_pin["sha256"]
            and len(current_bytes) <= 16 * 1024**2,
            "Whole original/current SDK manifests must be bounded and authenticated")
    destination = physical(Path(os.environ["SPLIT_EVIDENCE"]) / "host191-sdk-comparison")
    require(not destination.exists() and not destination.is_symlink(),
            "SDK comparison evidence must be create-only")
    files = {}
    for role, data in (("original", old_bytes), ("current", current_bytes)):
        name = role + ".miniapp-sdk.original.json"
        files[role] = {"name": name, **create(destination / name, data)}
    observation = {"schemaVersion": 1, "status": "RAW_INPUTS_RETAINED_NOT_ADMITTED",
                   "files": files, "originalHostRunID": ORIGIN["runID"],
                   "currentRunID": os.environ["GITHUB_RUN_ID"],
                   "currentRunAttempt": os.environ["GITHUB_RUN_ATTEMPT"],
                   "comparisonOnly": True, "historicalEvidenceRewritten": False}
    pin = create(destination / "observation.json",
                 (json.dumps(observation, sort_keys=True, indent=2) + "\n").encode())
    return {"receipt": pin, **observation}


def stage_members(stage, manifest):
    stage = physical(stage)
    expected = {row["path"]: {"bytes": row["bytes"], "sha256": row["sha256"]}
                for row in manifest["files"]}
    require(len(expected) == len(manifest["files"]), "Duplicate staged SDK payload")
    observed = {}
    total = 0
    for directory, directories, names in os.walk(stage, followlinks=False):
        live()
        for name in directories:
            require(not (Path(directory) / name).is_symlink(), "SDK staging contains a directory alias")
        for name in names:
            path = Path(directory) / name
            relative = path.relative_to(stage).as_posix()
            require(not path.is_symlink(), "SDK staging contains a file alias")
            pin = reference(path, 128 * 1024**2)
            total += pin["bytes"]
            require(total <= 1024**3 and len(observed) < 100000, "Current staged SDK exceeds its explicit bound")
            observed[relative] = pin
    require(set(observed) == set(expected) | {"miniapp-sdk.json"}
            and {name: observed[name] for name in expected} == expected,
            "Genuine staged SDK physical inventory differs from its whole manifest")
    return observed


def repack_current_sdk(reader, old_archive, output, stage):
    """Original non-SDK payload plus genuine current SDK; no source metadata invention."""
    current_manifest_bytes = checked(stage / "miniapp-sdk.json",
                                     reference(stage / "miniapp-sdk.json", 16 * 1024**2))
    manifest = json.loads(current_manifest_bytes)
    files = stage_members(stage, manifest)
    with zipfile.ZipFile(old_archive) as previous:
        old_manifest_bytes = previous.read("MiniAppSDK/miniapp-sdk.json")
        observation = retain_sdk_manifest_pair(old_manifest_bytes, current_manifest_bytes)
        old_sdk = json.loads(old_manifest_bytes)
        roots = sdk_installation_roots()
        comparison = same_sdk_after_installation_relocation(reader, old_sdk, manifest, roots)
        changed_documents = comparison["documentationChanges"]
        non_sdk = reader.zip_payload(previous)
        require(not output.exists(), "Fresh current packed Host destination required")
        output.parent.mkdir(parents=True, exist_ok=True)
        with zipfile.ZipFile(output, "x", compression=zipfile.ZIP_DEFLATED, compresslevel=6) as packed:
            seen = set()
            for info in previous.infolist():
                live()
                name = reader.canonical_name(info.filename.rstrip("/"))
                require(name not in seen and stat.S_IFMT(info.external_attr >> 16)
                        in (0, stat.S_IFREG, stat.S_IFDIR), "Ambiguous/nonregular original Host member")
                seen.add(name)
                if name == "MiniAppSDK" or name.startswith("MiniAppSDK/"):
                    continue
                item = copy.copy(info)
                if info.is_dir():
                    packed.writestr(item, b"")
                else:
                    with previous.open(info) as source, packed.open(item, "w", force_zip64=True) as target:
                        while True:
                            live()
                            block = source.read(1024**2)
                            if not block:
                                break
                            target.write(block)
                            require(output.stat().st_size <= 128 * 1024**2, "Current Host ZIP cap")
            for name in sorted(files):
                path = stage / name
                checked(path, files[name])
                item = zipfile.ZipInfo("MiniAppSDK/" + name, (1980, 1, 1, 0, 0, 0))
                item.create_system = 3
                item.external_attr = (path.stat().st_mode & 0xffff) << 16
                item.compress_type = zipfile.ZIP_DEFLATED
                with path.open("rb") as source, packed.open(item, "w", force_zip64=True) as target:
                    while True:
                        live()
                        block = source.read(1024**2)
                        if not block:
                            break
                        target.write(block)
                        require(output.stat().st_size <= 128 * 1024**2, "Current Host ZIP cap")
                checked(path, files[name])
        require(output.stat().st_size <= 128 * 1024**2, "Current Host terminal ZIP cap")
        with zipfile.ZipFile(output) as current:
            require(reader.zip_payload(current) == non_sdk,
                    "Repacking changed an original non-SDK module/dependency byte")
            require(json.loads(current.read("MiniAppSDK/miniapp-sdk.json")) == manifest,
                    "Current SDK manifest differs from the original staging output")
            require(same_sdk_after_installation_relocation(reader, old_sdk, manifest, roots)
                    == comparison, "SDK relocation proof changed during repacking")
    require(stage_members(stage, manifest) == files, "Staged SDK changed during repacking")
    return {"originalArchive": PINS["runtime-host/RuntimeHostResources.zip"],
            "currentArchive": reference(output), "stagedSDK": files["miniapp-sdk.json"],
            "stagedSDKBytes": sum(row["bytes"] for row in files.values()),
            "sdkContractObservation": observation,
            "installationProvenance": {"roots": roots, **comparison},
            "nonSDKPayload": non_sdk, "documentationChanges": changed_documents,
            "documentationPolicy": sorted(reader.DOCUMENTATION_DRIFT),
            "originalSameSDKValidatorUsed": True}


def extract_originals(artifact):
    require(reference(artifact, 80 * 1024**2) == ARTIFACT, "Original artifact bytes changed")
    destination = origin_root()
    require(not destination.exists(), "Fresh original-proof destination required")
    destination.mkdir(parents=True, mode=0o700)
    with zipfile.ZipFile(artifact) as packed:
        infos = packed.infolist()
        require(len(infos) == 140 and sum(item.file_size for item in infos) == 87761424,
                "Original artifact membership changed")
        table = {}
        for item in infos:
            name = item.filename
            parts = name.rstrip("/").split("/")
            require(name == item.orig_filename and name and not name.startswith("/")
                    and "\\" not in name and ":" not in name and "\0" not in name
                    and all(part not in ("", ".", "..") for part in parts)
                    and name not in table and not item.flag_bits & 1
                    and stat.S_IFMT(item.external_attr >> 16) in (0, stat.S_IFREG, stat.S_IFDIR),
                    "Unsafe or ambiguous original artifact member")
            table[name] = item
        require(set(PINS).issubset(table), "Required original evidence/payload member absent")
        for name, pin in PINS.items():
            live()
            item = table[name]
            require(not item.is_dir() and item.file_size == pin["bytes"],
                    "Original member size differs")
            target = destination / name
            target.parent.mkdir(parents=True, exist_ok=True)
            whole = hashlib.sha256()
            count = 0
            with packed.open(item) as reader, target.open("xb") as writer:
                while True:
                    live()
                    block = reader.read(1024**2)
                    if not block:
                        break
                    count += len(block)
                    require(count <= pin["bytes"], "Member stream grew")
                    whole.update(block)
                    writer.write(block)
                writer.flush()
                os.fsync(writer.fileno())
                os.fchmod(writer.fileno(), 0o644)
            require(count == pin["bytes"] and whole.hexdigest() == pin["sha256"],
                    "Whole original member changed")
            checked(target, pin)
    require(reference(artifact, 80 * 1024**2) == ARTIFACT, "Artifact changed while read")


def restore(artifact):
    extract_originals(artifact)
    reader = original_reader()
    original, old_metadata = verify_origin(reader)
    stage = physical(ROOT / "build/host191-reuse-sdk/MiniAppSDK")
    output = ROOT / "build/runtime-host/RuntimeHostResources.zip"
    repack = repack_current_sdk(reader, original_file("runtime-host/RuntimeHostResources.zip"),
                                output, stage)
    # The original execution metadata is retained whole in origin_root().
    # New metadata describes the newly packed current SDK and explicitly reused
    # Host/JITless events, without changing the old EXECUTED_PASS object.
    current_runtime = reader.runtime()
    require(current_runtime == original["runtime"], "Actual runtime changed before current packing admission")
    fingerprint = archive_policy().input_hash(ROOT / reader.HOST, json.dumps(current_runtime["node"]))
    metadata = {**old_metadata, "archiveSha256": repack["currentArchive"]["sha256"],
                "sourceInputsHash": fingerprint, "hostTests": STATUS,
                "jitlessArchiveSmokeStatus": STATUS, "executedCurrentJitlessSmoke": False,
                "hostExecutionOrigin": ORIGIN}
    metadata_bytes = (json.dumps(metadata, indent=2) + "\n").encode()
    metadata_pin = create(ROOT / "build/runtime-host/host-metadata.json", metadata_bytes)
    create(ROOT / "build/runtime-host/runtime-host.sha256",
           (repack["currentArchive"]["sha256"] + "  RuntimeHostResources.zip\n").encode())
    admission = current_admission(reader, original, metadata, output)
    for name in ("host-test-evidence.json", "host-tests-current.log",
                 "package-lifecycle.log", "miniapp-cli-relocation.log"):
        copy_exact(original_file("app-split-evidence/" + name),
                   Path(os.environ["SPLIT_EVIDENCE"]) / name,
                   PINS["app-split-evidence/" + name])
    result = {"schemaVersion": 1, "status": STATUS, "origin": ORIGIN,
              "originalArtifact": ARTIFACT, "originalOverallStatus": "FAIL",
              "originalHostStatus": "EXECUTED_PASS", "executedCurrentHostTests": False,
              "originalEvidence": PINS["app-split-evidence/host-test-evidence.json"],
              "results": original["results"], **admission, "repacking": repack,
              "originalGeneratedDocuments": DOCUMENTS,
              "currentMetadata": metadata_pin, "packedArchive": repack["currentArchive"],
              "packedJitless": {"status": STATUS, "origin": ORIGIN},
              "historicalEvidenceRewritten": False, "automaticTestFallback": False}
    create(Path(os.environ["SPLIT_EVIDENCE"]) / "host191-reuse.json",
           (json.dumps(result, sort_keys=True, indent=2) + "\n").encode())
    return result


def verify(metadata_path):
    metadata_path = physical(metadata_path)
    require(metadata_path == ROOT / "build/runtime-host/host-metadata.json",
            "Only the fixed current metadata role is supported")
    reader = original_reader()
    original, old_metadata = verify_origin(reader)
    receipt = physical(Path(os.environ["SPLIT_EVIDENCE"]) / "host191-reuse.json")
    receipt_pin = reference(receipt, 32 * 1024**2)
    result = json.loads(checked(receipt, receipt_pin))
    metadata = json.loads(checked(metadata_path, result["currentMetadata"]))
    for name in ("host-test-evidence.json", "host-tests-current.log",
                 "package-lifecycle.log", "miniapp-cli-relocation.log"):
        checked(Path(os.environ["SPLIT_EVIDENCE"]) / name, PINS["app-split-evidence/" + name])
    archive = metadata_path.parent / "RuntimeHostResources.zip"
    checked(archive, result["packedArchive"])
    admission = current_admission(reader, original, metadata, archive)
    require(metadata["hostTests"] == STATUS and metadata["hostExecutionOrigin"] == ORIGIN
            and metadata["jitlessArchiveSmokeStatus"] == STATUS
            and metadata["executedCurrentJitlessSmoke"] is False
            and metadata["jitlessArchiveSmoke"] == old_metadata["jitlessArchiveSmoke"] == "passed"
            and metadata["tests"] == old_metadata["tests"] == "passed"
            and metadata["hostTestEvidence"] == old_metadata["hostTestEvidence"]
            and metadata["archiveSha256"] == result["packedArchive"]["sha256"],
            "Current metadata lost explicit original execution scope")
    with zipfile.ZipFile(original_file("runtime-host/RuntimeHostResources.zip")) as before, \
         zipfile.ZipFile(archive) as after:
        old_payload = reader.zip_payload(before)
        require(reader.zip_payload(after) == old_payload == result["repacking"]["nonSDKPayload"],
                "A current non-SDK dependency/module differs from the tested original")
        old_bytes = before.read("MiniAppSDK/miniapp-sdk.json")
        new_bytes = after.read("MiniAppSDK/miniapp-sdk.json")
        old_sdk, new_sdk = json.loads(old_bytes), json.loads(new_bytes)
        held = result["repacking"]["sdkContractObservation"]
        comparison_root = physical(Path(os.environ["SPLIT_EVIDENCE"]) / "host191-sdk-comparison")
        observation = json.loads(checked(comparison_root / "observation.json", held["receipt"]))
        require({key: value for key, value in held.items() if key != "receipt"} == observation
                and observation["schemaVersion"] == 1
                and observation["status"] == "RAW_INPUTS_RETAINED_NOT_ADMITTED"
                and set(observation["files"]) == {"original", "current"}
                and observation["originalHostRunID"] == ORIGIN["runID"]
                and observation["currentRunID"] == os.environ["GITHUB_RUN_ID"]
                and observation["currentRunAttempt"] == os.environ["GITHUB_RUN_ATTEMPT"]
                and observation["comparisonOnly"] is True
                and observation["historicalEvidenceRewritten"] is False,
                "Raw SDK comparison custody differs")
        for role, data in (("original", old_bytes), ("current", new_bytes)):
            pin = observation["files"][role]
            require(pin["name"] == role + ".miniapp-sdk.original.json"
                    and checked(comparison_root / pin["name"], pin) == data,
                    "Raw old/current SDK object differs from its authenticated archive")
        roots = sdk_installation_roots()
        comparison = same_sdk_after_installation_relocation(reader, old_sdk, new_sdk, roots)
        require(result["repacking"]["installationProvenance"] == {"roots": roots, **comparison},
                "Exact installation provenance proof differs")
        changes = comparison["documentationChanges"]
    require(result["status"] == STATUS and result["origin"] == ORIGIN
            and result["originalOverallStatus"] == "FAIL"
            and result["originalHostStatus"] == "EXECUTED_PASS"
            and result["executedCurrentHostTests"] is False
            and result["historicalEvidenceRewritten"] is False
            and result["automaticTestFallback"] is False
            and result["results"] == original["results"]
            and result["originalGeneratedDocuments"] == DOCUMENTS
            and result["repacking"]["currentArchive"] == result["packedArchive"]
            and result["repacking"]["originalArchive"] == PINS["runtime-host/RuntimeHostResources.zip"]
            and result["repacking"]["documentationChanges"] == changes
            and result["repacking"]["documentationPolicy"] == sorted(reader.DOCUMENTATION_DRIFT)
            and result["repacking"]["originalSameSDKValidatorUsed"] is True
            and all(result[key] == value for key, value in admission.items()),
            "Current explicit reuse receipt does not join original/current inputs")
    return {"status": STATUS, "origin": ORIGIN, "reuseReceipt": receipt_pin,
            "currentSourceCommit": admission["currentSourceBinding"]["sourceCommit"],
            "currentRunID": os.environ["GITHUB_RUN_ID"],
            "currentRunAttempt": os.environ["GITHUB_RUN_ATTEMPT"],
            "sourceInputSHA256": INPUT_SHA,
            "executedCurrentHostTests": False, "currentArchive": result["packedArchive"],
            "counts": {key: item["counts"] for key, item in original["results"].items()},
            "packedArchiveValidation": "EXECUTED_PASS",
            "packedJitless": STATUS, "originalOverallStatus": "FAIL"}


def install_current_archive(destination):
    # This explicit branch never invokes sync(), a builder, npm, or a test.
    result = verify(ROOT / "build/runtime-host/host-metadata.json")
    destination = physical(destination)
    require(destination == ROOT / "AI_HLY/RuntimeHostResources.zip",
            "Unexpected current Host installation role")
    old = reference(destination, 256 * 1024**2) if destination.exists() else None
    source = ROOT / "build/runtime-host/RuntimeHostResources.zip"
    temporary = destination.with_name(destination.name + ".verified-reuse-copy")
    copy_exact(source, temporary, result["currentArchive"])
    require((reference(destination, 256 * 1024**2) if destination.exists() else None) == old,
            "Current Host destination changed during installation")
    os.replace(temporary, destination)
    checked(destination, result["currentArchive"])
    print("Reusing authenticated original Host191 execution with current SDK; no current Host tests executed.",
          file=sys.stderr, flush=True)
    return result


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("command", choices=("restore", "verify", "install"))
    parser.add_argument("path", type=Path)
    args = parser.parse_args()
    result = {"restore": restore, "verify": verify,
              "install": install_current_archive}[args.command](args.path)
    print(json.dumps(result, sort_keys=True, separators=(",", ":")))


if __name__ == "__main__":
    main()
