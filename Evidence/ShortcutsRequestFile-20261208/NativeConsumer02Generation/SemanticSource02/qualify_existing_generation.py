"""Read-only semantic identity check for an original Xcode project framework reference.

The caller obtains the project dictionary with Apple's original plutil. This module
does not generate a project, launch Xcode, edit files, or accept native build results.
"""
from pathlib import Path
import hashlib
import os
import stat


def _require(condition, message):
    if not condition:
        raise ValueError(message)


def _sha256(path):
    digest = hashlib.sha256()
    with path.open("rb") as stream:
        for block in iter(lambda: stream.read(1024 * 1024), b""):
            digest.update(block)
    return digest.hexdigest()


def validate_framework_reference(project, project_directory, expected_framework, expected_files):
    """Resolve sourceTree/group ancestry and require the exact verified framework."""
    source_root = Path(project_directory)
    expected = Path(expected_framework)
    _require(source_root.is_absolute(), "Project directory must be absolute")
    _require(expected.is_absolute(), "Expected framework must be absolute")
    _require(str(expected) == os.path.normpath(str(expected)), "Expected path must be canonical")
    objects = project.get("objects")
    _require(isinstance(objects, dict), "Missing PBX objects")
    project_object = objects.get(project.get("rootObject"), {})
    _require(project_object.get("isa") == "PBXProject", "Invalid PBX project root")
    main_group = project_object.get("mainGroup")
    _require(objects.get(main_group, {}).get("isa") == "PBXGroup", "Invalid main group")

    matches = [
        (identifier, item) for identifier, item in objects.items()
        if item.get("isa") == "PBXFileReference"
        and (item.get("name") == expected.name or Path(item.get("path", "")).name == expected.name)
    ]
    _require(len(matches) == 1, "Expected exactly one framework file reference")
    file_id, reference = matches[0]
    _require(reference.get("lastKnownFileType", reference.get("explicitFileType")) == "wrapper.framework",
             "Reference is not a framework")
    parents = {}
    for identifier, item in objects.items():
        if item.get("isa") in {"PBXGroup", "PBXVariantGroup", "XCVersionGroup"}:
            for child in item.get("children", []):
                parents.setdefault(child, []).append(identifier)
    ancestry = []

    def resolve(identifier, visiting):
        _require(identifier not in visiting, "Cyclic PBX group ancestry")
        item = objects.get(identifier)
        _require(isinstance(item, dict), "Missing PBX ancestry object")
        _require(item.get("isa") in {"PBXFileReference", "PBXGroup", "PBXVariantGroup", "XCVersionGroup"},
                 "Unsupported PBX ancestry object")
        raw = item.get("path", "")
        _require(isinstance(raw, str) and "\x00" not in raw and "$" not in raw,
                 "Unsupported dynamic or invalid PBX path")
        tree = item.get("sourceTree")
        if tree == "<group>":
            _require(not Path(raw).is_absolute(), "Absolute path mislabeled as group relative")
            if identifier == main_group:
                _require(not parents.get(identifier), "Main group has a parent")
                base = source_root
            else:
                owners = parents.get(identifier, [])
                _require(len(owners) == 1, "Missing or ambiguous PBX group parent")
                base = resolve(owners[0], visiting | {identifier})
        elif tree == "SOURCE_ROOT":
            base = source_root
        elif tree == "<absolute>":
            _require(Path(raw).is_absolute(), "Nonabsolute PBX absolute reference")
            base = Path("/")
        else:
            raise ValueError("Unsupported PBX sourceTree: " + str(tree))
        ancestry.append({"id": identifier, "isa": item["isa"], "sourceTree": tree, "path": raw})
        return Path(os.path.normpath(str(base / raw)))

    resolved = resolve(file_id, set())
    _require(resolved == expected, "Resolved framework is not the expected producer target")
    _require(resolved.resolve(strict=True) == expected, "Framework path contains a symbolic-link alias")
    _require(stat.S_ISDIR(resolved.lstat().st_mode) and not resolved.is_symlink(),
             "Framework must be a real directory")
    _require(bool(expected_files), "Missing original framework file identities")
    verified = []
    expected_paths = set()
    for row in expected_files:
        path = Path(row["path"])
        _require(path.is_relative_to(expected) and ".." not in path.parts,
                 "Expected file escapes the framework")
        _require(path not in expected_paths, "Duplicate expected framework file")
        expected_paths.add(path)
        metadata = path.lstat()
        _require(stat.S_ISREG(metadata.st_mode) and not path.is_symlink(),
                 "Framework payload must be a regular non-symlink file")
        _require(path.resolve(strict=True) == path, "Framework payload has a symbolic-link ancestor")
        _require(metadata.st_size == row["bytes"], "Framework payload size differs")
        _require(stat.S_IMODE(metadata.st_mode) == row["mode"], "Framework payload mode differs")
        _require(_sha256(path) == row["sha256"], "Framework payload hash differs")
        verified.append({key: row[key] for key in ("path", "bytes", "mode", "sha256")})
    entries = list(expected.rglob("*"))
    _require(all(not path.is_symlink() for path in entries), "Framework tree contains a symbolic link")
    _require({path for path in entries if path.is_file()} == expected_paths,
             "Framework payload set differs")
    return {
        "fileReferenceID": file_id,
        "rawPath": reference.get("path"),
        "sourceTree": reference.get("sourceTree"),
        "ancestorResolution": ancestry,
        "resolvedFramework": str(resolved),
        "verifiedFiles": verified,
        "scope": "Project reference and existing file identity only; no native acceptance",
    }

