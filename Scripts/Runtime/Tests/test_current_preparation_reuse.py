"""One new regression for exact parent/base separation, not an acceptance replay."""
import copy
import json
import unittest

from Scripts.Runtime.current_preparation_reuse import join_prepared_source

FIXTURE = json.loads(r'''{"failedSDKAdmissionCommit":"e77ccaa7b534d87d6ea77d9ea4fc9072bc79b815","sourceBaseCommit":"e1d649ead2b081b8051b547822c79fa0d7acc770","sourceBaseTree":"746ec347c93030f95ed43920cb274d03f1343e28","shippingCommit":"0bc7c8add68c3ba2781672f881ddea74f3738416","shippingTree":"f079283567bae65834a9dd4a23c0dab99b7511bb","preparationEvidenceReuse":{"source":{"commit":"5fa883b7437fb05fbea843b26322c1a37872fa89","currentLifetimeCommit":"025bb01c6fc83bb62616999e59525dc0285600ab","currentLifetimeTree":"ddc740836d521f146904c625d6fb13c484cacbe6","failedPreparationCommit":"2aeabcff4035ae1c2b2171a884e977faea7005c5","failedPreparationTree":"a9a6dcd11a25e09175d1b3592abbf0b46eee50d0","failedRegressionCommit":"956f499481e97c292242e9ecd103ef8d239985ed","failedRegressionTree":"e8a1fa7d9125f5c1366c49c82bbc8835c7b53c69","failedSDKAdmissionTree":"48cfcd2cdde3ffae06b6197e08e22c85b626c589","parent":"e77ccaa7b534d87d6ea77d9ea4fc9072bc79b815","pr23Commit":"c1f3941f96b20a465b43a5e24b9ac75be2506e6e","pr23Tree":"52fe4d00ff7dec5fe538d79630a72828eaf97053","previousRouteCommit":"012f11647d6a3d67cbeefdfc0f40a2d9357a0407","previousRouteTree":"412c4f2f17f23b0d1a2e943d916f83c622129311","schemaRouteCommit":"927d3f77c7844a2d0ab822ca9607d927c59bda23","schemaRouteTree":"83cae3d07bcabbeccd8849fa560fde8a4223e95b","shippingCommit":"0bc7c8add68c3ba2781672f881ddea74f3738416","shippingParents":["1cc4ec3d8035798de15473251f1b867430864efe","b9992972a5d384db299da53a20eb2d52c0608b16"],"shippingTree":"f079283567bae65834a9dd4a23c0dab99b7511bb","sourceBaseCommit":"e1d649ead2b081b8051b547822c79fa0d7acc770","sourceBaseParents":["025bb01c6fc83bb62616999e59525dc0285600ab","c1f3941f96b20a465b43a5e24b9ac75be2506e6e"],"sourceBaseTree":"746ec347c93030f95ed43920cb274d03f1343e28","tree":"5a61e90a0f796bdf689f38d9bc2aaa117ab899fd"},"origin":{"repository":"davidpovarsky/hanlin-ai","runID":"46312010544","runAttempt":"1","jobID":141500298979,"sourceCommit":"5fa883b7437fb05fbea843b26322c1a37872fa89","sourceTree":"5a61e90a0f796bdf689f38d9bc2aaa117ab899fd","immediateParent":"e77ccaa7b534d87d6ea77d9ea4fc9072bc79b815","overall":"FAIL","lifetime":"NOT_RUN"}}}''')


class CurrentPreparationSourceTests(unittest.TestCase):
    def test_parent_and_source_baseline_are_distinct_authenticated_fields(self):
        value = copy.deepcopy(FIXTURE)
        historical = copy.deepcopy(value["preparationEvidenceReuse"]["source"])
        current = copy.deepcopy(historical)
        head = "c" * 40
        current.update(commit=head, tree="d" * 40,
            parent=value["preparationEvidenceReuse"]["origin"]["sourceCommit"],
            failedLifetimeTree=value["preparationEvidenceReuse"]["origin"]["sourceTree"],
            failedSDKAdmissionCommit=historical["parent"])
        original = copy.deepcopy((current, historical, value))
        self.assertNotEqual(historical["parent"], value["sourceBaseCommit"])
        self.assertNotEqual(current["parent"], value["sourceBaseCommit"])
        join_prepared_source(current, historical, value, head)
        self.assertEqual((current, historical, value), original)
        for field in ("commit", "parent", "failedLifetimeTree", "failedSDKAdmissionCommit",
                      "failedSDKAdmissionTree", "sourceBaseCommit", "sourceBaseTree",
                      "shippingCommit", "shippingTree", "schemaRouteCommit", "previousRouteTree"):
            changed = copy.deepcopy(current)
            changed[field] = "0" * len(changed[field])
            with self.subTest(field=field), self.assertRaises(ValueError):
                join_prepared_source(changed, historical, value, head)
        for field in ("sourceBaseParents", "shippingParents"):
            changed = copy.deepcopy(current)
            changed[field] = list(reversed(changed[field]))
            with self.subTest(field=field), self.assertRaises(ValueError):
                join_prepared_source(changed, historical, value, head)
        relabeled = copy.deepcopy(historical)
        relabeled["parent"] = value["sourceBaseCommit"]
        with self.assertRaises(ValueError):
            join_prepared_source(current, relabeled, value, head)
        with self.assertRaises(ValueError):
            join_prepared_source(current, historical, value, "a" * 40)
        self.assertEqual((current, historical, value), original)

