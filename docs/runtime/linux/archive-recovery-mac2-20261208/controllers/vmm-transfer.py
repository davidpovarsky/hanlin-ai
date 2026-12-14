import pathlib,subprocess,json,hashlib,datetime,shlex,os,signal,time
base=pathlib.Path("/mnt/development/projects/hanlin-linux-archive-ff770f81")
base.mkdir(parents=True,exist_ok=True)
run=base/"vmm-transfer-20261208";run.mkdir(exist_ok=False)
(run/".storage-pin").write_text("conv-ff770f81 root-owned archive transfer receipts; no cleanup.\n")
source="/Users/m1/builds/hanlin-linux-vmm-0804-ff770f81/vmm-0804-r1-closed.zip"
dest="/Users/m1/builds/hanlin-linux-archive-recovery-ff770f81/vmm-0804-r1-closed.zip"
expected="5f9d0c37ce93c9834abe6104ec456eb4679a0cc6d44a48613293fc0363338337"
ssh=["ssh","-o","BatchMode=yes","-o","ConnectTimeout=5","-o","StrictHostKeyChecking=yes"]
def remote(alias,script):
 cmd=ssh+[alias,"python3 -c "+shlex.quote(script)]
 p=subprocess.run(cmd,capture_output=True,text=True,timeout=30)
 if p.returncode:raise RuntimeError(p.stderr[:1000])
 return json.loads(p.stdout)
before=remote("scaleway-mac","import pathlib,hashlib,json; p=pathlib.Path("+repr(source)+"); print(json.dumps({'bytes':p.stat().st_size,'sha256':hashlib.sha256(p.read_bytes()).hexdigest()}))")
assert before=={"bytes":112801585,"sha256":expected}
pre=remote("scaleway-mac-2","import pathlib,shutil,json; p=pathlib.Path("+repr(dest)+"); assert p.parent.is_dir() and not p.exists(); free=shutil.disk_usage('/System/Volumes/Data').free; assert free>2*1024**3; p.open('xb').close(); print(json.dumps({'reserved':str(p),'freeBytes':free}))")
cmd=["scp","-3","-B","-o","BatchMode=yes","-o","ConnectTimeout=5","-o","StrictHostKeyChecking=yes","scaleway-mac:"+source,"scaleway-mac-2:"+dest]
result={"schemaVersion":1,"sourceHost":"host_4b47bdb65d00e49d","destinationHost":"host_a7a5c99a2800101b","bridgeUser":"ubuntu","startedAtUTC":datetime.datetime.now(datetime.timezone.utc).isoformat(),"command":cmd,"sourceBefore":before,"destinationPreflight":pre,"strictHostVerification":True,"status":"TRANSFER_RUNNING"}
with (run/"stdout.txt").open("wb") as out,(run/"stderr.txt").open("wb") as err:
 p=subprocess.Popen(cmd,stdout=out,stderr=err,start_new_session=True)
 try:rc=p.wait(timeout=120)
 except subprocess.TimeoutExpired:
  os.killpg(p.pid,signal.SIGTERM)
  try:rc=p.wait(timeout=5)
  except subprocess.TimeoutExpired:os.killpg(p.pid,signal.SIGKILL);rc=p.wait(timeout=5)
  result["timeout"]=True
result["returncode"]=rc
if rc==0:
 after=remote("scaleway-mac-2","import pathlib,hashlib,json; p=pathlib.Path("+repr(dest)+"); print(json.dumps({'bytes':p.stat().st_size,'sha256':hashlib.sha256(p.read_bytes()).hexdigest()}))")
 result["destinationAfter"]=after
 source_after=remote("scaleway-mac","import pathlib,hashlib,json; p=pathlib.Path("+repr(source)+"); print(json.dumps({'bytes':p.stat().st_size,'sha256':hashlib.sha256(p.read_bytes()).hexdigest()}))")
 result["sourceAfter"]=source_after
 assert source_after==before
 result["status"]="TRANSFERRED_AND_SHA256_VERIFIED" if after==before else "DESTINATION_IDENTITY_FAILED"
else:result["status"]="TRANSFER_FAILED_SOURCE_RETAINED"
result["finishedAtUTC"]=datetime.datetime.now(datetime.timezone.utc).isoformat()
(run/"receipt.json").write_text(json.dumps(result,indent=2)+"\n")
print(json.dumps(result))
