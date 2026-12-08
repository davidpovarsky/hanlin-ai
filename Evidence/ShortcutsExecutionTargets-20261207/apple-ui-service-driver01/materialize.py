import pathlib,json,subprocess,hashlib,os,time,sys,datetime
def sha(p):return hashlib.sha256(pathlib.Path(p).read_bytes()).hexdigest()
parent=pathlib.Path("/Users/m1/builds/hanlin-miniapp-share-tests-3be487f3/system-shortcuts-routing-1900eb22-attempt01")
base=parent.parent/"system-shortcuts-apple-ui-driver-0d2878a6-attempt01"
assert not base.exists()
driver=sys.argv[1]
assert hashlib.sha256(driver.encode()).hexdigest()=="0d2878a67c0270b443a80b610315e96b0ce001d3156326562f230c155e096f32"
qualified=json.loads((parent/"metadata-qualification01/QUALIFIED-CANDIDATE.json").read_text())
assert qualified["sourceCut"]=="1900eb228f76fa6cb57753db1f5750c2ac55e558"
products=parent/"xcode-derived/Build/Products/Debug-iphonesimulator"
assert len(qualified["sourceHashes"])==535 and len(qualified["candidateFiles"])==429
assert all(sha(parent/"hanlin-source"/p)==h for p,h in qualified["sourceHashes"].items())
assert all(sha(products/p)==h for p,h in qualified["candidateFiles"].items())
oldDriver=parent/"itorah-source/Examples/ActionsLab/HanlinShareSystemTests/HanlinShareSystemTests.swift"
assert sha(oldDriver)=="0cb68d313705c8d4adb2889553576abddd61a950537d02b3e478e1644438a633"
ps=subprocess.run(["ps","-axo","pid=,ppid=,pgid=,command="],capture_output=True,text=True,timeout=8,check=True)
conflicts=[s for s in ps.stdout.splitlines() if any(t in s for t in ["xcodebuild","recordVideo"]) and (str(base) in s or str(parent) in s)]
assert not conflicts,conflicts
stat=os.statvfs(parent);freeBefore=stat.f_bavail*stat.f_frsize
assert freeBefore >= 10*1024**3,freeBefore
base.mkdir()
started=time.time()
for name in ["hanlin-source","itorah-source","CachedOriginalDependencies.a","xcode-derived"]:
 subprocess.run(["/bin/cp","-cRp",str(parent/name),str(base/name)],check=True,timeout=45)
relocations=[]
for rel in ["hanlin-source/Package.swift","itorah-source/Examples/ActionsLab/copy_original_resources.py","itorah-source/Examples/ActionsLab/project.yml","itorah-source/Examples/ActionsLab/iTorahActionsLab.xcodeproj/project.pbxproj"]:
 p=base/rel;s=p.read_text();before=sha(p);new=s.replace(str(parent),str(base))
 p.write_text(new);relocations.append({"path":rel,"beforeSHA256":before,"afterSHA256":sha(p),"replacements":s.count(str(parent)),"kind":"owned fixture path only"})
p=base/"itorah-source/Examples/ActionsLab/HanlinShareSystemTests/HanlinShareSystemTests.swift"
p.write_text(driver)
assert all(sha(base/"hanlin-source"/p)==h for p,h in qualified["sourceHashes"].items())
assert all(sha(products/p)==h for p,h in qualified["candidateFiles"].items())
prep={"owner":"/root/miniapps_share","conversation":"conv-3be487f363704f81bcec61339386b15f","sourceCut":qualified["sourceCut"],"sourceHashes":qualified["sourceHashes"],"changedOriginalFiles":[],"changedFixtureDriver":{"path":str(p.relative_to(base)),"beforeSHA256":sha(oldDriver),"afterSHA256":sha(p)},"parentQualifiedCandidateSHA256":sha(parent/"metadata-qualification01/QUALIFIED-CANDIDATE.json"),"parentProducts":str(products),"parentCandidateFiles":qualified["candidateFiles"],"relocations":relocations,"createdAtUTC":datetime.datetime.now(datetime.timezone.utc).isoformat(),"materializationSeconds":time.time()-started,"freeBytesBefore":freeBefore,"freeBytesAfter":os.statvfs(base).f_bavail*os.statvfs(base).f_frsize,"nativeStatus":"NOT_RUN","UIStatus":"NOT_RUN","selectionPlan":"Preserve exact parent app/appex. Only newly produced original XCTest runner will enter separate inspection-products; no product binary/intent metadata edits."}
(base/"PREPARATION.json").write_text(json.dumps(prep,indent=2)+"\n")
print(json.dumps({"base":str(base),"preparationSHA256":sha(base/"PREPARATION.json"),"source535Match":True,"parent429Match":True,"newDriverSHA256":sha(p),"seconds":prep["materializationSeconds"],"relocations":relocations,"freeBytesAfter":prep["freeBytesAfter"],"nativeRun":False}))