# Only this new class is selected for activation-source verification. The original
# lineage regression, qualifier15 and wrapper18 retain their existing evidence.
class MetadataResourceActivationV1Tests(unittest.TestCase):
    def setUp(self):
        from Scripts.Runtime import current_preparation_reuse as module
        self.module = module
        self.head = "c" * 40
        self.values = [self.head, "d" * 40, module.METADATA_V1_SUCCESSOR_BASE,
            module.METADATA_V1_PAYLOAD_TREE, "5e78c697d77ef5cea5104abd0dc4d46635b2adf3",
            "a1299db2cf317e5b0c112301e5a5e4c04075015f", "f9e7c11a8557dfa1e2caefafd77752c9f66452ed",
            module.METADATA_V1_CONTROL_BASE_TREE, module.METADATA_V1_ACCOUNTING_BASE, module.METADATA_V1_DONOR,
            module.METADATA_V1_ACTIVATION_BASE_TREE, module.METADATA_V1_PAYLOAD,
            module.METADATA_V1_ACCOUNTING_BASE_TREE, module.METADATA_V1_ACTIVATION_BASE,
            module.METADATA_V1_SUCCESSOR_BASE_TREE, module.METADATA_V1_CONTROL_BASE]
        self.changes = ["M\t" + path for path in module.METADATA_V1_SUCCESSOR_PATHS]

    def test_exact_control_preserves_payload_and_donor_roles(self):
        prior = copy.deepcopy((self.values, self.changes))
        result = self.module.metadata_v1_identity(self.values, self.changes, self.head)
        self.assertEqual(result["commit"], self.head)
        self.assertEqual(result["parent"], self.module.METADATA_V1_SUCCESSOR_BASE)
        self.assertEqual(result["parentTree"], self.module.METADATA_V1_SUCCESSOR_BASE_TREE)
        self.assertEqual(result["parentParent"], self.module.METADATA_V1_CONTROL_BASE)
        self.assertNotEqual(result["parent"], result["payloadCommit"])
        self.assertEqual(result["controlBaseParent"], self.module.METADATA_V1_ACCOUNTING_BASE)
        self.assertEqual(result["accountingBaseParent"], self.module.METADATA_V1_ACTIVATION_BASE)
        self.assertEqual(result["activationBaseParent"], result["payloadCommit"])
        self.assertNotEqual(result["commit"], result["payloadCommit"])
        self.assertNotEqual(result["payloadCommit"], result["donorCommit"])
        self.assertEqual((self.values, self.changes), prior)

    def test_control_cannot_impersonate_payload_or_another_approved_head(self):
        for head in ("", "main", "A" * 40, self.module.METADATA_V1_PAYLOAD,
                     self.module.METADATA_V1_DONOR, self.module.METADATA_V1_CONTROL_BASE, self.module.METADATA_V1_SUCCESSOR_BASE,
                     self.module.METADATA_V1_ACCOUNTING_BASE, self.module.METADATA_V1_ACTIVATION_BASE, "e" * 40):
            with self.subTest(head=head), self.assertRaises(ValueError):
                self.module.metadata_v1_identity(self.values, self.changes, head)

    def test_every_lineage_join_and_direct_parent_are_required(self):
        for index in (0, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15):
            changed = list(self.values); changed[index] = "0" * 40
            with self.subTest(index=index), self.assertRaises(ValueError):
                self.module.metadata_v1_identity(changed, self.changes, self.head)
        with self.assertRaises(ValueError):
            self.module.metadata_v1_identity(self.values[:-1], self.changes, self.head)
        with self.assertRaises(ValueError):
            self.module.metadata_v1_identity(self.values + ["e" * 40], self.changes, self.head)
        changed = list(self.values); changed[1] = "invalid-tree"
        with self.assertRaises(ValueError):
            self.module.metadata_v1_identity(changed, self.changes, self.head)

    def test_missing_extra_renamed_and_deleted_control_files_reject(self):
        for changed in (self.changes[:-1], self.changes + [self.changes[0]],
                        self.changes + ["M\tPackage.swift"],
                        ["D" + row[1:] for row in self.changes],
                        ["A" + row[1:] for row in self.changes],
                        ["M\t" + path for path in self.module.METADATA_V1_CONTROL_PATHS]):
            with self.subTest(changed=changed), self.assertRaises(ValueError):
                self.module.metadata_v1_identity(self.values, changed, self.head)

    def test_all_original_guard_children_are_charged_at_explicit_eighty_two_boundary(self):
        self.assertEqual(self.module.metadata_v1_budget(61, 19, 2), 82)
        self.assertEqual(self.module.metadata_v1_budget(62, 20, 0), 82)
        self.assertEqual(self.module.metadata_v1_budget(62, 18, 0), 80)
        for values in ((61, 20, 2), (62, 20, 1), (62, 19, 1), (63, 0, 0),
                       (0, 21, 0), (0, -1, 1), (True, 0, 1), (0, 0, 0.5)):
            with self.subTest(values=values), self.assertRaises(ValueError):
                self.module.metadata_v1_budget(*values)

    def test_only_reviewed_aggregate_revision_keeps_other_native_bounds(self):
        from pathlib import Path
        value = json.loads((Path(__file__).resolve().parents[3] /
            "Scripts/ProductSplit/sdk_mini_composition_inputs.json").read_text())
        limits = value["metadataResourceActivationV1"]["limits"]
        self.module.metadata_v1_limits(limits)
        for key in limits:
            changed = dict(limits); changed[key] += 1
            with self.subTest(key=key), self.assertRaises(ValueError):
                self.module.metadata_v1_limits(changed)

    def test_four_isolated_physical_roots_are_required(self):
        import tempfile
        from pathlib import Path
        with tempfile.TemporaryDirectory() as folder:
            roots = {role: Path(folder) / role for role in ("control", "payload", "prepared", "donor")}
            for path in roots.values():
                path.mkdir()
            self.assertEqual(self.module.metadata_v1_paths(roots), roots)
            for role in ("prepared", "donor"):
                wrong = dict(roots); wrong[role] = roots["payload"]
                with self.subTest(role=role), self.assertRaises(ValueError):
                    self.module.metadata_v1_paths(wrong)
            nested = roots["control"] / "nested"; nested.mkdir()
            with self.assertRaises(ValueError):
                self.module.metadata_v1_paths(dict(roots, prepared=nested))
            alias = Path(folder) / "alias"; alias.symlink_to(roots["payload"], target_is_directory=True)
            with self.assertRaises(ValueError):
                self.module.metadata_v1_paths(dict(roots, payload=alias))

    def donor_fixture(self):
        command = {"exitCode": 0, "closed": True, "signals": []}
        restore = {"status": "PASS_COMPLETED_HOST441_AND_CURRENT_PREPARATION", "phase": "restore",
            "failure": None, "directOwnerCalls": 62, "commands": [dict(command) for _ in range(62)],
            "prepared": {"source": {"commit": self.module.METADATA_V1_DONOR}},
            "allKnownGroupsClosed": True, "witnessedDescendantsClosed": True,
            "unobservedDescendantClosureClaimed": False}
        lifetime = {"status": "REUSED_VERIFIED_UNMODIFIED_FIVE_PASS", "directOwnerCalls": 7,
            "commands": [dict(command) for _ in range(7)],
            "lifetime": {"source": {"commit": self.module.METADATA_V1_DONOR}},
            "allKnownGroupsClosed": True, "witnessedDescendantsClosed": True,
            "unobservedDescendantClosureClaimed": False}
        producer = {"status": "VERIFIED_HOST_SDK", "sourceCommit": self.module.METADATA_V1_DONOR,
            "sourceTree": "f9e7c11a8557dfa1e2caefafd77752c9f66452ed", "runID": "46748436404", "runAttempt": "2"}
        return restore, lifetime, producer

    def test_adopting_closed_preparation_never_promotes_failed_original_native(self):
        values = self.donor_fixture(); before = copy.deepcopy(values)
        result = self.module.metadata_v1_original_preparation(*values)
        self.assertEqual(result["origin"]["overall"], "FAIL")
        self.assertEqual(result["origin"]["paired3"], {"executed": 0, "notRun": 3})
        self.assertEqual(result["newAppAcceptance"], "NOT_RUN")
        self.assertEqual(values, before)

    def test_unclosed_failed_or_differently_sourced_donor_cannot_be_adopted(self):
        for index, field, changed in ((0, "allKnownGroupsClosed", False),
                (1, "witnessedDescendantsClosed", False), (0, "status", "FAIL"),
                (1, "unobservedDescendantClosureClaimed", True), (2, "runAttempt", "1"),
                (2, "sourceCommit", self.head)):
            values = list(self.donor_fixture()); values[index][field] = changed
            with self.subTest(field=field), self.assertRaises(ValueError):
                self.module.metadata_v1_original_preparation(*values)
        values = self.donor_fixture(); values[0]["commands"][0]["exitCode"] = 1
        with self.assertRaises(ValueError):
            self.module.metadata_v1_original_preparation(*values)

    def catalogs_fixture(self):
        source = self.module.metadata_v1_identity(self.values, self.changes, self.head)
        prepared = {"sourceCommit": source["payloadCommit"], "state": "prepared", "scope": "full",
            "missingTargets": [], "artifacts": [str(n) for n in range(15)],
            "supportArtifacts": [str(n) for n in range(5)], "releaseTag": "a-finite-fixture"}
        published = dict(prepared, state="published")
        return prepared, published, source

    def test_only_state_changes_between_complete_prepared_and_published_catalogs(self):
        values = self.catalogs_fixture(); before = copy.deepcopy(values)
        result = self.module.metadata_v1_catalog_roles(*values)
        self.assertEqual(result["payloadSource"], self.module.METADATA_V1_PAYLOAD)
        self.assertEqual(result["consumerSource"], self.head)
        self.assertFalse(result["sourceAttributionRewritten"])
        self.assertEqual(values, before)

    def test_relabelled_partial_or_modified_published_catalog_rejects(self):
        for index, field, value in ((1, "sourceCommit", self.head), (1, "state", "prepared"),
                (1, "releaseTag", "another"), (0, "scope", "selected-targets"),
                (0, "missingTargets", ["TNSWidgets"]), (0, "artifacts", []),
                (2, "parent", self.head), (2, "parent", self.module.METADATA_V1_PAYLOAD),
                (2, "controlBaseParent", self.head), (2, "activationBaseParent", self.head),
                (2, "activationBaseTree", "0" * 40), (2, "accountingRevision", "unreviewed")):
            values = list(self.catalogs_fixture()); values[index][field] = value
            with self.subTest(field=field), self.assertRaises(ValueError):
                self.module.metadata_v1_catalog_roles(*values)

    def tool_fixture(self, root):
        import hashlib
        from pathlib import Path
        proof = {"architecture": "arm64", "xcode": "Xcode 27.2\nBuild version 27B52",
            "patchSourceSHA256": hashlib.sha256(b"patch").hexdigest(),
            "generatorSHA256": hashlib.sha256(b"generator").hexdigest()}
        files = {"Scripts/NativeScript/build-metadata-tool.py": b"patch",
            "build/nativescript-metadata-tool/bin/objc-metadata-generator": b"generator",
            "build/nativescript-metadata-tool/provenance.json": json.dumps(proof).encode()}
        for name in ("stdbool.h", "stddef.h", "stdarg.h"):
            files["build/nativescript-metadata-tool/bin/lib/clang/17/include/" + name] = b"header"
        for name, body in files.items():
            path = root / name; path.parent.mkdir(parents=True, exist_ok=True); path.write_bytes(body)
        prefix = "HanlinNativeScriptHostSupport/build/nativescript-metadata-tool/bin/lib/clang/17/"
        rows = [{"member": prefix + str(n), "directory": False, "bytes": 1} for n in range(222)]
        rows[-1]["bytes"] = 12383964 - 221
        class OriginalInventoryGuard:
            called = False
            def verify_installed_support(self, actual_root, support, policy):
                if actual_root != root or support["currentMembers"] != rows:
                    raise ValueError("Wrong original whole-inventory guard input")
                self.called = True
                return {"status": "FIXTURE_FULL_INVENTORY_DELEGATED"}
        return {"support": {"metadataTool": proof, "resourceFiles": 222}}, rows, OriginalInventoryGuard()

    def test_tool_preflight_delegates_whole_original_support_and_binds_absolute_resources(self):
        import os, tempfile, time
        from pathlib import Path
        from unittest.mock import patch
        with tempfile.TemporaryDirectory() as folder, patch.dict(os.environ, {"COMPOSITION_ROUTE_STARTED_UNIX": str(time.time())}):
            root = Path(folder); policy, rows, qualifier = self.tool_fixture(root)
            result = self.module.metadata_v1_tool_ready(root, policy, rows, qualifier, "Xcode 27.2\nBuild version 27B52\n")
            self.assertTrue(qualifier.called)
            self.assertTrue(Path(result["resourceDirectory"]).is_absolute())
            self.assertEqual(result["resourceFiles"], 222)
            self.assertFalse(result["fallbackCompilerBuildAllowed"])

    def test_wrong_tool_source_runtime_or_missing_builtin_header_stops_before_preparer(self):
        import os, tempfile, time
        from pathlib import Path
        from unittest.mock import patch
        for mutation in ("xcode", "generator", "source", "header", "inventory"):
            with self.subTest(mutation=mutation), tempfile.TemporaryDirectory() as folder, patch.dict(
                    os.environ, {"COMPOSITION_ROUTE_STARTED_UNIX": str(time.time())}):
                root = Path(folder); policy, rows, qualifier = self.tool_fixture(root)
                xcode = "Xcode 27.2\nBuild version 27B52"
                if mutation == "xcode": xcode = "Xcode 27.0\nBuild version 27A1"
                elif mutation == "generator": (root / "build/nativescript-metadata-tool/bin/objc-metadata-generator").write_bytes(b"other")
                elif mutation == "source": (root / "Scripts/NativeScript/build-metadata-tool.py").write_bytes(b"other")
                elif mutation == "header": (root / "build/nativescript-metadata-tool/bin/lib/clang/17/include/stddef.h").unlink()
                else: rows.pop()
                with self.assertRaises(ValueError):
                    self.module.metadata_v1_tool_ready(root, policy, rows, qualifier, xcode)

    def test_original_companion_entrypoint_remains_selected_without_v1_flag(self):
        import os
        from unittest.mock import patch
        with patch.dict(os.environ, {"SDK06_METADATA_RESOURCES_V1": ""}), patch.object(
                self.module, "_metadata_v1_original_paired_export_origin", return_value={"legacy": True}) as legacy:
            self.assertEqual(self.module.paired_export_origin("original-binding"), {"legacy": True})
            legacy.assert_called_once_with("original-binding")

    def test_v1_entrypoint_requires_explicit_selection_and_keeps_original_separate(self):
        import os
        from unittest.mock import patch
        with patch.dict(os.environ, {"SDK06_METADATA_RESOURCES_V1": "1"}), patch.object(
                self.module, "metadata_v1_paired_export_origin", return_value={"v1": True}) as current, patch.object(
                self.module, "_metadata_v1_original_paired_export_origin") as legacy:
            self.assertEqual(self.module.paired_export_origin("new-binding"), {"v1": True})
            current.assert_called_once_with("new-binding"); legacy.assert_not_called()


    def test_child_recorder_retains_real_pid_returncode_and_unchanged_stdout(self):
        import os, subprocess, sys, tempfile, time
        from pathlib import Path
        from unittest.mock import patch
        with tempfile.TemporaryDirectory() as folder, patch.dict(os.environ, {"COMPOSITION_ROUTE_STARTED_UNIX": str(time.time())}):
            argv = [sys.executable, "-c", "print('source-fixture')"]
            action = lambda: subprocess.check_output(argv, timeout=3)
            result, reference, audit = self.module.metadata_v1_observe_python_children(
                action, Path(folder) / "audit.json", 1, lambda command: command == argv)
            self.assertEqual(result, b"source-fixture\n")
            self.assertEqual(audit["commandInvocationCount"], 1)
            self.assertEqual(audit["actualStartedChildren"], 1)
            self.assertGreater(audit["commands"][0]["pid"], 0)
            self.assertEqual(audit["commands"][0]["returncode"], 0)
            self.assertTrue(audit["allStartedChildrenClosed"])
            self.assertEqual(json.loads(Path(reference["path"]).read_text()), audit)

    def test_rejected_child_operation_keeps_actual_partial_audit_and_restores_popen(self):
        import os, subprocess, sys, tempfile, time
        from pathlib import Path
        from unittest.mock import patch
        original = subprocess.Popen
        with tempfile.TemporaryDirectory() as folder, patch.dict(os.environ, {"COMPOSITION_ROUTE_STARTED_UNIX": str(time.time())}):
            argv = [sys.executable, "-c", "raise SystemExit(7)"]
            path = Path(folder) / "failure.json"
            with self.assertRaises(subprocess.CalledProcessError):
                self.module.metadata_v1_observe_python_children(
                    lambda: subprocess.check_output(argv, timeout=3), path, 1, lambda command: command == argv)
            audit = json.loads(path.read_text())
            self.assertEqual(audit["operation"], "RAISED")
            self.assertEqual(audit["commands"][0]["returncode"], 7)
            self.assertTrue(audit["allStartedChildrenClosed"])
            self.assertIs(subprocess.Popen, original)

    def test_excess_or_different_child_is_rejected_before_creation(self):
        import os, subprocess, sys, tempfile, time
        from pathlib import Path
        from unittest.mock import patch
        with tempfile.TemporaryDirectory() as folder, patch.dict(os.environ, {"COMPOSITION_ROUTE_STARTED_UNIX": str(time.time())}):
            argv = [sys.executable, "-c", "pass"]
            def action():
                subprocess.check_output(argv, timeout=3)
                subprocess.check_output(argv, timeout=3)
            with self.assertRaises(ValueError):
                self.module.metadata_v1_observe_python_children(action, Path(folder) / "bounded.json", 1,
                    lambda command: command == argv)
            audit = json.loads((Path(folder) / "bounded.json").read_text())
            self.assertEqual(audit["commandInvocationCount"], 1)
            self.assertEqual(audit["actualStartedChildren"], 1)
            with self.assertRaises(ValueError):
                self.module.metadata_v1_observe_python_children(lambda: subprocess.check_output(argv, timeout=3),
                    Path(folder) / "different.json", 1, lambda command: False)
            self.assertEqual(json.loads((Path(folder) / "different.json").read_text())["actualStartedChildren"], 0)



