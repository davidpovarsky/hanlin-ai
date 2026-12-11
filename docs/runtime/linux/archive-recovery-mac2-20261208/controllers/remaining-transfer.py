import pathlib,subprocess,json,hashlib,datetime,shlex,os,signal,time
objects=json.loads("[{\"name\":\"source0804local\",\"source\":\"/Users/m1/builds/hanlin-linux-native-0804-ff770f81/closed-source-0804-1b12fd54.zip\",\"bytes\":551542117,\"sha256\":\"ff940845e70c281bc56040e8c3142ff0897c41e86d03bd3f2248cdc52b1ed869\",\"subpath\":\"hanlin-linux/conv-ff770f81/source-native0804-1b12fd54\"},{\"name\":\"updateRollback0804\",\"source\":\"/Users/m1/builds/hanlin-linux-rollback-ff770f81/closed-update-rollback-7d3fe2d80.zip\",\"bytes\":157302379,\"sha256\":\"7b27794c30330318b7c6a35963712b467aaa73f85fa23f7d1a33552542559e2a\",\"subpath\":\"hanlin-linux/conv-ff770f81/update-rollback-7d3fe2d80\"},{\"name\":\"sourceReachability0804\",\"source\":\"/Users/m1/builds/hanlin-linux-source-reachability-0804-ff770f81/closed-source-reachability-0804-20261208T144512Z.zip\",\"bytes\":15789315,\"sha256\":\"dc0b97801df7ea6925dfe0b523f8ffcd4cf2f1e342ba29b2301adbaa62e99a31\",\"subpath\":\"hanlin-linux/conv-ff770f81/source-reachability0804-20261208T144512Z\"},{\"name\":\"node0802\",\"source\":\"/Users/m1/builds/hanlin-linux-coexistence-ff770f81/closed-coexistence-dbcf9637d.zip\",\"bytes\":373965935,\"sha256\":\"9983d49dff73481f23a80ef244ecde991c5757ba9c5513fa9eb8700739fb3195\",\"subpath\":\"hanlin-linux/conv-ff770f81/coexistence-dbcf9637d\"},{\"name\":\"source0801local\",\"source\":\"/Users/m1/builds/hanlin-linux-native-ci3-ff770f81/closed/closed-source-native-ci3-20261208T131525Z.zip\",\"bytes\":596110475,\"sha256\":\"5625f025bce52aba3d58aaa29d8aab279a3bb22c58b48a4240998876add76d34\",\"subpath\":\"hanlin-linux/conv-ff770f81/source-native-ci3-20261208T131525Z\"}]")
base=pathlib.Path("/mnt/development/projects/hanlin-linux-archive-ff770f81/remaining-transfer-20261208")
base.mkdir(parents=True,exist_ok=False)
destroot="/Users/m1/builds/hanlin-linux-archive-recovery-ff770f81/pending-closed-r1"
ssh=["ssh","-o","BatchMode=yes","-o","ConnectTimeout=5","-o","StrictHostKeyChecking=yes"]
def stamp():return datetime.datetime.now(datetime.timezone.utc).isoformat()
def remote(alias,script):
 p=subprocess.run(ssh+[alias,"python3 -c "+shlex.quote(script)],text=True,capture_output=True,timeout=40)
 if p.returncode:raise RuntimeError("Pinned SSH operation failed:"+p.stderr[:1000])
 return json.loads(p.stdout)
def fingerprint(alias,path):
 code="import pathlib,hashlib,json\np=pathlib.Path("+repr(path)+")\nh=hashlib.sha256()\nwith p.open('rb') as f:\n for chunk in iter(lambda:f.read(4*1024*1024),b''):h.update(chunk)\nprint(json.dumps({'bytes':p.stat().st_size,'sha256':h.hexdigest()}))"
 return remote(alias,code)
pre=remote("scaleway-mac-2","import pathlib,shutil,json\np=pathlib.Path("+repr(destroot)+")\nassert not p.exists()\nfree=shutil.disk_usage('/System/Volumes/Data').free\nassert free>"+str(2*sum(o["bytes"] for o in objects)+6*1024**3)+"\np.mkdir()\n(p/'.storage-pin').write_text('Root-owned conv-ff770f81 closed archive transfer; preserve all sources.\\n')\nprint(json.dumps({'freeBytes':free,'incomingBytes':"+str(sum(o["bytes"] for o in objects))+"}))")
summary={"schemaVersion":1,"status":"RUNNING","owner":"/root","conversationID":"conv-ff770f81be75451e8b0afb40f1d7e7da","startedAtUTC":stamp(),"sourceHost":"host_4b47bdb65d00e49d","destinationHost":"host_a7a5c99a2800101b","bridgeAccount":"ubuntu","strictHostVerification":True,"destinationPreflight":pre,"objects":objects,"operations":[],"archiveUploadPerformed":False,"sourceDeletionPerformed":False}
def save():(base/"summary.json").write_text(json.dumps(summary,indent=2)+"\n")
save()
try:
 for o in objects:
  expected={"bytes":o["bytes"],"sha256":o["sha256"]}
  before=fingerprint("scaleway-mac",o["source"]);assert before==expected
  dest=destroot+"/"+pathlib.Path(o["source"]).name
  remote("scaleway-mac-2","import pathlib,json\np=pathlib.Path("+repr(dest)+")\np.open('xb').close()\nprint(json.dumps({'reserved':str(p)}))")
  cmd=["scp","-3","-B","-o","BatchMode=yes","-o","ConnectTimeout=5","-o","StrictHostKeyChecking=yes","scaleway-mac:"+o["source"],"scaleway-mac-2:"+dest]
  row={"name":o["name"],"startedAtUTC":stamp(),"command":cmd,"sourceBefore":before}
  summary["operations"].append(row);save()
  with (base/(o["name"]+".stdout.txt")).open("wb") as out,(base/(o["name"]+".stderr.txt")).open("wb") as err:
   p=subprocess.Popen(cmd,stdout=out,stderr=err,start_new_session=True)
   try:rc=p.wait(timeout=180)
   except subprocess.TimeoutExpired:
    try:os.killpg(p.pid,signal.SIGTERM)
    except ProcessLookupError:pass
    try:rc=p.wait(timeout=5)
    except subprocess.TimeoutExpired:
     try:os.killpg(p.pid,signal.SIGKILL)
     except ProcessLookupError:pass
     rc=p.wait(timeout=5)
    row["timedOut"]=True
  row.update(returncode=rc,finishedAtUTC=stamp());save()
  if rc:raise RuntimeError("Transfer stopped at first failed SCP")
  after=fingerprint("scaleway-mac-2",dest);source_after=fingerprint("scaleway-mac",o["source"])
  assert after==expected and source_after==expected
  row.update(destinationAfter=after,sourceAfter=source_after,status="TRANSFERRED_AND_SHA256_VERIFIED")
  o["destination"]=dest;o["transferVerified"]=True;save()
 summary["status"]="ALL_FIVE_TRANSFERS_VERIFIED"
except BaseException as error:
 summary.update(status="STOPPED_FIRST_TRANSFER_ERROR",error=type(error).__name__+":"+str(error));save();raise
finally:
 summary["finishedAtUTC"]=stamp();save()
print(json.dumps(summary))
