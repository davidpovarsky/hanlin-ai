from pathlib import Path
import sys,json,hashlib,base64,gzip,os,shutil,datetime
root=Path("/Users/m1/builds/hanlin-rich-state-7e906-3be487f3/native-reuse-attempt01")
raw=base64.b64decode(sys.argv[1],validate=True)
assert hashlib.sha256(raw).hexdigest()=="747327d85df2014511f1577eac606e5bb9453787099a6a275bcb24b4f3918275"
data=gzip.decompress(raw);assert len(data)==117057
packet=json.loads(data);assert len(packet["fileManifest"])==10
def sha(path):
 digest=hashlib.sha256()
 with Path(path).open("rb") as stream:
  for block in iter(lambda:stream.read(1024*1024),b""):digest.update(block)
 return digest.hexdigest()
for row in packet["fileManifest"]:
 b=packet["files"][row["path"]].encode()
 assert len(b)==row["bytes"] and hashlib.sha256(b).hexdigest()==row["sha256"]
 rel=Path(row["path"]);assert not rel.is_absolute() and ".." not in rel.parts
assert not (root/"fixture-lookup02").exists() and not (root/"controller-lookup02").exists()
old=root/"fixture";new=root/"fixture-lookup02"
fences={"PREPARED_INPUTS.json":"936e1a7b0c5ec15e46007dddb25a99cd4ac1258b9a82167f66e44068eb9d64e5","PREPARED_CONSUMER_BINDING.json":"b2c43d7ab297b248f75d4f6ea95f8ffff9a7b3bd4ed3e9f6ab2aaf38c55fef50","fixture/FIXTURE_COMPLETE_MANIFEST.json":"a83a8c5f0e8b83357ba5696f49aed8e0c53579a702ac7af09c7c10cc31439933","fixture/host/HanlinRichStateLab.xcodeproj/project.pbxproj":"1404e3c264c4d4d8fd338ae578c179c1ca2223545f814b5b98abc1a7aceb9806"}
for rel,h in fences.items():assert sha(root/rel)==h,rel
original=json.loads((old/"FIXTURE_COMPLETE_MANIFEST.json").read_text())
assert len(original["files"])==175
for row in original["files"]:
 p=old/row["path"];assert p.resolve().is_relative_to(old)
 assert p.stat().st_size==row["bytes"] and sha(p)==row["sha256"],row["path"]
prepared=json.loads((root/"PREPARED_INPUTS.json").read_text());assert len(prepared["reusedInputFiles"])==57
for row in prepared["reusedInputFiles"]:
 for key in ["path","producerPath"]:
  p=Path(row[key]);assert p.stat().st_size==row["bytes"] and sha(p)==row["sha256"],str(p)
lookup=json.loads(packet["files"]["controller-lookup02/LOOKUP_EXPECTED.json"])
header_count=0
for dependency in lookup["dependencies"]:
 base=Path(dependency["root"])
 for row in dependency["files"]:
  p=base/row["path"];assert p.stat().st_size==row["bytes"] and sha(p)==row["sha256"],str(p)
  header_count+=1
 current={str(p.relative_to(base)) for scope in dependency["scopes"] for p in (base/scope).rglob("*") if p.is_file()}
 assert current=={row["path"] for row in dependency["files"]}
assert header_count==80
for row in lookup["paths"]:
 p=Path(row["path"]);assert p.is_file() if row["kind"]=="file" else p.is_dir()
new_manifest=json.loads(packet["files"]["fixture-lookup02/FIXTURE_COMPLETE_MANIFEST.json"])
old_rows={x["path"]:x for x in original["files"]};new_rows={x["path"]:x for x in new_manifest["files"]}
assert set(old_rows)==set(new_rows)
assert [k for k in old_rows if old_rows[k]!=new_rows[k]]==["host/project.yml"]
# Copy only the closed original source fixture; reused96MB products remain in place and unchanged.
new.mkdir()
for row in original["files"]:
 src=old/row["path"];dst=new/row["path"];dst.parent.mkdir(parents=True,exist_ok=True);shutil.copy2(src,dst)
for rel,text in packet["files"].items():
 p=root/rel;p.parent.mkdir(parents=True,exist_ok=True)
 if p.exists():assert rel=="fixture-lookup02/host/project.yml"
 p.write_text(text)
for row in new_manifest["files"]:
 p=new/row["path"];assert p.stat().st_size==row["bytes"] and sha(p)==row["sha256"],row["path"]
for row in packet["fileManifest"]:assert sha(root/row["path"])==row["sha256"],row["path"]
for rel,h in fences.items():assert sha(root/rel)==h,rel
proposal=json.loads(packet["files"]["LOOKUP02-BINDING-PROPOSAL.json"])
binding=dict(proposal,status="EXACT_LOOKUP_SUCCESSOR_MATERIALIZED_NO_GENERATION",materializedAtUTC=datetime.datetime.now(datetime.timezone.utc).isoformat(),lookupHeaderFilesActuallyReverified=80,reusedProductFilesActuallyReverified=57,newProductCopies=0,originalFences=fences,sourcePacketSHA256="747327d85df2014511f1577eac606e5bb9453787099a6a275bcb24b4f3918275")
p=root/"PREPARED_LOOKUP02_BINDING.json";assert not p.exists();p.write_text(json.dumps(binding,indent=2)+"\n")
receipt={"atUTC":binding["materializedAtUTC"],"sourceCommit":binding["sourceCommit"],"sourcePacketSHA256":"747327d85df2014511f1577eac606e5bb9453787099a6a275bcb24b4f3918275","newFixturePath":str(new),"newFixtureManifestSHA256":sha(new/"FIXTURE_COMPLETE_MANIFEST.json"),"originalSourceManifestSHA256":sha(new/"SOURCE_MANIFEST.json"),"bindingPath":str(p),"bindingSHA256":sha(p),"reusedProductsRecopied":0,"productFilesReverified":57,"headerFilesReverified":80,"controllerFiles":packet["fileManifest"],"nativeCompilerInvocations":0,"deviceActions":0}
p=root/"LOOKUP02-MATERIALIZATION.json";assert not p.exists();p.write_text(json.dumps(receipt,indent=2)+"\n")
print(json.dumps({"receiptPath":str(p),"receiptSHA256":sha(p),"bindingSHA256":receipt["bindingSHA256"],"sourceFiles":175,"productsUnchanged":57,"headersVerified":80,"nativeCompilerInvocations":0,"deviceActions":0}))
