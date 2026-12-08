#!/usr/bin/env python3
"""Receipts for the original upstream producers; never promotes a product dependency."""

import argparse
import hashlib
import importlib.util
import json
import os
from pathlib import Path
import platform
import re
import shutil
import stat
import subprocess
import zipfile

SOURCE = "05619decd1b7af167232d589cbd9081931d2ad51"
KERNEL = "ace7923618bfcac92416d8a06b207040d9b4451b"
GO = "go1.26.8"
E2FS_NAME = "e2fsprogs-1.47.4.tar.xz"
E2FS_URL = "https://cdn.kernel.org/pub/linux/kernel/people/tytso/e2fsprogs/v1.47.4/" + E2FS_NAME
E2FS_SHA = "fd5bf388cbdbe006a3d3b318d983b2948382440acc85a87f1e7d108653e8db0b"
E2FS_BYTES = 7337236
MAX_FILE = 512 * 1024 * 1024
MAX_JSON = 4 * 1024 * 1024
OUTPUTS = {
    "guest": ("build/initramfs.cpio.gz",),
    "kernel": ("build/vmlinux", "build/asm/host.h", "build/modules.cpio"),
    "native": ("build/LibSwipterm.xcframework.zip", "build/LibSwiptermKernel.xcframework.zip"),
}
PUBLISHED = {
    "build/LibSwipterm.xcframework.zip": "91f4492dbff2e69cf904113f1faf985edcb652dd40eb5be9698a73af2d85757a",
    "build/LibSwiptermKernel.xcframework.zip": "b0006cdbbca9b12d5473579f1f18da75ba8f2befa278281cae2f352b5d0d29c9",
}


class EvidenceError(ValueError):
    pass


def run(argv, cwd=None, timeout=120):
    return subprocess.check_output(argv, cwd=cwd, text=True, timeout=timeout).strip()


def digest(path, maximum=MAX_FILE):
    path = Path(path)
    info = path.lstat()
    if not stat.S_ISREG(info.st_mode) or info.st_size <= 0 or info.st_size > maximum:
        raise EvidenceError("Expected a nonempty bounded regular file: " + str(path))
    value = hashlib.sha256()
    size = 0
    with path.open("rb") as stream:
        while chunk := stream.read(1024 * 1024):
            size += len(chunk)
            if size > maximum or size > info.st_size:
                raise EvidenceError("File grew while hashing: " + str(path))
            value.update(chunk)
    if size != info.st_size:
        raise EvidenceError("File changed while hashing: " + str(path))
    return {"sizeBytes": size, "sha256": value.hexdigest()}


def write_json(path, value):
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(value, indent=2, sort_keys=True) + "\n")


def read_json(path):
    digest(path, MAX_JSON)
    return json.loads(path.read_text())


def safe_file(root, relative):
    root = root.resolve()
    path = root / relative
    if path.resolve() != path.absolute() or not path.resolve().is_relative_to(root):
        raise EvidenceError("Evidence path contains a symlink or escape: " + relative)
    return path


def copy_file(source, target, maximum=MAX_FILE):
    before = digest(source, maximum)
    target.parent.mkdir(parents=True, exist_ok=True)
    shutil.copyfile(source, target)
    if digest(target, maximum) != before:
        raise EvidenceError("Evidence copy did not preserve bytes")
    return before


def identity():
    keys = ("GITHUB_REPOSITORY", "GITHUB_SHA", "GITHUB_RUN_ID", "GITHUB_RUN_ATTEMPT")
    values = {key: os.environ.get(key, "") for key in keys}
    if values["GITHUB_REPOSITORY"] != "davidpovarsky/hanlin-ai":
        raise EvidenceError("Source POC requires the original Hanlin repository")
    if len(values["GITHUB_SHA"]) != 40 or any(c not in "0123456789abcdef" for c in values["GITHUB_SHA"]):
        raise EvidenceError("Missing immutable workflow source")
    if any(not values[key].isdigit() for key in keys[2:]):
        raise EvidenceError("Missing actual run identity")
    return values


def source_archive(source, output):
    archive = output / "source" / ("SwiptermKit-" + SOURCE + ".tar.gz")
    archive.parent.mkdir(parents=True, exist_ok=True)
    subprocess.run(["git", "archive", "--format=tar.gz", "--output=" + str(archive), SOURCE],
                   cwd=source, check=True, timeout=120)
    return digest(archive)


