#!/usr/bin/env python3
"""One isolated query-conformance build and original cross-product3 acceptance.
Source-only until an explicit workflow dispatch. Original validators and tests
remain unchanged; prepared native data is not treated as a published catalog.
"""
import argparse
import hashlib
import importlib.util
import json
import os
from pathlib import Path
import platform
import shutil
import signal
import stat
import subprocess
import sys
import time
import zipfile

ROOT = Path(__file__).resolve().parents[2]
REPOSITORY = "davidpovarsky/hanlin-ai"
BASE = "60a6a5028af05ce17893509ff69b2a641aa9c3b0"
ENTITY = "AI_HLY/Downstream/ScriptingPlatform/HanlinInstalledMiniAppEntity.swift"
ENTITY_SHA = "f5517b25448476574a8bc603c620040d81a8353fe0ac4963fea5790a38a31bb0"
ORIGIN = "4159aa9441ce83171dd4707a8bef09ffccf00c83"
RUN = 46228367803
ARTIFACT = 15296949830
ARTIFACT_BYTES = 333373849
ARTIFACT_SHA = "db9d49064f47a6d4fe6ddeadb75dd06cacc11a64978fe71b98e2d1a49d36c2c7"
CATALOG_SHA = "c0a3130fbf582b6f088363fa3aead0b227ffd4f624b36d5fe4002258b90680e5"
PATCH_SHA = "f32a0f812c369ceebbf46ca4112edbbc3302c16b3e281baca55390df724413e5"
PRODUCER_SHA = "634d1de7c8259da98483930882f6abc903d0a2254c696436ad6ca9cd49a83575"
HOST_PROOF_RUN = "46198966816"
FOREGROUND_RUN = "46209370538"
ADMISSION_BYTES = 18402166938 + 12 * 1024**3
REGENERATION_ALLOWANCE_BYTES = 12 * 1024**3
LIVE_FLOOR = 1024**3
LOG_CAP = 128 * 1024**2
JOB_SECONDS = 210 * 60
ACTIVE_SECONDS = JOB_SECONDS - 120
PINS = json.loads("{\"Scripts/SDK/native_artifacts.py\":{\"bytes\":40905,\"sha256\":\"2e4dd0076a3cfa864759143da060e51d88ab72df36910bb9797d5569d0a32956\"},\"Scripts/ProductSplit/restore_host_proof.py\":{\"bytes\":21870,\"sha256\":\"32839704c91a582774ad269c6b4c8d69cd66e3937d1dc4f7d0bd955b0ffd8901\"},\"Scripts/Runtime/host_test_proof.py\":{\"bytes\":29237,\"sha256\":\"30d88dd9971a6de61d38f938c73142f37ed0125375b290c94aaa5d9d1f14a3d3\"},\"Scripts/Runtime/prepare-runtime-host.sh\":{\"bytes\":5467,\"sha256\":\"b4c0d704adfcaa32320ad8aeab2d6b28898aa98f33808bf368c8697fa1494aaf\"},\"Scripts/Runtime/runtime_host_archive.py\":{\"bytes\":11341,\"sha256\":\"c446a8bcd0bebb30193eab35e6588662d9c989c4e656be020259a94428c0c8c6\"},\"Scripts/ProductSplit/run_paired_acceptance.py\":{\"bytes\":47871,\"sha256\":\"a99b6194f8dd20bc30998ff2ad9e86ec219415a00615b250c65670f7dfcdba7d\"},\"Scripts/ProductSplit/verify_targets.py\":{\"bytes\":13079,\"sha256\":\"1e376e557a614aefda68893c0c0dfea35cf85331f835cbd622414871ac326e29\"},\"Scripts/MiniApps/stage-sdk.mjs\":{\"bytes\":26562,\"sha256\":\"ada2e076e06acdecbbed60043447167203e200e23f79e0be096a5832c67d6cfb\"},\"AI_HLYUITests/HanlinPairedProductUITests.swift\":{\"bytes\":27744,\"sha256\":\"4c578e22ccd2b7e6ade0346ac91b20e9a4b92c28d3f42d0bbdc0fd1881636832\"},\"AI_HLY.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved\":{\"bytes\":9960,\"sha256\":\"610bcbb9a7f90c27e3bd3ecd3b1d139fe3ff72ed18086327d1d96c437de932f5\"},\"docs/product-split/target-membership.json\":{\"bytes\":9419,\"sha256\":\"5d0e3634171214a42ffea47ed98ecf2d4660eb7b77f9977d9ede9d049cf2e521\"},\"Scripts/MiniApps/install-tooling.mjs\":{\"bytes\":10914,\"sha256\":\"6fb5f130d1a381d628ffa5042eff7ce36d48431ed7636a36c28fec20e5b79120\"}}")
WORKFLOW = ".github/workflows/validate-app-split.yml"
PACKAGING_PATHS = {"Scripts/SDK/native_artifacts.py", "Scripts/SDK/tests/test_native_artifacts.py"}
PACKAGING_TEST_SHA = "7d52bbf66c7a81bbf8b72cf8b268c0719b5f9d538b11dcfc1b22d38ec0c9f134"
ADDITIONS = {
    "Scripts/ProductSplit/query_isolation_route.py",
    "Scripts/Runtime/prepare-runtime-host-query-isolation.sh",
}
UPSTREAM_PATHS = {
    "Packages/HanlinPlatform/Sources/HanlinScriptCompiler/HanlinMiniAppHostVersions.swift",
    "Scripts/MiniApps/scriptwidget/upstream/provenance.json",
    "Scripts/MiniApps/upstream-resolution.json",
    "docs/widget-engines/UPSTREAM_SOURCE_MANIFEST.json",
}
DOC_PATHS = {
    "docs/miniapp-sdk/README.md", "docs/miniapp-sdk/source-inventory.json",
    "docs/miniapp-sdk/extension-reachability.json", "docs/miniapp-sdk/extension-reachability.md",
}
COLLISIONS = {
    "Scripts/NativeScript/node_modules/@nativescript/ios/framework/internal/metadata-generator-arm64/bin/build-step-metadata-generator.py",
    "Scripts/NativeScript/node_modules/@nativescript/ios/framework/internal/metadata-generator-arm64/bin/build-step-metadata-generator-upstream.py",
}
TRACKED_NATIVE_INPUTS = json.loads("[{\"path\":\"Packages/HanlinExpoNativeAPI/Artifacts/Libffi.xcframework/Info.plist\",\"root\":\"Packages/HanlinExpoNativeAPI/Artifacts/Libffi.xcframework\",\"bytes\":1240,\"gitBlob\":\"7cda69238712f3e7a774e55ad1538ef5caab267e\",\"mode\":\"100644\",\"sha256\":\"f325c4d09803ebb474cd48e065536a8ecc1677e03365a9b9ac21210e26c07b05\"},{\"path\":\"Packages/HanlinExpoNativeAPI/Artifacts/Libffi.xcframework/ios-arm64/Headers/ffi.h\",\"root\":\"Packages/HanlinExpoNativeAPI/Artifacts/Libffi.xcframework\",\"bytes\":13915,\"gitBlob\":\"c747f3b5887e8c2a6f0f6c5f59ce47685994aaca\",\"mode\":\"100644\",\"sha256\":\"d01ff1babadee18dba60094915a04f91dd305a81adbedfc63e80d767a5c1d793\"},{\"path\":\"Packages/HanlinExpoNativeAPI/Artifacts/Libffi.xcframework/ios-arm64/Headers/ffitarget.h\",\"root\":\"Packages/HanlinExpoNativeAPI/Artifacts/Libffi.xcframework\",\"bytes\":2676,\"gitBlob\":\"ecb6d2deae0a9caca6f9e1a57aef61f37c9a8ea2\",\"mode\":\"100644\",\"sha256\":\"ee109c2bc130655caedd91d71543428fb133146c3a0a33c51bffcfbfdacfa2f7\"},{\"path\":\"Packages/HanlinExpoNativeAPI/Artifacts/Libffi.xcframework/ios-arm64_x86_64-simulator/Headers/ffi.h\",\"root\":\"Packages/HanlinExpoNativeAPI/Artifacts/Libffi.xcframework\",\"bytes\":28106,\"gitBlob\":\"952b89fdd4430aed489379d0b741a5f5c232c181\",\"mode\":\"100644\",\"sha256\":\"11bd6e5b58ff0372a722b4f73b869da9cc4bbe46c09f178be3f26256f7ce4510\"},{\"path\":\"Packages/HanlinExpoNativeAPI/Artifacts/Libffi.xcframework/ios-arm64_x86_64-simulator/Headers/ffitarget.h\",\"root\":\"Packages/HanlinExpoNativeAPI/Artifacts/Libffi.xcframework\",\"bytes\":7309,\"gitBlob\":\"ec17373b780860aa18c4c9a41d8b75d81958ed12\",\"mode\":\"100644\",\"sha256\":\"62d0aac2260cdade953ca41cf334ee2d179c7750cd670a5914a40bb604b3278d\"},{\"path\":\"Packages/HanlinExpoRuntime/Sources/ExpoWidgets/Resources/ExpoWidgets.bundle/ExpoWidgets.bundle\",\"root\":\"Packages/HanlinExpoRuntime/Sources/ExpoWidgets/Resources/ExpoWidgets.bundle\",\"bytes\":166475,\"gitBlob\":\"e39936e26a5872640505ba2ad0d66add9816e887\",\"mode\":\"100644\",\"sha256\":\"b845ba11339bfcca48e75cdf0d80a553c3ca6cdf20ba38d9fb4082989def047b\"},{\"path\":\"Packages/HanlinExpoRuntime/Sources/ExpoWidgets/Resources/ExpoWidgets.bundle/ExpoWidgetsLayoutRegistry.json\",\"root\":\"Packages/HanlinExpoRuntime/Sources/ExpoWidgets/Resources/ExpoWidgets.bundle\",\"bytes\":20,\"gitBlob\":\"806954cda8cb44c282d6da33dd3233ba1cbc4c6d\",\"mode\":\"100644\",\"sha256\":\"71c9d33ca106b100af05bbb627934736fc082bfcf2bb33c412ead9eb0c5840b5\"},{\"path\":\"Packages/HanlinExpoRuntime/Sources/ExpoWidgets/Resources/ExpoWidgets.bundle/Info.plist\",\"root\":\"Packages/HanlinExpoRuntime/Sources/ExpoWidgets/Resources/ExpoWidgets.bundle\",\"bytes\":364,\"gitBlob\":\"dab021984f22772067e94392805cb282d5b7b747\",\"mode\":\"100644\",\"sha256\":\"154e660431e57b41f40cfbb214b0a8cea95e005c08c7331fe919746378775fdd\"},{\"path\":\"Packages/HanlinExpoRuntime/Sources/ExpoWidgets/Resources/ExpoWidgets.bundle/README.txt\",\"root\":\"Packages/HanlinExpoRuntime/Sources/ExpoWidgets/Resources/ExpoWidgets.bundle\",\"bytes\":166,\"gitBlob\":\"751e16fc414fb21e067beee5e4321b51e7f4487e\",\"mode\":\"100644\",\"sha256\":\"ecab392c89bea2ecf2153f046c9107dec788736ed800907c2c51ab353a5d4a06\"},{\"path\":\"Packages/HanlinExpoRuntime/Sources/ExpoWidgets/Resources/ExpoWidgets.bundle/original-runtime-receipt.json\",\"root\":\"Packages/HanlinExpoRuntime/Sources/ExpoWidgets/Resources/ExpoWidgets.bundle\",\"bytes\":6085,\"gitBlob\":\"7c092a712f601759e639eeb1db321534f14d1d01\",\"mode\":\"100644\",\"sha256\":\"c132ed01687193819ac17fc1f6a8c2c91884c3beb1e4045f76b2ae01469a253c\"}]")
NATIVE_INSTALL_PATHS = ["Packages/HanlinExpoRuntime/Artifacts/ReactNativeHeaders.xcframework","Packages/HanlinExpoRuntime/Artifacts/React.xcframework","Packages/HanlinExpoRuntime/Artifacts/ReactNativeDependencies.xcframework","Packages/HanlinExpoRuntime/Artifacts/hermesvm.xcframework","Packages/HanlinExpoRuntime/Artifacts/ExpoModulesJSI.xcframework","Packages/HanlinExpoRuntime/Artifacts/ExpoModulesCore.xcframework","Packages/HanlinExpoRuntime/Artifacts/ExpoModulesWorklets.xcframework","Packages/HanlinExpoRuntime/Artifacts/ExpoUI.xcframework","Packages/HanlinExpoRuntime/Artifacts/ExpoAsset.xcframework","Packages/HanlinExpoRuntime/Artifacts/ExpoBrownfield.xcframework","Packages/HanlinExpoNativeAPI/Artifacts/Libffi.xcframework","Packages/HanlinNativeScriptRuntime/Artifacts/TNSWidgets.xcframework","Packages/HanlinNativeScriptRuntime/Artifacts/NSCWinterTC.xcframework","Vendor/NodeMobile/NodeMobile.xcframework","Vendor/Python/Python.xcframework","Packages/HanlinExpoRuntime/Artifacts/ModularFrameworks","Packages/HanlinExpoRuntime/Artifacts/ReactModularHeaders","Packages/HanlinExpoRuntime/Sources/ExpoWidgets/Resources/ExpoWidgets.bundle","Packages/HanlinNativeScriptRuntime/Artifacts/native-api-usage.json","Packages/HanlinNativeScriptRuntime/Artifacts/dependency-closure.json","build/nativescript-metadata-tool/bin","build/nativescript-metadata-tool/provenance.json","Scripts/NativeScript/node_modules/@nativescript/ios/framework/internal/metadata-generator-arm64/bin/build-step-metadata-generator.py","Scripts/NativeScript/node_modules/@nativescript/ios/framework/internal/metadata-generator-arm64/bin/build-step-metadata-generator-upstream.py","AI_HLY/RuntimeHostResources.zip","Vendor/Python/Python-VERSIONS"]

