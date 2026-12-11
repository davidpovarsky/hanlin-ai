import json,pathlib
root=pathlib.Path("/Users/m1/builds/hanlin-linux-baselayout-icu-node-source-review-ff770f81")
source=json.loads((root/"observations/01-frozen-source-payload-map.json").read_text())["records"]
astdoc=json.loads((root/"observations/02-source-ast-and-validator-deltas.json").read_text())
out={"icuDelta":astdoc["profiles"]["icu"]["rawDeltaText"],"nodeDelta":astdoc["profiles"]["nodejs"]["rawDeltaText"],"README":source["README.md"]["text"],"batchPlan":source["batch-plan.json"]["record"],"outerPreparation":source["outer-preparation.json"]["record"],"profiles":{}}
for p in ["alpine-baselayout","icu","nodejs"]:
    s=source[p+"/source-scope.json"]["record"]
    out["profiles"][p]={"specification":source[p+"/specification.json"]["record"],"references":source[p+"/reference-bindings.json"]["record"],"scope":{k:s[k] for k in ["originPackage","aportsRevision","exactRecipe","rawInitialSourceDeclaration","selectedLiteralLocalInputs","excludedDeclaredInputs","literalSelectionProof","allOriginalChecksumRows","installedPackagesInClosedLedger"]},"reuse":source[p+"/reuse-analysis.json"]["record"]}
print(json.dumps(out,sort_keys=True))