def prepare(stage, source, output):
    output.mkdir(parents=True, exist_ok=True)
    execution = identity()
    actual = run(["git", "rev-parse", "HEAD"], source)
    if actual != SOURCE or run(["git", "status", "--porcelain", "--untracked-files=no"], source):
        raise EvidenceError("Producer source must be the exact clean official binary provenance commit")
    origin = run(["git", "remote", "get-url", "origin"], source)
    if origin.removesuffix(".git") != "https://github.com/swipt-automation/SwiptermKit":
        raise EvidenceError("Unexpected producer origin")
    if run(["go", "env", "GOVERSION"], source) != GO:
        raise EvidenceError("The original producer requires Go 1.26.8 exactly")
    if platform.machine().lower() not in ("arm64", "aarch64"):
        raise EvidenceError("Producer jobs must use native ARM64 runners")
    if platform.system() != ("Darwin" if stage == "native" else "Linux"):
        raise EvidenceError("Wrong platform for the original producer stage")
    receipt = {
        "schemaVersion": 1, "stage": stage, "sourceRevision": SOURCE,
        "execution": execution, "goVersion": GO, "platform": platform.platform(),
        "sourceArchive": source_archive(source, output),
        "goMod": digest(source / "go.mod"), "goSum": digest(source / "go.sum"),
        "distributionAllowed": False, "productAcceptance": False,
        "physicalDeviceAcceptance": False, "rootfsAdmission": "NOT_RUN",
        "byteReproducibility": "NOT_ESTABLISHED",
    }
    for name in ("LICENSE", "VMM/deps/zstd/LICENSE", "VMM/deps/xz/COPYING"):
        copy_file(source / name, output / "source" / "notices" / name)
    if stage == "guest":
        archive = Path(os.environ["XDG_CACHE_HOME"]) / "swipterm-guest" / E2FS_NAME
        archive.parent.mkdir(parents=True, exist_ok=True)
        temporary = archive.with_suffix(".download")
        subprocess.run(["curl", "--fail", "--location", "--proto", "=https", "--tlsv1.2",
                        "--max-time", "120", "--max-filesize", str(E2FS_BYTES),
                        "--output", str(temporary), E2FS_URL], check=True, timeout=130)
        if digest(temporary, E2FS_BYTES) != {"sizeBytes": E2FS_BYTES, "sha256": E2FS_SHA}:
            raise EvidenceError("e2fsprogs archive differs from the independently signature-verified pin")
        temporary.replace(archive)
        receipt["e2fsprogs"] = {
            "url": E2FS_URL, **copy_file(archive, output / "source" / E2FS_NAME),
            "verification": "SHA256 matched independently signature-verified archive pin; CI does not claim a new GPG verification",
            "signerPrimaryFingerprint": "3AB057B7E78D945C8C5591FBD36F769BC11804F0",
        }
    write_json(output / "preflight.json", receipt)
    return receipt


def verify_inputs(source, incoming, output):
    execution = identity()
    verified = {}
    pending = []
    # Exactly four same-run inputs; no missing-path upstream release fallback is allowed.
    for stage in ("guest", "kernel"):
        artifact = incoming / stage
        receipt = read_json(safe_file(artifact, "receipt.json"))
        if (not isinstance(receipt, dict) or receipt.get("stage") != stage or
                receipt.get("sourceRevision") != SOURCE or receipt.get("execution") != execution or
                receipt.get("status") != "BUILT" or receipt.get("distributionAllowed") is not False):
            raise EvidenceError("Input artifact is not the expected same-run original source build: " + stage)
        files = receipt.get("outputs")
        if not isinstance(files, dict) or set(files) != set(OUTPUTS[stage]):
            raise EvidenceError("Input artifact does not contain the exact expected output inventory")
        for name in OUTPUTS[stage]:
            original = safe_file(artifact, "payload/" + name)
            expected = files[name]
            if not isinstance(expected, dict) or digest(original) != expected:
                raise EvidenceError("Input artifact hash or size mismatch: " + name)
            target = source / name
            if target.exists() or target.is_symlink():
                raise EvidenceError("Refusing to replace an existing native input: " + name)
            pending.append((name, original, target))
    for name, original, target in pending:
        verified[name] = copy_file(original, target)
    write_json(output / "verified-inputs.json", {
        "sourceRevision": SOURCE, "execution": execution, "inputs": verified,
        "publishedReleaseFallbackAllowed": False,
    })
    return verified


