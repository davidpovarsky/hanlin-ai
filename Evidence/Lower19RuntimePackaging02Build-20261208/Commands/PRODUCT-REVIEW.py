from pathlib import Path
import json,hashlib,os,errno,datetime,subprocess,plistlib,re,time,stat
root=Path("/Users/m1/builds/hanlin-rich-state-7e906-3be487f3/native-reuse-attempt01")
phase=root/"execution-runtime-packaging02"
prior=root/"PACKAGING02-BUILD-POSTFLIGHT.json"
dest=root/"PACKAGING02-PRODUCT-REVIEW.json";assert not dest.exists()
def sha(p):return hashlib.sha256(p.read_bytes()).hexdigest()
assert sha(prior)=="9a48798a2cb8d0dbf1532b5871ea7c1b1ff0f9d748dead5056d29042ba5df67f"
r=json.loads((phase/"RESULT.json").read_text());post=json.loads(prior.read_text())
guard=r["guardianResult"]
pids={x["id"] for x in post["closures"] if x["kind"]=="pid"}
groups={x["id"] for x in post["closures"] if x["kind"]=="pgid"}
for key in ["targetPID","guardianPID","parentPID"]:
 if isinstance(guard.get(key),int):pids.add(guard[key])
if isinstance(guard.get("targetPGID"),int):groups.add(guard["targetPGID"])
pids.add(post["reviewerPID"]);groups.add(post["reviewerPGID"])
closures=[]
for kind,ids,op in [("pid",pids,os.kill),("pgid",groups,os.killpg)]:
 for ident in sorted(ids):
  try:op(ident,0);state="PRESENT"
  except OSError as exc:state="ABSENT_ESRCH" if exc.errno==errno.ESRCH else "INDETERMINATE_"+str(exc.errno)
  closures.append({"kind":kind,"id":ident,"state":state})
products=root/"xcode-runtime-packaging02/Build/Products"
app=products/"Debug-iphonesimulator/HanlinRichStateHost.app"
framework=app/"Frameworks/HanlinRichStateNativeHost.framework"
test=app/"PlugIns/HanlinScriptExtensionsTests.xctest"
def inventory():
 out=[];links=[]
 for p in sorted(products.rglob("*")):
  if p.is_symlink():links.append({"path":str(p.relative_to(products)),"target":os.readlink(p)})
  elif p.is_file():out.append({"path":str(p.relative_to(products)),"bytes":p.stat().st_size,"mode":stat.S_IMODE(p.stat().st_mode),"sha256":sha(p)})
 return out,links
before,links=inventory()
deadline=time.clock_gettime(time.CLOCK_MONOTONIC)+40
commands=[]
def run(argv):
 remaining=deadline-time.clock_gettime(time.CLOCK_MONOTONIC)
 assert remaining>0,"Read-only review deadline"
 start=time.clock_gettime(time.CLOCK_MONOTONIC)
 try:
  v=subprocess.run(argv,capture_output=True,text=True,timeout=min(5,remaining))
  row={"argv":argv,"exit":v.returncode,"stdout":v.stdout,"stderr":v.stderr,"elapsedSeconds":time.clock_gettime(time.CLOCK_MONOTONIC)-start}
 except subprocess.TimeoutExpired as exc:
  row={"argv":argv,"timeout":True,"stdout":(exc.stdout or b"").decode(errors="replace") if isinstance(exc.stdout,bytes) else exc.stdout,"stderr":(exc.stderr or b"").decode(errors="replace") if isinstance(exc.stderr,bytes) else exc.stderr,"elapsedSeconds":time.clock_gettime(time.CLOCK_MONOTONIC)-start}
 commands.append(row);return row
for label,target in [("app",app),("framework",framework),("tests",test)]:
 run(["/usr/bin/codesign","--verify","--strict","--verbose=4",str(target)])
 run(["/usr/bin/codesign","--display","--verbose=4",str(target)])
run(["/usr/bin/codesign","--verify","--deep","--strict","--verbose=4",str(app)])
binaries=[app/"HanlinRichStateHost",app/"HanlinRichStateHost.debug.dylib",framework/"HanlinRichStateNativeHost",test/"HanlinScriptExtensionsTests"]
for p in binaries:run(["/usr/bin/otool","-L",str(p)])
descriptors=[]
for p in sorted(products.glob("*.xctestrun")):
 data=plistlib.loads(p.read_bytes())
 descriptors.append({"path":str(p.relative_to(products)),"bytes":p.stat().st_size,"sha256":sha(p),"plist":data})
