#!/usr/bin/env python3
"""Qualify the original NativeScript npm launcher and declaration compiler.

The installed npm launcher is an ignored build input, independent of the
declaration compiler cache. Inspect both before an original Xcode build.
No engine, framework, runtime JavaScript, project or signing state is modified.
"""
from __future__ import annotations
import argparse
import hashlib
import json
import os
from pathlib import Path
import platform
import subprocess
import sys

SOURCE_INPUTS = (
    "Scripts/NativeScript/package.json",
    "Scripts/NativeScript/package-lock.json",
    "Scripts/NativeScript/dependency-lock.json",
    "Scripts/NativeScript/build-step-metadata-generator-wrapper.py",
    "Scripts/NativeScript/build-metadata-tool.py",
    "Scripts/NativeScript/metadata_public_headers.py",
    ".github/actions/prepare-nativescript-metadata-tool/action.yml",
)
WRAPPER = "Scripts/NativeScript/build-step-metadata-generator-wrapper.py"
BUILDER = "Scripts/NativeScript/build-metadata-tool.py"


def digest(path):
    with Path(path).open("rb") as stream:
        value = hashlib.sha256()
        for block in iter(lambda: stream.read(1024 * 1024), b""):
            value.update(block)
    return value.hexdigest()


def file_fact(root, path, *, executable=False):
    root, path = Path(root).resolve(), Path(path)
    if path.is_symlink() or not path.is_file() or root not in path.resolve().parents:
        raise RuntimeError("Missing or unsafe original NativeScript tooling file: " + str(path))
    if executable and not os.access(path, os.X_OK):
        raise RuntimeError("Original NativeScript tooling is not executable: " + str(path))
    return {"sha256": digest(path), "bytes": path.stat().st_size,
            "mode": oct(path.stat().st_mode & 0o777)}


def tree_facts(root, directory):
    directory = Path(directory)
    if not directory.is_dir() or directory.is_symlink():
        raise RuntimeError("Original metadata resource directory is missing: " + str(directory))
    files = {str(path.relative_to(directory)): file_fact(root, path)
             for path in sorted(directory.rglob("*")) if path.is_file() or path.is_symlink()}
    if not files:
        raise RuntimeError("Original metadata resource directory is empty: " + str(directory))
    return files


def inspect_package(root, *, architecture=None):
    """Reject missing or mismatched npm inputs before considering a tool build."""
    root = Path(root).resolve()
    architecture = architecture or platform.machine()
    if architecture not in {"arm64", "x86_64"}:
        raise RuntimeError("Unsupported original metadata compiler architecture")
    source = {name: file_fact(root, root / name) for name in SOURCE_INPUTS}
    package = json.loads((root / "Scripts/NativeScript/package.json").read_text())
    lock = json.loads((root / "Scripts/NativeScript/package-lock.json").read_text())
    dependency = json.loads((root / "Scripts/NativeScript/dependency-lock.json").read_text())
    locked = lock["packages"]["node_modules/@nativescript/ios"]
    version = package["devDependencies"]["@nativescript/ios"]
    if (locked.get("version") != version
            or dependency["nativeScript"]["iosRuntimeVersion"] != version
            or not str(locked.get("integrity", "")).startswith("sha512-")):
        raise RuntimeError("Original NativeScript npm source/lock identities disagree")
    modules = root / "Scripts/NativeScript/node_modules"
    installed = modules / "@nativescript/ios"
    installed_json = installed / "package.json"
    files = {str(installed_json.relative_to(root)): file_fact(root, installed_json)}
    identity = json.loads(installed_json.read_text())
    hidden_lock = modules / ".package-lock.json"
    files[str(hidden_lock.relative_to(root))] = file_fact(root, hidden_lock)
    installed_pin = json.loads(hidden_lock.read_text())["packages"]["node_modules/@nativescript/ios"]
    if (identity.get("name") != "@nativescript/ios" or identity.get("version") != version
            or any(installed_pin.get(key) != locked.get(key)
                   for key in ("version", "resolved", "integrity"))):
        raise RuntimeError("Installed NativeScript tooling does not match the original npm lock")
    generator = installed / ("framework/internal/metadata-generator-" + architecture) / "bin"
    launcher = generator / "build-step-metadata-generator.py"
    files[str(launcher.relative_to(root))] = file_fact(root, launcher, executable=True)
    original = launcher
    if "HANLIN_METADATA_WRAPPER_V1" in launcher.read_text():
        if launcher.read_bytes() != (root / WRAPPER).read_bytes():
            raise RuntimeError("Installed NativeScript wrapper differs from the original tracked wrapper")
        original = generator / "build-step-metadata-generator-upstream.py"
        files[str(original.relative_to(root))] = file_fact(root, original, executable=True)
    upstream = original.read_text()
    if (upstream.count('generator_call = ["./objc-metadata-generator", "-verbose",') != 1
            or upstream.count("    # clang arguments\n") != 1):
        raise RuntimeError("Pinned original NativeScript metadata launcher contract changed")
    return {"architecture": architecture, "sourceInputs": source, "files": files,
            "locked": locked, "generatorRoot": str(generator)}


