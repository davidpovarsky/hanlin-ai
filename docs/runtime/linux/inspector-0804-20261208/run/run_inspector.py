#!/usr/bin/env python3
"""Execute only the exact original0804 pairing inspector against finite fixtures."""

import argparse
import ast
from datetime import datetime, timezone
import hashlib
import importlib.util
import json
import os
from pathlib import Path
import re
import shutil
import signal
import subprocess
import tarfile
import time

REVISION = "3e36254af48c34214e739f5b5a0c09ae220a49ca"
PACKAGE = "12384d711b95fce50da5ec43acba78e3be45c0b6"
INSPECTOR_SHA = "ac259c4a2ff4695144afdcbd17bb0a1831a224d5bca880f62469421eda33f467"
GO_ARCHIVE_SHA = "a012b25b571bd0138a03dcd25375ceba866fe5ca822f426d2c66a4de56fd3f4b"
GO_ARCHIVE_BYTES = 64626620
WATCHDOG_SHA = "b4b7c1bae899de8340b7fdff4a77ec44cd5d152ade9b9a3dee75e7401d67fc75"
SING_TUN = "v0.9.7-0.20261208115507-8bea429fe24d"
SING_TUN_SHA = "cf91a37d0ba1d132f4e9671b6bd1eec1e0615afa7749e430d2a53504cca9730a"
SING_TUN_MOD_SHA = "89300830457522375df3f4326c69d60da5746c5553625d368334e7e1b2951979"
TOP_LEVEL = {
    "TestForwardPairingRejectsAtEverySplit", "TestReverseLockdownRejectsAtEverySplit",
    "TestSingleByteFragmentsPreserveSignatures", "TestUnrelatedTrafficWaitsForBothDirections",
    "TestPartialSignaturesAndEmptyChunksRemainUndecided", "TestGenericXMLPrefixAloneDoesNotReject",
    "TestLegacyBinaryAndDifferentXMLDoNotMatchCurrentSignature", "TestSignaturesAreDirectionAndOffsetSpecific",
    "TestMismatchAfterPartialPrefixAcceptsUnrelatedTraffic", "TestLargeFiniteChunksDoNotPanicOrHideLeadingSignatures",
    "TestInterleavedDirectionsPreservePendingDetection", "TestExcludedDirectionsDoNotRestartOnLaterPayload",
}


def utc():
    return datetime.now(timezone.utc).isoformat()


def require(condition, message):
    if not condition:
        raise RuntimeError(message)


def sha(path):
    path = Path(path)
    require(path.is_file() and not path.is_symlink(), "Expected regular input: " + str(path))
    value = hashlib.sha256()
    with path.open("rb") as stream:
        while True:
            chunk = stream.read(1024 * 1024)
            if not chunk:
                break
            value.update(chunk)
    return value.hexdigest()


def write(path, value):
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(value, indent=2, sort_keys=True) + "\n")


def copy_exact(source, target, expected):
    require(sha(source) == expected, "Authenticated input changed: " + str(source))
    target.parent.mkdir(parents=True, exist_ok=True)
    require(not target.exists(), "Refusing to replace fixture/cache input")
    shutil.copyfile(source, target)
    require(sha(target) == expected, "Input copy changed bytes")
    return {"source": str(source), "target": str(target), "sha256": expected, "bytes": target.stat().st_size}


def load_watchdog(controller, work):
    path = controller / "docs/runtime/linux/source-native-20261208/run/execute-local-ci3.py"
    require(sha(path) == WATCHDOG_SHA, "Previously reviewed ownership helper changed")
    selected = {"process_snapshot", "owned_processes", "terminate_owned", "observe"}
    tree = ast.parse(path.read_text())
    functions = [node for node in tree.body if isinstance(node, ast.FunctionDef) and node.name in selected]
    require({node.name for node in functions} == selected, "Incomplete original ownership helpers")
    namespace = dict(globals(), ROOT=work, RSS_CAP=2*1024**3, OWN_STORAGE_CAP=1536*1024**2,
                     FREE_DISK_FLOOR=12*1024**3)
    # Reuse only the hash-bound pure ownership/resource functions. Never execute
    # the earlier producer launcher's top-level actions or write its workspace.
    exec(compile(ast.Module(body=functions, type_ignores=[]), str(path), "exec"), namespace)
    return namespace