class MetadataHost13AccountingTests(unittest.TestCase):
    """Synthetic control guards only; the original native failure remains literal."""
    def setUp(self):
        from Scripts.Runtime import current_preparation_reuse as module
        self.module = module
        self.head = "c" * 40

    def test_reviewed_allocations_and_revision_cannot_drift(self):
        from pathlib import Path
        cfg = json.loads((Path(__file__).resolve().parents[3] /
            "Scripts/ProductSplit/sdk_mini_composition_inputs.json").read_text())["metadataResourceActivationV1"]
        self.assertEqual(self.module.metadata_v1_accounting(cfg)["maximumAccountedCalls"], 82)
        self.assertEqual(cfg["limits"]["directOwnerCap"], 80)
        self.assertEqual(cfg["limits"]["aggregateOwnerAndGuardCap"], 82)
        self.assertEqual(sum(row["maximumCalls"] for row in cfg["commandAccounting"]["groups"]), 62)
        self.assertEqual(len(cfg["commandAccounting"]["groups"]), 28)
        for mutation in ("revision", "parent", "parentTree", "direct", "guard", "aggregate",
                         "groupTotal", "groupType", "duplicateRole"):
            changed = copy.deepcopy(cfg)
            if mutation == "revision": changed["accountingRevision"] = "unreviewed"
            elif mutation == "parent": changed["control"]["parentCommit"] = self.module.METADATA_V1_PAYLOAD
            elif mutation == "parentTree": changed["control"]["parentTree"] = "0" * 40
            elif mutation == "direct": changed["commandAccounting"]["maximumDirectOwnerCalls"] = 63
            elif mutation == "guard": changed["commandAccounting"]["additionalQualifiedGuardChildren"] = 19
            elif mutation == "aggregate": changed["commandAccounting"]["maximumAccountedCalls"] = 83
            elif mutation == "groupTotal": changed["commandAccounting"]["groups"][0]["maximumCalls"] += 1
            elif mutation == "groupType": changed["commandAccounting"]["groups"][0]["maximumCalls"] = True
            else: changed["commandAccounting"]["groups"][1]["role"] = changed["commandAccounting"]["groups"][0]["role"]
            with self.subTest(mutation=mutation), self.assertRaises(ValueError):
                self.module.metadata_v1_accounting(changed)

    def test_exact_host13_fixture_forwards_every_original_argv_and_environment(self):
        import os, subprocess, tempfile, time
        from pathlib import Path
        from types import SimpleNamespace
        from unittest.mock import patch
        expected = self.module.metadata_v1_host_commands(self.head)
        fingerprint = ["node", str(self.module.ROOT / "Scripts/MiniApps/stage-sdk.mjs"), "--fingerprint"]
        self.assertEqual(len(expected), 13)
        self.assertEqual(expected[-2:], [fingerprint, fingerprint])
        self.assertEqual(expected[1][3], self.head)
        calls = []
        def start(argv, *args, **kwargs):
            calls.append((list(argv), args, kwargs))
            return SimpleNamespace(pid=1000 + len(calls), poll=lambda: 0)
        with tempfile.TemporaryDirectory() as folder, patch.dict(os.environ,
                {"COMPOSITION_ROUTE_STARTED_UNIX": str(time.time())}), patch.object(
                subprocess, "Popen", side_effect=start) as launch:
            environment = {"CONTROL_FIXTURE": "unchanged"}
            def action():
                for argv in expected:
                    subprocess.Popen(argv, cwd=folder, env=environment, stdin=subprocess.PIPE)
                return {"synthetic": True}
            result, reference, audit = self.module.metadata_v1_observe_host_children(
                action, Path(folder) / "audit.json", self.head)
            self.assertEqual(result, {"synthetic": True})
            self.assertEqual([row["argv"] for row in audit["commands"]], expected)
            self.assertEqual(audit["actualStartedChildren"], 13)
            self.assertTrue(audit["allStartedChildrenClosed"])
            self.assertEqual(json.loads(Path(reference["path"]).read_text()), audit)
            self.assertEqual([row[0] for row in calls], expected)
            self.assertTrue(all(row[1] == () and row[2] == {
                "cwd": folder, "env": environment, "stdin": subprocess.PIPE} for row in calls))
            self.assertIs(subprocess.Popen, launch)

    def test_wrong_missing_reordered_or_fourteenth_host_child_is_rejected(self):
        import os, subprocess, tempfile, time
        from pathlib import Path
        from types import SimpleNamespace
        from unittest.mock import patch
        expected = self.module.metadata_v1_host_commands(self.head)
        cases = []
        for index in range(13):
            changed = copy.deepcopy(expected); changed[index].append("--unexpected")
            cases.append(("argv-" + str(index), changed, index))
        for fingerprint in (["node", "Scripts/MiniApps/stage-sdk.mjs", "--fingerprint"],
                ["node", str(self.module.ROOT / "Scripts/MiniApps/stage-sdk.mjs"), "--stage"],
                ["node", str(self.module.ROOT / "Scripts/MiniApps/stage-sdk.mjs") + ".other", "--fingerprint"]):
            cases.append(("fingerprint", expected[:11] + [fingerprint] + expected[12:], 11))
        cases.append(("missing-fingerprint", expected[:-1], 12))
        cases.append(("third-fingerprint", expected + [expected[-1]], 13))
        reordered = copy.deepcopy(expected); reordered[6], reordered[7] = reordered[7], reordered[6]
        cases.append(("reordered-runtime", reordered, 6))
        for label, commands, started in cases:
            with self.subTest(label=label), tempfile.TemporaryDirectory() as folder, patch.dict(os.environ,
                    {"COMPOSITION_ROUTE_STARTED_UNIX": str(time.time())}), patch.object(subprocess, "Popen",
                    side_effect=lambda *args, **kwargs: SimpleNamespace(pid=1234, poll=lambda: 0)) as launch:
                def action():
                    for argv in commands:
                        subprocess.Popen(argv)
                path = Path(folder) / "audit.json"
                with self.assertRaises(ValueError):
                    self.module.metadata_v1_observe_host_children(action, path, self.head)
                audit = json.loads(path.read_text())
                self.assertEqual(launch.call_count, started)
                self.assertEqual(audit["actualStartedChildren"], started)
                self.assertEqual(audit["commandInvocationCount"], started)
                self.assertTrue(audit["allStartedChildrenClosed"])
                self.assertIs(subprocess.Popen, launch)
        with self.assertRaises(ValueError):
            self.module.metadata_v1_host_commands("unbound")

    def test_host_failure_retains_partial_closed_audit_and_original_popen(self):
        import os, subprocess, tempfile, time
        from pathlib import Path
        from types import SimpleNamespace
        from unittest.mock import patch
        expected = self.module.metadata_v1_host_commands(self.head)
        with tempfile.TemporaryDirectory() as folder, patch.dict(os.environ,
                {"COMPOSITION_ROUTE_STARTED_UNIX": str(time.time())}), patch.object(
                subprocess, "Popen", return_value=SimpleNamespace(pid=1234, poll=lambda: 7)) as launch:
            def action():
                subprocess.Popen(expected[0])
                raise subprocess.CalledProcessError(7, expected[0])
            path = Path(folder) / "audit.json"
            with self.assertRaises(subprocess.CalledProcessError):
                self.module.metadata_v1_observe_host_children(action, path, self.head)
            audit = json.loads(path.read_text())
            self.assertEqual(audit["operation"], "RAISED")
            self.assertEqual(audit["actualStartedChildren"], 1)
            self.assertEqual(audit["commands"][0]["returncode"], 7)
            self.assertTrue(audit["allStartedChildrenClosed"])
            self.assertIs(subprocess.Popen, launch)

    def test_real_thirteen_child_recorder_preserves_stdin_stdout_cwd_and_environment(self):
        import os, subprocess, sys, tempfile, time
        from pathlib import Path
        from unittest.mock import patch
        original = subprocess.Popen
        with tempfile.TemporaryDirectory() as folder, patch.dict(os.environ,
                {"COMPOSITION_ROUTE_STARTED_UNIX": str(time.time())}):
            environment = dict(os.environ, HANLIN_CONTROL_FIXTURE="source-fixture")
            argv = [sys.executable, "-c",
                "import os,sys;sys.stdout.buffer.write(sys.stdin.buffer.read()+os.environ['HANLIN_CONTROL_FIXTURE'].encode())"]
            def action():
                return [subprocess.check_output(argv, input=b"original-", cwd=folder,
                    env=environment, timeout=3) for _ in range(13)]
            result, reference, audit = self.module.metadata_v1_observe_python_children(
                action, Path(folder) / "real13.json", 13, lambda command: command == argv)
            self.assertEqual(result, [b"original-source-fixture"] * 13)
            self.assertEqual(audit["commandInvocationCount"], 13)
            self.assertEqual(audit["actualStartedChildren"], 13)
            self.assertTrue(all(row["pid"] > 0 and row["returncode"] == 0 and row["closed"]
                and row["cwd"] == folder and row["argv"] == argv for row in audit["commands"]))
            self.assertIs(subprocess.Popen, original)
            self.assertEqual(json.loads(Path(reference["path"]).read_text()), audit)

    def test_host_observation_cannot_raise_its_thirteen_child_limit(self):
        import tempfile
        from pathlib import Path
        calls = []
        with tempfile.TemporaryDirectory() as folder:
            for maximum in (0, 14, True, 13.0):
                with self.subTest(maximum=maximum), self.assertRaises(ValueError):
                    self.module.metadata_v1_observe_python_children(
                        lambda: calls.append("called"), Path(folder) / "absent.json",
                        maximum, lambda argv: True)
            self.assertEqual(calls, [])
            self.assertFalse((Path(folder) / "absent.json").exists())


class MetadataPreparedExportContextTests(unittest.TestCase):
    """Bounded synthetic source guards; no native/catalog acceptance is claimed."""
    def setUp(self):
        import hashlib, os, tempfile, zipfile
        from pathlib import Path
        from types import SimpleNamespace
        from unittest.mock import patch
        from Scripts.ProductSplit import sdk_mini_composition as controller
        from Scripts.Runtime import current_preparation_reuse as helper
        self.controller, self.helper = controller, helper
        folder = tempfile.TemporaryDirectory(); self.addCleanup(folder.cleanup)
        self.folder = Path(folder.name).resolve()
        self.roots = {role: self.folder / role for role in ("control", "payload", "prepared", "donor")}
        for root in self.roots.values(): root.mkdir()
        patched = patch.object(controller, "ROOT", self.roots["control"])
        patched.start(); self.addCleanup(patched.stop)
        environment = patch.dict(os.environ, {"GITHUB_SHA": "c" * 40})
        environment.start(); self.addCleanup(environment.stop)
        self.owner = SimpleNamespace(live=lambda: None)
        self.original = SimpleNamespace(module=lambda *args: helper)
        documents = {"docs/miniapp-sdk/source-inventory.json", "docs/miniapp-sdk/MANIFEST_REFERENCE.md",
                     "docs/miniapp-sdk/extension-reachability.json", "docs/miniapp-sdk/extension-reachability.md"}
        native_inputs = tuple("native/input-" + str(i).zfill(3) for i in range(16))
        entries = {"Scripts/SDK/native_artifacts.py", "Scripts/Runtime/runtime_host_archive.py",
                   "Scripts/MiniApps/stage-sdk.mjs"}
        hosts = {"host/input-" + str(i).zfill(3) for i in range(151)}
        sdks = set(sorted(hosts)[:15]) | documents | {"sdk/input-" + str(i).zfill(3) for i in range(385)}
        names = hosts | sdks | set(native_inputs) | entries
        self.assertEqual((len(hosts), len(sdks), len(names)), (151, 404, 559))
        self.native = SimpleNamespace(INPUTS=native_inputs, PREPARED_SDK_DOCUMENTS=documents)
        clean, prepared = {}, {}
        for name in sorted(names):
            body = ("original:" + name + "\n").encode()
            for role in ("payload", "prepared"):
                path = self.roots[role] / name
                path.parent.mkdir(parents=True, exist_ok=True); path.write_bytes(body)
            clean[name] = controller.file_identity(self.roots["payload"] / name, 8192, self.owner)
            if name in documents:
                (self.roots["prepared"] / name).write_bytes(("genuine-fixture:" + name + "\n").encode())
            prepared[name] = controller.file_identity(self.roots["prepared"] / name, 8192, self.owner)
        fields = ("bytes", "sha256", "gitBlob", "mode")
        document_pins = {name: {key: prepared[name][key] for key in fields} for name in documents}
        inputs = [{"path": name, "sha256": prepared[name]["sha256"]} for name in sorted(sdks)]
        digest = hashlib.sha256(json.dumps(inputs, ensure_ascii=False, separators=(",", ":")).encode()).hexdigest()
        self.archive = self.roots["prepared"] / "AI_HLY/RuntimeHostResources.zip"
        self.archive.parent.mkdir(parents=True)
        with zipfile.ZipFile(self.archive, "w") as archive:
            archive.writestr("MiniAppSDK/miniapp-sdk.json", json.dumps({"sourceInputs": inputs, "inputSHA256": digest}))
        self.value = {"metadataResourceActivationV1": {
            "payload": {"commit": helper.METADATA_V1_PAYLOAD, "tree": helper.METADATA_V1_PAYLOAD_TREE},
            "exportSourceContext": {"schema": helper.METADATA_V1_EXPORT_CONTEXT_REVISION,
                "rootRole": "prepared", "immutablePayloadRootRole": "payload",
                "hostSourceFiles": 151, "sdkSourceFiles": 404, "nativeInputFiles": 16, "completeInputFiles": 559,
                "exactPreparedDocumentDifferences": sorted(documents),
                "sourceFilePins": {name: {key: clean[name][key] for key in fields}
                                   for name in set(native_inputs) | entries}}},
            "preparationEvidenceReuse": {"completedHostReuse": {
                "packedDocumentPins": document_pins, "sdkInputSHA256": digest,
                "hostArchive": {key: controller.file_identity(self.archive, 1024**2, self.owner)[key]
                                for key in ("bytes", "sha256")}}},
            "sharedSourceRows": [{"path": name, **clean[name]} for name in documents], "outsideSourceRows": []}
        self.host = {"status": "REUSED_VERIFIED_COMPLETED_HOST441_PASS", "currentSourceBinding": {
            "sourceCommit": "c" * 40, "sourceInputs": {
                name: {key: clean[name][key] for key in ("bytes", "sha256")} for name in hosts}}}

    def checked(self, **kwargs):
        return self.controller.metadata_v1_export_context(
            self.original, self.value, self.owner, self.roots, self.host, self.native, **kwargs)

    def test_complete559_exact_overlay_is_stable_without_a_subprocess(self):
        import subprocess
        from unittest.mock import patch
        with patch.object(subprocess, "Popen", side_effect=AssertionError("No process admitted")):
            proof = self.checked()
            self.assertEqual(len(proof["files"]), 559)
            self.assertEqual(len(proof["exactPreparedDocumentDifferences"]), 4)
            self.assertEqual(len(proof["nativeInputSHA256"]), 16)
            self.assertEqual(proof["sourceRole"], "prepared")
            self.assertEqual(proof["processesStartedByThisGuard"], 0)
            self.assertTrue(proof["originalCompleteFingerprintStillRequired"])
            self.assertEqual(self.checked(expected=proof), proof)

    def test_clean_payload_document_context_is_rejected(self):
        for name in self.value["preparationEvidenceReuse"]["completedHostReuse"]["packedDocumentPins"]:
            (self.roots["prepared"] / name).write_bytes((self.roots["payload"] / name).read_bytes())
        with self.assertRaisesRegex(ValueError, "four exact genuine"):
            self.checked()

    def test_every_non_document_input_class_is_bound(self):
        names = ["host/input-150", "sdk/input-384", "native/input-015",
                 "Scripts/SDK/native_artifacts.py", "Scripts/Runtime/runtime_host_archive.py",
                 "Scripts/MiniApps/stage-sdk.mjs"]
        for name in names:
            path = self.roots["prepared"] / name; before = path.read_bytes()
            path.write_bytes(before + b"unapproved")
            with self.subTest(name=name), self.assertRaisesRegex(ValueError, "non-document"):
                self.checked()
            path.write_bytes(before)

    def test_equal_wrong_native_bytes_in_both_roles_cannot_pass(self):
        for role in ("payload", "prepared"):
            (self.roots[role] / "native/input-015").write_bytes(b"equally wrong")
        with self.assertRaisesRegex(ValueError, "native input pin differs"):
            self.checked()

    def test_four_document_mode_and_preimage_are_exact(self):
        name = "docs/miniapp-sdk/MANIFEST_REFERENCE.md"
        (self.roots["prepared"] / name).chmod(0o755)
        with self.assertRaisesRegex(ValueError, "four exact genuine"):
            self.checked()
        (self.roots["prepared"] / name).chmod(0o644)
        (self.roots["payload"] / name).write_bytes(b"unreviewed clean preimage")
        with self.assertRaisesRegex(ValueError, "four exact genuine"):
            self.checked()

    def test_source_roles_and_leaf_aliases_reject(self):
        old = self.roots["prepared"]
        self.roots["prepared"] = self.roots["payload"]
        with self.assertRaises(ValueError): self.checked()
        self.roots["prepared"] = old
        path = old / "sdk/input-384"; path.unlink()
        path.symlink_to(self.roots["payload"] / "sdk/input-384")
        with self.assertRaisesRegex(ValueError, "alias"): self.checked()

    def test_source_context_rewrite_during_export_is_rejected(self):
        before = self.checked()
        path = self.roots["prepared"] / "sdk/input-384"
        # Same bytes with a new inode: source custody still changed during export.
        body = path.read_bytes(); old = path.with_suffix(".retained")
        path.rename(old); path.write_bytes(body)
        with self.assertRaisesRegex(ValueError, "changed during"):
            self.checked(expected=before)

    def test_missing_source_or_different_whole_host_archive_rejects(self):
        path = self.roots["prepared"] / "sdk/input-384"; body = path.read_bytes(); path.unlink()
        with self.assertRaises(FileNotFoundError): self.checked()
        path.write_bytes(body)
        with self.archive.open("ab") as output: output.write(b"changed")
        with self.assertRaisesRegex(ValueError, "whole genuine admitted Host"): self.checked()

    def test_incomplete_source_domain_or_other_host_admission_rejects(self):
        context = self.value["metadataResourceActivationV1"]["exportSourceContext"]
        pin = context["sourceFilePins"].pop("Scripts/SDK/native_artifacts.py")
        with self.assertRaisesRegex(ValueError, "complete reviewed"): self.checked()
        context["sourceFilePins"]["Scripts/SDK/native_artifacts.py"] = pin
        self.host["currentSourceBinding"]["sourceCommit"] = "e" * 40
        with self.assertRaisesRegex(ValueError, "genuine current Host"): self.checked()


