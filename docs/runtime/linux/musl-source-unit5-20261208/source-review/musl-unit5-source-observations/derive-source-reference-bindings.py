"""Mechanical review of retained UNIT5 text and AST records only; collector is not imported."""
from pathlib import Path
import json, hashlib, ast, base64, re, datetime

BASE=Path(__file__).resolve().parent
def read(name):
    envelope=json.loads((BASE/name).read_text())
    assert envelope["toolResult"]["returncode"]==0
    return json.loads(envelope["toolResult"]["output"])
def sha(data):return hashlib.sha256(data).hexdigest()
def identity(data):return {"bytes":len(data),"sha256":sha(data),"gitBlobID":hashlib.sha1(("blob "+str(len(data))+"\0").encode()+data).hexdigest()}
a=read("frozen-source-plan-and-references.json")
b=read("frozen-baseline-and-original-references.json")
files={x["relative"]:x for x in a["files"]}
assert len(files)==10 and all(x["matchesFrozenBlob"] for x in files.values())
for x in files.values():
    data=x["text"].encode()
    assert len(data)==x["bytes"] and sha(data)==x["sha256"]
manifest=json.loads(files["manifest.json"]["text"])
assert {r["path"] for r in manifest["files"]}==set(files)-{"manifest.json"}
for r in manifest["files"]:
    assert all(r[k]==files[r["path"]][k] for k in ("bytes","sha256"))
plan=json.loads(files["plan.json"]["text"])
bindings=json.loads(files["reference-bindings.json"]["text"])
scope=json.loads(files["source-scope.json"]["text"])
reuse=json.loads(files["reuse-analysis.json"]["text"])
assert plan["collectorSHA256"]==files["collect_musl_source.py"]["sha256"]=="9a35af65914d8663180d0d4169cb678ad69914d4831cb068ec37be35cd0ab7aa"
assert plan["referenceBindingsSHA256"]==files["reference-bindings.json"]["sha256"]
assert plan["sourceScopeSHA256"]==files["source-scope.json"]["sha256"]
assert b["reuse"]["actualDelta"]==files["collector-delta.patch"]["text"]
assert b["reuse"]["baseline"]["sha256"]==plan["originalReviewedCollector"]["sha256"]=="5c864cc069743013c236289a466452d7e0c1bc855bbf057adfa74faf931a08c5"
assert b["reuse"]["unchangedDefinitions"]==reuse["unchangedTopLevelDefinitionsAST"]
assert b["reuse"]["changedDefinitions"]==reuse["changedTopLevelDefinitionsAST"]
assert len(b["reuse"]["unchangedDefinitions"])==13 and len(b["reuse"]["changedDefinitions"])==4
assert b["reuse"]["addedDefinitions"]==b["reuse"]["removedDefinitions"]==[]
assert len(b["documents"])==len(bindings["documents"])==7
assert [r["reference"] for r in b["documents"]]==bindings["documents"]
for r in b["documents"]:
    assert r["allDeclaredIdentitiesMatch"]
    assert all(r["actual"][k]==r["reference"][k] for k in ("bytes","sha256","gitBlobID"))
    if "text" in r:
        assert identity(r["text"].encode())==r["actual"]
docs={r["reference"]["path"].rsplit("/",1)[-1]:r for r in b["documents"]}
recipe=docs["APKBUILD"]["text"];raw=recipe.encode()
api=json.loads(docs["response.body"]["text"])
response=json.loads(docs["response-receipt.json"]["text"])
request=json.loads(docs["request.json"]["text"])
auth=json.loads(docs["authenticated-source.json"]["text"])
lexical=json.loads(docs["lexical-declarations.json"]["text"])
origin=docs["source-coverage.json"]["muslOriginGroup"]
assert api["ref"]==api["commit_id"]==auth["ref"]==auth["commit_id"]==plan["aportsRevision"]=="68e3a21a1aa6cc7d2b493f6dcf2e3489d85bccac"
assert api["file_path"]==request["expectedPath"]==auth["file_path"]=="main/musl/APKBUILD"
assert api["encoding"]=="base64" and base64.b64decode(api["content"],validate=True)==raw
rid=identity(raw)
assert api["content_sha256"]==auth["decodedSHA256"]==response["decodedRecipeSHA256"]==plan["aportsRecipeSHA256"]==rid["sha256"]
assert api["blob_id"]==auth["computedGitBlob"]==rid["gitBlobID"]
assert api["size"]==response["decodedRecipeBytes"]==rid["bytes"]==7092
assert response["httpStatus"]==200 and response["responseBodyComplete"] is True
assert response["responseBodySHA256"]==sha(docs["response.body"]["text"].encode())
assert request["expectedAportsCommit"]==plan["aportsRevision"]
assert request["url"]==response["responseURL"]
assert request["url"]=="https://gitlab.alpinelinux.org/api/v4/projects/alpine%2Faports/repository/files/main%2Fmusl%2FAPKBUILD?ref="+plan["aportsRevision"]
assert origin["aportsCommitDeclared"]==plan["aportsRevision"]
assert origin["packages"]==plan["installedPackagesInClosedLedger"]==scope["installedPackagesInClosedLedger"]
assert len(origin["packages"])==2
assert {p["name"] for p in origin["packages"]}=={"musl","musl-utils"}
assert all(p["version"]=="1.2.6-r7" and p["architecture"]=="aarch64" for p in origin["packages"])
assert lexical["declarations"]==origin["rawRecipeDeclarations"]
source_rows=[x for x in lexical["declarations"] if x["name"]=="source"]
sums=[x for x in lexical["declarations"] if x["name"]=="sha512sums"]
assert len(source_rows)==len(sums)==1
assert recipe.splitlines().count("pkgver=1.2.6")==1
source_text=source_rows[0]["rawAssignmentOrFirstLine"]
assert source_text==plan["rawRecipeSourceDeclaration"]==scope["rawSourceDeclaration"]["rawAssignmentOrFirstLine"]
assert recipe.count(source_text)==1
assert source_text.startswith('source="https://musl.libc.org/releases/musl-$pkgver.tar.gz\n')
assert re.findall(r'^sha512sums="(.*?)"\s*$',recipe,re.M|re.S)==[sums[0]["literalValueIfUnambiguous"]]
rows=[]
for line in sums[0]["literalValueIfUnambiguous"].strip().splitlines():
    m=re.fullmatch(r"([0-9a-f]{128})  (\S+)",line)
    assert m is not None
    rows.append({"filename":m.group(2),"declaredSHA512":m.group(1)})
