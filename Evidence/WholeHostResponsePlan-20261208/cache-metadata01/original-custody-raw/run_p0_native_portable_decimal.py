#!/opt/homebrew/bin/python3.12
"""Run original App P0/closure-regression tests in an isolated original full AI_Hanlin unit host."""
from __future__ import annotations
import argparse, hashlib, importlib.util, json, math, os, pathlib, plistlib, re, shutil, signal, subprocess, sys, time
from urllib.parse import unquote, urlsplit

ROOT = pathlib.Path(__file__).resolve().parent
parser = argparse.ArgumentParser()
parser.add_argument("--phase", required=True, choices=("build", "test"))
parser.add_argument("--source", required=True)
parser.add_argument("--group", choices=("schemas", "schema-authorship", "stream", "skills", "decimal-shadow"), default="schemas")
parser.add_argument("--evidence", type=pathlib.Path, required=True)
parser.add_argument("--repo", type=pathlib.Path, required=True)
parser.add_argument("--managed-profile", required=True)
parser.add_argument("--developer-dir", type=pathlib.Path, required=True)
parser.add_argument("--metadata-facts", type=pathlib.Path, required=True)
parser.add_argument("--need-gib", type=float, required=True)
parser.add_argument("--margin-gib", type=float, default=2)
parser.add_argument("--runtime", default="com.apple.CoreSimulator.SimRuntime.iOS-27-0")
args = parser.parse_args()
REPO = args.repo.resolve()
assert args.developer_dir.is_dir()
os.environ["DEVELOPER_DIR"] = str(args.developer_dir.resolve())
assert REPO.is_dir() and args.need_gib > 0 and args.margin_gib >= 0
assert re.fullmatch(r"[a-z0-9-]+", args.managed_profile)
assert re.fullmatch(r"com\.apple\.CoreSimulator\.SimRuntime\.iOS-[0-9]+-[0-9]+", args.runtime)
sys.path.insert(0, str(REPO / "Scripts/CI/IntegrationValidation"))
sys.path.insert(0, str(REPO / "Scripts/CI"))
import run_cache_app_native as original
import native_metadata_tooling as metadata
import verify_native_tool_candidate as candidate
from xcresult_to_xunit import nodes
sys.path.insert(0, str(REPO / "Scripts/SDK"))
import verify_bundle_resources as resource_bundles

owned_execution_path = REPO / "Scripts/CI/SimulatorAcceptance/execution.py"
owned_execution_spec = importlib.util.spec_from_file_location(
    "hanlin_original_unit_owned_execution", owned_execution_path)
assert owned_execution_spec and owned_execution_spec.loader
owned_execution = importlib.util.module_from_spec(owned_execution_spec)
owned_execution_spec.loader.exec_module(owned_execution)

