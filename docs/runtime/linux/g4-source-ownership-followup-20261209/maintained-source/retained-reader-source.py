import pathlib,subprocess,hashlib,json,datetime,time,os,signal,difflib
repo=pathlib.Path("/Users/m1/builds/hanlin-linux-admission-ff770f81")
out=pathlib.Path("/Users/m1/builds/hanlin-linux-g4-host-reconciliation-ff770f81-82b6")
old="d691168fc02e2f658efde5b447ff6c8230d42bc0"
new="82b6bdcf6409d5d0fe02392e15fc3fe54c810959"
host="AI_HLY/Downstream/RuntimeCore/Node/Host"
expected_tree="68c3114d851d281ce67c57e16cb84a2c8d9f69fc"
ref="refs/hanlin-observations/g4-82b6-ff770f81"
capture=pathlib.Path("/Users/m1/builds/hanlin-linux-freshness-g4-followup-ff770f81/source-refs.stdout")
expected_capture="1be9cfb085bcf5f1b130e6a343f50579a77c81b816661cf41eefadd58ebc492a"
if out.exists(): raise SystemExit("Owned output already exists; no action")
out.mkdir();(out/"commands").mkdir();(out/"source-diffs").mkdir()
def re_hex(value,length):
 return len(value)==length and all(c in b"0123456789abcdef" for c in value)
def now():return datetime.datetime.now(datetime.timezone.utc).isoformat()
def digest(data):return hashlib.sha256(data).hexdigest()
def save(name,data):
 p=out/name;p.parent.mkdir(exist_ok=True,parents=True)
 with p.open("xb") as f:f.write(data)
 return {"path":name,"bytes":len(data),"sha256":digest(data)}
def jsave(name,data):return save(name,(json.dumps(data,ensure_ascii=False,indent=2,sort_keys=True)+"\n").encode())
deadline=time.monotonic()+240
commands=[]
def command(stem,args,timeout=15,input=None,maxbytes=1024*1024):
 remaining=deadline-time.monotonic()
 if remaining<=0:raise RuntimeError("Bounded source reconciliation deadline")
 started=now();clock=time.monotonic()
 env=dict(os.environ);env["GIT_TERMINAL_PROMPT"]="0";env["GIT_OPTIONAL_LOCKS"]="0"
 p=subprocess.Popen(["git",*args],cwd=repo,env=env,stdin=subprocess.PIPE if input is not None else subprocess.DEVNULL,stdout=subprocess.PIPE,stderr=subprocess.PIPE,start_new_session=True)
 timed=False
 try:stdout,stderr=p.communicate(input,timeout=min(timeout,remaining))
 except subprocess.TimeoutExpired:
  timed=True
  try:os.killpg(p.pid,signal.SIGKILL)
  except ProcessLookupError:pass
  stdout,stderr=p.communicate(timeout=5)
 rec={"argv":["git",*args],"cwd":str(repo),"startedUTC":started,"finishedUTC":now(),"durationSeconds":time.monotonic()-clock,"exit":p.returncode,"timedOut":timed,"timeoutSeconds":min(timeout,remaining),"stdout":save("commands/"+stem+".stdout",stdout),"stderr":save("commands/"+stem+".stderr",stderr)}
 if input is not None:rec["stdin"]=save("commands/"+stem+".stdin",input)
 jsave("commands/"+stem+".json",rec);commands.append(rec)
 if timed or len(stdout)+len(stderr)>maxbytes:raise RuntimeError("Source command timeout/size bound: "+stem)
 return rec,stdout,stderr