CONFIG = b"SWIFT_ENABLE_EXPLICIT_MODULES = NO\nSWIFT_OBJC_INTEROP_MODE = objcxx\nCLANG_CXX_LANGUAGE_STANDARD = gnu++20\nCLANG_ALLOW_NON_MODULAR_INCLUDES_IN_FRAMEWORK_MODULES = YES\nCLANG_WARN_QUOTED_INCLUDE_IN_FRAMEWORK_HEADER = NO\n"

def require(value, message):
    if not value:
        raise ValueError(message)

def digest(path):
    with Path(path).open("rb") as stream:
        return hashlib.file_digest(stream, "sha256").hexdigest()

def record(path):
    path = Path(path)
    require(path.is_file() and not path.is_symlink(), "Missing regular input: " + str(path))
    return {"path": str(path), "bytes": path.stat().st_size, "sha256": digest(path)}

def put(path, data):
    path = Path(path)
    path.parent.mkdir(parents=True, exist_ok=True)
    with path.open("xb") as stream:
        stream.write(data)
        stream.flush()
        os.fsync(stream.fileno())
    require(path.read_bytes() == data, "Exclusive write readback differs")
    return record(path)

def json_put(path, value):
    return put(path, (json.dumps(value, sort_keys=True, indent=2) + "\n").encode())

def module(path, name):
    spec = importlib.util.spec_from_file_location(name, path)
    result = importlib.util.module_from_spec(spec)
    prior = list(sys.path)
    sys.path.insert(0, str(Path(path).parent))
    try:
        spec.loader.exec_module(result)
    finally:
        sys.path[:] = prior
    return result

def fixed_sources():
    for name, expected in PINS.items():
        actual = record(ROOT / name)
        require({key: actual[key] for key in ("bytes", "sha256")} == expected, "Original source changed: " + name)
    require(digest(ROOT / ENTITY) == ENTITY_SHA, "The reviewed two-splice fix is not installed")
    require(digest(ROOT / "Scripts/SDK/tests/test_native_artifacts.py") == PACKAGING_TEST_SHA,
            "The reviewed manifest-preservation regression differs")

def evidence_root():
    require(os.environ.get("GITHUB_REPOSITORY") == REPOSITORY, "Wrong repository")
    require(Path(os.environ["GITHUB_WORKSPACE"]).resolve() == ROOT, "Wrong checkout")
    evidence = Path(os.environ["SPLIT_EVIDENCE"])
    require(evidence == ROOT / "build/app-split-evidence" and not evidence.is_symlink(), "Wrong private evidence root")
    return evidence

def require_environment():
    require(sys.platform == "darwin" and platform.machine() == "arm64", "Original Darwin arm64 environment required")
    require(sys.version_info >= (3, 12), "Python3.12+ required")
    require(os.environ.get("HOST_PROOF_MODE") == "host179-v2", "Original179 reuse mode required")
    require(os.environ.get("HOST_PROOF_RUN_ID") == HOST_PROOF_RUN, "Exact original Host run required")
    require(os.environ.get("FOREGROUND_PROOF_RUN_ID") == FOREGROUND_RUN, "Exact original foreground run required")
    require(os.environ.get("PAIRED_PROOF_REUSE_REQUIRED") == "true", "Both original reuse validators required")
    require(os.environ.get("PAIRED_TEST_SCOPE") == "cross_product", "Only the original cross-product3 cohort is allowed")

def absent(pgid):
    try:
        os.killpg(pgid, 0)
    except ProcessLookupError:
        return True
    except PermissionError:
        return False
    return False

