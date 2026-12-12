import os,pathlib,subprocess,json,hashlib,shutil,time,datetime,signal,stat,sys,resource
assert len(sys.argv)==2 and len(sys.argv[1].encode("utf-8"))<=65536
data=json.loads(sys.argv[1]);unbound={**data,"root":None,"sourceBundlePath":None}
assert hashlib.sha256(json.dumps(unbound,ensure_ascii=False,separators=(",",":")).encode()).hexdigest()=="9d3a69ef8fa0fd16de99b2b52e3d33bc0de9745cccb379e0d985c55a41d5eea5"
assert isinstance(data["root"],str) and isinstance(data["sourceBundlePath"],str)
root=pathlib.Path(data["root"]);limits=data["budget"]
started=time.monotonic();deadline=started+limits["workSeconds"];hard_deadline=started+limits["wholeSeconds"]
created=False;events=None;active={};objects={};last_budget=0.0;sampled_peak_rss=0;sampled_peak_allocated=0
receipt={"schemaVersion":1,"kind":"NATIVESCRIPT_ORIGINAL_LIVE_ACTIVITY_PAIRED_EXECUTION","sourceReceipt":data["sourceReceipt"],"fixedBase":data["fixedBase"],"root":str(root),"pid":os.getpid(),"pgid":os.getpgrp(),"startedAt":datetime.datetime.now(datetime.timezone.utc).isoformat(),"operations":[],"runs":[],"limits":limits,"status":"NOT_STARTED","originalNativeScriptProducerInvoked":False,"expoInstallOrCheckerInvoked":False,"nativeExecutionInvoked":False,"acceptanceBoundary":data["acceptanceBoundary"]}
def remaining(limit):
 value=min(limit,deadline-time.monotonic())
 if value<=0: raise TimeoutError("whole source/portable window expired")
 return value
def check(row,b):
 assert len(b)==row["bytes"] and hashlib.sha256(b).hexdigest()==row["sha256"]
def now():return datetime.datetime.now(datetime.timezone.utc).isoformat()
def canonical(name):
 assert isinstance(name,str) and name and "\\" not in name and "\0" not in name
 p=pathlib.PurePosixPath(name)
 assert not p.is_absolute() and ".." not in p.parts and str(p)==name
 return name
def memory():
 return {k:int(v.strip().split()[0])*1024 for k,v in (line.split(":",1) for line in pathlib.Path("/proc/meminfo").read_text().splitlines())}["MemAvailable"]
def identity(p):
 s=p.lstat()
 return {"device":s.st_dev,"inode":s.st_ino,"bytes":s.st_size,"mtimeNS":str(s.st_mtime_ns),"uid":s.st_uid,"mode":stat.S_IMODE(s.st_mode)}
def allocated():
 if not created:return 0
 total=root.lstat().st_blocks*512
 for parent,dirs,files in os.walk(root,followlinks=False):
  for name in dirs+files:
   try:total+=(pathlib.Path(parent)/name).lstat().st_blocks*512
   except FileNotFoundError:pass
 return total
def owned_rss():
 groups=set(active);total=0;page=os.sysconf("SC_PAGE_SIZE")
 for p in pathlib.Path("/proc").iterdir():
  if not p.name.isdigit():continue
  try:
   fields=(p/"stat").read_text().rsplit(")",1)[1].split()
   if int(p.name)==os.getpid() or int(fields[2]) in groups:
    assert p.stat().st_uid==os.getuid()
    total+=int(fields[21])*page
  except (FileNotFoundError,ProcessLookupError):pass
 return total
def budgets(force=False,entry=False):
 global last_budget,sampled_peak_rss,sampled_peak_allocated
 remaining(5);tick=time.monotonic()
 if not force and tick-last_budget<0.5:return
 free=shutil.disk_usage("/dev/shm").free;ram=memory();used=allocated();rss=owned_rss()
 sampled_peak_rss=max(sampled_peak_rss,rss);sampled_peak_allocated=max(sampled_peak_allocated,used);last_budget=time.monotonic()
 assert free>(limits["entryTmpfsFree"] if entry else limits["tmpfsFreeFloor"]+limits["receiptBytes"])
 assert ram>=(limits["entryAvailableRAM"] if entry else limits["availableRAMFloor"])
 assert used+limits["receiptBytes"]<=limits["ownedBytes"]
 assert rss<=limits["forecastNewRAM"]
 return {"tmpfsFreeBytes":free,"availableRAM":ram,"ownedAllocatedBytes":used,"sampledOwnedRSSBytes":rss}
