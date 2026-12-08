#!/usr/bin/env python3
"""Feed source-verified original native evaluations to the unchanged SDK generator.
No Swift manifest is synthesized. Only exact native source-root path prefixes are relocated.
"""
from pathlib import Path, PurePosixPath
import subprocess, json, hashlib, sys, copy, datetime, tarfile, io, shutil

ROOT = Path(__file__).resolve().parents[3]
PROOF = Path(__file__).resolve().parent
NATIVE = Path("/mnt/development/projects/shortcuts-lab-native-3be487f3/schema-manifests-61d240f8")
COMMIT = "61d240f80db8178e56202ef9827e338af687ec53"
GENERATOR_SHA = "2fe5defc14d3b2c803ca5408e2fd9052f9910464efcfbeb7029df0b606652303"
SOURCE_EXPECTED = {
    "Packages/HanlinAgentSDK/Package.swift": "ac6f005d63b884d38699b1d24ad2fa3c9265e51b639aaacef2b5fcc2d547af71",
    "Packages/HanlinAppExtensionsSDK/Package.swift": "d7673f786b99f3e135651e1a4b75c8d5f4f5907536c92f189df946a06c3d73a8",
}
def sha(data): return hashlib.sha256(data).hexdigest()
def git_bytes(spec):
    return subprocess.run(["git", "-C", str(ROOT), "show", spec],
                          check=True, capture_output=True, timeout=20).stdout

assert (ROOT / "Scripts/SDK/generate_manifest.py").is_file(), ROOT
assert sha((ROOT / "Scripts/SDK/generate_manifest.py").read_bytes()) == GENERATOR_SHA
for path, expected in SOURCE_EXPECTED.items():
    assert sha((ROOT / path).read_bytes()) == expected, path
    assert sha(git_bytes(COMMIT + ":" + path)) == expected, path
old_path = "Evidence/ShortcutsShare-20261207/native-manifests-final.json"
old_raw = git_bytes(COMMIT + ":" + old_path)
assert sha(old_raw) == "0dd9ae5c751d2dc80afdad52dcba2a498371d205717d565398ff61d85f5d7a37"
old = json.loads(old_raw)
all_manifests, verified = {}, []
relocation_count = [0]
def relocate(value, prefix):
    if isinstance(value, str):
        if prefix + "/" in value or value == prefix:
            relocation_count[0] += value.count(prefix)
            return value.replace(prefix, str(ROOT))
        return value
    if isinstance(value, list): return [relocate(v, prefix) for v in value]
    if isinstance(value, dict): return {k: relocate(v, prefix) for k, v in value.items()}
    return value

replaced = set(SOURCE_EXPECTED) | {"Packages/HanlinPresentationSDK/Package.swift"}
for item in old["results"]:
    path = item["path"]
    if path in replaced: continue
    assert item["exit"] == 0, path
    actual = sha((ROOT / path).read_bytes())
    assert actual == item["sourceSHA256"], (path, actual, item["sourceSHA256"])
    folder = str(PurePosixPath(path).parent)
    assert folder not in all_manifests
    all_manifests[folder] = relocate(item["manifest"], old["sourceRoot"])
    verified.append({"path": path, "sourceSHA256": actual, "evaluation": "reused-original-native-final"})

bundle_path = "Evidence/TaskWorkspaceA2UI-20261207/Graph/native-graph-proof.tar.gz"
bundle = git_bytes("047aef7e6b2679ecf9ad089f4469479653b5481e:" + bundle_path)
assert sha(bundle) == "5f1090fd879c1d9ec57a97f375ca9d6d2684c820af252a9d31a2b73138ba4416"
with tarfile.open(fileobj=io.BytesIO(bundle)) as archive:
    graph_inputs = json.loads(archive.extractfile("source/GRAPH-INPUTS.json").read())
    entry = next(f for f in graph_inputs["files"] if f["path"] == "Packages/HanlinPresentationSDK/Package.swift")
    actual = sha((ROOT / entry["path"]).read_bytes())
    assert actual == entry["sha256"] == "ca35031cbb4e956f2580637bd049d1d7ebb0db914d6b4cf87008c43e836565f4"
    matches = []
    for member in archive.getnames():
        if "/native-manifests/" not in member or not member.endswith(".stdout.json"): continue
        raw = archive.extractfile(member).read()
        manifest = json.loads(raw)
        if manifest.get("name") != "HanlinPresentationSDK": continue
        receipt_name = member.replace(".stdout.json", ".receipt.json")
        receipt = json.loads(archive.extractfile(receipt_name).read())
        assert receipt["exit"] == 0 and sha(raw) == receipt["stdoutSHA256"]
        prefix = receipt["args"][receipt["args"].index("--package-path") + 1].removesuffix("/Packages/HanlinPresentationSDK")
        all_manifests["Packages/HanlinPresentationSDK"] = relocate(manifest, prefix)
        verified.append({"path": entry["path"], "sourceSHA256": actual,
                         "evaluation": "reused-original-native-taskworkspace",
                         "archivePath": bundle_path, "archiveSHA256": sha(bundle),
                         "nativeReceiptMember": receipt_name, "stdoutSHA256": sha(raw)})
        matches.append(member)
    assert len(matches) == 1, matches