assert len(rows)==len({r["filename"] for r in rows})==15
assert rows==[{"filename":x["filename"],"declaredSHA512":x["declaredSHA512"]} for x in origin["literalChecksumRows"]]
assert rows[0]["filename"]==plan["archiveFilename"]=="musl-1.2.6.tar.gz"
assert rows[0]["declaredSHA512"]==plan["expectedSHA512"]==scope["upstreamArchiveDeclaration"]["declaredSHA512"]
assert plan["url"]=="https://musl.libc.org/releases/musl-1.2.6.tar.gz"
assert plan["expectedRootDirectory"]=="musl-1.2.6"
assert 'builddir="$srcdir/musl-$pkgver"' in recipe
local_names=[line.strip() for line in source_text.splitlines()[1:-1] if line.strip()]
assert local_names==[x["filename"] for x in rows[1:]]
assert rows[1:]==[{"filename":x["filename"],"declaredSHA512":x["declaredSHA512"]} for x in scope["remainingRecipeInputsNotFetched"]]
assert len(local_names)==14==plan["remainingLocalRecipeInputs"]
assert sum(x.endswith(".patch") for x in local_names)==9
assert sum(not x.endswith(".patch") for x in local_names)==5
bounds={"maximumCompressedBytes":8388608,"maximumExpandedBytesIncludingAllHeadersAndPadding":67108864,"maximumOwnedStorageBytes":100663296,"maximumHTTPRequests":1,"requestDeadlineSeconds":120,"workDeadlineSeconds":570,"closeoutReserveSeconds":30,"outerTotalDeadlineSeconds":600,"maximumPhysicalHeadersAndLogicalMembersEach":10000,"retries":0,"redirects":0,"alternateURLs":0,"maximumInventoryBytes":8388608,"maximumNoticeBytes":4194304,"maximumNoticeFileBytes":262144,"maximumNoticeFiles":32}
assert all(plan["bounds"][k]==v for k,v in bounds.items())
assert plan["expectedArchiveBytes"] is None and plan["expectedArchiveSHA256"] is None and plan["expectedExpandedBytes"] is None
assert plan["originalSourceGitRevision"] is None
for key in ("G0Approved","completeCorrespondingSource","distributionAllowed","licenseClearance","noticeInventoryComplete","productAcceptance","securityClearance","sourceCodeExecuted","vendorPatchesApplied"):
    assert plan[key] is False
result={
 "schema":1,"atUTC":datetime.datetime.now(datetime.timezone.utc).isoformat(),
 "status":"EXACT_SOURCE_REFERENCE_AND_AST_BINDINGS_CONSISTENT",
 "method":"Read/parse saved text and AST records only; neither collector nor any archive was imported or executed.",
 "sourceCommit":a["commit"],"sourceTextFiles":10,"sourceTextBytes":a["totalBytes"],
 "manifestPayloads":len(manifest["files"]),"referenceDocuments":7,"referenceBytesRead":b["referenceBytesRead"],
 "recipeIdentity":rid,"originalAportsRevision":plan["aportsRevision"],
 "installedPackages":origin["packages"],
 "baseline":b["reuse"]["baseline"],"baselineCommit":b["reuse"]["baselineCommit"],
 "unchangedDefinitions":b["reuse"]["unchangedDefinitions"],"unchangedASTSHA256":b["reuse"]["unchangedASTSHA256"],
 "changedDefinitions":b["reuse"]["changedDefinitions"],"newOrRemovedDefinitions":[],
 "exactPatchMatchesRecomputedDiff":True,"recipeChecksumRows":rows,
 "onlyAdmittedURL":plan["url"],"onlyAdmittedArchiveSHA512":plan["expectedSHA512"],
 "localRecipeInputsNotAdmitted":14,"patchFilenameHints":9,"otherSupportFilenameHints":5,
 "boundedPlan":bounds,"actualArchiveIdentity":"NOT_REQUESTED_NOT_MEASURED",
 "sourceCustodyExecution":"NOT_RUN","networkRequestsByReviewer":0,"testsByReviewer":0,
 "legalSecurityProductAndDistributionClearance":False
}
target=BASE/"derived-source-reference-bindings.json"
if target.exists():raise FileExistsError("preserve prior review")
target.write_text(json.dumps(result,indent=2,sort_keys=True)+"\n")
print(json.dumps({"path":str(target),"bytes":target.stat().st_size,"sha256":sha(target.read_bytes()),"status":result["status"]},sort_keys=True))

