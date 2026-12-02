from pathlib import Path
import datetime,hashlib,json,subprocess,sys,tarfile,traceback
ROOT=Path(__file__).resolve().parent
meta=json.loads((ROOT/"archive-input.json").read_text())
index=json.loads((ROOT/"archive-members.json").read_text())
bundle=ROOT/meta["bundle"]
helper=Path("/Users/m1/.local/bin/archive-object.py")
def sha(p):return hashlib.sha256(p.read_bytes()).hexdigest()
state={"status":"RUNNING","sourceSHA":index["sourceSHA"],"authoritySHA256":index["authoritySHA256"],"startedAt":datetime.datetime.now(datetime.timezone.utc).isoformat(),"phases":[]}
def save():(ROOT/"archive-status.json").write_text(json.dumps(state,indent=2)+"\n")
def invoke(label,args,timeout=240):
 state["activePhase"]=label;save()
 r=subprocess.run([sys.executable,str(helper),*args],text=True,capture_output=True,timeout=timeout)
 (ROOT/(label+".stdout.log")).write_text(r.stdout);(ROOT/(label+".stderr.log")).write_text(r.stderr)
 state["phases"].append({"name":label,"exitCode":r.returncode});save()
 if r.returncode!=0:raise RuntimeError(label+" returned "+str(r.returncode)+"; exact owned logs retained")
 return json.loads(r.stdout)
save()
try:
 assert sha(bundle)==meta["sha256"] and bundle.stat().st_size==meta["bytes"]
 assert not (ROOT/"ARCHIVE-RECEIPT.json").exists()
 invoke("helper-status",["status"],60)
 put=invoke("archive-put",["put","--category","evidence","--subpath",meta["subpath"],"--source",str(bundle)])
 assert put.get("status")=="VERIFIED_OFFLOAD_OK"
 assert put.get("sha256")==meta["sha256"] and put.get("bytes")==meta["bytes"]
 logical="evidence/"+meta["subpath"]+"/"+bundle.name
 restore=ROOT/"restore-verification";assert not restore.exists();restore.mkdir()
 restored=restore/bundle.name
 got=invoke("archive-get",["get","--remote",logical,"--sha256",meta["sha256"],"--dest",str(restored)])
 assert got.get("status")=="VERIFIED_RESTORE_OK"
 assert sha(restored)==meta["sha256"] and restored.stat().st_size==meta["bytes"]
 with tarfile.open(restored,"r:gz") as tar:
  members={m.name:m for m in tar.getmembers() if m.isfile()}
  assert set(members)==set(f["path"] for f in index["files"])|{"terminal-members.json"}
  for f in index["files"]:
   data=tar.extractfile(members[f["path"]]).read()
   assert len(data)==f["bytes"] and hashlib.sha256(data).hexdigest()==f["sha256"],f["path"]
   assert members[f["path"]].mode==f["mode"] and members[f["path"]].mtime==f["mtime"],f["path"]
 receipt={"status":"VERIFIED_OFFLOAD_AND_RESTORE_OK","at":datetime.datetime.now(datetime.timezone.utc).isoformat(),"sourceSHA":index["sourceSHA"],"scope":"Genuine original SwiftPM root dump only for selected16; original unchanged selected14 generator+check and root dump. Original pure install/native helper outputs. Full AI_Hanlin target equality,10 locks unchanged, no resolver/native preparation/build/tests/installer invocation. Prospective Maktabah541e profile, not d2 installation.","bytes":meta["bytes"],"sha256":meta["sha256"],"encryptedRemote":"dev_archive_crypt:"+logical,"offloadReceipt":put,"restoreReceipt":got,"verifiedPayloadMembers":len(index["files"]),"verifiedArchiveMembers":len(index["files"])+1,"archiveHelperSHA256":sha(helper),"localDeleted":False,"cleanupRequired":False,"retention":"Retain original failed launcher and observer attempts, final raw SwiftPM descriptions, original pure helper outputs, original source/lock identity and generated outputs. No native or installer acceptance."}
 (ROOT/"ARCHIVE-RECEIPT.json").write_text(json.dumps(receipt,indent=2)+"\n")
 state["status"]="VERIFIED_OFFLOAD_AND_RESTORE_OK";state["receiptSHA256"]=sha(ROOT/"ARCHIVE-RECEIPT.json")
except Exception as e:
 state["status"]="BLOCKED";state["error"]=type(e).__name__+": "+str(e)
 (ROOT/"failure.log").write_text(traceback.format_exc())
finally:
 state.pop("activePhase",None);state["finishedAt"]=datetime.datetime.now(datetime.timezone.utc).isoformat();save();print(json.dumps(state),flush=True)
sys.exit(0 if state["status"]=="VERIFIED_OFFLOAD_AND_RESTORE_OK" else 1)
