#!/usr/bin/env python3
"""Bind original SDK preparation to complete, materialized Git inputs.

This verifier never resolves dependencies, prepares runtimes or exports assets.
The original producer owns those operations and the full catalog verification.
"""

from __future__ import annotations

import argparse
import hashlib
import importlib.util
import json
import os
from pathlib import Path
import re
import sys


ROOT = Path(__file__).resolve().parents[2]
_SPEC = importlib.util.spec_from_file_location(
    "hanlin_original_native_artifacts", ROOT / "Scripts/SDK/native_artifacts.py"
)
assert _SPEC and _SPEC.loader
native = importlib.util.module_from_spec(_SPEC)
_SPEC.loader.exec_module(native)

MODE = "sdk_native_locked_inputs"


def verify_dispatch(inputs: dict, expected_head: str) -> None:
    """Keep this explicit producer request separate from affected-product tests."""
    if (inputs.get("target_validation_group") != MODE
            or inputs.get("compare_base_sha") != expected_head):
        raise ValueError("Locked native production requires its explicit group and base=head")
    conflicting = (
        "composer_validation_only", "nativescript_metadata_validation_only",
        "runtime_job_foundation_only", "markdown_renderer_validation_only",
        "code_fence_webkit_validation_only", "diagnostics_capture_validation_only",
        "testflight_upload", "runtime_bundle_only", "runtime_publish_release",
        "phase1_validation_only", "fast_validation_only", "nativescript_poc_only",
        "simulator_e2e_only", "full_validation",
    )
    if any(inputs.get(name) is not False for name in conflicting):
        raise ValueError("Locked native production cannot select another validation or release mode")
    if any(inputs.get(name, "") != "" for name in ("exact_test_selector", "scripting_package_test_filter")):
        raise ValueError("Locked native production cannot select another test route")


def snapshot(root: Path, expected_head: str) -> dict:
    if not re.fullmatch(r"[0-9a-f]{40}", expected_head):
        raise ValueError("Expected the exact 40-character producer commit")
    root = root.resolve(strict=True)
    revision, files = native.pinned_files(root, native.INPUTS, expected_head)
    if set(files) != set(native.INPUTS):
        raise ValueError("The Git commit does not contain every declared native input")

    hashes = {}
    for name in native.INPUTS:
        current = root / name
        if current.is_symlink() or not current.is_file():
            raise ValueError("A declared native input is not materialized: " + name)
        data = current.read_bytes()
        if data != files[name]:
            raise ValueError("Working native input differs from its exact Git blob: " + name)
        hashes[name] = hashlib.sha256(data).hexdigest()
    if native.source_commit(root) != revision:
        raise ValueError("Native producer revision changed during verification")
    return {
        "schemaVersion": 1,
        "sourceCommit": revision,
        "declaredInputCount": len(native.INPUTS),
        "inputSHA256": hashes,
    }


def _read_json(path: Path) -> dict:
    if path.is_symlink() or not path.is_file():
        raise ValueError("Expected an original regular JSON receipt: " + str(path))
    value = json.loads(path.read_text())
    if not isinstance(value, dict):
        raise ValueError("Expected a JSON object: " + str(path))
    return value


def _require_targets(records: object, expected: set[str], label: str) -> None:
    if not isinstance(records, list) or any(not isinstance(row, dict) for row in records):
        raise ValueError("Invalid full native catalog " + label)
    names = [row.get("target") for row in records]
    if any(not isinstance(name, str) for name in names) or len(names) != len(expected) or set(names) != expected:
        raise ValueError("Incomplete or duplicate full native catalog " + label)


def verify(
    root: Path,
    expected_head: str,
    *,
    before: Path | None = None,
    catalog: Path | None = None,
) -> dict:
    current = snapshot(root, expected_head)
    if before is not None:
        previous = _read_json(before)
        if (previous != current or type(previous.get("schemaVersion")) is not int
                or type(previous.get("declaredInputCount")) is not int):
            raise ValueError("Native preparation does not match the original locked input receipt")
    if catalog is not None:
        prepared = _read_json(catalog)
        if prepared.get("sourceCommit") != expected_head:
            raise ValueError("Catalog producer commit differs from the exact locked source")
        if prepared.get("inputSHA256") != current["inputSHA256"]:
            raise ValueError("Catalog inputs differ from the complete current Git inputs")
        if (prepared.get("state") != "prepared" or prepared.get("scope") != "full"
                or prepared.get("missingTargets") != []
                or prepared.get("requiredTargets") != list(native.TARGETS)):
            raise ValueError("A full original prepared native catalog is required")
        _require_targets(prepared.get("artifacts"), set(native.TARGETS), "artifacts")
        _require_targets(prepared.get("supportArtifacts"), set(native.SUPPORT_GROUPS), "support artifacts")
    return current


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--root", type=Path, default=ROOT)
    parser.add_argument("--expected-head", required=True)
    parser.add_argument("--before", type=Path)
    parser.add_argument("--catalog", type=Path)
    parser.add_argument("--check-dispatch", action="store_true")
    parser.add_argument("--output", type=Path, required=True)
    args = parser.parse_args()
    try:
        if args.check_dispatch:
            inputs = json.loads(os.environ["HANLIN_SDK_WORKFLOW_INPUTS"])
            if not isinstance(inputs, dict):
                raise ValueError("Expected the actual workflow inputs object")
            verify_dispatch(inputs, args.expected_head)
        result = verify(args.root, args.expected_head, before=args.before, catalog=args.catalog)
        args.output.parent.mkdir(parents=True, exist_ok=True)
        # A second attempt must not overwrite the first observation.
        with args.output.open("x", encoding="utf-8") as stream:
            json.dump(result, stream, indent=2)
            stream.write("\n")
        print(json.dumps(result, sort_keys=True))
    except (OSError, ValueError, KeyError) as error:
        print("Locked SDK native inputs rejected: " + str(error), file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
