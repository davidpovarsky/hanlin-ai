"""Derive the inactive exact direct-19a validator correction; no candidate imports."""
from pathlib import Path
import ast
import copy
import difflib
import hashlib
import json

ROOT = Path(__file__).resolve().parent
WORK = ROOT.parent
BEFORE, AFTER = ROOT / "before", ROOT / "after"
for directory in (BEFORE, AFTER):
    if directory.exists():
        assert directory == BEFORE or not any(directory.iterdir()), "Candidate outputs already exist"
    else:
        directory.mkdir(parents=True, exist_ok=False)


def identity(raw):
    if isinstance(raw, str):
        raw = raw.encode("utf-8")
    return {"bytes": len(raw), "sha256": hashlib.sha256(raw).hexdigest(),
            "gitBlob": hashlib.sha1(b"blob " + str(len(raw)).encode() + b"\0" + raw).hexdigest()}


def canonical(value):
    return json.dumps(value, ensure_ascii=False, sort_keys=True, separators=(",", ":")).encode("utf-8")


def rendered(value):
    return json.dumps(value, ensure_ascii=False, indent=2) + "\n"


operations = {}


def replace(name, text, before, after):
    assert before != after and text.count(before) == 1, (name, before[:100], text.count(before))
    offset = len(text[:text.index(before)].encode("utf-8"))
    operations.setdefault(name, []).append({"byteOffset": offset, "before": before, "after": after})
    return text.replace(before, after, 1)


paths = {
    "controller.py": "Scripts/ProductSplit/sdk_mini_composition.py",
    "helper.py": "Scripts/Runtime/current_preparation_reuse.py",
    "spec.json": "Scripts/ProductSplit/sdk_mini_composition_inputs.json",
    "workflow.yml": ".github/workflows/validate-app-split.yml",
    "HanlinScriptingPlatform.swift": "AI_HLY/Downstream/ScriptingPlatform/HanlinScriptingPlatform.swift",
    "HanlinMiniAppAssistantToolRuntime.swift": "AI_HLY/Downstream/ScriptingPlatform/HanlinMiniAppAssistantToolRuntime.swift",
}
body = {name: (WORK / "companion_process_diagnostic1/after" / name).read_text()
        for name in ("controller.py", "helper.py", "spec.json")}
assert body["spec.json"].count('"ready": false') == 1
body["spec.json"] = body["spec.json"].replace('"ready": false', '"ready": true', 1)
body["workflow.yml"] = (WORK / "companion_continuation1/after/workflow.yml").read_text()
for name in ("HanlinScriptingPlatform.swift", "HanlinMiniAppAssistantToolRuntime.swift"):
    body[name] = (WORK / "companion_target_dependency1/before" / name).read_text()
expected = {
    "controller.py": "eadeaec40d2cb23f772896ed3cae910ddda4cb34",
    "helper.py": "80614bbe5ec2f03caef946360f2ce96468f5b8dc",
    "spec.json": "9d8e1c56f712136cb626d5de8293782f52eb106f",
    "workflow.yml": "d7b47ad86279a36ba68fcb0a97492f44c49b9ddd",
    "HanlinScriptingPlatform.swift": "bba88dc040c1bfc3f985d254498613b7022a00c6",
    "HanlinMiniAppAssistantToolRuntime.swift": "acd0495840cf9ca31e05328c92cb2b2cb6a9988e",
}
for name, text in body.items():
    assert identity(text)["gitBlob"] == expected[name], name
    if (BEFORE / name).exists():
        assert (BEFORE / name).read_text() == text
    else:
        (BEFORE / name).write_text(text)
original_spec = json.loads(body["spec.json"])
assert rendered(original_spec) == body["spec.json"]
spec = copy.deepcopy(original_spec)
spec["ready"] = False
source_proof = json.loads((WORK / "companion_target_dependency1/source-proof.json").read_text())
source_rows = [{key: row[key] for key in ("path", "mode", "before", "after")}
               for row in source_proof["sourceRows"]]