def inspect_tooling(root, *, architecture=None, xcode=None):
    """Return deterministic input facts, or reject incomplete original tooling."""
    root = Path(root).resolve()
    package = inspect_package(root, architecture=architecture)
    architecture = package["architecture"]
    source, files = package["sourceInputs"], dict(package["files"])
    generator, locked = Path(package["generatorRoot"]), package["locked"]
    if xcode is None:
        xcode = subprocess.check_output(["xcodebuild", "-version"], text=True,
                                        timeout=30, cwd=root).strip()
    tool_root = root / "build/nativescript-metadata-tool"
    proof_path = tool_root / "provenance.json"
    files[str(proof_path.relative_to(root))] = file_fact(root, proof_path)
    proof = json.loads(proof_path.read_text())
    tool = tool_root / "bin/objc-metadata-generator"
    files[str(tool.relative_to(root))] = file_fact(root, tool, executable=True)
    if (proof.get("patchSourceSHA256") != source[BUILDER]["sha256"]
            or proof.get("generatorSHA256") != files[str(tool.relative_to(root))]["sha256"]
            or proof.get("architecture") != architecture or proof.get("xcode") != xcode):
        raise RuntimeError("Original metadata compiler cache does not match source/architecture/Xcode")
    # The canonical compiler builder copies these exact builtin headers from
    # the pinned npm generator. Do not accept a surviving binary with lost headers.
    upstream_headers = tree_facts(root, generator / "lib/clang")
    built_headers = tree_facts(root, tool_root / "bin/lib/clang")
    if upstream_headers != built_headers:
        raise RuntimeError("Original metadata compiler builtin headers differ from the pinned package")
    tool_files = tree_facts(root, tool_root / "bin")
    return {"schema": 1, "architecture": architecture, "xcode": xcode,
            "verifierSHA256": digest(__file__), "sourceInputs": source,
            "npmPackage": {key: locked[key] for key in ("version", "resolved", "integrity")},
            "files": files, "pinnedBuiltinHeaders": upstream_headers, "compilerFiles": tool_files,
            "boundary": "Build tooling inputs only; no native runtime or XCTest execution."}


def tool_cache_ready(root):
    try:
        inspect_tooling(root)
        return True
    except (OSError, RuntimeError, ValueError, KeyError, subprocess.SubprocessError):
        return False


def require_reuse(root, previous):
    if not isinstance(previous, dict) or previous.get("schema") != 1:
        raise RuntimeError("Preparation lacks original NativeScript tooling evidence; prepare first")
    current = inspect_tooling(root)
    if current != previous:
        raise RuntimeError("Original NativeScript tooling inputs changed after preparation")
    return current


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--root", type=Path, required=True)
    parser.add_argument("--output", type=Path, required=True)
    args = parser.parse_args()
    if sys.platform != "darwin":
        parser.error("Actual macOS/Xcode is required for a tooling readiness receipt")
    facts = inspect_tooling(args.root)
    args.output.parent.mkdir(parents=True, exist_ok=True)
    with args.output.open("x", encoding="utf-8") as stream:
        json.dump(facts, stream, indent=2, sort_keys=True)
        stream.write("\n")
    print(json.dumps({"status": "ORIGINAL_METADATA_TOOLING_READY", "output": str(args.output),
                      "sha256": digest(args.output), "compilerFileCount": len(facts["compilerFiles"]),
                      "architecture": facts["architecture"], "xcode": facts["xcode"],
                      "nativeTestsExecuted": False}))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