# Qualification wrapper below; the preceding helper is an exact reviewed prefix.
import argparse
import datetime
import json
import re
import signal
import subprocess
import sys
import time
import traceback

CFG = json.loads("{\"owner\":\"/root/miniapps_share\",\"sourceCommit\":\"af437518b474f38bacec7325d0fc888d1b79483c\",\"producerRoot\":\"/Users/m1/builds/hanlin-request-file-af437518-3be487f3/native-reuse-attempt01\",\"consumerRelative\":\"consumer-framework02\",\"resultRelative\":\"execution-generate01/RESULT.json\",\"resultSHA256\":\"82faf5b625fa9739e9144c2a1e2e51a94bdbbaa85767ba6c48c44b3ced89257c\",\"runUUID\":\"7055cb85-5b4b-497f-96e0-41ae33d10469\",\"sourceControllerSHA256\":\"d86ddce5c8ac09c1ee622deb4159bb5cfa48db12d5735a4cadca4ab34770345c\",\"sourceConfigSHA256\":\"7e03ea8494f4a759f37c9641dc09b6fdf2189aa73df0edde9716f3dd8d627464\",\"stageResultSHA256\":\"29cc294c11351c2858ad42c19594d99f627b5c9f769dd6be95db6fd6da9895f0\",\"productInputsSHA256\":\"adfdf212d747443a8c8b8f05df08990d34f02aba2b84c44c90552dd388d31860\",\"helperSHA256\":\"1b4c1e2f5dba70882b381fd28dad55db96cfea2f6f3177541c56dd9dbefe5d3c\",\"frameworkSHA256\":\"a13b387265b4f966957bb8dcdfdbf98fe960a1be9a63e5fd6865e5b701b98a48\",\"resourceProbeSHA256\":\"cadd20f053592e4b1ab717e29e211e438cdc56deaa0aef1aa55bf9e02ee3a194\",\"observerSHA256\":\"4004d7845ef7843e49508d8286088bb6633852a55c35be1fa720df2f59574b73\",\"outputRelative\":\"GENERATION01-SEMANTIC-QUALIFICATION01.json\",\"generatedFiles\":[{\"path\":\"host/HanlinRequestFileLab.xcodeproj/project.pbxproj\",\"bytes\":38834,\"sha256\":\"782aaa6da14c572edb99390c043285f6a10fde349cb8a3ae3ea1bc66bff40f32\"},{\"path\":\"host/HanlinRequestFileLab.xcodeproj/project.xcworkspace/contents.xcworkspacedata\",\"bytes\":135,\"sha256\":\"7f3b00b5c3fdb45242d7b87e1e5c4e25d1fa8129a16c94295ecc4e8ea2235c5f\"},{\"path\":\"host/HanlinRequestFileLab.xcodeproj/xcshareddata/xcschemes/HanlinRequestFileLab.xcscheme\",\"bytes\":4973,\"sha256\":\"dc271ed729458c9654929703b88f4f2fe9eb07421e21c8c24ac283dae88df2c0\"}],\"minimumPeerBytes\":1342177280,\"minimumAvailableBytes\":2684354560,\"maximumOwnRSSBytes\":2147483648,\"absoluteParentCapBytes\":4294967296,\"osMarginBytes\":4294967296,\"maximumIncrementBytes\":16777216,\"swapGrowthBytes\":67108864,\"probeSeconds\":4,\"plutilSeconds\":4,\"sourceAlarmSeconds\":30,\"outerToolSeconds\":45,\"nativeBuildAuthorized\":false,\"signingAuthorized\":false,\"runtimeAuthorized\":false,\"scope\":\"Separate read-only semantic project-reference qualification; original failed controller result is immutable. Future original build full353/80 input guards remain required.\"}")
parser = argparse.ArgumentParser()
parser.add_argument("--root-admission-sha256", required=True)
parser.add_argument("--peer-ledger-reference", required=True)
parser.add_argument("--peer-reserve-bytes", required=True, type=int)
args = parser.parse_args()
assert re.fullmatch(r"[0-9a-f]{64}", args.root_admission_sha256)
assert args.peer_ledger_reference and args.peer_reserve_bytes >= CFG["minimumPeerBytes"]
root = Path(CFG["producerRoot"])
consumer = root / CFG["consumerRelative"]
fixture = consumer / "fixture"
output = consumer / CFG["outputRelative"]
assert root.is_dir() and root.resolve() == root and root.stat().st_uid == os.getuid() == 501
assert consumer.is_dir() and consumer.resolve() == consumer and not output.exists() and not output.is_symlink()
start = time.monotonic()
first = None
record = {
    "owner": CFG["owner"], "sourceCommit": CFG["sourceCommit"],
    "startedAtUTC": datetime.datetime.now(datetime.timezone.utc).isoformat(),
    "controllerPID": os.getpid(), "controllerPGID": os.getpgrp(),
    "rootAdmissionSHA256": args.root_admission_sha256,
    "peerLedgerReference": args.peer_ledger_reference, "peerReserveBytes": args.peer_reserve_bytes,
    "configuration": CFG, "rawCommands": [],
    "originalResultStatus": "PHASE_FAILED_OR_BLOCKED",
    "originalResultRewritten": False, "originalGenerationReplayed": False,
    "compilerStarted": False, "signingStarted": False, "runtimeTestsExecuted": 0,
    "deviceAction": False, "historicalPostflightReclassifiedAsPASS": False,
}