native_copies = []
for phase, package in [("agent", "HanlinAgentSDK"), ("appextensions", "HanlinAppExtensionsSDK")]:
    source = NATIVE / ("execution-" + phase + "01")
    rr = (source / "RESULT.json").read_bytes()
    result = json.loads(rr)
    raw = (source / "dump-package.json").read_bytes()
    value = json.loads(raw)
    path = "Packages/" + package + "/Package.swift"
    assert result["owner"] == "/root/shortcuts_source"
    assert result["sourceCommit"] == COMMIT and result["phase"] == phase
    assert result["status"] == "NATIVE_MANIFEST_DUMP_COMPLETED_REQUIRES_SCOPE_REVIEW"
    assert result["guardianExit"] == 0 and not result["errors"] and result["originalSourceUnchanged"]
    guard = result["guardianResult"]
    for identity_field in ["owner", "sourceCommit", "phase", "runUUID"]:
        assert guard[identity_field] == result[identity_field], (phase, identity_field)
    assert guard["childReturnCode"] == 0 and guard["status"] == "CHILD_FINISHED_GROUP_ABSENT"
    assert guard["finalGroupState"] == "ABSENT_ESRCH" and guard["terminationReason"] is None
    assert not guard["signals"] and not guard.get("error")
    assert result["ownGroupObserved"] == result["guardianGroupObserved"] == "ABSENT_ESRCH"
    assert result["nativeProductBuild"] is False and result["nativeTestsExecuted"] == 0
    assert result["resolve"] is False and result["simulator"] is False
    row = next(r for r in result["sourceFiles"] if r["path"] == path)
    assert row["sha256"] == SOURCE_EXPECTED[path] == sha((ROOT / path).read_bytes())
    assert row["bytes"] == (ROOT / path).stat().st_size
    assert sha(raw) == result["dump"]["sha256"] and len(raw) == result["dump"]["bytes"]
    assert value["name"] == result["dump"]["name"] == package
    assert result["argv"][-1] == "dump-package"
    assert result["nativePackagePath"] == result["nativeSourceRoot"] + "/Packages/" + package
    assert result["argv"][result["argv"].index("--package-path") + 1] == result["nativePackagePath"]
    folder = "Packages/" + package
    assert folder not in all_manifests
    all_manifests[folder] = relocate(value, result["nativeSourceRoot"])
    verified.append({"path": path, "sourceSHA256": row["sha256"],
                     "evaluation": "new-original-native-exact", "phase": phase,
                     "receiptSHA256": sha(rr), "stdoutSHA256": sha(raw),
                     "elapsedSeconds": result["elapsedSeconds"]})
    for name in ["RESULT.json", "dump-package.json", "dump-package.stderr.log", "PREFLIGHT.json", "TOOLCHAIN.json"]:
        data = (source / name).read_bytes()
        native_copies.append((PROOF / "native" / (phase + "01") / name, data))

assert len(verified) == len(all_manifests) == 27
assert sum(r["evaluation"].startswith("new-") for r in verified) == 2
sys.path.insert(0, str(ROOT / "Scripts/SDK"))
import generate_manifest as generator
assert generator.ROOT == ROOT
top = [p.parent.relative_to(ROOT).as_posix()
       for p in sorted((ROOT / "Packages").glob("*/Package.swift"))
       if p.parent.name not in {"HanlinSwiftUIBridgeGenerator", "HanlinCoreAI"}]
assert set(top).issubset(all_manifests)
def verified_get_manifests(profile=generator.DEFAULT_PROFILE):
    generator.validate_profile(profile)
    assert profile == generator.DEFAULT_PROFILE
    return [(folder, copy.deepcopy(all_manifests[folder])) for folder in top]
