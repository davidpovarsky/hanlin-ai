import ast,datetime,hashlib,json,pathlib,re
B=pathlib.Path("/workspace/scratch/0eb5500e7ead/review-compatibility-0804/four-gzip-source-observations")
def rawobs(n):
    z=json.loads((B/n).read_text());return json.loads(z["toolResult"]["output"])
def sha(b):return hashlib.sha256(b).hexdigest()
inv=rawobs("frozen-inventory-and-batch-plan.json")
top={x["path"]:x for x in inv["topLevelTexts"]}
batch=json.loads(top["batch-plan.json"]["text"]);manifest=json.loads(top["manifest.json"]["text"])
by={x["path"]:x for x in inv["files"]}
assert len(by)==len(inv["files"])==33 and all(x["matchesWorkingScopedBytes"] for x in by.values())
assert sum(x["bytes"] for x in by.values())==inv["totalBytes"]==317413
assert len(manifest["files"])==manifest["fileCount"]==32
assert set(x["path"] for x in manifest["files"])==set(by)-{"manifest.json"}
for r in manifest["files"]:
    assert all(r[k]==by[r["path"]][k] for k in ("bytes","sha256"))
assert sum(r["bytes"] for r in manifest["files"])==manifest["totalBytes"]==312102
profiles=json.loads((B/"derived-complete-profiles.json").read_text())["profiles"]
refs={x["name"]:x for x in rawobs("exact-retained-reference-bindings.json")["profiles"]}
baseline_source=pathlib.Path("/workspace/scratch/0eb5500e7ead/review-compatibility-0804/readline-unit7-result-observations/frozen-dispatch-attribution-and-manifest-parity.json")
baseline=json.loads(json.loads(baseline_source.read_text())["toolResult"]["output"])["rootReviewAttribution"]
assert baseline["sourceCommit"]=="579a452ef1b8d75661f8226527f3373d410ff212"
assert baseline["collector"]["sha256"]=="b7a4fcc314dcccd6f15a73fbb82a9fd874bc796cdbf5c2bcbde8823bc8517a70"
names=["libidn2","mpdecimal","bzip2","ncurses"]
helpers={"Refusal","digest_file","git","git_blob","inspect_archive","physical_tar_inventory","read_blob","require","safe_link","safe_name","sha","storage_observation","utc","write_json"}
changes={"APORTS_REVISION","ARCHIVE_NAME","EXPECTED_SHA512","HTTP_PATH","ORIGINAL_VERSION","OUTPUT","PREFIX","REF_PREFIX","ROOT_NAME","URL"}
expected={"libidn2":("2.3.8","0",1),"mpdecimal":("4.0.1","0",1),"bzip2":("1.0.8","6",7),"ncurses":("6.6_p20261114","0",2)}
out={"schema":1,"atUTC":datetime.datetime.now(datetime.timezone.utc).isoformat(),"scope":"Independent saved-record source-review derivation only; no collector/source import or behavior/test execution, request, archive, signature or native operation","commit":inv["commit"],"scopedManifestParity":{"files":33,"bytes":317413,"allFrozenAndWorkingScopedBytesMatch":True,"rootManifestPayloads":32,"rootManifestPayloadBytes":312102},"baselineReviewReused":{"sourceCommit":baseline["sourceCommit"],"sourceSHA256":baseline["collector"]["sha256"],"reviewSHA256":"59229d7bcf63f7c2d19420e5ae3a524e3868d19081947355ae5361179598672a","newUnchangedParserAnalysis":False},"profiles":[]}
for i,p in enumerate(profiles,1):
    name=p["name"];assert name==names[i-1]
    plan=p["texts"]["plan.json"]["data"];r=refs[name];batchrow=batch["profiles"][i-1]
    assert set(x["name"] for x in p["unchangedDefinitions"])==helpers
    assert all(x["ASTEqual"] and x["textEqual"] for x in p["unchangedDefinitions"])
    assert set(x["name"] for x in p["changedDefinitions"])=={"authenticate_references","collect","main"}
    assert set(x["name"] for x in p["changedAssignments"])==changes
    assert p["otherTopLevelASTEqual"]
    assert plan["collectorSHA256"]==p["sha256"]==batchrow["collector"]["sha256"]
    assert plan["bounds"]==baseline["bounds"]==batch["executionPolicy"]["perOperationBounds"]
    assert plan["fixedSerialPosition"]==batchrow["position"]==i
    assert plan["url"]==batchrow["url"] and plan["outputDirectory"]==batchrow["outputDirectory"]
    assert plan["expectedSHA512"]==batchrow["expectedSHA512"]
    assert plan["referenceBindingsSHA256"]==p["texts"]["reference-bindings.json"]["sha256"]
    assert plan["sourceScopeSHA256"]==p["texts"]["source-scope.json"]["sha256"]
    assert all(plan[f] is False for f in ["G0Approved","completeCorrespondingSource","distributionAllowed","licenseClearance","productAcceptance","securityClearance","sourceCodeExecuted","noticeInventoryComplete","vendorPatchesApplied"])
    pm=p["texts"]["manifest.json"]["data"]
    assert len(pm["files"])==pm["fileCount"]==6
    for x in pm["files"]:
        assert all(x[k]==by[name+"/"+x["path"]][k] for k in ["bytes","sha256"])
    assert sum(x["bytes"] for x in pm["files"])==pm["totalBytes"]
    recipe=r["recipe"]["text"];pkgver,rel,count=expected[name]
    for key,value in [("pkgname",name),("pkgver",pkgver),("pkgrel",rel)]:
        assert recipe.splitlines().count(key+"="+value)==1
    source=plan["rawRecipeSourceDeclaration"];assert recipe.count(source)==1
    exp=plan["literalVersionExpansion"];assert exp["pkgverLiteral"]==pkgver
    if name=="ncurses":
        assert recipe.splitlines().count("_pkgver=${pkgver/_p/-}")==1
        assert recipe.splitlines().count('builddir="$srcdir/$pkgname-$_pkgver"')==1
        version=pkgver.replace("_p","-",1);assert pkgver.count("_p")==1
    else:version=pkgver
    assert version==exp["archiveVersion"]==plan["originalSourceVersion"]
    assert exp["sourceURLTemplate"].count(exp["sourceToken"])==1
    assert exp["sourceURLTemplate"].replace(exp["sourceToken"],version)==plan["url"]
    blocks=re.findall(r'(?ms)^sha512sums="(.*?)^"',recipe);assert len(blocks)==1
    rows=[s.split() for s in blocks[0].strip().splitlines()]
    assert len(rows)==count and all(len(s)==2 and re.fullmatch("[0-9a-f]{128}",s[0]) for s in rows)
    checksums={s[1]:s[0] for s in rows};assert len(checksums)==count
    assert checksums=={x["filename"]:x["declaredSHA512"] for x in r["ledger"]["literalChecksumRows"]}
    assert checksums[plan["archiveFilename"]]==plan["expectedSHA512"]
    assert plan["remainingRecipeInputsNotCollected"]==count-1
    assert plan["installedPackagesInClosedLedger"]==batchrow["installedPackages"]==r["ledger"]["packages"]
    assert r["allReadIdentityAndCrossBindingsPassed"]
    out["profiles"].append({"profile":name,"position":i,"collector":{"bytes":p["bytes"],"sha256":p["sha256"]},"plan":{"bytes":p["texts"]["plan.json"]["bytes"],"sha256":p["texts"]["plan.json"]["sha256"]},"recipe":{"bytes":r["recipe"]["bytes"],"sha256":r["recipe"]["sha256"],"gitBlob":r["recipe"]["gitBlob"]},"aportsRevision":plan["aportsRevision"],"installedPackages":r["ledger"]["packages"],"archive":plan["archiveFilename"],"url":plan["url"],"SHA512":plan["expectedSHA512"],"archiveVersion":version,"expectedRootConstraint":plan["expectedRootDirectory"],"referenceDocuments":7,"allReferenceIdentitiesAndBindingsPassed":True,"literalChecksumRows":count,"excludedOtherInputs":count-1,"unchangedWholeHelperDefinitions":14,"changedDefinitions":["authenticate_references","collect","main"],"changedAssignments":sorted(changes),"boundsEqualReviewedBaseline":True,"perProfileManifestPass":True,"outputDirectory":plan["outputDirectory"],"collection":"NOT_RUN"})
