from pathlib import Path
import json,hashlib,zipfile,stat,datetime
root=Path("/Users/m1/builds/hanlin-rich-state-7e906-3be487f3/native-reuse-attempt01")
out=root/"packaging02-build-compact-proof.zip"
manifest_path=root/"packaging02-build-compact-manifest.json"
accept_path=root/"PACKAGING02-RESOURCE-LINK-ASSESSMENT.json"
assert not out.exists() and not manifest_path.exists() and not accept_path.exists()
def sha(p):return hashlib.sha256(p.read_bytes()).hexdigest()
review=json.loads((root/"PACKAGING02-PRODUCT-REVIEW.json").read_text())
old=json.loads((root/"build06-proof/PRODUCT-LINK-RESOURCE-REVIEW.json").read_text())
newmap={x["path"]:x for x in review["productFiles"]}
oldresources={x["path"]:x for x in old["productFiles"] if ".bundle/" in x["path"]}
newresources={k:v for k,v in newmap.items() if ".bundle/" in k}
resource_equal=set(oldresources)==set(newresources) and all(all(newresources[k][field]==row[field] for field in ["bytes","mode","sha256"]) for k,row in oldresources.items())
bundles=sorted({"/".join(k.split("/")[:next(i for i,p in enumerate(k.split("/")) if p.endswith(".bundle"))+1]) for k in newresources})
links=sorted((root/"xcode-runtime-packaging02/Build/Intermediates.noindex/HanlinRichStateLab.build/Debug-iphonesimulator").glob("*/*.txt"))
linkmaps=[p for p in links if "LinkMap" in p.name]
linkrows=[]
for p in linkmaps:
 s=p.read_text()
 table=s.split("# Object files:",1)[-1].split("# Sections:",1)[0]
 linkrows.append({"path":str(p.relative_to(root)),"sha256":sha(p),"bytes":p.stat().st_size,"objectTable":table,"reusedWholeObjectPaths":[] if "ReusedOriginalTargets/" not in table else [x for x in table.splitlines() if "ReusedOriginalTargets/" in x]})
pbx=root/"fixture-runtime-packaging02/host/HanlinRichStateLab.xcodeproj/project.pbxproj"
pbs=pbx.read_text()
assert sha(pbx)=="3d92c29c0f0843a90deeaaa327a1bc7f472beff44e5a0b995b219ecaf35a6791"
assessment={"utc":datetime.datetime.now(datetime.timezone.utc).isoformat(),"status":"BUILD_PASS_APP_TEST_SIGNATURES_PASS_FRAMEWORK_SEAL_AND_XCTEST_SUPPORT_OPEN","sourceCommit":"7e906e280cf60ff4ddb4121aca8b480706fa3727","resultSHA256":sha(root/"execution-runtime-packaging02/RESULT.json"),"productReviewSHA256":sha(root/"PACKAGING02-PRODUCT-REVIEW.json"),"resourceComparison":{"all8Bundles22FilesExactAgainstUnsignedBuild06":resource_equal and len(bundles)==8 and len(newresources)==22,"bundleRoots":bundles,"files":list(newresources.values())},"linkMaps":linkrows,"projectSHA256":sha(pbx),"embedPBXEntries":[{"line":i+1,"text":l} for i,l in enumerate(pbs.splitlines()) if "HanlinRichStateNativeHost.framework in Embed Frameworks" in l],"codeSignOnCopyOccurrenceCount":pbs.count("CodeSignOnCopy"),"frameworkSigningConclusion":"YAML codeSign:false produced embedding without CodeSignOnCopy. Original Xcode signed the app and test but kept the embedded original framework's linker signature; standalone strict verification returned1. App deep verification returned0, so it is not substituted for direct framework verification.","xctestSupportConclusion":"Actual xctestrun references __TESTHOST__/Frameworks/libXCTestBundleInject.dylib; it is absent from build output. Whether original Xcode adds it during test preparation remains unproven; no missing-build-file runtime failure is claimed.","runtimeTestsExecuted":0,"deviceActions":0,"rawProductBinaries":"42 files are retained immutable in original owned xcode-runtime-packaging02/Build/Products; this compact proof contains their complete bytes/mode/SHA inventory, not the90MB binaries."}
accept_path.write_text(json.dumps(assessment,indent=2)+"\n")
selected=[]
phase=root/"execution-runtime-packaging02"
for p in sorted(phase.rglob("*")):
 if p.is_file():
  assert not p.is_symlink()
  assert p.name!="private-phase-spec.json","Private environment must not be packaged"
  selected.append(p)