original_outside = identity(canonical(original_spec["outsideSourceRows"]))
correction = {
    "schema": "hanlin-companion-shared-validator-source-correction-v1",
    "status": "EXACT_TWO_SOURCE_VALIDATOR_RELOCATION_ONLY",
    "source": {"commit": "19a2914573ae281f2cb41510abd78e4543d63734",
               "tree": "3b9d810aa94619e679911d0cf54eee212a8d1ec5",
               "parent": "4f1be30b4ee52e1d7836eea87464cf082382a4bf"},
    "originalFailure": {"repository": "davidpovarsky/hanlin-ai", "runID": "46417764890",
        "runAttempt": "1", "jobID": 141844736902, "artifactID": 15379873820,
        "artifactBytes": 243800365,
        "artifactSHA256": "5dd789ce145541622e758b3a39259b161952f8fa597686d81e663ee434c55fa0",
        "overall": "FAIL", "miniBuild": "EXECUTED_FAIL", "aiBuild": "NOT_RUN", "pairedUI": "NOT_RUN",
        "preparation": "PASS_CURRENT_PREPARATION_REUSE",
        "focusedFive": "REUSED_VERIFIED_UNMODIFIED_FIVE_PASS", "focusedTestsExecutedHere": 0},
    "rows": source_rows,
    "originalOutsideSourceRows": {"count": 842, "canonicalFormat": "UTF8_JSON_SORTED_KEYS_COMPACT_NO_NEWLINE",
                                  **original_outside},
    "validatorBody": source_proof["validatorBody"],
    "errorDeclaration": source_proof["errorDeclaration"],
    "unchangedExecutorMethods": source_proof["originalExecutorMethods"],
    "sourceMeaning": "Exact validator/error relocation into the already shared source file; original AI entry forwards once. No new file, target, dependency, handler, assertion or runtime substitution.",
    "applicationSDKUnchanged": "9e35545895e5da16fc7f8e961ee6d42cc75e2140",
    "productionRuntimeAcceptance": "NOT_RUN",
}
spec["preparationEvidenceReuse"]["sharedAssistantSourceCorrection"] = correction
for row in spec["outsideSourceRows"]:
    found = next((item for item in source_rows if item["path"] == row["path"]), None)
    if found:
        for key in ("bytes", "gitBlob", "sha256"):
            if key in row:
                assert row[key] == found["before"][key]
                row[key] = found["after"][key]
spec["wholeSourceBytes"] += sum(row["after"]["bytes"] - row["before"]["bytes"] for row in source_rows)
for row in source_rows:
    assert row["path"] not in {item["path"] for item in spec["changedPaths"]}
    spec["changedPaths"].append({"status": "M", "path": row["path"]})

