"""Execute the actual Release app's frozen UI coverage on isolated iOS 27 devices."""
from __future__ import annotations

import argparse
import hashlib
import importlib.util
import json
import math
import os
from pathlib import Path
import platform
import plistlib
import subprocess
import sys
import tempfile

import gate
from execution import Recording, captured, logged


def command(args, **kwargs):
    kwargs.setdefault("timeout", 120)
    return subprocess.check_output(args, text=True, **kwargs).strip()



def recorded_freshness_probe(args, folder, name, timeout_seconds):
    """Retain each bounded probe separately; a failed probe is never absence."""
    output = folder / f"{name}.stdout"
    errors = folder / f"{name}.stderr"
    process = folder / f"{name}.process.json"
    gate.require(not any(path.exists() for path in (output, errors, process)),
                 "Refusing to overwrite existing freshness evidence")
    try:
        result, receipt = captured(args, timeout_seconds=timeout_seconds)
    except BaseException as error:
        gate.write(process, {"argv": [str(arg) for arg in args],
                             "deadline_seconds": timeout_seconds, "error": repr(error),
                             "termination": getattr(error, "termination", None)})
        raise
    output.write_text(result.stdout)
    errors.write_text(result.stderr)
    gate.write(process, receipt)
    return result, receipt


def freshness_group_closed(receipt):
    end = receipt.get("termination", {})
    group = receipt.get("owned_process_group")
    return (type(group) is int and group > 0
            and end.get("owned_process_group") == group
            and receipt.get("process_exit_code") is not None
            and end.get("exit_code") == receipt["process_exit_code"]
            and bool(receipt.get("finished_utc"))
            and end.get("owned_process_group_empty") is True
            and end.get("owned_group_status") == "CONFIRMED_EMPTY")


def freshness_completed(result, receipt, code):
    return (result.returncode == code and receipt.get("process_exit_code") == code
            and receipt.get("timed_out") is False and freshness_group_closed(receipt)
            and receipt["termination"].get("forced_kill") is False)


def qualified_app_absence(result, receipt):
    return (freshness_completed(result, receipt, 2) and not result.stdout.strip()
            and "(domain=NSPOSIXErrorDomain, code=2)" in result.stderr)


def require_fresh_app_container(device, bundle_id, folder):
    """At most two original 30-second absence probes, separated by real readiness."""
    probe = ["xcrun", "simctl", "get_app_container", device, bundle_id, "data"]
    first, first_receipt = recorded_freshness_probe(probe, folder, "freshness-probe-01", 30)
    qualified_attempt = 1
    if not qualified_app_absence(first, first_receipt):
        gate.require(first.returncode == 124 and first_receipt.get("timed_out") is True
                     and freshness_group_closed(first_receipt),
                     "App absence was not observed; preexisting data, terminal error or unresolved cleanup blocks execution")
        # The first timeout remains failed evidence. Only its fully closed owned
        # group permits one readiness sequence and one new negative query.
        boot, boot_receipt = recorded_freshness_probe(
            ["xcrun", "simctl", "bootstatus", device, "-b"], folder, "freshness-readiness-boot", 120)
        gate.require(freshness_completed(boot, boot_receipt, 0), "Simulator readiness did not complete")
        apps, apps_receipt = recorded_freshness_probe(
            ["xcrun", "simctl", "listapps", device], folder, "freshness-readiness-apps", 30)
        gate.require(freshness_completed(apps, apps_receipt, 0), "LaunchServices did not return its application catalog")
        # simctl emits an OpenStep property list. The native converter also
        # accepts XML/binary plists and JSON without evaluating any shell text.
        converted, converted_receipt = recorded_freshness_probe(
            ["/usr/bin/plutil", "-convert", "json", "-o", "-",
             str(folder / "freshness-readiness-apps.stdout")],
            folder, "freshness-readiness-catalog", 30)
        gate.require(freshness_completed(converted, converted_receipt, 0),
                     "LaunchServices catalog is not a valid property list")
        try:
            catalog = json.loads(converted.stdout)
        except (TypeError, ValueError) as error:
            raise gate.GateError("LaunchServices catalog conversion did not return JSON") from error
        gate.require(isinstance(catalog, dict) and bool(catalog)
                     and all(isinstance(key, str) and isinstance(value, dict)
                             and value.get("CFBundleIdentifier") == key for key, value in catalog.items()),
                     "LaunchServices catalog is not a nonempty application dictionary")
        gate.require(bundle_id not in catalog, "Refusing an already installed acceptance app")
        second, second_receipt = recorded_freshness_probe(probe, folder, "freshness-probe-02", 30)
        gate.require(qualified_app_absence(second, second_receipt),
                     "Second bounded probe did not establish app-data absence")
        qualified_attempt = 2
    gate.write(folder / "freshness-verification.json",
               {"device_udid": device, "bundle_id": bundle_id, "status": "VERIFIED_ABSENT",
                "qualified_probe_attempt": qualified_attempt, "probe_deadline_seconds": 30,
                "first_probe_was_timeout": qualified_attempt == 2,
                "first_timeout_is_absence_evidence": False})


