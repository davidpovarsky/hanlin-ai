import json,pathlib,hashlib,ast,re,urllib.parse,datetime
root=pathlib.Path("/Users/m1/builds/hanlin-linux-baselayout-icu-node-source-review-ff770f81")
S=json.loads((root/"observations/01-frozen-source-payload-map.json").read_text())["records"]
M=json.loads((root/"observations/02-source-ast-and-validator-deltas.json").read_text())
B=json.loads((root/"observations/03-exact-recipe-and-ledger-reference-binding.json").read_text())
refs={v["reference"]["path"]:v for v in B["references"].values()}
baseline=ast.parse(S["BASELINE"]["text"])
def dump(n):return ast.dump(n,include_attributes=False)
def name_of_assign(n):
    return n.targets[0].id if isinstance(n,ast.Assign) and len(n.targets)==1 and isinstance(n.targets[0],ast.Name) else None
def val(n):
    if isinstance(n,ast.Call) and isinstance(n.func,ast.Name) and n.func.id in ("Path","frozenset") and len(n.args)==1 and not n.keywords:
        return ast.literal_eval(n.args[0])
    return ast.literal_eval(n)
baseAssignments={name_of_assign(n):n for n in baseline.body if name_of_assign(n)}
allowedAssignmentChanges={"LEXICAL_PATH","LEXICAL_SHA","AUTHENTICATION_PATH","AUTHENTICATION_SHA","RECIPE_PATH","RECIPE_SHA","RECIPE_BLOB","APORTS_COMMIT","PREFIX","OUTPUT","MAX_REQUESTS","ALLOWED_FILES"}
groups={g["originPackage"]:g for g in B["reusedLedger"]["originGroups"]}
cumulative=S["cumulative-custody-binding.json"]["record"]
old=B["reusedLedger"]["priorEightInputCumulativeRecord"]
latest=B["reusedLatestAcceptedResult"]["ledgerRecord"]
assert cumulative["savedAdditiveChainNewestFirst"][1:]==old["savedAdditiveChainNewestFirst"]
assert cumulative["savedAdditiveChainNewestFirst"][0]["accounting"]==latest["literalChecksumRowAccountingOnly"]
assert cumulative["savedAdditiveChainNewestFirst"][0]["reference"]["sha256"]==B["reusedLatestAcceptedResult"]["ledgerIdentity"]["sha256"]
assert cumulative["savedAdditiveChainNewestFirst"][0]["rows"]==[{"origin":r["originPackage"],"filename":r["declaredFilename"],"declaredSHA512":r["declaredSHA512"]} for r in latest["rows"]]
custody={(r["origin"],r["filename"],r["declaredSHA512"]) for r in B["reusedLedger"]["originalReferencedKeys"]}
assert len(custody)==76
chain=[]
for step in reversed(cumulative["savedAdditiveChainNewestFirst"]):
    a=step["accounting"];before=len(custody);assert a["withReferencedCustodyBefore"]==before
    keys={(r["origin"],r["filename"],r["declaredSHA512"]) for r in step["rows"]}
    assert len(keys)==len(step["rows"]) and not keys&custody
    custody.update(keys);assert a["withReferencedCustodyAfter"]==len(custody)
    chain.append({"before":before,"added":len(keys),"after":len(custody),"referenceSHA256":step["reference"]["sha256"]})
