"""Bind the reviewed pure owner to exactly three new source-admission methods."""
from pathlib import Path
import ast
import hashlib
import json

ROOT = Path(__file__).resolve().parent
WORK = ROOT.parent
OWNER = WORK.parent / "miniapps_otzaria/receiver-scoped-transport-offline6-control1/run_pure_boundaries.py"
OUTPUT = ROOT / "pure-admission-actual1"
assert not OUTPUT.exists()
source = OWNER.read_text()
original_source = source
ops = []


def identity(raw):
    if isinstance(raw, str):
        raw = raw.encode()
    return {"bytes": len(raw), "sha256": hashlib.sha256(raw).hexdigest(),
            "gitBlob": hashlib.sha1(b"blob " + str(len(raw)).encode() + b"\0" + raw).hexdigest()}


def change(old, new):
    global source
    assert old != new and source.count(old) == 1, (old[:100], source.count(old))
    offset = len(source[:source.index(old)].encode())
    ops.append({"byteOffset": offset, "before": old, "after": new})
    source = source.replace(old, new, 1)


def declaration(name, code):
    tree = ast.parse(source)
    node = next(x for x in tree.body if isinstance(x, ast.Assign)
                and isinstance(x.targets[0], ast.Name) and x.targets[0].id == name)
    change(ast.get_source_segment(source, node), code)


methods = ["test_exact_two_source_selection_refuses_extra_or_forged_rows",
           "test_only_exact_failed19a_parent_and_original_chain_are_admitted",
           "test_whole_physical_census_requires_both_exact_relocations"]
evidence = WORK / "companion_run46417764890/originals/app-split-evidence"
frozen = {"helper.py": str(ROOT / "after/helper.py"),
          "spec.json": str(ROOT / "after/spec.json"),
          "predecessor-census.json": str(evidence / "preparation-original-46312010544/app-split-evidence/composition-after-whole-source.json"),
          "current-census.json": str(evidence / "composition-reuse-after-whole-source.json"),
          "restore.receipt.json": str(evidence / "composition-restore.receipt.json"),
          "tests/test_shared_validator_admission.py": str(ROOT / "test_shared_validator_admission.py")}
pins = {name: identity(Path(path).read_bytes()) for name, path in frozen.items()}
assert pins["helper.py"]["gitBlob"] == "7c7bda8567839277fc553d1101dd69a0470cb6c3"
assert pins["spec.json"]["gitBlob"] == "a0d4f160a9fe9839ef244a16b48ffd4b3f2cf6a6"
assert sum(x["bytes"] for x in pins.values()) < 5 * 1024**2
plan = {"schema": "hanlin-shared-validator-three-pure-admission-plan-v1", "methods": methods,
        "inputs": [{"path": name, "frozen": frozen[name], **pin} for name, pin in pins.items()],
        "scope": "Only three new source/census/lineage boundaries from exact functions and authentic prior vectors; no actual Swift method, native platform, current product or original accepted test execution.",
        "positiveCases": 3, "refusalSubcases": 12,
        "inputTotalBytes": sum(x["bytes"] for x in pins.values()),
        "originalOwner": {"path": str(OWNER), **identity(original_source)},
        "limits": {"wallSeconds": 60, "cpuSeconds": 20, "addressSpaceBytes": 512 * 1024**2,
                   "ownedBytes": 8 * 1024**2, "networkOperations": 0, "candidateChildren": 0,
                   "positiveECHILDBeforeAndAfter": True},
        "runtimeAcceptance": False}
plan_path = ROOT / "validation-plan.json"
plan_raw = (json.dumps(plan, ensure_ascii=False, indent=2) + "\n").encode()
plan_path.write_bytes(plan_raw)
declaration("ROOT", "ROOT = Path(" + repr(str(OUTPUT)) + ")")
declaration("FROZEN", "FROZEN = " + repr(frozen))
declaration("PLAN", "PLAN = Path(" + repr(str(plan_path)) + ")")
declaration("PLAN_PIN", "PLAN_PIN = " + repr(identity(plan_raw)))
declaration("PINS", "PINS = " + repr(pins))
declaration("METHODS", "METHODS = " + repr(methods))
declaration("POLICY", "POLICY = " + repr({
    "wallSeconds": 60, "cpuSeconds": 20, "addressSpaceBytes": 512*1024**2,
    "fileBytes": 8*1024**2, "ownedBytes": 8*1024**2, "maximumOwnedEntries": 512,
    "freshFreeBytes": 1024**3+128*1024**2+16*1024**2,
    "liveFreeBytes": 1024**3+128*1024**2, "openFiles": 64,
    "expectedMethods": 3, "candidateChildren": 0, "networkOperations": 0}))
