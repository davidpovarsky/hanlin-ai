"""Compare original manifest evidence only; no filesystem, process or network I/O.

Root supplies complete before/after output bytes and canonical identity rows from
its original bounded observer. This module neither generates nor repairs files.
A successful comparison does not establish original generator/--check execution,
physical ownership, process closure, native compilation, or runtime acceptance.
"""
import hashlib
import json
import re

ALLOWLIST_GIT = "b63af08dd3712d9180ecd67d4f731fafd58e73ea"
ALLOWLIST_SHA256 = "3c1822fc5b1261b0bc07a9ba3e6cfbaf0985a088d6f1f6e573429e209d43decd"
ALLOWLIST_BYTES = 26319
ROW_FIELDS = {"path", "mode", "git", "bytes", "sha256"}
HEX40 = re.compile(r"[0-9a-f]{40}\Z")
HEX64 = re.compile(r"[0-9a-f]{64}\Z")


def need(condition, reason):
    if not condition:
        raise ValueError(reason)


def identity(data):
    need(type(data) is bytes, "Complete raw bytes are required")
    return {
        "git": hashlib.sha1(b"blob " + str(len(data)).encode("ascii") + b"\0" + data).hexdigest(),
        "bytes": len(data),
        "sha256": hashlib.sha256(data).hexdigest(),
    }


def require_identity(data, expected, role):
    observed = identity(data)
    need(all(observed[key] == expected[key] for key in observed), role + ": byte identity mismatch")
    return observed


def unique_pairs(pairs):
    result = {}
    for key, value in pairs:
        need(key not in result, "Duplicate JSON key")
        result[key] = value
    return result


def reject_constant(value):
    raise ValueError("Non-finite JSON constant: " + value)


def parse_json(data):
    need(type(data) is bytes, "JSON must be complete raw bytes")
    return json.loads(data.decode("utf-8"), object_pairs_hook=unique_pairs,
                      parse_constant=reject_constant)


def canonical(value):
    return json.dumps(value, sort_keys=True, ensure_ascii=False,
                      separators=(",", ":"), allow_nan=False)


def observed_rows(rows, role):
    need(type(rows) is list and len(rows) == 836, role + ": expected all 836 file observations")
    result = {}
    for row in rows:
        need(type(row) is dict and set(row) == ROW_FIELDS, role + ": wrong canonical row fields")
        path = row["path"]
        need(type(path) is str and path and not path.startswith("/") and
             "\\" not in path and all(part not in ("", ".", "..") for part in path.split("/")),
             role + ": invalid relative path")
        need(path not in result, role + ": duplicate path")
        need(row["mode"] == "100644", role + ": unexpected Git file mode")
        need(type(row["bytes"]) is int and row["bytes"] >= 0, role + ": invalid byte count")
        need(type(row["git"]) is str and HEX40.fullmatch(row["git"]) is not None,
             role + ": invalid Git identity")
        need(type(row["sha256"]) is str and HEX64.fullmatch(row["sha256"]) is not None,
             role + ": invalid SHA256 identity")
        result[path] = row
    return result


