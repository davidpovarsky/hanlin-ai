from pathlib import Path
import base64,gzip,hashlib,json,stat,datetime
root=Path("/Users/m1/builds/hanlin-rich-state-7e906-3be487f3/native-reuse-attempt01")
rows=[]
def add(path,label):
 assert path.is_file() and not path.is_symlink(),str(path)
 s=path.stat();assert s.st_size<=1048576
 b=path.read_bytes();assert len(b)==s.st_size
 rows.append({"path":label,"sourcePath":str(path),"bytes":len(b),"mode":stat.S_IMODE(s.st_mode),"sha256":hashlib.sha256(b).hexdigest(),"base64":base64.b64encode(b).decode()})
for dirname,label in [("dedicated-device-readiness02","Phase"),("dedicated-device-readiness02-cleanup01","Cleanup")]:
 p=root/dirname
 for f in sorted(p.iterdir()):
  assert f.is_file() and not f.is_symlink(),str(f)
  add(f,label+"/"+f.name)
for name in ["EXISTING-DEVICE-READINESS02-PRE-CLEANUP-CLOSURE.json","EXISTING-DEVICE-READINESS02-INDEPENDENT-CLOSURE.json","EXISTING-DEVICE-READINESS02-COMPACT-PROJECTION.json"]:
 add(root/name,name)
for name in ["run_phase.py","phase_guard.py","resource_probe.py","owned_workers.py","RUN_CONFIG.json"]:
 add(root/"controller-existing-device-readiness02"/name,"Controller/"+name)
assert sum(r["bytes"] for r in rows)<2097152
expected={"Phase/RESULT.json":"5c1786eb3ac7e8516801d6d2ff5aa772d183ee554a9bf22b28fbc07fee4f74f9","EXISTING-DEVICE-READINESS02-INDEPENDENT-CLOSURE.json":"9d0708b939676a41b3e24ebd879718789361bc86684571b8fe2f7ebd64defe14","Phase/PROBE-DIAGNOSTIC-004.json":"d01970869f0bd3c87cafd76618b470c000ca89e806c588cf3981a76946ecd8c9"}
by={r["path"]:r for r in rows}
for key,value in expected.items():assert by[key]["sha256"]==value
payload={"owner":"/root/presentation_sdk","readUTC":datetime.datetime.now(datetime.timezone.utc).isoformat(),"scope":"Readiness02 FAILED and independent cleanup/closure, no test acceptance","files":rows}
raw=json.dumps(payload,separators=(",",":")).encode();packed=gzip.compress(raw,mtime=0)
encoded=base64.b64encode(packed).decode();chunks=[encoded[i:i+30000] for i in range(0,len(encoded),30000)]
print(json.dumps({"kind":"metadata","bytes":len(packed),"sha256":hashlib.sha256(packed).hexdigest(),"uncompressedBytes":len(raw),"payloadCount":len(rows),"payloadBytes":sum(x["bytes"] for x in rows),"chunks":len(chunks),"inventory":[{k:v for k,v in r.items() if k!="base64"} for r in rows]}))
for i,c in enumerate(chunks):print(json.dumps({"kind":"chunk","index":i,"base64":c}))