def production_import_settings(repo: Path):
    """Use the canonical importer recipe without making the app a unit host."""
    location = repo / "Scripts/CI/IntegrationValidation/run_cache_app_native.py"
    spec = importlib.util.spec_from_file_location("hanlin_original_app_preparer", location)
    module = importlib.util.module_from_spec(spec)
    previous = list(sys.path)
    try:
        sys.path.insert(0, str(location.parent))
        spec.loader.exec_module(module)
        values = module.original_import_settings()
    finally:
        sys.path[:] = previous
    values = [value for value in values if not value.startswith("ENABLE_TESTABILITY=")]
    gate.require(len(values) == 8, "Original production importer recipe changed; review required")
    gate.require(not any("HANLIN_TESTING" in value or value.startswith("SWIFT_ACTIVE_COMPILATION_CONDITIONS=") for value in values),
                 "Production UI must not inherit unit-host compilation conditions")
    return values


def build_arguments(repo, policy, build_number, derived, packages=None, package_cache=None):
    gate.require(str(build_number).isdigit(), "Actual numeric build number required")
    args = ["-project", policy["project"], "-scheme", policy["scheme"],
            "-configuration", policy["configuration"],
            "-skipPackagePluginValidation", "-skipMacroValidation", "-skipPackageUpdates",
            "-onlyUsePackageVersionsFromResolvedFile", "-jobs", "2", "CODE_SIGNING_ALLOWED=NO",
            f"CURRENT_PROJECT_VERSION={build_number}", "SWIFT_ENABLE_EXPLICIT_MODULES=NO",
            "ARCHS=arm64", "ONLY_ACTIVE_ARCH=YES", "IPHONEOS_DEPLOYMENT_TARGET=27.0",
            "COMPILER_INDEX_STORE_ENABLE=NO", *production_import_settings(repo)]
    if derived is not None:
        args += ["-derivedDataPath", str(derived)]
    if packages is not None:
        args += ["-clonedSourcePackagesDirPath", str(packages)]
    if package_cache is not None:
        args += ["-packageCachePath", str(package_cache)]
    return args


MANAGED_PLAN_KEYS = {"workspace", "workspace_lock_key", "project", "profile", "job_key",
                     "package_key", "derived", "sources", "packages"}


def managed_execution(options, repo, evidence):
    if options.managed_storage is None:
        gate.require(options.managed_profile is None and options.managed_need_gib is None and options.managed_margin_gib is None
                     and getattr(options, "managed_project", None) is None
                     and getattr(options, "managed_dependency_file", None) is None,
                     "Managed admission values require the actual storage wrapper")
        return [], None
    gate.require(not any((options.derived_data, options.cloned_source_packages, options.package_cache)),
                 "The managed wrapper exclusively owns all three cache paths")
    gate.require(options.managed_profile and options.managed_need_gib is not None and options.managed_margin_gib is not None,
                 "Managed profile and measured incremental need/margin are required")
    gate.require(math.isfinite(options.managed_need_gib) and options.managed_need_gib > 0 and
                 math.isfinite(options.managed_margin_gib) and options.managed_margin_gib >= 0,
                 "Invalid actual incremental storage estimate")
    executable = options.managed_storage.resolve()
    gate.require(executable.is_file(), "Actual managed storage executable missing")
    project = getattr(options, "managed_project", None) or "hanlin-ai"
    gate.require(isinstance(project, str) and bool(project.strip()) and project == project.strip(),
                 "Invalid managed project identity")
    identity = ["--workspace", str(repo), "--project", project, "--profile", options.managed_profile]
    dependency_file = getattr(options, "managed_dependency_file", None)
    if dependency_file is not None:
        dependency_file = dependency_file.resolve()
        gate.require(dependency_file.is_file() and dependency_file.is_relative_to(repo.resolve()),
                     "Managed dependency identity must be an existing file in the actual workspace")
        identity += ["--dependency-file", str(dependency_file)]
    result, process = captured([str(executable), "plan", *identity])
    gate.write(evidence / "managed-plan.process.json", process)
    (evidence / "managed-plan.stderr").write_text(result.stderr)
    gate.require(result.returncode == 0, "Original managed storage planning failed")
    plan = json.loads(result.stdout)
    gate.require(isinstance(plan, dict) and set(plan) == MANAGED_PLAN_KEYS and all(isinstance(v, str) and v for v in plan.values()),
                 "Managed plan schema changed; original interface review required")
    gate.require(plan["workspace"] == str(repo) and plan["project"] == project and plan["profile"] == options.managed_profile,
                 "Managed plan belongs to another workspace/profile")
    paths = [Path(plan[k]) for k in ("derived", "sources", "packages")]
    gate.require(all(p.is_absolute() for p in paths) and len(set(paths)) == 3, "Invalid managed cache locations")
    gate.write(evidence / "managed-plan.json", plan)
    wrapper = [str(executable), "build", *identity, "--need-gib", str(options.managed_need_gib),
               "--margin-gib", str(options.managed_margin_gib), "--"]
    return wrapper, plan


