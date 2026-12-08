#!/usr/bin/env python3
"""Receipts for the original upstream producers; never promotes a product dependency."""

import argparse
import hashlib
import json
import os
from pathlib import Path
import platform
import shutil
import stat
import subprocess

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
            copy_file(cache / "e2fsprogs-1.47.4/COPYING", output / "source/e2fsprogs-COPYING")
        else:
            inputs = read_json(output / "verified-inputs.json")
            if inputs.get("execution") != identity() or set(inputs.get("inputs", {})) != set(OUTPUTS["guest"] + OUTPUTS["kernel"]):
                raise EvidenceError("Native producer did not receive all four authenticated stage outputs")
            for name, expected in inputs["inputs"].items():
                if digest(source / name) != expected:
                    raise EvidenceError("Native producer input changed: " + name)
            receipt["goModuleSourceCount"] = retain_modules(source, output)
        for name in OUTPUTS[stage]:
            receipt["outputs"][name] = copy_file(source / name, output / "payload" / name)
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


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("operation", choices=("prepare", "verify-inputs", "record"))
    parser.add_argument("--stage", choices=tuple(OUTPUTS), required=True)
    parser.add_argument("--source", type=Path, required=True)
    parser.add_argument("--output", type=Path, required=True)
    parser.add_argument("--incoming", type=Path)
    parser.add_argument("--outcome", default="not-run")
    args = parser.parse_args()
    source, output = args.source.resolve(), args.output.resolve()
    try:
        if args.operation == "prepare":
            prepare(args.stage, source, output)
        elif args.operation == "verify-inputs":
            if args.stage != "native" or args.incoming is None:
                raise EvidenceError("Input staging requires the native stage and explicit incoming directory")
            verify_inputs(source, args.incoming.resolve(), output)
        else:
            record(args.stage, source, output, args.outcome)
    except (OSError, ValueError, subprocess.SubprocessError) as error:
        parser.exit(1, str(error) + "\n")


if __name__ == "__main__":
    main()
