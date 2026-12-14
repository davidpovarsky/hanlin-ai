from pathlib import Path
import json, hashlib, ast, re, difflib, urllib.parse, datetime
BASE=Path("/workspace/scratch/0eb5500e7ead/review-compatibility-0804")
OBS=BASE/"musl-unit6-source-observations"
def h(b):return hashlib.sha256(b).hexdigest()
def bid(b):return hashlib.sha1(("blob "+str(len(b))+"\0").encode()+b).hexdigest()
def capture(p):
    result=json.loads(p.read_text())["toolResult"]
    assert result["ok"] is True and result["returncode"]==0
    assert not result.get("_truncation",{}).get("response_truncated",False)
    return json.loads(result["output"])
inventory=capture(OBS/"frozen-source-inventory.json")
meta={x["relative"]:x for x in inventory["files"]}
assert inventory["commit"]==inventory["head"]=="ddd6dfb96decb3b269483d4ade591c63ae7186dd"
assert inventory["status"]==""
assert len(meta)==11 and sum(x["bytes"] for x in meta.values())==97912 and all(x["matchesFrozenBlob"] for x in meta.values())
texts={}
for p in sorted(OBS.glob("frozen-source-slice-*.json")):
    for row in capture(p)["files"]:
        raw=row["text"].encode()
        assert len(raw)==meta[row["relative"]]["bytes"] and h(raw)==meta[row["relative"]]["sha256"]
        assert bid(raw)==meta[row["relative"]]["gitBlob"]
        texts[row["relative"]]=row["text"]
assert len(texts)==10
spec=json.loads(texts["specification.json"]);plan=json.loads(texts["plan.json"]);reuse=json.loads(texts["reuse-analysis.json"]);refs=json.loads(texts["reference-bindings.json"]);manifest=json.loads(texts["manifest.json"])
for row in manifest["files"]:
    assert row["bytes"]==meta[row["path"]]["bytes"] and row["sha256"]==meta[row["path"]]["sha256"]
assert {x["path"] for x in manifest["files"]}==set(meta)-{"manifest.json"}
baseline_capture=capture(BASE/"busybox-unit2-source-observations/frozen-0c3a-successor.json")
baseline_record=next(x for x in baseline_capture["files"] if x["name"]=="collect_support.py")
old=baseline_record["value"];new=texts["collect_support.py"]
assert h(old.encode())==reuse["baselineSHA256"]=="3b852f8217528f157f383b3537ca27d2a6a78f9690a264026fe396d81e4204d4"
assert h(new.encode())==spec["collector_sha256"]==plan["collectorSHA256"]==reuse["collectorSHA256"]
old_tree=ast.parse(old);new_tree=ast.parse(new)
def definitions(t):return {n.name:n for n in t.body if isinstance(n,(ast.FunctionDef,ast.ClassDef))}
od=definitions(old_tree);nd=definitions(new_tree)
assert set(od)==set(nd) and len(nd)==20
changed=sorted(n for n in nd if ast.dump(od[n],include_attributes=False)!=ast.dump(nd[n],include_attributes=False))
unchanged=sorted(set(nd)-set(changed))
assert changed==sorted(reuse["changedDefinitions"])==["run","validate_spec"]
assert unchanged==sorted(reuse["unchangedDefinitions"]) and len(unchanged)==18
assert [ast.dump(n,include_attributes=False) for n in old_tree.body if isinstance(n,(ast.Import,ast.ImportFrom))]==[ast.dump(n,include_attributes=False) for n in new_tree.body if isinstance(n,(ast.Import,ast.ImportFrom))]
actual_diff="".join(difflib.unified_diff(old.splitlines(keepends=True),new.splitlines(keepends=True),fromfile="UNIT2-reviewed/collect_support.py",tofile="UNIT6-source-only/collect_support.py"))
assert actual_diff==texts["collector-delta.patch"]
assert h(actual_diff.encode())==plan["collectorDeltaSHA256"]
const={n.targets[0].id:n.value for n in new_tree.body if isinstance(n,ast.Assign) and len(n.targets)==1 and isinstance(n.targets[0],ast.Name)}
def literal(name):return ast.literal_eval(const[name])
names=ast.literal_eval(const["ALLOWED_FILES"].args[0])
assert len(names)==len(set(names))==14 and literal("MAX_REQUESTS")==14
assert const["ALLOWED_FILES"].func.id=="frozenset"
assert literal("REFERENCE")=="24aa7058009ff57c1d0363cb8846a91b1dff87ae"
assert literal("APORTS_COMMIT")==plan["aportsRevision"]=="68e3a21a1aa6cc7d2b493f6dcf2e3489d85bccac"
assert ast.literal_eval(const["OUTPUT"].args[0])==spec["output_root"]==plan["outputRoot"]
for key in ["MAX_RESPONSE","MAX_DECODED","MAX_AGGREGATE","MAX_DECODED_AGGREGATE","CAMPAIGN_SECONDS","WORK_SECONDS","REQUEST_SECONDS","ORIGIN","API_PREFIX","SAFE_HEADER_NAMES","REPOSITORY"]:
    old_value=next(n.value for n in old_tree.body if isinstance(n,ast.Assign) and len(n.targets)==1 and isinstance(n.targets[0],ast.Name) and n.targets[0].id==key)
    assert ast.dump(old_value,include_attributes=False)==ast.dump(const[key],include_attributes=False)