def retain_modules(source, output):
    path = output / "go-modules.json"
    digest(path, MAX_JSON)
    raw = path.read_text()
    decoder = json.JSONDecoder()
    modules = []
    total = 0
    cache = Path(os.environ["GOMODCACHE"]).resolve()
    while raw.strip():
        record, end = decoder.raw_decode(raw.lstrip())
        raw = raw.lstrip()[end:]
        if not isinstance(record, dict) or record.get("Error") or len(modules) >= 128:
            raise EvidenceError("Incomplete or excessive Go module source inventory")
        archive = Path(record["Zip"])
        if not archive.resolve().is_relative_to(cache):
            raise EvidenceError("Go source archive is outside the isolated module cache")
        observed = digest(archive)
        total += observed["sizeBytes"]
        if total > 1024 * 1024 * 1024:
            raise EvidenceError("Go source archives exceed the bounded evidence budget")
        target = output / "source/go-modules" / (str(len(modules)) + "-" + observed["sha256"] + ".zip")
        copy_file(archive, target)
        modules.append({"path": record["Path"], "version": record["Version"],
                        "goSum": record.get("Sum"), "goModSum": record.get("GoModSum"),
                        "archive": str(target.relative_to(output)), **observed})
    if not modules or run(["git", "diff", "--", "go.mod", "go.sum"], source):
        raise EvidenceError("Original Go dependency pins were changed or source inventory is empty")
    write_json(output / "source/go-modules.json", modules)
    return len(modules)


def record(stage, source, output, outcome):
    receipt = read_json(output / "preflight.json")
    receipt.update({"producerCommand": "go run ./internal/cmd/build_" + ("libswipterm" if stage == "native" else stage),
                    "producerOutcome": outcome, "status": "FAILED", "outputs": {}})
    try:
        if (receipt.get("execution") != identity() or receipt.get("sourceRevision") != SOURCE or
                receipt.get("stage") != stage):
            raise EvidenceError("Preflight source identity drift")
        if outcome != "success":
            raise EvidenceError("Original producer did not succeed: " + outcome)
        # Retain actual outputs even when later source/notice admission fails.
        # A FAILED receipt remains ineligible for verify_inputs regardless of payloads.
        for name in OUTPUTS[stage]:
            receipt["outputs"][name] = copy_file(source / name, output / "payload" / name)
        if stage == "kernel":
            cache = Path(os.environ["XDG_CACHE_HOME"]) / "swipterm-kernel"
            if run(["git", "rev-parse", KERNEL], cache / "linux.git") != KERNEL:
                raise EvidenceError("Kernel source commit mismatch")
            archive = output / "source" / ("swipterm-kernel-" + KERNEL + ".tar.gz")
            subprocess.run(["git", "archive", "--format=tar.gz", "--output=" + str(archive), KERNEL],
                           cwd=cache / "linux.git", check=True, timeout=180)
            receipt["kernelSource"] = {"revision": KERNEL, **digest(archive)}
            for name in ("COPYING", "LICENSES/preferred/GPL-2.0", "LICENSES/exceptions/Linux-syscall-note"):
                copy_file(cache / ("linux-" + KERNEL) / name, output / "source/kernel-notices" / name)
        elif stage == "guest":
            cache = Path(os.environ["XDG_CACHE_HOME"]) / "swipterm-guest"
            if digest(cache / E2FS_NAME, E2FS_BYTES)["sha256"] != E2FS_SHA:
                raise EvidenceError("e2fsprogs source changed during build")
            # The authenticated 1.47.4 tarball has NOTICE and lib/uuid/COPYING,
            # not a top-level COPYING file. Preserve both original notice files.
            receipt["e2fsprogsNotices"] = {
                name: copy_file(cache / "e2fsprogs-1.47.4" / name,
                                output / "source/e2fsprogs-notices" / name)
                for name in ("NOTICE", "lib/uuid/COPYING")
            }
        else:
            inputs = read_json(output / "verified-inputs.json")
            if inputs.get("execution") != identity() or set(inputs.get("inputs", {})) != set(OUTPUTS["guest"] + OUTPUTS["kernel"]):
                raise EvidenceError("Native producer did not receive all four authenticated stage outputs")
            for name, expected in inputs["inputs"].items():
                if digest(source / name) != expected:
                    raise EvidenceError("Native producer input changed: " + name)
            receipt["goModuleSourceCount"] = retain_modules(source, output)
        if stage == "native":
            receipt["publishedArchiveEquality"] = {
                name: {"publishedSHA256": expected, "identical": receipt["outputs"][name]["sha256"] == expected}
                for name, expected in PUBLISHED.items()
            }
        receipt["status"] = "BUILT"
        receipt["limitation"] = "Source producer execution only. A hash match is not license, guest, physical-device, or consumer acceptance. Rootfs admission remains NOT_RUN."
    except (OSError, KeyError, ValueError, subprocess.SubprocessError) as error:
        receipt["error"] = str(error)
    write_json(output / "receipt.json", receipt)
    if receipt["status"] != "BUILT":
        raise EvidenceError(receipt.get("error", "Source producer evidence is incomplete"))
    return receipt


