import pathlib,json,hashlib,subprocess,os,shutil,datetime,time,signal
base=pathlib.Path("/mnt/development/projects/notebook-hanlin-mcp-lifecycle-daniel-3ebed39c")
phase=base/"baseline-regression01";phase.mkdir()
target=phase/"Host";shutil.copytree(base/"baseline-host",target,symlinks=True)
source=base/"source";rel="AI_HLY/Downstream/RuntimeCore/Node/Host"
test=source/rel/"Tests/lifecycle.integration.mjs"
assert hashlib.sha256(test.read_bytes()).hexdigest()=="fccdbd25dd5cbc2dda16f4407b7eb3fd1e23bfcf4766f64a6c675c93c073ddb7"
(target/"Tests/lifecycle.integration.mjs").write_bytes(test.read_bytes())
node=base/"node24.5.0/node-v24.5.0-linux-x64/bin/node"
def now():return datetime.datetime.now(datetime.timezone.utc).isoformat()
def save(name,data):(phase/name).write_text(json.dumps(data,ensure_ascii=False,indent=2)+"\n")
def sha(p):return hashlib.sha256(p.read_bytes()).hexdigest()
def members(pg):
 result=[]
 for path in pathlib.Path("/proc").iterdir():
  if not path.name.isdigit():continue
  try:
   parts=(path/"stat").read_text().rpartition(") ")[2].split()
   if int(parts[2])==pg:result.append({"pid":int(path.name),"state":parts[0],"birthTicks":parts[19],"rssBytes":int(parts[21])*os.sysconf("SC_PAGE_SIZE")})
  except (FileNotFoundError,ProcessLookupError,PermissionError):pass
 return result
tmp=phase/"tmp";tmp.mkdir()
env={**os.environ,"PATH":str(node.parent)+":"+os.environ.get("PATH",""),"TMPDIR":str(tmp),"npm_config_cache":str(phase/"npm-cache"),"npm_config_userconfig":str(base/"dependency-preparation01/npmrc")}
originalInputs=json.loads((base/"dependency-preparation01/ENTRY.json").read_text())["inputFiles"]
inputs=[{"path":x["path"],"sha256":sha(target/x["path"]),"bytes":(target/x["path"]).stat().st_size} for x in originalInputs]
assert sha(target/"host.mjs")=="a1bf74d62317fcfb96dac86dbd0b1919e0473962d431f08e08aa5f6a718c953f"
for item in json.loads((base/"dependency-preparation01/DEPENDENCY-INVENTORY.json").read_text()):assert sha(target/item["path"])==item["sha256"]
cmd=[str(node),"--test","--test-name-pattern=joins worker finalization","Tests/lifecycle.integration.mjs"]
save("PLAN.json",{"at":now(),"baseSource":"0f1a3dac9211c4998437d4000e29098c4690aac7","regressionSource":"245f16939b7eb95d1094e61eafdbcca6f7c01689","command":cmd,"sourceInputs":inputs,"nodeVersion":subprocess.check_output([str(node),"--version"]).decode().strip(),"nodeSHA256":sha(node),"scope":"New HTTP/real-Worker regression against unchanged original Host; original stress not selected in this baseline check.","expected":"Original failure must occur on cleanup barrier assertion; no failure recast as PASS.","forecastRAMBytes":1073741824,"forecastNewBytes":536870912,"seconds":45})
start=time.monotonic();peak=0;reason=None
with (phase/"test.log").open("wb") as log:
 child=subprocess.Popen(cmd,cwd=target,env=env,stdout=log,stderr=subprocess.STDOUT,start_new_session=True);pg=child.pid
 entry={"at":now(),"controllerPID":os.getpid(),"controllerPGID":os.getpgrp(),"controllerBirthTicks":pathlib.Path("/proc/self/stat").read_text().rpartition(") ")[2].split()[19],"pid":pg,"pgid":pg,"childBirthTicks":(pathlib.Path("/proc")/str(pg)/"stat").read_text().rpartition(") ")[2].split()[19]}
 save("ENTRY.json",entry)
 while child.poll() is None:
  own=members(pg);peak=max(peak,sum(x["rssBytes"] for x in own))
  if time.monotonic()-start>45:reason="OWNED_TIMEOUT"
  elif sum(x["rssBytes"] for x in own)>1073741824:reason="OWNED_RSS_LIMIT"
  if reason:
   os.killpg(pg,signal.SIGTERM)
   try:child.wait(timeout=3)
   except subprocess.TimeoutExpired:
    if members(pg):os.killpg(pg,signal.SIGKILL)
    child.wait(timeout=3)
   break
  time.sleep(.2)
 rc=child.wait(timeout=3)
observations=[{"at":now(),"members":members(pg)}];time.sleep(.2);observations.append({"at":now(),"members":members(pg)})
after=[{"path":x["path"],"sha256":sha(target/x["path"]),"bytes":(target/x["path"]).stat().st_size} for x in originalInputs]
result={"at":now(),"returncode":rc,"reason":reason,"seconds":time.monotonic()-start,"peakRSSBytes":peak,"originalHostSHA256":sha(target/"host.mjs"),"testSHA256":sha(target/"Tests/lifecycle.integration.mjs"),"rawSHA256":sha(phase/"test.log"),"sourceUnchanged":inputs==after,"closure":observations,"futureOwnedRAMBytes":0 if all(not x["members"] for x in observations) else None,"futureOwnedNewBytes":0 if all(not x["members"] for x in observations) else None}
save("RESULT.json",result)
print(json.dumps({"result":result,"raw":(phase/"test.log").read_text()[-13000:]}))
