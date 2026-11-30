"""Sixteen new pure controls; no Xcode, simulator, Git or subprocess work."""
from pathlib import Path
import contextlib
import copy
import datetime
import hashlib
import json
import os
import plistlib
import stat
import struct
import sys
import tempfile
import time
import types
import unittest
from unittest import mock

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "Scripts/ProductSplit"))
import paired_descriptor_products as subject
import paired_extra26 as original


def image(filetype=2, name=None, simulator=True):
    commands = [struct.pack("<IIIIII", 0x32, 24, 7 if simulator else 1, 0x1b0200, 0x1b0200, 0)]
    if name is not None:
        raw = name.encode() + b"\0"
        length = (24 + len(raw) + 7) & ~7
        commands.append(struct.pack("<IIIIII", 0xd, length, 24, 0, 0, 0) + raw + b"\0" * (length - 24 - len(raw)))
    body = b"".join(commands)
    return struct.pack("<IiiIIIII", 0xfeedfacf, 0x100000c, 0, filetype, len(commands), len(body), 0, 0) + body


def write(path, raw, mode=0o644):
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_bytes(raw)
    path.chmod(mode)


def plist(path, value):
    write(path, plistlib.dumps(value, fmt=plistlib.FMT_BINARY, sort_keys=False))


class Deadline:
    def remaining(self):
        return 12000


