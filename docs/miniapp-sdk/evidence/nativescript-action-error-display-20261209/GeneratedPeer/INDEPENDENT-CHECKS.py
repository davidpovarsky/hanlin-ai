import os,pathlib,json,hashlib,subprocess,stat,collections,datetime
w=pathlib.Path("/mnt/development/projects/worktrees/hanlin-shortcuts-sdk-ingress-3be487f3");base="1f05e66d2d8a3cc2d4e8499eac516070a8dd3227";e=pathlib.Path("/mnt/development/projects/evidence/hanlin-fullhost-response-native-3be487f3/nativescript-action-error-display-root-integration01");env=dict(os.environ,GIT_OPTIONAL_LOCKS="0")
def git(args):return subprocess.run(["git","-C",str(w)]+args,env=env,stdout=subprocess.PIPE,stderr=subprocess.PIPE,timeout=15,check=True).stdout
def old(rel):return json.loads(git(["show",base+":"+rel]))
s=json.loads((w/"docs/miniapp-sdk/source-inventory.json").read_bytes());bs=old("docs/miniapp-sdk/source-inventory.json");r=json.loads((w/"docs/miniapp-sdk/extension-reachability.json").read_bytes());br=old("docs/miniapp-sdk/extension-reachability.json")
assert len(s["sources"])==len(bs["sources"])==len(r["sdkSources"])==104
assert [x["path"]for x in s["sources"]]==[x["path"]for x in bs["sources"]]
assert s["sources"]==r["sdkSources"]
physical=[]
for row in s["sources"]:
 p=w/row["path"];st=p.lstat();assert stat.S_ISREG(st.st_mode) and not p.is_symlink();b=p.read_bytes();h=hashlib.sha256(b).hexdigest();assert h==row["sha256"],row["path"]
 physical.append({"path":row["path"],"bytes":len(b),"sha256":h,"mode":oct(stat.S_IMODE(st.st_mode)),"nlink":st.st_nlink})
exports=[]
def scan(a,b,p="$"):
 if isinstance(a,dict):
  for k,v in a.items():
   if k=="publicExports":assert v==b[k];exports.append({"jsonPath":p+"."+k,"type":type(v).__name__,"count":len(v),"valueSHA256":hashlib.sha256(json.dumps(v,sort_keys=True,separators=(",",":"),ensure_ascii=False).encode()).hexdigest()})
   elif isinstance(v,(dict,list)):scan(v,b[k],p+"."+k)
 elif isinstance(a,list):
  for i,v in enumerate(a):
   if isinstance(v,(dict,list)):scan(v,b[i],p+"["+str(i)+"]")
scan(s,bs)
assert s["nativeScript"]==bs["nativeScript"] and s["expo"]==bs["expo"]
assert len(r["matrix"])==100 and r["matrix"]==br["matrix"]
assert len({(x["surface"],x["engine"],x["runtime"])for x in r["matrix"]})==100
status=collections.Counter(x["status"]for x in r["matrix"]);assert r["acceptance"]==br["acceptance"] and r["acceptance"]["executedSurfaceE2EPasses"]==0 and r["acceptance"]["signedPhysicalAcceptance"]=="NOT_RUN"
ref=[]
for key in ["nativeFacade","projectTargets"]:
 x=r["sourceRefs"][key];p=w/x["file"];b=p.read_bytes();h=hashlib.sha256(b).hexdigest();assert h==x["sha256"] and x["anchor"]in b.decode().splitlines()[x["line"]-1]
 ob=git(["show",base+":"+x["file"]]);ref.append({"key":key,"file":x["file"],"sha256":h,"baseSHA256":hashlib.sha256(ob).hexdigest(),"baseEqual":ob==b,"anchorAtExactLine":True,"line":x["line"]})
authors=[]
for rel in ["Scripts/Audit/audit-miniapp-sdk.mjs","Scripts/Audit/audit_miniapp_reachability.py"]:
 b=(w/rel).read_bytes();ob=git(["show",base+":"+rel]);assert b==ob;authors.append({"path":rel,"bytes":len(b),"sha256":hashlib.sha256(b).hexdigest(),"baseEqual":True})
pre=json.loads((e/"ROOT-PREAPPLY.json").read_bytes());applied=json.loads((e/"ROOT-APPLIED.json").read_bytes());foreign=[]
for path,row in pre["foreignUnstaged"].items():
 p=w/path
 if row.get("exists")is False:assert not p.exists() and not p.is_symlink();foreign.append({"path":path,"exists":False,"unchanged":True})
 else:
  st=p.lstat();h=hashlib.sha256(p.read_bytes()).hexdigest();actual={"sha256":h,"mode":stat.S_IMODE(st.st_mode),"uid":st.st_uid,"inode":st.st_ino,"mtimeNs":st.st_mtime_ns,"size":st.st_size,"nlink":st.st_nlink};assert all(actual[k]==row[k]for k in actual);foreign.append({"path":path,"unchanged":True,**actual})
expected=sorted(applied["productPaths"]+["docs/miniapp-sdk/source-inventory.json","docs/miniapp-sdk/extension-reachability.json","docs/miniapp-sdk/extension-reachability.md"])
changes=[p for p in git(["diff","--name-only","-z"]).decode().split("\0")if p];own=sorted(set(changes)-set(pre["foreignUnstaged"]));assert own==expected and len(own)==14;assert not git(["diff","--cached","--name-only"])
output=[]
for rel in expected:
 p=w/rel;b=p.read_bytes();st=p.lstat();output.append({"path":rel,"bytes":len(b),"sha256":hashlib.sha256(b).hexdigest(),"mode":oct(stat.S_IMODE(st.st_mode)),"nlink":st.st_nlink})
for row in pre["sourceInverseChecks"]:assert next(x["sha256"]for x in output if x["path"]==row["path"])==row["candidateSHA256"]
assert git(["rev-parse","HEAD"]).decode().strip()==base
print(json.dumps({"status":"STATIC_SOURCE_AND_DOCUMENT_RECONCILIATION_EXACT","observedUTC":datetime.datetime.now(datetime.timezone.utc).isoformat(),"base":base,"physical104":physical,"publicExports":exports,"matrix":{"count":len(r["matrix"]),"unique":100,"statusCounts":dict(status),"unchanged":True,"acceptance":r["acceptance"]},"sourceRefs":ref,"unchangedAuditProducers":authors,"foreign13":foreign,"prospective14":output,"indexEmpty":True,"testOrGeneratorExecution":False,"MacCalls":0}))