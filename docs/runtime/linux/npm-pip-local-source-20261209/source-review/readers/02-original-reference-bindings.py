import pathlib,json,subprocess,hashlib,datetime
R=pathlib.Path("/Users/m1/builds/hanlin-linux-npm-pip-local-source-review-ff770f81")
repo=pathlib.Path("/Users/m1/builds/hanlin-linux-ci-controls-ff770f81")
o=json.loads((R/"observations/00-frozen-source-intake.json").read_text());t=o["texts"]
batch=json.loads(t["batch-plan.json"]);cumulative=json.loads(t["cumulative-custody-binding.json"])
refs=[batch["collectorBaseline"],batch["originalOuterBaseline"],cumulative["originalLedger"]]
for name in ["npm","py3-pip"]:refs.extend(json.loads(t[name+"/reference-bindings.json"])["documents"])
refs.extend(v["reference"] for v in cumulative["savedAdditiveChainNewestFirst"])
unique={}
for ref in refs:
 key=(ref["gitCommit"],ref["path"])
 if key in unique and unique[key]!=ref:raise ValueError("Conflicting original reference identity")
 unique[key]=ref
(R/"references").mkdir()
records=[];values={}
for i,(key,ref) in enumerate(unique.items()):
 rev,path=key
 def git(args):
  p=subprocess.run(["git",*args],cwd=repo,stdin=subprocess.DEVNULL,stdout=subprocess.PIPE,stderr=subprocess.PIPE,timeout=20,check=True)
  if len(p.stdout)>1024*1024:raise ValueError("Reference size bound")
  return p.stdout
 oid=git(["rev-parse",rev+":"+path]).decode().strip()
 if oid!=ref["gitBlobID"]:raise ValueError("Original reference Git path mismatch")
 b=git(["cat-file","blob",oid]);s=b.decode("utf-8")
 if len(b)!=ref["bytes"] or hashlib.sha256(b).hexdigest()!=ref["sha256"]:raise ValueError("Original reference SHA/size mismatch")
 if hashlib.sha1(("blob "+str(len(b))+"\0").encode()+b).hexdigest()!=oid:raise ValueError("Original Git blob mismatch")
 cache="references/"+str(i).zfill(2)+"-"+pathlib.PurePosixPath(path).name+".txt"
 with (R/cache).open("xb") as f:f.write(b)
 records.append({**ref,"privateReviewCopy":cache})
 values[path]=json.loads(s) if path.endswith(".json") else s
ledger=values[cumulative["originalLedger"]["path"]]
def shape(x,depth=0):
 if isinstance(x,dict):
  return {k:(shape(v,depth+1) if depth<2 else ({"type":"list","length":len(v),"firstKeys":list(v[0]) if v and isinstance(v[0],dict) else None} if isinstance(v,list) else {"type":type(v).__name__})) for k,v in x.items()}
 if isinstance(x,list):return {"type":"list","length":len(x),"first":shape(x[0],depth+1) if x else None}
 return x
out={"scope":"Exact immutable Git text references; no HTTP/archive/collector execution","observedUTC":datetime.datetime.now(datetime.timezone.utc).isoformat(),"referenceCount":len(records),"records":records,"ledgerShape":shape(ledger),"recipeTexts":{},"recipeAuthentication":{},"requestRecords":{},"deltaShapes":[]}
for name in ["npm","py3-pip"]:
 docs=json.loads(t[name+"/reference-bindings.json"])["documents"]
 for ref in docs:
  path=ref["path"]
  if path.endswith("/APKBUILD"):out["recipeTexts"][name]=values[path]
  elif path.endswith("/authenticated-source.json"):out["recipeAuthentication"][name]=values[path]
  elif path.endswith("/request.json"):out["requestRecords"][name]=values[path]
for x in cumulative["savedAdditiveChainNewestFirst"]:
 v=values[x["reference"]["path"]]
 out["deltaShapes"].append({"path":x["reference"]["path"],"keys":list(v),"listFields":{k:{"length":len(z),"firstKeys":list(z[0]) if z and isinstance(z[0],dict) else None} for k,z in v.items() if isinstance(z,list)}})
with (R/"observations/02-original-reference-bindings.json").open("x") as f:json.dump(out,f,indent=2,sort_keys=True);f.write("\n")
print(json.dumps({k:v for k,v in out.items() if k!="records"},ensure_ascii=False))
