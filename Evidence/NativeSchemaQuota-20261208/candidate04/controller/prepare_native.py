from pathlib import Path
import json,hashlib,re,datetime,struct,shutil,subprocess,stat
root=Path("/Users/m1/builds/hanlin-schema-quota-e16e1618-3be487f3/native-attempt01")
fixture=root/"fixture";cfg=json.loads((root/"controller/RUN_CONFIG.json").read_text())
old=Path("/Users/m1/builds/hanlin-openui-share-3be487f3/native-ui-attempt01")
def sha(path):
 digest=hashlib.sha256()
 with Path(path).open("rb") as f:
  for block in iter(lambda:f.read(1024*1024),b""):digest.update(block)
 return digest.hexdigest()
def verify():
 assert sha(fixture/"FIXTURE_COMPLETE_MANIFEST.json")==cfg["fixtureManifestSHA256"]
 for row in json.loads((fixture/"FIXTURE_COMPLETE_MANIFEST.json").read_text())["files"]:
  p=fixture/row["path"]
  assert p.is_relative_to(fixture) and ".." not in p.parts and p.is_file() and not p.is_symlink(),row["path"]
  assert stat.S_IMODE(p.stat().st_mode)==int(row["mode"],8),row["path"]
  assert sha(p)==row["sha256"] and p.stat().st_size==row["bytes"],row["path"]
verify()
prior=old/"PREPARED_INPUTS.json"
assert sha(prior)=="459d7df9bc5f5fcd1ab40cffb1937677f1b9556831fce16190c82ede6e90eadb"
previous=json.loads(prior.read_text())
projection=json.loads((fixture/"PROJECTION.json").read_text())
fresh=set(projection["freshWholeTargets"])
retained_source=old/"RetainedModules"
retained=root/"RetainedModules"
retained.mkdir(exist_ok=False)
assert not any((retained/(name+".swiftmodule")).exists() for name in fresh)
module_rows=[];excluded_module_rows=[]
for row in previous["moduleFileHashes"]:
 p=Path(row["path"])
 if not p.is_absolute():p=retained_source/p
 assert p.is_relative_to(retained_source) and ".." not in p.parts
 assert p.is_file() and not p.is_symlink() and p.stat().st_size==row["bytes"] and sha(p)==row["sha256"],row["path"]
 relative=p.relative_to(retained_source)
 module=relative.parts[0].removesuffix(".swiftmodule")
 if module in fresh:
  excluded_module_rows.append({"module":module,"producerPath":str(p),"bytes":row["bytes"],"sha256":row["sha256"]})
  continue
 destination=retained/relative
 assert destination.is_relative_to(retained) and not destination.exists()
 destination.parent.mkdir(parents=True,exist_ok=True);shutil.copy2(p,destination)
 assert sha(destination)==row["sha256"]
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
 assert destination.is_relative_to(root) and ".." not in destination.parts and not destination.exists()
 assert row.get("module") not in fresh
 destination.parent.mkdir(parents=True,exist_ok=True);shutil.copy2(source,destination)
 assert destination.stat().st_size==row["bytes"] and sha(destination)==row["sha256"]
 copied={"path":str(destination),"producerPath":str(source),"bytes":row["bytes"],"sha256":row["sha256"],"kind":row["kind"]}
 reused_rows.append(copied)
 if row["kind"]=="originalWholeTargetModule":module_rows.append(copied)
assert not any((retained/(name+".swiftmodule")).exists() for name in fresh)
def objects(path):
 out={}
 with path.open("rb") as f:
  assert f.read(8)==b"!<arch>\n"
  while True:
   h=f.read(60)
   if not h:break
   assert len(h)==60 and h[58:60]==b"\x60\n"
   size=int(h[48:58]);assert size>=0
   name=h[:16].decode().strip();start=f.tell()
   if name.startswith("#1/"):
    count=int(name[3:]);assert 0<=count<=size
    name=f.read(count).rstrip(b"\0").decode();remaining=size-count
   else:name=name.rstrip("/");remaining=size
   if name.endswith(".o"):
    assert name not in out
    digest=hashlib.sha256();length=remaining
    while remaining:
     block=f.read(min(remaining,1024*1024));assert block
     digest.update(block);remaining-=len(block)
    out[name]={"bytes":length,"sha256":digest.hexdigest()}
   f.seek(start+size+(size%2))
 return out
archive_spec=projection["retainedArchive"]
source=Path(archive_spec["sourcePath"])
assert source.is_file() and not source.is_symlink()
assert sha(source)==archive_spec["sourceSHA256"]
original=objects(source)
assert len(original)==113 and original==previous["retainedObjects"]
remove=archive_spec["remove"]
assert remove==["HanlinMiniAppCore.o"] and all(name in original for name in remove)
archive=Path(archive_spec["path"])
assert archive.parent==root and not archive.exists()
shutil.copy2(source,archive)
# Same original archive projection operations as prepare_native.py 8d3a1e0c.
subprocess.run(["/usr/bin/ar","-d",str(archive),*remove],check=True,timeout=15)
subprocess.run(["/usr/bin/ranlib",str(archive)],check=True,timeout=15)
kept=objects(archive)
assert len(kept)==112 and set(kept)==set(original)-set(remove)
assert all(value==original[name] for name,value in kept.items())
assert sha(source)==archive_spec["sourceSHA256"],"Original 113-member archive changed"
assert not any(name+".o" in kept for name in fresh | set(reuse["unchangedSourceTrees"]))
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
source_manifest=json.loads((fixture/"SOURCE_MANIFEST.json").read_text())
source_swift=[row for row in source_manifest["sourceFiles"] if row["path"].endswith(".swift")]
whole_tests=[row for row in source_swift if row["path"].startswith("tests/")]
module_count=len(list(retained.glob("*.swiftmodule")))
assert set(row["module"] for row in excluded_module_rows)=={"HanlinMiniAppCore"}
assert len(whole_tests)==3 and source_manifest["freshOriginalSwiftFiles"]==104
out={"utc":datetime.datetime.now(datetime.timezone.utc).isoformat(),"status":"EXACT_SOURCE_AND_CACHED_INPUTS_PREPARED_NO_NATIVE_COMPILER","sourceCommit":cfg["sourceCommit"],"fixtureManifestSHA256":cfg["fixtureManifestSHA256"],"freshOriginalSwiftFiles":source_manifest["freshOriginalSwiftFiles"],"sourceOriginalSwiftFilesPresent":len(source_swift),"reusedWholeTargets":list(reuse["unchangedSourceTrees"]),"reusedInputFiles":reused_rows,"moduleFileHashes":module_rows,"moduleCount":module_count,"excludedFreshModuleFiles":excluded_module_rows,"originalArchive":archive_spec,"removedObjects":remove,"retainedArchive":{"path":str(archive),"bytes":archive.stat().st_size,"sha256":sha(archive)},"retainedObjects":kept,"originalResourceFiles":resource_rows,"activeLookupPaths":paths,"originalCacheMutations":0,"nativeTestsExecuted":0}
assert not (root/"PREPARED_INPUTS.json").exists()
(root/"PREPARED_INPUTS.json").write_text(json.dumps(out,indent=2)+"\n")
print(json.dumps({k:v for k,v in out.items() if k not in {"moduleFileHashes","retainedObjects","originalResourceFiles","activeLookupPaths"}}),flush=True)