class Owner:
    def __init__(self, evidence, phase, started):
        self.evidence, self.phase = evidence, phase
        self.deadline = started + ACTIVE_SECONDS
        self.rows = []

    def live(self):
        require(time.time() < self.deadline, "Original210-minute job needs its cleanup margin")
        require(shutil.disk_usage(ROOT).free >= LIVE_FLOOR, "Original1GiB critical free-space floor")

    def run(self, argv, label, seconds, *, binary=None, maximum=None, environment=None, cwd=None):
        self.live()
        require(len(self.rows) < 80, "Finite command set exhausted")
        path = binary or self.evidence / (self.phase + "-" + label + ".log")
        cap = maximum if binary is not None else LOG_CAP
        row = {"argv": argv, "cwd": str(ROOT if cwd is None else cwd), "log": str(path), "timeoutSeconds": seconds,
               "startedUnix": time.time(), "signals": [], "closed": True}
        self.rows.append(row)
        process = None
        descendants = getattr(self, "diagnostic_descendants", None)
        error = None
        stderr_stream = None
        stderr_path = self.evidence / (self.phase + "-" + label + ".stderr.original")
        path.parent.mkdir(parents=True, exist_ok=True)
        try:
            if binary is not None:
                stderr_stream = stderr_path.open("xb")
            with path.open("xb") as output:
                process = subprocess.Popen(argv, cwd=ROOT if cwd is None else cwd, env=environment, stdin=subprocess.DEVNULL,
                    stdout=output, stderr=(stderr_stream if binary is not None else subprocess.STDOUT),
                    start_new_session=True)
                row.update(pid=process.pid, pgid=process.pid, closed=False)
                if descendants is not None:
                    descendants.attach(process, row)
                while process.poll() is None:
                    self.live()
                    if descendants is not None:
                        descendants.check()
                    require(time.time() - row["startedUnix"] <= seconds, "Owned command deadline: " + label)
                    require(path.stat().st_size <= cap, "Owned command output bound: " + label)
                    if binary is not None:
                        require(stderr_path.stat().st_size <= 65536, "Artifact stderr bound")
                    time.sleep(0.5)
                if binary is not None:
                    require(stderr_path.stat().st_size <= 65536, "Artifact terminal stderr bound")
                row["exitCode"] = process.wait()
                require(path.stat().st_size <= cap, "Owned command terminal output bound")
                require(row["exitCode"] == 0, "Original command failed: " + label)
        except BaseException as caught:
            error = caught
            row["failure"] = {"type": type(caught).__name__, "message": str(caught)}
        finally:
            if process is not None:
                if descendants is not None:
                    try:
                        descendants.before_cleanup()
                    except BaseException as caught:
                        row["descendantPreCleanupFailure"] = {"type": type(caught).__name__, "message": str(caught)}
                        if error is None:
                            error = caught
                            row["failure"] = {"type": type(caught).__name__, "message": str(caught)}
                for sig, wait in ((signal.SIGTERM, 10), (signal.SIGKILL, 5)):
                    if absent(process.pid):
                        break
                    try:
                        os.killpg(process.pid, sig)
                        row["signals"].append(int(sig))
                    except ProcessLookupError:
                        pass
                    try:
                        process.wait(timeout=wait)
                    except subprocess.TimeoutExpired:
                        pass
                    until = time.monotonic() + wait
                    while time.monotonic() < until and not absent(process.pid):
                        time.sleep(0.05)
                try:
                    process.wait(timeout=1)
                except subprocess.TimeoutExpired:
                    row["cleanupFailure"] = "Owned direct child did not reap after SIGKILL"
                row["closed"] = process.poll() is not None and absent(process.pid)
            if descendants is not None:
                try:
                    row["descendantClosure"] = descendants.finalize(
                        original_direct_group_closed=bool(process is not None and row["closed"]))
                    require(row["descendantClosure"]["closed"],
                            "Witnessed descendant identity/group closure remains unresolved: " + label)
                except BaseException as caught:
                    row["descendantCleanupFailure"] = {"type": type(caught).__name__, "message": str(caught)}
                    if error is None:
                        error = caught
                        row["failure"] = {"type": type(caught).__name__, "message": str(caught)}
            if stderr_stream is not None:
                stderr_stream.close()
                row["stderr"] = record(stderr_path)
            row["finishedUnix"] = time.time()
            if path.exists():
                row["original"] = record(path)
            json_put(self.evidence / (self.phase + "-" + label + ".command.json"), row)
        if error is not None:
            raise error
        require(row["closed"], "Owned process group remains unresolved: " + label)
        return path

def whole_member(archive, name, maximum, expected_sha=None):
    matches = [entry for entry in archive.infolist() if entry.filename == name]
    require(len(matches) == 1, "Missing or duplicate fixed artifact member: " + name)
    info = matches[0]
    require(not info.is_dir() and info.file_size <= maximum and not info.flag_bits & 1, "Invalid fixed member")
    data = archive.read(info)
    require(len(data) == info.file_size, "Incomplete member")
    if expected_sha:
        require(hashlib.sha256(data).hexdigest() == expected_sha, "Original member SHA differs: " + name)
    return data

def check_host(work):
    evidence = evidence_root()
    fixed_sources()
    require_environment()
    require(os.environ.get("HOST_PREREQUISITES_DEFERRED") == "true", "Actual original179 eligibility was not recorded")
    require(work.resolve() == Path(os.environ["RUNNER_TEMP"]).resolve() / "hanlin-runtime-host", "Wrong current Host work directory")
    original = module(ROOT / "Scripts/Runtime/host_test_proof.py", "original_host_proof")
    path = evidence / "host179-source-proof.json"
    marker = json.loads((evidence / "host179-prerequisites-deferred.json").read_text())
    require(marker["proof"] == original.record(path), "Original deferred proof changed")
    proof = json.loads(path.read_text())
    original.validate_source_proof(proof)
    require(original.disk_payload(work) == json.loads(original.checked(proof["hostPayload"])),
            "Current non-SDK payload differs; stop before any fallback test replay")
    current = json.loads((work / "MiniAppSDK/miniapp-sdk.json").read_text())
    original.same_sdk(json.loads(original.checked(proof["raw"]["miniapp-sdk.json"])), current)
    json_put(evidence / "query-isolation-host-precheck.json", {
        "status": "PASS_ORIGINAL_REUSE_PREDICATES", "originalProof": record(path),
        "currentSDK": record(work / "MiniAppSDK/miniapp-sdk.json"), "currentInputSHA256": current["inputSHA256"],
        "testsExecutedHere": 0, "next": "The unchanged original run-tests validator rechecks all predicates."})