def execute(label, argv, cwd, environment, work, watchdog, remaining):
    output, error = work / "receipts" / (label + ".stdout.jsonl"), work / "receipts" / (label + ".stderr.txt")
    result = {"argv": argv, "startedAt": utc(), "status": "FAILED", "observations": []}
    process, identities, started = None, {}, time.monotonic()
    try:
        require(remaining > 0, "Whole inspector execution budget exhausted before launch")
        with output.open("xb") as stdout, error.open("xb") as stderr:
            process = subprocess.Popen(["/usr/bin/nice", "-n", "19", *argv], cwd=cwd, env=environment,
                                       stdout=stdout, stderr=stderr, start_new_session=True)
            result["pid"] = process.pid
            while process.poll() is None:
                require(time.monotonic()-started < remaining, "Whole inspector execution deadline exceeded")
                row = watchdog["observe"](process, started, identities)
                result["observations"].append(row)
                require(not row.get("abortReason"), row.get("abortReason", ""))
                for missing in ("processObservationUnavailable", "resourceObservationUnavailable"):
                    require(not (len(result["observations"]) >= 3 and
                                 all(missing in item for item in result["observations"][-3:])),
                            "Required resource observations unavailable three times")
                require(output.stat().st_size + error.stat().st_size <= 4*1024**2, "Inspector output budget exceeded")
                try:
                    process.wait(timeout=2)
                except subprocess.TimeoutExpired:
                    pass
            result["exitCode"] = process.returncode
            require(process.returncode == 0, label + " exited " + str(process.returncode))
            require(not watchdog["owned_processes"](process, identities), "Owned descendant survived command completion")
            result["status"] = "PASS"
    except BaseException as failure:
        result["error"] = type(failure).__name__ + ": " + str(failure)
        if process is not None:
            result["cleanupSignals"] = watchdog["terminate_owned"](process, identities)
            result["exitCode"] = process.returncode
    finally:
        result.update(finishedAt=utc(), elapsedSeconds=time.monotonic()-started,
                      stdout={"path": str(output), "sha256": sha(output)} if output.exists() else None,
                      stderr={"path": str(error), "sha256": sha(error)} if error.exists() else None)
        write(work / "receipts" / (label + ".execution.json"), result)
    require(result["status"] == "PASS", result.get("error", label + " failed"))
    return result


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--spec", type=Path, required=True)
    args = parser.parse_args()
    spec = json.loads(args.spec.read_text())
    controller = Path(__file__).resolve().parents[4]
    work, original = Path(spec["workspace"]), Path(spec["upstreamSource"])
    native, new_module = Path(spec["originalNativeWorkspace"]), Path(spec["newSingTunInputs"])
    require(not work.exists() and work.is_absolute() and work.parent.resolve() == work.parent,
            "Inspector workspace must be new and owned")
    require(subprocess.check_output(["git", "rev-parse", "HEAD"], cwd=controller, text=True).strip() == spec["controllerRevision"],
            "Fixture controller revision drift")
    require(not subprocess.check_output(["git", "diff", "HEAD", "--", "Scripts/Runtime"], cwd=controller),
            "Fixture/controller source is not frozen")
    require(subprocess.check_output(["git", "rev-parse", "HEAD"], cwd=original, text=True).strip() == REVISION,
            "Original producer revision drift")
    require(not subprocess.check_output(["git", "status", "--porcelain", "--untracked-files=all"], cwd=original),
            "Original source checkout is not pristine")
    work.mkdir(mode=0o700)
    (work / ".storage-pin").write_text("Owned isolated original0804 inspector fixtures; no cleanup by other lanes.\n")
    receipts, fixture = work / "receipts", work / "fixture"
    receipts.mkdir(); fixture.mkdir()
    shutil.copyfile(args.spec, receipts / "spec.json")
    start = time.monotonic()
    summary = {"schema": 1, "status": "FAILED", "startedAt": utc(), "producerRevision": REVISION,
               "packageRevision": PACKAGE, "controllerRevision": spec["controllerRevision"],
               "inspectorOriginalSHA256": INSPECTOR_SHA, "scope": "Original single-file pairing inspector with real dependencies and synthetic byte fixtures",
               "handlerPortWiringVerified": False, "swiftOptionPropagationVerified": False,
               "guestBoots": 0, "networkDeviceOperationsRequested": 0, "testFixturesUseNetworkAPIs": False,
               "networkSyscallsInstrumented": False, "vmmBuilds": 0,
               "productAcceptance": False, "physicalDeviceAcceptance": False, "distributionAllowed": False}
    environment = {"HOME": os.environ["HOME"], "PATH": str(native / "toolchain/go/bin") + ":/usr/bin:/bin:/usr/sbin:/sbin",
        "LANG": "en_US.UTF-8", "LC_ALL": "en_US.UTF-8", "GOTOOLCHAIN": "local", "GOENV": "off", "GOWORK": "off",
        "GOFLAGS": "-mod=readonly -p=1", "GOMAXPROCS": "1", "GOAUTH": "off", "GOPROXY": "off", "GOSUMDB": "off",
        "GIT_CONFIG_NOSYSTEM": "1", "GIT_CONFIG_GLOBAL": "/dev/null", "GIT_TERMINAL_PROMPT": "0"}
    for key, path in {"GOPATH": "go", "GOMODCACHE": "modules", "GOCACHE": "go-build", "TMPDIR": "tmp", "XDG_CACHE_HOME": "cache"}.items():
        (work / path).mkdir()
        environment[key] = str(work / path)
    environment["DEVELOPER_DIR"] = subprocess.check_output(["xcode-select", "-p"], text=True, timeout=10).strip()
    signal.signal(signal.SIGTERM, lambda signum, frame: (_ for _ in ()).throw(KeyboardInterrupt("Inspector terminated")))
    try:
        pressure = subprocess.check_output(["memory_pressure", "-Q"], text=True, timeout=5)
        free = int(re.search(r"System-wide memory free percentage: (\d+)%", pressure).group(1))
        require(free >= 30 and shutil.disk_usage(work).free >= 12*1024**3, "Fresh host resource preflight failed")
        summary["preflight"] = {"memoryFreePercent": free, "freeDiskBytes": shutil.disk_usage(work).free,
                                "loadAverage": os.getloadavg()}
        write(receipts / "environment.json", {"allowlistedChildEnvironment": environment,
              "credentialVariablesPassed": [], "homeUnchanged": environment["HOME"] == os.environ["HOME"],
              "networkDependencyFetchAllowed": False, "wholeExecutionSeconds": 240,
              "testTimeoutSeconds": 20, "goParallelism": 1, "niceLevel": 19, "ownershipHelperSHA256": WATCHDOG_SHA})
        archive = native / "toolchain/go1.26.8.darwin-arm64.tar.gz"
        require(archive.stat().st_size == GO_ARCHIVE_BYTES and sha(archive) == GO_ARCHIVE_SHA, "Original Go archive changed")
        tools = {}
        with tarfile.open(archive, "r:gz") as bundle:
            for relative in ("go/bin/go", "go/pkg/tool/darwin_arm64/compile", "go/pkg/tool/darwin_arm64/link", "go/pkg/tool/darwin_arm64/asm", "go/pkg/tool/darwin_arm64/cgo"):
                member = bundle.getmember(relative)
                expected = hashlib.sha256(bundle.extractfile(member).read()).hexdigest()
                require(sha(native / "toolchain" / relative) == expected, "Consumed Go tool differs from authenticated archive")
                tools[relative] = {"sha256": expected, "bytes": member.size}
        write(receipts / "toolchain.json", {"archiveSHA256": GO_ARCHIVE_SHA, "tools": tools,
              "actualVersion": subprocess.check_output(["go", "version"], env=environment, text=True, timeout=10).strip()})
        source_files = {
            "device_pairing.go": (original / "internal/netstack/device_pairing.go", INSPECTOR_SHA),
            "go.mod": (original / "go.mod", "82142f9c9378e53732a25b79eefcaa018ad89e7c9492536bf1588312e2166b4e"),
            "go.sum": (original / "go.sum", "3f3e8b58fe7439e05b5e9ae3d6f9f012262733fd952aeae3a3dbb1be2ddae980"),
            "pairing_original_test.go": (Path(__file__).with_name("pairing_original_test.go"), sha(Path(__file__).with_name("pairing_original_test.go"))),
        }
        source_receipt = {name: copy_exact(path, fixture / name, expected) for name, (path, expected) in source_files.items()}
        for name in source_files:
            (fixture / name).chmod(0o444)
        write(receipts / "source-inputs.json", source_receipt)
        helper_path = controller / "Scripts/Runtime/swipterm-source-poc.py"
        loader = importlib.util.spec_from_file_location("inspector_input_helpers", helper_path)
        helper = importlib.util.module_from_spec(loader); loader.loader.exec_module(helper)
        retained = native / "evidence/native-r2"
        inventory_path = retained / "source/go-modules.json"
        committed_inventory = controller / "docs/runtime/linux/source-native-20261208/native/source/go-modules.json"
        require(sha(inventory_path) == sha(committed_inventory), "Prior authenticated module inventory changed")
        modules = json.loads(inventory_path.read_text())
        requirements = helper.module_requirements((fixture / "go.mod").read_text())
        pins = helper.sum_pins((fixture / "go.sum").read_text())
        seeded = []
        for row in modules:
            module, version = row["path"], row["version"]
            if module == "github.com/sagernet/sing-tun":
                version = SING_TUN
                archive, manifest, info = (new_module / ("0." + suffix) for suffix in ("zip", "mod", "info"))
                archive_sha, manifest_sha = SING_TUN_SHA, SING_TUN_MOD_SHA
                expected_h1, expected_mod_h1 = "h1:xIIlfic1gHirce0P8e0/G+k6H5dijMopTF+hf8apN+c=", "h1:4zbFh2PyjeJikVCvcjdOC+wL71Jg6Kw+z5OKrLRdfOk="
            else:
                archive, manifest = retained / row["archive"], retained / row["manifest"]
                info = native / "modules" / (helper.module_cache_path(module, version) + ".info")
                archive_sha, manifest_sha = row["sha256"], row["manifestDigest"]["sha256"]
                expected_h1, expected_mod_h1 = row["goSum"], row["goModSum"]
            require(requirements[module] == version and pins[(module, version)] == expected_h1 and
                    pins[(module, version + "/go.mod")] == expected_mod_h1, "Current source pins differ from authenticated prior source inputs")
            require(json.loads(info.read_text())["Version"] == version, "Cached module version metadata mismatch")
            prefix = work / "modules" / helper.module_cache_path(module, version)
            files = {}
            for suffix, path, expected in (("zip", archive, archive_sha), ("mod", manifest, manifest_sha), ("info", info, sha(info))):
                files[suffix] = copy_exact(path, Path(str(prefix) + "." + suffix), expected)
            seeded.append({"module": module, "version": version, "goSum": expected_h1, "goModSum": expected_mod_h1, "files": files})
        require({row["module"]: row["version"] for row in seeded} == requirements, "Incomplete original module graph")
        write(receipts / "module-inputs.json", {"status": "VERIFIED_BYTE_IDENTITIES", "modules": seeded,
              "h1Proof": "Previously authenticated h1 proofs reused only after exact ZIP/manifest byte equality; fresh Go cache uses original readonly go.sum with proxy disabled.",
              "inventorySHA256": sha(inventory_path), "helperSHA256": sha(helper_path)})
        watchdog = load_watchdog(controller, work)
        binary = work / "inspector.test"
        summary["compile"] = execute("compile", ["/usr/bin/time", "-l", "-o", str(receipts / "compile.time.txt"), "go", "test", "-c", "-o", str(binary), "device_pairing.go", "pairing_original_test.go"], fixture, environment, work, watchdog, 240-(time.monotonic()-start))
        summary["testBinary"] = {"sha256": sha(binary), "bytes": binary.stat().st_size}
        build_info = subprocess.check_output(["go", "version", "-m", str(binary)], env=environment, text=True, timeout=10)
        (receipts / "test-binary-build-info.txt").write_text(build_info)
        summary["execution"] = execute("test", ["go", "tool", "test2json", "-p", "command-line-arguments", "-t", str(binary), "-test.v=test2json", "-test.timeout=20s", "-test.count=1"], fixture, environment, work, watchdog, min(30, 240-(time.monotonic()-start)))
        rows = [json.loads(line) for line in (receipts / "test.stdout.jsonl").read_text().splitlines() if line.strip()]
        runs = [row["Test"] for row in rows if row.get("Action") == "run" and row.get("Test")]
        passed = [row["Test"] for row in rows if row.get("Action") == "pass" and row.get("Test")]
        require(len(runs) == len(set(runs)) and set(runs) == set(passed) and
                {name for name in runs if "/" not in name} == TOP_LEVEL and
                not any(row.get("Action") in ("fail", "skip") for row in rows), "Incomplete, duplicate, failed or skipped inspector cases")
        require(rows[-1].get("Action") == "pass" and "Test" not in rows[-1], "No final actual package pass")
        require(sha(binary) == summary["testBinary"]["sha256"], "Executed test binary changed")
        for name, row in source_receipt.items():
            require(sha(fixture / name) == row["sha256"], "Original inspector, fixtures or module pins changed")
        # Go verifies the newly extracted cache against its retained ZIP hashes;
        # this operation is offline and does not execute the inspector again.
        summary["moduleCacheVerification"] = execute("module-verify", ["go", "mod", "verify"], fixture, environment, work, watchdog, min(30, 240-(time.monotonic()-start)))
        summary.update(status="EXECUTED_PASS", topLevelTests=len(TOP_LEVEL), executedTestEvents=len(runs),
                       subtests=len(runs)-len(TOP_LEVEL), testNames=sorted(runs), testOutputSHA256=sha(receipts / "test.stdout.jsonl"))
    except BaseException as failure:
        summary["error"] = type(failure).__name__ + ": " + str(failure)
    finally:
        summary.update(finishedAt=utc(), elapsedSeconds=time.monotonic()-start, runnerSHA256=sha(Path(__file__)))
        write(receipts / "summary.json", summary)
    print(json.dumps({key: summary.get(key) for key in ("status", "topLevelTests", "subtests", "testBinary", "error", "elapsedSeconds")}))
    return 0 if summary["status"] == "EXECUTED_PASS" else 1


if __name__ == "__main__":
    raise SystemExit(main())
