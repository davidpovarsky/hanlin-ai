import datetime,hashlib,json,os,pathlib,platform,re,resource,signal,stat,subprocess,sys,time,traceback
root=pathlib.Path(P["root"]);W=root/"Hanlin";S=root/"SDK";E=root/"Evidence"
sha=lambda b:hashlib.sha256(b).hexdigest()
def now():return datetime.datetime.now(datetime.timezone.utc).isoformat()
def allocated():return sum(p.lstat().st_blocks*512 for p in root.rglob("*"))+root.lstat().st_blocks*512
def save(path,value):
 with path.open("x",encoding="utf8") as f:f.write(json.dumps(value,ensure_ascii=False,indent=2)+"\n")
 if allocated()>16*1024*1024:raise RuntimeError("16MiB namespace cap")
def snapshot(group):
 out=[]
 for f in P["manifest"]["files"]:
  if f["group"]!=group:continue
  q=root/group/f["path"];st=q.lstat()
  assert not q.is_symlink() and stat.S_ISREG(st.st_mode) and st.st_nlink==1
  data=q.read_bytes()
  out.append({"path":f["path"],"bytes":len(data),"sha256":sha(data),"gitBlob":hashlib.sha1(b"blob "+str(len(data)).encode()+b"\0"+data).hexdigest(),"physicalMode":stat.S_IMODE(st.st_mode),"physicalNlink":st.st_nlink,"physicalUID":st.st_uid})
 return out
def resources():
 vm=subprocess.run(["/usr/bin/vm_stat"],capture_output=True,text=True,check=True,timeout=2)
 q=subprocess.run(["/usr/sbin/sysctl","-n","kern.memorystatus_vm_pressure_level"],capture_output=True,text=True,check=True,timeout=2)
 page=int(re.search(r"page size of (\d+) bytes",vm.stdout).group(1))
 rows={k.strip():int(v) for k,v in re.findall(r"^([^:\n]+):\s+(\d+)\.",vm.stdout,re.M)}
 avail=sum(rows.get(k,0) for k in ("Pages free","Pages inactive","Pages speculative"))*page
 fs=os.statvfs("/Users/m1/builds");free=fs.f_bavail*fs.f_frsize
 return {"time":now(),"pressure":int(q.stdout.strip()),"availablePageBytes":avail,"freeDiskBytes":free,"vmStatRaw":vm.stdout}
assert platform.system()=="Darwin" and sys.version_info[:2]==(3,12) and os.getuid()==501
assert platform.node()=="b9c3396a-d75c-4700-870e-9cb7387c97ae"
assert root.parent.resolve(strict=True)==root.parent and not root.exists() and not root.is_symlink()
pre=resources()
print(json.dumps({"precheck":pre,"notice":P["notice"],"controllerPID":os.getpid(),"controllerPGID":os.getpgrp()}),flush=True)
assert pre["pressure"]==1 and pre["availablePageBytes"]>=1610612736 and pre["freeDiskBytes"]>=553648128,"Small Python integration NOT_ADMITTED"
root.mkdir(mode=0o700);W.mkdir();S.mkdir();E.mkdir()
for p in (E/"Tmp",E/"installer01",E/"generation01",E/"tests01"):p.mkdir()
body_map={f["gitBlob"]:f for f in P["bundle"]["files"]}
for f in P["manifest"]["files"]:
 rel=pathlib.PurePosixPath(f["path"]);assert not rel.is_absolute() and ".." not in rel.parts
 data=body_map[f["gitBlob"]]["content"].encode("utf8")
 assert len(data)==f["bytes"] and sha(data)==f["sha256"]
 assert hashlib.sha1(b"blob "+str(len(data)).encode()+b"\0"+data).hexdigest()==f["gitBlob"]
 q=root/f["group"]/f["path"];q.parent.mkdir(parents=True,exist_ok=True)
 with q.open("xb") as fp:fp.write(data)
 q.chmod(0o644)
save(E/"PRECHECK.json",pre);save(E/"SOURCE-MANIFEST.json",P["manifest"])
with (E/"CONTROLLER.py").open("x") as fp:fp.write(P["controllerRaw"])
with (E/"generation01/APPLY-ORIGINAL-PIN.py").open("x") as fp:fp.write(P["apply"])
before=snapshot("Hanlin");sdk_before=snapshot("SDK")
save(E/"BEFORE.json",{"Hanlin":before,"SDK":sdk_before})
for group,observed in (("Hanlin",before),("SDK",sdk_before)):
 original={f["path"]:f for f in P["manifest"]["files"] if f["group"]==group}
 for row in observed:
  for key in ("bytes","sha256","gitBlob"):assert row[key]==original[row["path"]][key]