class MetadataPairedHistoryTests(unittest.TestCase):
    """Portable witness fixtures only; no Darwin API, process or native work."""
    def setUp(self):
        import os
        from pathlib import Path
        from Scripts.Runtime import current_preparation_reuse as helper
        from Scripts.ProductSplit.LifetimeDiagnostic import darwin_owned_processes as monitor
        self.helper, self.monitor = helper, monitor
        self.uid = os.getuid()
        self.cfg = json.loads((Path(__file__).resolve().parents[3] /
            "Scripts/ProductSplit/sdk_mini_composition_inputs.json").read_text())["metadataResourceActivationV1"]

    def identity(self, pid, parent=900, group=None):
        return {"pid": pid, "ppid": parent, "pgid": group or pid,
                "uid": self.uid, "ruid": self.uid, "gid": self.uid,
                "startSeconds": 1000, "startMicroseconds": pid,
                "executable": "/fixture/compiler", "status": 2}

    def make_monitor(self, folder, policy=None):
        from pathlib import Path
        from unittest import mock
        case = self
        class WitnessAPI:
            def __init__(self):
                self.self_identity = case.identity(900)
                self.states = {1001: case.identity(1001, 900),
                               1002: case.identity(1002, 1001)}
                self.snapshots, self.enumerations = [], []
                self.children_by_parent = {1001: [1002, 9000]}
            def snapshot(self, pid):
                self.snapshots.append(pid)
                return copy.deepcopy(self.states.get(pid))
            def children(self, pid):
                self.enumerations.append(pid)
                return list(self.children_by_parent.get(pid, []))
            def positively_absent(self, pid):
                return pid not in self.states
            def absence_observation(self, pid):
                value = copy.deepcopy(self.states.get(pid))
                return {"pid": pid, "bsd": value,
                        "positiveAbsence": value is None, "kill0": "FIXTURE_ONLY"}
        api = WitnessAPI()
        with mock.patch.object(self.monitor, "DarwinProcessIdentity", return_value=api):
            monitor = self.monitor.DescendantMonitor(Path(folder) / "trace.jsonl", history_policy=policy)
        class ReapedRoot:
            pid, returncode = 1001, -15
            def poll(self): return self.returncode
        monitor.process, monitor.root_pid = ReapedRoot(), 1001
        for pid in (1001, 1002):
            self.add_witness(monitor, api.states[pid], depth=0 if pid == 1001 else 1)
        return monitor, api

    def add_witness(self, monitor, value, *, depth=1, closed=False):
        pid = value["pid"]
        monitor.rows[pid] = {"first": copy.deepcopy(value), "latest": copy.deepcopy(value),
            "parentWitness": self.identity(value["ppid"]),
            "parentWitnessAfter": self.identity(value["ppid"]),
            "depth": depth, "closed": closed, "signals": [], "firstObservedMonotonic": 0}
        monitor.observed_order.append(pid)
        monitor.observed_groups.add(value["pgid"])

    def close_with_fixture_signals(self, monitor, api, allowed):
        import errno
        import signal
        from unittest import mock
        signals, clock = [], [0.0]
        def kill(pid, sig):
            self.assertIn(pid, allowed)
            self.assertIn(sig, (signal.SIGTERM, signal.SIGKILL))
            signals.append((pid, sig));api.states.pop(pid, None)
        def killpg(pgid, sig):
            self.assertEqual(sig, 0)  # Observation only; no group signal authority.
            if not any(value["pgid"] == pgid for value in api.states.values()):
                raise ProcessLookupError(errno.ESRCH, "fixture absent")
        def monotonic():
            clock[0] += 0.25
            return clock[0]
        api.states.pop(1001, None)  # Original owner already reaped this fixture root.
        with mock.patch.object(self.monitor.os, "kill", side_effect=kill), \
             mock.patch.object(self.monitor.os, "killpg", side_effect=killpg), \
             mock.patch.object(self.monitor.time, "monotonic", side_effect=monotonic), \
             mock.patch.object(self.monitor.time, "sleep", return_value=None):
            result = monitor.finalize(original_direct_group_closed=True)
        return result, signals

    def test_defaults_and_both_finite_history_boundaries_remain_real(self):
        import os
        import tempfile
        paired = self.helper.metadata_v1_paired_history(self.cfg)
        self.assertEqual(self.monitor.history_limits(), {
            "revision": "darwin-history-default2048-v1", "cumulativeProcessRecords": 2048,
            "events": 8192, "traceBytes": 8 * 1024**2})
        for policy, boundary in ((None, 2048), (paired, 32768)):
            with self.subTest(boundary=boundary), tempfile.TemporaryDirectory() as folder:
                monitor, _ = self.make_monitor(folder, policy)
                try:
                    monitor.rows = {n: {"closed": True} for n in range(boundary - 1)}
                    monitor._require_process_capacity()
                    monitor.rows[boundary] = {"closed": True}
                    with self.assertRaisesRegex(ValueError, "Cumulative process record"):
                        monitor._require_process_capacity()
                    monitor.rows = {n: {"closed": False} for n in range(512)}
                    with self.assertRaisesRegex(ValueError, "Unclosed owned"):
                        monitor._require_process_capacity()
                    self.assertEqual(len(monitor.rows), 512)
                finally:
                    os.close(monitor.fd)

    def test_policy_rejects_unreviewed_history_and_source_pins(self):
        policy = self.helper.metadata_v1_paired_history(self.cfg)
        for key in ("cumulativeProcessRecords", "events", "traceBytes"):
            changed = dict(policy);changed[key] += 1
            with self.subTest(key=key), self.assertRaises(ValueError):
                self.monitor.history_limits(changed)
        changed = dict(policy, extra=True)
        with self.assertRaises(ValueError): self.monitor.history_limits(changed)
        for field in ("bytes", "sha256"):
            cfg = copy.deepcopy(self.cfg)
            cfg["pairedHistoryPolicy"]["monitor"][field] = 1 if field == "bytes" else "0" * 64
            with self.subTest(field=field), self.assertRaises(ValueError):
                self.helper.metadata_v1_paired_history(cfg)

    def test_extended_history_is_exclusive_to_exact_original_paired_command(self):
        before = copy.deepcopy(self.cfg)
        argv = ["python3", "Scripts/ProductSplit/run_paired_acceptance.py"]
        policy = self.helper.metadata_v1_command_history(self.cfg, argv, "original-current-cross-product3", 9000)
        self.assertEqual(policy, self.monitor.PAIRED_HISTORY_POLICY)
        self.assertIsNone(self.helper.metadata_v1_command_history(self.cfg, ["git", "rev-parse", "HEAD"], "control-source-identity", 30))
        for command, label, seconds in ((argv, "other-owner", 9000),
                (argv + ["--changed"], "original-current-cross-product3", 9000),
                (argv, "original-current-cross-product3", 9001)):
            with self.subTest(command=command, label=label, seconds=seconds), self.assertRaises(ValueError):
                self.helper.metadata_v1_command_history(self.cfg, command, label, seconds)
        self.assertEqual(self.cfg, before)

    def test_history_overflow_still_closes_known_witnesses_without_new_adoption(self):
        import tempfile
        with tempfile.TemporaryDirectory() as folder:
            monitor, api = self.make_monitor(folder)
            for n in range(2046):
                self.add_witness(monitor, self.identity(10000 + n, 1001, 1001), closed=True)
            monitor.before_cleanup()  # Genuine poll seam hits capacity before unknown9000 admission.
            self.assertTrue(monitor.cleanup_known_only)
            self.assertIn("Cumulative process record", monitor.errors[0]["message"])
            self.assertNotIn(9000, api.snapshots)
            self.assertNotIn(9000, monitor.rows)
            enumerations = list(api.enumerations)
            root_reads = api.snapshots.count(1001)
            result, signals = self.close_with_fixture_signals(monitor, api, {1002})
            self.assertEqual(api.enumerations, enumerations)
            self.assertEqual(api.snapshots.count(1001), root_reads)
            self.assertEqual([pid for pid, _ in signals], [1002])
            self.assertEqual(result["processRecordAccounting"]["retainedTotal"], 2048)
            self.assertEqual(result["processRecordAccounting"]["unclosedTotal"], 0)
            self.assertFalse(result["closed"])
            self.assertTrue(result["traceDescriptorClosed"])
            self.assertFalse(result["unobservedDescendantClosureClaimed"])
            self.assertEqual(result["firstUnadmittedCapacityObservation"]["childPID"], 9000)
            self.assertFalse(result["firstUnadmittedCapacityObservation"]["snapshotAcquired"])
            self.assertFalse(result["firstUnadmittedCapacityObservation"]["signalAuthority"])

    def test_one_reused_pid_cannot_block_cleanup_of_another_known_identity(self):
        import tempfile
        with tempfile.TemporaryDirectory() as folder:
            monitor, api = self.make_monitor(folder)
            api.children_by_parent = {}
            api.states[1003] = self.identity(1003, 1001)
            self.add_witness(monitor, api.states[1003])
            api.states[1002]["startMicroseconds"] += 1
            monitor.before_cleanup()
            result, signals = self.close_with_fixture_signals(monitor, api, {1003})
            self.assertEqual([pid for pid, _ in signals], [1003])
            self.assertFalse(monitor.rows[1002]["closed"])
            self.assertTrue(monitor.rows[1003]["closed"])
            self.assertFalse(result["closed"])
            self.assertTrue(any("reused" in row["message"] for row in result["failures"]))

    def test_provisional_pid_never_receives_signal_authority_in_fallback(self):
        import tempfile
        with tempfile.TemporaryDirectory() as folder:
            monitor, api = self.make_monitor(folder)
            api.states[3001] = self.identity(3001, 777)
            monitor.unadmitted[3001] = {"observed": None, "parentBefore": self.identity(1001),
                "parentAfter": None, "reason": "FIXTURE_UNCONFIRMED_PARENT", "positiveAbsence": False,
                "signalAuthority": False, "firstObservedMonotonic": 0}
            monitor._failure(ValueError("original observation failure retained"))
            monitor.before_cleanup()
            result, signals = self.close_with_fixture_signals(monitor, api, {1002})
            self.assertEqual([pid for pid, _ in signals], [1002])
            self.assertNotIn(3001, monitor.rows)
            self.assertFalse(result["closed"])
            self.assertEqual(result["processRecordAccounting"]["unresolvedProvisional"], 1)
            self.assertFalse(result["unadmittedObservations"][0]["signalAuthority"])

    def test_full_trace_or_event_budget_retains_failure_and_allows_known_cleanup(self):
        import tempfile
        policy = self.helper.metadata_v1_paired_history(self.cfg)
        for budget in ("events", "traceBytes"):
            with self.subTest(budget=budget), tempfile.TemporaryDirectory() as folder:
                monitor, api = self.make_monitor(folder, policy)
                if budget == "events": monitor.events = policy[budget]
                else: monitor.bytes_written = policy[budget]
                with self.assertRaises(ValueError) as failure:
                    monitor._event("one-event-too-many")
                monitor._failure(failure.exception)
                monitor.before_cleanup()
                result, signals = self.close_with_fixture_signals(monitor, api, {1002})
                self.assertEqual([pid for pid, _ in signals], [1002])
                self.assertEqual(result["processRecordAccounting"]["unclosedTotal"], 0)
                self.assertIsNotNone(result["cleanupTraceFailure"])
                self.assertFalse(result["closed"])
                self.assertLessEqual(result["events"], policy["events"])
                self.assertLessEqual(result["traceBytes"], policy["traceBytes"])

    def test_final_trace_failure_cannot_leave_a_successful_closure_receipt(self):
        import tempfile
        with tempfile.TemporaryDirectory() as folder:
            monitor, api = self.make_monitor(folder)
            monitor.rows[1002]["closed"] = True;api.states.pop(1002)
            monitor.events = self.monitor.MAX_EVENTS - 1
            result, signals = self.close_with_fixture_signals(monitor, api, set())
            self.assertFalse(signals)
            self.assertEqual(result["processRecordAccounting"]["unclosedTotal"], 0)
            self.assertFalse(result["closed"])
            self.assertTrue(result["failures"])
            self.assertIsNotNone(result["cleanupTraceFailure"])

    def test_trace_failure_inside_growth_poll_stops_before_child_enumeration(self):
        import tempfile
        with tempfile.TemporaryDirectory() as folder:
            monitor, api = self.make_monitor(folder)
            api.states[1001]["ppid"] = 777  # Same lifetime/user; a witnessed transition emits an event.
            monitor.events = self.monitor.MAX_EVENTS
            monitor.before_cleanup()
            self.assertTrue(monitor.cleanup_known_only)
            self.assertFalse(api.enumerations)
            self.assertNotIn(9000, api.snapshots)
            result, signals = self.close_with_fixture_signals(monitor, api, {1002})
            self.assertEqual([pid for pid, _ in signals], [1002])
            self.assertEqual(result["processRecordAccounting"]["unclosedTotal"], 0)
            self.assertFalse(result["closed"])
            self.assertTrue(result["cleanupTraceFailure"])


