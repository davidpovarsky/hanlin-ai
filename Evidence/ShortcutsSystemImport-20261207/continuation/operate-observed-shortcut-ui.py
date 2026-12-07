import pathlib,os,subprocess,json,time,signal,hashlib,plistlib,sys,shutil,re,contextlib
base=pathlib.Path("/Users/m1/builds/hanlin-miniapp-share-tests-3be487f3/system-share-current-95dfb600-attempt01")
a=json.loads(sys.argv[1]);name=a["runName"];assert re.fullmatch(r"shortcuts-ui-execution\d\d",name)
assert json.loads((base/"diagnostic-ui-build02/RESULT.json").read_text())["code"]==0
assert json.loads((base/"diagnostic-ui-build02/RESULT.json").read_text())["testSHA256"]=="0cb68d313705c8d4adb2889553576abddd61a950537d02b3e478e1644438a633"
run=base/name;run.mkdir()
(run/"runner.py").write_text(pathlib.Path(__file__).read_text())
env=dict(os.environ,DEVELOPER_DIR="/Applications/Xcode_27.2.app/Contents/Developer")
products=base/"xcode-derived/Build/Products/Debug-iphonesimulator"
original=products.parent/"HanlinShareSystemLab_iphonesimulator27.2-arm64.xctestrun"
data=plistlib.loads(original.read_bytes());target=data["HanlinShareSystemTests"]
assert target["BlueprintName"]=="HanlinShareSystemTests"
steps=a["steps"];assert 1<=len(steps)<=16
target.setdefault("EnvironmentVariables",{})["QA_SIGNED_SHORTCUT_UI_STEPS"]=json.dumps(steps)
target["EnvironmentVariables"]["QA_SEED_ORIGINAL_CATALOG"]="1" if a.get("seedCatalog",False) else "0"
descriptor=products.parent/("HanlinShareSystemLab-"+name+".xctestrun");assert not descriptor.exists()
descriptor.write_bytes(plistlib.dumps(data,sort_keys=True))
def sha(p):return hashlib.sha256(pathlib.Path(p).read_bytes()).hexdigest()
source=json.loads((base/"PREPARATION.json").read_text())["sourceHashes"]
assert all(sha(base/"hanlin-source"/rel)==h for rel,h in source.items())
candidate={str(p.relative_to(products)):sha(p) for n in ["ActionsLab.app","HanlinShareSystemTests-Runner.app"] for p in (products/n).rglob("*") if p.is_file()}
record={"sourceCut":"95dfb60041f3e8ea913c2dfa39a5515104068cce","steps":steps,"purpose":a["purpose"],
 "inspectionOnly":a.get("inspectionOnly",True),"sourceInputs":535,"sourceHashes":source,"candidateFiles":candidate,
 "originalDescriptorSHA256":sha(original),"diagnosticDescriptorSHA256":sha(descriptor),"diagnosticDescriptor":str(descriptor),
 "diagnosticTestSHA256":sha(base/"itorah-source/Examples/ActionsLab/HanlinShareSystemTests/HanlinShareSystemTests.swift"),
 "udid":"1BD85C21-37D8-42FB-85A8-369C6D01FE63"}
if a.get("openURL"):
 assert a["openURL"] in [
 "https://raw.githubusercontent.com/davidpovarsky/hanlin-ai/252e209ee71c9860515ac72735674c1f37a85279/Evidence/ShortcutsWorkflow-20261207/hubsign-attempt01/share.shortcut",
 "https://raw.githubusercontent.com/davidpovarsky/hanlin-ai/252e209ee71c9860515ac72735674c1f37a85279/Evidence/ShortcutsWorkflow-20261207/hubsign-attempt01/snippet.shortcut"]
 opened=subprocess.run(["xcrun","simctl","openurl",record["udid"],a["openURL"]],env=env,capture_output=True,text=True,timeout=15)
 record["openURL"]={"url":a["openURL"],"code":opened.returncode,"out":opened.stdout,"err":opened.stderr}
 assert opened.returncode==0,record["openURL"]
(run/"PREPARATION.json").write_text(json.dumps(record,indent=2))
args=["xcodebuild","test-without-building","-xctestrun",str(descriptor),
 "-destination","platform=iOS Simulator,id="+record["udid"],"-resultBundlePath",str(run/"Tests.xcresult"),
 "-parallel-testing-enabled","NO","-maximum-concurrent-test-simulator-destinations","1",
 "-test-timeouts-enabled","YES","-maximum-test-execution-time-allowance","180",
 "-only-testing:HanlinShareSystemTests/HanlinShareSystemTests/testOperateObservedSignedShortcutRoute"]
