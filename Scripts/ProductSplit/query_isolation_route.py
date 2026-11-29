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
ADMISSION_BYTES = 18402166938
LIVE_FLOOR = 1024**3
LOG_CAP = 128 * 1024**2
JOB_SECONDS = 210 * 60
ACTIVE_SECONDS = JOB_SECONDS - 120
PINS = json.loads("{\"Scripts/SDK/native_artifacts.py\":{\"bytes\":40936,\"sha256\":\"6c11725c13a7ba9a47ac1c6e2e6056606ef9f5da4899b265daaf62e326f2574b\"},\"Scripts/ProductSplit/restore_host_proof.py\":{\"bytes\":21870,\"sha256\":\"32839704c91a582774ad269c6b4c8d69cd66e3937d1dc4f7d0bd955b0ffd8901\"},\"Scripts/Runtime/host_test_proof.py\":{\"bytes\":29237,\"sha256\":\"30d88dd9971a6de61d38f938c73142f37ed0125375b290c94aaa5d9d1f14a3d3\"},\"Scripts/Runtime/prepare-runtime-host.sh\":{\"bytes\":5467,\"sha256\":\"b4c0d704adfcaa32320ad8aeab2d6b28898aa98f33808bf368c8697fa1494aaf\"},\"Scripts/Runtime/runtime_host_archive.py\":{\"bytes\":11341,\"sha256\":\"c446a8bcd0bebb30193eab35e6588662d9c989c4e656be020259a94428c0c8c6\"},\"Scripts/ProductSplit/run_paired_acceptance.py\":{\"bytes\":47871,\"sha256\":\"a99b6194f8dd20bc30998ff2ad9e86ec219415a00615b250c65670f7dfcdba7d\"},\"Scripts/ProductSplit/verify_targets.py\":{\"bytes\":13079,\"sha256\":\"1e376e557a614aefda68893c0c0dfea35cf85331f835cbd622414871ac326e29\"},\"Scripts/MiniApps/stage-sdk.mjs\":{\"bytes\":26562,\"sha256\":\"ada2e076e06acdecbbed60043447167203e200e23f79e0be096a5832c67d6cfb\"},\"AI_HLYUITests/HanlinPairedProductUITests.swift\":{\"bytes\":27744,\"sha256\":\"4c578e22ccd2b7e6ade0346ac91b20e9a4b92c28d3f42d0bbdc0fd1881636832\"},\"AI_HLY.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved\":{\"bytes\":9960,\"sha256\":\"610bcbb9a7f90c27e3bd3ecd3b1d139fe3ff72ed18086327d1d96c437de932f5\"},\"docs/product-split/target-membership.json\":{\"bytes\":9419,\"sha256\":\"5d0e3634171214a42ffea47ed98ecf2d4660eb7b77f9977d9ede9d049cf2e521\"},\"Scripts/MiniApps/install-tooling.mjs\":{\"bytes\":10914,\"sha256\":\"6fb5f130d1a381d628ffa5042eff7ce36d48431ed7636a36c28fec20e5b79120\"}}")
WORKFLOW = ".github/workflows/validate-app-split.yml"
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

    def run(self, argv, label, seconds, *, binary=None, maximum=None, environment=None):
        self.live()
        require(len(self.rows) < 80, "Finite command set exhausted")
        path = binary or self.evidence / (self.phase + "-" + label + ".log")
        cap = maximum if binary is not None else LOG_CAP
        row = {"argv": argv, "log": str(path), "timeoutSeconds": seconds,
               "startedUnix": time.time(), "signals": [], "closed": True}
        self.rows.append(row)
        process = None
        error = None
        stderr_stream = None
        stderr_path = self.evidence / (self.phase + "-" + label + ".stderr.original")
        path.parent.mkdir(parents=True, exist_ok=True)
        try:
            if binary is not None:
                stderr_stream = stderr_path.open("xb")
            with path.open("xb") as output:
                process = subprocess.Popen(argv, cwd=ROOT, env=environment, stdin=subprocess.DEVNULL,
                    stdout=output, stderr=(stderr_stream if binary is not None else subprocess.STDOUT),
                    start_new_session=True)
                row.update(pid=process.pid, pgid=process.pid, closed=False)
                while process.poll() is None:
                    self.live()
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

def prepare(owner, evidence):
    fixed_sources()
    require_environment()
    require(shutil.disk_usage(ROOT).free >= ADMISSION_BYTES, "Original conservative cold-admission estimate is unavailable")
    for name in ("HOST_PROOF_RUN_ID", "FOREGROUND_PROOF_RUN_ID"):
        require(os.environ[name].isdigit(), "Fixed numeric source run required")
    head = owner.run(["git", "rev-parse", "HEAD"], "source-head", 30).read_text().strip()
    owner.run(["git", "merge-base", "--is-ancestor", BASE, head], "source-base", 30)
    changes = owner.run(["git", "diff", "--name-status", BASE, head], "source-additions", 30).read_text().splitlines()
    require(len(changes) == 3 and set(changes) == ({"A\t" + name for name in ADDITIONS} | {"M\t" + WORKFLOW}),
            "Only the registered-workflow scope and two reviewed route additions may follow the fix")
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
    put(evidence / "prepared-native/native-artifacts.json", (assets / "native-artifacts.json").read_bytes())
    cache = private / "native-cache"
    cache.mkdir()
    for item in catalog["artifacts"] + catalog["supportArtifacts"]:
        os.link(assets / item["archive"], cache / (item["checksum"] + "-" + item["archive"]))
    common = ["python3", "Scripts/SDK/native_artifacts.py", "install", "--catalog",
              str(assets / "native-artifacts.json"), "--root", str(ROOT), "--cache", str(cache)]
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

    # The original installer refuses all unmanaged collisions. Preserve only the
    # two known generated npm metadata scripts before installing the genuine
    # published replacements; no source, framework, account or test path moves.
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
    put(ROOT / "Config.xcconfig", CONFIG)
    fixed_sources()
    status = owner.run(["git", "diff", "--name-only"], "prepared-source-changes", 30).read_text().splitlines()
    require(set(status).issubset(UPSTREAM_PATHS | DOC_PATHS), "Unexpected generated product-source change")
    return {"sourceCommit": head, "baseFix": BASE, "nativePreparedCatalogSHA256": CATALOG_SHA,
            "nativePublishedCatalog": record(evidence / "prepared-native/native-artifacts.json"),
            "currentHostMetadata": record(ROOT / "build/runtime-host/host-metadata.json"),
            "currentHostArchive": record(ROOT / "AI_HLY/RuntimeHostResources.zip"),
            "foregroundReuse": record(evidence / "foreground-reuse.json"),
            "hostPrecheck": record(evidence / "query-isolation-host-precheck.json"),
            "originalArtifact": record(source_zip), "nativeCompilation": "NOT_RUN",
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