class MetadataFull20ReuseTests(unittest.TestCase):
    """Portable adoption guards, using explicit fixtures; no native acceptance."""
    def setUp(self):
        from pathlib import Path
        from Scripts.Runtime import current_preparation_reuse as helper
        self.helper = helper
        self.cfg = json.loads((Path(__file__).resolve().parents[3] /
            "Scripts/ProductSplit/sdk_mini_composition_inputs.json").read_text())["metadataResourceActivationV1"]
        self.reuse = copy.deepcopy(self.cfg["full20Reuse"])

    def test_whole_policy_rejects_origin_assets_claims_and_unplanned_calls(self):
        self.assertEqual(self.helper.metadata_v1_full20_policy(self.cfg), self.reuse)
        mutations = [lambda p: p["origin"].update(sourceCommit="e" * 40),
            lambda p: p["publication"]["assets"][0].update(sha256="0" * 64),
            lambda p: p["claims"].update(originalOverall="PASS"),
            lambda p: p["accounting"]["orderedDirectLabels"].append("original-nativescript-preparer")]
        for mutate in mutations:
            changed = copy.deepcopy(self.cfg); mutate(changed["full20Reuse"])
            with self.subTest(mutation=mutate), self.assertRaisesRegex(ValueError, "complete original"):
                self.helper.metadata_v1_full20_policy(changed)

    def metadata(self):
        o, p = self.reuse["origin"], self.reuse["artifact"]
        run = {"id": o["runID"], "run_attempt": o["runAttempt"], "workflow_id": o["workflowID"],
               "head_sha": o["sourceCommit"], "status": "completed", "conclusion": "failure"}
        job = {"id": o["jobID"], "run_id": o["runID"], "head_sha": o["sourceCommit"],
               "status": "completed", "conclusion": "failure"}
        artifact = {"id": p["id"], "name": p["name"], "size_in_bytes": p["bytes"], "expired": False,
                    "digest": "sha256:" + p["sha256"], "workflow_run": {
                        "id": o["runID"], "head_sha": o["sourceCommit"]}}
        return run, job, artifact

    def test_literal_failed_run_and_whole_artifact_identity_are_mandatory(self):
        self.helper.metadata_v1_full20_metadata(*self.metadata(), self.reuse)
        for index, key, bad in ((0, "conclusion", "success"), (0, "run_attempt", 2),
                (1, "head_sha", "e" * 40), (2, "expired", True), (2, "digest", "sha256:" + "0" * 64)):
            values = self.metadata(); values[index][key] = bad
            with self.subTest(index=index, key=key), self.assertRaisesRegex(ValueError, "Literal failed"):
                self.helper.metadata_v1_full20_metadata(*values, self.reuse)

    def release_catalog(self):
        p = self.reuse["publication"]
        release = {"id": p["releaseID"], "tag_name": p["releaseTag"],
            "target_commitish": p["targetCommit"], "draft": False,
            "assets": [{"id": r["id"], "name": r["name"], "size": r["bytes"], "digest": "sha256:" + r["sha256"]}
                       for r in p["assets"]]}
        rows = [{"archive": r["name"], "bytes": r["bytes"], "checksum": r["sha256"]}
                for r in p["assets"] if r["name"] != "native-artifacts.json"]
        # These are metadata-join fixtures. Original load_catalog/verify still
        # validate real target kinds, install paths, ZIPs and native slices.
        catalog = {"state": "published", "sourceCommit": p["targetCommit"], "scope": "full",
                   "releaseTag": p["releaseTag"], "missingTargets": [],
                   "artifacts": rows[:15], "supportArtifacts": rows[15:]}
        return release, catalog

    def test_all_twenty_one_live_asset_identities_and_full_catalog_are_bound(self):
        self.helper.metadata_v1_full20_release(*self.release_catalog(), self.reuse)
        changes = [lambda r, c: r["assets"][0].update(id=1),
            lambda r, c: r["assets"][0].update(digest="sha256:" + "0" * 64),
            lambda r, c: c.update(sourceCommit=self.helper.METADATA_V1_CONTROL_BASE),
            lambda r, c: c["supportArtifacts"].pop(),
            lambda r, c: c["artifacts"][0].update(checksum="0" * 64)]
        for mutate in changes:
            release, catalog = self.release_catalog(); mutate(release, catalog)
            with self.subTest(mutation=mutate), self.assertRaises(ValueError):
                self.helper.metadata_v1_full20_release(release, catalog, self.reuse)

    def test_failed_or_unclosed_preparation_cannot_be_adopted_from_overall_failure(self):
        from pathlib import Path
        from unittest.mock import patch
        closed = {"exitCode": 0, "closed": True, "signals": [],
                  "descendantClosure": {"closed": True, "failures": []}}
        activation = {"status": "FAIL", "directOwnerCalls": 60,
            "commands": [copy.deepcopy(closed) for _ in range(60)],
            "failure": {"type": "ValueError",
                "message": "The genuine paired owner must close before post-build source readback"}}
        for change in (lambda a: a.update(status="PASS"),
                       lambda a: a["commands"][41].update(exitCode=65),
                       lambda a: a["commands"][42]["descendantClosure"].update(closed=False)):
            bad = copy.deepcopy(activation); change(bad)
            def read(path, pin, maximum):
                self.assertEqual(Path(path).name, "metadata-v1-activation.receipt.json")
                return json.dumps(bad).encode()
            with self.subTest(change=change), patch.object(self.helper, "checked", side_effect=read), \
                 self.assertRaises(ValueError):
                self.helper.metadata_v1_full20_originals(Path("/portable-fixture"), self.reuse)

    def test_complete559_and28_payload_sources_plus_fresh_runtime_remain_required(self):
        from unittest.mock import patch
        MetadataPreparedExportContextTests.setUp(self)
        context = MetadataPreparedExportContextTests.checked(self)
        self.host.update(runtime={"fixture": "original27.2-arm64"}, origin={"run": "original199"},
                         counts={"host": 191, "lifecycle": 7, "relocatedCLI": 1},
                         sdkInputSHA256=context["sdkInputSHA256"])
        files = [{"path": name, "bytes": row["payload"]["bytes"], "sha256": row["payload"]["sha256"]}
                 for name, row in sorted(context["files"].items())[:28]]
        previous = {"context": copy.deepcopy(context), "host": copy.deepcopy(self.host),
            "qualification": {"sourceProof": {"files": files}},
            "published": {"inputSHA256": copy.deepcopy(context["nativeInputSHA256"])}}
        def run(current=context, host=None):
            return self.helper.metadata_v1_full20_source_join(current, previous,
                self.roots["payload"], host or self.host, self.value)
        with patch.object(self.helper, "live", return_value=None):
            self.assertEqual(run()["exportInputFiles"], 559)
            changed = copy.deepcopy(context)
            changed["files"]["sdk/input-384"]["prepared"]["sha256"] = "0" * 64
            with self.assertRaisesRegex(ValueError, "export source identity"): run(changed)
            host = copy.deepcopy(self.host); host["runtime"] = {"fixture": "different-runtime"}
            with self.assertRaisesRegex(ValueError, "actual runtime"): run(host=host)
            path = self.roots["payload"] / files[0]["path"]; original = path.read_bytes()
            path.write_bytes(original + b"unreviewed")
            with self.assertRaises(ValueError): run()

    def test_current_generated_fixture_and_product_changes_reject_without_binary_reuse(self):
        row = {"bytes": 1, "sha256": "1" * 64, "gitBlob": "2" * 40, "mode": "100644"}
        correction = self.helper.metadata_v1_consumer_correction(self.cfg)
        old = {"rows": {"product/original.swift": dict(row), "fixtures/original.json": dict(row),
                        correction["path"]: dict(correction["before"])},
               "count": 3, "generatedInputIdentities": {"fixtures/original.json": dict(row)}}
        current = copy.deepcopy(old)
        current["rows"][correction["path"]] = dict(correction["after"])
        self.assertFalse(self.helper.metadata_v1_full20_prepared_join(current, old, self.cfg)["miniAppBinaryReused"])
        for key, name in (("rows", "product/original.swift"),
                          ("generatedInputIdentities", "fixtures/original.json")):
            changed = copy.deepcopy(current); changed[key][name]["sha256"] = "0" * 64
            with self.subTest(key=key), self.assertRaises(ValueError):
                self.helper.metadata_v1_full20_prepared_join(changed, old, self.cfg)

    def test_new_owner_rejects_unplanned_producer_and_wrong_guard_children_before_execution(self):
        from Scripts.ProductSplit import sdk_mini_composition as controller
        owner = controller.MetadataV1Owner.__new__(controller.MetadataV1Owner)
        owner.reuse_policy = self.reuse
        owner.rows = []
        with self.assertRaisesRegex(ValueError, "ordered38"):
            owner.run(["node", "Scripts/NativeScript/prepare-ios-dependencies.mjs"],
                      "original-nativescript-preparer", 3600)
        owner.rows = [None] * 11
        with self.assertRaisesRegex(ValueError, "ordered38"):
            owner.run(["python3", "original-reader"], "original-host151-sdk404-admission", 600, child_debit=12)
        owner.rows = [None] * 38
        with self.assertRaisesRegex(ValueError, "ordered38"):
            owner.run(["git", "status"], "unplanned-extra-call", 30)

    def test_original_guard_reference_cannot_be_misrepresented_as_its_missing_body(self):
        reference = {"path": "/Users/runner/work/_temp/hanlin-sdk06-metadata-v1-46833284586-1/donor/build/app-split-evidence/host-refresh/native-launcher-admission.json",
            "bytes": 6760, "sha256": "53f5b7034e46c9cc40b5d7c1f532f0f851e6f6f8723fb59db46ad0f0e77722d6"}
        result = self.helper.metadata_v1_full20_guard_reference(reference, copy.deepcopy(reference))
        self.assertTrue(result["referenceEnvelopeRecovered"])
        self.assertFalse(result["referencedBodyRecovered"])
        wrong = dict(reference, bytes=252)
        with self.assertRaisesRegex(ValueError, "reference envelope"):
            self.helper.metadata_v1_full20_guard_reference(reference, wrong)
        with self.assertRaisesRegex(ValueError, "reference envelope"):
            self.helper.metadata_v1_full20_guard_reference(wrong, wrong)

    def test_wrong_whole_artifact_rejects_before_any_custody_directory(self):
        import tempfile
        from pathlib import Path
        from unittest.mock import patch
        with tempfile.TemporaryDirectory() as folder, patch.object(self.helper, "live", return_value=None):
            root = Path(folder).resolve(); archive = root / "wrong.zip"; archive.write_bytes(b"wrong-original")
            destination = root / "absent-custody"
            with self.assertRaisesRegex(ValueError, "Whole original d2d"):
                self.helper.metadata_v1_extract_full20(archive, destination, self.reuse)
            self.assertFalse(destination.exists())