policy=batch["executionPolicy"]
assert policy["fixedOrder"]==names and policy["serialOnly"] is True and policy["stopAtFirstFailure"] is True
assert policy["newBatchRunner"] is False and policy["originalOuterOnly"] is True and policy["noAutomaticContinuation"] is True
assert policy["retries"]==policy["redirects"]==policy["alternateURLs"]==0 and policy["maximumRequestsIfAllPrecedingPass"]==4
assert len({x["outputDirectory"] for x in out["profiles"]})==4
assert len({x["futureOuterDirectory"] for x in batch["profiles"]})==4
assert policy["maximumSumOfFourOwnedEnvelopesBytes"]==4*96*1024*1024
assert policy["initialConservativeDiskReservationIncludingExistingMarginBytes"]==4*96*1024*1024+64*1024*1024==469762048
assert policy["maximumSumOfFourOuterDeadlinesSeconds"]==4*600
assert sum(x["excludedOtherInputs"] for x in out["profiles"])==7
assert sum(len(x["installedPackages"]) for x in out["profiles"])==6
assert batch["coverage"]["actualCoverageDelta"]==0 and batch["coverage"]["rowsWithReferencedEvidenceBefore"]==batch["coverage"]["rowsWithReferencedEvidenceNow"]==93
out["fixedBatchPlan"]={"order":names,"serialOnly":True,"stopFirstNonaccepting":True,"maximumRequests":4,"retries":0,"fourDistinctOutputs":True,"fourDistinctOuterPaths":True,"ownedEnvelopeTotalBytes":402653184,"initialStorageReservationBytes":469762048,"sumPotentialOuterDeadlinesSeconds":2400,"enforcement":"Root-owned original outer, not a newly implemented scheduler or an executed batch; new exact outer bindings still belong to root","collection":"NOT_RUN"}
out["scopeLimits"]={"installedPackagesBound":6,"literalChecksumRowsAcrossFourOrigins":11,"requestedArchiveRows":4,"excludedRows":7,"coverageCurrent":93,"coverageDenominator":266,"coverageActualDelta":0,"archiveSizesOrFormatsMeasured":False,"completeCorrespondingSource":False,"noticeInventoryComplete":False,"signatureVerification":False,"securityClearance":False,"licenseClearance":False,"G0Approved":False,"productAcceptance":False,"distributionAllowed":False}
out["result"]="ALL_RETAINED_PROFILE_SOURCE_AND_METADATA_BINDINGS_CONSISTENT"
(B/"derived-review-bindings.json").write_text(json.dumps(out,indent=2)+"\n")
print(json.dumps({"result":out["result"],"profiles":[{"name":x["profile"],"rows":x["literalChecksumRows"],"excluded":x["excludedOtherInputs"]} for x in out["profiles"]],"path":str(B/"derived-review-bindings.json")}))

