#!/usr/bin/env python3
"""Read frozen text/AST only; never import or execute reviewed collectors."""
import ast
import copy
import datetime
import gzip
import hashlib
import json
from pathlib import Path
import re
from urllib.parse import quote

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "observations" / "static-bindings.json"
REVISION = "1b41c57d91f5c14eaff36560eb115fe2b5c9c894"
PREFIX = "docs/runtime/linux/ordinary-local-source-batch-20261209/"
BASE_SHA = "6017fd1cffa47b46995cd72091972c97df38bda3f4cc6e5e14f940075c49d9eb"
OUTER_SHA = "bc5487757e3d80cdab85af86409acbdcda890513d362f2d711dc18505e3df87e"
HELPERS = ["StopOperation", "DeadlineExceeded", "require", "sha", "now", "encoded", "unique_json", "EvidenceWriter", "save", "url_for", "NoRedirect", "deadline_signal", "cancellation_signal", "arm", "immutable_blob", "authenticate_api", "request_once", "main"]
NAMES = {
    "bzip2": ["bzip2-1.0.4-makefile-CFLAGS.patch", "bzip2-1.0.4-man-links.patch", "bzip2-1.0.2-progress.patch", "bzip2-1.0.3-no-test.patch", "saneso.patch", "bzip2.pc.in"],
    "ncurses": ["cleanup-pkgconfig-ldflags.patch"],
    "readline": ["fix-ncurses-underlinking.patch", "inputrc"],
}
REVISIONS = {"bzip2": "33283848034c9885d984c8e8697c645c57324938", "ncurses": "ab3642382454a22a21319ef99ee271d18233b069", "readline": "a854c03acdac188901fb012f7acbee70a36e8041"}
VERSIONS = {"bzip2": ("1.0.8", "6"), "ncurses": ("6.6_p20261114", "0"), "readline": ("8.3.3", "1")}
EXCLUDED = ["readline83-001.patch", "readline83-002.patch", "readline83-003.patch"]
checks = []

def sha(data):
    return hashlib.sha256(data).hexdigest()

def gitblob(data):
    return hashlib.sha1(b"blob " + str(len(data)).encode() + b"\0" + data).hexdigest()

def check(name, value, detail=None):
    checks.append({"check": name, "passed": bool(value), "detail": detail})

def js(data):
    return json.loads(data)

def ast_dump(node):
    return ast.dump(node, include_attributes=False)

class NormalizeStrings(ast.NodeTransformer):
    def visit_Constant(self, node):
        return ast.copy_location(ast.Constant(value="<STRING>"), node) if isinstance(node.value, str) else node

def normalize_strings(node):
    return ast_dump(NormalizeStrings().visit(copy.deepcopy(node)))

def definitions(tree):
    return {n.name: n for n in tree.body if isinstance(n, (ast.FunctionDef, ast.ClassDef, ast.AsyncFunctionDef))}

def assignments(tree):
    return {n.targets[0].id: n for n in tree.body if isinstance(n, ast.Assign) and len(n.targets) == 1 and isinstance(n.targets[0], ast.Name)}

source_snapshot = js(gzip.decompress((ROOT / "source-read.json.gz").read_bytes()))
reference_snapshot = js(gzip.decompress((ROOT / "references-read.json.gz").read_bytes()))
check("frozen_source_revision", source_snapshot["revision"] == REVISION)
check("frozen_source_prefix", source_snapshot["prefix"] == PREFIX)
src = {}
for row in source_snapshot["files"]:
    path = row["path"]
    rel = path.removeprefix(PREFIX)
    b = row["text"].encode("utf-8")
    check("source_blob:" + rel, path.startswith(PREFIX) and len(b) == row["bytes"] and sha(b) == row["sha256"] and gitblob(b) == row["gitBlob"])
    check("source_materialized:" + rel, (ROOT / "source" / rel).read_bytes() == b)
    src[rel] = b
check("source_counts", len(src) == source_snapshot["fileCount"] == 28 and sum(map(len, src.values())) == source_snapshot["totalBytes"] == 230338)
refs = {}
for row in reference_snapshot["files"]:
    b = row["text"].encode("utf-8")
    check("reference_blob:" + row["path"], len(b) == row["bytes"] and sha(b) == row["sha256"] and gitblob(b) == row["gitBlobID"])
    refs[(row["gitCommit"], row["path"])] = row