inject=app/"Frameworks/libXCTestBundleInject.dylib"
resourceMap=root/"fixture-runtime-packaging02/host/ORIGINAL_RESOURCE_BUNDLES.json"
resourceMapData=json.loads(resourceMap.read_text()) if resourceMap.exists() else None
oldreview=json.loads((root/"build06-proof/PRODUCT-LINK-RESOURCE-REVIEW.json").read_text())
newResources=[]
for row in before:
 if ".bundle/" in row["path"]:newResources.append(row)
after,afterlinks=inventory()
log=(phase/"native.log").read_text(errors="replace")
warningRows=[{"line":i+1,"text":line} for i,line in enumerate(log.splitlines()) if "warning:" in line]
swiftCommands=[{"line":i+1,"text":line,"versions":re.findall(r"-swift-version\s+(\S+)",line)} for i,line in enumerate(log.splitlines()) if ("/swiftc " in line or "/swift-frontend " in line) and "-swift-version" in line]
report={"utc":datetime.datetime.now(datetime.timezone.utc).isoformat(),"owner":"/root/presentation_sdk","sourceCommit":r["sourceCommit"],"resultSHA256":sha(phase/"RESULT.json"),"priorPostflightSHA256":sha(prior),"closureSupplement":"Adds explicit guardian targetPID/targetPGID and prior read-only reviewer identities; prior receipt is unchanged.","closures":closures,"allReportedProducerAndPriorReviewerIdentitiesAbsent":all(x["state"]=="ABSENT_ESRCH" for x in closures),"knownPIDs":len(pids),"knownPGIDs":len(groups),"productFiles":before,"productLinks":links,"productsUnchangedDuringReadOnlyReview":before==after and links==afterlinks,"commands":commands,"xctestrun":descriptors,"expectedInjectionFile":{"path":str(inject),"exists":inject.exists(),"sha256":sha(inject) if inject.is_file() else None},"resourceFiles":newResources,"retainedFrameworkSHA256":sha(framework/"HanlinRichStateNativeHost"),"retainedFrameworkByteEqualTo8358":sha(framework/"HanlinRichStateNativeHost")=="83580ee29815f65ca646b0e7fdc0f8eb339011675aec561049ab7e943682749d","warnings":warningRows,"swiftCommandObservations":swiftCommands,"runtimeTestsExecuted":0,"deviceActions":0,"status":"READ_ONLY_PRODUCT_REVIEW_REQUIRES_SCOPE_ASSESSMENT"}
dest.write_text(json.dumps(report,indent=2,default=str)+"\n")
print(json.dumps({"path":str(dest),"sha256":sha(dest),"knownPIDs":len(pids),"knownPGIDs":len(groups),"allAbsent":report["allReportedProducerAndPriorReviewerIdentitiesAbsent"],"actualTargetPID":guard.get("targetPID"),"actualTargetPGID":guard.get("targetPGID"),"actualGuardianPID":guard.get("guardianPID"),"productFiles":len(before),"productBytes":sum(x["bytes"] for x in before),"links":links,"productsUnchangedDuringReview":report["productsUnchangedDuringReadOnlyReview"],"codeSignResults":[{"argv":x["argv"],"exit":x.get("exit"),"timeout":x.get("timeout"),"stderr":x.get("stderr")} for x in commands if "codesign" in x["argv"][0]],"xctestrun":[{"path":x["path"],"sha256":x["sha256"],"keys":list(x["plist"]),"target":{k:v for k,v in x["plist"].get("HanlinScriptExtensionsTests",{}).items() if k in ["TestBundlePath","TestHostPath","TestHostBundleIdentifier","EnvironmentVariables","TestingEnvironmentVariables"]}} for x in descriptors],"injection":report["expectedInjectionFile"],"framework8358Exact":report["retainedFrameworkByteEqualTo8358"],"resourceFiles":len(newResources),"warnings":warningRows,"swiftCommands":len(swiftCommands),"actualSwiftVersions":sorted({v for x in swiftCommands for v in x["versions"]})},ensure_ascii=False))
