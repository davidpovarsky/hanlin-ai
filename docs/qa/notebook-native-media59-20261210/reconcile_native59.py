#!/usr/bin/env python3
"""Reconcile original native media59 identities from unmodified xcresult JSON."""
import argparse, collections, datetime, hashlib, json, pathlib, re

EXPECTED_ARGUMENTS_SHA = "e649d51898a63e501165f6be15d7d393be6d32f2f36cf88105d72bf985125b4a"

def sha(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()

def display(arguments):
    values = []
    for arg in arguments:
        if arg["type"] == "String":
            values.append(json.dumps(arg["value"], ensure_ascii=False))
        elif arg["type"] == "Bool":
            values.append("true" if arg["value"] else "false")
        elif arg["type"] in ("OpenUIRenderTarget", "Failure"):
            values.append("." + arg["value"])
        else:
            raise ValueError("Unknown original argument type: " + arg["type"])
    return ", ".join(values)

def visit(node):
    if isinstance(node, dict):
        if node.get("nodeType") == "Test Case":
            yield node
        else:
            for value in node.values():
                yield from visit(value)
    elif isinstance(node, list):
        for value in node:
            yield from visit(value)

def run(args):
    expected = json.loads(args.expected.read_text())
    if sha(args.expected) != EXPECTED_ARGUMENTS_SHA:
        raise ValueError("Original argument expectations changed")
    if not re.fullmatch(r"[a-f0-9]{40}", args.source_sha):
        raise ValueError("A full source SHA is required")
    tests = json.loads(args.tests.read_text())
    summary = json.loads(args.summary.read_text())
    execution = json.loads(args.execution.read_text())
    errors = []
    rows = []
    nodes = list(visit(tests))
    methods = {}
    for case in nodes:
        key = case.get("nodeIdentifier")
        if key in methods:
            errors.append("Duplicate method: " + str(key))
        methods[key] = case
        arguments = [child for child in case.get("children", []) if child.get("nodeType") == "Arguments"]
        for child in arguments or [case]:
            rows.append({
                "method": key, "methodStatus": case.get("result"),
                "argumentDisplay": child.get("name") if arguments else None,
                "result": child.get("result"),
                "nodeIdentifierURL": child.get("nodeIdentifierURL"),
                "durationInSeconds": child.get("durationInSeconds")
            })
    by = collections.defaultdict(list)
    for row in rows:
        by[row["method"]].append(row)
    expected_ids = set()
    expected_count = 0
    for item in expected["methods"]:
        n = len(item["arguments"][0]) if item["arguments"] is not None else 0
        key = item["suite"] + "/" + item["method"] + "(" + "_:" * n + ")"
        labels = [display(a) for a in item["arguments"]] if item["arguments"] is not None else [None]
        if key in expected_ids or len(labels) != item["invocations"] or len(labels) != len(set(labels)):
            raise ValueError("Invalid unchanged source expectations: " + key)
        expected_ids.add(key)
        expected_count += len(labels)
        observed = by[key]
        if len(observed) != len(labels) or collections.Counter(x["argumentDisplay"] for x in observed) != collections.Counter(labels):
            errors.append("Missing, duplicate or unexpected arguments: " + key)
        if any(x["result"] not in ("Passed", "Failed") for x in observed):
            errors.append("Nonexecuted/nonstandard result: " + key)
        if observed:
            method_status = "Failed" if any(x["result"] == "Failed" for x in observed) else "Passed"
            if any(x["methodStatus"] != method_status for x in observed):
                errors.append("Method and invocation outcomes disagree: " + key)
    if len(expected_ids) != 36 or expected_count != 59:
        raise ValueError("Original 36-method/59-invocation gate changed")
    if set(methods) != expected_ids:
        errors.append("Actual method identities differ from original36")
    if len(rows) != 59:
        errors.append("Actual expanded invocation count is not59")
    urls = [r["nodeIdentifierURL"] for r in rows]
    if any(not isinstance(x, str) or not x.startswith("test://") for x in urls) or len(set(urls)) != len(urls):
        errors.append("Missing or duplicate native node identity URL")
    counts = collections.Counter(row["result"] for row in rows)
    method_counts = collections.Counter(case.get("result") for case in methods.values())
    summary_checks = {
        "totalTestCount": len(nodes),
        "passedTests": method_counts["Passed"],
        "failedTests": method_counts["Failed"],
        "skippedTests": 0, "expectedFailures": 0
    }
    for key, value in summary_checks.items():
        if summary.get(key) != value:
            errors.append("Native method summary mismatch: " + key)
    configs = summary.get("devicesAndConfigurations", [])
    if len(configs) != 1:
        errors.append("Expected exactly one original device/configuration")
    else:
        for key, value in {"passedTests": counts["Passed"], "failedTests": counts["Failed"], "skippedTests": 0, "expectedFailures": 0}.items():
            if configs[0].get(key) != value:
                errors.append("Native expanded summary mismatch: " + key)
    expected_result = "Failed" if counts["Failed"] else "Passed"
    if summary.get("result") != expected_result:
        errors.append("Top-level native result mismatch")
    if execution.get("sourceSHA") != args.source_sha:
        errors.append("Actual execution source does not match requested SHA")
    expected_exit = 65 if counts["Failed"] else 0
    if execution.get("testProcessExitCode") != expected_exit:
        errors.append("Native process exit does not match completed outcomes")
    if execution.get("testTimedOut") is not False:
        errors.append("Native run timed out or timeout outcome is missing")
    if execution.get("changedInputs") != []:
        errors.append("Actual source immutability failed or is missing")
    identity_errors = [e for e in errors if not e.startswith(("Native process exit", "Native run timed", "Actual execution", "Actual source"))]
    if not rows:
        status = "NOT_RUN"
    elif errors:
        status = "INCOMPLETE_OR_UNQUALIFIED_NATIVE_EXECUTION"
    elif counts["Failed"]:
        status = "FAIL_NATIVE_EXPECTATIONS"
    else:
        status = "PASS_NATIVE_EXPECTATIONS"
    now = datetime.datetime.now(datetime.timezone.utc).isoformat()
    ledger = {
        "atUTC": now, "sourceSHA": args.source_sha,
        "scope": "Actual unmodified xcresult argument ledger",
        "methods": len(nodes), "invocations": len(rows), "rows": rows
    }
    report = {
        "status": status, "observedAtUTC": now, "sourceSHA": args.source_sha,
        "expectedIdentityOriginSourceSHA": expected["sourceSHA"],
        "identityAndCompletenessReconciliation": "PASS" if not identity_errors else "FAIL",
        "expectedMethods": 36, "expectedInvocations": 59,
        "actualMethods": len(nodes), "actualInvocations": len(rows),
        "passedInvocations": counts["Passed"], "failedInvocations": counts["Failed"],
        "otherInvocationOutcomes": {str(k): v for k, v in counts.items() if k not in ("Passed", "Failed")},
        "passedMethods": method_counts["Passed"], "failedMethods": method_counts["Failed"],
        "errors": errors, "testProcessExitCode": execution.get("testProcessExitCode"),
        "testTimedOut": execution.get("testTimedOut"),
        "rawExecutionNativeStatus": execution.get("nativeStatus"),
        "rawStatusQualification": "Counts and outcomes are reconciled from actual xcresult plus process receipt; an initial raw placeholder is not treated as test execution evidence.",
        "inputsSHA256": {"expectedArguments": sha(args.expected), "actualTests": sha(args.tests), "actualSummary": sha(args.summary), "actualExecution": sha(args.execution)},
        "scope": "Native invocation identity/outcome reconciliation only. Build signatures, full source and Product hashes, simulator ownership, visual review and physical closure remain separately required. No product activation or release is authorized by this report alone."
    }
    args.output.mkdir(parents=True, exist_ok=False)
    (args.output / "OBSERVED-LEDGER.json").write_text(json.dumps(ledger, ensure_ascii=False, indent=2) + "\n")
    report["actualLedgerSHA256"] = sha(args.output / "OBSERVED-LEDGER.json")
    (args.output / "RECONCILIATION.json").write_text(json.dumps(report, ensure_ascii=False, indent=2) + "\n")
    print(json.dumps(report, ensure_ascii=False))
    return 0 if not errors else 2

if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    for option in ("expected", "tests", "summary", "execution", "output"):
        parser.add_argument("--" + option, type=pathlib.Path, required=True)
    parser.add_argument("--source-sha", required=True)
    raise SystemExit(run(parser.parse_args()))