helper = body["helper.py"]
expected_rows_literal = repr(source_rows)
outside_literal = repr(correction["originalOutsideSourceRows"])
new_helpers = '''def shared_assistant_correction(cfg):
    """Only the exact reviewed two-file relocation is a production-source exception."""
    correction = cfg["sharedAssistantSourceCorrection"]
    expected_rows = __ROWS__
    require(correction["schema"] == "hanlin-companion-shared-validator-source-correction-v1"
            and correction["status"] == "EXACT_TWO_SOURCE_VALIDATOR_RELOCATION_ONLY"
            and correction["source"] == {
                "commit": "19a2914573ae281f2cb41510abd78e4543d63734",
                "tree": "3b9d810aa94619e679911d0cf54eee212a8d1ec5",
                "parent": "4f1be30b4ee52e1d7836eea87464cf082382a4bf"}
            and correction["rows"] == expected_rows
            and correction["originalOutsideSourceRows"] == __OUTSIDE__,
            "The exact failed19a parent and two whole validator-relocation bodies are required")
    return correction


def shared_assistant_source_selection(value):
    """Retain all 842 original outside rows, except exactly the two declared bodies."""
    correction = shared_assistant_correction(value["preparationEvidenceReuse"])
    selected = value["outsideSourceRows"]
    require(len(selected) == len({row["path"] for row in selected}) == 842,
            "Complete original outside-source membership is required")
    restored = [dict(row) for row in selected]
    by_path = {row["path"]: row for row in restored}
    for delta in correction["rows"]:
        require(delta["path"] in by_path and delta["path"] not in
                    {row["path"] for row in value["sharedSourceRows"]},
                "Validator relocation must remain outside the imported 1025 SDK rows")
        row = by_path[delta["path"]]
        require(row["mode"] == delta["mode"]
                and all(row[key] == delta["after"][key] for key in ("bytes", "gitBlob"))
                and ("sha256" not in row or row["sha256"] == delta["after"]["sha256"]),
                "A selected validator body differs from its whole reviewed afterimage")
        for key in ("bytes", "gitBlob", "sha256"):
            if key in row:
                row[key] = delta["before"][key]
    raw = json.dumps(restored, ensure_ascii=False, sort_keys=True,
                     separators=(",", ":")).encode("utf-8")
    pin = correction["originalOutsideSourceRows"]
    require(len(raw) == pin["bytes"] and hashlib.sha256(raw).hexdigest() == pin["sha256"]
            and hashlib.sha1(b"blob " + str(len(raw)).encode() + b"\\0" + raw).hexdigest() == pin["gitBlob"],
            "An outside row, attribution, mode or source changed beyond the exact two-body relocation")
    return {"status": "EXACT_840_UNCHANGED_OUTSIDE_ROWS_PLUS_TWO_VALIDATOR_RELOCATIONS",
            "originalOutsideSourceRows": pin, "rows": correction["rows"],
            "sharedSDKRowsAlteredByThisCorrection": 0}


def join_shared_assistant_preparation_source(current, historical, value, head):
    """Keep failed19a literal while admitting only its exact direct source correction."""
    shared_assistant_source_selection(value)
    correction = shared_assistant_correction(value["preparationEvidenceReuse"])
    base = value["companionContinuation"]["source"]
    previous = current["sharedAssistantPredecessor"]
    expected = {**base, **correction["source"], "companionPredecessor": base}
    require(previous == expected and "sharedAssistantPredecessor" not in previous,
            "The whole failed19a source record differs")
    join_companion_preparation_source(previous, historical, value, previous["commit"])
    require(set(current) == set(previous) | {"sharedAssistantPredecessor"}
            and current["commit"] == head and current["commit"] != previous["commit"]
            and re.fullmatch(r"[0-9a-f]{40}", current["tree"])
            and current["parent"] == previous["commit"],
            "The validator correction must be the explicit direct child of failed19a")
    for key in set(previous) - {"commit", "tree", "parent"}:
        require(current[key] == previous[key], "A shared-validator source baseline changed: " + key)


'''.replace("__ROWS__", expected_rows_literal).replace("__OUTSIDE__", outside_literal)
helper = replace("helper.py", helper, "def compare_census(current, predecessor, cfg):\n",
                 new_helpers + "def compare_census(current, predecessor, cfg):\n")
helper = replace("helper.py", helper,
    '    return value, cfg\n\n\ndef origin_root():',
    '    shared_assistant_source_selection(value)\n    return value, cfg\n\n\ndef origin_root():')
helper = replace("helper.py", helper,
    '    unchanged = []\n    for name, row in predecessor["rows"].items():\n        if name not in allowed and name not in (fixture["path"], diagnostic["path"]):',
    '''    source_correction = shared_assistant_correction(cfg)
    relocated = {row["path"]: row for row in source_correction["rows"]}
    require(not set(relocated).intersection(allowed | {fixture["path"], diagnostic["path"]}),
            "Production validator relocation is distinct from all control and fixture exceptions")
    for name, delta in relocated.items():
        require(name in predecessor["rows"] and name in current["rows"]
                and {key: predecessor["rows"][name][key] for key in IDENTITY_KEYS} ==
                    {**delta["before"], "mode": delta["mode"]}
                and {key: current["rows"][name][key] for key in IDENTITY_KEYS} ==
                    {**delta["after"], "mode": delta["mode"]},
                "The physical shared validator relocation differs: " + name)
    unchanged = []
    for name, row in predecessor["rows"].items():
        if name not in allowed and name not in (fixture["path"], diagnostic["path"]) and name not in relocated:''')
helper = replace("helper.py", helper,
    '            "processDiagnosticDifference": diagnostic,\n',
    '            "processDiagnosticDifference": diagnostic,\n'
    '            "sharedAssistantSourceDifference": source_correction["rows"],\n')