change('"""One local, same-process invocation of six newly authored scoped transport boundaries."""',
       '"""One local, same-process invocation of three new shared-validator admission boundaries."""')
change("'schema':'pinkha-scoped-transport-offline-six-actual-v1'", "'schema':'hanlin-shared-validator-offline-three-actual-v1'")
change("'fixtureScope':'Six new pure capability/expiry/origin/refusal fixtures only; no real secrets, downloads, Darwin, original journeys or product acceptance.'",
       "'fixtureScope':'Three new pure whole-source/lineage/census refusal boundaries only; authentic historical vectors, no network, Darwin, Swift methods or product acceptance.'")
change("selected_plan['methods']==METHODS and len(METHODS)==6", "selected_plan['methods']==METHODS and len(METHODS)==3")
change("'Exact sealed six-method validation plan'", "'Exact sealed three-method validation plan'")
change("os.environ['PINKHA_TRANSPORT_SOURCE_ROOT']", "os.environ['HANLIN_SHARED_VALIDATOR_SOURCE_ROOT']")
change("test_path=ROOT/'source/tests/test_scoped_artifact_capability.py'", "test_path=ROOT/'source/tests/test_shared_validator_admission.py'")
change("n.name=='ScopedArtifactCapabilityBoundaries'", "n.name=='SharedValidatorAdmission'")
change("'Exact six-method source membership'", "'Exact three-method source membership'")
change("'test_scoped_artifact_capability',test_path", "'test_shared_validator_admission',test_path")
change("module.ScopedArtifactCapabilityBoundaries(name)", "module.SharedValidatorAdmission(name)")
change("'test_scoped_artifact_capability.ScopedArtifactCapabilityBoundaries.'+n", "'test_shared_validator_admission.SharedValidatorAdmission.'+n")
change("actual.testsRun==6 and actual.wasSuccessful()", "actual.testsRun==3 and actual.wasSuccessful()")
change("'All six actual new boundaries must pass'", "'All three actual new boundaries must pass'")
change("'Exact six complete terminal events'", "'Exact three complete terminal events'")
change("'PASS_SIX_NEW_PURE_SCOPED_TRANSPORT_BOUNDARIES_ONLY'", "'PASS_THREE_NEW_PURE_SHARED_VALIDATOR_BOUNDARIES_ONLY'")

raw = original_source.encode()
for op in ops:
    at, old, new = op["byteOffset"], op["before"].encode(), op["after"].encode()
    assert raw[at:at+len(old)] == old
    raw = raw[:at] + new + raw[at+len(old):]
assert raw == source.encode()
for op in reversed(ops):
    at, old, new = op["byteOffset"], op["before"].encode(), op["after"].encode()
    assert raw[at:at+len(new)] == new
    raw = raw[:at] + old + raw[at+len(new):]
assert raw == original_source.encode()
old_defs = {n.name: ast.get_source_segment(original_source, n) for n in ast.parse(original_source).body
            if isinstance(n, (ast.FunctionDef, ast.ClassDef))}
new_defs = {n.name: ast.get_source_segment(source, n) for n in ast.parse(source).body
            if isinstance(n, (ast.FunctionDef, ast.ClassDef))}
assert set(old_defs) == set(new_defs)
assert all(old_defs[k] == new_defs[k] for k in old_defs if k != "main")
(ROOT / "pure-owner.before.py").write_text(original_source)
(ROOT / "run_pure_boundaries.py").write_text(source)
inverse = {"schema": "hanlin-shared-validator-pure-owner-exact-inverse-v1",
    "before": identity(original_source), "after": identity(source), "operations": ops,
    "unchangedDeclarations": [k for k in old_defs if old_defs[k] == new_defs[k]],
    "onlyChangedDeclaration": "main (exact test plan/input/class/result labels only)",
    "authorizedPolicyChanges": {"wallSeconds": [30,60], "addressSpaceBytes": [256*1024**2,512*1024**2],
                                "ownedBytes": [16*1024**2,8*1024**2], "expectedMethods": [6,3]},
    "tests": "NOT_RUN"}
(ROOT / "pure-owner-full-inverse.json").write_text(json.dumps(inverse, ensure_ascii=False, indent=2)+"\n")
print(json.dumps({"owner": identity(source), "plan": identity(plan_raw),
                  "tests": pins["tests/test_shared_validator_admission.py"], "inputBytes": plan["inputTotalBytes"],
                  "inverse": identity((ROOT / "pure-owner-full-inverse.json").read_bytes()),
                  "unchangedDeclarations": inverse["unchangedDeclarations"]}))