check("reference_counts", len(refs) == 21 and sum(x["bytes"] for x in refs.values()) == 114924)
manifest = js(src["manifest.json"])
check("manifest_hash", sha(src["manifest.json"]) == "d8bacc0d1742caf7ed74c62f09ba0f87cc0175da93b3e787e8c6b0aa98ed2d3b")
check("manifest_exact_paths", {x["path"] for x in manifest["files"]} == set(src) - {"manifest.json"} and len(manifest["files"]) == 27)
for row in manifest["files"]:
    b = src[row["path"]]
    check("manifest_payload:" + row["path"], len(b) == row["bytes"] and sha(b) == row["sha256"])
batch = js(src["batch-plan.json"])
check("batch_plan_hash", sha(src["batch-plan.json"]) == "d50d960057395640057b77af1c8af9cb037d9c07dec6534a9076e1f941b98fd2")
base_ref = batch["collectorBaseline"]
base = refs[(base_ref["gitCommit"], base_ref["path"])]["text"]
check("original_collector_identity", sha(base.encode()) == BASE_SHA and len(base.encode()) == 30650)
base_tree = ast.parse(base)
base_defs = definitions(base_tree)
base_assigns = assignments(base_tree)
outer_ref = batch["originalOuterBaseline"]
outer_text = refs[(outer_ref["gitCommit"], outer_ref["path"])]["text"].encode()
check("original_outer_exact_bytes", src["original-unit6-outer.py.txt"] == outer_text and sha(outer_text) == OUTER_SHA)
outer_plan = js(src["outer-preparation.json"])
check("outer_is_preparation_only", outer_plan["status"] == "PREPARED_IDENTITY_MAP_NOT_EXECUTABLE_DISPATCH" and outer_plan["outputOrOuterDirectoriesCreated"] is False and outer_plan["networkRequests"] == 0)
result_profiles = []
for name, names in NAMES.items():
    collector_b = src[name + "/collect_support.py"]
    collector = collector_b.decode()
    spec = js(src[name + "/specification.json"])
    plan = js(src[name + "/plan.json"])
    scope = js(src[name + "/source-scope.json"])
    bindings = js(src[name + "/reference-bindings.json"])
    reuse = js(src[name + "/reuse-analysis.json"])
    tree = ast.parse(collector)
    defs = definitions(tree)
    assigns = assignments(tree)
    unchanged = []
    changed = []
    for dn, dn_old in base_defs.items():
        dn_new = defs.get(dn)
        equal = dn_new is not None and ast_dump(dn_old) == ast_dump(dn_new) and ast.get_source_segment(base, dn_old) == ast.get_source_segment(collector, dn_new)
        (unchanged if equal else changed).append(dn)
    check(name + ":exact_definition_set", set(defs) == set(base_defs))
    check(name + ":18_helper_byte_and_ast_parity", unchanged == HELPERS, unchanged)
    check(name + ":only_validate_and_run_changed", changed == ["validate_spec", "run"], changed)
    check(name + ":run_string_only_ast_change", normalize_strings(defs["run"]) == normalize_strings(base_defs["run"]))
    imports = [ast_dump(x) for x in tree.body if isinstance(x, (ast.Import, ast.ImportFrom))]
    old_imports = [ast_dump(x) for x in base_tree.body if isinstance(x, (ast.Import, ast.ImportFrom))]
    check(name + ":imports_unchanged", imports == old_imports)
    check(name + ":top_level_node_shape", [type(n).__name__ for n in tree.body] == [type(n).__name__ for n in base_tree.body])
    check(name + ":entrypoint_ast_unchanged", ast_dump(tree.body[-1]) == ast_dump(base_tree.body[-1]))
    assignment_changes = []
    for key in sorted(set(assigns) | set(base_assigns)):
        a, b = base_assigns.get(key), assigns.get(key)
        if a is None or b is None or ast_dump(a) != ast_dump(b):
            assignment_changes.append({"name": key, "before": ast.get_source_segment(base, a) if a else None, "after": ast.get_source_segment(collector, b) if b else None})
    check(name + ":declared_reuse_matches", reuse["definitionsUnchangedInASTAndBytes"] == unchanged and reuse["changedDefinitions"] == changed and reuse["collectorSHA256"] == sha(collector_b))
    profile_refs = []
    for doc in bindings["documents"]:
        saved = refs[(doc["gitCommit"], doc["path"])]
        check(name + ":reference_pointer:" + doc["path"], all(saved[k] == doc[k] for k in ("bytes", "gitBlobID", "gitCommit", "path", "sha256")))
        profile_refs.append(saved)
    recipe_ref = next(x for x in profile_refs if x["path"].endswith("/APKBUILD"))
    lexical_ref = next(x for x in profile_refs if x["path"].endswith("/lexical-declarations.json"))
    auth_ref = next(x for x in profile_refs if x["path"].endswith("/authenticated-source.json"))
    recipe = recipe_ref["text"]
    recipe_b = recipe.encode()
    lexical = js(lexical_ref["text"])
    auth = js(auth_ref["text"])
    check(name + ":recipe_api_binding", auth["ref"] == auth["commit_id"] == REVISIONS[name] and auth["file_path"] == "main/" + name + "/APKBUILD" and auth["file_name"] == "APKBUILD" and auth["blob_id"] == auth["computedGitBlob"] == gitblob(recipe_b) and auth["content_sha256"] == auth["decodedSHA256"] == sha(recipe_b) and auth["size"] == auth["decodedBytes"] == len(recipe_b))
    declarations = lexical["declarations"]
    for field, expected in zip(("pkgname", "pkgver", "pkgrel"), (name, *VERSIONS[name])):
        rows = [x for x in declarations if x["name"] == field]
        check(name + ":recipe_literal:" + field, len(rows) == 1 and rows[0]["literalValueIfUnambiguous"] == expected and rows[0]["interpretation"] == "LITERAL_ONLY_NO_SHELL_EVALUATION" and rows[0]["rawAssignmentOrFirstLine"] in recipe)
    source_rows = [x for x in declarations if x["name"] == "source"]
    checksum_rows = [x for x in declarations if x["name"] == "sha512sums"]
    check(name + ":one_initial_source_and_checksum_declaration", len(source_rows) == len(checksum_rows) == 1)
    initial = source_rows[0]
    raw_initial = "\n".join(recipe.splitlines()[initial["startLine"] - 1:initial["endLine"]])
    check(name + ":source_raw_exact", raw_initial == initial["rawAssignmentOrFirstLine"] and initial["simpleLexicalCaptureComplete"] is True)
    actual_names = [x.strip() for x in raw_initial.splitlines()[1:-1]]
    check(name + ":exact_initial_names", actual_names == names and len(set(actual_names)) == len(names))
    checksum = checksum_rows[0]
    raw_checksum = "\n".join(recipe.splitlines()[checksum["startLine"] - 1:checksum["endLine"]])
    check(name + ":checksum_raw_exact", raw_checksum == checksum["rawAssignmentOrFirstLine"] and checksum["simpleLexicalCaptureComplete"] is True and checksum["interpretation"] == "LITERAL_ONLY_NO_SHELL_EVALUATION")
    raw_pairs = re.findall(r"(?m)^([0-9a-f]{128})[ \t]+([^\s]+)$", raw_checksum)
    literal_pairs = re.findall(r"(?m)^([0-9a-f]{128})[ \t]+([^\s]+)$", checksum["literalValueIfUnambiguous"])
    check(name + ":checksum_raw_lexical_parity", raw_pairs == literal_pairs and len(raw_pairs) == {"bzip2": 7, "ncurses": 2, "readline": 6}[name] and len({x[1] for x in raw_pairs}) == len(raw_pairs))
    checksum_map = {filename: digest for digest, filename in raw_pairs}
    expected_inputs = []
    for filename in names:
        file_path = "main/" + name + "/" + filename
        expected_inputs.append({"expectedBytes": None, "expectedSHA256": None, "expectedSHA512FromExactRecipe": checksum_map[filename], "filename": filename, "path": file_path, "status": "NOT_REQUESTED", "url": "https://gitlab.alpinelinux.org/api/v4/projects/alpine%2Faports/repository/files/" + quote(file_path, safe="") + "?ref=" + REVISIONS[name]})
    check(name + ":entire_spec_input_list", spec["inputs"] == expected_inputs)
    expected_limits = dict(batch["limitsPerProfile"], maximum_requests=len(names))
    check(name + ":exact_limits", spec["limits"] == plan["limits"] == expected_limits)
    check(name + ":source_spec_plan_pins", spec["collector_sha256"] == plan["collectorSHA256"] == sha(collector_b) and plan["specificationSHA256"] == sha(src[name + "/specification.json"]) and plan["recipeSHA256"] == sha(recipe_b) and plan["aportsRevision"] == REVISIONS[name] and plan["inputCount"] == len(names) and plan["outputRoot"] == spec["output_root"])
    excluded = [x["filename"] for x in plan["excludedAppendedUpstreamPatches"]]
    check(name + ":appended_patches_excluded", excluded == (EXCLUDED if name == "readline" else []) and not set(EXCLUDED) & set(names))
    if name == "readline":
        check(name + ":excluded_checksums_preserved", all(checksum_map[x["filename"]] == x["declaredSHA512"] for x in plan["excludedAppendedUpstreamPatches"]))
    slot = next(x for x in outer_plan["profiles"] if x["profile"] == name)
    check(name + ":new_outer_slot_not_old_approval", slot["expectedHead"] is None and slot["expectedReview"] is None and slot["reviewPath"] is None and slot["expectedSource"] == sha(collector_b) and slot["expectedSpec"] == sha(src[name + "/specification.json"]) and slot["outputRoot"] == spec["output_root"] and slot["oldReviewMustNotBeRelabeled"] is True)
    batch_row = next(x for x in batch["profilesInRootDecisionOrder"] if x["profile"] == name)
    check(name + ":batch_profile_binding", all(batch_row[k] == plan[k] for k in ("aportsRevision", "collectorSHA256", "inputCount", "outerRoot", "outputRoot", "recipeSHA256", "specificationSHA256")) and batch_row["planSHA256"] == sha(src[name + "/plan.json"]))
    result_profiles.append({"profile": name, "collectorSHA256": sha(collector_b), "specificationSHA256": sha(src[name + "/specification.json"]), "planSHA256": sha(src[name + "/plan.json"]), "recipe": {k: v for k, v in recipe_ref.items() if k != "text"}, "originalAportsRevision": REVISIONS[name], "inputs": expected_inputs, "unchangedDefinitions": unchanged, "changedDefinitions": changed, "assignmentChanges": assignment_changes, "validationLineRange": [defs["validate_spec"].lineno, defs["validate_spec"].end_lineno], "runLineRange": [defs["run"].lineno, defs["run"].end_lineno], "maximumRequests": len(names), "outerIdentitySlot": slot})