def verified_read_manifest(path):
    folder = path.relative_to(ROOT).as_posix()
    assert folder in all_manifests, folder
    return copy.deepcopy(all_manifests[folder])
generator.get_manifests = verified_get_manifests
generator.read_manifest = verified_read_manifest

before_package = git_bytes(COMMIT + ":Package.swift")
before_receipt = git_bytes(COMMIT + ":docs/agent-sdk/unified-package-manifest.json")
text, receipt = generator.generate()
assert "/Users/m1/builds/" not in text
assert set(receipt["inputs"]) == set(json.loads(before_receipt)["inputs"])
assert receipt["applicationSourceCount"] == json.loads(before_receipt)["applicationSourceCount"] == 761
assert "HanlinSchemaValidation" in receipt["products"]
assert "HanlinTranslationUI" in receipt["products"]
again, again_receipt = generator.generate()
assert text == again and receipt == again_receipt
# Exercise the original modular-product selector, retaining original target source paths.
lean_text, lean_receipt = generator.generate(["HanlinSchemaValidation"])
assert lean_receipt["products"] == ["HanlinSchemaValidation"]
assert lean_receipt["targets"] == 4 and lean_receipt["applicationModule"] is None
assert lean_receipt["applicationSourceCount"] == 0
assert lean_receipt["localPackageEdgesRemaining"] == 0 and not lean_receipt["retainedPackages"]
assert '.package(' not in lean_text
assert 'name: "HanlinAgentCore"' not in lean_text and 'name: "AI_Hanlin"' not in lean_text
assert sha((ROOT / "Scripts/SDK/generate_manifest.py").read_bytes()) == GENERATOR_SHA
for row in verified:
    assert sha((ROOT / row["path"]).read_bytes()) == row["sourceSHA256"]
for path, data in native_copies:
    path.parent.mkdir(parents=True, exist_ok=True)
    if path.exists(): assert path.read_bytes() == data, path
    else: path.write_bytes(data)
(PROOF / "SchemaValidationOnly.swift").write_text(lean_text)
(PROOF / "schema-validation-only-manifest.json").write_text(json.dumps(lean_receipt, ensure_ascii=False, indent=2) + chr(10))
(ROOT / "Package.swift").write_text(text)
(ROOT / "docs/agent-sdk/unified-package-manifest.json").write_text(json.dumps(receipt, ensure_ascii=False, indent=2) + "\n")
generator.check_generated_outputs(text, receipt)
result = {
    "atUTC": datetime.datetime.now(datetime.timezone.utc).isoformat(),
    "sourceHead": COMMIT,
    "nativeManifestInputs": len(verified), "newNativeEvaluations": 2, "reusedNativeEvaluations": 25,
    "allInputHashesMatch": True, "originalPriorNativeReceipt": old_path,
    "originalPriorNativeReceiptSHA256": sha(old_raw),
    "prefixOnlyRelocations": relocation_count[0], "sourceInputs": verified,
    "originalGeneratorSHA256": GENERATOR_SHA, "generatorUnmodified": True,
    "freshnessAndIdempotence": True, "rootManifestBeforeSHA256": sha(before_package),
    "rootManifestSHA256": sha(text.encode()), "receiptBeforeSHA256": sha(before_receipt),
    "receiptSHA256": sha((ROOT / "docs/agent-sdk/unified-package-manifest.json").read_bytes()),
    "products": len(receipt["products"]), "targets": receipt["targets"],
    "applicationSourceCount": receipt["applicationSourceCount"],
    "modularSchemaOnlyGraph": {"products": lean_receipt["products"], "targets": lean_receipt["targets"],
                             "remoteOrFilesystemPackages": 0, "applicationModule": None,
                             "manifestSHA256": sha(lean_text.encode()), "nativeAcceptance": "NOT_RUN"},
    "nativeRootEvaluation": "NOT_RUN", "nativeCompilation": "NOT_RUN", "nativeTests": "NOT_RUN",
    "scope": "Source graph regenerated by the original generator from actual original native package evaluations. This is not a product build or test acceptance."
}
(PROOF / "GENERATION.json").write_text(json.dumps(result, ensure_ascii=False, indent=2) + "\n")
print(json.dumps({k: v for k, v in result.items() if k != "sourceInputs"}))