class MetadataConsumerCorrectionTests(unittest.TestCase):
    """Current source projection only; original native acceptance is not replayed."""
    def setUp(self):
        from pathlib import Path
        from Scripts.Runtime import current_preparation_reuse as helper
        from Scripts.ProductSplit import sdk_mini_composition as controller
        self.helper, self.controller = helper, controller
        self.root = Path(__file__).resolve().parents[3]
        self.value = json.loads((self.root / "Scripts/ProductSplit/sdk_mini_composition_inputs.json").read_text())
        self.cfg = self.value["metadataResourceActivationV1"]
        self.correction = helper.metadata_v1_consumer_correction(self.cfg)

    def project(self, value):
        from types import SimpleNamespace
        original = SimpleNamespace(module=lambda *_: self.helper)
        owner = SimpleNamespace(live=lambda: None)
        policy = json.loads((self.root / "Scripts/ProductSplit/sdk06_metadata_resources_v1.json").read_text())
        return self.controller.metadata_v1_projection(value, policy, original, owner)

    def test_projection_preserves_original_row_and_requires_exact_current_bytes(self):
        import tempfile
        from pathlib import Path
        from unittest.mock import patch
        original = copy.deepcopy(self.value)
        projected = self.project(self.value)
        name = self.correction["path"]
        old = next(row for row in self.value["outsideSourceRows"] if row["path"] == name)
        new = next(row for row in projected["outsideSourceRows"] if row["path"] == name)
        self.assertEqual({key: old[key] for key in self.helper.IDENTITY_KEYS}, self.correction["before"])
        self.assertEqual({key: new[key] for key in self.helper.IDENTITY_KEYS}, self.correction["after"])
        self.assertEqual(self.value, original)
        for mutation in ("old-sha", "duplicate", "shared"):
            changed = copy.deepcopy(self.value)
            row = next(row for row in changed["outsideSourceRows"] if row["path"] == name)
            if mutation == "old-sha": row["sha256"] = "0" * 64
            elif mutation == "duplicate": changed["outsideSourceRows"].append(copy.deepcopy(row))
            else: changed["sharedSourceRows"].append(copy.deepcopy(row))
            with self.subTest(mutation=mutation), self.assertRaisesRegex(ValueError, "historical consumer"):
                self.project(changed)
        with tempfile.TemporaryDirectory() as folder:
            wrong = Path(folder) / "adapter.swift"
            wrong.write_bytes((self.root / name).read_bytes() + b"\n// Unreviewed change\n")
            actual_identity = self.controller.file_identity
            def observe(path, maximum, owner):
                return actual_identity(wrong if Path(path) == self.root / name else path, maximum, owner)
            with patch.object(self.controller, "file_identity", side_effect=observe):
                with self.assertRaisesRegex(ValueError, "corrected whole source"):
                    self.project(self.value)
        self.assertEqual(self.value, original)

    def test_full20_join_requires_both_exact_consumer_images(self):
        name = self.correction["path"]
        original = {"rows": {name: dict(self.correction["before"])}, "count": 1,
                    "generatedInputIdentities": {}}
        current = copy.deepcopy(original)
        current["rows"][name] = dict(self.correction["after"])
        joined = self.helper.metadata_v1_full20_prepared_join(current, original, self.cfg)
        self.assertEqual(joined["currentConsumerCorrection"], self.correction)
        self.assertFalse(joined["miniAppBinaryReused"])
        self.assertEqual(joined["newNativeAcceptance"], "NOT_RUN")
        for role in ("current", "original"):
            for key in self.helper.IDENTITY_KEYS:
                changed = copy.deepcopy(current if role == "current" else original)
                changed["rows"][name][key] = 0 if key == "bytes" else "invalid"
                with self.subTest(role=role, field=key), self.assertRaisesRegex(ValueError, "exact original"):
                    self.helper.metadata_v1_full20_prepared_join(
                        changed if role == "current" else current,
                        changed if role == "original" else original, self.cfg)
        for role in ("current", "original"):
            changed = {"rows": {}, "count": 0, "generatedInputIdentities": {}}
            with self.subTest(missing=role), self.assertRaises(ValueError):
                self.helper.metadata_v1_full20_prepared_join(
                    changed if role == "current" else current,
                    changed if role == "original" else original, self.cfg)

    def test_correction_policy_and_current_delta_cannot_expand_or_relabel(self):
        for key in ("schema", "parentCommit", "path", "before", "after"):
            changed = copy.deepcopy(self.cfg)
            changed["currentConsumerCorrection"][key] = "unreviewed"
            with self.subTest(field=key), self.assertRaisesRegex(ValueError, "exact versioned"):
                self.helper.metadata_v1_consumer_correction(changed)
        for paths in (list(self.helper.METADATA_V1_CONTROL_PATHS),
                      self.cfg["control"]["paths"] + [self.cfg["control"]["paths"][0]],
                      self.cfg["control"]["paths"] + ["Package.swift"]):
            changed = copy.deepcopy(self.cfg); changed["control"]["paths"] = paths
            with self.subTest(paths=paths), self.assertRaises(ValueError):
                self.helper.metadata_v1_accounting(changed)
        unchanged_origin = copy.deepcopy(self.cfg["full20Reuse"])
        self.helper.metadata_v1_accounting(self.cfg)
        self.assertEqual(self.cfg["full20Reuse"], unchanged_origin)
        self.assertEqual(unchanged_origin["origin"]["sourceCommit"], self.helper.METADATA_V1_CONTROL_BASE)
        self.assertNotEqual(unchanged_origin["origin"]["sourceCommit"], self.cfg["control"]["parentCommit"])

class MetadataPairedOwnerReceiptTests(unittest.TestCase):
    def setUp(self):
        import tempfile
        from pathlib import Path
        from unittest.mock import patch
        from Scripts.Runtime import current_preparation_reuse as helper
        self.helper = helper
        self.folder = tempfile.TemporaryDirectory()
        self.addCleanup(self.folder.cleanup)
        self.path = Path(self.folder.name).resolve() / "paired-owner.command.json"
        live = patch.object(helper, "live", return_value=None)
        live.start()
        self.addCleanup(live.stop)
        history = {"revision": helper.METADATA_V1_HISTORY_REVISION,
                   "cumulativeProcessRecords": 32768, "events": 98304,
                   "traceBytes": 64 * 1024**2}
        self.cfg = {"pairedHistoryPolicy": {
            "revision": helper.METADATA_V1_HISTORY_REVISION,
            "monitor": {"path": "Scripts/ProductSplit/LifetimeDiagnostic/darwin_owned_processes.py",
                        **helper.METADATA_V1_HISTORY_MONITOR},
            "command": {"label": "original-current-cross-product3",
                        "argv": ["python3", "Scripts/ProductSplit/run_paired_acceptance.py"],
                        "timeoutSeconds": 9000},
            "limits": history}}
        self.receipt = {
            "closed": True, "signals": [],
            "argv": ["python3", "Scripts/ProductSplit/run_paired_acceptance.py"],
            "exitCode": 1, "timeoutSeconds": 9000,
            "descendantClosure": {"historyPolicy": history, "closed": True, "failures": []}}

    def write_receipt(self, receipt):
        import hashlib
        body = (json.dumps(receipt, indent=2, sort_keys=True) + "\n").encode()
        self.path.write_bytes(body)
        return {"path": str(self.path), "bytes": len(body),
                "sha256": hashlib.sha256(body).hexdigest()}

    def test_large_receipt_is_read_without_relabeling_failed_owner(self):
        receipt = copy.deepcopy(self.receipt)
        receipt["syntheticRetainedEvidence"] = "x" * (1024**2 + 1)
        pin = self.write_receipt(receipt)
        with self.assertRaisesRegex(ValueError, "Bounded owned regular original"):
            self.helper.checked(self.path, pin, 1024**2)
        actual = self.helper.metadata_v1_paired_owner_receipt(pin, self.cfg)
        self.assertEqual(actual, receipt)
        self.assertEqual(actual["exitCode"], 1)
        self.assertEqual(self.path.read_bytes(), (json.dumps(receipt, indent=2, sort_keys=True) + "\n").encode())

    def test_over_128mib_rejects_before_body_read(self):
        from pathlib import Path
        from unittest.mock import patch
        maximum = 128 * 1024**2
        with self.path.open("xb") as stream:
            stream.truncate(maximum + 1)
        pin = {"path": str(self.path), "bytes": maximum + 1, "sha256": "0" * 64}
        with patch.object(Path, "read_bytes", side_effect=AssertionError("No oversized body allocation")):
            with self.assertRaisesRegex(ValueError, "Bounded owned regular original"):
                self.helper.metadata_v1_paired_owner_receipt(pin, self.cfg)

    def test_wrong_owner_history_deadline_or_closure_rejects(self):
        changes = [
            ("argv", ["python3", "unrelated.py"]),
            ("timeoutSeconds", 9001),
            ("closed", False), ("signals", [15]), ("exitCode", 2),
            ("descendantClosure", {"historyPolicy": dict(self.receipt["descendantClosure"]["historyPolicy"],
                                                        cumulativeProcessRecords=2048),
                                   "closed": True, "failures": []}),
            ("descendantClosure", {"historyPolicy": self.receipt["descendantClosure"]["historyPolicy"],
                                   "closed": False, "failures": []}),
            ("descendantClosure", {"historyPolicy": self.receipt["descendantClosure"]["historyPolicy"],
                                   "closed": True, "failures": [{"type": "retainedFailure"}]})]
        for key, value in changes:
            changed = copy.deepcopy(self.receipt)
            changed[key] = value
            with self.subTest(field=key, value=value):
                pin = self.write_receipt(changed)
                with self.assertRaises(ValueError):
                    self.helper.metadata_v1_paired_owner_receipt(pin, self.cfg)

    def test_changed_pin_and_unreviewed_size_policy_reject(self):
        from unittest.mock import patch
        pin = self.write_receipt(self.receipt)
        for field, value in (("sha256", "0" * 64), ("bytes", pin["bytes"] + 1)):
            with self.subTest(field=field), self.assertRaisesRegex(ValueError, "Whole original differs"):
                self.helper.metadata_v1_paired_owner_receipt(dict(pin, **{field: value}), self.cfg)
        changed = copy.deepcopy(self.cfg)
        changed["pairedHistoryPolicy"]["limits"]["traceBytes"] *= 2
        with patch.object(self.helper, "checked", side_effect=AssertionError("Reject policy before file read")):
            with self.assertRaisesRegex(ValueError, "source-pinned paired history"):
                self.helper.metadata_v1_paired_owner_receipt(pin, changed)