# These finite argument spellings are bound to the original typed Swift declarations.
# They remain separate from the unchanged original 18 invocations.
NUMERIC_SOURCE_ARGUMENTS = {
    "HanlinApplePhotosHostTests/authoredNativeSchemaNumbersPassTheUnchangedProviderProjection(_:)": {
        "type": "Double", "source": "[Double(0.1), Double(Int64.max)]",
        "displays": ["0.1", "9.223372036854776e+18"],
    },
    "HanlinApplePhotosHostTests/schemaAuthorshipDoesNotConcealUnrepresentableIntegers(_:)": {
        "type": "UInt64", "source": "[UInt64(9_007_199_254_740_993), UInt64.max]",
        "displays": ["9007199254740993", "18446744073709551615"],
    },
}
GROUPS = {
    "schemas": {
        "HanlinApplePhotosHostTests/everyAppleToolPublishesItsExactSchemaToTheProvider()": None,
        "HanlinNativeCatalogPublicationTests/assembledCatalogReachesProviderTransport(company:)": [("OPENROUTER",), ("CUSTOM_TEST",)],
    },
    "schema-authorship": {name: [(value,) for value in facts["displays"]]
                          for name, facts in NUMERIC_SOURCE_ARGUMENTS.items()},
    "stream": {
        "HanlinConversationProjectionTests/originalRichPayloadsAndFailureTextPersistInTheSameRows()": None,
        "HanlinLegacyStreamProjectionAuthorityTests/canvasAndCompletionUseTheSameOriginalSaveTransaction()": None,
        "HanlinLegacyStreamProjectionAuthorityTests/firstDenialSurvivesContextRepairReadmissionAndTurnRevocation()": None,
    },
    "skills": {
        "SkillStoreAndImportTests/resourceFileReplacementPreservesOriginalAndHandlesIdentity(_:)": [("missing",), ("same",), ("replacement",)],
        "SkillStoreAndImportTests/failedSkillSourceMutationRestoresOriginalBytes(_:)": [(v,) for v in ["edit", "override", "reset", "delete", "install", "resource-text", "resource-file", "resource-delete"]],
        "SkillResourceDraftTests/originalStoreReopenEditPreservesResourceAndMetadata()": None,
    },
    "decimal-shadow": {
        "FoundationJSONShadowAdapterTests/primitiveDomains()": None,
        "FoundationJSONShadowAdapterTests/negativeZero()": None,
        "FoundationJSONShadowAdapterTests/nestedCollectionsAndUnicodeKeys()": None,
        "FoundationJSONShadowAdapterTests/rejectsUnsupportedValues()": None,
        "FoundationJSONShadowAdapterTests/decimalSchemaNumbersPreserveTheirActualCanonicalAndProviderJSON(_:)":
            [(v,) for v in ["0.1", "0.85", "9223372036854776000"]],
        "FoundationJSONShadowAdapterTests/decimalShadowProjectionRejectsAnInexactBinary64Value(_:)":
            [(v,) for v in ["9007199254740993", "18446744073709551615", "1.234567890123456789"]],
    },
}
ENV = os.environ.copy()
ENV["PATH"] = "/opt/homebrew/opt/python@3.12/libexec/bin:/opt/homebrew/bin:/opt/homebrew/opt/node@22/bin:" + ENV.get("PATH", "")
assert pathlib.Path("/opt/homebrew/opt/python@3.12/libexec/bin/python3").is_file()
assert re.fullmatch(r"[0-9a-f]{40}", args.source)
assert subprocess.check_output(["git", "rev-parse", "HEAD"], cwd=REPO, text=True).strip() == args.source
subprocess.run(["git", "diff", "--exit-code", "HEAD", "--", "."], cwd=REPO, check=True, stdout=subprocess.PIPE)
evidence = args.evidence.resolve()
assert REPO not in evidence.parents and evidence != REPO
evidence.mkdir(parents=True, exist_ok=True)
EXPECTED = dict(GROUPS[args.group]) if args.phase == "test" else {k: v for group in GROUPS.values() for k, v in group.items()}
SELECTORS = ["AI_HLYTests/" + name for name in EXPECTED]
INVOCATIONS = sum(1 if values is None else len(values) for values in EXPECTED.values())
phase = evidence / (args.phase + ("-" + args.group if args.phase == "test" else ""))
phase.mkdir(exist_ok=False)
state = {"phase": args.phase, "source": args.source, "selectors": SELECTORS,
         "group": args.group if args.phase == "test" else "all-selected-build-only",
         "expectedMethodCount": len(EXPECTED), "expectedInvocationCount": INVOCATIONS,
         "started_epoch": time.time(), "status": "RUNNING", "commands": []}

def save():
    original.write_json(phase / "receipt.json", state)