class TrackedNativeInputs:
    """Preserve only the two authenticated tracked installation collisions."""
    def __init__(self, owner, evidence, catalog, assets, native):
        self.owner, self.evidence = owner, evidence
        self.release_tag = catalog["releaseTag"]
        self.rows = TRACKED_NATIVE_INPUTS
        self.roots = sorted({row["root"] for row in self.rows})
        self.retained = {}
        self.expected = {}
        self.before = {}
        require(len(self.roots) == 2 and len(self.rows) == 10, "Exact two-root tracked input scope required")
        paths = [item["installPath"] for item in catalog["artifacts"]]
        paths += [name for item in catalog["supportArtifacts"] for name in item["installPaths"]]
        require(len(paths) == len(set(paths)) == 26 and set(paths) == set(NATIVE_INSTALL_PATHS),
                "Complete original native destination set differs")
        original_receipt = ROOT / ".hanlin-sdk/native-artifacts-installed.json"
        require(not original_receipt.exists() and not original_receipt.is_symlink(),
                "This preservation route requires an uninstalled fresh checkout")
        listing = owner.run(["git", "ls-tree", "-r", "-z", "HEAD", "--", *sorted(paths)],
                            "tracked-native-original-tree", 30)
        observed = {}
        for raw in listing.read_bytes().split(b"\0"):
            if not raw:
                continue
            identity, name = raw.split(b"\t", 1)
            mode, kind, blob = identity.decode().split()
            name = name.decode()
            require(kind == "blob" and name not in observed, "Unexpected tracked native tree member")
            observed[name] = {"mode": mode, "gitBlob": blob}
        require(observed == {row["path"]: {"mode": row["mode"], "gitBlob": row["gitBlob"]}
                             for row in self.rows}, "Tracked native installation scope differs")
        archives = []
        for root in self.roots:
            selected = [item for item in catalog["artifacts"] + catalog["supportArtifacts"]
                        if root in ([item["installPath"]] if item["kind"] == "xcframework"
                                    else item["installPaths"])]
            require(len(selected) == 1, "Tracked root does not have one genuine archive")
            item = selected[0]
            archive_path = assets / item["archive"]
            require(archive_path.stat().st_size == item["bytes"] and digest(archive_path) == item["checksum"],
                    "Tracked-root archive identity differs")
            self.before[root] = self.snapshot(ROOT / root, root)
            with zipfile.ZipFile(archive_path) as archive:
                members = native.archive_members(archive, item["root"])
                by_name = {entry.filename.rstrip("/"): entry for entry in members}
                for row in [value for value in self.rows if value["root"] == root]:
                    owner.live()
                    suffix = Path(row["path"]).relative_to(root).as_posix()
                    member = item["root"] + "/" + (root + "/" if item["kind"] == "host-support" else "") + suffix
                    require(member in by_name, "Tracked native leaf is absent from its genuine archive")
                    info = by_name[member]
                    mode = info.external_attr >> 16
                    require(not info.is_dir() and not info.flag_bits & 1
                            and stat.S_IFMT(mode) in (0, stat.S_IFREG) and info.file_size <= 1024**2,
                            "Tracked archive leaf is not a bounded regular file")
                    body = archive.read(info)
                    require(len(body) == info.file_size, "Tracked archive leaf is incomplete")
                    permissions = (mode & 0o777) or 0o644
                    expected = {"path": row["path"], "root": root, "archive": item["archive"],
                                "archiveSHA256": item["checksum"], "member": member,
                                "bytes": len(body), "sha256": hashlib.sha256(body).hexdigest(),
                                "gitBlob": hashlib.sha1(b"blob " + str(len(body)).encode() + b"\0" + body).hexdigest(),
                                "mode": permissions, "gitMode": "100755" if permissions & 0o111 else "100644",
                                "crc32": info.CRC}
                    # These five files are actual original SDK source inputs.
                    # Keep the Host pack and later installed support byte-identical.
                    if item["kind"] == "host-support":
                        require(expected["bytes"] == row["bytes"] and expected["sha256"] == row["sha256"]
                                and permissions == 0o644, "Published support differs from the current Host source inputs")
                    self.expected[row["path"]] = expected
            archives.append({"target": item["target"], "archive": record(archive_path), "root": root})
        require(len(self.expected) == 10, "All ten archive leaf witnesses required before source mutation")
        self.changed = sorted(row["path"] for row in self.rows
                              if self.expected[row["path"]]["gitBlob"] != row["gitBlob"]
                              or self.expected[row["path"]]["gitMode"] != row["mode"])
        self.preflight = json_put(evidence / "tracked-native-preflight.json",
                                  {"originalGitTree": record(listing), "originalInputs": self.rows,
                                   "before": self.before, "archives": archives,
                                   "installedExpectations": self.expected, "expectedTrackedChanges": self.changed})
        self.hold = evidence / "retained-tracked-native"
        self.hold.mkdir(mode=0o700)

    @staticmethod
    def metadata(value):
        return {name: getattr(value, "st_" + name) for name in
                ("dev", "ino", "mode", "nlink", "uid", "gid", "size", "mtime_ns", "ctime_ns")}

    def directory(self, path):
        relative = Path(path).relative_to(ROOT)
        require(all(part not in ("", ".", "..") for part in relative.parts), "Invalid physical source path")
        descriptor = os.open(ROOT, os.O_RDONLY | os.O_DIRECTORY | os.O_NOFOLLOW)
        try:
            require(os.fstat(descriptor).st_uid == os.geteuid(), "Checkout owner differs")
            for part in relative.parts:
                child = os.open(part, os.O_RDONLY | os.O_DIRECTORY | os.O_NOFOLLOW, dir_fd=descriptor)
                os.close(descriptor)
                descriptor = child
                require(os.fstat(descriptor).st_uid == os.geteuid(), "Tracked input parent owner differs")
            return descriptor
        except BaseException:
            os.close(descriptor)
            raise

    def file(self, parent, name):
        descriptor = os.open(name, os.O_RDONLY | os.O_NOFOLLOW, dir_fd=parent)
        try:
            before = os.fstat(descriptor)
            require(stat.S_ISREG(before.st_mode) and before.st_nlink == 1 and before.st_uid == os.geteuid()
                    and before.st_size <= 1024**2, "Tracked input must be a bounded owned single-link regular file")
            pieces = []
            total = 0
            while True:
                self.owner.live()
                piece = os.read(descriptor, 65536)
                if not piece:
                    break
                total += len(piece)
                require(total <= before.st_size, "Tracked input grew during its read")
                pieces.append(piece)
            body = b"".join(pieces)
            after = os.fstat(descriptor)
            require(len(body) == before.st_size and self.metadata(before) == self.metadata(after),
                    "Tracked input changed during its read")
            return {"bytes": len(body), "sha256": hashlib.sha256(body).hexdigest(),
                    "gitBlob": hashlib.sha1(b"blob " + str(len(body)).encode() + b"\0" + body).hexdigest(),
                    "metadata": self.metadata(after)}
        finally:
            os.close(descriptor)

    def snapshot(self, path, root):
        leaves = {Path(row["path"]).relative_to(root).as_posix(): row for row in self.rows if row["root"] == root}
        directories = {"."}
        for name in leaves:
            directories.update(parent.as_posix() for parent in Path(name).parents)
        expected = set(leaves) | directories
        result = {}

        def visit(descriptor, relative):
            self.owner.live()
            before = os.fstat(descriptor)
            require(relative in directories and stat.S_ISDIR(before.st_mode)
                    and before.st_uid == os.geteuid(), "Tracked directory identity differs")
            result[relative] = {"kind": "directory", "metadata": self.metadata(before)}
            names = []
            with os.scandir(descriptor) as entries:
                for entry in entries:
                    require(len(names) < len(expected), "Tracked directory inventory exceeds its exact scope")
                    names.append(entry.name)
            for name in sorted(names):
                child_name = name if relative == "." else relative + "/" + name
                require(child_name in expected and child_name not in result, "Unexpected tracked-root child")
                if child_name in directories:
                    child = os.open(name, os.O_RDONLY | os.O_DIRECTORY | os.O_NOFOLLOW, dir_fd=descriptor)
                    try:
                        visit(child, child_name)
                    finally:
                        os.close(child)
                else:
                    actual = self.file(descriptor, name)
                    wanted = leaves[child_name]
                    require(actual["bytes"] == wanted["bytes"] and actual["sha256"] == wanted["sha256"]
                            and actual["gitBlob"] == wanted["gitBlob"]
                            and stat.S_IMODE(actual["metadata"]["mode"]) == 0o644,
                            "Original tracked source bytes or mode differ")
                    result[child_name] = {"kind": "file", **actual}
            require(self.metadata(before) == self.metadata(os.fstat(descriptor)),
                    "Tracked directory changed during its census")

        descriptor = self.directory(path)
        try:
            visit(descriptor, ".")
        finally:
            os.close(descriptor)
        require(set(result) == expected, "Complete tracked-root inventory differs")
        return result

    @staticmethod
    def unchanged(before, after, renamed=False):
        left = json.loads(json.dumps(before))
        right = json.loads(json.dumps(after))
        if renamed:
            # A same-volume directory rename changes only this root's ctime.
            left["."]["metadata"].pop("ctime_ns")
            right["."]["metadata"].pop("ctime_ns")
        require(left == right, "Preserved tracked source bytes, modes or stable metadata differ")

    def preserve(self, root):
        require(root in self.roots and root not in self.retained, "Wrong or repeated tracked-root preservation")
        source = ROOT / root
        current = self.snapshot(source, root)
        self.unchanged(self.before[root], current)
        destination = self.hold / (source.name + ".original")
        parent = self.directory(source.parent)
        target = self.directory(self.hold)
        try:
            self.owner.live()
            require(os.fstat(parent).st_dev == os.fstat(target).st_dev == current["."]["metadata"]["dev"],
                    "Tracked native preservation must remain on the same volume")
            require(self.metadata(os.stat(source.name, dir_fd=parent, follow_symlinks=False))
                    == current["."]["metadata"], "Tracked root changed before its preservation")
            try:
                os.stat(destination.name, dir_fd=target, follow_symlinks=False)
            except FileNotFoundError:
                pass
            else:
                raise ValueError("Tracked native preservation already exists")
            os.rename(source.name, destination.name, src_dir_fd=parent, dst_dir_fd=target)
            try:
                os.stat(source.name, dir_fd=parent, follow_symlinks=False)
            except FileNotFoundError:
                pass
            else:
                raise ValueError("Tracked native original location was recreated during preservation")
        finally:
            os.close(parent)
            os.close(target)
        after = self.snapshot(destination, root)
        self.unchanged(current, after, renamed=True)
        proof = json_put(self.evidence / ("tracked-native-" + source.name + "-preserved.json"),
                         {"originalPath": str(source), "preservedPath": str(destination),
                          "before": current, "after": after, "sameVolumeRename": True})
        self.retained[root] = {"path": destination, "snapshot": after, "proof": proof}

    def installed(self):
        require(set(self.retained) == set(self.roots), "Both tracked roots must have original preservation")
        installed = {}
        preserved = {}
        for root, value in self.retained.items():
            current = self.snapshot(value["path"], root)
            self.unchanged(value["snapshot"], current)
            preserved[root] = {"path": str(value["path"]), "originalPreservation": value["proof"], "after": current}
        for name, expected in self.expected.items():
            path = ROOT / name
            parent = self.directory(path.parent)
            try:
                actual = self.file(parent, path.name)
            finally:
                os.close(parent)
            require(all(actual[key] == expected[key] for key in ("bytes", "sha256", "gitBlob"))
                    and stat.S_IMODE(actual["metadata"]["mode"]) == expected["mode"],
                    "Original installer output does not match its authenticated ZIP leaf")
            installed[name] = actual
        receipt_path = ROOT / ".hanlin-sdk/native-artifacts-installed.json"
        receipt = json.loads(receipt_path.read_text())
        require(receipt.get("releaseTag") == self.release_tag, "Genuine installed release identity differs")
        for root in self.roots:
            expected = next(row for row in self.expected.values() if row["root"] == root)
            require(receipt["paths"].get(root) == expected["archiveSHA256"],
                    "The original installer did not record the actual published replacement")
        return json_put(self.evidence / "tracked-native-installed.json",
                        {"preflight": self.preflight, "preserved": preserved, "installed": installed,
                         "originalInstallerReceipt": record(receipt_path), "expectedTrackedChanges": self.changed})


