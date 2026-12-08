#!/usr/bin/env python3
"""One bounded original govulncheck source-mode continuation of the existing security review."""

import argparse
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
import time

SOURCE = "3e36254af48c34214e739f5b5a0c09ae220a49ca"
PACKAGE = "12384d711b95fce50da5ec43acba78e3be45c0b6"
RUNNER_SHA = "39790a6a239e8c50421ba34ab8c62176b1264e33159974c55b44f3e78b585906"
SCANNER_SHA = "b121fa7427827d022ae17df1968891a3afb165096fab99992c979ecea2a5cc15"


def utc():
    return datetime.now(timezone.utc).isoformat()


def sha(path):
    path = Path(path)
    assert path.is_file() and not path.is_symlink(), str(path)
    h = hashlib.sha256()
    with path.open("rb") as stream:
        for data in iter(lambda: stream.read(1024 * 1024), b""):
            h.update(data)
    return h.hexdigest()


def write(path, value):
    path.write_text(json.dumps(value, indent=2, sort_keys=True) + "\n")


def capture(argv, cwd=None, env=None, timeout=15):
    result = subprocess.run(argv, cwd=cwd, env=env, capture_output=True, text=True, timeout=timeout)
    assert result.returncode == 0, (argv, result.returncode, result.stderr)
    return {"argv": argv, "stdout": result.stdout, "stderr": result.stderr, "exitCode": result.returncode}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--spec", required=True, type=Path)
    args = parser.parse_args()
    spec = json.loads(args.spec.read_text())
    controller = Path(spec["controller"])
    work = Path(spec["workspace"])
    inspector = Path(spec["reusedInspectorWorkspace"])
    source = work / "source"
    assert not source.exists() and not (work / "receipts").exists()
    assert work.parent == Path("/Users/m1/builds") and work.name == "hanlin-linux-source-reachability-0804-ff770f81"
    assert capture(["git", "rev-parse", "HEAD"], cwd=controller)["stdout"].strip() == spec["controllerRevision"]
    assert capture(["git", "diff", "--name-only", "HEAD", "--", "Scripts/Runtime", "docs/runtime/linux/security-source-0804-20261208"], cwd=controller)["stdout"] == ""
    existing_runner = controller / "Scripts/Runtime/linux-poc/inspector/run_inspector.py"
    assert sha(existing_runner) == RUNNER_SHA
    scanner = Path(spec["scanner"])
    assert sha(scanner) == SCANNER_SHA
    loader = importlib.util.spec_from_file_location("frozen_resource_runner", existing_runner)
    runner = importlib.util.module_from_spec(loader)
    loader.loader.exec_module(runner)
    receipts = work / "receipts"
    receipts.mkdir()
    for name in ("tmp", "cache"):
        (work / name).mkdir()
    shutil.copyfile(args.spec, receipts / "spec.json")
    summary = {"schema": 1, "status": "FAILED", "startedAt": utc(),
               "sourceRevision": SOURCE, "packageRevision": PACKAGE,
               "controllerRevision": spec["controllerRevision"], "scannerSHA256": SCANNER_SHA,
               "launcherSHA256": sha(__file__), "sourceScanInvocations": 0,
               "runtimeExecutions": 0, "nativeVMMBuilds": 0, "automaticRetries": 0,
               "sourceCallGraphScope": "Conservative Go library roots, exported functions/methods and init",
               "swiftCVMMLinuxCoverage": False, "exploitabilityVerified": False,
               "securityClearance": False, "productAcceptance": False, "distributionAllowed": False}
    started = time.monotonic()
    environment = json.loads((inspector / "receipts/environment.json").read_text())["allowlistedChildEnvironment"]
    environment.update(TMPDIR=str(work / "tmp"), XDG_CACHE_HOME=str(work / "cache"),
                       CGO_ENABLED="1", GOOS="darwin", GOARCH="arm64", DARWIN_SDK="macosx",
                       GOVULNDB="https://vuln.go.dev")
    assert environment["GOMAXPROCS"] == "1" and environment["GOFLAGS"] == "-mod=readonly -p=1"
    assert environment["GOPROXY"] == "off" and environment["GOTOOLCHAIN"] == "local"
    assert environment["HOME"] == os.environ["HOME"]
    assert not any(name.startswith("GH_") or name.startswith("GITHUB_") or "TOKEN" in name for name in environment)
    signal.signal(signal.SIGTERM, lambda signum, frame: (_ for _ in ()).throw(KeyboardInterrupt("Source analysis terminated")))
    try:
        raw = [capture(["/usr/bin/memory_pressure", "-Q"]), capture(["/usr/sbin/sysctl", "vm.swapusage"]),
               capture(["/usr/bin/vm_stat"]), capture(["/bin/df", "-k", "/System/Volumes/Data"])]
        free_percent = int(re.search(r"System-wide memory free percentage: (\d+)%", raw[0]["stdout"]).group(1))
        free_disk = shutil.disk_usage(work).free
        assert free_percent >= 30 and free_disk >= 10 * 1024**3
        write(receipts / "preflight.json", {"observedAt": utc(), "memoryFreePercent": free_percent,
              "freeDiskBytes": free_disk, "raw": raw, "compilerCountIsNotAdmissionGate": True,
              "resourcePlan": spec["resourcePlan"]})
        native = Path(spec["originalNativeWorkspace"])
        prior_tools = json.loads((inspector / "receipts/toolchain.json").read_text())
        for relative, item in prior_tools["tools"].items():
            assert sha(native / "toolchain" / relative) == item["sha256"]
        write(receipts / "toolchain-binding.json", {"priorToolchainReceiptSHA256": sha(inspector / "receipts/toolchain.json"),
              "tools": prior_tools["tools"], "goVersion": capture(["go", "version"], env=environment),
              "goArchiveSHA256": prior_tools["archiveSHA256"], "scannerSHA256": sha(scanner)})
        clang = capture(["xcrun", "--sdk", "macosx", "--find", "clang"], env=environment)["stdout"].strip()
        sdk = capture(["xcrun", "--sdk", "macosx", "--show-sdk-path"], env=environment)["stdout"].strip()
        cflags = "-isysroot " + sdk + " -fembed-bitcode -mmacosx-version-min=14.0 -arch arm64"
        environment.update(CC=clang, CXX=clang + "++", CGO_CFLAGS=cflags, CGO_CXXFLAGS=cflags, CGO_LDFLAGS=cflags)
        write(receipts / "environment.json", {"allowedChildEnvironment": environment,
              "credentialVariablesPassed": [], "homeUnchanged": True, "nativeBuildConfiguration": "Original gomobile macos/arm64 platform flags; local installed Apple SDK identity retained separately",
              "gomobileEnvSourceSHA256": "ab67b7034f5a63036a653e9e07a2132a49a54c216b434a54853c62dcfefd14f7",
              "vulnerabilityDatabaseNetworkAllowed": "Only existing official govulncheck query to https://vuln.go.dev; module fetching remains offline",
              "goVersionEnvironmentOverridePresent": "GOVERSION" in environment,
              "sdk": capture(["xcrun", "--sdk", "macosx", "--show-sdk-version"], env=environment),
              "xcode": capture(["xcodebuild", "-version"], env=environment),
              "clang": capture([clang, "--version"], env=environment)})
        checkout = capture(["git", "-c", "core.hooksPath=/dev/null", "-C", spec["originalSourceRepository"],
                            "worktree", "add", "--detach", str(source), SOURCE], env=environment, timeout=30)
        assert capture(["git", "rev-parse", "HEAD"], cwd=source, env=environment)["stdout"].strip() == SOURCE
        assert capture(["git", "status", "--porcelain=v1", "--untracked-files=all"], cwd=source, env=environment)["stdout"] == ""
        tracked = capture(["git", "ls-files", "-z"], cwd=source, env=environment)["stdout"].split("\0")
        input_hashes = {name: sha(source / name) for name in tracked if name and (source / name).is_file()}
        assert input_hashes["go.mod"] == "82142f9c9378e53732a25b79eefcaa018ad89e7c9492536bf1588312e2166b4e"
        assert input_hashes["go.sum"] == "3f3e8b58fe7439e05b5e9ae3d6f9f012262733fd952aeae3a3dbb1be2ddae980"
        write(receipts / "source-inputs.json", {"sourceRevision": SOURCE, "checkout": checkout,
              "files": input_hashes, "standaloneMacOSVMMArchiveExists": (source / "build/macosx/libvmm.a").exists(),
              "missingNativeArchiveIsNotAssumedLoaderFailure": True})
        watchdog = runner.load_watchdog(controller, work)
        watchdog.update(RSS_CAP=3*1024**3, OWN_STORAGE_CAP=2*1024**3, FREE_DISK_FLOOR=6*1024**3)
        base_observe = watchdog["observe"]
        cache_roots = [Path(environment["GOCACHE"]), Path(environment["GOMODCACHE"])]

        def observe_with_reused_caches(process, command_started, identities):
            row = base_observe(process, command_started, identities)
            try:
                disk = capture(["/usr/bin/du", "-sk", *map(str, cache_roots)], timeout=10)
                sizes = {line.split("\t", 1)[1]: int(line.split("\t", 1)[0])*1024
                         for line in disk["stdout"].splitlines()}
                row["reusedCacheAllocatedBytes"] = sizes
                row["combinedOwnedAllocatedBytes"] = row["ownAllocatedStorageBytes"] + sum(sizes.values())
                if row["combinedOwnedAllocatedBytes"] > 2*1024**3:
                    row["abortReason"] = "Combined owned source and reused caches exceed 2 GiB envelope"
            except Exception as error:
                row["resourceObservationUnavailable"] = str(error)
            return row

        watchdog["observe"] = observe_with_reused_caches
        argv = ["/usr/bin/time", "-l", "-o", str(receipts / "govulncheck-source.time.txt"), str(scanner),
                "-mode=source", "-format=json", "-scan=symbol", "-tags=macos", "./libswipterm"]
        summary["sourceScanInvocations"] = 1
        try:
            summary["command"] = runner.execute("govulncheck-source", argv, source, environment, work, watchdog,
                                                360 - (time.monotonic() - started))
            summary["status"] = "SOURCE_COMMAND_COMPLETED_NOT_SECURITY_CLEARANCE"
        finally:
            after = capture(["git", "status", "--porcelain=v1", "--untracked-files=all"], cwd=source, env=environment)
            summary["originalSourceUnchanged"] = after["stdout"] == "" and all(sha(source / name) == value for name, value in input_hashes.items())
            assert summary["originalSourceUnchanged"]
    except BaseException as error:
        summary["error"] = type(error).__name__ + ": " + str(error)
    finally:
        summary.update(finishedAt=utc(), elapsedSeconds=time.monotonic()-started)
        write(receipts / "summary.json", summary)
    print(json.dumps({key: summary.get(key) for key in ("status", "sourceScanInvocations", "elapsedSeconds", "error", "originalSourceUnchanged")}))
    return 0 if summary["status"] == "SOURCE_COMMAND_COMPLETED_NOT_SECURITY_CLEARANCE" else 1


if __name__ == "__main__":
    raise SystemExit(main())