def command(name, argv, *, timeout=120, check=True):
    # Keep this unit profile's approved per-command deadlines while using the
    # original runner's ownership and descendant-closure contract.
    assert type(timeout) in (int, float) and math.isfinite(timeout) and timeout > 0
    if state.get("unresolved_owned_process_group") is not None:
        raise RuntimeError("No further command is admitted while the prior owned process group is unresolved: "
                           + str(state["unresolved_owned_process_group"]))
    logfile = phase / (name + ".log")
    start = time.time()
    record = {"name": name, "argv": [str(x) for x in argv], "cwd": str(REPO),
              "log": str(logfile), "deadline_seconds": timeout, "timed_out": False,
              "execution_module_sha256": original.sha(owned_execution_path)}
    state["commands"].append(record)
    save()
    pending_error = None
    code = None
    with logfile.open("w") as log:
        process = subprocess.Popen(record["argv"], cwd=REPO, env=ENV, stdout=log,
                                   stderr=subprocess.STDOUT, start_new_session=True)
        try:
            record["owned_process_group"] = process.pid
            save()
            code = process.wait(timeout=timeout)
        except BaseException as error:
            record["timed_out"] = isinstance(error, subprocess.TimeoutExpired)
            record["command_error"] = repr(error)
            pending_error = error
        finally:
            try:
                record["termination"] = owned_execution.finish_owned(
                    process, first_signal=signal.SIGKILL if record["timed_out"] else signal.SIGTERM)
            except BaseException as error:
                record["termination"] = getattr(error, "termination", {"error": repr(error)})
                record["termination_error"] = repr(error)
                if pending_error is None:
                    pending_error = error
            record["process_exit_code"] = process.poll()
            if record.get("termination", {}).get("owned_group_status") != "CONFIRMED_EMPTY":
                state["unresolved_owned_process_group"] = process.pid
    record.update(exit=code, seconds=time.time()-start, log_sha256=original.sha(logfile))
    save()
    print(json.dumps({k: v for k,v in record.items() if k != "argv"}), flush=True)
    if pending_error is not None:
        raise pending_error
    termination = record["termination"]
    if (not termination.get("owned_process_group_empty")
            or termination.get("owned_group_status") != "CONFIRMED_EMPTY"
            or termination.get("forced_kill")):
        raise RuntimeError(name + " did not finish with an empty owned process group")
    assert code is not None and record["process_exit_code"] == code
    if check and code:
        print(logfile.read_text(errors="replace")[-9000:], flush=True)
        raise RuntimeError(name + " failed")
    return code, logfile

def source_test_inventory():
    facts = {}
    for group in GROUPS.values():
        for identity, arguments in group.items():
            suite, signature = identity.split("/", 1)
            method, labels = signature.split("(", 1)
            labels = labels[:-1]
            path = REPO / "AI_HLYTests" / (suite + ".swift")
            source = path.read_text()
            declaration = list(re.finditer(r"\bfunc\s+" + re.escape(method) + r"\s*\(([^)]*)\)", source))
            assert len(declaration) == 1, identity
            declaration = declaration[0]
            attributes = source[source.rfind("@Test", 0, declaration.start()):declaration.start()]
            assert attributes.startswith("@Test"), identity
            values = re.search(r"arguments:\s*(\[[^\]]*\])", attributes, re.S)
            if arguments is None:
                assert values is None and not declaration.group(1).strip(), identity
            elif identity in NUMERIC_SOURCE_ARGUMENTS:
                numeric = NUMERIC_SOURCE_ARGUMENTS[identity]
                assert values and re.sub(r"\s+", "", values.group(1)) == re.sub(r"\s+", "", numeric["source"]), identity
                assert arguments == [(value,) for value in numeric["displays"]], identity
                parameter = declaration.group(1).strip().split()
                assert parameter[0].removesuffix(":") == labels.removesuffix(":") and parameter[-1] == numeric["type"], identity
            else:
                assert values and json.loads(values.group(1)) == [row[0] for row in arguments], identity
                parameter = declaration.group(1).strip().split()
                assert parameter[0].removesuffix(":") == labels.removesuffix(":") and parameter[-1] == "String", identity
            facts[str(path.relative_to(REPO))] = original.sha(path)
    return facts

def argument_display(identity, values):
    if identity in NUMERIC_SOURCE_ARGUMENTS:
        assert len(values) == 1 and values[0] in NUMERIC_SOURCE_ARGUMENTS[identity]["displays"]
        return values[0]
    return candidate.argument_display(values)

