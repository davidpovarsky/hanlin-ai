import pathlib,json,hashlib,ast,copy,re,urllib.parse,datetime
R=pathlib.Path("/Users/m1/builds/hanlin-linux-npm-pip-local-source-review-ff770f81")
load=lambda p:json.loads(pathlib.Path(p).read_bytes())
intake=load(R/"observations/00-frozen-source-intake.json");texts=intake["texts"]
references=load(R/"observations/02-original-reference-bindings.json")["records"]
refs={(v["gitCommit"],v["path"]):v for v in references}
def refbytes(ref):return (R/refs[(ref["gitCommit"],ref["path"])]["privateReviewCopy"]).read_bytes()
def refjson(ref):return json.loads(refbytes(ref))
def sha(b):return hashlib.sha256(b).hexdigest()
checks=[]
def check(name,ok):checks.append({"check":name,"passed":bool(ok)})
batch=json.loads(texts["batch-plan.json"]);cum=json.loads(texts["cumulative-custody-binding.json"])
manifest=json.loads(texts["manifest.json"])
filemap={v["path"]:v for v in intake["files"]}
entries=manifest["files"]
check("Exact frozen source manifest digest",sha(texts["manifest.json"].encode())=="cfcc17793b632c1dfdeb509d2ad13b5f02fe12996824806f05a2b6b08ead2574")
check("All manifest paths match frozen21 excludingmanifest",set(v["path"] for v in entries)==set(filemap)-{"manifest.json"})
check("All manifest payload sizes and hashes match Git bytes",all(v["bytes"]==filemap[v["path"]]["bytes"] and v["sha256"]==filemap[v["path"]]["sha256"] for v in entries))
baseline=refbytes(batch["collectorBaseline"]).decode()
bt=ast.parse(baseline)
bn={v.name:v for v in bt.body if isinstance(v,(ast.FunctionDef,ast.ClassDef))}
def top_assigns(tree):return {v.targets[0].id:v for v in tree.body if isinstance(v,ast.Assign) and len(v.targets)==1 and isinstance(v.targets[0],ast.Name)}
ba=top_assigns(bt)
def constants(tree):
 out={}
 for key,node in top_assigns(tree).items():
  v=node.value
  if isinstance(v,ast.Constant):out[key]=v.value
  elif isinstance(v,ast.Call) and isinstance(v.func,ast.Name) and v.func.id in ("Path","frozenset"):out[key]=ast.literal_eval(v.args[0])
 return out
def normalized(node,ints=False):
 z=copy.deepcopy(node)
 for v in ast.walk(z):
  if isinstance(v,ast.Constant) and isinstance(v.value,str):v.value="<str>"
  elif ints and isinstance(v,ast.Constant) and type(v.value) is int:v.value=0
 return ast.dump(z,include_attributes=False)
def literal_deltas(a,b,path=""):
 result=[]
 if type(a)!=type(b):return [{"path":path,"kind":"structure","before":type(a).__name__,"after":type(b).__name__}]
 if isinstance(a,ast.AST):
  if isinstance(a,ast.Constant):
   if type(a.value)!=type(b.value) or a.value!=b.value:return [{"path":path,"kind":"literal","type":type(a.value).__name__,"before":a.value,"after":b.value}]
   return []
  for field in a._fields:result+=literal_deltas(getattr(a,field),getattr(b,field),path+"."+field)
 elif isinstance(a,list):
  if len(a)!=len(b):return [{"path":path,"kind":"structure","beforeLength":len(a),"afterLength":len(b)}]
  for i,(x,y) in enumerate(zip(a,b)):result+=literal_deltas(x,y,path+"["+str(i)+"]")
 elif a!=b:result.append({"path":path,"kind":"structure","before":a,"after":b})
 return result
profile_results=[];selected=[]
expected_profiles={
 "npm":{"aports":"1f81e150c97ef27dfe07a8739fc128dc3bdab4c9","base":"community/npm","version":"12.2.3","release":"0","names":["dont-check-for-last-version.patch","npmrc"],"archive":"npm-12.2.3.tgz","firstSource":'source="https://registry.npmjs.org/npm/-/npm-$pkgver.tgz',"allowedIntegerDeltas":{(14,2),(15,3)}},
 "py3-pip":{"aports":"f9fb1b13f5dc2c04ee1f4659ca2600393581a6f0","base":"main/py3-pip","version":"26.2.1","release":"1","names":["certifi-cacert-2026.10.23.patch"],"archive":"pip-26.2.1.tar.gz","firstSource":'source="https://github.com/pypa/pip/archive/$pkgver/pip-$pkgver.tar.gz',"allowedIntegerDeltas":{(14,1),(15,2)}}}