def run_readonly(argv, timeout):
    try:
        completed = subprocess.run(argv, capture_output=True, text=True, timeout=timeout)
    except subprocess.TimeoutExpired as exc:
        def text(value):
            return value.decode(errors="replace") if isinstance(value, bytes) else value
        record["rawCommands"].append({
            "argv": argv, "timeoutSeconds": timeout, "timedOut": True,
            "stdout": text(exc.stdout), "stderr": text(exc.stderr),
        })
        raise
    record["rawCommands"].append({
        "argv": argv, "timeoutSeconds": timeout, "returncode": completed.returncode,
        "stdout": completed.stdout, "stderr": completed.stderr,
    })
    _require(completed.returncode == 0, "Original read-only command failed")
    return completed.stdout

def probe():
    return json.loads(run_readonly([
        sys.executable, str(root / "controller-build01/resource_probe.py"), str(root)
    ], CFG["probeSeconds"]))

def gate(sample):
    growth = max(0, sample["ownAllocatedBytes"] - first["ownAllocatedBytes"])
    _require(sample["pressure"] == 1, "MEMORY_PRESSURE")
    _require(sample["availablePagesEstimateBytes"] >= CFG["minimumAvailableBytes"], "AVAILABLE_RAM")
    _require(sample["observedOwnCompilerAndGroupRSSBytes"] <= CFG["maximumOwnRSSBytes"], "OWN_RSS")
    _require(not sample["observedOwnCompilerPIDs"], "Own compiler output collision")
    _require(sample["ownAllocatedBytes"] <= CFG["absoluteParentCapBytes"], "ABSOLUTE_OWN_CAP")
    _require(growth <= CFG["maximumIncrementBytes"], "METADATA_INCREMENT_CAP")
    remaining = max(0, CFG["maximumIncrementBytes"] - growth)
    _require(sample["freeBytes"] >= remaining + CFG["osMarginBytes"] + args.peer_reserve_bytes, "OS_PEER_MARGIN")
    _require((sample["swapouts"] - first["swapouts"]) * sample["pageSize"] <= CFG["swapGrowthBytes"],
             "NEW_SWAPOUT_GROWTH")