env=os.environ.copy();env["PYTHONDONTWRITEBYTECODE"]="1";env["TMPDIR"]=str(E/"Tmp");env["PYTHONNOUSERSITE"]="1"
python="/opt/homebrew/opt/python@3.12/libexec/bin/python3"
commands=[("installer01",[python,"-B",str(S/"HostIntegration/install.py"),str(W/"HanlinMiniAppsApp/ShortcutsSDK"),"--modules","bridge","pickers","data","devices","spotlight","diagnostics"],20),("generation01",[python,"-B",str(E/"generation01/APPLY-ORIGINAL-PIN.py")],60),("tests01",[python,"-B","Scripts/SDK/tests/test_shortcuts_sdk_host.py","-v"],60)]
save(E/"COMMANDS.json",{"commands":[{"phase":a,"argv":b,"timeoutSeconds":c} for a,b,c in commands],"cwd":str(W),"TMPDIR":env["TMPDIR"],"python":sys.version,"notice":P["notice"],"sourceManifestGit":"a70f011838457469693247f49e144844b8d1cb2f","sourceBundleGit":"c81028577e4fa403d97c3022fcc99d3a8311ff8d","applyGit":"d5a88c07a206afe9904a754bc6e7cbd69842d88a"})
records=[];active=None;result={"status":"RUNNING","start":now(),"controllerPID":os.getpid(),"controllerPGID":os.getpgrp(),"steps":records,"nativeAcceptance":"NOT_RUN","notice":P["notice"]}
def expire(signum,frame):raise TimeoutError("165s whole ordinary integration deadline")
signal.signal(signal.SIGALRM,expire);signal.setitimer(signal.ITIMER_REAL,165)
def invoke(phase,argv,timeout):
 global active
 sample=resources();save(E/phase/"PRE-RUN.json",sample)
 assert sample["pressure"]==1 and sample["availablePageBytes"]>=1610612736 and sample["freeDiskBytes"]>=553648128,"Small Python phase NOT_ADMITTED"
 t=time.monotonic();active=subprocess.Popen(argv,cwd=W,env=env,stdin=subprocess.DEVNULL,stdout=subprocess.PIPE,stderr=subprocess.PIPE,start_new_session=True)
 save(E/phase/"PIDS.json",{"controllerPID":os.getpid(),"controllerPGID":os.getpgrp(),"pid":active.pid,"pgid":active.pid,"time":now()})
 timed=False;actions=[]
 try:out,err=active.communicate(timeout=timeout)
 except subprocess.TimeoutExpired:
  timed=True;os.killpg(active.pid,signal.SIGTERM);actions.append("TERM own child group")
  try:out,err=active.communicate(timeout=5)
  except subprocess.TimeoutExpired:
   os.killpg(active.pid,signal.SIGKILL);actions.append("KILL own child group");out,err=active.communicate(timeout=2)
 rec={"phase":phase,"argv":argv,"pid":active.pid,"pgid":active.pid,"returncode":active.returncode,"timedOut":timed,"terminationActions":actions,"seconds":time.monotonic()-t,"stdoutSHA256":sha(out),"stderrSHA256":sha(err),"stdoutBytes":len(out),"stderrBytes":len(err),"reaped":active.poll() is not None}
 for name,data in (("stdout.log",out),("stderr.log",err)):
  with (E/phase/name).open("xb") as fp:fp.write(data)
 save(E/phase/"RESULT.json",rec);records.append(rec);active=None
 assert rec["returncode"]==0 and not timed,phase+" did not succeed"
 return out,err
