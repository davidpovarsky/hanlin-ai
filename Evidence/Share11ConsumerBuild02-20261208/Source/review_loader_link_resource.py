from pathlib import Path
import json,hashlib,subprocess,datetime,re
root=Path("/Users/m1/builds/hanlin-request-file-af437518-3be487f3/native-reuse-attempt01/consumer-framework02")
D=root/"build02-product-review";review_path=D/"PRODUCT-SIGNATURE-SUPPORT-REVIEW.json"
def sha(p):
 h=hashlib.sha256()
 with p.open("rb") as f:
  for b in iter(lambda:f.read(1024*1024),b""):h.update(b)
 return h.hexdigest()
assert sha(review_path)=="221edb2346120e3d15c3760c4b9b0e8a16e63b7a032be05a5054a6e71b4304ba"
r=json.loads(review_path.read_text());products=Path(r["productRoot"]);app=products/"Debug-iphonesimulator/HanlinRequestFileHost.app"
prefix=app.relative_to(products).as_posix()+"/"
app_rows=[]
for row in r["productFiles"]:
 p=products/row["path"];assert p.is_file() and not p.is_symlink() and sha(p)==row["sha256"] and p.stat().st_size==row["bytes"] and p.stat().st_mode&0o777==row["mode"]
 if row["path"].startswith(prefix):app_rows.append(dict(row,path=row["path"][len(prefix):]))
assert {p.relative_to(app).as_posix() for p in app.rglob("*") if p.is_file()}=={row["path"] for row in app_rows}
runtime={"schema":1,"owner":"/root/miniapps_share","sourceCommit":r["sourceCommit"],"bundleIdentifier":r["appInfo"]["CFBundleIdentifier"],"binaryRelativePath":"HanlinRequestFileHost","appPath":str(app),"files":app_rows,"sourceBuildResultSHA256":r["sourceResultSHA256"],"sourceProductReviewSHA256":sha(review_path),"sourceSupportProvenanceSHA256":sha(D/"APPLE-SUPPORT-COPY-PROVENANCE.json"),"originalProducerXctestrunSHA256":r["xctestrun"]["sha256"],"generationSHA256":r["sourceGenerationSHA256"],"runtimeAdmitted":False}
runtime_path=D/"RUNTIME-APP-MANIFEST.json"
with runtime_path.open("x") as f:f.write(json.dumps(runtime,indent=2)+"\n")
binaries={x["path"] for x in r["macho"] if x["exists"]}|{str(products/x["binary"]) for x in r["supportFiles"]}
loads=[]
for path in sorted(binaries):
 q=subprocess.run(["/usr/bin/otool","-arch","arm64","-l",path],capture_output=True,text=True,timeout=5);assert q.returncode==0,q.stderr
 commands=[]
 for block in re.split(r"\nLoad command [0-9]+\n",q.stdout)[1:]:
  cmd=re.search(r"^\s*cmd (LC_[A-Z_]+)\s*$",block,re.M)
  if not cmd:continue
  if cmd[1] in {"LC_LOAD_DYLIB","LC_LOAD_WEAK_DYLIB","LC_REEXPORT_DYLIB","LC_ID_DYLIB","LC_RPATH","LC_UUID","LC_BUILD_VERSION"}:
   commands.append({"cmd":cmd[1],"raw":block.strip()})
 loads.append({"binary":path,"sha256":sha(Path(path)),"argv":q.args,"commands":commands})
own_loads={}
for role in ["host","host-debug","whole-test"]:
 path=next(x["path"] for x in r["macho"] if x["role"]==role)
 record=next(x for x in loads if x["binary"]==path)
 own_loads[role]=[x["raw"] for x in record["commands"] if x["cmd"]=="LC_LOAD_DYLIB" and "HanlinRequestFileNativeHost.framework/HanlinRequestFileNativeHost" in x["raw"]]
