from pathlib import Path
import json,hashlib,subprocess,datetime,plistlib,stat,os,sys
sys.dont_write_bytecode=True;os.environ["PYTHONDONTWRITEBYTECODE"]="1"
root=Path("/Users/m1/builds/hanlin-request-file-af437518-3be487f3/native-reuse-attempt01/consumer-framework02")
derived=root/"xcode-derived";products=derived/"Build/Products";app=products/"Debug-iphonesimulator/HanlinRequestFileHost.app"
test=app/"PlugIns/HanlinScriptExtensionsTests.xctest";framework=app/"Frameworks/HanlinRequestFileNativeHost.framework"
proof=root/"build02-product-review";proof.mkdir(exist_ok=False)
def sha(p):
 h=hashlib.sha256()
 with p.open("rb") as f:
  for block in iter(lambda:f.read(1024*1024),b""):h.update(block)
 return h.hexdigest()
def command(argv,seconds=8):
 r=subprocess.run(argv,text=True,capture_output=True,timeout=seconds)
 return {"argv":argv,"returncode":r.returncode,"stdout":r.stdout,"stderr":r.stderr}
result_path=root/"execution-build02/RESULT.json"
assert sha(result_path)=="598533cdf5b97229d0dde7b5d26d5973a870259bdae4d8c56cf541df944f2d8f"
r=json.loads(result_path.read_text());assert r["status"]=="PHASE_COMPLETED_REQUIRES_SCOPE_REVIEW" and r["guardianExit"]==0 and r["buildPostflightPassed"] and not r["errors"] and r["originalSourceUnchanged"] and r["cachedInputsUnchanged"] and r["consumerProductInputsUnchanged"]
rows=[];links=[]
for p in sorted(products.rglob("*")):
 if p.is_symlink():links.append({"path":str(p.relative_to(products)),"target":os.readlink(p),"mode":p.lstat().st_mode&0o777})
 elif p.is_file():rows.append({"path":str(p.relative_to(products)),"bytes":p.stat().st_size,"mode":p.stat().st_mode&0o777,"sha256":sha(p)})
plist_paths=sorted(products.glob("*.xctestrun"));assert len(plist_paths)==1
pl=plistlib.loads(plist_paths[0].read_bytes());target=pl["HanlinScriptExtensionsTests"]
signatures=[]
for name,path in [("host",app),("whole-test",test),("shared-original-framework",framework)]:
 assert path.exists()
 rec=command(["/usr/bin/codesign","--verify","--strict","--verbose=4",str(path)])
 rec.update(role=name,path=str(path));signatures.append(rec)
signatures.append(dict(role="host-deep-additional-only",path=str(app),**command(["/usr/bin/codesign","--verify","--deep","--strict","--verbose=4",str(app)])))
support=[]
for p in sorted((app/"Frameworks").iterdir()):
 if p.name=="HanlinRequestFileNativeHost.framework":continue
 if p.is_dir() and p.suffix==".framework":
  binary=p/p.stem
 elif p.is_file() and p.suffix==".dylib":binary=p
 else:continue
 entry={"path":str(p.relative_to(products)),"binary":str(binary.relative_to(products)),"binaryBytes":binary.stat().st_size if binary.is_file() else None,"binarySHA256":sha(binary) if binary.is_file() else None}
 entry["signature"]=command(["/usr/bin/codesign","--verify","--strict","--verbose=2",str(p)])
 if binary.is_file():entry["architectures"]=command(["/usr/bin/lipo","-archs",str(binary)])
 support.append(entry)
macho=[]
for role,p in [("host",app/"HanlinRequestFileHost"),("host-debug",app/"HanlinRequestFileHost.debug.dylib"),("whole-test",test/"HanlinScriptExtensionsTests"),("shared-original-framework",framework/"HanlinRequestFileNativeHost"),("xctest-injection",app/"Frameworks/libXCTestBundleInject.dylib")]:
 if not p.exists():macho.append({"role":role,"path":str(p),"exists":False});continue
 macho.append({"role":role,"path":str(p),"exists":True,"bytes":p.stat().st_size,"sha256":sha(p),"architectures":command(["/usr/bin/lipo","-archs",str(p)]),"linkedLibraries":command(["/usr/bin/otool","-L",str(p)])})
fixture=root/"fixture"
fm=fixture/"CONSUMER_FIXTURE_MANIFEST.json";assert sha(fm)=="db280b7704ccdbad360944a6eba610f69f8fb7a1052f83456efde3d2e67be455"
fm_rows=json.loads(fm.read_text())["files"]
resource_map=fixture/"host/OriginalResources.json"
expected=next(x for x in fm_rows if x["path"]=="host/OriginalResources.json")
assert sha(resource_map)==expected["sha256"]
resource_checks=[];expected_bundles=[]
for bundle,files in json.loads(resource_map.read_text()).items():
 source=Path(bundle);expected_bundles.append(source.name)
 for rel,expected_sha in files.items():
  original=source/rel;p=app/source.name/rel
  assert original.is_file() and not original.is_symlink() and sha(original)==expected_sha
  resource_checks.append({"path":str(p.relative_to(products)),"originalPath":str(original),"originalSHA256":expected_sha,"currentSHA256":sha(p) if p.is_file() else None,"modeExact":p.is_file() and p.stat().st_mode&0o777==original.stat().st_mode&0o777,"byteHashExact":p.is_file() and not p.is_symlink() and p.stat().st_size==original.stat().st_size and sha(p)==expected_sha})