report={"schema":1,"reviewer":"/root/upstream_gate","startedUTC":now(),"scope":"One source-only exact-ref reconciliation; no runtime or acceptance transfer","oldQualifiedRevision":old,"newObservedRevision":new,"expectedHostTree":expected_tree,"ownedObservationRef":ref,"conditionalFetchCount":0,"testsExecuted":0,"jobQueries":0,"processDeviceProbes":0,"liveRefQueries":0,"sourceRestaging":False,"shippingChanges":False,"historicalTenPassesRemainHistorical":True}
try:
 b=capture.read_bytes()
 if digest(b)!=expected_capture:raise RuntimeError("Parent retained ref capture hash mismatch")
 if new.encode() not in b:raise RuntimeError("Observed exact new ref absent from parent capture")
 report["parentCapture"]={"path":str(capture),"bytes":len(b),"sha256":digest(b),"observedUTC":"2026-12-09T01:39:49Z","newLiveRefQuery":False}
 save("parent-source-refs.stdout",b)
 h,head_before,_=command("head-before",["rev-parse","HEAD"])
 if h["exit"]:raise RuntimeError("Repository HEAD read failed")
 r,ob,_=command("old-object",["cat-file","--batch-check"],input=(old+"\n").encode())
 if r["exit"] or ob.decode().split()[:2]!=[old,"commit"]:raise RuntimeError("Previously qualified exact commit unavailable")
 r,nb,_=command("new-object-before",["cat-file","--batch-check"],input=(new+"\n").encode())
 if r["exit"]:raise RuntimeError("Exact new object presence query failed")
 if nb==f"{new} missing\n".encode():
  r,rb,_=command("owned-ref-before",["show-ref","--verify","--quiet",ref])
  if r["exit"]!=1:raise RuntimeError("New owned observation ref not absent or query failed")
  r,_,_=command("one-exact-fetch",["fetch","--no-tags","--no-write-fetch-head","origin",new+":"+ref],timeout=120,maxbytes=2*1024*1024)
  report["conditionalFetchCount"]=1
  if r["exit"]:raise RuntimeError("Single exact fetch failed; no retry")
  r,nb,_=command("new-object-after",["cat-file","--batch-check"],input=(new+"\n").encode())
  if r["exit"]:raise RuntimeError("Exact object after fetch query failed")
 if nb.decode().split()[:2]!=[new,"commit"]:raise RuntimeError("New exact object is not authenticated Git commit object")
 trees={}
 for label,commit in [("old",old),("new",new)]:
  r,b,_=command(label+"-host-tree",["rev-parse",commit+":"+host])
  if r["exit"] or not re_hex(b.strip(),40):raise RuntimeError("Invalid exact Host tree identity")
  trees[label]=b.decode().strip()
 if trees["old"]!=expected_tree:raise RuntimeError("Prior Host identity differs from closed qualification")
 report["hostTrees"]=trees;report["entireHostTreeEqual"]=trees["old"]==trees["new"]
 r,b,_=command("incremental-paths",["diff","--name-status","--no-renames",old,new])
 if r["exit"]:raise RuntimeError("Exact incremental source diff failed")
 report["incrementalChanges"]=b.decode("utf-8").splitlines()
 r,b,_=command("host-incremental-paths",["diff","--name-status","--no-renames",old,new,"--",host])
 if r["exit"]:raise RuntimeError("Exact Host source diff failed")
 report["hostIncrementalChanges"]=b.decode("utf-8").splitlines()
 selected=[
 ("executed-worker-fixture",host+"/Tests/execution-jobs.test.mjs","6278094d448ab43c5f8bfdbd80dcc8f98ebd7d803892778878b54ae227bcc9fa"),
 ("executed-mcp-fixture",host+"/Tests/mcp-cancellation-ordering.test.mjs","a8c75fbe1a6464c692f413f93c178471baedd8abf0f45bc6716d583828aebac2"),
 ("executed-typescript-fixture",host+"/Tests/typescript-jobs.test.mjs","a96406171b1ec35e06be5abe6b9772b5eb9501b883b9295d48d068686228203c"),
 ("proposed-cli-fixture",host+"/Tests/cli-entry-resolution.test.mjs",None),
 ("ios-build-workflow",".github/workflows/build-ios26-unsigned-ipa.yml",None),
 ("runtime-update-workflow",".github/workflows/check-runtime-dependency-updates.yml",None)]
 report["selectedSources"]=[]
 for stem,path,expected in selected:
  entry={"role":stem,"path":path,"historicalExecutedFixture":stem.startswith("executed-"),"versions":{}}
  data={}
  for label,commit in [("old",old),("new",new)]:
   rr,meta,_=command(stem+"-"+label+"-tree",["ls-tree",commit,"--",path])
   if rr["exit"]:raise RuntimeError("Source tree entry read failed: "+path)
   if not meta:
    entry["versions"][label]={"revision":commit,"present":False};continue
   parts=meta.decode().rstrip("\n").split("\t")
   if len(parts)!=2 or parts[1]!=path:raise RuntimeError("Ambiguous exact source path: "+path)
   mode,kind,oid=parts[0].split()
   if mode!="100644" or kind!="blob":raise RuntimeError("Unexpected selected source mode/type: "+path)
   rr,b,_=command(stem+"-"+label,["cat-file","blob",oid],maxbytes=512*1024)
   if rr["exit"]:raise RuntimeError("Selected exact blob read failed: "+path)
   b.decode("utf-8")
   calculated=hashlib.sha1(("blob "+str(len(b))+"\0").encode()+b).hexdigest()
   if calculated!=oid:raise RuntimeError("Selected Git blob mismatch")
   if label=="old" and expected and digest(b)!=expected:raise RuntimeError("Historical selected fixture SHA mismatch")
   entry["versions"][label]={"revision":commit,"present":True,"gitMode":mode,"gitID":oid,"bytes":len(b),"sha256":digest(b)}
   data[label]=b
  entry["bothPresent"]="old" in data and "new" in data
  entry["byteEqual"]=entry["bothPresent"] and data["old"]==data["new"]
  if entry["bothPresent"] and not entry["byteEqual"]:
   d="".join(difflib.unified_diff(data["old"].decode().splitlines(keepends=True),data["new"].decode().splitlines(keepends=True),fromfile=old+":"+path,tofile=new+":"+path))
   entry["diff"]=save("source-diffs/"+stem+".patch",d.encode())
  if "workflow" in stem and "new" in data:
   entry["relevantLines"]=[{"line":i+1,"text":line} for i,line in enumerate(data["new"].decode().splitlines()) if any(t in line for t in ["24.5","node-version","setup-node","npm ci","typescript","typescript-jobs","execution-jobs","mcp-cancellation","cli-entry","node --test"])]
  report["selectedSources"].append(entry)
 r,head_after,_=command("head-after",["rev-parse","HEAD"])
 if r["exit"]:raise RuntimeError("Final root HEAD read failed")
 report["rootHEADObservations"]={"before":head_before.decode().strip(),"after":head_after.decode().strip(),"unchangedDuringThisObservation":head_before==head_after,"noCheckoutOrHEADWriteByReviewer":True}
 report["sourceQualification"]="LATEST_ENTIRE_HOST_TREE_IDENTICAL_NO_RESTAGING_NEEDED" if report["entireHostTreeEqual"] else "LATEST_HOST_TREE_CHANGED_REVIEW_REQUIRED_NO_RESTAGING"
 report["historicalAcceptanceScope"]="Ten original desktop Host tests were executed on the already frozen prior materialization. Source equality can qualify reuse at the new revision; it does not create a new runtime test or claim proposed CLI fixture execution."
 report["actualCLIExecution"]=False;report["declaredNode24_5Execution"]=False
 report["status"]="SOURCE_RECONCILIATION_CLOSED"