# These tests exercise only the new control predicates. Fixture outputs below are
# synthetic; they confer no Host, compiler, simulator or release acceptance.
class MetadataCurrentHostProducerTests(unittest.TestCase):
    def setUp(self):
        from Scripts.Runtime import current_preparation_reuse as helper
        self.helper = helper
        self.value = json.loads(helper.SPEC.read_text())
        self.cfg = self.value["metadataResourceActivationV1"]
        self.policy = self.cfg["currentSDKHostRefreshV1"]
        self.head = "c" * 40
        self.values = [self.head, "d" * 40, helper.METADATA_CURRENT_BASE,
            helper.METADATA_V1_PAYLOAD_TREE, "5e78c697d77ef5cea5104abd0dc4d46635b2adf3",
            "a1299db2cf317e5b0c112301e5a5e4c04075015f", "f9e7c11a8557dfa1e2caefafd77752c9f66452ed",
            helper.METADATA_V1_CONTROL_BASE_TREE, helper.METADATA_V1_ACCOUNTING_BASE,
            helper.METADATA_V1_DONOR, helper.METADATA_V1_ACTIVATION_BASE_TREE,
            helper.METADATA_V1_PAYLOAD, helper.METADATA_V1_ACCOUNTING_BASE_TREE,
            helper.METADATA_V1_ACTIVATION_BASE, helper.METADATA_V1_SUCCESSOR_BASE_TREE,
            helper.METADATA_V1_CONTROL_BASE, helper.METADATA_CURRENT_PREVIOUS_BASE_TREE,
            helper.METADATA_V1_SUCCESSOR_BASE, helper.METADATA_CURRENT_BASE_TREE,
            helper.METADATA_CURRENT_PREVIOUS_BASE]
        self.delta = ["M\t" + name for name in helper.METADATA_CURRENT_PATHS]
        self.source = helper.metadata_current_identity(self.values, self.delta, self.head)

    @staticmethod
    def identity(body):
        import hashlib
        return {"bytes": len(body), "sha256": hashlib.sha256(body).hexdigest(),
                "gitBlob": hashlib.sha1(b"blob " + str(len(body)).encode() + b"\0" + body).hexdigest(),
                "mode": "100644"}

    def test_current_parent_and_all_historical_links_remain_distinct(self):
        self.assertEqual(self.source["parent"], "f67b2ad3f237a9a204570c5a06954a41cecb99f5")
        self.assertEqual(self.source["payloadCommit"], self.helper.METADATA_V1_PAYLOAD)
        self.assertEqual(self.source["historicalFull20Revision"], self.helper.METADATA_V1_FULL20_REUSE)
        for index in [0, *range(2, 20)]:
            bad = list(self.values); bad[index] = "0" * 40
            with self.subTest(index=index), self.assertRaises(ValueError):
                self.helper.metadata_current_identity(bad, self.delta, self.head)
        for values in (self.values[:16], self.values + ["e" * 40],
                       [self.values[0], "not-a-tree", *self.values[2:]]):
            with self.assertRaises(ValueError):
                self.helper.metadata_current_identity(values, self.delta, self.head)
        for delta in (self.delta[:-1], self.delta + ["M\tunowned.swift"],
                      ["D\t" + self.helper.METADATA_CURRENT_PATHS[0], *self.delta[1:]]):
            with self.assertRaises(ValueError):
                self.helper.metadata_current_identity(self.values, delta, self.head)

    def test_entire_current_policy_and_real_original_producers_are_bound(self):
        self.assertEqual(self.helper.metadata_current_policy(self.value), self.policy)
        mutations = [
            ("parentCommit", "0" * 40), ("parentTree", "0" * 40),
            ("controlPaths", self.policy["controlPaths"] + ["unowned.swift"]),
            ("preparedDocumentationPaths", self.policy["preparedDocumentationPaths"][:-1]),
            ("originalProducers", {}),
            ("limits", dict(self.policy["limits"], activeSeconds=12481)),
            ("accounting", dict(self.policy["accounting"], maximumFreshChargedCalls=82)),
        ]
        for key, replacement in mutations:
            changed = copy.deepcopy(self.value)
            changed["metadataResourceActivationV1"]["currentSDKHostRefreshV1"][key] = replacement
            with self.subTest(key=key), self.assertRaises(ValueError):
                self.helper.metadata_current_policy(changed)

    def sdk_fixture(self):
        import hashlib
        correction = self.cfg["currentConsumerCorrection"]
        documents = {name: self.identity(("current generated fixture " + name).encode())
                     for name in self.policy["preparedDocumentationPaths"]}
        names = [correction["path"], *documents, *["synthetic-source/" + str(i) for i in range(399)]]
        old = {"sourceInputs": [{"path": name, "sha256": hashlib.sha256(name.encode()).hexdigest()}
                                for name in sorted(names)]}
        for row in old["sourceInputs"]:
            if row["path"] == correction["path"]:
                row["sha256"] = correction["before"]["sha256"]
        current = copy.deepcopy(old)
        for row in current["sourceInputs"]:
            if row["path"] == correction["path"]:
                row["sha256"] = correction["after"]["sha256"]
            elif row["path"] in documents:
                row["sha256"] = documents[row["path"]]["sha256"]
        for sdk in (old, current):
            self.sdk_digest(sdk)
        return old, current, documents

    @staticmethod
    def sdk_digest(sdk):
        import hashlib
        sdk["inputSHA256"] = hashlib.sha256(json.dumps(sdk["sourceInputs"],
            ensure_ascii=False, separators=(",", ":")).encode()).hexdigest()

    def test_current_sdk404_requires_the_real_adapter_and_four_document_receipts(self):
        old, current, documents = self.sdk_fixture()
        frozen = copy.deepcopy((old, current, documents))
        result = self.helper.metadata_current_sdk_join(old, current, documents, self.cfg)
        self.assertEqual(result["files"], 404)
        self.assertEqual(set(result["actualChangedPaths"]),
                         set(documents) | {self.cfg["currentConsumerCorrection"]["path"]})
        self.assertNotEqual(result["oldInputSHA256"], result["currentInputSHA256"])
        self.assertEqual((old, current, documents), frozen)
        with self.assertRaises(ValueError):
            self.helper.metadata_current_sdk_join(old, old, documents, self.cfg)
        changed = copy.deepcopy(documents)
        changed[next(iter(changed))]["sha256"] = "0" * 64
        with self.assertRaises(ValueError):
            self.helper.metadata_current_sdk_join(old, current, changed, self.cfg)
        with self.assertRaises(ValueError):
            self.helper.metadata_current_sdk_join(old, current, {}, self.cfg)

    def test_unrelated_sdk404_inputs_duplicate_members_and_false_digests_reject(self):
        old, current, documents = self.sdk_fixture()
        for kind in ("unrelated", "duplicate", "missing", "digest", "adapter"):
            changed = copy.deepcopy(current)
            if kind == "unrelated":
                next(row for row in changed["sourceInputs"] if row["path"].startswith("synthetic-source/"))["sha256"] = "0" * 64
            elif kind == "duplicate":
                changed["sourceInputs"][-1] = dict(changed["sourceInputs"][-2])
            elif kind == "missing":
                changed["sourceInputs"].pop()
            elif kind == "adapter":
                next(row for row in changed["sourceInputs"] if row["path"] ==
                     self.cfg["currentConsumerCorrection"]["path"])["sha256"] = self.cfg["currentConsumerCorrection"]["before"]["sha256"]
            self.sdk_digest(changed)
            if kind == "digest":
                changed["inputSHA256"] = "0" * 64
            with self.subTest(kind=kind), self.assertRaises(ValueError):
                self.helper.metadata_current_sdk_join(old, changed, documents, self.cfg)

    def catalog_fixture(self):
        import hashlib
        old = self.policy["originalCatalog"]["body"].encode()
        self.assertEqual(len(old), 29918)
        self.assertEqual(hashlib.sha256(old).hexdigest(),
                         "9f5d6a4a6ccedf178b5f8d19344474735af5d35d5b36a34dbfa71e1f14d2d6ba")
        current = json.loads(old)
        current.update(state="prepared", sourceCommit=self.head)
        node = next(row for row in current["supportArtifacts"] if row["target"] == "HanlinNodeHostSupport")
        node.update(bytes=node["bytes"] + 1, checksum=hashlib.sha256(b"synthetic new Host support").hexdigest())
        self.catalog_tag(current)
        return old, current

    @staticmethod
    def catalog_tag(catalog):
        import hashlib
        rows = catalog["artifacts"] + catalog["supportArtifacts"]
        digest = hashlib.sha256(json.dumps({row["target"]: row["checksum"] for row in rows},
            sort_keys=True, separators=(",", ":")).encode()).hexdigest()
        catalog.update(contentSHA256=digest, releaseTag="sdk-native-v1-" + digest)
        for row in rows:
            row["url"] = "https://github.com/" + catalog["repository"] + "/releases/download/" + \
                catalog["releaseTag"] + "/" + row["archive"]

    def test_complete_catalog_preserves_nineteen_whole_archives_and_literal_origin(self):
        old, current = self.catalog_fixture()
        frozen = copy.deepcopy(current)
        relation = self.helper.metadata_current_catalog_relation(old, current, self.source, self.policy)
        self.assertEqual(relation["unchangedWholeArchives"], 19)
        self.assertEqual(relation["changedArchiveTargets"], ["HanlinNodeHostSupport"])
        self.assertEqual(len(relation["archiveRows"]), 20)
        self.assertEqual(current, frozen)
        self.assertEqual(self.helper.metadata_current_catalog_relation(
            old, dict(current, state="published"), self.source, self.policy), relation)

    def test_stale_catalog_relabelled_host_and_any_second_changed_archive_reject(self):
        old, current = self.catalog_fixture()
        candidates = [json.loads(old), dict(current, sourceCommit=self.helper.METADATA_V1_PAYLOAD),
                      dict(current, releaseTag=json.loads(old)["releaseTag"])]
        stale_host = copy.deepcopy(current)
        old_node = next(row for row in json.loads(old)["supportArtifacts"] if row["target"] == "HanlinNodeHostSupport")
        next(row for row in stale_host["supportArtifacts"] if row["target"] == "HanlinNodeHostSupport").update(old_node)
        self.catalog_tag(stale_host); candidates.append(stale_host)
        second = copy.deepcopy(current)
        second["artifacts"][0]["checksum"] = "0" * 64
        self.catalog_tag(second); candidates.append(second)
        partial = copy.deepcopy(current); partial["supportArtifacts"].pop(); candidates.append(partial)
        changed_input = copy.deepcopy(current)
        changed_input["inputSHA256"][next(iter(changed_input["inputSHA256"]))] = "0" * 64
        candidates.append(changed_input)
        oversized = copy.deepcopy(current)
        next(row for row in oversized["supportArtifacts"] if row["target"] == "HanlinNodeHostSupport")["bytes"] = 128 * 1024**2 + 1
        self.catalog_tag(oversized); candidates.append(oversized)
        for index, candidate in enumerate(candidates):
            with self.subTest(index=index), self.assertRaises(ValueError):
                self.helper.metadata_current_catalog_relation(old, candidate, self.source, self.policy)
        with self.assertRaises(ValueError):
            self.helper.metadata_current_catalog_relation(old + b"\n", current, self.source, self.policy)

    def test_prepared_join_keeps_byte_identity_while_retaining_each_host_metadata(self):
        correction = self.cfg["currentConsumerCorrection"]
        documents = {name: self.identity(("actual current fixture " + name).encode())
                     for name in self.policy["preparedDocumentationPaths"]}
        before_rows = {name: self.identity(("old fixture " + name).encode()) for name in documents}
        before_rows[correction["path"]] = dict(correction["before"])
        before_rows["unchanged.swift"] = self.identity(b"unchanged")
        before_rows["fixture.json"] = self.identity(b"unchanged fixture")
        before = {"rows": before_rows, "count": len(before_rows), "generatedInputIdentities": {
            name: dict(before_rows[name], metadata=["old filesystem"])
            for name in [*documents, "fixture.json"]}}
        after = copy.deepcopy(before)
        after["rows"].update(documents)
        after["rows"][correction["path"]] = dict(correction["after"])
        after["generatedInputIdentities"] = {name: dict(after["rows"][name], metadata=["new filesystem"])
                                             for name in before["generatedInputIdentities"]}
        host = {"preparedDocumentOutputs": documents}
        self.helper.metadata_current_prepared_join(after, before, self.cfg, host)
        for name in [correction["path"], "unchanged.swift", "fixture.json", *documents]:
            changed = copy.deepcopy(after)
            changed["rows"][name]["sha256"] = "0" * 64
            with self.subTest(name=name), self.assertRaises(ValueError):
                self.helper.metadata_current_prepared_join(changed, before, self.cfg, host)
        changed = copy.deepcopy(after)
        changed["generatedInputIdentities"]["fixture.json"]["mode"] = "100755"
        with self.assertRaises(ValueError):
            self.helper.metadata_current_prepared_join(changed, before, self.cfg, host)

    def test_exact_schedule_charges_46_plus_24_plus_1_with_original_ceilings(self):
        route = self.policy["accounting"]
        self.assertEqual(len(route["orderedDirectLabels"]), 46)
        self.assertEqual(route["guardChildren"], {"current-original-host191-admission": 24,
                                                "original-companion-export": 1})
        charges = []
        for index, label in enumerate(route["orderedDirectLabels"]):
            charges.append(self.helper.metadata_current_schedule_step(self.policy, index, label,
                route["timeoutSecondsByLabel"][label], route["guardChildren"].get(label, 0))["chargedCalls"])
        self.assertEqual(sum(charges), 71)
        self.assertEqual(self.policy["limits"]["directOwnerCap"], 80)
        self.assertEqual(self.policy["limits"]["aggregateOwnerAndGuardCap"], 82)
        self.assertEqual(self.policy["limits"]["activeSeconds"], 12480)
        self.assertEqual(self.policy["limits"]["jobMinutes"], 210)
        self.assertEqual(self.helper.metadata_current_budget(45, 24, 2), 71)
        self.assertEqual(self.helper.metadata_current_budget(23, 24, 1), 48)

    def test_reordered_repeated_extra_or_extended_deadline_call_rejects(self):
        route = self.policy["accounting"]
        label = route["orderedDirectLabels"][0]
        for index, selected, seconds, debit in ((1, label, 30, 0), (46, label, 30, 0),
                (0, label, 31, 0), (0, label, 30, 1), (0, "unplanned-producer", 30, 0)):
            with self.subTest(index=index, label=selected, seconds=seconds, debit=debit), self.assertRaises(ValueError):
                self.helper.metadata_current_schedule_step(self.policy, index, selected, seconds, debit)
        index = route["orderedDirectLabels"].index("current-original-host191")
        with self.assertRaises(ValueError):
            self.helper.metadata_current_schedule_step(self.policy, index, "current-original-host191", 3601, 0)
        with self.assertRaises(ValueError):
            self.helper.metadata_current_budget(46, 25, 1)

    def test_old_host_receipt_stops_before_any_current_source_read(self):
        from unittest.mock import patch
        with patch.object(self.helper, "metadata_current_policy", return_value=self.policy), \
             patch.object(self.helper, "whole", side_effect=AssertionError("Stale Host must reject first")):
            for status, schema, executed in (("REUSED_VERIFIED_COMPLETED_HOST441_PASS", "historical", False),
                    ("EXECUTED_PASS", self.helper.METADATA_CURRENT_SCHEMA, False)):
                with self.subTest(status=status), self.assertRaises(ValueError):
                    self.helper.metadata_current_host_sources(
                        {"schema": schema, "status": status, "executedCurrentHostTests": executed}, self.value)

    def observe_fixture(self, action, returncode=0):
        from pathlib import Path
        from tempfile import TemporaryDirectory
        from unittest.mock import patch
        import subprocess
        class Process:
            pid = 70001
            def poll(self):
                return returncode
        launches = []
        def launch(*args, **kwargs):
            launches.append((args, kwargs))
            return Process()
        with TemporaryDirectory() as temporary:
            path = Path(temporary) / "audit.json"
            with patch.object(subprocess, "Popen", side_effect=launch) as original, \
                 patch.object(self.helper, "live", return_value=None):
                try:
                    result = self.helper.metadata_current_observe_host(action, path, self.head)
                    failure = None
                except ValueError as error:
                    result, failure = None, error
                self.assertIs(subprocess.Popen, original)
                audit = json.loads(path.read_text())
            return result, failure, audit, launches

    def test_host24_recorder_preserves_order_arguments_and_actual_closure(self):
        import subprocess
        commands = self.helper.metadata_current_host_commands(self.head)
        marker = {"FIXTURE_ONLY": "not-native"}
        def action():
            for argv in commands:
                subprocess.Popen(argv, cwd="/fixture-current-source", env=marker)
            return "fixture-only"
        result, failure, audit, launches = self.observe_fixture(action)
        self.assertIsNone(failure)
        self.assertEqual(result[0], "fixture-only")
        self.assertEqual(audit["commandInvocationCount"], 24)
        self.assertEqual(audit["actualStartedChildren"], 24)
        self.assertTrue(audit["allStartedChildrenClosed"])
        self.assertTrue(all(row["closed"] and row["returncode"] == 0 for row in audit["commands"]))
        self.assertEqual([args[0] for args, _ in launches], commands)
        self.assertTrue(all(kwargs == {"cwd": "/fixture-current-source", "env": marker}
                            for _, kwargs in launches))

    def test_host24_recorder_rejects_short_extra_wrong_failed_or_unclosed_reads(self):
        import subprocess
        commands = self.helper.metadata_current_host_commands(self.head)
        for name, selected, code in (("short", commands[:-1], 0),
                ("extra", commands + [commands[0]], 0), ("wrong", [["not-allowed"]], 0),
                ("failed", commands, 2), ("unclosed", commands, None)):
            def action(selected=selected):
                for argv in selected:
                    subprocess.Popen(argv)
            result, failure, audit, launches = self.observe_fixture(action, code)
            with self.subTest(name=name):
                self.assertIsNone(result)
                self.assertIsInstance(failure, ValueError)
                self.assertLessEqual(len(launches), 24)
                self.assertEqual(audit["maximumChildren"], 24)
                if name == "unclosed":
                    self.assertFalse(audit["allStartedChildrenClosed"])