def verify_snapshot():
    controller = consumer / "controller-consumer02/run_phase.py"
    configuration = controller.with_name("RUN_CONFIG.json")
    _require(_sha256(controller) == CFG["sourceControllerSHA256"], "Original controller changed")
    _require(_sha256(configuration) == CFG["sourceConfigSHA256"], "Original configuration changed")
    _require(_sha256(root / "controller-build01/resource_probe.py") == CFG["resourceProbeSHA256"], "Probe changed")
    _require(_sha256(root / "controller-build01/owned_workers.py") == CFG["observerSHA256"], "Observer changed")
    config = json.loads(configuration.read_text())
    _require(not config["nativeBuildAuthorized"] and not config["localSimulatorSigningAuthorized"]
             and not config["runtimeAuthorized"], "Build/sign/runtime must remain locked")
    result_path = consumer / CFG["resultRelative"]
    _require(_sha256(result_path) == CFG["resultSHA256"], "Original failed result changed")
    result = json.loads(result_path.read_text())
    _require(result["owner"] == CFG["owner"] and result["sourceCommit"] == CFG["sourceCommit"]
             and result["phase"] == "generate" and result["runUUID"] == CFG["runUUID"],
             "Original generation identity mismatch")
    _require(result["status"] == "PHASE_FAILED_OR_BLOCKED", "Original failure must remain a failure")
    _require(result["errors"] == ["Project generation postflight: AssertionError: "],
             "Unexpected original generation failure")
    _require(result["generationPostflightPassed"] is False, "Historical postflight must remain failed")
    _require(result["originalSourceUnchanged"] and result["cachedInputsUnchanged"]
             and result["consumerProductInputsUnchanged"], "Original source/product boundary failed")
    _require(result["guardianExit"] == 0 and result["ownGroupObserved"] == "ABSENT_ESRCH"
             and result["guardianGroupObserved"] == "ABSENT_ESRCH" and result["privateSpecRemoved"],
             "Original guardian/controller closure failed")
    guardian = result["guardianResult"]
    for key in ("owner", "sourceCommit", "phase", "runUUID"):
        _require(guardian[key] == result[key], "Original guardian/result identity mismatch: " + key)
    _require(guardian["childReturnCode"] == 0 and guardian["status"] == "CHILD_FINISHED_GROUP_ABSENT"
             and guardian["finalGroupState"] == "ABSENT_ESRCH"
             and guardian.get("terminationReason") is None and not guardian.get("signals")
             and not guardian.get("error"), "Original XcodeGen did not close normally")
    _require(result["nativeTestsExecuted"] == 0, "Unexpected original runtime execution")
    _require(result["generatedProjectFiles"] == CFG["generatedFiles"], "Original generated file inventory differs")
    project = fixture / "host/HanlinRequestFileLab.xcodeproj"
    entries = list(project.rglob("*"))
    _require(all(not path.is_symlink() for path in entries), "Generated project contains links")
    _require({path.relative_to(fixture).as_posix() for path in entries if path.is_file()}
             == {row["path"] for row in CFG["generatedFiles"]}, "Generated project file set differs")
    for row in CFG["generatedFiles"]:
        path = fixture / row["path"]
        _require(stat.S_ISREG(path.lstat().st_mode) and path.stat().st_size == row["bytes"]
                 and _sha256(path) == row["sha256"], "Generated project bytes differ")
    stage_path = root / "CONSUMER-FRAMEWORK02-STAGE02.json"
    _require(_sha256(stage_path) == CFG["stageResultSHA256"], "Original staged-source receipt changed")
    staged = json.loads(stage_path.read_text())
    _require(staged["status"] == "CONSUMER_SOURCES_STAGED_VERIFIED_GENERATION_ONLY"
             and staged["writtenFiles"] == 185, "Original stage was not qualified")
    for row in staged["sourceCopies"]:
        path = consumer / row["name"]
        metadata = path.lstat()
        _require(stat.S_ISREG(metadata.st_mode) and not path.is_symlink()
                 and metadata.st_size == row["bytes"] and stat.S_IMODE(metadata.st_mode) == row["mode"]
                 and _sha256(path) == row["sha256"], "Staged source/controller bytes or mode changed")
    product_manifest = fixture / "provenance/CONSUMER_PRODUCT_INPUTS.json"
    _require(_sha256(product_manifest) == CFG["productInputsSHA256"], "Original product input manifest changed")
    products = json.loads(product_manifest.read_text())
    _require(len(products["products"]) == 14, "Unexpected original product input count")
    for row in products["products"]:
        path = Path(row["path"])
        metadata = path.lstat()
        _require(stat.S_ISREG(metadata.st_mode) and not path.is_symlink()
                 and metadata.st_size == row["bytes"] and stat.S_IMODE(metadata.st_mode) == row["mode"]
                 and _sha256(path) == row["sha256"], "Original produced input changed")
    framework = Path(config["producedFramework"]["frameworkPath"])
    _require(config["producedFramework"]["binarySHA256"] == CFG["frameworkSHA256"], "Wrong framework digest")
    _require(_sha256(framework / framework.stem) == CFG["frameworkSHA256"], "Exact a13b binary changed")
    return config, products, project

