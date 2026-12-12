from pathlib import Path
import datetime, hashlib, json, os, selectors, signal, subprocess, sys, time
C=Path("/mnt/development/projects/evidence/notebook-editor-uikit-reload-5d1c1ec6/nativekit16-original-input-qualification-01")
A=C/"actual-dispatch-01"
E="/Users/m1/builds/notebook-miniapp-close-010da439/nativekit16-known-inputs-qualification-01"
EXPECTED="b8388550cdd2a91dc4474752c487b37d5068ea703aa079223eed9607dba8838d"
assert hashlib.sha256((C/"qualify_original_inputs.py").read_bytes()).hexdigest()==EXPECTED
A.mkdir(exist_ok=False)
started=time.time(); deadline=started+60
prefix=["sudo","-n","-u","d_povarsky","--"]
ssh=prefix+["ssh","-oBatchMode=yes","-oConnectTimeout=5","scaleway-mac"]
scp=prefix+["scp","-p","-oBatchMode=yes","-oConnectTimeout=5"]
targets=["agent-e6f2288e8ca740e481a2369c4de28709","agent-0e80c0871bea4a80bdf397acc3a9c03c","agent-137d4f38ed924d66aa5f89274edc929a"]
record={"startedAt":datetime.datetime.now(datetime.timezone.utc).isoformat(),"deadlineEpoch":deadline,"scriptSHA256":EXPECTED,"commands":[],"notifications":[],"MacScope":"PENDING_ENTRY"}
def save(name,data):
 (A/name).write_text(json.dumps(data,indent=2)+"\n")
def notice(subject,body):
 for target in targets:
  args=["/usr/bin/python3","/opt/project-heartbeat/agent_inbox.py","send","--agent","agent-be124d18093f4c47ba0bcb1781de807a","--to","agent:"+target,"--project","Notebook","--kind","update","--subject",subject,"--body",body]
  try:
   r=subprocess.run(args,capture_output=True,text=True,timeout=3)
   record["notifications"].append({"target":target,"returncode":r.returncode,"response":r.stdout})
  except BaseException as error:
   record["notifications"].append({"target":target,"deliveryError":repr(error)})
def call(args,name,limit):
 remaining=deadline-time.time()
 assert remaining>1,(name,remaining)
 p=subprocess.Popen(args,stdout=subprocess.PIPE,stderr=subprocess.STDOUT,text=True,start_new_session=True)
 row={"name":name,"pid":p.pid,"pgid":p.pid,"args":args,"startedAt":time.time()}
 record["commands"].append(row)
 try: out,_=p.communicate(timeout=min(limit,remaining))
 except subprocess.TimeoutExpired:
  os.killpg(p.pid,signal.SIGTERM)
  try: out,_=p.communicate(timeout=2)
  except subprocess.TimeoutExpired:
   os.killpg(p.pid,signal.SIGKILL);out,_=p.communicate(timeout=2)
  row["timedOut"]=True
 row["returncode"]=p.returncode;row["childReaped"]=p.returncode is not None
 (A/(name+".log")).write_text(out)
 save("TRANSPORT.json",record)
 return p.returncode,out