def emit(value):
 line=json.dumps({"at":now(),**value},separators=(",",":"))+"\n"
 if events is not None:
  assert events.tell()+len(line.encode())<=limits["receiptBytes"]
  events.write(line);events.flush()
 print(line,end="",flush=True)
def work_alarm(_signal,_frame):raise TimeoutError("480-second route reached its 470-second work deadline")
def interrupted(signum,_frame):raise InterruptedError("controller received signal "+str(signum))
def hard_alarm(_signal,_frame):
 for pgid,owned in list(active.items()):
  if owned["pgid"]==owned["pid"]:
   try:os.killpg(pgid,signal.SIGKILL)
   except ProcessLookupError:pass
 os.write(2,b"NATIVESCRIPT_PAIR_HARD_DEADLINE: raw logs and child identity events retained\n")
 os._exit(124)
def group_exists(pgid):
 try:os.killpg(pgid,0);return True
 except ProcessLookupError:return False
def stop_group(proc,record,why):
 pgid=record["pgid"]
 assert pgid==record["pid"]==proc.pid
 for sig,seconds in ((signal.SIGTERM,limits["cleanupTermSeconds"]),(signal.SIGKILL,limits["cleanupKillSeconds"])):
  if not group_exists(pgid):break
  emit({"kind":"owned-group-signal","pid":proc.pid,"pgid":pgid,"signal":int(sig),"reason":why})
  try:os.killpg(pgid,sig)
  except ProcessLookupError:pass
  end=time.monotonic()+seconds
  while time.monotonic()<end:
   proc.poll()
   if not group_exists(pgid):break
   time.sleep(0.05)
 proc.poll();record["processGroupAbsent"]=not group_exists(pgid)
 if record["processGroupAbsent"]:active.pop(pgid,None)
 return record["processGroupAbsent"]
def file_bytes(p,row,retain=False,owner=True):
 remaining(5);assert p.is_absolute() and p.resolve(strict=True)==p
 before=identity(p);assert stat.S_ISREG(p.lstat().st_mode)
 if owner:assert before["uid"]==999
 assert before["bytes"]==row["bytes"]
 sha=hashlib.sha256();git=hashlib.sha1(b"blob "+str(before["bytes"]).encode()+b"\0");chunks=[]
 with p.open("rb") as f:
  while True:
   b=f.read(1024*1024)
   if not b:break
   sha.update(b);git.update(b)
   if retain:chunks.append(b)
   budgets()
 assert identity(p)==before and sha.hexdigest()==row["sha256"]
 if row.get("gitBlob"):assert git.hexdigest()==row["gitBlob"]
 return (b"".join(chunks) if retain else None),{**before,"path":str(p),"sha256":sha.hexdigest(),"gitBlob":git.hexdigest()}
def verify_external():
 p=pathlib.Path(data["sourceBundlePath"])
 assert p.is_absolute() and root not in p.parents and p.resolve(strict=True)==p
 parent=p.parent;ps=parent.lstat()
 assert parent.resolve(strict=True)==parent and ps.st_uid==999 and stat.S_IMODE(ps.st_mode)==0o700
 raw,meta=file_bytes(p,data["sourceBundle"],True)
 assert meta["mode"] in (0o600,0o644) and len(raw)<=1024*1024
 bundle=json.loads(raw)
 assert set(bundle)=={"schemaVersion","kind","fixedBase","sourceReceipt","objects"} and bundle["schemaVersion"]==1
 assert bundle["kind"]=="ORIGINAL_NATIVESCRIPT_LIVE_ACTIVITY_FULL_SOURCE_BUNDLE"
 assert bundle["fixedBase"]==data["fixedBase"] and bundle["sourceReceipt"]==data["sourceReceipt"]
 expected={r[role]["gitBlob"] for r in data["rows"] for role in ("baseline","candidate")}
 expected.update(inv[side]["gitBlob"] for inv in data["inverses"] for side in ("before","after"))
 assert len(bundle["objects"])==len(expected)==32 and len({r["gitBlob"] for r in bundle["objects"]})==32
 for row in bundle["objects"]:
  assert set(row)=={"gitBlob","bytes","sha256","content"} and row["gitBlob"] in expected
  b=row["content"].encode("utf-8");check(row,b)
  assert hashlib.sha1(b"blob "+str(len(b)).encode()+b"\0"+b).hexdigest()==row["gitBlob"]
  objects[row["gitBlob"]]=b
 assert set(objects)==expected
 return meta