def verify_original_single_image_guards(project, pbx_text, file_reference):
    _require("CodeSignOnCopy" in pbx_text, "Original embedded framework must request signing")
    _require("XCLocalSwiftPackageReference" not in pbx_text
             and "XCSwiftPackageProductDependency" not in pbx_text, "Unexpected private package edge")
    _require("ReusedOriginalObjects/" not in pbx_text and "RetainedOriginalDependencies-113.a" not in pbx_text,
             "Unexpected propagated raw object or retained archive")
    _require("HanlinRichStateNativeHost" not in pbx_text, "Old8358 image is prohibited")
    objects = project["objects"]
    targets = {item["name"]: item for item in objects.values() if item.get("isa") == "PBXNativeTarget"}
    _require(set(targets) == {"HanlinRequestFileHost", "HanlinScriptExtensionsTests"},
             "Unexpected original consumer target set")
    roles = {}
    for name, target in targets.items():
        linked = []
        embedded = []
        for phase_id in target.get("buildPhases", []):
            phase = objects[phase_id]
            for build_id in phase.get("files", []):
                item = objects[build_id]
                if item.get("fileRef") != file_reference:
                    continue
                if phase["isa"] == "PBXFrameworksBuildPhase":
                    linked.append(build_id)
                elif phase["isa"] == "PBXCopyFilesBuildPhase":
                    _require(int(phase.get("dstSubfolderSpec", -1)) == 10, "Framework copy has wrong destination")
                    _require("CodeSignOnCopy" in item.get("settings", {}).get("ATTRIBUTES", []),
                             "Exact producer copy lacks CodeSignOnCopy")
                    embedded.append(build_id)
                else:
                    raise ValueError("Framework referenced by an unexpected build phase")
        _require(len(linked) == 1, "Each original target must link the exact framework once")
        _require(len(embedded) == (1 if name == "HanlinRequestFileHost" else 0),
                 "Framework must be embedded only by the original app")
        roles[name] = {"linkBuildFiles": linked, "embedBuildFiles": embedded}
    configs = objects[targets["HanlinRequestFileHost"]["buildConfigurationList"]]["buildConfigurations"]
    settings = []
    for identifier in configs:
        item = objects[identifier]
        _require(item["buildSettings"].get("SKIP_COPYING_TEST_FRAMEWORKS") in ("NO", False, 0),
                 "Original host must opt into XCTest support copying")
        settings.append({"name": item["name"], "SKIP_COPYING_TEST_FRAMEWORKS": item["buildSettings"]["SKIP_COPYING_TEST_FRAMEWORKS"]})
    return {"frameworkRoles": roles, "hostTestSupportSettings": settings}