for name,expected in expected_profiles.items():
 source=texts[name+"/collect_support.py"];tree=ast.parse(source);nodes={v.name:v for v in tree.body if isinstance(v,(ast.FunctionDef,ast.ClassDef))}
 spec=json.loads(texts[name+"/specification.json"]);plan=json.loads(texts[name+"/plan.json"]);bindings=json.loads(texts[name+"/reference-bindings.json"])
 const=constants(tree);assigns=top_assigns(tree)
 unchanged=[n for n in bn if n in nodes and ast.dump(bn[n],include_attributes=False)==ast.dump(nodes[n],include_attributes=False) and ast.get_source_segment(baseline,bn[n])==ast.get_source_segment(source,nodes[n])]
 check(name+":same20definitions and18byte/AST-identical helpers",set(nodes)==set(bn) and len(unchanged)==18 and set(nodes)-set(unchanged)=={"validate_spec","run"})
 imports=lambda tr:[ast.dump(n,include_attributes=False) for n in tr.body if isinstance(n,(ast.Import,ast.ImportFrom))]
 check(name+":original imports unchanged",imports(bt)==imports(tree))
 check(name+":run differs only in string literals",normalized(bn["run"])==normalized(nodes["run"]))
 check(name+":validate_spec control structure differs only in scalar literals",normalized(bn["validate_spec"],True)==normalized(nodes["validate_spec"],True))
 deltas=literal_deltas(bn["validate_spec"],nodes["validate_spec"])
 int_deltas=[(x["before"],x["after"]) for x in deltas if x.get("type")=="int"]
 check(name+":onlyqualified integer count changes",bool(int_deltas) and set(int_deltas)<=expected["allowedIntegerDeltas"] and all(x["kind"]=="literal" and x.get("type") in ("str","int") for x in deltas))
 allowed_assignments={"REFERENCE","LEXICAL_PATH","LEXICAL_SHA","AUTHENTICATION_PATH","AUTHENTICATION_SHA","RECIPE_PATH","RECIPE_SHA","RECIPE_BLOB","APORTS_COMMIT","PREFIX","REPOSITORY","OUTPUT","MAX_REQUESTS","ALLOWED_FILES"}
 changed_assignments=[k for k in ba if k not in assigns or ast.dump(ba[k],include_attributes=False)!=ast.dump(assigns[k],include_attributes=False)]
 check(name+":only fixed identity/count/allowlist module assignments change",set(assigns)==set(ba) and set(changed_assignments)<=allowed_assignments)
 other=lambda tr:[ast.dump(n,include_attributes=False) for n in tr.body if not isinstance(n,(ast.Import,ast.ImportFrom,ast.Assign,ast.FunctionDef,ast.ClassDef)) and not (isinstance(n,ast.Expr) and isinstance(n.value,ast.Constant) and isinstance(n.value.value,str))]
 check(name+":no new executable module statement",other(bt)==other(tree))
 check(name+":unchanged fixed API origin and route",const["ORIGIN"]=="https://gitlab.alpinelinux.org" and const["API_PREFIX"]=="/api/v4/projects/alpine%2Faports/repository/files/")
 docs={pathlib.PurePosixPath(v["path"]).name:v for v in bindings["documents"]}
 recipe=refbytes(docs["APKBUILD"]);lex=refjson(docs["lexical-declarations.json"]);auth=refjson(docs["authenticated-source.json"]);request=refjson(docs["request.json"])
 for constant,label in [("RECIPE_PATH","APKBUILD"),("LEXICAL_PATH","lexical-declarations.json"),("AUTHENTICATION_PATH","authenticated-source.json")]:
  check(name+":"+constant+" exactoriginalreference",const[constant]==docs[label]["path"] and const["REFERENCE"]==docs[label]["gitCommit"])
 for constant,label in [("RECIPE_SHA","APKBUILD"),("LEXICAL_SHA","lexical-declarations.json"),("AUTHENTICATION_SHA","authenticated-source.json")]:
  check(name+":"+constant+" exactoriginaldigest",const[constant]==docs[label]["sha256"])
 check(name+":recipe/authenticatedpath/ref/bytes/blobidentity",const["APORTS_COMMIT"]==expected["aports"]==auth["ref"]==auth["commit_id"] and auth["file_path"]==expected["base"]+"/APKBUILD" and auth["decodedSHA256"]==auth["content_sha256"]==sha(recipe)==const["RECIPE_SHA"] and auth["decodedBytes"]==auth["size"]==len(recipe) and auth["blob_id"]==auth["computedGitBlob"]==const["RECIPE_BLOB"]==docs["APKBUILD"]["gitBlobID"])
 q=lambda path:"https://gitlab.alpinelinux.org/api/v4/projects/alpine%2Faports/repository/files/"+urllib.parse.quote(path,safe="")+"?ref="+expected["aports"]
 check(name+":retained original request binds recipe route",request["url"]==q(expected["base"]+"/APKBUILD") and request["expectedPath"]==expected["base"]+"/APKBUILD" and request["expectedAportsCommit"]==expected["aports"] and request["method"]=="GET" and request["authorizationOrCookiesSent"] is False and request["redirectsAllowed"] is False)
 declarations=lex["declarations"]
 for field,value in [("pkgname",name),("pkgver",expected["version"]),("pkgrel",expected["release"])]:
  check(name+":literal "+field,[x["literalValueIfUnambiguous"] for x in declarations if x["name"]==field]==[value])
 src=[x for x in declarations if x["name"]=="source"]
 check(name+":onecomplete retained source block",len(src)==1 and src[0]["simpleLexicalCaptureComplete"] and src[0]["rawAssignmentOrFirstLine"] in recipe.decode())
 lines=src[0]["rawAssignmentOrFirstLine"].splitlines()
 names=[line.strip() for line in lines[1:-1] if line.strip()]
 check(name+":exact initial localnames/order and excluded archive URL",lines[0]==expected["firstSource"] and lines[-1].strip()=='"' and names==expected["names"] and list(const["ALLOWED_FILES"])==names)
 pairs=re.findall(r"(?m)^([0-9a-f]{128})  ([^\s]+)\s*$",recipe.decode());sums={filename:value for value,filename in pairs}
 check(name+":literalchecksum set unique and complete",len(pairs)==len(sums)==len(names)+1 and set(sums)==set(names)|{expected["archive"]})
 expected_inputs=[{"filename":n,"path":expected["base"]+"/"+n,"url":q(expected["base"]+"/"+n),"expectedSHA512FromExactRecipe":sums[n],"expectedBytes":None,"expectedSHA256":None,"status":"NOT_REQUESTED"} for n in names]
 check(name+":specexactpath/ref/hash/order/unknownbytes",spec["inputs"]==expected_inputs)
 check(name+":specsourcehash/maxrequests/fixedoutput",spec["collector_sha256"]==sha(source.encode()) and spec["limits"]["maximum_requests"]==const["MAX_REQUESTS"]==len(names) and spec["output_root"]==const["OUTPUT"])
 check(name+":fixedsourceprofilepath",const["PREFIX"]=="docs/runtime/linux/npm-pip-local-source-20261209/"+name and const["REPOSITORY"]=="/Users/m1/builds/hanlin-linux-ci-controls-ff770f81")
 selected += [(name,n,sums[n]) for n in names]
 profile_results.append({"profile":name,"collectorSHA256":sha(source.encode()),"specSHA256":sha(texts[name+"/specification.json"].encode()),"unchangedDefinitions":unchanged,"changedDefinitions":["validate_spec","run"],"changedTopAssignments":changed_assignments,"validateLiteralDeltas":deltas,"runLiteralDeltas":literal_deltas(bn["run"],nodes["run"]),"integerCountDeltas":[list(x) for x in int_deltas],"qualifiedInputs":expected_inputs,"recipeReference":docs["APKBUILD"],"recipeAuthenticationReference":docs["authenticated-source.json"],"requestReference":docs["request.json"],"excludedArchive":{"filename":expected["archive"],"declaredSHA512":sums[expected["archive"]]},"limits":spec["limits"]})
