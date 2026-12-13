import pathlib,subprocess,json,os,hashlib,shutil,time,signal,datetime
base=pathlib.Path("/mnt/development/projects/notebook-hanlin-mcp-lifecycle-daniel-3ebed39c")
source=base/"source";rel="AI_HLY/Downstream/RuntimeCore/Node/Host";host=source/rel
phase=base/"dependency-preparation01";phase.mkdir()
def now():return datetime.datetime.now(datetime.timezone.utc).isoformat()
def write(name,value):(phase/name).write_text(json.dumps(value,ensure_ascii=False,indent=2)+"\n")
def sha(data):return hashlib.sha256(data).hexdigest()
envread={**os.environ,"GIT_NO_LAZY_FETCH":"1","GIT_OPTIONAL_LOCKS":"0"}
before={"at":now(),"source":subprocess.check_output(["git","rev-parse","HEAD"],cwd=source,env=envread).decode().strip(),"freeBytes":shutil.disk_usage(base).free,"memAvailableBytes":int(next(x.split()[1] for x in pathlib.Path("/proc/meminfo").read_text().splitlines() if x.startswith("MemAvailable:")))*1024,"forecastRAMBytes":2*1024**3,"forecastNewBytes":1024**3,"seconds":300,"scope":"Original Host dependency preparation only; not full RuntimeHostResources archive or MiniAppSDK acceptance"}
assert before["source"]=="0f1a3dac9211c4998437d4000e29098c4690aac7"
assert before["freeBytes"]>=2*1024**3 and before["memAvailableBytes"]>=3*1024**3,before
write("ADMISSION.json",before)
baseline=base/"baseline-host";baseline.mkdir()
inputs=[]
listing=subprocess.check_output(["git","ls-tree","-r","HEAD","--",rel],cwd=source,env=envread).decode()
for row in listing.splitlines():
 metadata,name=row.split("\t",1);mode,kind,blob=metadata.split();assert kind=="blob" and mode in ("100644","100755")
 relative=pathlib.Path(name).relative_to(rel)
 data=subprocess.check_output(["git","cat-file","blob",blob],cwd=source,env=envread)
 assert hashlib.sha1(b"blob "+str(len(data)).encode()+b"\0"+data).hexdigest()==blob
 target=baseline/relative;target.parent.mkdir(parents=True,exist_ok=True);target.write_bytes(data);target.chmod(int(mode,8)&0o777)
 inputs.append({"path":str(relative),"gitBlob":blob,"mode":mode,"bytes":len(data),"sha256":sha(data)})
assert len(inputs)==156,len(inputs)
grammar=base/"original-grammar";grammar.mkdir()
recipe=base/"original-recipe"
for name in ("package.json","package-lock.json"):
 data=subprocess.check_output(["git","show","HEAD:Scripts/Runtime/HostGrammarTools/"+name],cwd=source,env=envread);(grammar/name).write_bytes(data)
data=subprocess.check_output(["git","show","HEAD:Scripts/Runtime/prepare-runtime-host.sh"],cwd=source,env=envread);(recipe/"prepare-runtime-host.sh").write_bytes(data)
node=base/"node24.5.0/node-v24.5.0-linux-x64/bin/node"
npmscript=base/"node24.5.0/node-v24.5.0-linux-x64/lib/node_modules/npm/bin/npm-cli.js"
privatecache=phase/"npm-cache";privatecache.mkdir();tmp=phase/"tmp";tmp.mkdir();conf=phase/"npmrc";conf.write_text("")
env={**os.environ,"PATH":str(node.parent)+":"+os.environ.get("PATH",""),"npm_config_cache":str(privatecache),"npm_config_userconfig":str(conf),"TMPDIR":str(tmp),"XDG_CACHE_HOME":str(phase/"xdg-cache"),"HANLIN_HOST_GRAMMAR_COMPILER_ROOT":str(grammar),"PYTHONDONTWRITEBYTECODE":"1"}
entry={"at":now(),"pid":os.getpid(),"pgid":os.getpgrp(),"birthTicks":pathlib.Path("/proc/self/stat").read_text().rpartition(") ")[2].split()[19],"inputFiles":inputs,"originalRecipeSHA256":sha(data),"nodeVersion":subprocess.check_output([str(node),"--version"],env=env).decode().strip(),"nodeSHA256":sha(node.read_bytes()),"npmVersion":subprocess.check_output([str(node),str(npmscript),"--version"],env=env).decode().strip()}
write("ENTRY.json",entry)
commands=[
 ("grammar-npm-ci",[str(node),str(npmscript),"ci","--ignore-scripts","--workspaces=false","--no-audit","--no-fund"],grammar,90),
 ("host-npm-ci",[str(node),str(npmscript),"ci","--omit=dev","--ignore-scripts","--workspaces=false","--no-audit","--no-fund"],baseline,180),
 ("audited-dependency-patches",[str(node),"apply-host-dependency-patches.mjs"],baseline,20),
 ("original-unicode-check",[str(node),str(recipe/"generate-yarn-unicode-patch.mjs"),"--root",str(baseline)],baseline,20),
 ("original-multiline-check",[str(node),str(recipe/"generate-yarn-multiline-patch.mjs"),"--root",str(baseline),"--compiler-root",str(grammar)],baseline,20),
 ("original-patched-inventory-check",[str(node),"apply-host-dependency-patches.mjs","--check"],baseline,10)]