def log_row(p):
 b=p.read_bytes()
 return {"path":str(p),"bytes":len(b),"sha256":hashlib.sha256(b).hexdigest(),"text":b[:65536].decode("utf-8",errors="replace"),"textIsComplete":len(b)<=65536}
def child_limits():
 inherited=resource.getrlimit(resource.RLIMIT_FSIZE)
 cap=min([limits["singleFileBytes"]]+[value for value in inherited if value!=resource.RLIM_INFINITY])
 resource.setrlimit(resource.RLIMIT_FSIZE,(cap,cap))
def invoke(label,argv,cwd,env,seconds):
 budgets(True);outpath=root/"logs"/(label+".stdout");errpath=root/"logs"/(label+".stderr")
 record={"label":label,"argv":argv,"cwd":str(cwd),"startedAt":now(),"pid":None,"pgid":None,"returncode":None,"timedOut":False,"processGroupAbsent":False}
 receipt["operations"].append(record);proc=None;failure=None;tick=time.monotonic()
 with outpath.open("xb") as out,errpath.open("xb") as err:
  try:
   proc=subprocess.Popen(argv,cwd=cwd,env=env,stdout=out,stderr=err,start_new_session=True,preexec_fn=child_limits)
   record["pid"]=proc.pid;record["pgid"]=os.getpgid(proc.pid)
   assert record["pgid"]==proc.pid
   active[proc.pid]={"pid":proc.pid,"pgid":record["pgid"],"process":proc,"record":record}
   emit({"kind":"child-started","label":label,"pid":proc.pid,"pgid":record["pgid"],"recordedBeforeWaitOrSignal":True,"argv":argv})
   end=time.monotonic()+remaining(seconds)
   while proc.poll() is None:
    if time.monotonic()>=end:
     record["timedOut"]=True;raise TimeoutError(label+" exceeded its explicit command bound")
    assert os.fstat(out.fileno()).st_size<=limits["logBytesPerStream"] and os.fstat(err.fileno()).st_size<=limits["logBytesPerStream"]
    budgets();time.sleep(0.1)
   assert os.fstat(out.fileno()).st_size<=limits["logBytesPerStream"] and os.fstat(err.fileno()).st_size<=limits["logBytesPerStream"]
   if group_exists(proc.pid):
    raise RuntimeError(label+" returned while its owned process group remained")
   record["processGroupAbsent"]=True;active.pop(proc.pid,None)
  except BaseException as e:
   failure=e;record["error"]=type(e).__name__+": "+str(e)
  finally:
   if proc is not None:
    if not record["processGroupAbsent"]:
     if record["pgid"]==proc.pid:stop_group(proc,record,"failed or interrupted command")
     else:
      proc.kill();proc.wait(timeout=2)
    record["returncode"]=proc.returncode
   out.flush();err.flush()
 record["durationSeconds"]=time.monotonic()-tick;record["finishedAt"]=now()
 record["stdout"]=log_row(outpath);record["stderr"]=log_row(errpath)
 emit({"kind":"child-finished","label":label,"pid":record["pid"],"pgid":record["pgid"],"returncode":record["returncode"],"processGroupAbsent":record["processGroupAbsent"]})
 if failure is not None:raise failure
 assert record["processGroupAbsent"]
 return record
def verify_tree(base,rows):
 expected={canonical(r["path"]):r for r in rows};assert len(expected)==len(rows)
 expected_dirs=set()
 for name in expected:
  expected_dirs.update(str(p) for p in pathlib.PurePosixPath(name).parents if str(p)!=".")
 seen=set();seen_dirs=set()
 for parent,dirs,files in os.walk(base,followlinks=False):
  remaining(5)
  for name in dirs:
   p=pathlib.Path(parent)/name;assert p.is_dir() and not p.is_symlink()
   seen_dirs.add(p.relative_to(base).as_posix())
  for name in files:
   p=pathlib.Path(parent)/name;relative=p.relative_to(base).as_posix()
   assert relative in expected and relative not in seen and not p.is_symlink()
   file_bytes(p,expected[relative]);seen.add(relative)
 assert seen==set(expected) and seen_dirs==expected_dirs
 return {"root":str(base),"files":len(seen),"bytes":sum(r["bytes"] for r in rows),"allSHA256Exact":True,"noExtraFilesOrDirectories":True}