def verify_results(path):
    data = json.loads(path.read_text())
    all_nodes = list(nodes(data))
    cases = [node for node in all_nodes if node.get("nodeType") == "Test Case"]
    errors, observed, seen, seen_urls, seen_argument_nodes = [], [], set(), set(), set()
    for case in cases:
        identity = case.get("nodeIdentifier", "")
        if identity not in EXPECTED or identity in seen:
            errors.append("Unexpected or duplicate original App test: " + str(identity))
            continue
        seen.add(identity)
        url = case.get("nodeIdentifierURL")
        if not candidate.valid_method_url(url, identity) or not unquote(urlsplit(url or "").path).endswith("/AI_HLYTests/" + identity):
            errors.append("Original App method URL mismatch: " + identity)
        if case.get("result") != "Passed":
            errors.append("Method did not pass: " + identity)
        children = case.get("children", [])
        if any(child.get("nodeType") not in candidate.DIAGNOSTIC_TYPES | {"Arguments"} for child in children):
            errors.append("Unknown executable child: " + identity)
        arguments = [c for c in children if c.get("nodeType") == "Arguments"]
        wanted = EXPECTED[identity]
        if wanted is None:
            if arguments:
                errors.append("Unexpected singleton arguments: " + identity)
            observed.append({"method": identity, "arguments": None, "status": case.get("result"), "nodeIdentifierURL": url})
            continue
        expected_displays = {argument_display(identity, values): values for values in wanted}
        seen_displays = set()
        for child in arguments:
            seen_argument_nodes.add(id(child))
            child_url, display = child.get("nodeIdentifierURL"), child.get("name")
            if display not in expected_displays or display in seen_displays:
                errors.append("Unknown, truncated or duplicate argument display: " + str(display))
                continue
            seen_displays.add(display)
            if not candidate.valid_argument_url(child_url, url) or child_url in seen_urls:
                errors.append("Missing or duplicate argument identity: " + identity)
            seen_urls.add(child_url)
            if any(n is not child and n.get("nodeType") not in candidate.DIAGNOSTIC_TYPES for n in nodes(child) if n.get("nodeType")):
                errors.append("Unknown argument descendants: " + identity)
            if child.get("result") != "Passed":
                errors.append("Argument did not pass: " + str(display))
            observed.append({"method": identity, "arguments": expected_displays[display], "status": child.get("result"), "nodeIdentifierURL": child_url})
        if seen_displays != set(expected_displays):
            errors.append("Missing required provider argument: " + identity)
    if seen != set(EXPECTED):
        errors.append("Missing required original App methods")
    if {id(n) for n in all_nodes if n.get("nodeType") == "Arguments"} != seen_argument_nodes:
        errors.append("Arguments outside selected methods")
    if any(n.get("result") in {"Failed", "Skipped", "Expected Failure"} or n.get("nodeType") in candidate.FAILURE_TYPES for n in all_nodes):
        errors.append("Failure or skip in original result")
    if len(observed) != INVOCATIONS or not all(c["status"] == "Passed" for c in observed):
        errors.append("Expected exactly " + str(INVOCATIONS) + " passing invocations")
    return {"status": "PASS" if not errors else "FAILED", "expectedMethods": EXPECTED,
            "observed": observed, "errors": errors, "result_sha256": original.sha(path)}