def bind_regenerated_tracked_inputs(tracked, catalog, assets, native):
    """Bind the same ten retained originals to genuine newly exported ZIP leaves."""
    require(set(tracked.retained) == set(tracked.roots), "Both original tracked roots must remain retained")
    require(catalog["state"] == "published" and catalog["releaseTag"] != tracked.release_tag,
            "A distinct original readback-verified catalog is required")
    paths = [item["installPath"] for item in catalog["artifacts"]]
    paths += [name for item in catalog["supportArtifacts"] for name in item["installPaths"]]
    require(len(paths) == len(set(paths)) == 26 and set(paths) == set(NATIVE_INSTALL_PATHS),
            "Regenerated native destination set differs")
    expected, archives = {}, []
    for root in tracked.roots:
        selected = [item for item in catalog["artifacts"] + catalog["supportArtifacts"]
                    if root in ([item["installPath"]] if item["kind"] == "xcframework"
                                else item["installPaths"])]
        require(len(selected) == 1, "Regenerated tracked root needs one exact archive")
        item = selected[0]
        archive_path = assets / item["archive"]
        require(archive_path.stat().st_size == item["bytes"] and digest(archive_path) == item["checksum"],
                "Regenerated tracked archive identity differs")
        with zipfile.ZipFile(archive_path) as archive:
            members = native.archive_members(archive, item["root"])
            by_name = {entry.filename.rstrip("/"): entry for entry in members}
            for row in [value for value in tracked.rows if value["root"] == root]:
                tracked.owner.live()
                suffix = Path(row["path"]).relative_to(root).as_posix()
                member = item["root"] + "/" + (root + "/" if item["kind"] == "host-support" else "") + suffix
                require(member in by_name, "Regenerated archive omits an original tracked leaf")
                info = by_name[member]
                mode = info.external_attr >> 16
                require(not info.is_dir() and not info.flag_bits & 1
                        and stat.S_IFMT(mode) in (0, stat.S_IFREG) and info.file_size <= 1024**2,
                        "Regenerated tracked member is not a bounded regular file")
                body = archive.read(info)
                require(len(body) == info.file_size, "Regenerated tracked member is incomplete")
                permissions = (mode & 0o777) or 0o644
                value = {"path": row["path"], "root": root, "archive": item["archive"],
                         "archiveSHA256": item["checksum"], "member": member,
                         "bytes": len(body), "sha256": hashlib.sha256(body).hexdigest(),
                         "gitBlob": hashlib.sha1(b"blob " + str(len(body)).encode() + b"\0" + body).hexdigest(),
                         "mode": permissions, "gitMode": "100755" if permissions & 0o111 else "100644",
                         "crc32": info.CRC}
                if item["kind"] == "host-support":
                    require(value["bytes"] == row["bytes"] and value["sha256"] == row["sha256"]
                            and permissions == 0o644,
                            "Regenerated support cannot change current Host source inputs")
                expected[row["path"]] = value
        archives.append({"target": item["target"], "archive": record(archive_path), "root": root})
    require(len(expected) == 10, "All ten regenerated ZIP leaf witnesses required")
    changed = sorted(row["path"] for row in tracked.rows
                     if expected[row["path"]]["gitBlob"] != row["gitBlob"]
                     or expected[row["path"]]["gitMode"] != row["mode"])
    prior_preflight = tracked.preflight
    tracked.preflight = json_put(tracked.evidence / "tracked-native-regenerated-preflight.json",
        {"originalPreflight": prior_preflight, "originalInputs": tracked.rows,
         "bootstrapReleaseTag": tracked.release_tag, "regeneratedReleaseTag": catalog["releaseTag"],
         "archives": archives, "installedExpectations": expected, "expectedTrackedChanges": changed})
    tracked.release_tag, tracked.expected, tracked.changed = catalog["releaseTag"], expected, changed
    return tracked.preflight


def verify_native_signatures(owner, root, catalog, label):
    """Verify existing signatures; never create or remove a signature or resource."""
    rows = []
    for item in catalog["artifacts"]:
        owner.live()
        path = root / item["installPath"]
        require(path.is_dir() and not path.is_symlink(), "Expected physical XCFramework root")
        resource = path / "_CodeSignature/CodeResources"
        manifest = path / ".artifact-manifest.json"
        if item["target"] in ("hermesvm", "ReactNativeHeaders"):
            require(resource.is_file() and not resource.is_symlink()
                    and manifest.is_file() and not manifest.is_symlink(),
                    "The two failed signed frameworks require complete genuine preparation manifests")
        row = {"target": item["target"], "path": str(path), "signaturePresent": resource.is_file()}
        if resource.is_file():
            row["codeResources"] = record(resource)
            row["manifest"] = record(manifest) if manifest.is_file() else None
            log = owner.run(["codesign", "--verify", "--strict", "--verbose=2", str(path)],
                            label + "-" + item["target"], 120)
            row.update(status="EXECUTED_PASS_SIGNATURE_VERIFICATION", log=record(log))
        else:
            row["status"] = "NO_ROOT_SIGNATURE_PRESENT_NOT_A_SIGNATURE_PASS"
        rows.append(row)
    return json_put(owner.evidence / (label + ".json"), rows)


def verify_sealed_archive_resources(owner, producer, catalog, assets, native):
    """Join actual signed resource descriptors and preparation manifests to each ZIP."""
    rows = []
    for item in catalog["artifacts"]:
        source = producer / item["installPath"]
        archive_path = assets / item["archive"]
        require(archive_path.stat().st_size == item["bytes"] and digest(archive_path) == item["checksum"],
                "Regenerated archive identity differs before publication")
        with zipfile.ZipFile(archive_path) as archive:
            members = native.archive_members(archive, item["root"])
            names = {entry.filename.rstrip("/"): entry for entry in members}
            found = set()
            for path in native.entries(source):
                owner.live()
                if path.name not in (".artifact-manifest.json", "CodeResources"):
                    continue
                require(path.is_file() and not path.is_symlink(),
                        "Sealed descriptor must be a genuine regular prepared file")
                relative = path.relative_to(source).as_posix()
                member = item["root"] + "/" + relative
                require(member in names, "Exported ZIP lost a sealed preparation resource: " + member)
                info = names[member]
                require(not info.is_dir() and info.file_size <= 16 * 1024**2
                        and stat.S_IFMT(info.external_attr >> 16) == stat.S_IFREG,
                        "Sealed descriptor ZIP member type or size differs")
                before = record(path)
                body = archive.read(info)
                require(len(body) == before["bytes"] == info.file_size
                        and hashlib.sha256(body).hexdigest() == before["sha256"]
                        and ((info.external_attr >> 16) & 0o777) == stat.S_IMODE(path.stat().st_mode)
                        and record(path) == before,
                        "Exported ZIP changed sealed descriptor bytes or permissions")
                rows.append({"target": item["target"], "prepared": before, "member": member,
                             "archiveSHA256": item["checksum"], "crc32": info.CRC,
                             "mode": stat.S_IMODE(path.stat().st_mode)})
                found.add(relative)
            if item["target"] in ("hermesvm", "ReactNativeHeaders"):
                require({".artifact-manifest.json", "_CodeSignature/CodeResources"}.issubset(found),
                        "Both actual failed framework roots need complete sealed archive witnesses")
    return json_put(owner.evidence / "regenerated-sealed-archive-resources.json", rows)