def original_output_from_managed(stdout, plan):
    first, separator, remaining = stdout.partition("\n")
    gate.require(separator, "Managed wrapper prefix missing")
    prefix = json.loads(first)
    gate.require(isinstance(prefix, dict) and set(prefix) == {"managed_build", "available_bytes"} and prefix["managed_build"] == plan and
                 isinstance(prefix["available_bytes"], int) and prefix["available_bytes"] >= 0,
                 "Actual managed build differs from the admitted source/cache plan")
    return remaining


def verify_managed_log(log, plan):
    if plan is not None:
        with log.open(encoding="utf-8") as stream:
            first = stream.readline(1024 * 1024)
        original_output_from_managed(first, plan)


SETTING_KEYS = {"TARGET_NAME", "PRODUCT_NAME", "PRODUCT_MODULE_NAME", "PRODUCT_BUNDLE_IDENTIFIER",
                "CURRENT_PROJECT_VERSION", "MARKETING_VERSION", "CONFIGURATION", "ARCHS",
                "ONLY_ACTIVE_ARCH", "SDKROOT", "SDK_VARIANT", "SWIFT_VERSION",
                "SWIFT_ACTIVE_COMPILATION_CONDITIONS", "OTHER_SWIFT_FLAGS", "ENABLE_TESTABILITY",
                "SWIFT_ENABLE_EXPLICIT_MODULES", "IPHONEOS_DEPLOYMENT_TARGET", "CODE_SIGNING_ALLOWED"}


def verify_production_settings(records, policy, build_number):
    apps = [r["buildSettings"] for r in records
            if r.get("buildSettings", {}).get("PRODUCT_BUNDLE_IDENTIFIER") == policy["app_bundle_id"]]
    gate.require(len(apps) == 1, "Exactly one original application settings record required")
    app = apps[0]
    gate.require(app.get("TARGET_NAME") == "HanlinApp", "Original app target required")
    gate.require(app.get("CONFIGURATION") == "Release" and str(app.get("CURRENT_PROJECT_VERSION")) == str(build_number),
                 "Production settings do not match Release/build identity")
    gate.require(app.get("ENABLE_TESTABILITY") == "NO", "Unit-host testability is not production UI evidence")
    gate.require("HANLIN_TESTING" not in app.get("SWIFT_ACTIVE_COMPILATION_CONDITIONS", "") + app.get("OTHER_SWIFT_FLAGS", ""),
                 "Unit-host compilation conditions are not production UI evidence")
    gate.require(app.get("CODE_SIGNING_ALLOWED") == "NO" and app.get("ARCHS") == "arm64",
                 "Expected original unsigned arm64 simulator configuration")
    gate.require(app.get("SWIFT_ENABLE_EXPLICIT_MODULES") == "NO", "Original importer compatibility settings were not applied")