class Fixture:
    def __init__(self, base, version=1):
        self.base, self.root, self.derived, self.evidence = base, base / "source", base / "derived", base / "evidence"
        self.root.mkdir(); self.evidence.mkdir()
        self.products = self.derived / "Build/Products"
        self.debug = self.products / "Debug-iphonesimulator"
        self.debug.mkdir(parents=True)
        self.version = version
        source = ROOT / original.INVENTORY
        write(self.root / original.INVENTORY, source.read_bytes())
        self.scope = original.inventory(self.root)
        self.state = {"sha": "a" * 40, "simulator": "SYNTHETIC-OWNED-DEVICE",
                      "runtime": "com.apple.CoreSimulator.SimRuntime.iOS-27-2",
                      "requested_test_scope": "miniapp_complete_with_extra26", "test_scope": "miniapp_complete",
                      "simulator_runtime_selection": {"runtime_version": "27.2"},
                      "original_runtime_selectors": self.scope["originalPaired"]["miniapps"]["selectors"],
                      "selected_tests": self.scope["originalPaired"]["hanlin"]["selectors"]}
        self.runtime_bundle = base / "iOS 27.2.simruntime"
        self.runtime_root = self.runtime_bundle / "Contents/Resources/RuntimeRoot"
        self.platforms = base / "Xcode.app/Contents/Developer/Platforms"
        self.shared = self.platforms.parent.parent / "SharedFrameworks"
        self.shared.mkdir(parents=True)
        self.sdk = self.platforms / "iPhoneSimulator.platform/Developer/SDKs/iPhoneSimulator27.2.sdk"
        self.sdk.mkdir(parents=True)
        for sub in ("Library/Frameworks", "usr/lib"):
            p = self.platforms / "iPhoneSimulator.platform/Developer" / sub
            p.mkdir(parents=True)
            write(p / "fixture-resource", b"platform resource")
        plist(self.platforms / "iPhoneSimulator.platform/Info.plist", {"CFBundleIdentifier": "com.apple.platform.iphonesimulator"})
        plist(self.runtime_bundle / "Contents/Info.plist", {"CFBundleIdentifier": self.state["runtime"]})
        plist(self.runtime_root / "System/Library/CoreServices/SystemVersion.plist",
              {"ProductBuildVersion": "24B8117", "ProductVersion": "27.2"})
        plist(self.runtime_bundle / "Contents/Resources/profile.plist",
              {"defaultVersionString": "27.2", "platformIdentifier": "com.apple.platform.iphonesimulator", "supportedArchs": ["arm64"]})
        for name in subject.RUNTIME_IMAGES:
            write(self.runtime_root / name.lstrip("/"), image(6, name), 0o755)
        write(self.evidence / "runtimes.json", json.dumps({"runtimes": [{"identifier": self.state["runtime"],
              "version": "27.2", "buildversion": "24B8117", "isAvailable": True, "platform": "iOS",
              "bundlePath": str(self.runtime_bundle), "runtimeRoot": str(self.runtime_root),
              "supportedArchitectures": ["arm64"]}]}).encode())
        self.targets = {}
        self.descriptors = {}
        for family, scheme in subject.SCHEMES.items():
            profile = subject.FAMILIES[family]
            names = [profile["unit"], profile["ui"]]
            if family == "miniapps":
                names.append("HanlinMiniAppsBootstrapTests")
            refs = "".join('<TestableReference skipped="NO" parallelizable="' +
                           ('YES' if family == 'hanlin' and name == profile['unit'] else 'NO') + '"><BuildableReference '
                           'BlueprintName="' + name + '" BlueprintIdentifier="id-' + name + '" '
                           'ReferencedContainer="container:AI_HLY.xcodeproj"/></TestableReference>' for name in names)
            write(self.root / ("AI_HLY.xcodeproj/xcshareddata/xcschemes/" + scheme + ".xcscheme"),
                  ('<Scheme><TestAction buildConfiguration="Debug"><Testables>' + refs + '</Testables></TestAction></Scheme>').encode())
            app = self.debug / profile["app"]
            self.bundle(app, profile["app"].removesuffix(".app"), profile["bundle"])
            targets = []
            for ui in (False, True):
                name = profile["ui" if ui else "unit"]
                host = self.debug / (name + "-Runner.app") if ui else app
                if ui:
                    self.bundle(host, name + "-Runner", "fixture.runner." + name)
                bundle = host / "PlugIns" / (name + ".xctest") if ui else self.debug / (name + ".xctest")
                self.bundle(bundle, name, "fixture.tests." + name, 8)
                target = {"BlueprintName": name, "ProductModuleName": name,
                          "ParallelizationEnabled": family == "hanlin" and not ui,
                          "BlueprintProviderRelativePath": "AI_HLY.xcodeproj", "IsUITestBundle": ui,
                          "TestHostPath": "__TESTROOT__/Debug-iphonesimulator/" + host.name,
                          "TestBundlePath": ("__TESTHOST__/PlugIns/" + bundle.name) if ui else "__TESTROOT__/Debug-iphonesimulator/" + bundle.name,
                          "DependentProductPaths": list(dict.fromkeys(str(p) for p in (host, bundle, app))),
                          "TestingEnvironmentVariables": {"XCODE_SCHEME_NAME": scheme,
                            "DYLD_FRAMEWORK_PATH": "__TESTROOT__/Debug-iphonesimulator:__PLATFORMS__/iPhoneSimulator.platform/Developer/Library/Frameworks",
                            "DYLD_INSERT_LIBRARIES": "/usr/lib/libRPAC.dylib:" + str(self.runtime_root / "usr/lib/libMainThreadChecker.dylib")},
                          "EnvironmentVariables": {}, "DefaultTestExecutionTimeAllowance": 600,
                          "TestTimeoutsEnabled": False, "RunOrder": 2}
                if ui:
                    target["UITargetAppPath"] = "__TESTROOT__/Debug-iphonesimulator/" + app.name
                targets.append(target)
            if family == "miniapps":
                targets.append({"BlueprintName": "HanlinMiniAppsBootstrapTests", "UnselectedOpaqueMetadata": "retained only"})
            self.targets[family] = targets
            self.descriptors[family] = self.products / (scheme + ".xctestrun")
            self.write_descriptor(family)
        selected = {original.INVENTORY, *subject.additional_source_paths(self.root, self.scope)}
        for path in selected:
            if not (self.root / path).exists():
                write(self.root / path, ("synthetic source fixture: " + path).encode())
        self.inputs = {"source": {"head": self.state["sha"], "selectedInputs": {
                          p: hashlib.sha256((self.root / p).read_bytes()).hexdigest() for p in sorted(selected)}},
                       "toolchain": {"sdk": str(self.sdk) + "\n", "xcode": "synthetic27.2", "swift": "synthetic"}}
        self.routes = None

    def bundle(self, path, executable, identifier, filetype=2):
        plist(path / "Info.plist", {"CFBundleExecutable": executable, "CFBundleIdentifier": identifier})
        write(path / executable, image(filetype), 0o755)
        write(path / "resource.txt", ("resource:" + identifier).encode())

    def write_descriptor(self, family):
        targets = self.targets[family]
        if self.version == 1:
            document = {target["BlueprintName"]: target for target in targets}
        else:
            document = {"__xctestrun_metadata__": {"FormatVersion": 2},
                        "TestPlan": {"Name": "generated-original-scheme", "IsDefault": True},
                        "TestConfigurations": [{"Name": "Default", "TestTargets": targets}],
                        "CodeCoverageBuildableInfos": []}
        plist(self.descriptors[family], document)

    def begin(self, limits=None):
        self.routes = subject.begin_build_binding(self.root, self.derived, self.evidence, self.state,
                                                  self.scope, self.inputs, Deadline(), limits)
        return self.routes

    def build(self, family):
        return {"status": "completed", "completion_recorded": True, "exit": 0, "observed_returncode": 0,
                "runner_pid": os.getpid(), "timeout": 3600 if family == "miniapps" else 1800,
                "retainedOutput": {"path": "synthetic-closed-build-log", "bytes": 0, "sha256": hashlib.sha256(b"").hexdigest()},
                "argv": ["xcodebuild", "-project", "AI_HLY.xcodeproj", "-destination", "platform=iOS Simulator,id=" + self.state["simulator"],
                         "-parallel-testing-enabled", "NO",
                         "-derivedDataPath", str(self.derived), "-scheme", subject.SCHEMES[family], "build-for-testing"]}

    def seal(self):
        routes = self.routes or self.begin()
        for family in subject.SCHEMES:
            routes.record_build(family, self.build(family))
        before = routes.seal(original.resolve_descriptor(self.derived))
        return routes, before

    def argv(self, phase):
        family = subject.PHASES[phase][0]
        argv = ["xcodebuild", "-project", "AI_HLY.xcodeproj", "-destination", "platform=iOS Simulator,id=" + self.state["simulator"],
                "-parallel-testing-enabled", "NO", "-derivedDataPath", str(self.derived), "-scheme", subject.SCHEMES[family],
                "test-without-building", "-resultBundlePath", str(self.evidence / (phase + ".xcresult"))]
        if phase == "paired29":
            argv += ["-test-timeouts-enabled", "YES", "-maximum-test-execution-time-allowance", "600"]
        selectors = self.scope["selectors"] if phase == "extra26" else self.scope["originalPaired"][family]["selectors"]
        argv += ["-only-testing:" + value for value in selectors]
        if phase == "extra26":
            argv = subject.descriptor_argv(argv, str(self.descriptors[family]), subject.SCHEMES[family], selectors)
        return argv

    def close(self, phase, result=None):
        argv = self.routes.admit(phase, self.argv(phase), self.state)
        native = {"status": "completed", "completion_recorded": True, "exit": 0,
                  "argv": argv, "command_id": "synthetic-" + phase} if result is None else result
        self.routes.finish(phase, native)
        self.routes.require_closed(phase)
        return argv