def runtime_inputs(label,env):
 expected=data["node"];node=pathlib.Path(expected["path"])
 assert node.is_file() and str(node.resolve(strict=True))==expected["resolvedPath"]
 _,meta=file_bytes(node.resolve(strict=True),expected,owner=False)
 version=invoke(label+"-node-version",[expected["path"],"--version"],root,env,5)
 assert version["returncode"]==0 and version["stdout"]["text"].strip()==expected["version"] and not version["stderr"]["text"].strip()
 compiler=pathlib.Path(data["compilerRoot"])
 assert compiler.is_absolute() and compiler.is_dir() and compiler.resolve(strict=True)==compiler and compiler.lstat().st_uid==999
 rows=data["compilerRows"];assert len(rows)==130 and len({r["path"] for r in rows})==130 and sum(r["bytes"] for r in rows)==23624971
 checked=verify_tree(compiler,rows)
 return {"node":{**meta,"requestedPath":expected["path"],"version":expected["version"]},"compiler":{**checked,"versionExpected":"5.9.3","observedIdentityReceiptGit":data["compilerQualificationGit"],"prior128MiBQualificationPassed":False}}
def output_records(work):
 rows=[]
 for name in data["outputs"]:
  p=work/canonical(name);assert p.resolve(strict=True)==p and stat.S_ISREG(p.lstat().st_mode)
  before=identity(p);assert before["uid"]==999 and before["bytes"]<=limits["singleFileBytes"]
  b=p.read_bytes();assert identity(p)==before and len(b)==before["bytes"]
  rows.append({"path":name,"bytes":len(b),"sha256":hashlib.sha256(b).hexdigest(),"gitBlob":hashlib.sha1(b"blob "+str(len(b)).encode()+b"\0"+b).hexdigest(),"content":b.decode("utf-8")})
  budgets()
 assert len(rows)==10 and len({r["path"] for r in rows})==10
 return rows
def phase_inputs(work,role,generated=None):
 replacements={} if generated is None else {r["path"]:r for r in generated}
 if generated is not None:assert set(replacements)==set(data["outputs"])
 rows=[{"path":r["path"],**replacements.get(r["path"],r[role])} for r in data["rows"]]
 package=next(r for r in data["rows"] if r["path"]==data["unchangedGeneratedPackage"])
 file_bytes(work/package["path"],package[role])
 return verify_tree(work,rows)
def hard_budget_snapshot():
 return {"ownedAllocatedBytes":allocated(),"tmpfsFreeBytes":shutil.disk_usage("/dev/shm").free,"availableRAM":memory(),"sampledPeakOwnedRSSBytes":sampled_peak_rss,"sampledPeakOwnedAllocatedBytes":sampled_peak_allocated}