def capture_settings(common, evidence, policy, build_number, wrapper=(), managed_plan=None):
    args = [*wrapper, "xcodebuild", *common, "-destination", "generic/platform=iOS Simulator", "-showBuildSettings", "-json"]
    result, process = captured(args)
    gate.write(evidence / "effective-settings.process.json", process)
    (evidence / "effective-settings.stderr").write_text(result.stderr)
    gate.require(result.returncode == 0, "Actual production build-settings query failed")
    stdout = original_output_from_managed(result.stdout, managed_plan) if managed_plan is not None else result.stdout
    records = json.loads(stdout)
    # Preserve the settings relevant to identity without publishing configured credentials.
    selected = [{"target": r.get("target"), "buildSettings": {k: v for k, v in r.get("buildSettings", {}).items() if k in SETTING_KEYS}}
                for r in records]
    gate.write(evidence / "effective-settings.json", {"argv": args, "exit_code": result.returncode,
               "raw_stdout_sha256": hashlib.sha256(result.stdout.encode()).hexdigest(), "targets": selected})
    verify_production_settings(selected, policy, build_number)


def snapshot(repo: Path):
    changed = gate.git(repo, "diff", "HEAD", "--name-only").splitlines()
    gate.require(not [p for p in changed if Path(p).suffix in {".swift", ".m", ".mm", ".h", ".py", ".sh", ".yml", ".xcscheme", ".pbxproj"}], "Prepared inputs modified tracked implementation/build source")
    paths = [repo / p for p in ["Package.swift", "docs/agent-sdk/unified-package-manifest.json", "RuntimeDependencies.lock.json", "AI_HLY/RuntimeHostResources.zip", "AI_HLY/Downstream/RuntimeCore/Resources/RuntimeManifest.json", "build/nativescript-metadata-tool/provenance.json"]]
    if (repo / "Config.xcconfig").exists():
        paths.append(repo / "Config.xcconfig")
    paths += list((repo / "AI_HLY.xcodeproj").rglob("Package.resolved"))
    for folder in (repo / "Packages").glob("*/Artifacts"):
        paths += [p for p in folder.rglob("*") if p.is_file()]
    result = {}
    for path in paths:
        gate.require(path.is_file(), f"Prepared input missing: {path.relative_to(repo)}")
        import hashlib
        h = hashlib.sha256()
        with path.open("rb") as stream:
            for part in iter(lambda: stream.read(1024 * 1024), b""):
                h.update(part)
        result[path.relative_to(repo).as_posix()] = h.hexdigest()
    return {"source_sha": gate.git(repo, "rev-parse", "HEAD"), "source_tree": gate.git(repo, "rev-parse", "HEAD^{tree}"), "prepared_sha256": result}


def map_attachments(folder: Path, expected):
    """Associate screenshots using the tool's retained test attachment manifest.

    Unknown export formats produce no association and fail the acceptance gate.
    A screenshot of the final simulator screen is never substituted for a case.
    """
    manifest = folder / "screenshots/manifest.json"
    data = gate.read(manifest)
    result = {}
    for record in gate.nodes(data):
        markers = [value for key, value in record.items() if key in {"testName", "testIdentifier", "testIdentifierString"} and isinstance(value, str)]
        matches = [identity for identity in expected if any(identity in marker or marker.removesuffix("()") == identity.rsplit("/", 1)[-1] for marker in markers)]
        if len(matches) != 1:
            continue
        files = []
        for child in gate.nodes(record):
            for value in child.values():
                if isinstance(value, str) and value.lower().endswith((".png", ".jpg", ".jpeg")):
                    path = gate.safe_path(folder / "screenshots", value)
                    if path.is_file():
                        files.append(path.relative_to(folder).as_posix())
        if files:
            result.setdefault(matches[0], []).extend(sorted(set(files)))
    gate.write(folder / "case-attachments.json", result)


def ordered_variants(plan, requested_order):
    """Reorder the complete frozen cohort list without changing any selector."""
    variants = plan["variants"]
    identities = [variant["id"] for variant in variants]
    gate.require(bool(identities) and all(isinstance(value, str) and value for value in identities)
                 and len(identities) == len(set(identities)),
                 "Frozen cohort identities must be nonempty and unique")
    if requested_order is None:
        return list(variants)
    requested = requested_order.split(",")
    gate.require(len(requested) == len(identities) and len(requested) == len(set(requested))
                 and set(requested) == set(identities),
                 "Cohort order must be an exact permutation of every frozen cohort")
    by_identity = {variant["id"]: variant for variant in variants}
    return [by_identity[identity] for identity in requested]


