from pathlib import Path
import datetime
import hashlib
import json

OUT = Path(__file__).resolve().parent
BASE = OUT.parent


def descriptor(path):
    raw = path.read_bytes()
    return {"path": str(path), "bytes": len(raw), "sha256": hashlib.sha256(raw).hexdigest()}


mechanical = json.loads((OUT / "mechanical-verification.json").read_bytes())
for row in mechanical["candidateInputs"]:
    assert descriptor(Path(row["path"])) == row
prior_review = BASE / "independent-w2-review-r1/independent-review.json"
assert descriptor(prior_review)["sha256"] == "480b35b2c369e35e2362960396af3b937bec4130f66a945aa0af90a6c54a706e"
review = {
    "schemaVersion": 1,
    "recordedAt": datetime.datetime.now(datetime.timezone.utc).isoformat(),
    "reviewer": "/root/w2_source_resume",
    "status": "APPROVED_SOURCE_AND_FIXTURE_SUPPLY",
    "scope": "Independent review of the five-path fixture-supply expansion and its composition with the unchanged three-path Organizer amendment proposal. Candidate and staged source were read only.",
    "priorLogicReview": descriptor(prior_review),
    "mechanicalReview": descriptor(OUT / "mechanical-verification.json"),
    "fixtureSupplyReceipt": descriptor(BASE / "fixture-supply-receipt.json"),
    "fixtureSupplyPatch": descriptor(BASE / "fixture-supply.patch"),
    "completeSourcePatch": descriptor(BASE / "complete-source.patch"),
    "candidatePaths": mechanical["candidateInputs"],
    "independentlyReadAuthorities": [
        descriptor(BASE / "original" / path) for path in (
            "AI_HLYTests/OriginalSourceFixtures.swift",
            "Scripts/CI/prepare_original_source_fixtures.py",
            "Scripts/SDK/update_project.py",
            "Scripts/CI/Tests/test_original_source_fixtures.py",
            "Scripts/CI/Tests/test_affected_validation.py")
    ],
    "findings": [
        {
            "topic": "Fixture delivery gap closed",
            "result": "PASS_SOURCE",
            "detail": "Both new JSON documents are explicit inputs to the unchanged current-byte source fixture producer. The canonical AI_HLYTests phase declares the two corresponding exact file outputs in the same owned bundle directories. The unchanged Swift loader requires that bundle and its manifest. Source availability is now routed through the actual existing test-bundle supply path; this is a source qualification, not an observed Xcode packaging result."
        },
        {
            "topic": "Canonical producer and project boundary",
            "result": "PASS_SOURCE",
            "detail": "The producer, original_source_fixture_outputs and wire_original_source_fixtures were read. The candidate retains the exact canonical implementation and dependency bytes. The recorded preparer invokes only the canonical wiring function. Independently removing the two added output lines restores the whole original PBX file; no target, phase owner, shell command, sandbox setting, input path, or other project field changes. The reviewer did not rerun the generator."
        },
        {
            "topic": "Finite inventory and affected route",
            "result": "PASS_SOURCE",
            "detail": "All 24 original fixture inputs remain in their original order, with exactly two additive paths and no duplicates. The unchanged producer therefore defines 26 copied files plus its manifest, or 27 bundle files. Only the existing hanlin_organizer_dock_parity_unit_tests patterns gain the two literal document paths; its original app_unit_tests gate and every other map entry remain exact."
        },
        {
            "topic": "Original tests and negatives",
            "result": "PASS_SOURCE_REVIEW_NOT_EXECUTED",
            "detail": "All 125 original Python test method identities remain. Three existing fixture tests extend their finite expected inventory, verbatim copied-document checks and exact sandbox tree count; one existing affected-routing test extends its path tuple. All other method ASTs and module AST outside those four bodies remain exact. Original symlink, traversal, duplicate input, missing source, overlap, manifest, owner and sandbox controls are preserved. No new method or reduced assertion is introduced."
        },
        {
            "topic": "Amendment contract preserved",
            "result": "PASS_SOURCE",
            "detail": "The previously reviewed Swift candidate and both literal amendment documents are byte-identical to the first review. Its whole-file inverse, 61 Test annotations, 370 original expect/require lines, original 467 validator and unchanged 9.1/9.2 checks remain covered by that immutable review. The fixture expansion changes only supply, routing and associated existing controls."
        },
        {
            "topic": "Canonical readback and staged composition",
            "result": "PASS_READ_ONLY",
            "detail": "Fresh read-only Git object hashes confirm all supplied originals and loader/producer/generator authorities are equal at P and c6d. The immutable V2 and 467 document hashes match their pinned values. Actual APIManager blobs at 467, b8 parent/commit, 8a parent/commit, P and c6d independently match the exact literal transition chain. All eight files in the root-owned isolated Organizer staging worktree match the local reviewed candidate byte-for-byte. Root remains responsible for its final commit and approval-receipt/patch provenance seal."
        }
    ],
    "sourceFixtureGapFromR1": "CLOSED_BY_REVIEWED_EXPLICIT_SUPPLY",
    "canonicalProvenanceFromR1": "Actual preimages, original contract digests, APIManager blob chain and staged candidate now independently checked. Root retains final authority and source-patch/approval receipt seal.",
    "noDefectFound": True,
    "interpretation": "This explicitly amends the preservation contract for already-approved APIManager transitions. It does not rewrite the retained original failing result or establish native behavior acceptance.",
    "remainingExecution": "Original root-owned portable/native gates and actual bundled fixture delivery remain to be executed on the integrated source. No PASS is inferred from this review.",
    "execution": {
        "staticSourceVerification": 1,
        "readOnlyGitObjectQueries": 2,
        "candidatePrepareOrGeneratorRuns": 0,
        "compiler": 0,
        "tests": 0,
        "native": 0,
        "candidateOrProductionEdits": 0,
        "publication": 0
    },
    "inputRehashAtSeal": "All eight reviewed candidate source files still match the mechanical review; the first review remains unchanged."
}
path = OUT / "independent-review.json"
assert not path.exists()
path.write_text(json.dumps(review, indent=2) + "\n")
payloads = [descriptor(p) for p in sorted(OUT.iterdir()) if p.is_file() and p.name != "MANIFEST.json"]
manifest = {"schemaVersion": 1, "purpose": "Detached independent Organizer fixture expansion review", "members": payloads}
manifest_path = OUT / "MANIFEST.json"
assert not manifest_path.exists()
manifest_path.write_text(json.dumps(manifest, indent=2) + "\n")
print(json.dumps({"review": descriptor(path), "manifest": descriptor(manifest_path), "payloads": len(payloads)}))
