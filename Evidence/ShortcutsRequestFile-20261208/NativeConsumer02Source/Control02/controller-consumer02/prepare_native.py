from pathlib import Path
import json,hashlib,re,datetime,struct,shutil,stat
root=Path("/Users/m1/builds/hanlin-request-file-af437518-3be487f3/native-reuse-attempt01")
fixture=root/"fixture";cfg=json.loads((root/"controller-metadata04-generation01/RUN_CONFIG.json").read_text())
old=Path("/Users/m1/builds/hanlin-openui-share-3be487f3/native-ui-attempt01")
def sha(path):
 digest=hashlib.sha256()
 with Path(path).open("rb") as f:
  for block in iter(lambda:f.read(1024*1024),b""):digest.update(block)
 return digest.hexdigest()
def verify():
 assert sha(fixture/"FIXTURE_COMPLETE_MANIFEST.json")==cfg["fixtureManifestSHA256"]
 for row in json.loads((fixture/"FIXTURE_COMPLETE_MANIFEST.json").read_text())["files"]:
  p=fixture/row["path"];assert sha(p)==row["sha256"] and p.stat().st_size==row["bytes"],row["path"]
verify()
prior=old/"PREPARED_INPUTS.json"
assert sha(prior)=="459d7df9bc5f5fcd1ab40cffb1937677f1b9556831fce16190c82ede6e90eadb"
previous=json.loads(prior.read_text())
projection=json.loads((fixture/"PROJECTION.json").read_text())
fresh=set(projection["freshWholeTargets"])
retained_source=old/"RetainedModules"
retained=root/"RetainedModules"
resume=cfg["preparationResumeFrom"]
prior_failure=root/resume["path"]
assert sha(prior_failure)==resume["sha256"],"Prior preparation receipt changed"
failure=json.loads(prior_failure.read_text())
assert failure["sourceCommit"]==cfg["sourceCommit"] and failure["phase"]=="prepare"
assert failure["fixtureManifestSHA256"]==resume["fixtureManifestSHA256"]
assert failure["status"]=="PHASE_FAILED_OR_BLOCKED" and failure["originalSourceUnchanged"] is True
assert failure["guardianResult"]["finalGroupState"]=="ABSENT_ESRCH" and failure["ownGroupObserved"]=="ABSENT_ESRCH"
assert not (root/"PREPARED_INPUTS.json").exists()
reuse=json.loads((fixture/"provenance/REUSED_ORIGINAL_TARGETS.json").read_text())
expected_destinations={root/row["destination"] for row in reuse["files"]}
for row in previous["moduleFileHashes"]:
 source_path=Path(row["path"])
 if not source_path.is_absolute():source_path=retained_source/source_path
 assert source_path.is_relative_to(retained_source) and ".." not in source_path.parts
 expected_destinations.add(retained/source_path.relative_to(retained_source))
for directory in [retained,root/"ReusedOriginalTargets",root/"ReusedOriginalResources"]:
 if directory.exists():
  assert directory.is_dir() and not directory.is_symlink() and directory.resolve()==directory
  for path in directory.rglob("*"):
   assert not path.is_symlink(),str(path)
   if path.is_file():assert path in expected_destinations,("Unexpected partial file",str(path))
retained.mkdir(exist_ok=True)
copy_actions=[]
def copy_exact(source,destination,size,digest):
 assert source.is_file() and not source.is_symlink()
 assert source.stat().st_size==size and sha(source)==digest,str(source)
 if destination.exists():
  assert destination.is_file() and not destination.is_symlink()
  assert destination.stat().st_size==size and sha(destination)==digest,str(destination)
  assert stat.S_IMODE(destination.stat().st_mode)==stat.S_IMODE(source.stat().st_mode),str(destination)
  action="REUSED_EXISTING_IDENTICAL"
 else:
  destination.parent.mkdir(parents=True,exist_ok=True)
  shutil.copy2(source,destination)
  assert destination.stat().st_size==size and sha(destination)==digest,str(destination)
  action="COPIED_NEW"
 copy_actions.append({"path":str(destination),"sha256":digest,"action":action})
assert not any((retained/(name+".swiftmodule")).exists() for name in fresh)
module_rows=[]
for row in previous["moduleFileHashes"]:
 p=Path(row["path"])
 if not p.is_absolute():p=retained_source/p
 assert p.is_relative_to(retained_source) and ".." not in p.parts
 assert p.is_file() and p.stat().st_size==row["bytes"] and sha(p)==row["sha256"],row["path"]
 destination=retained/p.relative_to(retained_source)
 assert destination.is_relative_to(retained)
 copy_exact(p,destination,row["bytes"],row["sha256"])
 module_rows.append({"path":str(destination),"bytes":row["bytes"],"sha256":row["sha256"]})
