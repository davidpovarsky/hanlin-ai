import pathlib,subprocess,json,hashlib,shutil,datetime,os,signal,time
base=pathlib.Path("/Users/m1/builds/hanlin-linux-archive-recovery-ff770f81")
assert not base.exists()
free=shutil.disk_usage("/System/Volumes/Data").free
assert free>512*1024*1024+22096998
base.mkdir();(base/".storage-pin").write_text("Owned archive-route verification conv-ff770f81; preserve receipts and verified restored evidence. No cleanup authorization.\n")
script=pathlib.Path(__file__).read_bytes();(base/"executed-restore-probe.py").write_bytes(script)
helper="/Users/m1/.local/bin/archive-object.py"
remote="dev_archive_crypt:evidence/hanlin-linux/conv-ff770f81/soak-20261208T122024Z/closed-native-soak-20261208T122024Z.zip"
expected="95518aa4481180814d64e0f87229d3c887212509b965e3e49558f32f2e57c844"
dest=base/"restored-known-soak.zip"
cmd=["python3",helper,"get","--remote",remote,"--sha256",expected,"--dest",str(dest)]
row={"status":"RUNNING","scope":"One known existing encrypted object restore to verify Mac2 access and same object; no new upload or credentials/config change","startedAtUTC":datetime.datetime.now(datetime.timezone.utc).isoformat(),"command":cmd,"freeBeforeBytes":free,"expectedBytes":22096998,"expectedSHA256":expected}
with (base/"stdout.txt").open("wb") as out,(base/"stderr.txt").open("wb") as err:
 p=subprocess.Popen(cmd,stdout=out,stderr=err,start_new_session=True);deadline=time.monotonic()+120;reason=None
 while p.poll() is None:
  raw=(base/"stderr.txt").read_bytes()[-100000:]
  if b"Error 403" in raw or b"RATE_LIMIT_EXCEEDED" in raw:reason="FIRST_403_STOP"
  if time.monotonic()>deadline:reason=reason or "BOUNDED_TIMEOUT"
  if reason:
   try:os.killpg(p.pid,signal.SIGTERM)
   except ProcessLookupError:pass
   try:p.wait(timeout=5)
   except subprocess.TimeoutExpired:
    try:os.killpg(p.pid,signal.SIGKILL)
    except ProcessLookupError:pass
    p.wait(timeout=5)
   break
  time.sleep(0.5)
 rc=p.wait()
row.update(returncode=rc,stopReason=reason,finishedAtUTC=datetime.datetime.now(datetime.timezone.utc).isoformat())
def sha(p):
 h=hashlib.sha256()
 with p.open("rb") as f:
  for b in iter(lambda:f.read(1024*1024),b""):h.update(b)
 return h.hexdigest()
row["stdoutSHA256"]=sha(base/"stdout.txt");row["stderrSHA256"]=sha(base/"stderr.txt")
row["status"]="RESTORE_FAILED"
if rc==0 and reason is None and dest.is_file():
 actual=sha(dest);row["actualBytes"]=dest.stat().st_size;row["actualSHA256"]=actual
 if actual==expected and dest.stat().st_size==22096998:row["status"]="KNOWN_ENCRYPTED_OBJECT_RESTORED_AND_HASH_VERIFIED"
row["freeAfterBytes"]=shutil.disk_usage("/System/Volumes/Data").free
(base/"receipt.json").write_text(json.dumps(row,indent=2)+"\n")
print(json.dumps(row))
