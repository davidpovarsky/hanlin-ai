import pathlib,json,subprocess,hashlib,os,time,signal,datetime,fcntl,re,shutil,sys
root=pathlib.Path(__file__).resolve().parent
workspace=root/"package";e=root/"evidence"/"intake-2f82b497-attempt02";plan=json.loads((e/"MANAGED-PLAN.json").read_text())
manifest=json.loads((workspace/"SOURCE_MANIFEST.json").read_text())
assert os.getuid()==501 and os.geteuid()==501
for relative,row in manifest["files"].items():
 if relative=="Package.swift":continue
 assert hashlib.sha256((workspace/relative).read_bytes()).hexdigest()==row["sha256"],relative
assert hashlib.sha256((workspace/"Package.swift").read_bytes()).hexdigest()==manifest["focusedManifestSHA256"]
test=workspace/"Tests/HanlinScriptStoreTests/HanlinShareExtensionItemIntakeTests.swift"
expected=re.findall(r"@Test(?:\([^\n]*\))?(?:\s+@MainActor)?\s+func\s+(bodyOnlyPreservesUnicodeWhitespaceAndPublishesOriginalBatch)\(",test.read_text())
assert len(expected)==1,expected
state=pathlib.Path("/Users/m1/.local/state/mac-storage")
lock=(state/"locks"/plan["workspace_lock_key"]).open("a")
fcntl.flock(lock,fcntl.LOCK_EX|fcntl.LOCK_NB)
fresh=subprocess.run(["/Users/m1/.local/bin/mac-storage","plan","--workspace",str(workspace),"--project","Hanlin AI","--profile","share-cancellation-native-8c41bf36","--dependency-file",str(workspace/"Package.swift")],capture_output=True,text=True,timeout=25,check=True)
assert json.loads(fresh.stdout)==plan
before=shutil.disk_usage(root).free
assert before>=5*1024**3,{"available":before,"required":5*1024**3}
developer=subprocess.check_output(["xcode-select","-p"],text=True,timeout=10).strip()
env=dict(os.environ);env["DEVELOPER_DIR"]=developer
version=subprocess.check_output(["/usr/bin/xcrun","swift","--version"],env=env,text=True,timeout=20).strip()
pins=[]
for directory in (workspace,pathlib.Path(plan["derived"]),pathlib.Path(plan["packages"])):
 directory.mkdir(parents=True,exist_ok=True)
 pin=directory/".storage-active"
 assert not pin.exists(),"Cache owner already exists"
 owner={"owner":"/root/hanlin_release","run":"share-extension-item-intake-single-case-8c41bf36","pid":os.getpid(),"sourceSHA":manifest["sourceSHA"],"workspace":str(workspace),"at":datetime.datetime.now(datetime.timezone.utc).isoformat()}
 pin.write_text(json.dumps(owner,indent=2)+"\n");pins.append((pin,owner))
argv=["/usr/bin/xcrun","swift","test","--package-path",str(workspace),"--scratch-path",str(pathlib.Path(plan["derived"])/"swift-share"),"--cache-path",plan["packages"],"--jobs","1","--filter","HanlinShareExtensionItemIntakeTests/bodyOnlyPreservesUnicodeWhitespaceAndPublishesOriginalBatch"]
admission={"schemaVersion":1,"mode":"direct-swift-with-original-plan-workspace-lock-and-private-active-pins","globalManagerModified":False,"managedPlan":plan,"estimateIncrementalBytes":1024**3,"marginBytes":4*1024**3,"availableBeforeBytes":before,"sourceSHA":manifest["sourceSHA"],"sourceManifestSHA256":hashlib.sha256((workspace/"SOURCE_MANIFEST.json").read_bytes()).hexdigest(),"developerDir":developer,"swiftVersion":version,"argv":argv,"selectedMethods":expected}
(e/"NATIVE-ADMISSION.json").write_text(json.dumps(admission,indent=2)+"\n")
log=e/"swift-share-body-retry.log";start=time.monotonic();timed_out=False;remaining=[];proc=None;rc=125
try:
 with log.open("w") as out:
  proc=subprocess.Popen(argv,cwd=workspace,env=env,stdout=out,stderr=subprocess.STDOUT,start_new_session=True)
  (e/"RUNNING.json").write_text(json.dumps({"pid":proc.pid,"pgid":proc.pid,"ownerPID":os.getpid(),"argv":argv,"at":datetime.datetime.now(datetime.timezone.utc).isoformat()},indent=2)+"\n")
  print(json.dumps({"startedPID":proc.pid,"source":manifest["sourceSHA"],"argv":argv}),flush=True)
  try:rc=proc.wait(timeout=900)
  except subprocess.TimeoutExpired:
   timed_out=True
   if proc.poll() is None and os.getpgid(proc.pid)==proc.pid:
    os.killpg(proc.pid,signal.SIGTERM)
    try:proc.wait(timeout=15)
    except subprocess.TimeoutExpired:
     os.killpg(proc.pid,signal.SIGKILL);proc.wait(timeout=15)
   rc=proc.returncode
finally:
 snapshot=subprocess.run(["/bin/ps","-axo","pid,ppid,pgid,ruid,lstart,args"],capture_output=True,text=True,timeout=15,check=True).stdout.splitlines()
 control=[line for line in snapshot if line.split() and line.split()[0]==str(os.getpid())];assert control
 if proc:remaining=[line for line in snapshot if len(line.split())>3 and line.split()[2]==str(proc.pid)]
 plain=re.sub(r"\x1b\[[0-9;]*m","",log.read_text(errors="replace") if log.exists() else "")
 passed=[name for name in expected if re.search(r"Test "+re.escape(name)+r"\(\) passed",plain)]
 failed=[name for name in expected if re.search(r"Test "+re.escape(name)+r"\(\).*failed",plain)]
 status="PASS" if rc==0 and not timed_out and not remaining and len(passed)==1 else ("FAILED" if rc!=0 or timed_out else "REQUIRES_CASE_READBACK")
 report={"schemaVersion":1,"at":datetime.datetime.now(datetime.timezone.utc).isoformat(),"status":status,"sourceSHA":manifest["sourceSHA"],"returncode":rc,"timedOut":timed_out,"elapsedSeconds":round(time.monotonic()-start,3),"selectedTestMethods":expected,"executedPassed":passed,"executedFailed":failed,"runtimePlatform":"native macOS","iOSUIKitAccepted":False,"fullApplicationBuild":False,"admissionSHA256":hashlib.sha256((e/"NATIVE-ADMISSION.json").read_bytes()).hexdigest(),"log":str(log),"logSHA256":hashlib.sha256(log.read_bytes()).hexdigest(),"ownedProcessGroupRemaining":remaining,"psPositiveControl":control,"availableAfterBytes":shutil.disk_usage(root).free}
 if not remaining:
  for pin,owner in pins:
   if pin.exists() and json.loads(pin.read_text())==owner:pin.unlink()
  (e/"RUNNING.json").unlink(missing_ok=True)
 else:report["retention"]="Active pins retained because owned process group remains"
 (e/"NATIVE-RESULT.json").write_text(json.dumps(report,indent=2)+"\n")
 print(json.dumps(report),flush=True);print(plain[-18000:],flush=True)
 lock.close()
raise SystemExit(0 if report["status"]=="PASS" else 1)