emit({"kind":"controller-started","pid":os.getpid(),"pgid":os.getpgrp(),"root":str(root),"sourceOnlyAuthorityNotImplied":True})
signal.signal(signal.SIGTERM,interrupted);signal.signal(signal.SIGINT,interrupted)
signal.signal(signal.SIGALRM,work_alarm);signal.setitimer(signal.ITIMER_REAL,max(0.001,deadline-time.monotonic()))
try:
 if not __debug__:raise RuntimeError("Python assertions must be enabled")
 assert os.getuid()==999 and sys.version_info[:3]==(3,12,3) and sys.platform=="linux"
 shm=pathlib.Path("/dev/shm");s=shm.lstat()
 assert shm.resolve(strict=True)==shm and stat.S_ISDIR(s.st_mode) and s.st_uid==0 and stat.S_IMODE(s.st_mode)==0o1777
 assert any(line.split(" - ",1)[1].split()[0]=="tmpfs" and line.split()[4]=="/dev/shm" for line in pathlib.Path("/proc/self/mountinfo").read_text().splitlines() if " - " in line)
 assert root.parent==shm and root.name==data["rootBasename"] and not root.exists() and not root.is_symlink()
 assert len(data["rows"])==29 and len({r["path"] for r in data["rows"]})==29
 assert len(data["outputs"])==10 and set(data["outputs"])<={r["path"] for r in data["rows"]}
 receipt["entryResources"]=budgets(True,True)
 inherited_fsize=resource.getrlimit(resource.RLIMIT_FSIZE)
 receipt["inheritedFileSizeLimit"]=list(inherited_fsize);receipt["effectiveChildFileSizeCeiling"]=min([limits["singleFileBytes"]]+[value for value in inherited_fsize if value!=resource.RLIM_INFINITY])
 bundle_before=verify_external();receipt["externalBundleBefore"]=bundle_before
 checked=[]
 for inv in data["inverses"]:
  before=objects[inv["before"]["gitBlob"]];check(inv["before"],before);text=before.decode()
  for e in sorted(inv["edits"],key=lambda x:x["beforeOffset"],reverse=True):
   o=e["beforeOffset"];assert text[o:o+len(e["beforeText"])]==e["beforeText"]
   text=text[:o]+e["afterText"]+text[o+len(e["beforeText"]):]
  after=text.encode();check(inv["after"],after)
  assert hashlib.sha1(b"blob "+str(len(after)).encode()+b"\0"+after).hexdigest()==inv["after"]["gitBlob"]
  assert objects[inv["after"]["gitBlob"]]==after
  for e in sorted(inv["edits"],key=lambda x:x["afterOffset"],reverse=True):
   o=e["afterOffset"];assert text[o:o+len(e["afterText"])]==e["afterText"]
   text=text[:o]+e["beforeText"]+text[o+len(e["afterText"]):]
  assert text.encode()==before
  checked.append({"path":inv["path"],"groups":len(inv["edits"]),"wholeForwardExact":True,"wholeReverseExact":True})
 receipt["rootWholeInverseChecks"]=checked
 receipt["preCreationResources"]=budgets(True,True)
 os.umask(0o077);root.mkdir(mode=0o700,exist_ok=False);created=True
 (root/"logs").mkdir(mode=0o700);(root/"tmp").mkdir(mode=0o700)
 events=(root/"EVENTS.jsonl").open("x",encoding="utf-8")
 emit({"kind":"namespace-created","pid":os.getpid(),"pgid":os.getpgrp(),"root":str(root),"mode":"0700"})
 env={"PATH":"/usr/local/bin:/usr/bin:/bin","LANG":"C","LC_ALL":"C","PYTHONDONTWRITEBYTECODE":"1","TMPDIR":str(root/"tmp")}
 for role in ("baseline","candidate"):
  work=root/role;work.mkdir(mode=0o700)
  for row in data["rows"]:
   name=canonical(row["path"]);source=row[role];b=objects[source["gitBlob"]];check(source,b)
   p=work/name;p.parent.mkdir(parents=True,exist_ok=True)
   with p.open("xb") as f:f.write(b)
   p.chmod(0o644)
  (root/"tmp"/role).mkdir(mode=0o700)
  phase_inputs(work,role)
 compiler=str(pathlib.Path(data["compilerRoot"])/canonical(data["compilerRelative"]))
 generated=None
 for label,role,mode in (("baseline-write","baseline","--write"),("candidate-write","candidate","--write"),("candidate-check","candidate","--check")):
  work=root/role;phase_env={**env,"TMPDIR":str(root/"tmp"/role)}
  before_files=phase_inputs(work,role,generated if label=="candidate-check" else None)
  before=runtime_inputs(label+"-before",phase_env)
  argv=[data["node"]["path"],data["generator"],mode,"--typescript-module",compiler]
  run=invoke(label,argv,work,phase_env,limits["generatorSeconds"]);run["role"]=role;run["runtimeInputsBefore"]=before;run["sourceMembershipBefore"]=before_files
  receipt["runs"].append(run)
  if label=="candidate-write":
   generated=output_records(work);receipt["candidateGeneratedOutputs"]=generated
   run["sourceMembershipAfter"]=phase_inputs(work,role,generated)
  else:run["sourceMembershipAfter"]=phase_inputs(work,role,generated if label=="candidate-check" else None)
  run["runtimeInputsAfter"]=runtime_inputs(label+"-after",phase_env)
  run["tmpRemaining"]=sorted(p.name for p in (root/"tmp"/role).iterdir());assert not run["tmpRemaining"]
  assert run["stdout"]["textIsComplete"] and run["stderr"]["textIsComplete"]
  if label=="baseline-write":
   assert run["returncode"]==1 and data["expectedBaselineMessage"] in run["stderr"]["text"]
   assert data["expectedWriteMessage"] not in run["stdout"]["text"]
   run["intendedOriginalSourceValidGateObserved"]=True
  else:
   message=data["expectedWriteMessage"] if label=="candidate-write" else data["expectedCheckMessage"]
   assert run["returncode"]==0 and message in run["stdout"]["text"]
   run["originalPASSBannerObserved"]=True
 receipt["baselineFinalMembership"]=phase_inputs(root/"baseline","baseline")
 receipt["candidateFinalMembership"]=phase_inputs(root/"candidate","candidate",generated)
 receipt["readOnlyBundleUnchanged"]=verify_external()==bundle_before;assert receipt["readOnlyBundleUnchanged"]
 assert all(not any((root/"tmp"/role).iterdir()) for role in ("baseline","candidate")) and not active
 receipt["finalResources"]=budgets(True)
 assert len(receipt["runs"])==3 and [r["returncode"] for r in receipt["runs"]]==[1,0,0]
 receipt["status"]="THREE_ORIGINAL_COMMANDS_COMPLETED_RAW_AND_GENERATED_REVIEW_REQUIRED"