if __name__ == "__main__":
    unittest.main()


class MetadataCurrentHostRecoveryTests(unittest.TestCase):
    """Synthetic file fixtures exercise the observed failure; no native acceptance credit."""
    def setUp(self):
        from pathlib import Path
        from tempfile import TemporaryDirectory
        from types import SimpleNamespace
        from unittest.mock import patch
        import hashlib
        from Scripts.ProductSplit import sdk_mini_composition as control
        from Scripts.Runtime import current_preparation_reuse as helper
        from Scripts.SDK import native_artifacts as native
        self.control, self.helper, self.native = control, helper, native
        self.temporary = TemporaryDirectory(); self.addCleanup(self.temporary.cleanup)
        self.root = Path(self.temporary.name).resolve()
        self.addCleanup(patch.stopall)
        patch.object(control, "ROOT", self.root).start()
        self.evidence = self.root / "build/app-split-evidence"; self.evidence.mkdir(parents=True)
        self.cache = self.root / "owned-cache"; self.cache.mkdir()
        self.assets = self.root / "original-assets"; self.assets.mkdir()
        def record(path):
            body = Path(path).read_bytes()
            return {"path": str(path), "bytes": len(body), "sha256": hashlib.sha256(body).hexdigest()}
        def put(path, body):
            Path(path).parent.mkdir(parents=True, exist_ok=True); Path(path).write_bytes(body)
            return record(path)
        def json_put(path, value):
            return put(path, (json.dumps(value, sort_keys=True, indent=2) + "\n").encode())
        self.original = SimpleNamespace(record=record, put=put, json_put=json_put)
        self.owner = SimpleNamespace(live=lambda: None, helper=helper, rows=[])
        self.prefix = "Scripts/NativeScript/node_modules/@nativescript/ios/framework/internal/metadata-generator-arm64/bin/"
        self.names = [self.prefix + n for n in ("build-step-metadata-generator.py", "build-step-metadata-generator-upstream.py")]
        self.wrapper = b"# synthetic control fixture\n# HANLIN_METADATA_WRAPPER_V1\n"
        self.upstream = b"# synthetic original npm fixture\nprint('upstream')\n"
        self.put = put
        self.wrapper_path = self.root / "Scripts/NativeScript/build-step-metadata-generator-wrapper.py"
        put(self.wrapper_path, self.wrapper)
        put(self.root / "Scripts/NativeScript/build-metadata-tool.py", b"synthetic patch source")
        put(self.root / "build/nativescript-metadata-tool/bin/objc-metadata-generator", b"synthetic generator")
        provenance = {"architecture": "arm64", "generatorSHA256": hashlib.sha256(b"synthetic generator").hexdigest(),
                      "patchSourceSHA256": hashlib.sha256(b"synthetic patch source").hexdigest()}
        json_put(self.root / "build/nativescript-metadata-tool/provenance.json", provenance)
        for name in ("native-api-usage.json", "dependency-closure.json"):
            put(self.root / "Packages/HanlinNativeScriptRuntime/Artifacts" / name, b"{}\n")
        self.provenance = provenance
        put(self.root / self.names[0], self.upstream)
        (self.root / self.names[0]).chmod(0o755)
        self.make_archive()

    def make_archive(self, mode=0o100755, duplicate=False):
        import hashlib, os, zipfile
        archive = self.assets / "HanlinNativeScriptHostSupport.zip"
        if hasattr(self, "link") and self.link.exists(): self.link.unlink()
        with zipfile.ZipFile(archive, "w", zipfile.ZIP_DEFLATED) as packed:
            for name, body in zip(self.names, (self.wrapper, self.upstream)):
                item = zipfile.ZipInfo("HanlinNativeScriptHostSupport/" + name)
                item.create_system = 3; item.external_attr = mode << 16
                packed.writestr(item, body)
            if duplicate:
                import warnings
                with warnings.catch_warnings():
                    warnings.simplefilter("ignore", UserWarning)
                    packed.writestr(item, self.upstream)
        body = archive.read_bytes(); digest = hashlib.sha256(body).hexdigest()
        self.link = self.cache / (digest + "-" + archive.name); os.link(archive, self.link)
        paths = list(self.native.SUPPORT_GROUPS["HanlinNativeScriptHostSupport"]["paths"]) + self.names
        row = {"target": "HanlinNativeScriptHostSupport", "archive": archive.name,
               "root": "HanlinNativeScriptHostSupport", "bytes": len(body), "checksum": digest,
               "installPaths": paths, "metadataTool": self.provenance}
        catalog = {"supportArtifacts": [row], "inputSHA256": {
            "Scripts/NativeScript/build-step-metadata-generator-wrapper.py": hashlib.sha256(self.wrapper).hexdigest()}}
        raw = json.dumps(catalog); catalog_path = self.assets / "native-artifacts.json"
        catalog_path.write_text(raw)
        self.owner.current_policy = {"originalCatalog": {"body": raw}}
        self.adopted = {"catalog": catalog, "catalogPath": catalog_path, "assets": self.assets}
        self.archive = archive

    def restore(self):
        return self.control.metadata_current_restore_launchers(self.original, self.native, self.owner,
                                                               self.evidence, self.adopted, self.cache)

    def test_real_file_restoration_recovers_both_original_members_after_npm(self):
        from pathlib import Path
        before = self.archive.read_bytes()
        result = self.restore()
        proof = json.loads(Path(result["path"]).read_text())
        self.assertEqual((self.root / self.names[0]).read_bytes(), self.wrapper)
        self.assertEqual((self.root / self.names[1]).read_bytes(), self.upstream)
        self.assertTrue(all((self.root / name).stat().st_mode & 0o777 == 0o755 for name in self.names))
        self.assertEqual(self.archive.read_bytes(), before)
        self.assertEqual(proof["status"], "EXACT_ORIGINAL_D2D_LAUNCHERS_RESTORED_AFTER_NPM")
        self.assertTrue(proof["originalExporterGuardRetained"])
        self.assertFalse(proof["upstreamSynthesized"])
        self.assertEqual(proof["extraOwnerOrGuardCommands"], 0)
        self.assertEqual(len(proof["rows"]), 2)

    def test_unknown_preimage_rejects_before_replacing_either_launcher(self):
        self.put(self.root / self.names[0], b"unexpected third-party launcher")
        with self.assertRaisesRegex(ValueError, "Unknown launcher preimage"):
            self.restore()
        self.assertEqual((self.root / self.names[0]).read_bytes(), b"unexpected third-party launcher")
        self.assertFalse((self.root / self.names[1]).exists())
        self.assertFalse((self.evidence / "consumer-host-refresh-v1/native-launcher-originals").exists())

    def test_changed_original_archive_is_never_a_restoration_source(self):
        with self.archive.open("ab") as stream: stream.write(b"changed")
        with self.assertRaisesRegex(ValueError, "whole identity"):
            self.restore()
        self.assertEqual((self.root / self.names[0]).read_bytes(), self.upstream)
        self.assertFalse((self.root / self.names[1]).exists())

    def test_duplicate_or_nonregular_archive_member_rejects_before_mutation(self):
        for mode, duplicate in ((0o120755, False), (0o100644, False), (0o100755, True)):
            self.make_archive(mode, duplicate)
            reason = "ambiguous" if duplicate else "bounded regular executable"
            with self.subTest(mode=mode, duplicate=duplicate), self.assertRaisesRegex(ValueError, reason):
                self.restore()
            self.assertEqual((self.root / self.names[0]).read_bytes(), self.upstream)
            self.assertFalse((self.root / self.names[1]).exists())

    def test_alias_destination_is_never_replaced(self):
        path = self.root / self.names[0]; path.unlink()
        target = self.root / "outside-launcher"; target.write_bytes(self.upstream)
        path.symlink_to(target)
        with self.assertRaisesRegex(ValueError, "aliases"):
            self.restore()
        self.assertTrue(path.is_symlink())
        self.assertEqual(target.read_bytes(), self.upstream)

    def checkpoint_fixture(self):
        import hashlib
        from unittest.mock import patch
        patch.dict("os.environ", {"GITHUB_RUN_ID": "123", "GITHUB_RUN_ATTEMPT": "1"}).start()
        source = {"commit": "c" * 40, "tree": "d" * 40}
        archive = self.root / "build/runtime-host/RuntimeHostResources.zip"
        self.put(archive, b"synthetic producer byte-retention fixture; no native claim")
        self.original.json_put(self.root / "build/runtime-host/host-metadata.json",
                               {"archiveSha256": hashlib.sha256(archive.read_bytes()).hexdigest()})
        logs = {}
        for name in ("host-tests-current.log", "package-lifecycle.log", "miniapp-cli-relocation.log"):
            record = self.put(self.evidence / name, ("synthetic " + name + "\n").encode())
            record["path"] = (self.evidence / name).relative_to(self.root).as_posix(); logs[name] = record
        self.original.json_put(self.evidence / "host-test-evidence.json", {
            "status": "EXECUTED_PASS", "executedCurrentHostTests": True,
            "currentSourceBinding": {"sourceCommit": source["commit"], "sourceTree": source["tree"],
                                     "runID": "123", "runAttempt": "1"}, "currentLogs": logs})
        log = self.put(self.evidence / "composition-metadata-v1-current-original-host191.log", b"synthetic closed producer\n")
        command = {"argv": ["bash", "Scripts/Runtime/prepare-runtime-host-sdk-mini-composition.sh"],
                   "exitCode": 0, "closed": True, "signals": [], "original": log,
                   "descendantClosure": {"closed": True, "failures": []}}
        self.original.json_put(self.evidence / "composition-metadata-v1-current-original-host191.command.json", command)
        self.owner.rows = [command]
        return source, archive

    def test_original_bytes_and_receipts_survive_a_later_export_failure(self):
        from pathlib import Path
        source, archive = self.checkpoint_fixture()
        result = self.control.metadata_current_checkpoint_host(self.original, self.owner, self.evidence, source)
        try:
            raise ValueError("synthetic later exporter refusal")
        except ValueError:
            pass
        receipt = json.loads(Path(result["path"]).read_text())
        self.assertEqual(Path(receipt["archive"]["path"]).read_bytes(), archive.read_bytes())
        self.assertEqual(Path(receipt["originalMetadata"]["path"]).read_bytes(),
                         (self.root / "build/runtime-host/host-metadata.json").read_bytes())
        self.assertTrue(receipt["admissionStillRequired"])
        self.assertEqual(receipt["export"], "NOT_RUN")
        self.assertEqual(receipt["publication"], "NOT_RUN")
        self.assertEqual(set(receipt["originalCurrentLogs"]),
                         {"host-tests-current.log", "package-lifecycle.log", "miniapp-cli-relocation.log"})

    def test_changed_archive_cannot_be_custodied_as_the_producers_package(self):
        source, archive = self.checkpoint_fixture()
        archive.write_bytes(b"changed package")
        with self.assertRaisesRegex(ValueError, "metadata disagree"):
            self.control.metadata_current_checkpoint_host(self.original, self.owner, self.evidence, source)
        self.assertFalse((self.evidence / "consumer-host-refresh-v1/Host-for-export.original.zip").exists())


class MetadataCurrentHostCLIRoutingTests(unittest.TestCase):
    def test_actual_main_routes_v2_and_preserves_historical_and_default_cli(self):
        import os
        from pathlib import Path
        import subprocess
        import sys

        controller = Path(__file__).resolve().parents[2] / "ProductSplit/sdk_mini_composition.py"
        # Execute the entire real script as __main__. Stop at the selected
        # producer's call event, before its body can perform native work.
        harness = r'''
import json
import runpy
import sys
controller = sys.argv[1]
route_arguments = sys.argv[2:]
def observe_entry(frame, event, argument):
    if (event == "call" and frame.f_code.co_filename == controller
            and frame.f_code.co_name in {"metadata_current_main", "metadata_v1_main", "main"}):
        sys.setprofile(None)
        print(json.dumps({"selected": frame.f_code.co_name, "producerBodyExecuted": False}))
        raise SystemExit(0)
sys.argv = [controller, *route_arguments]
sys.setprofile(observe_entry)
runpy.run_path(controller, run_name="__main__")
raise SystemExit("The actual CLI did not select a recognized producer")
'''
        cases = (
            ("hanlin-sdk06-current-sdk-host-v2", ["metadata-resources-v1"], "metadata_current_main"),
            (None, ["metadata-resources-v1"], "metadata_v1_main"),
            ("hanlin-sdk06-current-sdk-host-v2", [], "main"),
            (None, [], "main"),
        )
        for revision, arguments, expected in cases:
            environment = dict(os.environ, PYTHONDONTWRITEBYTECODE="1")
            environment.pop("SDK06_CURRENT_HOST_REVISION", None)
            if revision is not None:
                environment["SDK06_CURRENT_HOST_REVISION"] = revision
            with self.subTest(revision=revision, arguments=arguments):
                process = subprocess.run(
                    [sys.executable, "-B", "-c", harness, str(controller), *arguments],
                    cwd=controller.parents[2], env=environment, text=True,
                    capture_output=True, timeout=15)
                self.assertEqual(process.returncode, 0, process.stderr)
                self.assertEqual(json.loads(process.stdout),
                                 {"selected": expected, "producerBodyExecuted": False})