def verify_manifest_evidence(allowlist_bytes, input_map_bytes,
                             old_package_bytes, old_receipt_bytes,
                             new_package_bytes, new_receipt_bytes,
                             before_rows, after_rows):
    """Return a finite evidence comparison, or raise without writing anything."""
    require_identity(allowlist_bytes, {
        "git": ALLOWLIST_GIT, "bytes": ALLOWLIST_BYTES, "sha256": ALLOWLIST_SHA256,
    }, "Allowlist")
    spec = parse_json(allowlist_bytes)
    need(spec["schema"] == "MANIFEST_ACCEPTANCE_EXACT_BYTE_ALLOWLIST_V1", "Wrong allowlist")
    require_identity(input_map_bytes, spec["inputMap"], "Original input map")
    inputs = parse_json(input_map_bytes)
    need(type(inputs) is list and len(inputs) == 834, "Wrong original input count")
    expected_inputs = {row["path"]: row for row in inputs}
    need(len(expected_inputs) == 834, "Duplicate original input path")
    need(all(set(row) == {"path", "mode", "git", "bytes"} for row in inputs),
         "Wrong original input row fields")
    preimages = {row["path"]: row for row in spec["outputPreimages"]}
    need(set(preimages) == {"Package.swift", "docs/agent-sdk/unified-package-manifest.json"},
         "Wrong output preimages")
    old_package = require_identity(old_package_bytes, preimages["Package.swift"], "Old Package")
    old_receipt = require_identity(old_receipt_bytes,
        preimages["docs/agent-sdk/unified-package-manifest.json"], "Old provenance")

    need(type(new_package_bytes) is bytes and
         len(new_package_bytes) == len(old_package_bytes) + spec["package"]["expectedDeltaBytes"],
         "Unexpected generated Package byte count")
    need(type(new_receipt_bytes) is bytes and 0 < len(new_receipt_bytes) <= 65536,
         "Generated provenance exceeds the evidence bound")
    groups = spec["package"]["groups"]
    need(len(groups) == 7, "Wrong allowed group count")
    inverse = new_package_bytes
    inverse_rows = []
    for group in reversed(groups):
        before = group["before"].encode("utf-8")
        after = group["after"].encode("utf-8")
        need(len(before) == group["beforeBytes"] and len(after) == group["afterBytes"],
             group["role"] + ": literal byte count mismatch")
        need(hashlib.sha256(before).hexdigest() == group["beforeSHA256"] and
             hashlib.sha256(after).hexdigest() == group["afterSHA256"],
             group["role"] + ": literal hash mismatch")
        need(old_package_bytes.count(before) == 1 and inverse.count(after) == 1,
             group["role"] + ": missing or ambiguous exact group")
        inverse = inverse.replace(after, before, 1)
        inverse_rows.append(group["role"])
    need(inverse == old_package_bytes, "Package changes exceed the seven original groups")

    prior = parse_json(old_receipt_bytes)
    actual = parse_json(new_receipt_bytes)
    need(type(prior) is dict and type(actual) is dict, "Provenance must be an object")
    expected = dict(prior)
    expected["products"] = spec["receipt"]["expectedProducts"]
    expected["targets"] = spec["receipt"]["expectedTargets"]
    expected["inputs"] = spec["receipt"]["expectedInputs"]
    need(canonical(actual) == canonical(expected), "Unexpected generated provenance fields or values")
    changed = sorted(key for key in set(prior) | set(actual)
                     if key not in prior or key not in actual or
                     canonical(prior[key]) != canonical(actual[key]))
    need(changed == sorted(spec["receipt"]["expectedChangedTopLevelKeys"]),
         "Unexpected provenance change set")
    need(len(actual["products"]) == 60 and actual["targets"] == 132 and
         len(actual["inputs"]) == 27, "Unexpected product, target or provenance input count")

    observed_before = observed_rows(before_rows, "Before")
    observed_after = observed_rows(after_rows, "After")
    all_paths = set(expected_inputs) | set(preimages)
    need(len(all_paths) == 836 and set(observed_before) == all_paths and
         set(observed_after) == all_paths, "Observed file set differs from original source/output closure")
    for path, expected_row in expected_inputs.items():
        first, last = observed_before[path], observed_after[path]
        for key in ("mode", "git", "bytes"):
            need(first[key] == expected_row[key] and last[key] == expected_row[key],
                 "Original input identity changed: " + path)
        need(first["sha256"] == last["sha256"], "Original input SHA256 changed: " + path)
    for path, digest in actual["inputs"].items():
        need(path in expected_inputs and observed_before[path]["sha256"] == digest and
             observed_after[path]["sha256"] == digest, "Provenance input does not join observed bytes: " + path)

    new_package, new_receipt = identity(new_package_bytes), identity(new_receipt_bytes)
    output_pairs = {
        "Package.swift": (old_package, new_package),
        "docs/agent-sdk/unified-package-manifest.json": (old_receipt, new_receipt),
    }
    for path, (first, last) in output_pairs.items():
        need(all(observed_before[path][key] == first[key] for key in first),
             "Old output bytes do not join the before observation: " + path)
        need(all(observed_after[path][key] == last[key] for key in last),
             "New output bytes do not join the after observation: " + path)

    return {
        "status": "MANIFEST_EVIDENCE_COMPARISON_PASSED",
        "scope": "Supplied complete output bytes and original-controller file identity observations only",
        "contractGit": spec["contract"]["git"],
        "allowlistGit": ALLOWLIST_GIT,
        "inputMapGit": spec["inputMap"]["git"],
        "beforeFiles": 836, "afterFiles": 836, "unchangedInputs": 834,
        "wholePackageInverseExact": True,
        "inverseGroups": list(reversed(inverse_rows)),
        "products": 60, "targets": 132,
        "targetKindsDerivedFromExactInverse": spec["package"]["expectedTargetKinds"],
        "provenanceChangedKeys": changed,
        "provenanceInputs": 27, "correctedInputDigests": spec["receipt"]["inputCorrections"],
        "outputs": {path: {"before": first, "after": last}
                    for path, (first, last) in output_pairs.items()},
        "inputIdentityRowsAreCallerObservations": True,
        "checkerFilesystemReads": 0, "checkerWrites": 0, "checkerSubprocesses": 0,
        "originalGenerationAndCheckTerminalAcceptance": "EXTERNAL_REQUIRED",
        "physicalOwnershipAndProcessClosure": "EXTERNAL_REQUIRED",
        "nativeAcceptance": "NOT_RUN",
    }