assert len(custody)==cumulative["custodiedRowsBefore"]==117 and cumulative["missingRowsBefore"]==149 and cumulative["total"]==266
batch=S["batch-plan.json"]["record"]
assert batch["currentCoverage"]["withReferencedCustody"]==117 and batch["maximumTotalRequestsIfAllPredecessorsPass"]==31
assert batch["sourcePreparationRequests"]==batch["newRowsAfterPreparation"]==batch["collectorImportsOrExecutions"]==batch["testsExecuted"]==0
assert batch["serialOnly"] and batch["rootAloneDispatchesEachOriginalOuter"] and batch["stopAfterFirstNonAcceptingOrUnknownOutcome"]
assert not batch["newBatchRunnerOrScheduler"] and batch["stoppedAWKVulnerabilityReproducerExcluded"]
assert batch["maximumOwnRetainedStorageBytesAcrossProfiles"]==3*64*1024**2 and batch["proposedBatchFreeSpaceEnvelopeBytes"]==4*64*1024**2
assert batch["eachOuterOriginalTimeoutSeconds"]==600 and batch["outerTerminationGraceSeconds"]==10 and batch["outerKillGraceSeconds"]==5
profiles={};selectedKeys=set();excludedKeys=set();outputs=set();allNames=[]
for profile,count,version,rel in [("alpine-baselayout",12,"3.8.0","0"),("icu",4,"78.3","0"),("nodejs",15,"26.13.1","1")]:
    source=S[profile+"/collect_support.py"]["text"];tree=ast.parse(source)
    assignments={name_of_assign(n):n for n in tree.body if name_of_assign(n)}
    assert set(assignments)==set(baseAssignments)
    changed={name for name in assignments if dump(assignments[name])!=dump(baseAssignments[name])}
    assert changed==allowedAssignmentChanges
    assert len(tree.body)==len(baseline.body)
    for oldNode,newNode in zip(baseline.body,tree.body):
        if isinstance(oldNode,(ast.FunctionDef,ast.ClassDef)):continue
        name=name_of_assign(oldNode)
        if name in allowedAssignmentChanges:continue
        if isinstance(oldNode,ast.Expr) and isinstance(oldNode.value,ast.Constant) and isinstance(oldNode.value.value,str):continue
        assert dump(oldNode)==dump(newNode)
    constants={name:val(assignments[name].value) for name in ["REFERENCE","LEXICAL_PATH","LEXICAL_SHA","AUTHENTICATION_PATH","AUTHENTICATION_SHA","RECIPE_PATH","RECIPE_SHA","RECIPE_BLOB","APORTS_COMMIT","PREFIX","OUTPUT","MAX_REQUESTS","ALLOWED_FILES","ORIGIN","API_PREFIX"]}
    assert constants["MAX_REQUESTS"]==count and constants["REFERENCE"]=="24aa7058009ff57c1d0363cb8846a91b1dff87ae"
    validator=next(n for n in tree.body if isinstance(n,ast.FunctionDef) and n.name=="validate_spec")
    rawComparisons=[n for n in ast.walk(validator) if isinstance(n,ast.Compare) and isinstance(n.left,ast.Name) and n.left.id=="raw_source" and len(n.ops)==1 and isinstance(n.ops[0],ast.Eq)]
    assert len(rawComparisons)==1 and len(rawComparisons[0].comparators)==1 and isinstance(rawComparisons[0].comparators[0],ast.Constant)
    raw=ast.literal_eval(rawComparisons[0].comparators[0])
    selectedAssign=[n for n in ast.walk(validator) if name_of_assign(n)=="source_names"]
    excludedAssign=[n for n in ast.walk(validator) if name_of_assign(n)=="excluded_inputs"]
    assert len(selectedAssign)==len(excludedAssign)==1 and isinstance(selectedAssign[0].value,ast.List)
    names=val(selectedAssign[0].value);exclusions=set(val(excludedAssign[0].value))
    assert len(names)==len(set(names))==count and set(names)==set(constants["ALLOWED_FILES"])
    assert all(isinstance(x,str) and re.fullmatch(r"[A-Za-z0-9_][A-Za-z0-9_.-]*",x) for x in names)
    assert not set(names)&exclusions
    spec=S[profile+"/specification.json"]["record"];scope=S[profile+"/source-scope.json"]["record"];plan=S[profile+"/plan.json"]["record"]
    assert spec["collector_sha256"]==S[profile+"/collect_support.py"]["sha256"]==plan["collectorSHA256"]
    assert plan["specificationSHA256"]==S[profile+"/specification.json"]["sha256"]
    assert spec["output_root"]==constants["OUTPUT"]==plan["outputRoot"] and spec["output_root"] not in outputs
    outputs.add(spec["output_root"])
    recipe=refs[constants["RECIPE_PATH"]];lex=refs[constants["LEXICAL_PATH"]];auth=refs[constants["AUTHENTICATION_PATH"]]["record"]
    assert recipe["sha256"]==constants["RECIPE_SHA"] and recipe["gitBlobID"]==constants["RECIPE_BLOB"]
    assert lex["sha256"]==constants["LEXICAL_SHA"] and refs[constants["AUTHENTICATION_PATH"]]["sha256"]==constants["AUTHENTICATION_SHA"]
    assert all(refs[constants[k]]["reference"]["gitCommit"]==constants["REFERENCE"] for k in ["RECIPE_PATH","LEXICAL_PATH","AUTHENTICATION_PATH"])
    recipeText=recipe["text"];declarations=lex["record"]["declarations"]
    for key,expected in [("pkgname",profile),("pkgver",version),("pkgrel",rel)]:
        assert [d["literalValueIfUnambiguous"] for d in declarations if d["name"]==key]==[expected]
    sources=[d for d in declarations if d["name"]=="source"]
    assert len(sources)==1 and sources[0]["simpleLexicalCaptureComplete"] is True and sources[0]["rawAssignmentOrFirstLine"]==raw==scope["rawInitialSourceDeclaration"]
    assert raw in recipeText and raw.startswith('source="') and raw.endswith('"')
    literalTokens=raw[len('source="'):-1].split()
    assert literalTokens==scope["literalSelectionProof"]["initialTokens"]
    excludedTokens=scope["literalSelectionProof"]["excludedRawTokens"]
    assert names==[x for x in literalTokens if x not in excludedTokens]==scope["literalSelectionProof"]["selectedFixedNames"]
    # Exact same literal checksum form as the accepted collector; no shell or variable expansion.
    checksumPairs=re.findall(r"(?m)^([0-9a-f]{128})  ([^\s]+)\s*$",recipeText)
    checksums={filename:digest for digest,filename in checksumPairs}
    assert len(checksums)==len(checksumPairs)==scope["originalChecksumRowCount"]
    assert scope["allOriginalChecksumRows"]==[{"declaredSHA512":digest,"filename":filename} for digest,filename in checksumPairs]
    checksumDeclarations=[d for d in declarations if d["name"]=="sha512sums"]
    assert len(checksumDeclarations)==1 and checksumDeclarations[0]["interpretation"]=="LITERAL_ONLY_NO_SHELL_EVALUATION"
    assert re.findall(r"(?m)^([0-9a-f]{128})  ([^\s]+)\s*$",checksumDeclarations[0]["literalValueIfUnambiguous"])==checksumPairs
    excludedNames={x["filename"] for x in scope["excludedDeclaredInputs"]}
    assert set(checksums)==set(names)|excludedNames and exclusions==set(excludedTokens)|excludedNames
    assert auth["ref"]==auth["commit_id"]==constants["APORTS_COMMIT"]==scope["aportsRevision"]==groups[profile]["aportsCommitDeclared"]
    assert auth["file_name"]=="APKBUILD" and auth["file_path"]=="main/"+profile+"/APKBUILD"
    assert auth["content_sha256"]==auth["decodedSHA256"]==recipe["sha256"] and auth["blob_id"]==auth["computedGitBlob"]==recipe["gitBlobID"]
    assert auth["size"]==auth["decodedBytes"]==recipe["bytes"]
    requestPath=constants["RECIPE_PATH"].rsplit("/",1)[0]+"/request.json";request=refs[requestPath]["record"]
    assert request["expectedAportsCommit"]==constants["APORTS_COMMIT"]
    assert request["expectedPath"]=="main/"+profile+"/APKBUILD" and request["origin"]==profile
    assert request["method"]=="GET" and request["redirectsAllowed"] is False and request["retries"]==0
    assert request["authorizationOrCookiesSent"] is False
    assert request["url"]==constants["ORIGIN"]+constants["API_PREFIX"]+urllib.parse.quote(request["expectedPath"],safe="")+"?ref="+constants["APORTS_COMMIT"]
    expectedInputs=[]
    for name in names:
        path="main/"+profile+"/"+name
        url=constants["ORIGIN"]+constants["API_PREFIX"]+urllib.parse.quote(path,safe="")+"?ref="+constants["APORTS_COMMIT"]
        expectedInputs.append({"filename":name,"path":path,"url":url,"expectedSHA512FromExactRecipe":checksums[name],"expectedBytes":None,"expectedSHA256":None,"status":"NOT_REQUESTED"})
        key=(profile,name,checksums[name]);assert key not in custody and key not in selectedKeys
        originalRows={x["filename"]:x for x in groups[profile]["literalChecksumRows"]}
        assert originalRows[name]["declaredSHA512"]==checksums[name] and originalRows[name]["custody"]=="NOT_ESTABLISHED_IN_REFERENCED_RECOVERY_EVIDENCE"
        selectedKeys.add(key)
    assert spec["inputs"]==expectedInputs
    for row in scope["excludedDeclaredInputs"]:
        key=(profile,row["filename"],row["declaredSHA512"]);assert row["declaredSHA512"]==checksums[row["filename"]] and key not in selectedKeys and key not in custody
        assert not row["requestPrepared"] and not row["sourceTokenExpansionPerformed"] and not row["referencedCustodyEstablished"]
        excludedKeys.add(key)
    limits={**batch["limitsPerProfile"],"maximum_requests":count}
    assert spec["limits"]==limits
    assert plan["inputCount"]==scope["selectedLocalInputCount"]==len(expectedInputs)==count
    assert plan["aportsRevision"]==constants["APORTS_COMMIT"] and plan["recipeSHA256"]==recipe["sha256"]
    assert set(M["profiles"][profile]["changedDefinitions"])=={"validate_spec","run"}
    assert M["profiles"][profile]["entireValidatorLiteralOnly"] is False
    profiles[profile]={"sourceSHA256":S[profile+"/collect_support.py"]["sha256"],"specSHA256":S[profile+"/specification.json"]["sha256"],"aportsCommit":constants["APORTS_COMMIT"],"packageVersion":version+"-r"+rel,"recipeSHA256":recipe["sha256"],"recipeGitBlob":recipe["gitBlobID"],"rawInitialDeclarationSHA256":hashlib.sha256(raw.encode()).hexdigest(),"fixedSelectedNames":names,"selectedInputCount":count,"selectedInputs":expectedInputs,"checksumRows":len(checksums),"excludedTokens":excludedTokens,"excludedChecksumNames":sorted(excludedNames),"rawInitialDeclarationEqualityPresent":True,"fixedLiteralListPresent":True,"wholeValidatorLiteralOnly":False,"runtimeSelectionDynamic":False,"oldURLFirstAssumptionRemoved":True,"18HelperBodiesAndImportsUnchanged":True,"runControlPreservedExceptFixedStringLabels":True,"moduleChangesOnlyExplicitIdentityAssignmentsAndDocstring":True,"limits":limits,"outputRoot":spec["output_root"],"installedPackageBindings":scope["installedPackagesInClosedLedger"]}
    allNames.extend((profile,n) for n in names)