@contextlib.contextmanager
def owned_recording():
 if not a.get("recordVideo",False):
  yield None
  return
 movie=run/"ObservedWorkflow.mov";assert not movie.exists()
 videoLog=run/"recording.log"
 recorderArgs=["xcrun","simctl","io",record["udid"],"recordVideo","--codec=h264",str(movie)]
 observed={"owner":"/root/miniapps_share","udid":record["udid"],"args":recorderArgs,"startedAt":time.time(),"purpose":a["purpose"]}
 with videoLog.open("w") as output:
  video=subprocess.Popen(recorderArgs,env=env,stdout=output,stderr=subprocess.STDOUT,start_new_session=True)
  observed["pid"]=video.pid;observed["pgid"]=video.pid
  (run/"RECORDING-RUNNING.json").write_text(json.dumps(observed,indent=2))
  try:
   until=time.time()+12
   while video.poll() is None and time.time()<until and "Recording started" not in videoLog.read_text(errors="replace"):
    time.sleep(0.1)
   observed["firstFrameObserved"]="Recording started" in videoLog.read_text(errors="replace")
   assert observed["firstFrameObserved"] and video.poll() is None,videoLog.read_text(errors="replace")
   yield observed
  finally:
   observed["stopRequestedAt"]=time.time();observed["stopSignal"]="SIGINT"
   if video.poll() is None:os.killpg(video.pid,signal.SIGINT)
   try:videoCode=video.wait(timeout=20);observed["finalizationTimeout"]=False
   except subprocess.TimeoutExpired:
    observed["finalizationTimeout"]=True;os.killpg(video.pid,signal.SIGTERM)
    try:videoCode=video.wait(timeout=8)
    except subprocess.TimeoutExpired:os.killpg(video.pid,signal.SIGKILL);videoCode=video.wait(timeout=8)
   observed["code"]=videoCode;observed["finishedAt"]=time.time()
   observed["bytes"]=movie.stat().st_size if movie.exists() else 0
   observed["sha256"]=sha(movie) if movie.exists() else None
   observed["log"]=videoLog.read_text(errors="replace")[-5000:]
   (run/"RECORDING.json").write_text(json.dumps(observed,indent=2))
started=time.time()
with owned_recording() as videoRecord, (run/"test.log").open("w") as log:
 p=subprocess.Popen(args,cwd=base,env=env,stdout=log,stderr=subprocess.STDOUT,start_new_session=True)
 (run/"RUNNING.json").write_text(json.dumps({"owner":"/root/miniapps_share","pid":p.pid,"pgid":p.pid,"args":args,"startedAt":started}))
 timed=False
 try:code=p.wait(timeout=270)
 except subprocess.TimeoutExpired:
  timed=True;os.killpg(p.pid,signal.SIGTERM)
  try:code=p.wait(timeout=8)
  except subprocess.TimeoutExpired:os.killpg(p.pid,signal.SIGKILL);code=p.wait(timeout=8)
lines=(run/"test.log").read_text(errors="replace").splitlines()
out={"code":code,"timeout":timed,"seconds":time.time()-started,"purpose":record["purpose"],"inspectionOnly":record["inspectionOnly"],
 "sourceUnchanged":all(sha(base/"hanlin-source"/rel)==h for rel,h in source.items()),
 "candidateUnchanged":all(sha(products/rel)==h for rel,h in candidate.items()),
 "events":[line for line in lines if any(v in line for v in ["SYSTEM_SHORTCUT_UI_STEP","SYSTEM_SHORTCUT_UI_STATES","error:","failed","passed"])][-50:],
 "tail":lines[-15:]}
for kind in ["summary","tests"]:
 r=subprocess.run(["xcrun","xcresulttool","get","test-results",kind,"--path",str(run/"Tests.xcresult")],env=env,capture_output=True,text=True,timeout=20)
 (run/(kind+".json")).write_text(r.stdout or r.stderr)
out["freeBytes"]=shutil.disk_usage(base).free
if a.get("recordVideo",False):out["recording"]=json.loads((run/"RECORDING.json").read_text())
(run/"RESULT.json").write_text(json.dumps(out,indent=2));print(json.dumps(out))
