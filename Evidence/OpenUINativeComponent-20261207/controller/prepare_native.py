from pathlib import Path
import os,sys,json,hashlib,shutil,subprocess,re,datetime
root=Path("/Users/m1/builds/hanlin-openui-share-3be487f3/native-ui-attempt01")
fixture=root/"fixture";cfg=json.loads((root/"controller/RUN_CONFIG.json").read_text())
def sha(p):return hashlib.sha256(p.read_bytes()).hexdigest()
def verify_manifest():
 p=fixture/"FIXTURE_COMPLETE_MANIFEST.json";assert sha(p)==cfg["fixtureManifestSHA256"]
 for r in json.loads(p.read_text())["files"]:
  q=fixture/r["path"];assert sha(q)==r["sha256"] and q.stat().st_size==r["bytes"],r["path"]
verify_manifest()
flags=json.loads(re.search(r'let flags: \[String\] = (\[.*\])\n',(fixture/"packages/HanlinPlatform/Package.swift").read_text()).group(1))
paths=[]
for i,x in enumerate(flags):
 if x.startswith("/"):p=x
 elif x.startswith(("-I/","-F/")):p=x[2:]
 elif x.startswith("-fmodule-map-file=/"):p=x.split("=",1)[1]
 else:continue
 q=Path(p)
 if str(q).startswith(str(root)+"/"):q.mkdir(parents=True,exist_ok=True)
 else:assert q.exists(),p
 paths.append(p)
fresh=set(json.loads((fixture/"PROJECTION.json").read_text())["retainedArchive"]["freshModulesExcludedFromRetainedModules"])
cache=Path("/Users/m1/caches/managed/derived/e3550f5715301b02eaed04de/Build/Products/Release-iphonesimulator")
dest=root/"RetainedModules";dest.mkdir(exist_ok=True)
assert not list(dest.iterdir()),"Do not overwrite a prepared retained-module cut"
module_rows=[]
for d in sorted(cache.glob("*.swiftmodule")):
 if d.stem in fresh:continue
 assert d.is_dir() and not d.is_symlink()
 shutil.copytree(d,dest/d.name)
 for p in sorted(d.rglob("*")):
  if p.is_file():
   q=dest/d.name/p.relative_to(d);assert sha(p)==sha(q)
   module_rows.append({"module":d.stem,"path":str(p.relative_to(cache)),"bytes":p.stat().st_size,"sha256":sha(p)})
assert len(list(dest.glob("*.swiftmodule")))==105
assert not any((dest/(n+".swiftmodule")).exists() for n in fresh)
source=Path("/Users/m1/builds/hanlin-miniapp-share-tests-3be487f3/system-shortcuts-routing-1900eb22-attempt01/CachedOriginalDependencies.a")
assert sha(source)=="c4de7f32ffc1a134660f619ec159930a61ef5c621abc9621b881f122f8217e79"
def objects(path):
 data=path.read_bytes();assert data[:8]==b"!<arch>\n";i=8;out={}
 while i<len(data):
  h=data[i:i+60];assert h[58:60]==b"\x60\n";size=int(h[48:58]);body=data[i+60:i+60+size];n=h[:16].decode().strip()
  if n.startswith("#1/"):
   count=int(n[3:]);name=body[:count].rstrip(b"\0").decode();body=body[count:]
  else:name=n.rstrip("/")
  if name.endswith(".o"):assert name not in out;out[name]={"bytes":len(body),"sha256":hashlib.sha256(body).hexdigest()}
  i+=60+size+(size%2)
 return out
original=objects(source);assert len(original)==117
archive=root/"RetainedOriginalDependencies-113.a";assert not archive.exists();shutil.copy2(source,archive)
remove=["HanlinScriptContracts.o","HanlinScriptCompiler.o","HanlinPresentationKit.o","HanlinRichUI.o"]
subprocess.run(["/usr/bin/ar","-d",str(archive),*remove],check=True,timeout=15)
subprocess.run(["/usr/bin/ranlib",str(archive)],check=True,timeout=15)
kept=objects(archive);assert len(kept)==113 and set(kept)==set(original)-set(remove)
assert all(v==original[k] for k,v in kept.items())
assert not any((name+".o") in kept for name in fresh)
resources=json.loads((fixture/"host/OriginalResources.json").read_text())
for directory,entries in resources.items():
 for name,expected in entries.items():assert sha(Path(directory)/name)==expected,(directory,name)
verify_manifest()
out={"utc":datetime.datetime.now(datetime.timezone.utc).isoformat(),"status":"ORIGINAL_INPUTS_PREPARED_NO_COMPILER","sourceCommit":cfg["sourceCommit"],"fixtureManifestSHA256":cfg["fixtureManifestSHA256"],"foreignMutations":0,"moduleFileHashes":module_rows,"moduleCount":105,"originalArchiveSHA256":sha(source),"retainedArchiveSHA256":sha(archive),"retainedObjects":kept,"removedObjects":remove,"activeLookupPaths":paths,"originalResourceManifestSHA256":sha(fixture/"host/OriginalResources.json"),"nativeTestsExecuted":0}
(root/"PREPARED_INPUTS.json").write_text(json.dumps(out,indent=2)+"\n")
print(json.dumps({k:v for k,v in out.items() if k not in {"moduleFileHashes","retainedObjects","activeLookupPaths"}}),flush=True)