def start_cohort_execution(evidence, plan, variants, fail_fast):
    path = evidence / "cohort-execution.json"
    gate.require(not path.exists(), "Refusing to overwrite existing cohort execution evidence")
    record = {"schema_version": 1, "candidate_source_sha": plan["candidate_source_sha"],
              "build_number": plan["build_number"], "fail_fast_cohorts": fail_fast,
              "order": [variant["id"] for variant in variants], "stopped_after": None,
              "variants": [{"id": variant["id"], "status": "NOT_RUN",
                            "selectors": list(variant["selectors"])} for variant in variants]}
    gate.write(path, record)
    return record


def pending_cohorts(variants, execution_record):
    for variant in variants:
        if execution_record["stopped_after"] is not None:
            return
        yield variant


def checkpoint_cohort(evidence, plan, policy, variant, execution_record, recording_failures):
    """Use the unchanged raw-evidence summarizer; this ledger never grants release."""
    summary = gate.summarize(evidence, plan, policy)
    identity = variant["id"]
    cases = [case for case in summary["cases"] if case["variant"] == identity]
    errors = [error for error in summary["errors"] if error.startswith(identity + ":")]
    recording_failed = any(failure["variant"] == identity for failure in recording_failures)
    passed = (len(cases) == len(variant["selectors"]) and bool(cases)
              and all(case["status"] == "EXECUTED_PASS" for case in cases)
              and not errors and not recording_failed)
    status = ("EXECUTED_PASS" if passed else
              "FAILED" if recording_failed or any(case["status"] == "FAILED" for case in cases)
              else "BLOCKED")
    row = next(row for row in execution_record["variants"] if row["id"] == identity)
    row.update(status=status, counts={state: sum(case["status"] == state for case in cases)
                                     for state in gate.STATUSES},
               errors=errors, recording_failed=recording_failed)
    if execution_record["fail_fast_cohorts"] and not passed:
        execution_record["stopped_after"] = identity
        for pending in execution_record["variants"]:
            if pending["status"] == "NOT_RUN":
                pending["reason"] = "Stopped after nonpassing cohort " + identity
    gate.write(evidence / "cohort-execution.json", execution_record)


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--derived-data", type=Path, help="Existing managed production-profile DerivedData; never a unit-host profile")
    parser.add_argument("--cloned-source-packages", type=Path, help="Original managed SourcePackages location")
    parser.add_argument("--package-cache", type=Path, help="Original managed SwiftPM package cache")
    parser.add_argument("--managed-storage", type=Path, help="Actual Mac storage manager; wraps every Xcode invocation with its lease")
    parser.add_argument("--managed-profile", help="Dedicated production UI profile, separate from unit-host products")
    parser.add_argument("--managed-project", help="Existing managed project identity; defaults to hanlin-ai")
    parser.add_argument("--managed-dependency-file", type=Path, help="Original lockfile inside the actual workspace; preserves its managed cache identity")
    parser.add_argument("--managed-need-gib", type=float, help="Measured incremental build disk need for original storage admission")
    parser.add_argument("--managed-margin-gib", type=float, help="Explicit storage margin for the same admission")
    parser.add_argument("--cohort-order", help="Exact comma-separated permutation of all frozen cohort IDs; no case selection")
    parser.add_argument("--fail-fast-cohorts", action="store_true", help="Stop after a nonpassing cohort; remaining obligations stay NOT_RUN")
    args = parser.parse_args(argv)
    repo = Path.cwd().resolve()
    evidence = Path(os.environ["UI_ACCEPTANCE_EVIDENCE"]).resolve()
    build_number = os.environ["BUILD_NUMBER"]
    policy = gate.read(gate.POLICY_PATH)
    plan = gate.read(evidence / "plan.json")
    variants = ordered_variants(plan, args.cohort_order)
    gate.require(plan.get("release_eligible") is True, "Incomplete coverage is not eligible for the production release runner")
    gate.require(platform.system() == "Darwin", "Actual Mac required; no Windows simulator proof")
    gate.require(gate.git(repo, "rev-parse", "HEAD") == plan["candidate_source_sha"], "Source changed since coverage freeze")
    xcode = command(["xcodebuild", "-version"])
    sdk = command(["xcrun", "--sdk", "iphonesimulator", "--show-sdk-version"])
    gate.require(xcode.startswith("Xcode 27.") and "beta" not in xcode.lower() and sdk.startswith("27."), "Stable Xcode/iOS Simulator 27 required")
    gate.write(evidence / "toolchain.json", {"xcode": xcode, "sdk": sdk, "swift": command(["xcrun", "swift", "--version"]), "host": command(["sw_vers"]), "runner_os": platform.system()})
    inventory = json.loads(command(["xcrun", "simctl", "list", "-j"]))
    gate.write(evidence / "simulators-before.json", inventory)
    runtime = next(r["identifier"] for r in inventory["runtimes"] if r.get("isAvailable") and r["version"].split(".")[0] == "27" and "iOS" in r["identifier"])
    wrapper, managed_plan = managed_execution(args, repo, evidence)
    if managed_plan is not None:
        derived, packages, package_cache = (Path(managed_plan[k]) for k in ("derived", "sources", "packages"))
        common = build_arguments(repo, policy, build_number, None)
    else:
        derived = args.derived_data.resolve() if args.derived_data else Path(tempfile.mkdtemp(prefix="hanlin-app-ui-", dir=os.environ.get("RUNNER_TEMP"))) / "DerivedData"
        packages = args.cloned_source_packages.resolve() if args.cloned_source_packages else None
        package_cache = args.package_cache.resolve() if args.package_cache else None
        common = build_arguments(repo, policy, build_number, derived, packages, package_cache)
    initial_inputs = snapshot(repo)
    gate.write(evidence / "execution-inputs.json", {"source_sha": plan["candidate_source_sha"], "build_number": build_number,
               "scheme": policy["scheme"], "configuration": policy["configuration"], "derived_data": str(derived),
               "cloned_source_packages": str(packages) if packages else None,
               "package_cache": str(package_cache) if package_cache else None, "common_arguments": common,
               "managed_wrapper": wrapper, "managed_plan": managed_plan,
               "prepared_inputs": initial_inputs,
               "prepared_identity_sha256": hashlib.sha256(json.dumps(initial_inputs, sort_keys=True).encode()).hexdigest()})
    cohort_execution = start_cohort_execution(evidence, plan, variants, args.fail_fast_cohorts)
    try:
        capture_settings(common, evidence, policy, build_number, wrapper, managed_plan)
        status = logged([*wrapper, "xcodebuild", "build-for-testing", *common, "-destination", "generic/platform=iOS Simulator", "-only-testing:AI_HLYUITests", "-resultBundlePath", str(evidence / "Build.xcresult")], evidence / "build.log")
        verify_managed_log(evidence / "build.log", managed_plan)
        gate.require(status == 0, "Actual app build-for-testing failed; required UI cases NOT_RUN")
        app = derived / "Build/Products/Release-iphonesimulator/AI_Hanlin.app"
        info = plistlib.loads((app / "Info.plist").read_bytes())
        gate.require(info["CFBundleIdentifier"] == policy["app_bundle_id"] and str(info["CFBundleVersion"]) == build_number, "Built app identity/version mismatch")
        gate.write(evidence / "built-app-info.json", {"bundle_id": info["CFBundleIdentifier"], "build_number": info["CFBundleVersion"], "configuration": policy["configuration"]})
        gate.require(snapshot(repo) == initial_inputs, "Prepared inputs changed during production build")
        gate.write(evidence / "prepared-inputs.json", initial_inputs)
        locks = evidence / "raw-locks"
        locks.mkdir(exist_ok=True)
        for number, path in enumerate((repo / "AI_HLY.xcodeproj").rglob("Package.resolved")):
            (locks / f"{number:02d}-Package.resolved").write_bytes(path.read_bytes())
        recording_failures = []
        for variant in pending_cohorts(variants, cohort_execution):
            folder = evidence / variant["id"]
            folder.mkdir(exist_ok=True)
            family = variant["family"]
            types = [t for t in inventory["devicetypes"] if t["name"].startswith(family)]
            available = [d for d in inventory["devices"].get(runtime, []) if d.get("isAvailable") and d["name"].startswith(family)]
            kind = next((d.get("deviceTypeIdentifier") or next(t["identifier"] for t in types if t["name"] == d["name"]) for d in available), types[-1]["identifier"])
            device = command(["xcrun", "simctl", "create", "Hanlin-App-Acceptance-" + variant["id"], kind, runtime])
            original_ids = {d["udid"] for items in inventory["devices"].values() for d in items}
            gate.require(device not in original_ids, "Refusing an existing/personal simulator")
            context = {"source_sha": plan["candidate_source_sha"], "build_number": build_number, "bundle_id": info["CFBundleIdentifier"], "configuration": policy["configuration"], "family": family, "locale": variant["locale"], "device_udid": device, "runtime_identifier": runtime, "sdk_version": sdk, "xcode_version": xcode, "runner_os": platform.system(), "xcodebuild_exit_code": None}
            gate.write(folder / "context.json", context)
            try:
                gate.require(logged(["xcrun", "simctl", "boot", device], folder / "boot-command.log") == 0, "Simulator boot command failed")
                gate.require(logged(["xcrun", "simctl", "bootstatus", device, "-b"], folder / "boot.log") == 0, "Simulator did not boot")
                require_fresh_app_container(device, policy["app_bundle_id"], folder)
                gate.write(folder / "device-creation.json", {"device_udid": device, "created_by_this_run": True, "was_in_original_inventory": False, "preexisting_app_container": False, "fixture_reseeds_each_launch": True, "relaunch_persistence_coverage": False})
                env = dict(os.environ, TEST_RUNNER_HANLIN_SIM_ACCEPTANCE_LOCALE=variant["locale"], TEST_RUNNER_HANLIN_SIM_ACCEPTANCE_FAMILY=family)
                selectors = [f"-only-testing:{selector}" for selector in variant["selectors"]]
                recording = Recording(device, folder)
                try:
                    recording.start()
                except (OSError, RuntimeError) as error:
                    context["recording_error"] = str(error)
                    gate.write(folder / "context.json", context)
                    recording_failures.append({"variant": variant["id"], "error": str(error)})
                    continue
                recording_error = None
                try:
                    context["xcodebuild_exit_code"] = logged([*wrapper, "xcodebuild", "test-without-building", *common, "-destination", f"platform=iOS Simulator,id={device}", "-parallel-testing-enabled", "NO", "-resultBundlePath", str(folder / "Tests.xcresult"), *selectors], folder / "test.log", env)
                finally:
                    gate.write(folder / "context.json", context)
                    try:
                        recording.finish()
                    except RuntimeError as error:
                        recording_error = str(error)
                gate.write(folder / "context.json", context)
                verify_managed_log(folder / "test.log", managed_plan)
                if (folder / "Tests.xcresult").exists():
                    with (folder / "tests.json").open("w") as stream:
                        subprocess.run(["xcrun", "xcresulttool", "get", "test-results", "tests", "--path", str(folder / "Tests.xcresult"), "--format", "json"], stdout=stream, stderr=subprocess.STDOUT, timeout=120)
                    logged(["xcrun", "xcresulttool", "export", "attachments", "--path", str(folder / "Tests.xcresult"), "--output-path", str(folder / "screenshots")], folder / "attachments-export.log")
                    try:
                        map_attachments(folder, [s.split("/", 1)[1] for s in variant["selectors"]])
                    except (OSError, ValueError) as error:
                        gate.write(folder / "attachment-mapping-error.json", {"reason": str(error)})
                if recording_error is not None:
                    recording_failures.append({"variant": variant["id"], "error": recording_error})
            finally:
                logged(["xcrun", "simctl", "spawn", device, "log", "show", "--last", "3m", "--style", "compact", "--predicate", 'process == "AI_Hanlin"'], folder / "app.log")
                logged(["xcrun", "simctl", "shutdown", device], folder / "shutdown.log")
                checkpoint_cohort(evidence, plan, policy, variant, cohort_execution, recording_failures)
        gate.require(snapshot(repo) == gate.read(evidence / "prepared-inputs.json"), "Inputs changed during UI execution")
        gate.write(evidence / "recording-summary.json", {"failures": recording_failures, "visual_review": "NOT_REVIEWED"})
        gate.require(not recording_failures, "Actual cohort recording failed; see recording-summary.json")
        result = gate.verify(evidence, build_number, plan["candidate_source_sha"])
        print(json.dumps({"status": result["status"], "counts": result["counts"]}))
    finally:
        gate.write(evidence / "summary.json", gate.summarize(evidence, plan, policy))


if __name__ == "__main__":
    try:
        main()
    except (gate.GateError, OSError, KeyError, StopIteration, RuntimeError, ValueError, subprocess.SubprocessError) as error:
        print(f"UI acceptance blocked: {error}", file=sys.stderr)
        sys.exit(1)
