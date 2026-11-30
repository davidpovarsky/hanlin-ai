"""One pure boundary control; no Git, producer, process, filesystem or native run."""
import copy
import hashlib
import json
from pathlib import Path
import stat
import sys
import unittest

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "ProductSplit" / "HostedMigration"))
from generated_audit_roundtrip import DOCUMENTS, JSON_DOCUMENTS, PROFILES, qualify_documents


def raw_json(value):
    return (json.dumps(value, indent=2) + "\n").encode()


def replace_raw(snapshot, name, raw):
    snapshot[name]["raw"] = raw
    row = list(snapshot[name]["native"])
    row[6] = len(raw)
    snapshot[name]["native"] = tuple(row)


def fixture(actual_profile):
    profile = copy.deepcopy(actual_profile)
    before, generated = {}, {}
    for number, name in enumerate(DOCUMENTS):
        if name in JSON_DOCUMENTS:
            old = raw_json({"sourceCommit": profile["recordedCommits"][name],
                            "uncommittedSourcePaths": [], "sourceEvidence": {"stable": [1, 2]}})
            new = raw_json({"sourceCommit": profile["revision"],
                            "uncommittedSourcePaths": [], "sourceEvidence": {"stable": [1, 2]}})
            # Synthetic fixture authority, never represented as actual producer bytes.
            profile["jsonBindings"][name] = {"bytes": len(old), "sha256": hashlib.sha256(old).hexdigest()}
        elif name == DOCUMENTS[2]:
            tail = "`. Exact current file hashes and line anchors are in [the JSON matrix](extension-reachability.json).\n"
            old = ("# Source-only matrix\n\nBase commit: `" + profile["recordedCommits"][DOCUMENTS[1]] + tail).encode()
            new = ("# Source-only matrix\n\nBase commit: `" + profile["revision"] + tail).encode()
        else:
            old = new = b"# Exact manifest reference\nAll original rows remain.\n"
        identity = (2064, 1000 + number, stat.S_IFREG | 0o644, 501, 20, 1)
        before[name] = {"raw": old, "native": (*identity, len(old), 100, 100)}
        generated[name] = {"raw": new, "native": (*identity, len(new), 200, 200)}
    tracked = b"\0".join(p.encode() for p in (DOCUMENTS[1], DOCUMENTS[2], DOCUMENTS[3])) + b"\0"
    return before, generated, profile, tracked


class GeneratedAuditBoundaryControl(unittest.TestCase):
    def test_only_exact_audit_provenance_is_restorable(self):
        negatives = (
            "additional_json_value", "additional_json_key", "json_whitespace", "nonempty_uncommitted",
            "stale_generated_commit", "unexpected_before_commit", "stale_baseline_binding",
            "duplicate_json_key", "markdown_body", "markdown_second_commit_line", "manifest_body",
            "extra_tracked_path", "missing_tracked_path", "duplicate_tracked_path", "incomplete_nul",
            "staged_change", "missing_document", "inode_change", "mode_change", "owner_change",
            "group_change", "hardlink_change", "symlink_change", "oversized_document",
        )
        for actual_profile in PROFILES.values():
            before, generated, profile, tracked = fixture(actual_profile)
            original = copy.deepcopy((before, generated, profile))
            with self.subTest(label=profile["label"], case="qualified"):
                self.assertEqual(qualify_documents(before, generated, profile, tracked, b""),
                                 [DOCUMENTS[1], DOCUMENTS[2], DOCUMENTS[3]])
                self.assertEqual((before, generated, profile), original)
            for case in negatives:
                old, new, policy = copy.deepcopy(original)
                paths, staged = tracked, b""
                name = DOCUMENTS[3]
                value = json.loads(new[name]["raw"])
                if case == "additional_json_value":
                    value["sourceEvidence"]["stable"] = [1, 3]
                    replace_raw(new, name, raw_json(value))
                elif case == "additional_json_key":
                    value["newField"] = "not provenance"
                    replace_raw(new, name, raw_json(value))
                elif case == "json_whitespace":
                    replace_raw(new, name, json.dumps(value, separators=(",", ":")).encode() + b"\n")
                elif case == "nonempty_uncommitted":
                    value["uncommittedSourcePaths"] = ["AI_HLY/Changed.swift"]
                    replace_raw(new, name, raw_json(value))
                elif case == "stale_generated_commit":
                    value["sourceCommit"] = policy["recordedCommits"][name]
                    replace_raw(new, name, raw_json(value))
                elif case == "unexpected_before_commit":
                    value = json.loads(old[name]["raw"])
                    value["sourceCommit"] = "0" * 40
                    replace_raw(old, name, raw_json(value))
                    policy["jsonBindings"][name] = {"bytes": len(old[name]["raw"]),
                                                    "sha256": hashlib.sha256(old[name]["raw"]).hexdigest()}
                elif case == "stale_baseline_binding":
                    policy["jsonBindings"][name]["sha256"] = "0" * 64
                elif case == "duplicate_json_key":
                    raw = new[name]["raw"].replace(b'{\n', b'{\n  "sourceCommit": "' + policy["revision"].encode() + b'",\n', 1)
                    replace_raw(new, name, raw)
                elif case == "markdown_body":
                    replace_raw(new, DOCUMENTS[2], new[DOCUMENTS[2]]["raw"] + b"Extra source claim.\n")
                elif case == "markdown_second_commit_line":
                    replace_raw(new, DOCUMENTS[2], new[DOCUMENTS[2]]["raw"] * 2)
                elif case == "manifest_body":
                    replace_raw(new, DOCUMENTS[0], new[DOCUMENTS[0]]["raw"] + b"New field.\n")
                elif case == "extra_tracked_path":
                    paths += b"AI_HLY/RuntimeChanged.swift\0"
                elif case == "missing_tracked_path":
                    paths = (DOCUMENTS[1] + "\0").encode()
                elif case == "duplicate_tracked_path":
                    paths += (DOCUMENTS[1] + "\0").encode()
                elif case == "incomplete_nul":
                    paths = paths[:-1]
                elif case == "staged_change":
                    staged = (DOCUMENTS[1] + "\0").encode()
                elif case == "missing_document":
                    del new[DOCUMENTS[0]]
                elif case == "oversized_document":
                    replace_raw(new, DOCUMENTS[0], b"x" * (1048576 + 1))
                else:
                    identity = list(new[name]["native"])
                    index, replacement = {
                        "inode_change": (1, 9000), "mode_change": (2, stat.S_IFREG | 0o755),
                        "owner_change": (3, 502), "group_change": (4, 21),
                        "hardlink_change": (5, 2), "symlink_change": (2, stat.S_IFLNK | 0o777),
                    }[case]
                    identity[index] = replacement
                    new[name]["native"] = tuple(identity)
                with self.subTest(label=policy["label"], case=case):
                    with self.assertRaises(RuntimeError):
                        qualify_documents(old, new, policy, paths, staged)


if __name__ == "__main__":
    unittest.main(verbosity=2)