actual_bundles=sorted(x.name for x in app.glob("*.bundle"))
maps=[]
for p in sorted(derived.glob("Build/Intermediates.noindex/**/*LinkMap*")):
 if p.is_file():maps.append({"path":str(p),"bytes":p.stat().st_size,"sha256":sha(p)})
log=root/"execution-build02/native.log";lines=log.read_text(errors="replace").splitlines()
warnings=[{"line":i+1,"text":x} for i,x in enumerate(lines) if "warning:" in x.lower()]
copy_and_sign=[{"line":i+1,"text":x} for i,x in enumerate(lines) if x.startswith("Copy ") or x.startswith("CodeSign ") or "builtin-copy " in x or "/usr/bin/codesign " in x or "SKIP_COPYING_TEST_FRAMEWORKS=" in x or "DEPLOYMENT_LOCATION=" in x]
retained=root.parent/"xcode-derived/Build/Products/Debug-iphonesimulator/PackageFrameworks/HanlinRequestFileNativeHost.framework/HanlinRequestFileNativeHost"
original_framework_sha=sha(retained)
info=plistlib.loads((app/"Info.plist").read_bytes())
report={"schema":1,"utc":datetime.datetime.now(datetime.timezone.utc).isoformat(),"owner":"/root/miniapps_share","sourceCommit":r["sourceCommit"],"sourceResultSHA256":sha(result_path),"sourceGenerationSHA256":r["buildGenerationResultSHA256"],"sourceGenerationRunUUID":json.loads((root/"execution-generate01/RESULT.json").read_text())["runUUID"],"nativeLogSHA256":sha(log),
"productRoot":str(products),"productFiles":rows,"productSymlinks":links,"fileCount":len(rows),"fileBytes":sum(x["bytes"] for x in rows),
"originalInputFrameworkSHA256":original_framework_sha,"originalInputFrameworkUnchanged":original_framework_sha=="a13b387265b4f966957bb8dcdfdbf98fe960a1be9a63e5fd6865e5b701b98a48",
"appInfo":{"CFBundleIdentifier":info.get("CFBundleIdentifier"),"CFBundleExecutable":info.get("CFBundleExecutable"),"MinimumOSVersion":info.get("MinimumOSVersion")},
"signatureVerifications":signatures,"supportFiles":support,"macho":macho,"originalResourceComparisons":resource_checks,"expectedResourceBundles":sorted(expected_bundles),"actualResourceBundles":actual_bundles,"resourceBundleSetExact":actual_bundles==sorted(expected_bundles),"linkMaps":maps,
"xctestrun":{"path":str(plist_paths[0]),"bytes":plist_paths[0].stat().st_size,"sha256":sha(plist_paths[0]),"plist":pl},
"warnings":warnings,"actualCopyAndCodeSignLogRecords":copy_and_sign,"runtimeTests":0,"sourceReviewAdaptedFromSHA256":"a3cf10da223bfd8e651ac538602351ee88e0930ee006d5d20e01909b72966471","scope":"Actual Share consumer build02 original Xcode output inspection only; no test/boot/install/manual signing. Original failed producer remains separate; static packaging is not runtime acceptance."}
out=proof/"PRODUCT-SIGNATURE-SUPPORT-REVIEW.json"
out.write_text(json.dumps(report,indent=2)+"\n")
print(json.dumps({"path":str(out),"sha256":sha(out),"productFiles":len(rows),"productBytes":sum(x["bytes"] for x in rows),"productSymlinks":len(links),
"signatures":[{"role":x["role"],"returncode":x["returncode"],"stderr":x["stderr"]} for x in signatures],
"support":[{"name":x["path"].split("/")[-1],"bytes":x["binaryBytes"],"signatureExit":x["signature"]["returncode"],"architectures":x.get("architectures",{}).get("stdout")} for x in support],
"xctestrunSHA256":sha(plist_paths[0]),"xctestrunKeys":list(pl),"targetRelevant":{k:v for k,v in target.items() if k in ["BlueprintName","TestBundlePath","TestHostPath","TestHostBundleIdentifier","IsAppHostedTestBundle","IsUITestBundle","DependentProductPaths","EnvironmentVariables","TestingEnvironmentVariables"]},
"originalResourceComparisons":resource_checks,"inputFrameworkUnchanged":report["originalInputFrameworkUnchanged"],"linkMapCount":len(maps),"warnings":warnings,"runtimeTests":0},indent=2))
