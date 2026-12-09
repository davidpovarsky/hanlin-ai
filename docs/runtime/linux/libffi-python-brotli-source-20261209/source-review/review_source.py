import ast,json,hashlib,subprocess,datetime,re,copy,urllib.parse
from pathlib import Path
repo=Path("/Users/m1/builds/hanlin-linux-ci-controls-ff770f81")
rev="a70850fdfa4d77ee3cad01a12575507ffcd1d0f8";prefix="docs/runtime/linux/libffi-python-brotli-source-20261209"
out=Path("/Users/m1/builds/hanlin-linux-runtime-local-root-source-review-ff770f81");assert not out.exists()
refs=[]
def sha(b):return hashlib.sha256(b).hexdigest()
def blob(commit,path,h=None,n=None):
 b=subprocess.check_output(["git","-C",str(repo),"show",commit+":"+path],timeout=10)
 if h:assert sha(b)==h,path
 if n is not None:assert len(b)==n,path
 refs.append({"commit":commit,"path":path,"bytes":len(b),"sha256":sha(b)})
 return b
def doc(commit,path,h=None,n=None):return json.loads(blob(commit,path,h,n))
plan=doc(rev,prefix+"/batch-plan.json","6333a58e17bfd39939f5d5b8fb39ab9cb5b66d0bc1c825c11621b53e177bd9fd",6521)
blob(rev,prefix+"/manifest.json","e2997f4f743fa216faf2a67087c699e730a99a59bb235e24085a2ccece987d9c",4744)
binding=doc(rev,prefix+"/cumulative-custody-binding.json","1949d355374c629cb73a164599e5a245a591cba19eb1df8b3dc98958e6fe7406",15436)
original=plan["collectorBaseline"];base=blob(original["gitCommit"],original["path"],original["sha256"],original["bytes"]).decode()
bt=ast.parse(base);bd={x.name:x for x in bt.body if isinstance(x,(ast.FunctionDef,ast.ClassDef))}
def segment(src,node):return "".join(src.splitlines(True)[node.lineno-1:node.end_lineno])
def assignments(tree):return {x.targets[0].id:x.value for x in tree.body if isinstance(x,ast.Assign) and len(x.targets)==1 and isinstance(x.targets[0],ast.Name)}
ba=assignments(bt)
def imports(tree):return [ast.dump(x,include_attributes=False) for x in tree.body if isinstance(x,(ast.Import,ast.ImportFrom))]
def delta(a,b,path="node"):
 if isinstance(a,ast.AST):
  assert isinstance(b,type(a)),path
  result=[]
  af=dict(ast.iter_fields(a));bf=dict(ast.iter_fields(b));assert set(af)==set(bf)
  for k in af:result+=delta(af[k],bf[k],path+"."+k)
  return result
 if isinstance(a,list):
  assert isinstance(b,list) and len(a)==len(b),path
  return sum((delta(x,y,path+"["+str(i)+"]") for i,(x,y) in enumerate(zip(a,b))),[])
 if a!=b:return [{"path":path,"before":a,"after":b}]
 return []
lr=binding["originalLedger"];ledger=doc(lr["gitCommit"],lr["path"],lr["sha256"],lr["bytes"])
missing="NOT_ESTABLISHED_IN_REFERENCED_RECOVERY_EVIDENCE"
allrows={};groups={}
for group in ledger["originGroups"]:
 groups[group["originPackage"]]=group
 for row in group["literalChecksumRows"]:
  key=(group["originPackage"],row["filename"],row["declaredSHA512"]);assert key not in allrows;allrows[key]=row
assert len(allrows)==ledger["counts"]["literalChecksumRows"]==266
known={k for k,v in allrows.items() if v["custody"]!=missing};assert len(known)==ledger["counts"]["literalChecksumRowsWithReferencedCustody"]==76
chain=[];ref=plan["currentCoverage"]["reference"]
while ref:
 d=doc(ref["gitCommit"],ref["path"],ref["sha256"],ref["bytes"]);chain.append((ref,d));ref=d.get("precedingAdditiveDelta")
assert len(chain)==6
counts=[76]
for ref,d in reversed(chain):
 acc=d["literalChecksumRowAccountingOnly"];assert acc["withReferencedCustodyBefore"]==len(known)
 for row in d.get("rows",[d]):
  key=(row.get("originPackage",d.get("originPackage")),row.get("declaredFilename",row.get("filename")),row["declaredSHA512"])
  assert key in allrows and key not in known and allrows[key]["custody"]==missing;known.add(key)
 assert acc["withReferencedCustodyAfter"]==len(known);counts.append(len(known))