helper = replace("helper.py", helper,
    '    """Preserve failed4f and accepted003c as separate sources, not interchangeable heads."""\n    previous = current["companionPredecessor"]',
    '    """Preserve failed4f and accepted003c as separate sources, not interchangeable heads."""\n'
    '    if "sharedAssistantPredecessor" in current:\n'
    '        join_shared_assistant_preparation_source(current, historical, value, head)\n'
    '        return\n'
    '    previous = current["companionPredecessor"]')
helper = replace("helper.py", helper,
    '            and source["parent"] == value["companionContinuation"]["source"]["commit"]\n',
    '            and source["parent"] == cfg["sharedAssistantSourceCorrection"]["source"]["commit"]\n')
body_after = {"helper.py": helper}

controller = body["controller.py"]
controller = replace("controller.py", controller,
    'COMPANION_PARENT_TREE = "f687db1e43d11a1fcdbff7a527b7c4ee0e8f30cf"\n',
    'COMPANION_PARENT_TREE = "f687db1e43d11a1fcdbff7a527b7c4ee0e8f30cf"\n'
    'FAILED_COMPANION = "19a2914573ae281f2cb41510abd78e4543d63734"\n'
    'FAILED_COMPANION_TREE = "3b9d810aa94619e679911d0cf54eee212a8d1ec5"\n'
    'SHARED_ASSISTANT_PATHS = {\n'
    '    "AI_HLY/Downstream/ScriptingPlatform/HanlinScriptingPlatform.swift",\n'
    '    "AI_HLY/Downstream/ScriptingPlatform/HanlinMiniAppAssistantToolRuntime.swift",\n'
    '}\n')
controller = replace("controller.py", controller,
    '            and value["companionContinuation"]["source"]["tree"] == COMPANION_PARENT_TREE\n',
    '            and value["companionContinuation"]["source"]["tree"] == COMPANION_PARENT_TREE\n'
    '            and value["preparationEvidenceReuse"]["sharedAssistantSourceCorrection"]["source"] == {\n'
    '                "commit": FAILED_COMPANION, "tree": FAILED_COMPANION_TREE, "parent": COMPANION_PARENT}\n')
tree = ast.parse(controller)
head = next(node for node in tree.body if isinstance(node, ast.FunctionDef) and node.name == "head_scope")
argv = next(node for node in ast.walk(head) if isinstance(node, ast.List)
            and len(node.elts) == 34 and all(isinstance(item, ast.Constant) for item in node.elts)
            and node.elts[0].value == "git")
old_argv = ast.get_source_segment(controller, argv)
old_operands = [item.value for item in argv.elts][2:]
new_operands = ["HEAD", "HEAD^{tree}"] + [item.replace("HEAD", "HEAD^1", 1) for item in old_operands]
new_argv = '["git", "rev-parse", ' + ',\n                            '.join(
    ', '.join(repr(x) for x in new_operands[i:i+2]) for i in range(0, len(new_operands), 2)) + ']'
controller = replace("controller.py", controller, old_argv, new_argv)
controller = replace("controller.py", controller,
    '    require(len(identities) == 32, "The current companion child and all fifteen exact ancestor generations are required")\n'
    '    companion_head, identities = identities[:2], identities[2:]\n'
    '    require(companion_head[0] == os.environ["GITHUB_SHA"], "Actual companion source differs")',
    '    require(len(identities) == 34, "The current validator child and all sixteen exact ancestor generations are required")\n'
    '    shared_head, companion_head, identities = identities[:2], identities[2:4], identities[4:]\n'
    '    require(shared_head[0] == os.environ["GITHUB_SHA"]\n'
    '            and companion_head == [FAILED_COMPANION, FAILED_COMPANION_TREE],\n'
    '            "Actual shared-validator source or exact failed19a predecessor differs")')
controller = replace("controller.py", controller,
    '"--name-status", identities[16], companion_head[0]],',
    '"--name-status", identities[16], shared_head[0]],')
controller = replace("controller.py", controller,
    'ROUTE_PATHS | ARCHIVE_CORRECTION_PATHS | {WIDGET_SCHEMA, COMPANION_EXPORTER, LIFETIME_FIXTURE, PAIRED_RUNNER},',
    'ROUTE_PATHS | ARCHIVE_CORRECTION_PATHS | SHARED_ASSISTANT_PATHS |\n'
    '                {WIDGET_SCHEMA, COMPANION_EXPORTER, LIFETIME_FIXTURE, PAIRED_RUNNER},')