try:
 invoke(*commands[0])
 installed=snapshot("Hanlin")
 generated=W/"HanlinMiniAppsApp/ShortcutsSDK"
 mapping={"Devices.swift":"Devices.swift.template","Pickers.swift":"Pickers.swift.template","Diagnostics.swift":"Diagnostics.swift.template","HostBindings.swift":"HostBindings.swift.template","NativeData.swift":"NativeData.swift.template","Spotlight.swift":"Spotlight.swift.template"}
 for target,template in mapping.items():assert (generated/target).read_bytes()==(S/"HostIntegration"/template).read_bytes()
 install_changed=sorted(a["path"] for a,z in zip(before,installed,strict=True) if a["sha256"]!=z["sha256"])
 assert install_changed==["HanlinMiniAppsApp/ShortcutsSDK/Devices.swift","HanlinMiniAppsApp/ShortcutsSDK/Pickers.swift"],install_changed
 save(E/"installer01/OUTPUT-CHECKS.json",{"changedPaths":install_changed,"sixBindingsMatchOriginalTemplates":True,"physicalBindingWrites":6})
 save(E/"BASELINE.json",{"schema":"Original wiring baseline after original installer","rows":installed,"baseCommit":"a8248fa73d38faabc5b5d02cd4ba569c20823a2d","sdkCommit":"580beb56669020ad9771ee669d3dd78df8c791a9","nativeAcceptance":"NOT_RUN"})
 invoke(*commands[1])
 generation=json.loads((E/"generation01/RECEIPT.json").read_text());assert generation["status"]=="PASS"
 out,err=invoke(*commands[2])
 stderr=err.decode("utf8")
 seen=re.findall(r"^(test_\w+) \([^\n]+\) \.\.\. ok$",stderr,re.M)
 assert sorted(seen)==sorted(P["expectedMethods"]) and len(seen)==8
 assert re.search(r"^Ran 8 tests in [0-9.]+s$",stderr,re.M) and re.search(r"^OK$",stderr,re.M)
 after=snapshot("Hanlin");sdk_after=snapshot("SDK")
 changed=sorted(a["path"] for a,z in zip(before,after,strict=True) if a["sha256"]!=z["sha256"])
 expected=["AI_HLY.xcodeproj/project.pbxproj","HanlinMiniAppsApp/ShortcutsSDK/Devices.swift","HanlinMiniAppsApp/ShortcutsSDK/Pickers.swift","Scripts/SDK/miniapps_shortcuts.json"]
 assert changed==expected,(changed,expected)
 assert sdk_before==sdk_after
 for a,z in zip(before,after,strict=True):
  if a["path"] not in expected:assert a==z,a["path"]
  else:assert a["physicalMode"]==z["physicalMode"] and a["physicalNlink"]==z["physicalNlink"] and a["physicalUID"]==z["physicalUID"]
 locks=[z for z in after if z["path"].endswith("Package.resolved")];assert len(locks)==10
 assert json.loads((W/"Scripts/SDK/miniapps_shortcuts.json").read_text())["revision"]=="580beb56669020ad9771ee669d3dd78df8c791a9"
 save(E/"AFTER.json",{"Hanlin":after,"SDK":sdk_after})
 result.update(status="PASS",changedPaths=changed,changedOutputs=[z for z in after if z["path"] in changed],originalTestMethods=seen,originalTestCount=8,allTenLocksUnchanged=True,allOtherHanlinInputsUnchanged=True,allSevenSDKInputsUnchanged=True,sixBindingsMatchOriginalTemplates=True,generationReceipt=generation)
except BaseException as exc:
 result.update(status="FAIL",error={"type":type(exc).__name__,"message":str(exc),"traceback":traceback.format_exc()})
finally:
 signal.setitimer(signal.ITIMER_REAL,0)
 if active is not None and active.poll() is None:
  try:
   os.killpg(active.pid,signal.SIGTERM)
   try:active.communicate(timeout=5)
   except subprocess.TimeoutExpired:
    os.killpg(active.pid,signal.SIGKILL);active.communicate(timeout=2)
  except Exception as exc:result["cleanupError"]=str(exc)
 result.update(finished=now(),allocatedBytes=allocated(),darwinControllerMaxRSSBytes=resource.getrusage(resource.RUSAGE_SELF).ru_maxrss,darwinChildMaxRSSBytes=resource.getrusage(resource.RUSAGE_CHILDREN).ru_maxrss)
 save(E/"RESULT.json",result)
 print(json.dumps({"result":result,"stdout":(E/"tests01/stdout.log").read_text() if (E/"tests01/stdout.log").exists() else None,"stderr":(E/"tests01/stderr.log").read_text() if (E/"tests01/stderr.log").exists() else None},ensure_ascii=False),flush=True)
raise SystemExit(0 if result["status"]=="PASS" else 1)