def qualify_original_unit_host(manifest, derived):
    """Bind the fresh descriptor to the original Debug App and unit-test products."""
    descriptor = plistlib.loads(manifest.read_bytes())
    targets = []
    if "TestConfigurations" in descriptor:
        for configuration in descriptor["TestConfigurations"]:
            for target in configuration.get("TestTargets", []):
                targets.append((target.get("BlueprintName"), target))
    else:
        targets = [(name, value) for name, value in descriptor.items()
                   if not name.startswith("__") and isinstance(value, dict)]
    units = [target for name, target in targets
             if name == "AI_HLYTests" and target.get("BlueprintName") == "AI_HLYTests"]
    assert len(units) == 1, "Exactly one original AI_HLYTests descriptor is required"
    unit = units[0]
    assert unit.get("BlueprintProviderName") == "AI_HLY"
    assert unit.get("ProductModuleName") == "AI_HLYTests"
    assert unit.get("IsUITestBundle", False) is False and not unit.get("UITargetAppPath")
    assert unit.get("EnvironmentVariables", {}).get("HANLIN_UNIT_TEST_HOST") == "1"
    products = (derived / "Build/Products/Debug-iphonesimulator").resolve()
    app = products / "AI_Hanlin.app"
    info_path = app / "Info.plist"
    app_info = plistlib.loads(info_path.read_bytes())
    contract = json.loads((REPO / "Scripts/CI/SimulatorAcceptance/contract.json").read_text())
    assert app_info.get("CFBundleIdentifier") == contract["app_bundle_id"]
    assert app_info.get("CFBundleExecutable") == "AI_Hanlin"
    assert app_info.get("CFBundlePackageType") == "APPL"
    assert app_info.get("DTPlatformName") == "iphonesimulator"
    host_raw = unit.get("TestHostPath")
    bundle_raw = unit.get("TestBundlePath")
    assert isinstance(host_raw, str) and isinstance(bundle_raw, str)
    host = pathlib.Path(host_raw.replace("__TESTROOT__", str(manifest.parent))).resolve()
    assert host in {app, app / "AI_Hanlin"}, "Unit tests must launch the original Debug AI_Hanlin App"
    bundle = pathlib.Path(bundle_raw.replace("__TESTROOT__", str(manifest.parent))
                          .replace("__TESTHOST__", str(app))).resolve()
    assert bundle in {app / "PlugIns/AI_HLYTests.xctest", products / "AI_HLYTests.xctest"}
    assert unit.get("TestHostBundleIdentifier", contract["app_bundle_id"]) == contract["app_bundle_id"]
    test_info_path = bundle / "Info.plist"
    test_info = plistlib.loads(test_info_path.read_bytes())
    assert test_info.get("CFBundleExecutable") == "AI_HLYTests"
    assert test_info.get("CFBundlePackageType") == "BNDL"
    assert test_info.get("CFBundleIdentifier") == "com.itorah.chavrusachat.tests"
    binaries = [app / "AI_Hanlin", bundle / "AI_HLYTests"]
    if (app / "AI_Hanlin.debug.dylib").is_file():
        binaries.append(app / "AI_Hanlin.debug.dylib")
    assert all(path.is_file() and path.stat().st_size > 0 for path in binaries)
    # AI_Hanlin's full original source is linked into the original application
    # package framework; the executable/debug dylib above is the App host shim.
    application_frameworks = list((app / "Frameworks").glob(
        "HanlinApplication_*_PackageProduct.framework"))
    assert len(application_frameworks) == 1, "Exactly one original HanlinApplication product is required"
    application_framework = application_frameworks[0]
    application_info_path = application_framework / "Info.plist"
    application_info = plistlib.loads(application_info_path.read_bytes())
    assert application_info.get("CFBundleIdentifier") == "source.HanlinApplication"
    assert application_info.get("CFBundlePackageType") == "FMWK"
    application_executable = application_info.get("CFBundleExecutable")
    assert application_executable == application_framework.stem
    application_binary = application_framework / application_executable
    assert application_binary.is_file() and application_binary.stat().st_size > 0
    resource_copies = []
    resource_bundle = resource_bundles.module_bundle(app, "AI_Hanlin", copies=resource_copies)
    resource = resource_bundle / "RuntimeHostResources.zip"
    assert resource.is_file() and original.sha(resource) == original.sha(REPO / "AI_HLY/RuntimeHostResources.zip")
    files = [info_path, test_info_path, resource, *binaries, application_info_path, application_binary]
    return {"configuration": "Debug", "target": "AI_HLYTests", "module": "AI_HLYTests",
            "testHost": str(host), "testBundle": str(bundle),
            "appBundleIdentifier": app_info["CFBundleIdentifier"],
            "testBundleIdentifier": test_info.get("CFBundleIdentifier"),
            "isUITestBundle": False, "unitHostEnvironment": "1",
            "originalSDKResourceBundles": resource_copies,
            "originalApplicationPackage": {
                "product": "HanlinApplication", "sourceTarget": "AI_Hanlin",
                "framework": str(application_framework),
                "bundleIdentifier": application_info["CFBundleIdentifier"],
                "executable": str(application_binary),
                "bytes": application_binary.stat().st_size},
            "productSHA256": {str(path): original.sha(path) for path in files}}