assert counts==[76,77,78,92,93,97,106]
allowchanged={"LEXICAL_PATH","LEXICAL_SHA","AUTHENTICATION_PATH","AUTHENTICATION_SHA","RECIPE_PATH","RECIPE_SHA","RECIPE_BLOB","APORTS_COMMIT","PREFIX","OUTPUT","MAX_REQUESTS","ALLOWED_FILES"}
profile_results=[];selected=[]
for p in plan["profilesInRootDecisionOrder"]:
 name=p["profile"];n=p["inputCount"];src=blob(rev,prefix+"/"+name+"/collect_support.py",p["collectorSHA256"]).decode();tree=ast.parse(src);defs={x.name:x for x in tree.body if isinstance(x,(ast.FunctionDef,ast.ClassDef))};a=assignments(tree)
 assert set(defs)==set(bd) and set(a)==set(ba) and imports(tree)==imports(bt)
 unchanged=[]
 for fn in defs:
  if fn in ("validate_spec","run"):continue
  assert ast.dump(defs[fn],include_attributes=False)==ast.dump(bd[fn],include_attributes=False),fn
  assert segment(src,defs[fn])==segment(base,bd[fn]),fn;unchanged.append(fn)
 assert len(unchanged)==18
 changed_globals=[k for k in a if ast.dump(a[k],include_attributes=False)!=ast.dump(ba[k],include_attributes=False)]
 assert set(changed_globals)==allowchanged
 def literal(k):return ast.literal_eval(a[k])
 assert literal("REFERENCE")=="24aa7058009ff57c1d0363cb8846a91b1dff87ae"
 assert literal("ORIGIN")=="https://gitlab.alpinelinux.org" and literal("API_PREFIX")=="/api/v4/projects/alpine%2Faports/repository/files/"
 assert literal("PREFIX")==prefix+"/"+name and literal("MAX_REQUESTS")==n
 assert isinstance(a["OUTPUT"],ast.Call) and a["OUTPUT"].func.id=="Path" and ast.literal_eval(a["OUTPUT"].args[0])==p["outputRoot"]
 assert isinstance(a["ALLOWED_FILES"],ast.Call) and a["ALLOWED_FILES"].func.id=="frozenset"
 allowed=ast.literal_eval(a["ALLOWED_FILES"].args[0]);assert len(allowed)==n and len(set(allowed))==n
 oldrun=segment(base,bd["run"]);expectedrun=oldrun.replace("'musl'","'"+name+"'").replace("'Exact14-file completion required'","'Exact "+str(n)+"-file completion required'").replace("'ALL_14_EXACT_RECIPE_SUPPORT_CONTENTS_AUTHENTICATED'","'ALL_"+str(n)+"_EXACT_RECIPE_SUPPORT_CONTENTS_AUTHENTICATED'")
 assert expectedrun==segment(src,defs["run"])
 changes=delta(bd["validate_spec"],defs["validate_spec"])
 for x in changes:
  assert x["path"].endswith(".value") and isinstance(x["before"],(str,int)) and type(x["before"]) is type(x["after"])
  if isinstance(x["before"],int):assert (x["before"],x["after"]) in ((14,n),(15,n+1))
 spec=doc(rev,prefix+"/"+name+"/specification.json",p["specificationSHA256"]);assert spec["collector_sha256"]==p["collectorSHA256"] and spec["output_root"]==p["outputRoot"] and len(spec["inputs"])==n
 assert {k:v for k,v in spec["limits"].items() if k!="maximum_requests"}=={k:v for k,v in plan["limitsPerProfile"].items()}|{"minimum_host_free_bytes":134217728}
 assert spec["limits"]["maximum_requests"]==n
 rc=literal("REFERENCE");recipe=blob(rc,literal("RECIPE_PATH"),literal("RECIPE_SHA"));lex=doc(rc,literal("LEXICAL_PATH"),literal("LEXICAL_SHA"));auth=doc(rc,literal("AUTHENTICATION_PATH"),literal("AUTHENTICATION_SHA"))
 assert hashlib.sha1(b"blob "+str(len(recipe)).encode()+b"\0"+recipe).hexdigest()==literal("RECIPE_BLOB")
 assert auth["ref"]==auth["commit_id"]==literal("APORTS_COMMIT")==p["aportsRevision"]
 assert auth["file_path"]=="main/"+name+"/APKBUILD" and auth["file_name"]=="APKBUILD"
 assert auth["content_sha256"]==auth["decodedSHA256"]==literal("RECIPE_SHA")
 assert auth["blob_id"]==auth["computedGitBlob"]==literal("RECIPE_BLOB")
 assert auth["size"]==auth["decodedBytes"]==len(recipe)
 source=[x for x in lex["declarations"] if x["name"]=="source"];assert len(source)==1 and source[0]["simpleLexicalCaptureComplete"]
 raw=source[0]["rawAssignmentOrFirstLine"];assert raw in recipe.decode()
 lines=raw.splitlines();assert lines[-1].strip()=='"';names=[x.strip() for x in lines[1:-1] if x.strip()];assert tuple(names)==tuple(allowed)
 pairs=re.findall(r"(?m)^([0-9a-f]{128})  ([^\s]+)\s*$",recipe.decode());sums={f:h for h,f in pairs};assert len(pairs)==len(sums)==n+1
 checksum=[x for x in lex["declarations"] if x["name"]=="sha512sums"];assert len(checksum)==1 and checksum[0]["interpretation"]=="LITERAL_ONLY_NO_SHELL_EVALUATION"
 assert re.findall(r"(?m)^([0-9a-f]{128})  ([^\s]+)\s*$",checksum[0]["literalValueIfUnambiguous"])==pairs
 group=groups[name];assert group["aportsCommitDeclared"]==p["aportsRevision"] and group["exactRecipe"]["sha256"]==p["recipeSHA256"]==sha(recipe)
 actualinputs=[]
 for row,filename in zip(spec["inputs"],names):
  path="main/"+name+"/"+filename;url="https://gitlab.alpinelinux.org/api/v4/projects/alpine%2Faports/repository/files/"+urllib.parse.quote(path,safe="")+"?ref="+p["aportsRevision"]
  expected={"filename":filename,"path":path,"url":url,"expectedSHA512FromExactRecipe":sums[filename],"expectedBytes":None,"expectedSHA256":None,"status":"NOT_REQUESTED"};assert row==expected
  key=(name,filename,sums[filename]);assert key in allrows and key not in known and allrows[key]["custody"]==missing and key not in selected;selected.append(key)
  actualinputs.append({"origin":name,"filename":filename,"sha512":sums[filename],"url":url,"originalMissing":True,"notInPrior106":True})
 profile_results.append({"profile":name,"collectorSHA256":sha(src.encode()),"specificationSHA256":p["specificationSHA256"],"unchangedOriginalDefinitions":unchanged,"changedGlobals":changed_globals,"importsUnchanged":True,"runEqualsOriginalWithThreeExplicitLabelReplacements":True,"validateSpecLiteralChangesOnly":changes,"retainedRecipeSHA256":sha(recipe),"aportsRevision":p["aportsRevision"],"inputs":actualinputs,"limits":spec["limits"],"outputRoot":p["outputRoot"],"outerRoot":p["outerRoot"]})