base_spec=next(x for x in baseline_capture["files"] if x["name"]=="specification.json")["value"]
if isinstance(base_spec,str):base_spec=json.loads(base_spec)
assert {k:v for k,v in spec["limits"].items() if k!="maximum_requests"}=={k:v for k,v in base_spec["limits"].items() if k!="maximum_requests"}
assert base_spec["limits"]["maximum_requests"]==30 and spec["limits"]["maximum_requests"]==14
assert plan["limits"]==spec["limits"] and plan["inputs"]==spec["inputs"]
assert plan["specificationSHA256"]==h(texts["specification.json"].encode())
oldrefs=capture(BASE/"musl-unit5-source-observations/frozen-baseline-and-original-references.json")
known={x["reference"]["path"]:x for x in oldrefs["documents"] if "text" in x}
unit5=capture(BASE/"musl-unit5-source-observations/frozen-source-plan-and-references.json")
scope_record=next(x for x in unit5["files"] if x["relative"]=="source-scope.json")
scope=json.loads(scope_record["text"])
bindings=capture(OBS/"frozen-reference-git-object-bindings.json")["references"]
assert len(bindings)==6
for entry in bindings:
    ref=entry["reference"]
    if ref["path"].endswith("/busybox-support-unit2-20261208/collect_support.py"):
        assert entry["bytes"]==len(old.encode()) and entry["gitBlob"]==bid(old.encode())
    else:
        record=scope_record if ref["path"].endswith("/source-scope.json") else known[ref["path"]]
        raw=record["text"].encode()
        assert entry["bytes"]==len(raw)==ref["bytes"]
        assert entry["gitBlob"]==bid(raw)==ref["gitBlobID"] and h(raw)==ref["sha256"]
recipe_record=known[literal("RECIPE_PATH")];recipe=recipe_record["text"]
lexical=json.loads(known[literal("LEXICAL_PATH")]["text"])
authentication=json.loads(known[literal("AUTHENTICATION_PATH")]["text"])
assert h(recipe.encode())==literal("RECIPE_SHA")==plan["recipeSHA256"]
assert bid(recipe.encode())==literal("RECIPE_BLOB")
assert h(known[literal("LEXICAL_PATH")]["text"].encode())==literal("LEXICAL_SHA")
assert h(known[literal("AUTHENTICATION_PATH")]["text"].encode())==literal("AUTHENTICATION_SHA")
assert authentication["ref"]==authentication["commit_id"]==literal("APORTS_COMMIT")
assert authentication["content_sha256"]==authentication["decodedSHA256"]==literal("RECIPE_SHA")
assert authentication["blob_id"]==authentication["computedGitBlob"]==literal("RECIPE_BLOB")
declarations=lexical["declarations"]
for name,expected in [("pkgname","musl"),("pkgver","1.2.6"),("pkgrel","7")]:
    assert [x["literalValueIfUnambiguous"] for x in declarations if x["name"]==name]==[expected]