selected.extend(sorted((root/"controller-runtime-packaging02-build").glob("*")))
for name in ["STAGE-RUNTIME-PACKAGING02-BUILD.json","PACKAGING02-BUILD-POSTFLIGHT.json","PACKAGING02-PRODUCT-REVIEW.json","PACKAGING02-RESOURCE-LINK-ASSESSMENT.json","PREPARED_INPUTS.json","PREPARED_CONSUMER_BINDING.json","PREPARED_LOOKUP02_BINDING.json","PREPARED_RUNTIME_PACKAGING02_BINDING.json"]:
 selected.append(root/name)
fixture=root/"fixture-runtime-packaging02"
for name in ["FIXTURE_COMPLETE_MANIFEST.json","SOURCE_MANIFEST.json","host/project.yml","host/copy_original_resources.py"]:
 selected.append(fixture/name)
frows=json.loads((fixture/"FIXTURE_COMPLETE_MANIFEST.json").read_text())["files"]
resource_rows=[row for row in frows if row["sha256"]=="d650b62b54a295c9d76fb9b53eba0b745514e308764acf2720936e52f27e3a55"]
assert len(resource_rows)==1
selected.append(fixture/resource_rows[0]["path"])
selected.extend([fixture/row["path"] for row in json.loads((root/"controller-runtime-packaging02-build/RUN_CONFIG.json").read_text())["acceptedGeneration"]["generatedProjectFiles"]])
selected.extend(linkmaps)
products=root/"xcode-runtime-packaging02/Build/Products"
selected.extend(products.glob("*.xctestrun"))
for p in products.rglob("*"):
 if p.is_file() and (p.name=="Info.plist" or p.name=="CodeResources"):selected.append(p)
selected=sorted(set(selected))
assert all(p.is_file() and not p.is_symlink() and root in p.parents for p in selected)
rows=[{"path":str(p.relative_to(root)),"bytes":p.stat().st_size,"mode":stat.S_IMODE(p.stat().st_mode),"sha256":sha(p)} for p in selected]
assert sum(x["bytes"] for x in rows)<10*1024*1024
manifest={"schema":1,"utc":datetime.datetime.now(datetime.timezone.utc).isoformat(),"owner":"/root/presentation_sdk","sourceCommit":"7e906e280cf60ff4ddb4121aca8b480706fa3727","status":assessment["status"],"payloadCount":len(rows),"payloadBytes":sum(x["bytes"] for x in rows),"files":rows,"nativeBuildResultSHA256":assessment["resultSHA256"],"runtimeTestsExecuted":0,"deviceActions":0,"productBinaryScope":assessment["rawProductBinaries"]}
manifest_path.write_text(json.dumps(manifest,indent=2)+"\n")
with zipfile.ZipFile(out,"w",compression=zipfile.ZIP_DEFLATED,compresslevel=6) as z:
 for p,row in zip(selected,rows):z.write(p,row["path"])
 z.write(manifest_path,"manifest.json")
with zipfile.ZipFile(out) as z:
 assert set(z.namelist())=={x["path"] for x in rows}|{"manifest.json"}
 for row in rows:
  data=z.read(row["path"])
  assert len(data)==row["bytes"] and hashlib.sha256(data).hexdigest()==row["sha256"]
  assert (z.getinfo(row["path"]).external_attr>>16)&0o777==row["mode"]
print(json.dumps({"path":str(out),"bytes":out.stat().st_size,"sha256":sha(out),"manifestPath":str(manifest_path),"manifestSHA256":sha(manifest_path),"payloads":len(rows),"payloadBytes":manifest["payloadBytes"],"assessmentSHA256":sha(accept_path),"resourcesExact":assessment["resourceComparison"]["all8Bundles22FilesExactAgainstUnsignedBuild06"],"linkMaps":[{"path":x["path"],"sha256":x["sha256"],"bytes":x["bytes"]} for x in linkrows],"rawProductsNotCopied":True}))
