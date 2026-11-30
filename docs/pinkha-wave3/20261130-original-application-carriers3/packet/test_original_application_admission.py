"""Three new pure carrier-admission boundaries; no Swift/runtime acceptance."""
import ast
import hashlib
import json
import os
from pathlib import Path
import unittest
from urllib.parse import unquote, urlparse


def selected_definitions(path, names, namespace):
    raw = path.read_bytes()
    tree = ast.parse(raw, filename=str(path))
    definitions = [node for node in tree.body if isinstance(node, ast.FunctionDef) and node.name in names]
    if {node.name for node in definitions} != set(names):
        raise AssertionError("The exact new function selection is incomplete")
    module = ast.Module(body=definitions, type_ignores=[])
    exec(compile(module, str(path), "exec"), namespace)


def encoded(value):
    return (json.dumps(value, sort_keys=True) + "\n").encode()


def reference(raw):
    return {"path": "/synthetic-admission-input", "bytes": len(raw), "sha256": hashlib.sha256(raw).hexdigest()}


class OriginalApplicationAdmissionTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        root = Path(os.environ["APPLICATION_ADMISSION_INPUT"])
        manifest = json.loads((root / "source-inputs.json").read_bytes())
        for leaf, expected in manifest["files"].items():
            raw = (root / leaf).read_bytes()
            if len(raw) != expected["bytes"] or hashlib.sha256(raw).hexdigest() != expected["sha256"]:
                raise AssertionError("A new boundary input differs")
        cls.ns = {"json": json, "hashlib": hashlib, "urlparse": urlparse, "unquote": unquote}
        selected_definitions(root / "original_application_test_hooks.py",
            ["require", "sha", "observed_method_outcomes", "exact_passed_selectors", "exact_enumerated_selectors"], cls.ns)
        cls.old = "AI_HLYTests/HanlinOriginalStoreWriterTests/writeOriginal4fSchemaToDisk"
        cls.native = "AI_HLYTests/HanlinUnifiedHostServicesE2ETests/nativeScriptActionDeclarationsPreserveRegisteredJavaScriptState"
        cls.app = "AI_HLYTests/ProviderModelCatalogTests/originalAgentPresetKeepsWireProviderAndRefusesChangedPersonality"
        cls.roles = ("producer", "capture", "testResult", "unitAdmission", "testCommand", "testLog",
                     "xcresultTests", "sourceBeforeTest", "sourceAfterTest", "resolvedLock")
        cls.ns.update(OLD="4f1be30b4ee52e1d7836eea87464cf082382a4bf", ROLES=cls.roles,
                      DISK_METHODS={"old-writer": cls.old})
        selected_definitions(root / "original_store_transport.py", ["bound", "check_old_roles"], cls.ns)

    def nodes(self, selectors, result="Passed"):
        return encoded({"testNodes": [{"nodeType": "Test Suite", "children": [
            {"nodeType": "Test Case", "nodeIdentifierURL": "test://com.apple.xcode/" + name + "()", "result": result}
            for name in selectors]}]})

    def test_compiled_identifier_observation_requires_exact_original_methods(self):
        methods = [self.app, self.native]
        raw = ("\n".join(name + "()" for name in methods) + "\n").encode()
        value = self.ns["exact_enumerated_selectors"](raw, methods)
        self.assertEqual(value["testsExecuted"], 0)
        self.assertEqual([row["selector"] for row in value["rows"]], methods)
        bad = [raw.replace(b"HanlinUnifiedHostServicesE2ETests", b"AReplacementSuite"),
               raw + (self.native + "\n").encode(), raw.split(b"\n", 1)[0] + b"\n", raw + b"unexpected header\n"]
        for candidate in bad:
            with self.subTest(candidate=candidate):
                with self.assertRaises(ValueError):
                    self.ns["exact_enumerated_selectors"](candidate, methods)

    def test_original_result_leaves_keep_failure_and_scope_distinct(self):
        methods = [self.app, self.native]
        self.assertEqual(self.ns["exact_passed_selectors"](self.nodes(methods), methods)["count"], 2)
        failed = self.nodes(methods, "Failed")
        observed = self.ns["observed_method_outcomes"](failed, methods)
        self.assertEqual([row["result"] for row in observed["cases"]], ["Failed", "Failed"])
        for candidate in [failed, self.nodes(methods, "Skipped"), self.nodes([self.app, self.app]),
                          self.nodes([self.app]), self.nodes(methods + [self.old])]:
            with self.assertRaises(ValueError):
                self.ns["exact_passed_selectors"](candidate, methods)

    def test_old_store_origin_requires_closed_original_writer_and_unchanged_source(self):
        expected = {"sourceCommit": "1" * 40, "runID": "123", "runAttempt": "1"}
        log, source, lock = b"synthetic original log\n", b"synthetic identical effective source\n", b"synthetic whole lock\n"
        nodes = self.nodes([self.old])
        command = {"argv": ["xcodebuild", "test-without-building", "-only-testing:" + self.old],
                   "exitCode": 0, "closed": True, "descendantClosure": {"closed": True, "failures": []},
                   "original": reference(log)}
        admission = {"status": "ADMITTED_NOT_EXECUTED", "context": {
            "source_sha": expected["sourceCommit"], "run_id": "123", "run_attempt": "1", "selectors": [self.old]},
            "products": {"host_path": "Debug-iphonesimulator/AI_Hanlin.app"}}
        admission_raw = encoded(admission)
        result = {"phase": "old-writer", "status": "PASSED_REQUIRES_SOURCE_AND_CLOSURE", "selectors": [self.old],
                  "originalCommand": command, "originalXCResultTests": reference(nodes),
                  "methodResults": self.ns["exact_passed_selectors"](nodes, [self.old]),
                  "originalUnitAdmission": reference(admission_raw)}
        capture = {"status": "CLOSED_CAPTURE_REQUIRES_ORIGINAL_OWNER_ACCEPTANCE", "phase": "old-writer",
                   "process": {"absence": "ESRCH", "signalsSent": []}}
        producer = {"schema": "hanlin-original-application-model-acceptance-v1", "status": "PASS_ORIGINAL_APPLICATION_OLD_WRITER",
            "productionSource": {"commit": self.ns["OLD"]}, "source": {"commit": expected["sourceCommit"]},
            "runID": "123", "runAttempt": "1", "knownDirectGroupsClosed": True, "witnessedDescendantsClosed": True,
            "cleanupFailures": [], "simulatorCleanup": {"status": "DELETED"}, "sourceBeforeTest": reference(source),
            "sourceAfterTest": reference(source), "resolvedLock": reference(lock),
            "focusedMethodsExecuted": [self.old], "acceptedSuitesReplayed": []}
        values = {"producer": encoded(producer), "capture": encoded(capture), "testResult": encoded(result),
                  "unitAdmission": admission_raw, "testCommand": encoded(command), "testLog": log,
                  "xcresultTests": nodes, "sourceBeforeTest": source, "sourceAfterTest": source, "resolvedLock": lock}
        self.ns["check_old_roles"](values, expected)
        for field, update in [("producer", {**producer, "witnessedDescendantsClosed": False}),
                              ("producer", {**producer, "productionSource": {"commit": "2" * 40}}),
                              ("capture", {**capture, "process": {"absence": "EPERM", "signalsSent": []}}),
                              ("capture", {**capture, "process": {"absence": "ESRCH", "signalsSent": [15]}}),
                              ("testCommand", {**command, "closed": False})]:
            with self.subTest(field=field, update=update):
                with self.assertRaises(ValueError):
                    self.ns["check_old_roles"]({**values, field: encoded(update)}, expected)
        with self.assertRaises(ValueError):
            self.ns["check_old_roles"]({**values, "sourceAfterTest": b"changed\n"}, expected)


if __name__ == "__main__":
    unittest.main()
