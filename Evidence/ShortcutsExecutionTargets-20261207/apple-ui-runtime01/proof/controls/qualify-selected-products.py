import pathlib,json,subprocess,hashlib,plistlib,time
base=pathlib.Path("/Users/m1/builds/hanlin-miniapp-share-tests-3be487f3/system-shortcuts-apple-ui-driver-0d2878a6-attempt01")
parent=base.parent/"system-shortcuts-routing-1900eb22-attempt01"
sha=lambda p:hashlib.sha256(pathlib.Path(p).read_bytes()).hexdigest()
run=base/"native-driver-build01";result=json.loads((run/"RESULT.json").read_text())
assert result["code"]==0 and not result["timeout"] and result["stopReason"] is None and not result["monitorErrors"]
assert result["observerDrained"] and result["timerDrained"] and result["ownPGIDAbsent"]
assert result["source535MatchFrozen"] and result["baseline535Unchanged"] and result["baseline429Unchanged"]
assert result["driverSHA256"]=="0d2878a67c0270b443a80b610315e96b0ce001d3156326562f230c155e096f32"
q=json.loads((parent/"metadata-qualification01/QUALIFIED-CANDIDATE.json").read_text())
parentProducts=parent/"xcode-derived/Build/Products/Debug-iphonesimulator"
newProducts=base/"xcode-derived/Build/Products/Debug-iphonesimulator"
assert len(q["sourceHashes"])==535 and len(q["candidateFiles"])==429
assert all(sha(parent/"hanlin-source"/p)==h and sha(base/"hanlin-source"/p)==h for p,h in q["sourceHashes"].items())
assert all(sha(parentProducts/p)==h for p,h in q["candidateFiles"].items())
original=pathlib.Path(q["originalDescriptor"]);assert sha(original)==q["originalDescriptorSHA256"]
out=base/"inspection-products01";assert not out.exists()
products=out/"Debug-iphonesimulator";products.mkdir(parents=True)
selectedSources={}
for name in ["ActionsLab.app","ComposeAction.appex","HanlinMiniAppsQA.appex","SpotlightPreview.appex"]:
 src=parentProducts/name;assert src.is_dir()
 subprocess.run(["/bin/cp","-cRp",str(src),str(products/name)],check=True,timeout=20)
 selectedSources[name]={"source":str(src),"role":"Exact immutable parent product"}
name="HanlinShareSystemTests-Runner.app";src=newProducts/name;assert src.is_dir()
subprocess.run(["/bin/cp","-cRp",str(src),str(products/name)],check=True,timeout=20)
selectedSources[name]={"source":str(src),"role":"New actual original producer diagnostic runner"}
files={}
for root,info in selectedSources.items():
 for p in (products/root).rglob("*"):
  if p.is_file():
   rel=str(p.relative_to(products));source=pathlib.Path(info["source"])/p.relative_to(products/root)
   h=sha(p);assert h==sha(source);files[rel]=h
assert all(files[rel]==h for rel,h in q["candidateFiles"].items() if rel.startswith("ActionsLab.app/"))
assert len([p for p in files if p.startswith("ActionsLab.app/")])==420
runner=products/"HanlinShareSystemTests-Runner.app/PlugIns/HanlinShareSystemTests.xctest/HanlinShareSystemTests"
deps=subprocess.run(["otool","-L",str(runner)],check=True,capture_output=True,text=True,timeout=10).stdout
assert "HanlinNativeShareValidation" not in deps and "HanlinScriptExtensions" not in deps
descriptor=out/"HanlinShareSystemLab-inspection-template.xctestrun"
descriptor.write_bytes(original.read_bytes())
data=plistlib.loads(descriptor.read_bytes())
assert data["HanlinShareSystemTests"]["BlueprintName"]=="HanlinShareSystemTests"
for rel in data["HanlinShareSystemTests"]["DependentProductPaths"]:
 assert pathlib.Path(rel.replace("__TESTROOT__",str(out))).exists(),rel
record={"sourceCut":q["sourceCut"],"createdAt":time.time(),"producerResultSHA256":sha(run/"RESULT.json"),"producerCleanupSHA256":sha(run/"CLEANUP.json"),"parentQualificationSHA256":sha(parent/"metadata-qualification01/QUALIFIED-CANDIDATE.json"),"sourceHashes":q["sourceHashes"],"candidateFiles":files,"candidateFileCount":len(files),"unchangedParentAppFiles":420,"newRunnerFiles":sum(p.startswith("HanlinShareSystemTests-Runner.app/") for p in files),"sources":selectedSources,"originalDescriptor":str(descriptor),"originalDescriptorSHA256":sha(descriptor),"metadataObservationSHA256":q["metadataObservationSHA256"],"parentMetadataObservation":str(parent/"metadata-qualification01/OBSERVATION.json"),"driverSHA256":result["driverSHA256"],"runnerLinkedDependencies":deps,"status":"Native diagnostic producer qualified; system UI inspection NOT_RUN; no new product acceptance"}
(out/"QUALIFIED-CANDIDATE.json").write_text(json.dumps(record,indent=2))
print(json.dumps({"qualification":str(out/"QUALIFIED-CANDIDATE.json"),"sha256":sha(out/"QUALIFIED-CANDIDATE.json"),"counts":{"source":535,"parentApp":420,"newRunner":record["newRunnerFiles"],"allSelected":len(files)},"status":record["status"]}))