start=time.monotonic();steps=[];overall="FAILED";current=None;groups=[];initial=shutil.disk_usage(base).free
def members(pg):
 result=[]
 for path in pathlib.Path("/proc").iterdir():
  if not path.name.isdigit():continue
  try:
   f=(path/"stat").read_text().rpartition(") ")[2].split()
   if int(f[2])==pg:result.append({"pid":int(path.name),"state":f[0],"birthTicks":f[19],"rssBytes":int(f[21])*os.sysconf("SC_PAGE_SIZE")})
  except (FileNotFoundError,ProcessLookupError,PermissionError):pass
 return result
try:
 for name,args,cwd,limit in commands:
  beginning=time.monotonic();log=phase/(name+".log")
  with log.open("wb") as output:
   current=subprocess.Popen(args,cwd=cwd,env=env,stdout=output,stderr=subprocess.STDOUT,start_new_session=True)
   pg=current.pid;groups.append(pg);peak=0;reason=None
   while current.poll() is None:
    seen=members(pg);rss=sum(x["rssBytes"] for x in seen);peak=max(peak,rss)
    growth=max(0,initial-shutil.disk_usage(base).free)
    if time.monotonic()-start>300 or time.monotonic()-beginning>limit:reason="OWNED_COMMAND_TIMEOUT"
    elif rss>2*1024**3:reason="OWNED_RSS_LIMIT"
    if reason:
     os.killpg(pg,signal.SIGTERM)
     try:current.wait(timeout=5)
     except subprocess.TimeoutExpired:
      if members(pg):os.killpg(pg,signal.SIGKILL)
      current.wait(timeout=5)
     break
    time.sleep(.5)
   rc=current.wait(timeout=5)
  observations=[{"at":now(),"members":members(pg)}];time.sleep(.1);observations.append({"at":now(),"members":members(pg)})
  step={"name":name,"command":args,"cwd":str(cwd),"pid":pg,"pgid":pg,"returncode":rc,"reason":reason,"seconds":time.monotonic()-beginning,"peakRSSBytes":peak,"logSHA256":sha(log.read_bytes()),"closure":observations}
  steps.append(step);write("STEPS.json",steps);current=None
  assert all(not o["members"] for o in observations),("GROUP_NOT_CLOSED",step)
  assert rc==0 and reason is None,("COMMAND_FAILED",step)
 for item in inputs:
  p=baseline/item["path"];assert sha(p.read_bytes())==item["sha256"],("SOURCE_CHANGED",item["path"])
 inventory=[]
 for p in sorted((baseline/"node_modules").rglob("*")):
  if p.is_file() and not p.is_symlink():inventory.append({"path":str(p.relative_to(baseline)),"bytes":p.stat().st_size,"sha256":sha(p.read_bytes()),"mode":oct(p.stat().st_mode&0o777)})
 write("DEPENDENCY-INVENTORY.json",inventory)
 overall="ORIGINAL_DEPENDENCIES_PREPARED"
except Exception as error:
 write("ERROR.json",{"at":now(),"error":repr(error)})
finally:
 if current is not None:
  pg=current.pid
  if members(pg):
   os.killpg(pg,signal.SIGTERM)
   try:current.wait(timeout=5)
   except subprocess.TimeoutExpired:
    if members(pg):os.killpg(pg,signal.SIGKILL)
    current.wait(timeout=5)
 closure={"at":now(),"groups":[{"pgid":p,"members":members(p)} for p in groups],"futureOwnedRAMBytes":0 if all(not members(p) for p in groups) else None,"futureOwnedNewBytes":0 if all(not members(p) for p in groups) else None}
 write("CLOSURE.json",closure)
 result={"at":now(),"status":overall,"seconds":time.monotonic()-start,"steps":steps,"sourceInputsUnchanged":overall=="ORIGINAL_DEPENDENCIES_PREPARED","scope":before["scope"],"closure":closure}
 write("RESULT.json",result)
 print(json.dumps({"status":overall,"seconds":result["seconds"],"phase":str(phase),"steps":[{"name":x["name"],"rc":x["returncode"],"seconds":x["seconds"]} for x in steps],"closure":closure}))