def regenerate_native(owner, evidence, private, bootstrap, bootstrap_assets, native, head, tracked):
    """Original Expo preparation in a fresh source worktree, then real export/publish/install."""
    producer = private / "complete-native-producer"
    require(not producer.exists() and not producer.is_symlink(), "Fresh native producer worktree required")
    owner.run(["git", "worktree", "add", "--detach", str(producer), head], "native-producer-worktree", 120)
    require(producer.stat().st_dev == ROOT.stat().st_dev,
            "The finite native worktree and consumer must share the admitted volume")
    producer_head = owner.run(["git", "-C", str(producer), "rev-parse", "HEAD"],
                              "native-producer-head", 30).read_text().strip()
    require(producer_head == head, "Private producer source revision differs")
    owner.run(["git", "-C", str(producer), "apply", "--check", "--whitespace=nowarn",
               str(evidence / "upstream-inputs.patch")], "native-producer-upstream-check", 30)
    owner.run(["git", "-C", str(producer), "apply", "--whitespace=nowarn",
               str(evidence / "upstream-inputs.patch")], "native-producer-upstream-apply", 30)
    for name, expected in bootstrap["inputSHA256"].items():
        require(digest(producer / name) == digest(ROOT / name) == expected,
                "Original private producer input differs: " + name)
    require(digest(producer / "Scripts/SDK/native_artifacts.py") == PINS["Scripts/SDK/native_artifacts.py"]["sha256"],
            "Private exporter differs from the reviewed manifest-preserving source")
    reuse = ["TNSWidgets", "NSCWinterTC", "NodeMobile", "Python"]
    bootstrap_cache = private / "native-cache"
    old_common = ["python3", "Scripts/SDK/native_artifacts.py", "install", "--catalog",
                  str(bootstrap_assets / "native-artifacts.json"), "--root", str(producer),
                  "--cache", str(bootstrap_cache)]
    owner.run(old_common + ["--targets", *reuse, "--without-host-support"],
              "native-producer-reuse-four-frameworks", 600)
    owner.run(old_common + ["--targets", "TNSWidgets", "NSCWinterTC", "Python"],
              "native-producer-reuse-native-support", 600)
    for name in reuse:
        old = next(item for item in bootstrap["artifacts"] if item["target"] == name)
        require(native.framework_libraries(producer / old["installPath"], name) == old["libraries"],
                "An unaffected reused native framework differs")
    owner.run(["node", "Scripts/MiniApps/install-tooling.mjs", "--engine=expo", "--ignore-scripts"],
              "native-producer-original-expo-tooling", 600, cwd=producer)
    owner.run(["node", "Scripts/Expo/prepare-ios-dependencies.mjs"],
              "native-producer-original-expo-preparation", 3600, cwd=producer)
    for name, expected in bootstrap["inputSHA256"].items():
        require(digest(producer / name) == digest(ROOT / name) == expected,
                "Original native producer input changed during preparation: " + name)
    for name in reuse:
        old = next(item for item in bootstrap["artifacts"] if item["target"] == name)
        require(native.framework_libraries(producer / old["installPath"], name) == old["libraries"],
                "Original Expo preparation changed an unaffected reused native framework")
    # The private original Native API preparer may regenerate its own sources.
    # Those private sources are not copied into the consumer or the native catalog.
    private_changes = owner.run(["git", "-C", str(producer), "diff", "--name-only", "HEAD"],
                                "native-producer-source-changes", 30).read_text().splitlines()
    private_prefixes = ("Packages/HanlinExpoNativeAPI/Sources/",
                        "Packages/HanlinExpoNativeAPI/Artifacts/Libffi.xcframework/",
                        "Packages/HanlinExpoNativeAPI/bridge-source/",
                        "Packages/HanlinExpoRuntime/Artifacts/",
                        "Packages/HanlinExpoRuntime/Sources/ExpoWidgets/Resources/ExpoWidgets.bundle/")
    require(all(name in UPSTREAM_PATHS | DOC_PATHS | {"Config.xcconfig"}
                or name.startswith(private_prefixes) for name in private_changes),
            "Private original producer changed an undeclared source area")
    for row in TRACKED_NATIVE_INPUTS:
        if row["root"].endswith("ExpoWidgets.bundle"):
            value = record(producer / row["path"])
            require(value["bytes"] == row["bytes"] and value["sha256"] == row["sha256"]
                    and stat.S_IMODE((producer / row["path"]).stat().st_mode) == 0o644,
                    "Regenerated Widgets support differs from the qualified current Host sources")
    source_host = ROOT / "AI_HLY/RuntimeHostResources.zip"
    target_host = producer / "AI_HLY/RuntimeHostResources.zip"
    require(not target_host.exists() and not target_host.is_symlink(),
            "Do not substitute an old Host archive in the fresh producer")
    host_identity = record(source_host)
    os.link(source_host, target_host)
    require(record(target_host)["sha256"] == host_identity["sha256"]
            and record(target_host)["bytes"] == host_identity["bytes"],
            "The genuine current Host copy differs")
    # A source manifest and all root signatures must be complete before export.
    before_signatures = verify_native_signatures(owner, producer, bootstrap, "regenerated-before-export-signatures")
    assets = private / "regenerated-native"
    require(not assets.exists(), "Fresh native export directory required")
    owner.run(["python3", "Scripts/SDK/native_artifacts.py", "export", "--root", str(ROOT),
               "--prepared-root", str(producer), "--output", str(assets)],
              "export-complete-regenerated-native", 1200)
    generated_path = assets / "native-artifacts.json"
    generated_bytes = generated_path.read_bytes()
    generated = json.loads(generated_bytes)
    require(generated["state"] == "prepared" and generated["sourceCommit"] == head
            and generated["scope"] == "full" and not generated["missingTargets"]
            and len(generated["artifacts"]) == 15 and len(generated["supportArtifacts"]) == 5
            and generated["inputSHA256"] == bootstrap["inputSHA256"]
            and generated["releaseTag"] != bootstrap["releaseTag"],
            "Only a complete genuinely regenerated distinct prepared catalog is admissible")
    for name in reuse:
        old = next(item for item in bootstrap["artifacts"] if item["target"] == name)
        current = next(item for item in generated["artifacts"] if item["target"] == name)
        require(current["libraries"] == old["libraries"],
                "The regenerated catalog must preserve every unaffected original native library")
    require(sum(item["bytes"] for item in generated["artifacts"] + generated["supportArtifacts"]) <= 1024**3,
            "Finite regenerated archive allowance exceeded")
    sealed_resources = verify_sealed_archive_resources(owner, producer, generated, assets, native)
    prepared_record = put(evidence / "native-catalog.regenerated.prepared.original.json", generated_bytes)
    owner.run(["python3", "Scripts/SDK/native_artifacts.py", "verify", "--catalog", str(generated_path),
               "--assets", str(assets)], "verify-complete-regenerated-native", 600)
    owner.run(["python3", "Scripts/SDK/native_artifacts.py", "publish", "--catalog", str(generated_path),
               "--assets", str(assets)], "publish-complete-regenerated-native", 1200)
    published_bytes = generated_path.read_bytes()
    published = json.loads(published_bytes)
    require(published["state"] == "published" and published["releaseTag"] == generated["releaseTag"]
            and published["sourceCommit"] == head and published["inputSHA256"] == generated["inputSHA256"]
            and published["artifacts"] == generated["artifacts"]
            and published["supportArtifacts"] == generated["supportArtifacts"],
            "Only genuine original publication/readback may advance the catalog")
    published_record = put(evidence / "prepared-native/native-artifacts.json", published_bytes)
    cache = private / "regenerated-native-cache"
    cache.mkdir()
    for item in published["artifacts"] + published["supportArtifacts"]:
        os.link(assets / item["archive"], cache / (item["checksum"] + "-" + item["archive"]))
    binding = bind_regenerated_tracked_inputs(tracked, published, assets, native)
    common = ["python3", "Scripts/SDK/native_artifacts.py", "install", "--catalog", str(generated_path),
              "--root", str(ROOT), "--cache", str(cache)]
    owner.run(common + ["--without-host-support"], "install-regenerated-frameworks", 600)
    selected = [item["target"] for item in published["artifacts"] if item["target"] != "NodeMobile"]
    owner.run(common + ["--targets", *selected], "install-regenerated-selected-support", 600)
    for item in published["artifacts"]:
        owner.live()
        require(native.framework_libraries(ROOT / item["installPath"], item["target"]) == item["libraries"],
                "Consumer native libraries differ from their regenerated catalog")
    require(record(source_host) == host_identity, "Current qualified Host changed during native regeneration")
    owner.run(["python3", "Scripts/SDK/native_artifacts.py", "verify-source", "--catalog",
               str(generated_path), "--root", str(ROOT), "--targets", *selected],
              "regenerated-native-source-check", 120)
    after_signatures = verify_native_signatures(owner, ROOT, published, "installed-regenerated-signatures")
    for name, expected in bootstrap["inputSHA256"].items():
        require(digest(ROOT / name) == expected, "Consumer native preparation source changed")
    proof = json_put(evidence / "native-regeneration.json",
        {"status": "PASS_ORIGINAL_REGENERATION_PUBLICATION_INSTALLATION",
         "sourceCommit": head, "runID": os.environ["GITHUB_RUN_ID"],
         "bootstrapCatalogSHA256": CATALOG_SHA, "bootstrapReleaseTag": bootstrap["releaseTag"],
         "bootstrapUse": "Historical managed bootstrap only; no Apple consumer build used it in this route.",
         "producerRoot": str(producer), "producerSourceChanges": private_changes,
         "privateGeneratedSourcesCopiedToConsumer": False, "reusedNativeTargets": reuse,
         "originalExpoPreparation": "Executed unchanged locked preparer and its original imported producers.",
         "preparedCatalog": prepared_record, "publishedCatalog": published_record,
         "releaseTag": published["releaseTag"], "inputSHA256": published["inputSHA256"],
         "currentHost": host_identity, "trackedInputBinding": binding,
         "beforeExportSignatures": before_signatures, "sealedArchiveResources": sealed_resources,
         "installedSignatures": after_signatures,
         "nativeCasesExecutedHere": 0, "pairedUI": "NOT_RUN"})
    return published, assets, proof