def local_consumer_manifest(template, source):
    replacement = '.package(name: "SwiptermKit", path: ' + json.dumps(str(source), ensure_ascii=False) + ')'
    pattern = r'\.package\(\s*url:\s*"https://github\.com/swipt-automation/SwiptermKit\.git",\s*revision:\s*"[a-f0-9]{40}"\s*\)'
    manifest, count = re.subn(pattern, lambda _: replacement, template)
    if count != 1 or 'url:' in manifest or '.package(name: "SwiptermKit", path:' not in manifest:
        raise EvidenceError("Canonical consumer manifest no longer has one auditable upstream dependency")
    return manifest


def rebuilt_frameworks(source, receipt):
    if (receipt.get("stage") != "native" or receipt.get("status") != "BUILT" or
            receipt.get("sourceRevision") != SOURCE or receipt.get("execution") != identity()):
        raise EvidenceError("Functional execution requires this run's successful original source producer")
    if set(receipt.get("outputs", {})) != set(OUTPUTS["native"]):
        raise EvidenceError("Native archive inventory is incomplete")
    result = {}
    for name in ("LibSwipterm", "LibSwiptermKernel"):
        archive_path = "build/" + name + ".xcframework.zip"
        if digest(source / archive_path) != receipt["outputs"][archive_path]:
            raise EvidenceError("Native archive changed before functional execution")
        with zipfile.ZipFile(source / archive_path) as archive:
            for slice_name in ("macos-arm64", "ios-arm64", "ios-arm64-simulator"):
                version = "Versions/A/" if slice_name == "macos-arm64" else ""
                member = name + ".xcframework/" + slice_name + "/" + name + ".framework/" + version + name
                info = archive.getinfo(member)
                if info.file_size <= 0 or info.file_size > MAX_FILE:
                    raise EvidenceError("Unbounded rebuilt framework member")
                value, total = hashlib.sha256(), 0
                with archive.open(info) as stream:
                    while chunk := stream.read(1024 * 1024):
                        total += len(chunk)
                        if total > info.file_size:
                            raise EvidenceError("Rebuilt framework member exceeds its recorded size")
                        value.update(chunk)
                expected = {"sizeBytes": info.file_size, "sha256": value.hexdigest()}
                actual = digest(safe_file(source, "Frameworks/" + member))
                if total != info.file_size or actual != expected:
                    raise EvidenceError("Local framework does not match the newly produced archive: " + member)
                public_binary = source / "Frameworks" / (name + ".xcframework") / slice_name / (name + ".framework") / name
                if public_binary.resolve() != (source / "Frameworks" / member).resolve():
                    raise EvidenceError("Framework linker path does not select the verified binary")
                result[member] = actual
    return result


def validate_functional_checks(rows):
    required = {"jitless", "rootfs", "native_boot", "concurrent_process_barrier", "process_pty_exit",
                "file_roundtrip", "host_mount_boundary", "guest_loopback", "cancel_process",
                "suspend_resume", "shutdown", "poc"}
    if not isinstance(rows, list) or not rows or len(rows) > 100:
        raise EvidenceError("Functional execution produced no complete bounded phase-all checks")
    checks = {}
    for row in rows:
        if not isinstance(row, dict) or not isinstance(row.get("check"), str):
            raise EvidenceError("Malformed functional check")
        name = row["check"]
        if name in checks or row.get("status") != "passed":
            raise EvidenceError("Duplicate or failed functional check: " + name)
        checks[name] = row
    if not required.issubset(checks) or rows[-1]["check"] != "poc":
        raise EvidenceError("Canonical phase-all execution did not finish every required check")
    if checks["jitless"].get("enabled") is not False or checks["jitless"].get("prepared") is not False:
        raise EvidenceError("Rebuilt runtime did not confirm JIT disabled and unprepared")
    if checks["native_boot"].get("kernel_mode") != "native" or checks["native_boot"].get("device_kind") != "macOS_host_not_iOS":
        raise EvidenceError("Functional execution is not the required native macOS POC")
    if checks["concurrent_process_barrier"].get("count") != 8 or checks["concurrent_process_barrier"].get("all_ready_before_release") is not True:
        raise EvidenceError("All eight guest processes did not meet the readiness barrier")
    return checks