except BaseException as e:
 report["status"]="SOURCE_RECONCILIATION_BLOCKED";report["error"]=type(e).__name__+": "+str(e)
finally:
 report["finishedUTC"]=now();report["commandCount"]=len(commands);report["commands"]=[r["stdout"]["path"].removesuffix(".stdout")+".json" for r in commands]
 jsave("reconciliation.json",report)
 files=[]
 for p in sorted(out.rglob("*")):
  if p.is_file():files.append({"path":p.relative_to(out).as_posix(),"bytes":p.stat().st_size,"sha256":digest(p.read_bytes())})
 m={"schema":1,"files":files,"fileCount":len(files),"totalBytes":sum(x["bytes"] for x in files),"scope":"Exact immutable Git source reconciliation, original retained-ref metadata, and one conditional exact-object fetch only","runtimeOrTestAcceptance":False}
 jsave("manifest.json",m)
 print(json.dumps({"status":report["status"],"error":report.get("error"),"conditionalFetchCount":report["conditionalFetchCount"],"hostTrees":report.get("hostTrees"),"entireHostTreeEqual":report.get("entireHostTreeEqual"),"incrementalPaths":report.get("incrementalChanges"),"selected":[{"role":x["role"],"byteEqual":x["byteEqual"],"new":x["versions"].get("new"),"relevantLines":x.get("relevantLines")} for x in report.get("selectedSources",[])],"report":{"path":str(out/"reconciliation.json"),"bytes":(out/"reconciliation.json").stat().st_size,"sha256":digest((out/"reconciliation.json").read_bytes())},"manifest":{"path":str(out/"manifest.json"),"bytes":(out/"manifest.json").stat().st_size,"sha256":digest((out/"manifest.json").read_bytes())},"fileCount":len(files)+1,"payloadBytes":m["totalBytes"]},ensure_ascii=False))