source=next(x for x in declarations if x["name"]=="source")
assert source["simpleLexicalCaptureComplete"] and source["rawAssignmentOrFirstLine"] in recipe
source_names=[x.strip() for x in source["rawAssignmentOrFirstLine"].splitlines()[1:-1] if x.strip()]
assert source_names==list(names)
pairs=re.findall(r"(?m)^([0-9a-f]{128})  ([^\s]+)\s*$",recipe)
assert len(pairs)==15 and len(dict((n,v) for v,n in pairs))==15
checks=dict((name,value) for value,name in pairs)
assert set(checks)==set(names)|{"musl-1.2.6.tar.gz"}
checksum_decl=next(x for x in declarations if x["name"]=="sha512sums")
assert checksum_decl["interpretation"]=="LITERAL_ONLY_NO_SHELL_EVALUATION"
assert re.findall(r"(?m)^([0-9a-f]{128})  ([^\s]+)\s*$",checksum_decl["literalValueIfUnambiguous"])==pairs
expected=[]
for name in source_names:
    path="main/musl/"+name
    expected.append({"filename":name,"path":path,"url":"https://gitlab.alpinelinux.org/api/v4/projects/alpine%2Faports/repository/files/"+urllib.parse.quote(path,safe="")+"?ref="+literal("APORTS_COMMIT"),"expectedSHA512FromExactRecipe":checks[name],"expectedBytes":None,"expectedSHA256":None,"status":"NOT_REQUESTED"})
assert expected==spec["inputs"] and len(expected)==14
assert [(x["filename"],x["expectedSHA512FromExactRecipe"]) for x in expected]==[(x["filename"],x["declaredSHA512"]) for x in scope["remainingRecipeInputsNotFetched"]]
assert plan["inputCount"]==scope["remainingLocalInputCount"]==14
assert plan["patchFilenameCount"]==sum(x["filename"].endswith(".patch") for x in expected)==9
assert plan["otherSupportFilenameCount"]==5
assert not any(x["filename"]=="musl-1.2.6.tar.gz" or x["url"].startswith("https://musl.libc.org") for x in expected)
for key in ["archiveParsing","completeCorrespondingSource","distributionAllowed","legalClearance","nativeBuildsOrGuestExecutions","patchApplication","productAcceptance","securityBehaviorTests","securityClearance","signatureOperations","testsExecuted","vulnerabilityReproduction"]:
    assert plan[key] is False or plan[key]==0
assert plan["originalSourceArchiveAlreadyClosed"]["refetch"] is False
result={"schema":1,"atUTC":datetime.datetime.now(datetime.timezone.utc).isoformat(),"status":"FROZEN_UNIT6_SOURCE_SCOPE_AND_REUSE_BINDINGS_MATCH",
"commit":inventory["commit"],"cleanHEAD":True,"files":11,"textBytes":97912,"allFrozenGitBlobsMatch":True,
"manifestPayloads":len(manifest["files"]),"collectorSHA256":h(new.encode()),"specSHA256":h(texts["specification.json"].encode()),
"baseline":{"sourceReviewCommit":baseline_capture["frozenCommit"],"actualReuseCommit":reuse["baselineCommit"],"bytes":len(old.encode()),"sha256":h(old.encode()),"gitBlob":bid(old.encode())},
"changedDefinitions":changed,"unchangedDefinitions":unchanged,"unchangedCount":18,
"unchangedASTSHA256":{name:h(ast.dump(nd[name],include_attributes=False).encode()) for name in unchanged},
"deltaExactlyMatchesRetainedUnifiedPatch":True,"deltaSHA256":h(actual_diff.encode()),
"referenceMetadataAndSavedTextBindings":bindings,"referenceDocumentsMatched":5,
"recipeChecksumRows":15,"eligibleExactLocalInputs":expected,"sourceNamesMatchFrozenUNIT5RemainingInputs":True,
"patchFilenameHints":9,"otherSupportFilenameHints":5,"noSourceContentSemanticsInferred":True,
"archiveExcluded":True,"limits":spec["limits"],"allOtherOriginalTransportLimitsUnchanged":True,
"sourceInputsExecuted":False,"collectorImportedOrInvoked":False,"behaviorControlsOrTestsExecuted":False,
"requestsByReviewer":0,"archiveOrSignatureOrIndexOrNativeOperations":0,
"actualOperationStatus":"NOT_RUN","sourceScope":"Static AST, literal declaration and immutable text/Git-blob binding only. Reuses accepted original transport/authentication review; no proof of future actual network/content success or legal/security/product acceptance."}
dest=OBS/"derived-source-scope-and-reuse-bindings.json"
with dest.open("x") as out:json.dump(result,out,sort_keys=True,indent=2);out.write("\n")
print(json.dumps({"path":str(dest),"bytes":dest.stat().st_size,"sha256":h(dest.read_bytes()),"status":result["status"]},sort_keys=True))