except BaseException as e:
 receipt["status"]="FAILED_OR_BLOCKED";receipt["error"]=type(e).__name__+": "+str(e)
finally:
 signal.signal(signal.SIGALRM,hard_alarm);signal.setitimer(signal.ITIMER_REAL,max(0.001,hard_deadline-time.monotonic()))
 for pgid,owned in list(active.items()):
  try:stop_group(owned["process"],owned["record"],"controller finalization")
  except BaseException as e:receipt.setdefault("cleanupErrors",[]).append(type(e).__name__+": "+str(e))
 if active:receipt["status"]="FAILED_OR_BLOCKED";receipt["ownedGroupsStillObserved"]=sorted(active)
 receipt["originalNativeScriptProducerInvoked"]=any(r["label"] in ("baseline-write","candidate-write","candidate-check") and isinstance(r["pid"],int) for r in receipt["operations"])
 receipt["finishedAt"]=now();receipt["durationSeconds"]=time.monotonic()-started;receipt["rootCreated"]=created
 if created:
  try:
   snapshot=hard_budget_snapshot();receipt["retainedResources"]=snapshot
   assert snapshot["ownedAllocatedBytes"]+limits["receiptBytes"]<=limits["ownedBytes"] and snapshot["tmpfsFreeBytes"]>limits["tmpfsFreeFloor"]+limits["receiptBytes"] and snapshot["availableRAM"]>=limits["availableRAMFloor"]
  except BaseException as e:receipt["status"]="FAILED_OR_BLOCKED";receipt["finalResourceError"]=type(e).__name__+": "+str(e)
  if events is not None:events.flush();events.close()
  raw=(json.dumps(receipt,indent=2)+"\n").encode()
  if len(raw)>limits["receiptBytes"]:
   receipt={"status":"FAILED_OR_BLOCKED","error":"Receipt exceeded 1 MiB; raw logs and child events retained","root":str(root),"pid":os.getpid(),"pgid":os.getpgrp(),"operations":[{k:r.get(k) for k in ("label","pid","pgid","returncode","processGroupAbsent")} for r in receipt["operations"]]}
   raw=(json.dumps(receipt,indent=2)+"\n").encode()
  with (root/"RESULT.json").open("xb") as f:f.write(raw)
  post=hard_budget_snapshot();post_ok=post["ownedAllocatedBytes"]<=limits["ownedBytes"] and post["tmpfsFreeBytes"]>limits["tmpfsFreeFloor"] and post["availableRAM"]>=limits["availableRAMFloor"]
  print(json.dumps({"receipt":receipt,"receiptFile":str(root/"RESULT.json"),"receiptBytes":len(raw),"receiptSHA256":hashlib.sha256(raw).hexdigest(),"actualResourcesAfterReceipt":post,"postReceiptResourceChecksPassed":post_ok}),flush=True)
  if not post_ok:receipt["status"]="FAILED_OR_BLOCKED"
 else:print(json.dumps({"receipt":receipt,"receiptFile":None}),flush=True)
 signal.setitimer(signal.ITIMER_REAL,0)
raise SystemExit(0 if receipt["status"]=="THREE_ORIGINAL_COMMANDS_COMPLETED_RAW_AND_GENERATED_REVIEW_REQUIRED" else 1)