def deadline(signum, frame):
    raise TimeoutError("Read-only semantic qualification30s deadline")

signal.signal(signal.SIGALRM, deadline)
signal.alarm(CFG["sourceAlarmSeconds"])
try:
    config, products, project_path = verify_snapshot()
    first = probe()
    record["first"] = first
    gate(first)
    time.sleep(1)
    second = probe()
    record["second"] = second
    gate(second)
    pbx_path = project_path / "project.pbxproj"
    plutil_json = run_readonly(["/usr/bin/plutil", "-convert", "json", "-o", "-", str(pbx_path)],
                              CFG["plutilSeconds"])
    project = json.loads(plutil_json)
    project_object = project["objects"].get(project.get("rootObject"), {})
    _require(project_object.get("isa") == "PBXProject", "Invalid original PBXProject root")
    _require(project_object.get("projectDirPath") == "" and project_object.get("projectRoot") == "",
             "Observed projectDirPath/projectRoot must remain empty for the bound project directory")
    _require(project_path.parent.resolve(strict=True) == project_path.parent,
             "Original project directory must not contain symbolic-link aliases")
    record["projectDirectoryBinding"] = {
        "projectObjectID": project["rootObject"], "projectDirPath": project_object["projectDirPath"],
        "projectRoot": project_object["projectRoot"], "sourceRoot": str(project_path.parent),
        "scope": "Exact observed empty project root fields bind SOURCE_ROOT to this project directory",
    }
    framework = Path(config["producedFramework"]["frameworkPath"])
    framework_files = [row for row in products["products"] if Path(row["path"]).is_relative_to(framework)]
    identity = validate_framework_reference(project, project_path.parent, framework, framework_files)
    record["semanticFrameworkIdentity"] = identity
    record["singleImageGraphGuards"] = verify_original_single_image_guards(project, pbx_path.read_text(),
                                                                          identity["fileReferenceID"])
    record["absoluteLiteralSpellingCheck"] = str(framework) in pbx_path.read_text()
    _require(record["absoluteLiteralSpellingCheck"] is False,
             "This qualification is bound to the observed relative-path mismatch")
    config_after, products_after, project_after = verify_snapshot()
    _require(config_after == config and products_after == products and project_after == project_path,
             "Original snapshot changed during qualification")
    post = probe()
    record["post"] = post
    gate(post)
    record["status"] = "SEMANTIC_PROJECT_REFERENCE_QUALIFIED_ORIGINAL_FAILURE_RETAINED"
    record["originalSourceProductAndGeneratedBytesUnchanged"] = True
except BaseException:
    record["status"] = "QUALIFICATION_FAILED_OR_BLOCKED"
    record["error"] = traceback.format_exc()
finally:
    signal.alarm(0)
    record["finishedAtUTC"] = datetime.datetime.now(datetime.timezone.utc).isoformat()
    record["elapsedSeconds"] = time.monotonic() - start
    record["timingImplementation"] = time.get_clock_info("monotonic").implementation
    result_path = consumer / CFG["resultRelative"]
    record["originalFailedResultSHA256After"] = _sha256(result_path)
    record["originalFailedResultUnchanged"] = record["originalFailedResultSHA256After"] == CFG["resultSHA256"]
    body = (json.dumps(record, indent=2) + "\n").encode()
    _require(len(body) <= 256 * 1024, "Qualification receipt exceeds fixed256KiB record bound")
    fd = os.open(output, os.O_WRONLY | os.O_CREAT | os.O_EXCL | os.O_NOFOLLOW, 0o644)
    with os.fdopen(fd, "wb") as stream:
        stream.write(body)
    print(json.dumps({"path": str(output), "sha256": hashlib.sha256(body).hexdigest(),
                      "status": record["status"], "originalFailedResultUnchanged": record["originalFailedResultUnchanged"],
                      "elapsedSeconds": record["elapsedSeconds"], "error": record.get("error")}), flush=True)
if record["status"] != "SEMANTIC_PROJECT_REFERENCE_QUALIFIED_ORIGINAL_FAILURE_RETAINED":
    raise SystemExit(1)