owned_sim = None
before = None
try:
    save()
    inventory = source_test_inventory()
    state["testSourceSHA256"] = inventory
    before = original.snapshot(phase, "before")
    state["sourceSnapshotSHA256"] = original.sha(phase / "before-sources.json")
    plan = json.loads(subprocess.check_output([
        "/Users/m1/.local/bin/mac-storage", "plan", "--workspace", str(REPO),
        "--project", "hanlin-ai", "--profile", args.managed_profile], text=True))
    original.write_json(phase / "managed-plan.json", plan)
    state["managedPlan"] = plan
    state["toolchain"] = subprocess.check_output(["xcodebuild", "-version"], text=True).strip()
    assert "Xcode 27.2" in state["toolchain"], "Exact binary-only Expo modules require the recorded Xcode27.2 toolchain"
    derived = pathlib.Path(plan["derived"])
    wrapper = ["/Users/m1/.local/bin/mac-storage", "build", "--workspace", str(REPO),
               "--project", "hanlin-ai", "--profile", args.managed_profile,
               "--need-gib", str(args.need_gib),
               "--margin-gib", str(args.margin_gib), "--"]
    flags = ["-only-testing:" + selector for selector in SELECTORS]
    if args.phase == "build":
        metadata.require_reuse(REPO, json.loads(args.metadata_facts.read_text()))
        canonical_packages = REPO / "build/SourcePackages"
        if not canonical_packages.exists():
            canonical_packages.symlink_to(plan["sources"], target_is_directory=True)
        assert canonical_packages.resolve() == pathlib.Path(plan["sources"]).resolve()
        # Restore the original cache/App runner's pinned A2UI preparation. Xcode27.2
        # can advertise build-tool outputs without scheduling their commands.
        command("a2ui-schemas", [sys.executable, "Scripts/CI/stage_a2ui_schemas.py",
            "--source-packages-path", plan["sources"], "--derived-data-path", plan["derived"],
            "--evidence", str(phase / "original-a2ui-schemas")], timeout=240)
        a2ui = json.loads((phase / "original-a2ui-schemas/result.json").read_text())
        assert a2ui["status"] == "ORIGINAL_GENERATOR_EXECUTED"
        assert a2ui["revision"] == "3ed9601862ecc78027e20ac80ad8b1b98a5d9079"
        assert set(a2ui["outputs"]) == {"A2UIJSON", "BasicCatalog"}
        for output in a2ui["outputs"].values():
            generated = pathlib.Path(output["path"]).resolve()
            assert generated.is_relative_to(derived.resolve()) and original.sha(generated) == output["sha256"]
        state["originalA2UIPreparation"] = a2ui
        state["originalA2UIPreparationScriptSHA256"] = original.sha(REPO / "Scripts/CI/stage_a2ui_schemas.py")
        save()
        existing = list((derived / "Build/Products").glob("AI_HLY_*.xctestrun"))
        if existing:
            preserved = phase / "prior-generated-descriptors"
            preserved.mkdir()
            for stale in existing:
                shutil.move(str(stale), preserved / stale.name)
            state["preservedPriorDescriptors"] = [str(p) for p in preserved.iterdir()]
            save()
        command("build-for-testing", wrapper + [
            "-project", "AI_HLY.xcodeproj", "-scheme", "AI_HLY", "-configuration", "Debug",
            "-destination", "generic/platform=iOS Simulator",
            "-resultBundlePath", str(phase / "AppBuild.xcresult"), "-jobs", "2",
            "-showBuildTimingSummary", "-skipPackagePluginValidation", "-skipMacroValidation",
            "-onlyUsePackageVersionsFromResolvedFile",
            *original.original_import_settings(), "IPHONEOS_DEPLOYMENT_TARGET=27.0",
            "ARCHS=arm64", "ONLY_ACTIVE_ARCH=YES",
            "SWIFT_ACTIVE_COMPILATION_CONDITIONS=$(inherited) HANLIN_TESTING",
            *flags, "build-for-testing"], timeout=3300)
        for output in a2ui["outputs"].values():
            assert original.sha(pathlib.Path(output["path"])) == output["sha256"], "Original A2UI generated bytes changed during BFT"
        manifests = list((derived / "Build/Products").glob("AI_HLY_*.xctestrun"))
        assert len(manifests) == 1, manifests
        manifest = manifests[0]
        state["unitHostIdentity"] = qualify_original_unit_host(manifest, derived)
        original.write_json(phase / "ORIGINAL-UNIT-HOST.json", state["unitHostIdentity"])
        shutil.copy2(manifest, phase / "current-generated.xctestrun")
        state["generatedXctestrun"] = {"path": str(manifest), "sha256": original.sha(manifest)}
        state["status"] = "BUILT_FOR_TESTING"
    else:
        build = json.loads((evidence / "build/receipt.json").read_text())
        assert build["status"] == "BUILT_FOR_TESTING" and build["source"] == args.source
        assert build["testSourceSHA256"] == inventory and build["managedPlan"] == plan
        build_inputs = json.loads((evidence / "build/after-sources.json").read_text())
        assert original.compare_sources(build_inputs, before, "test") == ([], [], False)
        manifest = pathlib.Path(build["generatedXctestrun"]["path"])
        assert original.sha(manifest) == build["generatedXctestrun"]["sha256"]
        for output in build["originalA2UIPreparation"]["outputs"].values():
            assert original.sha(pathlib.Path(output["path"])) == output["sha256"]
        state["originalA2UIPreparation"] = build["originalA2UIPreparation"]
        state["unitHostIdentity"] = qualify_original_unit_host(manifest, derived)
        assert state["unitHostIdentity"] == build["unitHostIdentity"], "Original App/unit products changed after BFT"
        original.write_json(phase / "ORIGINAL-UNIT-HOST.json", state["unitHostIdentity"])
        _, created = command("create-simulator", ["xcrun", "simctl", "create",
            "Hanlin-P0-Schemas-" + args.source[:8] + "-" + evidence.name,
            "com.apple.CoreSimulator.SimDeviceType.iPhone-18-Pro",
            args.runtime])
        owned_sim = created.read_text().strip()
        assert re.fullmatch(r"[A-Fa-f0-9]{8}(?:-[A-Fa-f0-9]{4}){3}-[A-Fa-f0-9]{12}", owned_sim)
        state["ownedSimulator"] = owned_sim
        save()
        command("boot-simulator", ["xcrun", "simctl", "boot", owned_sim])
        command("bootstatus", ["xcrun", "simctl", "bootstatus", owned_sim, "-b"], timeout=240)
        result = phase / "AppP0Schemas.xcresult"
        code, _ = command("test-without-building", wrapper + [
            "test-without-building", "-xctestrun", str(manifest),
            "-destination", "platform=iOS Simulator,id=" + owned_sim,
            "-resultBundlePath", str(result), "-parallel-testing-enabled", "NO",
            "-test-timeouts-enabled", "YES", "-maximum-test-execution-time-allowance", "300",
            *flags], timeout=700, check=False)
        _, result_log = command("test-results", ["xcrun", "xcresulttool", "get",
            "test-results", "tests", "--path", str(result), "--format", "json"])
        results = phase / "results.json"
        shutil.copy2(result_log, results)
        exact = verify_results(results)
        original.write_json(phase / "EXACT-INVOCATIONS.json", exact)
        state["exactAcceptance"] = exact
        state["testExitCode"] = code
        assert code == 0 and exact["status"] == "PASS", exact["errors"]
        state["status"] = "PASS"
except BaseException as error:
    state["status"] = "FAILED"
    state["error"] = str(error) or type(error).__name__
    raise
finally:
    if owned_sim:
        try:
            code, _ = command("shutdown-owned-simulator", ["xcrun", "simctl", "shutdown", owned_sim], check=False)
            state["simulatorShutdownExitCode"] = code
        except BaseException as error:
            state["simulatorShutdownError"] = str(error)
    try:
        after = original.snapshot(phase, "after")
        if before:
            changed, locks, unexpected = original.compare_sources(before, after, args.phase)
            state["changedSourcePaths"] = changed
            state["changedLockPaths"] = locks
            if unexpected:
                state["status"] = "FAILED"
                state["sourceMutationError"] = "Tracked source or locks changed during original native phase"
    except BaseException as error:
        state["status"] = "FAILED"
        state["sourceSnapshotError"] = str(error)
    state["finished_epoch"] = time.time()
    state["free_after"] = shutil.disk_usage("/System/Volumes/Data").free
    save()
    print(json.dumps({"status": state["status"], "source": args.source, "receipt": str(phase / "receipt.json"), "error": state.get("error")}), flush=True)
if state["status"] not in {"PASS", "BUILT_FOR_TESTING"}:
    raise SystemExit(1)