def load_canonical_runner(canonical):
    spec = importlib.util.spec_from_file_location("hanlin_canonical_poc", canonical / "run_poc.py")
    runner = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(runner)
    return runner


def functional_smoke(source, output, canonical, workspace):
    retained = output / "functional"
    retained.mkdir(parents=True, exist_ok=True)
    summary = {"schemaVersion": 1, "status": "FAILED", "sourceRevision": SOURCE,
               "execution": identity(), "phase": "all", "requestedJitEnabled": False,
               "distributionAllowed": False, "productAcceptance": False,
               "physicalDeviceAcceptance": False, "performanceAcceptance": False,
               "scope": "source-built macOS host native-kernel POC; no iOS or consumer acceptance"}
    try:
        if platform.system() != "Darwin" or platform.machine() != "arm64":
            raise EvidenceError("Functional execution requires the hosted Apple Silicon source producer")
        producer = read_json(output / "receipt.json")
        summary["sourceBuildStatus"] = producer.get("status")
        summary["linkedFrameworks"] = rebuilt_frameworks(source, producer)
        original_manifest = run(["git", "show", SOURCE + ":Package.swift"], source)
        if (source / "Package.swift").read_text().strip() != original_manifest:
            raise EvidenceError("Original local binary-target manifest changed")
        if 'url:' in original_manifest or any('path: "Frameworks/' + name + '.xcframework"' not in original_manifest for name in ("LibSwipterm", "LibSwiptermKernel")):
            raise EvidenceError("Source package may download a published binary instead of using rebuilt frameworks")
        summary["originalProducerManifest"] = digest(source / "Package.swift")
        if workspace.exists() or workspace.is_symlink():
            raise EvidenceError("Functional workspace must be new; prior evidence is never overwritten")
        workspace = workspace.resolve()
        workspace.mkdir(mode=0o700)
        (workspace / "receipts").mkdir()
        main_relative = Path("Sources/HanlinLinuxUpstreamPOC/main.swift")
        main = canonical / main_relative
        summary["canonicalHarness"] = digest(main, 256 * 1024)
        summary["canonicalRunner"] = digest(canonical / "run_poc.py", 256 * 1024)
        template = (canonical / "Package.swift").read_text()
        (workspace / "Package.swift").write_text(local_consumer_manifest(template, source))
        summary["consumerManifest"] = digest(workspace / "Package.swift")
        copy_file(main, workspace / main_relative, 256 * 1024)
        copy_file(workspace / "Package.swift", retained / "Package.swift")
        copy_file(main, retained / main_relative, 256 * 1024)
        runner = load_canonical_runner(canonical)
        rootfs = workspace / runner.ROOTFS_NAME
        subprocess.run(["curl", "--fail", "--location", "--proto", "=https", "--tlsv1.2",
                        "--max-time", "60", "--max-filesize", str(runner.ROOTFS_BYTES),
                        "--output", str(rootfs), runner.ROOTFS_URL], check=True, timeout=70)
        actual = digest(rootfs, runner.ROOTFS_BYTES)
        expected = {"sha256": runner.ROOTFS_SHA256, "sizeBytes": runner.ROOTFS_BYTES}
        write_json(workspace / "receipts/rootfs.json", {"url": runner.ROOTFS_URL, "expected": expected,
                   "actual": actual, "matches": actual == expected,
                   "signatureCheckOnThisRun": "not_run; independently audited detached-signature receipt is in canonical source evidence"})
        if actual != expected:
            raise EvidenceError("Functional rootfs is not the independently verified canonical Alpine fixture")
        copy_file(rootfs, retained / runner.ROOTFS_NAME, runner.ROOTFS_BYTES)
        fixture = workspace / "host-fixture"
        fixture.mkdir()
        (fixture / "allowed.txt").write_text("HANLIN_ALLOWED_FIXTURE\n")
        (workspace / "outside-fixture.txt").write_text("HANLIN_OUTSIDE_FIXTURE\n")
        (fixture / "escape-link").symlink_to(workspace / "outside-fixture.txt")
        fixture_receipt = {
            "allowed": copy_file(fixture / "allowed.txt", retained / "fixtures/allowed.txt"),
            "outside": copy_file(workspace / "outside-fixture.txt", retained / "fixtures/outside-fixture.txt"),
            "escapeLinkTarget": str(workspace / "outside-fixture.txt"),
            "scope": "only this new private functional workspace",
        }
        write_json(workspace / "receipts/fixtures.json", fixture_receipt)
        environment = dict(os.environ)
        environment.update(CLANG_MODULE_CACHE_PATH=str(workspace / "clang-module-cache"),
                           SWIFTPM_MODULECACHE_OVERRIDE=str(workspace / "swift-module-cache"))
        build = ["xcrun", "swift", "build", "--package-path", str(workspace),
                 "--scratch-path", str(workspace / "build"), "--cache-path", str(workspace / "spm-cache"),
                 "--config-path", str(workspace / "spm-config"), "--security-path", str(workspace / "spm-security"),
                 "-c", "release", "-j", "4"]
        summary["swiftBuild"] = runner.invoke(build, workspace, environment, 180, "swift-build")
        discovery = subprocess.run(build + ["--show-bin-path"], cwd=workspace, env=environment,
                                   capture_output=True, text=True, timeout=30, check=True)
        binary = Path(discovery.stdout.strip().splitlines()[-1]) / "HanlinLinuxUpstreamPOC"
        if not binary.resolve().is_relative_to(workspace):
            raise EvidenceError("SwiftPM reported a binary outside the isolated functional workspace")
        summary["linkedBinary"] = digest(binary)
        time_log = workspace / "receipts/runtime-time.log"
        command = ["/usr/bin/time", "-l", "-o", str(time_log), str(binary), str(rootfs),
                   str(workspace / "guest-root"), str(fixture), "all"]
        summary["runtime"] = runner.invoke(command, workspace, environment, 60, "runtime")
        summary["runtimeTimeLog"] = digest(time_log, MAX_JSON)
        log = workspace / "receipts/runtime.stdout.log"
        digest(log, MAX_JSON)
        rows = [json.loads(line) for line in log.read_text().splitlines() if line.strip()]
        checks = validate_functional_checks(rows)
        summary.update(status="PASS", observedJitEnabled=False, checks=rows,
                       canonicalG0=checks["poc"].get("g0"), canonicalG1=checks["poc"].get("g1"),
                       limitation="The canonical generic G1 wording is retained raw. Source build and functional execution are separate receipts; licensing, physical-device and both-consumer acceptance remain incomplete.")
    except (OSError, ValueError, RuntimeError, KeyError, IndexError, subprocess.SubprocessError, zipfile.BadZipFile) as error:
        summary["error"] = str(error)
    finally:
        if (workspace / "receipts").is_dir():
            for path in sorted((workspace / "receipts").iterdir()):
                if path.is_file() and not path.is_symlink():
                    # Empty stderr is valid raw evidence, unlike an empty acceptance receipt.
                    if path.stat().st_size > MAX_JSON:
                        summary.update(status="FAILED", error="Functional raw log exceeds the bounded retention budget")
                        continue
                    shutil.copyfile(path, retained / path.name)
        write_json(retained / "summary.json", summary)
    if summary["status"] != "PASS":
        raise EvidenceError(summary.get("error", "Rebuilt runtime functional checks did not pass"))
    return summary


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("operation", choices=("prepare", "verify-inputs", "record", "smoke"))
    parser.add_argument("--stage", choices=tuple(OUTPUTS), required=True)
    parser.add_argument("--source", type=Path, required=True)
    parser.add_argument("--output", type=Path, required=True)
    parser.add_argument("--incoming", type=Path)
    parser.add_argument("--outcome", default="not-run")
    parser.add_argument("--canonical", type=Path, default=Path(__file__).resolve().parent / "linux-poc")
    parser.add_argument("--workspace", type=Path)
    args = parser.parse_args()
    source, output = args.source.resolve(), args.output.resolve()
    try:
        if args.operation == "prepare":
            prepare(args.stage, source, output)
        elif args.operation == "verify-inputs":
            if args.stage != "native" or args.incoming is None:
                raise EvidenceError("Input staging requires the native stage and explicit incoming directory")
            verify_inputs(source, args.incoming.resolve(), output)
        elif args.operation == "smoke":
            if args.stage != "native" or args.workspace is None:
                raise EvidenceError("Functional source smoke requires the native stage and a new explicit workspace")
            functional_smoke(source, output, args.canonical.resolve(), args.workspace.absolute())
        else:
            record(args.stage, source, output, args.outcome)
    except (OSError, ValueError, subprocess.SubprocessError) as error:
        parser.exit(1, str(error) + "\n")


if __name__ == "__main__":
    main()