def prepare(owner, evidence):
    fixed_sources()
    require_environment()
    require(shutil.disk_usage(ROOT).free >= ADMISSION_BYTES, "Original conservative cold-admission estimate is unavailable")
    for name in ("HOST_PROOF_RUN_ID", "FOREGROUND_PROOF_RUN_ID"):
        require(os.environ[name].isdigit(), "Fixed numeric source run required")
    head = owner.run(["git", "rev-parse", "HEAD"], "source-head", 30).read_text().strip()
    owner.run(["git", "merge-base", "--is-ancestor", BASE, head], "source-base", 30)
    changes = owner.run(["git", "diff", "--name-status", BASE, head], "source-additions", 30).read_text().splitlines()
    require(len(changes) == 5 and set(changes) == ({"A\t" + name for name in ADDITIONS}
            | {"M\t" + name for name in PACKAGING_PATHS | {WORKFLOW}}),
            "Only the original three route paths and two reviewed packaging paths may follow the fix")
    require(not owner.run(["git", "status", "--porcelain", "--untracked-files=normal"], "initial-status", 30).read_text().strip(),
            "The initial checkout is not clean")
    owner.run(["python3", "Scripts/ProductSplit/verify_targets.py"], "original-target-membership", 120)

    private = Path(os.environ["RUNNER_TEMP"]) / ("hanlin-query-isolation-" + os.environ["GITHUB_RUN_ID"] + "-" + os.environ["GITHUB_RUN_ATTEMPT"])
    private.mkdir(mode=0o700)
    source_zip = private / "darwin-host-sdk.original.zip"
    owner.run(["gh", "api", f"repos/{REPOSITORY}/actions/artifacts/{ARTIFACT}/zip"],
              "download-retained-producer", 600, binary=source_zip, maximum=ARTIFACT_BYTES)
    require(source_zip.stat().st_size == ARTIFACT_BYTES and digest(source_zip) == ARTIFACT_SHA,
            "Whole retained artifact identity differs")
    assets = private / "prepared-native"
    assets.mkdir()
    with zipfile.ZipFile(source_zip) as archive:
        prefix = "app-split-evidence/prepared-native/"
        catalog_bytes = whole_member(archive, prefix + "native-artifacts.json", 29895, CATALOG_SHA)
        catalog = json.loads(catalog_bytes)
        require(catalog["state"] == "prepared" and catalog["sourceCommit"] == ORIGIN and catalog["scope"] == "full",
                "Original prepared native provenance differs")
        require(len(catalog["artifacts"]) == 15 and len(catalog["supportArtifacts"]) == 5 and not catalog["missingTargets"],
                "Complete original native catalog required")
        put(evidence / "native-catalog.prepared.original.json", catalog_bytes)
        put(assets / "native-artifacts.json", catalog_bytes)
        producer = whole_member(archive, "app-split-evidence/host-sdk-producer.json", 6555, PRODUCER_SHA)
        put(evidence / "retained-host-sdk-producer.original.json", producer)
        patch = whole_member(archive, prefix + "upstream-inputs.patch", 59821, PATCH_SHA)
        put(evidence / "upstream-inputs.patch", patch)
        changed = {line.split(" b/", 1)[0][len("diff --git a/"):] for line in patch.decode().splitlines() if line.startswith("diff --git a/")}
        require(changed == UPSTREAM_PATHS and not changed.intersection(catalog["inputSHA256"]), "Original upstream patch scope changed")
        for item in catalog["artifacts"] + catalog["supportArtifacts"]:
            name = item["archive"]
            require(Path(name).name == name and name.endswith(".zip"), "Unexpected native archive name")
            body = whole_member(archive, prefix + name, item["bytes"], item["checksum"])
            require(len(body) == item["bytes"], "Exact native archive size differs")
            put(assets / name, body)
    native = module(ROOT / "Scripts/SDK/native_artifacts.py", "original_native_artifacts")
    require(len(catalog["inputSHA256"]) == 16, "All16 original native inputs required")
    for name, expected in catalog["inputSHA256"].items():
        require(digest(ROOT / name) == expected, "Original native source input differs: " + name)
    owner.run(["git", "apply", "--check", "--whitespace=nowarn", str(evidence / "upstream-inputs.patch")], "upstream-check", 30)
    owner.run(["git", "apply", "--whitespace=nowarn", str(evidence / "upstream-inputs.patch")], "original-upstream-patch", 30)
    owner.run(["python3", "Scripts/SDK/native_artifacts.py", "verify", "--catalog", str(assets / "native-artifacts.json"),
               "--assets", str(assets)], "verify-retained-native", 600)
    owner.run(["python3", "Scripts/SDK/native_artifacts.py", "publish", "--catalog", str(assets / "native-artifacts.json"),
               "--assets", str(assets)], "publish-native-original", 1200)
    published = json.loads((assets / "native-artifacts.json").read_text())
    require(published["state"] == "published" and published["inputSHA256"] == catalog["inputSHA256"]
            and published["artifacts"] == catalog["artifacts"] and published["supportArtifacts"] == catalog["supportArtifacts"],
            "Only the original readback-verified publication may be installed")
    put(evidence / "native-catalog.bootstrap.published.original.json", (assets / "native-artifacts.json").read_bytes())
    cache = private / "native-cache"
    cache.mkdir()
    for item in catalog["artifacts"] + catalog["supportArtifacts"]:
        os.link(assets / item["archive"], cache / (item["checksum"] + "-" + item["archive"]))
    common = ["python3", "Scripts/SDK/native_artifacts.py", "install", "--catalog",
              str(assets / "native-artifacts.json"), "--root", str(ROOT), "--cache", str(cache)]
    tracked_native = TrackedNativeInputs(owner, evidence, catalog, assets, native)
    tracked_native.preserve("Packages/HanlinExpoNativeAPI/Artifacts/Libffi.xcframework")
    owner.run(common + ["--without-host-support"], "install-original-frameworks", 600)

    owner.run(["python3", "Scripts/ProductSplit/restore_host_proof.py"], "original-source-proof-reuse", 1200)
    host_reuse = json.loads((evidence / "host-reuse.json").read_text())
    foreground = json.loads((evidence / "foreground-reuse.json").read_text())
    require(host_reuse["status"] == "ELIGIBLE_PENDING_DEPENDENCY_CHECK" and
            foreground["status"] == "REUSED_VERIFIED_PASS" and foreground["count"] == 53,
            "Original source/toolchain proof reuse did not qualify")
    environment = dict(os.environ, HOST_PREREQUISITES_DEFERRED="true")
    host_log = owner.run(["bash", "Scripts/Runtime/prepare-runtime-host-query-isolation.sh"], "current-original-host", 2400, environment=environment)
    os.link(host_log, evidence / "native-dependencies.log")
    require(record(evidence / "native-dependencies.log")["sha256"] == record(host_log)["sha256"],
            "Original producer log alias differs")
    metadata = json.loads((ROOT / "build/runtime-host/host-metadata.json").read_text())
    require(metadata["hostTests"] == "REUSED_VERIFIED_PASS" and metadata["jitlessArchiveSmoke"] == "passed",
            "Fresh current Host must retain original179 reuse and an actual packed JITless pass")
    put(ROOT / "AI_HLY/RuntimeHostResources.zip", (ROOT / "build/runtime-host/RuntimeHostResources.zip").read_bytes())

    tracked_native.preserve("Packages/HanlinExpoRuntime/Sources/ExpoWidgets/Resources/ExpoWidgets.bundle")
    # Preserve the same two generated npm metadata scripts through the original
    # independent path. Every other unmanaged support collision still fails.
    collisions = []
    for item in catalog["supportArtifacts"]:
        if item["target"] == "HanlinNodeHostSupport":
            continue
        for name in item["installPaths"]:
            path = ROOT / name
            if path.exists() or path.is_symlink():
                require(name in COLLISIONS and path.resolve().is_relative_to(ROOT) and
                        not path.is_symlink() and path.is_file(), "Unexpected unmanaged support collision: " + name)
                value = path.stat()
                require(value.st_uid == os.geteuid() and value.st_nlink == 1, "Generated support ownership differs")
                before = record(path)
                destination = evidence / "retained-generated-support" / (hashlib.sha256(name.encode()).hexdigest() + ".original")
                destination.parent.mkdir(parents=True, exist_ok=True)
                require(not destination.exists(), "Original generated-support preservation already exists")
                path.rename(destination)
                require(digest(destination) == before["sha256"] and destination.stat().st_size == before["bytes"],
                        "Generated support preservation differs")
                collisions.append({"original": before, "retained": record(destination), "mode": value.st_mode,
                                   "uid": value.st_uid, "gid": value.st_gid})
    json_put(evidence / "generated-support-preservation.json", collisions)
    selected = [item["target"] for item in catalog["artifacts"] if item["target"] != "NodeMobile"]
    require(len(selected) == 14, "Exact original support selection required")
    owner.run(common + ["--targets", *selected], "install-original-selected-support", 600)
    for item in catalog["artifacts"]:
        owner.live()
        require(native.framework_libraries(ROOT / item["installPath"], item["target"]) == item["libraries"],
                "Installed native slices differ from the actual original catalog")
    owner.run(["python3", "Scripts/SDK/native_artifacts.py", "verify-source", "--catalog",
               str(assets / "native-artifacts.json"), "--root", str(ROOT), "--targets", *selected],
               "original-native-source-check", 120)
    for engine in ("expo", "nativescript"):
        owner.run(["node", "Scripts/MiniApps/install-tooling.mjs", "--engine=" + engine, "--verify"],
                  "post-support-" + engine + "-authoring-check", 300)
    owner.run(["node", "Scripts/MiniApps/check-authoring-examples.mjs", "--sdk-archive",
               "build/runtime-host/RuntimeHostResources.zip", "--require-sdk-docs", "--report",
               str(evidence / "miniapp-documentation-snippets.json")], "original-guide-blocks", 300)
    catalog, assets, regeneration = regenerate_native(owner, evidence, private, published, assets, native, head, tracked_native)
    put(ROOT / "Config.xcconfig", CONFIG)
    fixed_sources()
    tracked_native_proof = tracked_native.installed()
    status = owner.run(["git", "diff", "--name-only", "HEAD"], "prepared-source-changes", 30).read_text().splitlines()
    tracked_paths = {row["path"] for row in TRACKED_NATIVE_INPUTS}
    require(set(status).intersection(tracked_paths) == set(tracked_native.changed)
            and set(status).issubset(UPSTREAM_PATHS | DOC_PATHS | set(tracked_native.changed)),
            "Only the exact authenticated installed tracked outputs may differ")
    return {"sourceCommit": head, "baseFix": BASE,
            "nativePreparedCatalogSHA256": digest(evidence / "native-catalog.regenerated.prepared.original.json"),
            "retainedBootstrapCatalogSHA256": CATALOG_SHA, "nativeRegeneration": regeneration,
            "trackedNativePreservation": tracked_native_proof,
            "nativePublishedCatalog": record(evidence / "prepared-native/native-artifacts.json"),
            "currentHostMetadata": record(ROOT / "build/runtime-host/host-metadata.json"),
            "currentHostArchive": record(ROOT / "AI_HLY/RuntimeHostResources.zip"),
            "foregroundReuse": record(evidence / "foreground-reuse.json"),
            "hostPrecheck": record(evidence / "query-isolation-host-precheck.json"),
            "originalArtifact": record(source_zip),
            "nativeCompilation": "ORIGINAL_EXPO_PREPARER_EXECUTED_SEE_OWNED_LOGS",
            "hostTests": "REUSED_VERIFIED_PASS", "pairedUI": "NOT_RUN"}