assert len(selected)==8
tree_rows=subprocess.check_output(["git","-C",str(repo),"ls-tree","-r","-z",rev,"--",prefix],timeout=10).split(b"\0");source_rows=[]
for row in tree_rows:
 if not row:continue
 hdr,path=row.split(b"\t",1);mode,typ,oid=hdr.decode().split();assert mode=="100644" and typ=="blob";b=blob(rev,path.decode());b.decode()
 source_rows.append({"path":path.decode(),"bytes":len(b),"sha256":sha(b),"gitBlob":oid})
assert len(source_rows)==29 and sum(x["bytes"] for x in source_rows)==245818
report={"schema":1,"reviewer":"/root","reviewedUTC":datetime.datetime.now(datetime.timezone.utc).isoformat(),"status":"SOURCE_QUALIFIED_EIGHT_FIXED_LOCAL_INPUTS_PENDING_CONCRETE_OUTER_AND_ROOT_DISPATCH","sourceCommit":rev,"prefix":prefix,"sourceManifestSHA256":"e2997f4f743fa216faf2a67087c699e730a99a59bb235e24085a2ccece987d9c","originalController":original,"sourceFiles":source_rows,"profiles":profile_results,"priorCustodyChainCounts":counts,"selectedDistinctPreviouslyUnresolvedRows":8,"preparationNewCustody":0,"priorCustody":106,"hypotheticalCustodyAfterAllEight":114,"originalLedgerRows":266,"references":refs,"manualReview":"All three validate_spec bodies and fixed specs were read by root. Only literal package/ref/path/count/label substitutions occur; original fixed-host API authentication, bounds, redirects/proxy exclusions, finalization and one-shot control remain intact. The run body exactly equals the original with the three recorded-label replacements. No recipe shell/source or patch behavior is evaluated.","executionPrerequisites":["Concrete unchanged original outer identity maps bound to this review digest.","Root-only authorization and fresh capacity check before each serial operation.","Controller source remains frozen/clean; stop at first nonaccepting or unknown result."],"excludedArchives":plan["excludedUncollectedArchives"],"limitsPerProfile":plan["limitsPerProfile"],"serialEnvelopeBytes":268435456,"collectorImported":False,"collectorExecuted":False,"requests":0,"tests":0,"archivePayloadRead":False,"securityReproducer":False,"productionIntegration":False,"distributionAllowed":False,"G0Approved":False,"G1Approved":False}
def enc(x):return (json.dumps(x,sort_keys=True,indent=2)+"\n").encode()
out.mkdir();(out/"source-review.json").write_bytes(enc(report));(out/"review_source.py").write_bytes(Path(__file__).read_bytes())
mf={"schema":1,"files":[{"path":p.name,"bytes":p.stat().st_size,"sha256":sha(p.read_bytes())} for p in sorted(out.iterdir()) if p.is_file()]}
(out/"manifest.json").write_bytes(enc(mf))
print(json.dumps({"status":report["status"],"path":str(out),"sourceFiles":len(source_rows),"sourceBytes":sum(x["bytes"] for x in source_rows),"originalHelpersPerProfile":18,"priorCustody":106,"newInputsPrepared":8,"sourceReview":{"bytes":(out/"source-review.json").stat().st_size,"sha256":sha((out/"source-review.json").read_bytes())},"manifest":{"bytes":(out/"manifest.json").stat().st_size,"sha256":sha((out/"manifest.json").read_bytes())}}))