maps=[]
for item in r["linkMaps"]:
 p=Path(item["path"]);assert sha(p)==item["sha256"]
 text=p.read_text()
 body=text.split("# Object files:\n",1)[1].split("# Sections:",1)[0]
 objs=[line for line in body.splitlines() if line.strip()]
 forbidden=[line for line in objs if "RetainedOriginalDependencies" in line or ("ReusedOriginalTargets" in line or "ReusedOriginalObjects" in line) or re.search(r"(HanlinPlatformContracts|HanlinScriptContracts|HanlinScriptCompiler|HanlinScriptStore|HanlinScriptExtensions|HanlinMiniAppCore|HanlinLegacyWidgetStoreFixture)\.o\b",line)]
 maps.append({**item,"objectFiles":objs,"duplicatedOriginalTargetOrArchiveObjects":forbidden})
uuids=[]
for kind,path in [("originalInput",root.parent/"xcode-derived/Build/Products/Debug-iphonesimulator/PackageFrameworks/HanlinRequestFileNativeHost.framework/HanlinRequestFileNativeHost"),("signedCopy",app/"Frameworks/HanlinRequestFileNativeHost.framework/HanlinRequestFileNativeHost")]:
 q=subprocess.run(["/usr/bin/dwarfdump","--uuid",str(path)],capture_output=True,text=True,timeout=5)
 uuids.append({"kind":kind,"path":str(path),"returncode":q.returncode,"stdout":q.stdout,"stderr":q.stderr})
# These are static candidates only. Actual dyld image identity remains required from the original app at runtime.
candidates=[]
for entry in loads:
 for command in entry["commands"]:
  if command["cmd"] not in {"LC_LOAD_DYLIB","LC_LOAD_WEAK_DYLIB","LC_REEXPORT_DYLIB"}:continue
  match=re.search(r"^\s*name (.+) \(offset [0-9]+\)",command["raw"],re.M)
  if not match:continue
  name=match[1]
  if not name.startswith("@"):continue
  suffix=name.removeprefix("@rpath/")
  possible=[app/suffix,app/"Frameworks"/suffix,products/"Debug-iphonesimulator"/suffix] if name.startswith("@rpath/") else []
  if name.startswith("@loader_path/"):possible=[Path(entry["binary"]).parent/name[len("@loader_path/"):]]
  if name.startswith("@executable_path/"):possible=[app/name[len("@executable_path/"):]]
  actual=[str(x.resolve()) for x in possible if x.is_file()]
  candidates.append({"loader":entry["binary"],"installName":name,"command":command["cmd"],"existingProductCandidates":actual,"runtimeResolution":"NOT_OBSERVED"})
report={"schema":1,"utc":datetime.datetime.now(datetime.timezone.utc).isoformat(),"owner":"/root/miniapps_share","sourceCommit":r["sourceCommit"],"productReviewSHA256":sha(review_path),"runtimeManifestPath":str(runtime_path),"runtimeManifestSHA256":sha(runtime_path),"runtimeAppFiles":len(app_rows),"runtimeAppBytes":sum(x["bytes"] for x in app_rows),"currentProductBytesModesExact":True,
"linkMaps":maps,"ownSharedFrameworkLoadCommands":own_loads,"imageCommands":loads,"originalInputAndSignedCopyUUIDs":uuids,"nonSystemStaticCandidates":candidates,
"allStrongNonSystemDependenciesHaveProductCandidate":all(x["existingProductCandidates"] or x["command"]=="LC_LOAD_WEAK_DYLIB" for x in candidates),
"runtimeSingleImageProof":"NOT_RUN; original app-written type/dladdr record remains required","runtimeTests":0}
out=D/"LOADER-LINK-RESOURCE-REVIEW.json"
with out.open("x") as f:f.write(json.dumps(report,indent=2)+"\n")
print(json.dumps({"path":str(out),"sha256":sha(out),"runtimeManifest":str(runtime_path),"runtimeManifestSHA256":sha(runtime_path),"runtimeAppFiles":len(app_rows),"runtimeAppBytes":report["runtimeAppBytes"],"ownFrameworkLoadCount":{k:len(v) for k,v in own_loads.items()},"linkMaps":[{"path":x["path"],"objects":len(x["objectFiles"]),"forbidden":x["duplicatedOriginalTargetOrArchiveObjects"]} for x in maps],"unresolvedNonSystemCandidates":[x for x in candidates if not x["existingProductCandidates"]],"inputOutputUUIDs":uuids,"runtimeTests":0},indent=2))