controller = replace("controller.py", controller,
    '                                 COMPANION_PARENT, companion_head[0]],',
    '                                 FAILED_COMPANION, shared_head[0]],')
controller = replace("controller.py", controller,
    '''    require(len(companion_child) == 8 and set(companion_child) == {
                "M\\t.github/workflows/validate-app-split.yml",
                "M\\tScripts/ProductSplit/sdk_mini_composition.py",
                "M\\tScripts/ProductSplit/sdk_mini_composition_inputs.json",
                "M\\tScripts/Runtime/current_preparation_reuse.py",
                "A\\t" + LIFETIME_REUSE_HELPER, "A\\t" + OBSERVED_OWNER, "A\\t" + DESCENDANT_MONITOR,
                "M\\t" + PAIRED_RUNNER},
            "Only the exact five-control/three-addition companion child is allowed")''',
    '''    require(len(companion_child) == 6 and set(companion_child) == {
                "M\\t.github/workflows/validate-app-split.yml",
                "M\\tScripts/ProductSplit/sdk_mini_composition.py",
                "M\\tScripts/ProductSplit/sdk_mini_composition_inputs.json",
                "M\\tScripts/Runtime/current_preparation_reuse.py", *{"M\\t" + name for name in SHARED_ASSISTANT_PATHS}},
            "Only the exact four-control/two-source direct19a correction is allowed")''')
controller = replace("controller.py", controller,
    '''    return {**companion_previous, "commit": companion_head[0], "tree": companion_head[1],
            "parent": current_head[0], "companionPredecessor": companion_previous}''',
    '''    failed_companion = {**companion_previous, "commit": companion_head[0], "tree": companion_head[1],
                        "parent": current_head[0], "companionPredecessor": companion_previous}
    return {**failed_companion, "commit": shared_head[0], "tree": shared_head[1],
            "parent": companion_head[0], "sharedAssistantPredecessor": failed_companion}''')
body_after["controller.py"] = controller
body_after["workflow.yml"] = replace("workflow.yml", body["workflow.yml"],
    "          fetch-depth: 15\n", "          fetch-depth: 16\n")
for name in ("HanlinScriptingPlatform.swift", "HanlinMiniAppAssistantToolRuntime.swift"):
    body_after[name] = (WORK / "companion_target_dependency1/after" / name).read_text()
source_inverse = json.loads((WORK / "companion_target_dependency1/whole-source-inverse.json").read_text())
for row in source_inverse["rows"]:
    name = Path(row["path"]).name
    current = body[name]
    for op in row["operations"]:
        current = replace(name, current, op["old"], op["new"])
    assert current == body_after[name]
helper_pin = identity(helper)
spec["fixedSources"][paths["helper.py"]] = {key: helper_pin[key] for key in ("bytes", "sha256")}
body_after["spec.json"] = rendered(spec)

json_ops = []


def json_delta(before, after, path=None):
    path = [] if path is None else path
    if isinstance(before, dict) and isinstance(after, dict):
        for key in before:
            if key not in after:
                json_ops.append({"op": "remove", "path": path + [key], "before": before[key]})
            else:
                json_delta(before[key], after[key], path + [key])
        for key in after:
            if key not in before:
                json_ops.append({"op": "add", "path": path + [key], "after": after[key]})
    elif before != after:
        if isinstance(before, list) and isinstance(after, list) and len(before) == len(after):
            for i, (left, right) in enumerate(zip(before, after)):
                json_delta(left, right, path + [i])
        else:
            json_ops.append({"op": "replace", "path": path, "before": before, "after": after})