ledger=refjson(cum["originalLedger"]);all_rows={};initial_known=set()
sentinel="NOT_ESTABLISHED_IN_REFERENCED_RECOVERY_EVIDENCE"
for group in ledger["originGroups"]:
 for row in group["literalChecksumRows"]:
  identity=(group["originPackage"],row["filename"],row["declaredSHA512"])
  check("unique original row "+"/".join(identity[:2]),identity not in all_rows)
  all_rows[identity]=row
  if row["custody"]!=sentinel:initial_known.add(identity)
check("fulloriginal266/76ledger counts",len(all_rows)==266 and len(initial_known)==76 and ledger["counts"]["literalChecksumRows"]==266 and ledger["counts"]["literalChecksumRowsWithReferencedCustody"]==76)
known=set(initial_known);chain=[]
for saved in reversed(cum["savedAdditiveChainNewestFirst"]):
 delta=refjson(saved["reference"]);rows=delta.get("rows",[delta])
 new=[]
 for row in rows:
  identity=(row.get("originPackage",delta.get("originPackage")),row.get("declaredFilename",row.get("filename")),row["declaredSHA512"])
  check("delta exact original unresolved and distinct "+str(identity[:2]),identity in all_rows and all_rows[identity]["custody"]==sentinel and identity not in known and identity not in new)
  new.append(identity)
 normalized_saved={(r["origin"],r["filename"],r["declaredSHA512"]) for r in saved["rows"]}
 check("saved cumulative rows equal actual delta "+saved["reference"]["path"],len(normalized_saved)==len(new) and normalized_saved==set(new))
 before=len(known);known.update(new);after=len(known)
 accounting=saved.get("accounting")
 if accounting:
  check("saved cumulative accounting "+saved["reference"]["path"],accounting["withReferencedCustodyBefore"]==before and accounting["withReferencedCustodyAfter"]==after and accounting["total"]==266 and accounting["withoutReferencedCustodyAfter"]==266-after)
 chain.append({"reference":saved["reference"],"before":before,"added":len(new),"after":after,"rows":[{"origin":a,"filename":b,"declaredSHA512":c} for a,b,c in new]})
