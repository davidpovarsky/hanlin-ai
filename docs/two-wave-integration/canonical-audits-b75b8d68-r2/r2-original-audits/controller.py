import pathlib,subprocess,os,json,time,datetime,traceback,hashlib
W=pathlib.Path("/mnt/development/projects/worktrees/hanlin-ci-1aef1ec1-20261128")
OUT=pathlib.Path("/mnt/development/projects/evidence/hanlin-two-wave-native-20261126/handoff/canonical-audits-b75b8d68-r2")
SOURCE="b75b8d68a7d218c1ebb1117f64a0c474abc1d161"
env=dict(os.environ,GIT_NO_LAZY_FETCH="1",GIT_TERMINAL_PROMPT="0")
env["PATH"]="/mnt/development/projects/toolchains/node-v24.5.0-linux-arm64/bin:/usr/bin:/bin:"+env.get("PATH","")
env["NODE_PATH"]="/dev/shm/hanlin-expo-widgets-sdk-20261124/Scripts/Expo/node_modules"
base=["runuser","-u","chatgpt-agent","--"]
def git(*a):return subprocess.check_output(base+["git","-c","safe.directory="+str(W),"-c","gc.auto=0","-c","maintenance.auto=false","-C",str(W),*a],env=env)
def save(name,x):(OUT/name).write_text(json.dumps(x,indent=2)+"\n")
records=[];rc=1
try:
 assert git("rev-parse","HEAD").decode().strip()==SOURCE
 assert not git("status","--porcelain").strip()
 save("start.json",{"source":SOURCE,"controllerPID":os.getpid(),"atUTC":datetime.datetime.now(datetime.timezone.utc).isoformat(),"originalCommandsUnchanged":True,"nativeCommands":0})
 for name,args in [
  ("original-js-audit-check",["node","Scripts/Audit/audit-miniapp-sdk.mjs","--check"]),
  ("original-reachability-write",["python3","Scripts/Audit/audit_miniapp_reachability.py"]),
  ("original-reachability-check",["python3","Scripts/Audit/audit_miniapp_reachability.py","--check"])]:
  start=time.monotonic()
  with (OUT/(name+".stdout.log")).open("wb") as so,(OUT/(name+".stderr.log")).open("wb") as se:
   p=subprocess.Popen(base+args,cwd=W,env=env,stdout=so,stderr=se)
   save("active-phase.json",{"name":name,"pid":p.pid,"command":base+args})
   result=p.wait()
  row={"name":name,"command":base+args,"exitCode":result,"seconds":time.monotonic()-start,"imposedTimeout":None}
  records.append(row);save("phases.json",records)
  if result!=0:raise RuntimeError("Original command failed: "+name)
 changed=git("diff","--name-only").decode().splitlines()
 assert set(changed)=={"docs/miniapp-sdk/extension-reachability.json","docs/miniapp-sdk/extension-reachability.md"},changed
 outputs=[]
 for rel in changed:
  b=(W/rel).read_bytes();outputs.append({"path":rel,"bytes":len(b),"sha256":hashlib.sha256(b).hexdigest()})
 save("receipt.json",{"status":"ORIGINAL_AUDIT_CHECK_WRITE_CHECK_PASSED","source":SOURCE,"headAfter":git("rev-parse","HEAD").decode().strip(),"phases":records,"outputs":outputs,"javascriptWriterInvoked":False,"reachabilityWriterInvocations":1,"nativeCommands":0,"unittestInvocations":0,"atUTC":datetime.datetime.now(datetime.timezone.utc).isoformat()})
 rc=0
except BaseException as e:
 save("controller-failure.json",{"source":SOURCE,"error":repr(e),"traceback":traceback.format_exc(),"phases":records,"nativeCommands":0})
finally:
 save("exit.json",{"returncode":rc,"atUTC":datetime.datetime.now(datetime.timezone.utc).isoformat()})