json_delta(original_spec, spec)
files = []
for name in paths:
    before, after = body[name], body_after[name]
    if name == "spec.json":
        assert rendered(json.loads(before)) == before
        assert rendered(json.loads(after)) == after
        row = {"path": paths[name], "mode": "100644", "before": identity(before), "after": identity(after),
               "kind": "typed-json", "operations": json_ops,
               "serialization": {"indent": 2, "ensure_ascii": False, "trailingNewline": True}}
    else:
        raw = before.encode()
        for op in operations[name]:
            offset, old, new = op["byteOffset"], op["before"].encode(), op["after"].encode()
            assert raw[offset:offset+len(old)] == old
            raw = raw[:offset] + new + raw[offset+len(old):]
        assert raw == after.encode(), name
        for op in reversed(operations[name]):
            offset, old, new = op["byteOffset"], op["before"].encode(), op["after"].encode()
            assert raw[offset:offset+len(new)] == new
            raw = raw[:offset] + old + raw[offset+len(new):]
        assert raw == before.encode(), name
        row = {"path": paths[name], "mode": "100644", "before": identity(before), "after": identity(after),
               "kind": "sequential-utf8-byte-splices", "operations": operations[name]}
    files.append(row)
    (AFTER / name).write_text(after)

inverse = {"schema": "hanlin-companion-shared-validator-full-inverse-v1",
           "baseCommit": correction["source"]["commit"], "baseTree": correction["source"]["tree"],
           "files": files, "sourceChanges": 6, "testsExecuted": 0}
(ROOT / "whole-source-inverse.json").write_text(rendered(inverse))
(ROOT / "source.diff").write_text("".join("".join(difflib.unified_diff(body[name].splitlines(True),
    body_after[name].splitlines(True), fromfile="before/"+paths[name], tofile="after/"+paths[name]))
    for name in paths))
ast_rows = []
unchanged_definitions = {}
for name in ("controller.py", "helper.py"):
    before_tree, after_tree = ast.parse(body[name]), ast.parse(body_after[name])
    old = {node.name: ast.get_source_segment(body[name], node) for node in before_tree.body
           if isinstance(node, (ast.FunctionDef, ast.ClassDef, ast.AsyncFunctionDef))}
    new = {node.name: ast.get_source_segment(body_after[name], node) for node in after_tree.body
           if isinstance(node, (ast.FunctionDef, ast.ClassDef, ast.AsyncFunctionDef))}
    unchanged_definitions[name] = {"unchanged": [key for key in old if old[key] == new.get(key)],
                                  "changed": [key for key in old if old[key] != new.get(key)],
                                  "added": [key for key in new if key not in old],
                                  "removed": [key for key in old if key not in new]}
    ast_rows.append({"path": paths[name], **identity(body_after[name]), "nodes": len(list(ast.walk(after_tree)))})
assert spec["limits"] == original_spec["limits"]
assert spec["sharedSourceRows"] == original_spec["sharedSourceRows"]
assert spec["expectedResolvedPins"] == original_spec["expectedResolvedPins"]
assert spec["lifetimePackage"] == original_spec["lifetimePackage"]
max_depth = max(item.count("^1") + item.count("^2") for item in new_operands)
assert max_depth == 15 and "          fetch-depth: 16\n" in body_after["workflow.yml"]
proof = {"schema": "hanlin-companion-shared-validator-controls-proof-v1", "status": "PASS_SOURCE_ONLY",
         "base": correction["source"], "swiftSourceProof": identity((WORK / "companion_target_dependency1/source-proof.json").read_bytes()),
         "sequentialSplices": sum(len(x) for x in operations.values()), "typedJSONOperations": len(json_ops),
         "actualLocalAST": ast_rows, "definitions": unchanged_definitions,
         "ancestorOperands": new_operands, "maximumAncestorDepth": max_depth, "selectedFetchDepth": 16,
         "allOriginalLimitsUnchanged": True, "sharedSDKRowsUnchanged": 1025,
         "outsideRows": {"total": 842, "exactOldAfterUndo": original_outside, "unchanged": 840, "relocated": 2},
         "acceptedBehavioralTestsReplayed": False, "newSwiftCompile": "NOT_RUN", "newTests": "NOT_RUN",
         "unchangedConsumers": ["lifetime_unmodified_reuse.py", "run_paired_acceptance.py", "export_cross_app_simulator.py",
                                "query_isolation_route_observed.py", "darwin_owned_processes.py"]}
(ROOT / "source-proof.json").write_text(rendered(proof))
print(rendered({"files": [{"path": row["path"], "before": row["before"], "after": row["after"]} for row in files],
                "inverse": identity((ROOT / "whole-source-inverse.json").read_bytes()),
                "splices": proof["sequentialSplices"], "jsonOperations": len(json_ops), "definitions": unchanged_definitions}))