check("complete114referencedrows",len(known)==114 and cum["custodiedRowsBefore"]==114 and cum["missingRowsBefore"]==152 and cum["total"]==266)
check("exactdeclaredchain76to114",[r["after"] for r in chain]==[77,78,92,93,97,106,114])
check("three selected identities distinct and original unresolved",len(selected)==len(set(selected))==3 and all(k in all_rows and all_rows[k]["custody"]==sentinel and k not in known for k in selected))
check("cumulative proposed rows exact",{(r["origin"],r["filename"],r["declaredSHA512"]) for r in cum["selectedRows"]}==set(selected) and all(r["alreadyReferenced"] is False for r in cum["selectedRows"]))
check("batchhypotheticalcountsnotactual",batch["newRowsAfterPreparation"]==0 and batch["hypotheticalCoverageIfAllSelectedRowsLaterQualify"]==117 and batch["hypotheticalMissingRowsAfter"]==149 and batch["sourcePreparationRequests"]==0 and batch["collectorImportsOrExecutions"]==0)
check("batchboundedserialfirstfailure",batch["serialOnly"] is True and batch["stopAfterFirstNonAcceptingOrUnknownOutcome"] is True and batch["maximumTotalRequestsIfAllPredecessorsPass"]==3 and batch["maximumProfiles"]==2 and batch["maximumOwnRetainedStorageBytesAcrossProfiles"]==2*67108864 and batch["proposedBatchFreeSpaceEnvelopeBytes"]==3*67108864)
for rec in profile_results:
 row=next(x for x in batch["profilesInRootDecisionOrder"] if x["profile"]==rec["profile"])
 check(rec["profile"]+":batchsource/spec/input/recipe binding",row["collectorSHA256"]==rec["collectorSHA256"] and row["specificationSHA256"]==rec["specSHA256"] and row["inputCount"]==len(rec["qualifiedInputs"]) and row["recipeSHA256"]==rec["recipeReference"]["sha256"])
outer=json.loads(texts["outer-preparation.json"])
check("outernewreviewandexecutionbindingremainpending",all(x["expectedHead"] is None and x["expectedReview"] is None and x["reviewPath"] is None for x in outer["profiles"]) and outer["outputOrOuterDirectoriesCreated"] is False and outer["newExecutor"] is False)
out={"schema":1,"scope":"Read-only source/AST/metadata derivation; no import/evaluation of original collector or APKBUILD","reviewer":"/root/upstream_gate","observedUTC":datetime.datetime.now(datetime.timezone.utc).isoformat(),"profiles":profile_results,"ledger":{"originalRows":266,"initialReferencedRows":76,"chain":chain,"currentReferencedRows":114,"currentMissingRows":152,"referencedIdentities":[{"origin":a,"filename":b,"declaredSHA512":c} for a,b,c in sorted(known)],"selectedDistinctNewIdentities":[{"origin":a,"filename":b,"declaredSHA512":c} for a,b,c in selected],"actualAddedRowsByThisPreparation":0,"hypotheticalReferencedIfAllThreeLaterQualify":117,"hypotheticalMissingAfter":149},"checks":checks,"failedChecks":[x for x in checks if not x["passed"]]}
out["status"]="NO_SOURCE_BINDING_DISCREPANCY" if not out["failedChecks"] else "FINDINGS_REQUIRE_DISPOSITION"
p=R/"observations/03-source-and-full-ledger-audit.json"
with p.open("x") as f:json.dump(out,f,indent=2,sort_keys=True);f.write("\n")
print(json.dumps({"status":out["status"],"checkCount":len(checks),"failedChecks":out["failedChecks"],"ledgerCounts":{"all":266,"initial":76,"current":114,"proposedDistinct":3},"integerDeltas":[{"profile":x["profile"],"values":x["integerCountDeltas"]} for x in profile_results],"observation":{"path":str(p),"bytes":p.stat().st_size,"sha256":sha(p.read_bytes())}}))
