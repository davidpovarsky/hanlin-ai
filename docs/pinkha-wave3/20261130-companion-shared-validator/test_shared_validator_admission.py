"""Three new pure boundary checks on exact source and authentic historical vectors."""
import ast
import copy
import hashlib
import json
import os
from pathlib import Path
import re
import unittest


class SharedValidatorAdmission(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.root = Path(os.environ["HANLIN_SHARED_VALIDATOR_SOURCE_ROOT"])
        helper = (cls.root / "helper.py").read_text()
        assert hashlib.sha256(helper.encode()).hexdigest() == \
            "df2ae62b71e62c0f9258ec8af664f75a247eae89cb5432d921199ae58bee16b4"
        cls.value = json.loads((cls.root / "spec.json").read_text())
        cls.predecessor = json.loads((cls.root / "predecessor-census.json").read_text())
        cls.physical = json.loads((cls.root / "current-census.json").read_text())
        cls.previous_source = json.loads((cls.root / "restore.receipt.json").read_text())["prepared"]["source"]
        assert cls.previous_source["commit"] == "19a2914573ae281f2cb41510abd78e4543d63734"
        names = {"require", "shared_assistant_correction", "shared_assistant_source_selection",
                 "join_shared_assistant_preparation_source", "join_companion_preparation_source",
                 "join_family_preparation_source", "join_fixture_preparation_source", "fixture_source_selection",
                 "join_current_preparation_source", "join_prepared_source", "compare_census"}
        nodes = [node for node in ast.parse(helper).body if isinstance(node, ast.FunctionDef) and node.name in names]
        assert {node.name for node in nodes} == names and len(nodes) == len(names)
        cls.ns = {"json": json, "hashlib": hashlib, "re": re,
                  "IDENTITY_KEYS": ("bytes", "sha256", "gitBlob", "mode")}
        exec(compile(ast.Module(body=nodes, type_ignores=[]), "exact-pure-helper-definitions", "exec"), cls.ns)

    def test_exact_two_source_selection_refuses_extra_or_forged_rows(self):
        value = copy.deepcopy(self.value)
        initial = copy.deepcopy(value)
        proof = self.ns["shared_assistant_source_selection"](value)
        self.assertEqual(proof["status"], "EXACT_840_UNCHANGED_OUTSIDE_ROWS_PLUS_TWO_VALIDATOR_RELOCATIONS")
        self.assertEqual(value, initial)
        cases = []
        changed = copy.deepcopy(value)
        changed["outsideSourceRows"][0]["bytes"] += 1
        cases.append(("third-source-change", changed))
        changed = copy.deepcopy(value)
        changed["outsideSourceRows"][0]["mode"] = "100755"
        cases.append(("unrelated-mode-change", changed))
        changed = copy.deepcopy(value)
        changed["outsideSourceRows"].append(copy.deepcopy(changed["outsideSourceRows"][0]))
        cases.append(("duplicate-membership", changed))
        changed = copy.deepcopy(value)
        changed["preparationEvidenceReuse"]["sharedAssistantSourceCorrection"]["rows"][0]["after"]["bytes"] += 1
        cases.append(("forged-declaration", changed))
        changed = copy.deepcopy(value)
        changed["preparationEvidenceReuse"]["sharedAssistantSourceCorrection"]["originalOutsideSourceRows"]["sha256"] = "0" * 64
        cases.append(("forged-beforeimage-fingerprint", changed))
        for name, current in cases:
            with self.subTest(name=name), self.assertRaises(ValueError):
                self.ns["shared_assistant_source_selection"](current)

    def test_only_exact_failed19a_parent_and_original_chain_are_admitted(self):
        # These two synthetic IDs are isolated unit vectors, never claimed as a Git publication.
        head, tree = "a" * 40, "b" * 40
        previous = copy.deepcopy(self.previous_source)
        current = {**previous, "commit": head, "tree": tree,
                   "parent": previous["commit"], "sharedAssistantPredecessor": previous}
        original = copy.deepcopy(current)
        historical = self.value["preparationEvidenceReuse"]["source"]
        self.ns["join_companion_preparation_source"](current, historical, self.value, head)
        self.assertEqual(current, original)
        cases = []
        changed = copy.deepcopy(current)
        changed["parent"] = "4f1be30b4ee52e1d7836eea87464cf082382a4bf"
        cases.append(("skip-failed19a-parent", changed))
        changed = copy.deepcopy(current)
        changed["sharedAssistantPredecessor"]["tree"] = "c" * 40
        cases.append(("wrong-original-tree", changed))
        changed = copy.deepcopy(current)
        changed["sourceBaseCommit"] = "d" * 40
        cases.append(("changed-historical-authority", changed))
        changed = copy.deepcopy(current)
        changed["sharedAssistantPredecessor"]["sharedAssistantPredecessor"] = {}
        cases.append(("recursive-ancestor-substitution", changed))
        for name, candidate in cases:
            with self.subTest(name=name), self.assertRaises(ValueError):
                self.ns["join_companion_preparation_source"](candidate, historical, self.value, head)

    def test_whole_physical_census_requires_both_exact_relocations(self):
        cfg = self.value["preparationEvidenceReuse"]
        current = copy.deepcopy(self.physical)
        for delta in cfg["sharedAssistantSourceCorrection"]["rows"]:
            current["rows"][delta["path"]].update(delta["after"])
        initial = copy.deepcopy(current)
        result = self.ns["compare_census"](current, self.predecessor, cfg)
        self.assertEqual(result["sharedAssistantSourceDifference"], cfg["sharedAssistantSourceCorrection"]["rows"])
        self.assertEqual(current, initial)
        first = cfg["sharedAssistantSourceCorrection"]["rows"][0]["path"]
        changed = copy.deepcopy(current)
        changed["rows"][first]["bytes"] += 1
        with self.subTest(name="different-physical-validator"), self.assertRaises(ValueError):
            self.ns["compare_census"](changed, self.predecessor, cfg)
        changed = copy.deepcopy(current)
        changed["rows"]["Packages/HanlinAgentSDK/Package.swift"]["bytes"] += 1
        with self.subTest(name="unrelated-compiled-dependency"), self.assertRaises(ValueError):
            self.ns["compare_census"](changed, self.predecessor, cfg)
        old = copy.deepcopy(self.predecessor)
        old["rows"][first]["sha256"] = "0" * 64
        with self.subTest(name="forged-authentic-predecessor-body"), self.assertRaises(ValueError):
            self.ns["compare_census"](current, old, cfg)