reuse=json.loads((fixture/"provenance/REUSED_ORIGINAL_TARGETS.json").read_text())
assert reuse["consumerSource"]==cfg["sourceCommit"]
producer=Path(reuse["producerRoot"])
for proof in reuse["producerProofs"]:assert sha(producer/proof["path"])==proof["sha256"],proof["path"]
reused_rows=[]
for row in reuse["files"]:
 source=Path(row["producerPath"])
 assert source.is_relative_to(producer)
 assert source.stat().st_size==row["bytes"] and sha(source)==row["sha256"],str(source)
 destination=root/row["destination"]
 assert destination.is_relative_to(root) and ".." not in destination.parts
 assert row.get("module")!="HanlinScriptExtensions"
 copy_exact(source,destination,row["bytes"],row["sha256"])
 copied={"path":str(destination),"producerPath":str(source),"bytes":row["bytes"],"sha256":row["sha256"],"kind":row["kind"]}
 reused_rows.append(copied)
 if row["kind"]=="originalWholeTargetModule":module_rows.append(copied)
assert not (retained/"HanlinScriptExtensions.swiftmodule").exists()
archive=Path(projection["retainedArchive"]["path"])
assert sha(archive)==projection["retainedArchive"]["sha256"]
objects={}
with archive.open("rb") as f:
 assert f.read(8)==b"!<arch>\n"
 while True:
  h=f.read(60)
  if not h:break
  assert len(h)==60 and h[58:60]==b"\x60\n"
  size=int(h[48:58]);name=h[:16].decode().strip();start=f.tell()
  if name.startswith("#1/"):
   count=int(name[3:]);name=f.read(count).rstrip(b"\0").decode();remaining=size-count
  else:name=name.rstrip("/");remaining=size
  if name.endswith(".o"):
   assert name not in objects
   digest=hashlib.sha256();length=remaining
   while remaining:
    block=f.read(min(remaining,1024*1024));assert block
    digest.update(block);remaining-=len(block)
   objects[name]={"bytes":length,"sha256":digest.hexdigest()}
  f.seek(start+size+(size%2))
assert len(objects)==113 and objects==previous["retainedObjects"]
assert not any(name+".o" in objects for name in fresh | set(reuse["unchangedSourceTrees"]))
flags=json.loads(re.search(r"let flags: \[String\] = (\[.*\])\n",(fixture/"packages/HanlinPlatform/Package.swift").read_text()).group(1))
future={root/"module-cache",root/"clang-module-cache",root/"xcode-derived/Build/Products/Debug-iphonesimulator",retained}
paths=[]
for item in flags:
 if item.startswith("/"):p=Path(item)
 elif item.startswith(("-I/","-F/")):p=Path(item[2:])
 elif item.startswith("-fmodule-map-file=/"):p=Path(item.split("=",1)[1])
 else:continue
 if p in future:p.mkdir(parents=True,exist_ok=True)
 else:assert p.exists(),str(p)
 if p.is_relative_to(root):assert p in future,"Unexpected own future lookup path; never create a modulemap as a directory"
 paths.append(str(p))
framework_roots=[]
for index,item in enumerate(flags):
 if item=="-F":framework_roots.append(Path(flags[index+1]))
 elif item.startswith("-F/"):framework_roots.append(Path(item[2:]))
for directory in framework_roots:
 for name in fresh | set(reuse["unchangedSourceTrees"]):
  assert not (directory/(name+".framework")/"Modules"/(name+".swiftmodule")).exists(),str(directory/name)
resource_rows=[]
for directory,entries in json.loads((fixture/"host/OriginalResources.json").read_text()).items():
 for name,expected in entries.items():
  path=Path(directory)/name;assert sha(path)==expected
  resource_rows.append({"path":str(path),"bytes":path.stat().st_size,"sha256":expected})
verify()
assert len(reused_rows)==32
out={"sourceManifestSHA256":cfg["sourceManifestSHA256"],"producerSourceCommit":cfg["producerSourceCommit"],"preparationResumeFrom":resume,"copyActions":copy_actions,"utc":datetime.datetime.now(datetime.timezone.utc).isoformat(),"status":"EXACT_SOURCE_AND_CACHED_INPUTS_PREPARED_NO_NATIVE_COMPILER","sourceCommit":cfg["sourceCommit"],"fixtureManifestSHA256":cfg["fixtureManifestSHA256"],"freshOriginalSwiftFiles":87,"sourceOriginalSwiftFilesPresent":147,"reusedWholeTargets":list(reuse["unchangedSourceTrees"]),"reusedInputFiles":reused_rows,"moduleFileHashes":module_rows,"moduleCount":previous["moduleCount"]+len(reuse["unchangedSourceTrees"]),"retainedArchive":{"path":str(archive),"bytes":archive.stat().st_size,"sha256":sha(archive)},"retainedObjects":objects,"originalResourceFiles":resource_rows,"activeLookupPaths":paths,"originalCacheMutations":0,"nativeTestsExecuted":0}
assert not (root/"PREPARED_INPUTS.json").exists()
(root/"PREPARED_INPUTS.json").write_text(json.dumps(out,indent=2)+"\n")
print(json.dumps({k:v for k,v in out.items() if k not in {"moduleFileHashes","retainedObjects","originalResourceFiles","activeLookupPaths"}}),flush=True)