peer=json.loads((C/"PEER-JOIN.json").read_bytes())
assert 0 <= time.time() - peer["observedAtEpoch"] < 180
save("PEER-JOIN.json",peer)
peer_sha=hashlib.sha256((A/"PEER-JOIN.json").read_bytes()).hexdigest()
try:
 import shlex
 stage="from pathlib import Path;import os;assert os.getuid()==501;assert os.uname().nodename in {'109bcd84-6a7a-475f-9c53-0cf427912d04','b9c3396a-d75c-4700-870e-9cb7387c97ae'};p=Path("+repr(E)+");assert p.parent.is_dir() and not p.exists();p.mkdir()"
 rc,_=call(ssh+["/usr/bin/python3","-c",shlex.quote(stage)],"create-own-evidence",8);assert rc==0
 rc,_=call(scp+[str(C/"qualify_original_inputs.py"),str(A/"PEER-JOIN.json"),"scaleway-mac:"+E+"/"],"stage-read-script",8);assert rc==0
 args=ssh+["/usr/bin/python3",E+"/qualify_original_inputs.py",peer_sha,str(deadline)]
 p=subprocess.Popen(args,stdout=subprocess.PIPE,stderr=subprocess.STDOUT,text=True,bufsize=1,start_new_session=True)
 row={"name":"worker","pid":p.pid,"pgid":p.pid,"args":args,"startedAt":time.time()};record["commands"].append(row)
 sel=selectors.DefaultSelector();sel.register(p.stdout,selectors.EVENT_READ)
 log=[];entry=None
 while True:
  if time.time()>=deadline-12 and p.poll() is None:
   row["timedOut"]=True
   os.killpg(p.pid,signal.SIGTERM)
   try: p.wait(timeout=2)
   except subprocess.TimeoutExpired:
    os.killpg(p.pid,signal.SIGKILL);p.wait(timeout=2)
   break
  ready=sel.select(timeout=0.25)
  for key,_ in ready:
   line=key.fileobj.readline()
   if line:
    log.append(line)
    try: item=json.loads(line)
    except (ValueError,TypeError): continue
    if "entry" in item and entry is None:
     entry=item["entry"];record["actualEntry"]=entry;record["MacScope"]="ACTUAL_READ"
     save("ACTUAL-ENTRY.json",entry)
     notice("ACTUAL NotebookKit16 original input read", "Mac1 read entered "+entry["at"]+" PID/private PG "+str(entry["pid"])+", own .25GiB RAM/32MiB NEW, same60s deadline. Exact source/cache metadata only, no resolver/build/restore. Native path "+E+". Current P2 owner disposition bound in PEER-JOIN; physical handback follows automatically.")
   else: sel.unregister(key.fileobj)
  if p.poll() is not None and not sel.get_map(): break
 out="".join(log);(A/"worker.log").write_text(out);row["returncode"]=p.wait();row["childReaped"]=True
 save("TRANSPORT.json",record)
 rc,out=call(ssh+["/usr/bin/python3",E+"/qualify_original_inputs.py","--close",str(deadline)],"physical",12)
 closure=None
 for line in out.splitlines():
  try:
   item=json.loads(line)
   if item.get("state"): closure=item
  except (ValueError,TypeError): pass
 record["physical"]=closure
 assert rc==0 and closure and closure["state"]=="PHYSICALLY_CLOSED"
 (A/"native").mkdir()
 import pwd
 mirror_owner=pwd.getpwnam("d_povarsky")
 os.chown(A/"native",mirror_owner.pw_uid,mirror_owner.pw_gid)
 rc,_=call(scp+["scaleway-mac:"+E+"/*.json",str(A/"native")+"/"],"mirror-exact-raw",8)
 record["rawMirrorExit"]=rc
 record["MacScope"]="RETURNED"
 notice("FULL NotebookKit16 original input read", "Mac1 actual read is physically FULL: "+closure["endedAt"]+", status "+closure["qualificationStatus"]+", free "+str(closure["freeBytes"])+"B. Two empty PID/PG samples and all four exact original locks returned. Own .25GiB RAM/32MiB NEW returned; current0. No source stage/resolver/compiler/native run. Exact "+E+"/PHYSICAL-CLOSURE.json; resultSHA "+closure["resultSHA256"]+". P2 may take its actual next boundary; source/cache diagnosis follows from retained raw.")
except BaseException as error:
 record["error"]=repr(error)
 record["MacScope"]="RETURNED" if (record.get("physical") or {}).get("state")=="PHYSICALLY_CLOSED" else "NOT_RETURNED_UNLESS_PHYSICAL_PROVED"
finally:
 record["endedAt"]=datetime.datetime.now(datetime.timezone.utc).isoformat()
 save("TRANSPORT.json",record)
 print(json.dumps(record),flush=True)
raise SystemExit(0 if record["MacScope"]=="RETURNED" else 1)