def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("phase", choices=("prepare", "check-host", "paired"))
    parser.add_argument("work", nargs="?")
    args = parser.parse_args()
    evidence = evidence_root()
    if args.phase == "check-host":
        require(args.work is not None, "Current Host work directory required")
        check_host(Path(args.work))
        return
    evidence.mkdir(parents=True, exist_ok=True)
    phase = args.phase
    if phase == "prepare":
        started = float(os.environ["QUERY_ROUTE_STARTED_UNIX"])
        require(0 <= time.time() - started < ACTIVE_SECONDS, "Original job clock is missing or expired")
    else:
        prepared = json.loads((evidence / "query-isolation-prepare.receipt.json").read_text())
        require(prepared["status"] == "PASS_PREPARATION_ONLY" and prepared["allKnownGroupsClosed"],
                "Actual closed current preparation is required")
        started = prepared["startedUnix"]
    owner = Owner(evidence, phase, started)
    result = {"schemaVersion": 1, "phase": phase, "status": "RUNNING", "startedUnix": started,
              "commands": owner.rows, "failure": None, "allKnownGroupsClosed": False}
    try:
        if phase == "prepare":
            result["prepared"] = prepare(owner, evidence)
            result["status"] = "PASS_PREPARATION_ONLY"
        else:
            fixed_sources()
            require_environment()
            producer = json.loads((evidence / "host-sdk-producer.json").read_text())
            require(producer["status"] == "VERIFIED_HOST_SDK" and producer["hostTests"]["status"] == "REUSED_VERIFIED_PASS",
                    "The original current producer receipt is required")
            regeneration_ref = prepared["prepared"]["nativeRegeneration"]
            require(record(regeneration_ref["path"]) == regeneration_ref, "Regeneration proof changed")
            regeneration = json.loads(Path(regeneration_ref["path"]).read_text())
            catalog_ref = regeneration["publishedCatalog"]
            require(record(catalog_ref["path"]) == catalog_ref
                    and producer["nativeCatalog"]["sha256"] == catalog_ref["sha256"],
                    "The paired producer must consume the exact regenerated published catalog")
            current_catalog = json.loads(Path(catalog_ref["path"]).read_text())
            installed = json.loads((ROOT / ".hanlin-sdk/native-artifacts-installed.json").read_text())
            require(regeneration["status"] == "PASS_ORIGINAL_REGENERATION_PUBLICATION_INSTALLATION"
                    and regeneration["sourceCommit"] == producer["sourceCommit"] == os.environ["GITHUB_SHA"]
                    and regeneration["runID"] == os.environ["GITHUB_RUN_ID"]
                    and current_catalog["state"] == "published"
                    and current_catalog["releaseTag"] == regeneration["releaseTag"] == installed["releaseTag"]
                    and current_catalog["releaseTag"] != regeneration["bootstrapReleaseTag"],
                    "The historical failing release cannot qualify a consumer build")
            require(record(ROOT / "AI_HLY/RuntimeHostResources.zip")["sha256"] == producer["shippingHostArchive"]["sha256"],
                    "Current shipping Host differs from the original producer receipt")
            owner.run(["python3", "Scripts/ProductSplit/run_paired_acceptance.py"], "original-cross-product3", 9000)
            acceptance_path = evidence / "paired-product/acceptance.json"
            acceptance = json.loads(acceptance_path.read_text())
            summary = acceptance["summary"]
            require(acceptance["status"] == "EXECUTED_PASS" and acceptance["ui"] == "EXECUTED_PASS"
                    and summary["passedTests"] == 3 and summary.get("failedTests", 0) == 0
                    and summary.get("skippedTests", 0) == 0, "Original paired3 acceptance remains incomplete")
            result["originalAcceptance"] = record(acceptance_path)
            result["status"] = "PASS_ORIGINAL_CROSS_PRODUCT_RUNNER"
            result["acceptanceScope"] = "Only the unchanged original three-method cross_product cohort and its real product/source/entitlement/private-state checks."
    except BaseException as error:
        result["status"] = "FAIL"
        result["failure"] = {"type": type(error).__name__, "message": str(error)}
    finally:
        result["finishedUnix"] = time.time()
        result["freeAfter"] = shutil.disk_usage(ROOT).free
        result["allKnownGroupsClosed"] = all(row["closed"] for row in owner.rows)
        reference = json_put(evidence / ("query-isolation-" + phase + ".receipt.json"), result)
        print(json.dumps({"status": result["status"], "receipt": reference,
                          "allKnownGroupsClosed": result["allKnownGroupsClosed"]}), flush=True)
    if result["status"] == "FAIL" or not result["allKnownGroupsClosed"]:
        raise SystemExit(1)

if __name__ == "__main__":
    main()