check("nine_slots_no_coverage_increment", sum(len(x["inputs"]) for x in result_profiles) == batch["maximumTotalRequestsIfAllPredecessorsPass"] == 9 and batch["newRowsAfterPreparation"] == 0 and batch["currentCoverage"]["withReferencedCustody"] == 97 and batch["currentCoverage"]["total"] == 266)
check("serial_root_gate", batch["serialOnly"] is True and batch["rootAloneDispatchesEachOriginalOuter"] is True and batch["stopAfterFirstNonAcceptingOrUnknownOutcome"] is True and batch["newBatchRunnerOrScheduler"] is False)
check("no_acceptance_promotion", all(batch[x] is False for x in ["G0Approved", "completeCorrespondingSource", "distributionAllowed", "legalClearance", "productAcceptance", "securityClearance"]))
result = {"schema": 1, "kind": "STATIC_TEXT_AND_AST_BINDING_ONLY", "createdUTC": datetime.datetime.now(datetime.timezone.utc).isoformat(), "reviewedRevision": REVISION, "sourcePrefix": PREFIX, "sourceSnapshotSHA256": sha((ROOT / "source-read.json.gz").read_bytes()), "referenceSnapshotSHA256": sha((ROOT / "references-read.json.gz").read_bytes()), "scope": {"collectorImports": 0, "collectorExecutions": 0, "tests": 0, "networkRequests": 0, "archivePayloadReads": 0, "nativeOperations": 0, "sourceMutation": False}, "profiles": result_profiles, "checks": checks, "failedChecks": [x for x in checks if not x["passed"]], "status": "PASS" if all(x["passed"] for x in checks) else "STATIC_BINDING_REQUIRES_REVIEW"}
with OUT.open("x") as f:
    json.dump(result, f, indent=2, sort_keys=True)
    f.write("\n")
print(json.dumps({"status": result["status"], "checks": len(checks), "failedChecks": result["failedChecks"], "bytes": OUT.stat().st_size, "sha256": sha(OUT.read_bytes()), "profiles": [{"name": x["profile"], "unchangedDefinitions": len(x["unchangedDefinitions"]), "changedAssignments": [y["name"] for y in x["assignmentChanges"]]} for x in result_profiles]}))