assert len(selectedKeys)==31 and len(excludedKeys)==8 and len(outputs)==3
assert selectedKeys=={(x["origin"],x["filename"],x["declaredSHA512"]) for x in cumulative["selectedRows"]}
assert all(x["alreadyReferenced"] is False for x in cumulative["selectedRows"])
assert batch["hypotheticalCoverageIfAllSelectedRowsLaterQualify"]==117+31==148 and batch["hypotheticalMissingRowsAfter"]==118
outer=S["outer-preparation.json"]["record"]
assert outer["status"]=="PREPARED_IDENTITY_MAP_NOT_EXECUTABLE_DISPATCH" and outer["newExecutor"] is False and outer["outputOrOuterDirectoriesCreated"] is False
assert all(x["expectedHead"] is None and x["expectedReview"] is None and x["reviewPath"] is None for x in outer["profiles"])
out={"schema":1,"completedUTC":datetime.datetime.now(datetime.timezone.utc).isoformat(),"status":"FROZEN_31_PROFILE_STATIC_BINDINGS_CONSISTENT","profiles":profiles,"priorCoverage":{"referenced":117,"unresolved":149,"total":266,"savedEightDeltaChain":chain},"proposedInputs":31,"excludedInputs":8,"hypotheticalOnlyAfterActualCompleteCustody":{"referenced":148,"unresolved":118},"currentNewCustodyRows":0,"prospectiveEnvelopeBytes":268435456,"actualExecution":"NOT_RUN","outerIdentityBinding":"PENDING_ROOT_REVIEW_AND_AUTHORIZATION","publicationBoundary":batch["publicationBoundary"],"behavioralTests":0,"collectorImportsOrCalls":0,"networkRequests":0,"preflightOperations":0,"sourceShellEvaluation":False}
p=root/"observations/04-structural-validator-and-input-binding.json";b=(json.dumps(out,indent=2,sort_keys=True)+"\n").encode()
with p.open("xb") as f:f.write(b)
print(json.dumps({"observation":{"path":str(p),"bytes":len(b),"sha256":hashlib.sha256(b).hexdigest()},"status":out["status"],"profiles":{k:{a:b for a,b in v.items() if a not in ["selectedInputs","limits","installedPackageBindings"]} for k,v in profiles.items()},"priorCoverage":out["priorCoverage"],"proposedInputs":31,"excludedInputs":8,"currentNewCustodyRows":0},sort_keys=True))