@contextlib.contextmanager
def fixture(version=1):
    with tempfile.TemporaryDirectory(prefix="original54-pure-") as temporary:
        with mock.patch.dict(os.environ, {"GITHUB_RUN_ID": "1", "GITHUB_RUN_ATTEMPT": "1",
                     "GITHUB_SHA": "a" * 40, "RUNNER_NAME": "pure-fixture"}, clear=True), \
             mock.patch.object(subject.platform, "machine", return_value="arm64"):
            yield Fixture(Path(temporary), version)


class DescriptorProductControls(unittest.TestCase):
    def test_valid_v1_three_original_phase_bindings(self):
        with fixture() as f:
            routes, _ = f.seal()
            for phase in ("runtime25", "paired29"):
                actual = f.close(phase)
                self.assertEqual([p[14:] for p in actual if p.startswith("-only-testing:")], routes.expected_selectors(phase))
            f.state["original54_job_budget"] = {"status": "ORIGINAL54_COMPLETED_WITHIN_ORIGINAL_JOB_BUDGET"}
            original_argv = f.argv("extra26")
            self.assertEqual(f.close("extra26"), original_argv)
            self.assertEqual([routes.phases[p]["requestedTimeout"] for p in routes.phases], [2400, 2100, 2400])
            self.assertEqual(len(f.scope["originalPaired"]["miniapps"]["exactMethods"]), 25)
            self.assertEqual(len(f.scope["originalPaired"]["hanlin"]["exactMethods"]), 29)
            self.assertEqual(sum(r["expectedInvocations"] for r in f.scope["exactMethods"]), 26)

    def test_valid_v2_single_configuration_preserves_raw_settings(self):
        with fixture(2) as f:
            for target in f.targets["miniapps"][:2]:
                target["EnvironmentVariables"] = {"EMPTY": "", "TEXT": "אבג"}
                target["CommandLineArguments"] = ["--literal", "two words"]
            f.write_descriptor("miniapps")
            original_bytes = f.descriptors["miniapps"].read_bytes()
            routes, _ = f.seal()
            selected = routes.snapshot["targets"]["miniapps"]["HanlinMiniAppsTests"]["raw"]
            self.assertEqual(selected["EnvironmentVariables"], {"EMPTY": "", "TEXT": "אבג"})
            self.assertEqual(selected["CommandLineArguments"], ["--literal", "two words"])
            self.assertEqual(f.descriptors["miniapps"].read_bytes(), original_bytes)
            self.assertEqual(len(routes.builds["miniapps"]["descriptor"]["parsed"]["targets"]), 3)
            policy = routes.snapshot["targets"]["hanlin"]["AI_HLYTests"]["parallelPolicy"]
            self.assertEqual(policy, {"scheme": "YES", "descriptorPresent": True,
                                      "descriptor": True, "originalCommandOverride": "NO"})
            encoded = subject.encoded({"data": b"\0\xff", "date": datetime.datetime(2026, 11, 30)})
            self.assertIn(b'"$plistType":"data"', encoded)

    def test_ambiguous_descriptor_configuration_or_target_rejects(self):
        cases = [lambda d: d["__xctestrun_metadata__"].update(FormatVersion=3),
                 lambda d: d["TestConfigurations"].append(copy.deepcopy(d["TestConfigurations"][0])),
                 lambda d: d["TestConfigurations"][0]["TestTargets"].append(copy.deepcopy(d["TestConfigurations"][0]["TestTargets"][0])),
                 lambda d: d["TestConfigurations"][0].update(IsEnabled=False)]
        for change in cases:
            with self.subTest(change=cases.index(change)), fixture(2) as f:
                value = plistlib.loads(f.descriptors["miniapps"].read_bytes()); change(value)
                with self.assertRaises(RuntimeError):
                    subject.parse_descriptor(plistlib.dumps(value))
        with fixture() as f:
            f.begin()
            write(f.products / "another.xctestrun", f.descriptors["miniapps"].read_bytes())
            with self.assertRaisesRegex(RuntimeError, "ambiguous"):
                f.routes.record_build("miniapps", f.build("miniapps"))

    def test_wrong_or_unattributed_build_receipt_rejects(self):
        for key, value in (("exit", 65), ("runner_pid", -1), ("completion_recorded", False), ("timeout", 3601), ("retainedOutput", None)):
            with self.subTest(key=key), fixture() as f:
                f.begin(); receipt = f.build("miniapps"); receipt[key] = value
                with self.assertRaises(RuntimeError): f.routes.record_build("miniapps", receipt)
        for token, value in (("-scheme", "AI_HLY"), ("-derivedDataPath", "/other"), ("-destination", "platform=iOS Simulator,id=OTHER"),
                             ("-parallel-testing-enabled", "YES")):
            with self.subTest(token=token), fixture() as f:
                f.begin(); receipt = f.build("miniapps"); receipt["argv"][receipt["argv"].index(token) + 1] = value
                with self.assertRaises(RuntimeError): f.routes.record_build("miniapps", receipt)
        with fixture() as f:
            f.begin(); os.environ["GITHUB_RUN_ATTEMPT"] = "2"
            with self.assertRaises(RuntimeError): f.routes.record_build("miniapps", f.build("miniapps"))

    def test_missing_or_misbound_ui_products_rejects(self):
        for kind in ("runner", "test", "appIdentity", "testExecutable", "platform"):
            with self.subTest(kind=kind), fixture() as f:
                ui = f.debug / "HanlinMiniAppsUITests-Runner.app"
                tests = ui / "PlugIns/HanlinMiniAppsUITests.xctest"
                if kind == "runner": (ui / "HanlinMiniAppsUITests-Runner").unlink()
                elif kind == "test": (tests / "Info.plist").unlink()
                elif kind == "appIdentity": plist(f.debug / "HanlinMiniApps.app/Info.plist", {"CFBundleExecutable": "HanlinMiniApps", "CFBundleIdentifier": "wrong"})
                elif kind == "testExecutable": plist(tests / "Info.plist", {"CFBundleExecutable": "other", "CFBundleIdentifier": "fixture"})
                else: write(ui / "HanlinMiniAppsUITests-Runner", image(simulator=False), 0o755)
                with self.assertRaises((RuntimeError, OSError)): f.seal()

    def test_path_macros_and_external_dependencies_are_exact(self):
        with fixture() as f:
            routes, _ = f.seal()
            target = routes.snapshot["targets"]["miniapps"]["HanlinMiniAppsTests"]
            rpac = [p for p in target["environmentPaths"] if p.get("installName") == "/usr/lib/libRPAC.dylib"]
            self.assertEqual(len(rpac), 1)
            self.assertEqual(rpac[0]["physical"], str(f.runtime_root / "usr/lib/libRPAC.dylib"))
            self.assertNotEqual(rpac[0]["physical"], "/usr/lib/libRPAC.dylib")
        for value in ("__UNKNOWN__/bad", "__TESTROOT__/../escape", "/usr/lib/unqualified.dylib"):
            with self.subTest(value=value), fixture() as f:
                f.targets["miniapps"][0]["TestingEnvironmentVariables"]["DYLD_INSERT_LIBRARIES"] = value
                f.write_descriptor("miniapps")
                with self.assertRaises((RuntimeError, OSError)): f.seal()
        with fixture() as f:
            write(f.runtime_root / "usr/lib/libRPAC.dylib", image(6, "/usr/lib/wrong.dylib"), 0o755)
            with self.assertRaisesRegex(RuntimeError, "install name"): f.seal()
        with fixture() as f:
            (f.runtime_root / "usr/lib/libRPAC.dylib").unlink()
            with self.assertRaises((RuntimeError, OSError)): f.seal()
        with fixture() as f:
            raw = bytearray(image(6, "/usr/lib/libRPAC.dylib"))
            struct.pack_into("<I", raw, 24, 0x80000000)
            write(f.runtime_root / "usr/lib/libRPAC.dylib", bytes(raw), 0o755)
            with self.assertRaisesRegex(RuntimeError, "shared-cache profile"): f.seal()

    def test_links_cycles_and_aliases_are_not_silently_followed(self):
        for target in ("missing", "cycle", "/etc/passwd"):
            with self.subTest(target=target), tempfile.TemporaryDirectory() as t:
                root = Path(t); (root / "cycle").symlink_to(target)
                scan = subject.Snapshot([root], subject.Guard(lambda: 10))
                with self.assertRaises((RuntimeError, OSError)): scan.add(root)
        with tempfile.TemporaryDirectory() as t:
            root = Path(t); write(root / "real", b"content"); (root / "alias").symlink_to("real")
            scan = subject.Snapshot([root], subject.Guard(lambda: 10)); scan.add(root)
            self.assertEqual(scan.rows[str(root / "alias")]["link"], "real")
            self.assertEqual(scan.rows[str(root / "real")]["sha256"], hashlib.sha256(b"content").hexdigest())
            before = root / "real"; actual_read = subject.os.read; changed = []
            def replace_after_read(fd, amount):
                data = actual_read(fd, amount)
                if not changed and os.fstat(fd).st_ino == before.stat().st_ino:
                    changed.append(True); before.rename(root / "old"); write(before, b"replacement")
                return data
            with mock.patch.object(subject.os, "read", side_effect=replace_after_read):
                with self.assertRaises(RuntimeError): subject.read_file(before, subject.Guard(lambda: 10))

    def test_content_and_stable_native_identity_changes_reject(self):
        with tempfile.TemporaryDirectory() as t:
            path = Path(t) / "file"; write(path, b"content"); before = path.stat(); actual = os.fstat
            fields = ("st_dev", "st_ino", "st_mode", "st_uid", "st_gid", "st_nlink", "st_size", "st_mtime_ns", "st_ctime_ns")
            for field in fields:
                def changed(fd, field=field):
                    row = actual(fd)
                    if row.st_ino != before.st_ino: return row
                    values = {name: getattr(row, name) for name in fields}; values[field] += 1
                    return types.SimpleNamespace(**values)
                with self.subTest(field=field), mock.patch.object(subject.os, "fstat", side_effect=changed):
                    with self.assertRaises(RuntimeError): subject.read_file(path, subject.Guard(lambda: 10))
            atime = types.SimpleNamespace(**{name: getattr(before, name) for name in fields}, st_atime_ns=before.st_atime_ns + 1)
            self.assertEqual(subject.stable_identity(before), subject.stable_identity(atime))
        with fixture() as f:
            routes, _ = f.seal(); write(f.debug / "HanlinMiniApps.app/resource.txt", b"changed")
            with self.assertRaises(RuntimeError): routes.current_projection()

    def test_directory_membership_changes_reject(self):
        for mode in ("add", "remove", "fifo"):
            with self.subTest(mode=mode), fixture() as f:
                routes, _ = f.seal()
                resource = f.debug / "HanlinMiniApps.app/resource.txt"
                if mode == "add": write(resource.with_name("new"), b"new")
                elif mode == "remove": resource.unlink()
                else: os.mkfifo(resource.with_name("pipe"))
                with self.assertRaises((RuntimeError, OSError)): routes.current_projection()

    def test_environment_configuration_and_scope_changes_reject(self):
        for key, value in (("SkipTestIdentifiers", ["Class/test"]), ("OnlyTestIdentifiers", ["Class/test"]),
                           ("ParallelizationEnabled", True), ("InProcessParallelizationEnabled", True),
                           ("TestExecutionOrdering", "random"), ("TestRepetitionCount", 2)):
            with self.subTest(key=key), fixture() as f:
                f.targets["miniapps"][0][key] = value; f.write_descriptor("miniapps")
                with self.assertRaises(RuntimeError): f.seal()
        with fixture() as f:
            routes, _ = f.seal(); os.environ["NEW_EMPTY_OVERRIDE"] = ""
            with self.assertRaisesRegex(RuntimeError, "environment"): routes.current_projection()
        with fixture() as f:
            routes, _ = f.seal(); f.state["sha"] = "b" * 40
            with self.assertRaises(RuntimeError): routes.admit("runtime25", f.argv("runtime25"), f.state)

    def test_whole_command_inverse_and_old_budgets_are_exact(self):
        with fixture() as f:
            for phase in ("runtime25", "paired29"):
                original_argv = f.argv(phase); family, budget = subject.PHASES[phase]
                result = subject.descriptor_argv(original_argv, str(f.descriptors[family]), subject.SCHEMES[family],
                                                f.scope["originalPaired"][family]["selectors"])
                expected = list(original_argv); index = expected.index("-project")
                expected[index:index+2] = ["-xctestrun", str(f.descriptors[family])]
                index = expected.index("-scheme"); del expected[index:index+2]
                self.assertEqual(result, expected)
                self.assertEqual(budget, 2400 if phase == "runtime25" else 2100)
                wrong = list(original_argv); wrong[-1] += "Changed"
                with self.assertRaises(RuntimeError): subject.descriptor_argv(wrong, str(f.descriptors[family]), subject.SCHEMES[family], f.scope["originalPaired"][family]["selectors"])
            extra = f.argv("extra26")
            self.assertEqual(subject.descriptor_argv(extra, str(f.descriptors["miniapps"]), "HanlinMiniApps", f.scope["selectors"], True), extra)
            self.assertEqual((original.DEADLINE_SECONDS, original.ORIGINAL54_JOB_SECONDS,
                              original.ADMISSION_FREE_BYTES, original.CONTINUOUS_FREE_BYTES), (2400, 12600, 3000000000, 1073741824))

    def test_unit_projection_matches_existing_snapshot(self):
        with fixture() as f:
            app = f.debug / "HanlinMiniApps.app"
            (app / "resource-alias").symlink_to("resource.txt")
            (app / "Resources").mkdir(); write(app / "Resources/data", b"original data")
            (app / "ResourceLink").symlink_to("Resources")
            routes, before = f.seal()
            self.assertEqual(before, original.product_snapshot(f.derived))
            self.assertEqual(subject.legacy_unit_projection(routes.snapshot, original.resolve_descriptor(f.derived)), before)

    def test_precondition_and_primary_failure_boundaries_are_preserved(self):
        execute = mock.Mock()
        with self.assertRaises(RuntimeError): original.admit_and_execute({"original54": {}, "commands": {}}, execute)
        execute.assert_not_called()
        # The actual Completion consumer passes this smaller source scope and
        # must not import or require the mixed-descriptor helper by default.
        scope = {"exactMethods": [{"sourceFile": "completion.swift"}], "currentSourcePaths": ["completion.py"]}
        calls = []
        def fake_git(argv, timeout):
            calls.append((argv, timeout))
            if argv[3:] == ["rev-parse", "HEAD"]: return b"a" * 40 + b"\n"
            return b""
        with mock.patch.object(original.subprocess, "check_output", side_effect=fake_git), \
             mock.patch.object(original, "sha256", return_value="f" * 64), \
             mock.patch.object(subject, "additional_source_paths", return_value={"descriptor-only.py"}) as extra:
            with mock.patch.dict(sys.modules, {"paired_descriptor_products": None}):
                legacy = original.source_snapshot(Path("/synthetic-source"), scope)
            extra.assert_not_called()
            expected = {"completion.swift", "completion.py", "Scripts/ProductSplit/run_paired_acceptance.py",
                        "Scripts/ProductSplit/paired_extra26.py", "Scripts/CI/verify_selected_tests.py",
                        "AI_HLY.xcodeproj/project.pbxproj", "HanlinMiniAppsApp/HanlinMiniApps.entitlements",
                        "AI_HLY/AI_HLY.entitlements", original.INVENTORY}
            self.assertEqual(set(legacy["selectedInputs"]), expected)
            self.assertEqual([argv[3:] for argv, _ in calls], [["rev-parse", "HEAD"],
                ["diff", "--binary", "--no-ext-diff", "HEAD", "--"],
                ["ls-files", "--others", "--exclude-standard", "-z"], ["ls-files", "--stage", "-z"]])
            self.assertTrue(all(timeout == 120 for _, timeout in calls))
            enabled = original.source_snapshot(Path("/synthetic-source"), scope, descriptor_closure=True)
            extra.assert_called_once()
            self.assertEqual(set(enabled["selectedInputs"]), expected | {"descriptor-only.py"})
        with fixture() as f:
            routes, _ = f.seal(); routes.admit("runtime25", f.argv("runtime25"), f.state)
            primary = RuntimeError("original native failure")
            with mock.patch.object(routes, "current_projection", side_effect=OSError("secondary closure failure")):
                row = subject.finish_original_phase(routes, "runtime25", primary_error=primary)
            self.assertEqual(row["primaryError"]["message"], str(primary))
            self.assertEqual(row["closure"]["error"], "secondary closure failure")
            self.assertFalse(row["nativePassed"])
            with self.assertRaises(RuntimeError): routes.require_closed("runtime25")

    def test_post_phase_mutation_blocks_the_next_phase(self):
        with fixture() as f:
            routes, _ = f.seal(); actual = routes.admit("runtime25", f.argv("runtime25"), f.state)
            write(f.debug / "HanlinMiniApps.app/resource.txt", b"mutation after simulated native")
            raw_result = {"status": "completed", "completion_recorded": True, "exit": 0, "argv": actual}
            row = routes.finish("runtime25", raw_result)
            self.assertEqual(row["commandResult"], raw_result)
            self.assertEqual(row["closure"]["status"], "FAILED")
            with self.assertRaises(RuntimeError): routes.admit("paired29", f.argv("paired29"), f.state)
            self.assertNotIn("paired29", routes.phases)

    def test_new_guard_limits_do_not_extend_original_deadlines(self):
        now = [0.0]; remaining = lambda: 5.0 - now[0]
        guard = subject.Guard(remaining, clock=lambda: now[0])
        self.assertEqual(guard.end, 5.0); now[0] = 5.0
        with self.assertRaises(RuntimeError): guard.check()
        with self.assertRaises(RuntimeError): subject.Guard(lambda: 0)
        with self.assertRaises(RuntimeError): subject.Guard(lambda: float("nan"))
        with tempfile.TemporaryDirectory() as t:
            root = Path(t); write(root / "file", b"longer than four")
            limits = dict(subject.LIMITS, nodes=1)
            with self.assertRaises(RuntimeError): subject.Snapshot([root], subject.Guard(lambda: 10, limits)).add(root)
            with self.assertRaises(RuntimeError): subject.read_file(root / "file", subject.Guard(lambda: 10), 4)
        with fixture() as f:
            with self.assertRaises(RuntimeError): f.begin(dict(subject.LIMITS, evidenceBytes=64))
            self.assertFalse(any(name.name.endswith("-before.json") for name in (f.evidence / "original54-descriptor-closure").iterdir()))

    def test_qualification_is_read_only_for_original_inputs(self):
        with fixture() as f:
            def snapshot():
                rows = {}
                for root in (f.root, f.derived, f.runtime_bundle, f.platforms, f.shared):
                    for path in [root, *sorted(root.rglob("*"))]:
                        st = path.lstat()
                        rows[str(path)] = [subject.stable_identity(st),
                            hashlib.sha256(path.read_bytes()).hexdigest() if stat.S_ISREG(st.st_mode) else None]
                return rows
            before = snapshot(); routes, _ = f.seal(); f.close("runtime25")
            self.assertEqual(snapshot(), before)
            self.assertTrue(routes.records)
            self.assertTrue(all(Path(row["path"]).is_relative_to(f.evidence / "original54-descriptor-closure") for row in routes.records.values()))
            with self.assertRaises(RuntimeError): routes.write("before-build.json.gz", {})


if __name__ == "__main__":
    unittest.main(verbosity=2)
