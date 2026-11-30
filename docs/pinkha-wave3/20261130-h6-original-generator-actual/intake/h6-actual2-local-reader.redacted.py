import os,sys,stat,time,json,hashlib,io,zipfile,pathlib,urllib.request,urllib.parse,resource,traceback,ctypes
sys.dont_write_bytecode=True
S=json.loads("{\"allowanceDerivation\":{\"archiveBytes\":14939316,\"concurrentReserveBytes\":134217728,\"controlsIndexesReceiptsBudgetBytes\":33554432,\"liveFloorBytes\":2147483648,\"originalCopiesPerArchive\":1,\"ownedAllowanceBytes\":115602612,\"requiredFreeBytes\":2397303988,\"requiredMemoryBytes\":1610612736,\"selectedOriginalsBudgetBytes\":67108864},\"artifactMetadata\":[{\"id\":15360408131,\"name\":\"h6-original-generator-46386554860-1\",\"size_in_bytes\":14939316,\"url\":\"https://api.github.com/repos/davidpovarsky/hanlin-ai/actions/artifacts/15360408131\",\"archive_download_url\":\"https://api.github.com/repos/davidpovarsky/hanlin-ai/actions/artifacts/15360408131/zip\",\"expired\":false,\"created_at\":\"2026-11-30T09:01:58Z\",\"expires_at\":\"2026-12-14T09:01:56Z\",\"updated_at\":\"2026-11-30T09:01:58Z\",\"digest\":\"sha256:68d89fee2fbffbac364a2f2dfdba997941eea16b329b9ebf241f9e5fa33fd314\",\"workflow_run\":{\"id\":46386554860,\"repository_id\":1295277723,\"head_repository_id\":1295277723,\"head_branch\":\"codex/chatgpt-wave3-h6-original-generator-hosted-20261130\",\"head_sha\":\"e32ff91374e1e833089d27aecc7fdf5f2a54bc52\"}}],\"files\":[{\"role\":\"h6\",\"artifactID\":15360408131,\"fileID\":\"file_0000000044d881f48925ef41b84221b6\",\"connectorHost\":\"sdmntprnortheu.oaiusercontent.com\",\"connectorPath\":\"/files/00000000-44d8-81f4-8925-ef41b84221b6/raw\",\"bytes\":14939316,\"sha256\":\"68d89fee2fbffbac364a2f2dfdba997941eea16b329b9ebf241f9e5fa33fd314\"}],\"jobID\":141738270949,\"originalHostIntakeRefusal\":null,\"platformBinding\":{\"MacExecution\":false,\"egid\":1000,\"euid\":1000,\"memorySource\":\"/proc/meminfo MemAvailable_kB times1024\",\"platform\":\"linux\",\"rssUnit\":\"KiB converted to bytes\"},\"priorNumericAdmission\":{\"schema\":\"h6-actual-original-artifact-predownload-admission-v1\",\"unix\":1796029596.0952916,\"platform\":\"local-linux\",\"UID\":1000,\"GID\":1000,\"freeBytes\":11626283008,\"memoryBytes\":8625364992,\"requiredFreeBytes\":2397303988,\"requiredMemoryBytes\":1610612736,\"liveBytes\":2281701376,\"ownedAllowanceBytes\":115602612,\"archiveBytes\":14939316,\"archiveSHA256\":\"68d89fee2fbffbac364a2f2dfdba997941eea16b329b9ebf241f9e5fa33fd314\",\"artifactID\":15360408131,\"runID\":46386554860,\"artifactDownloadsBeforeAdmission\":0},\"profile\":{\"admissionBytes\":2397303988,\"deadlineSeconds\":270,\"expandedCap\":2147483648,\"liveBytes\":2281701376,\"memoryAdmissionBytes\":1610612736,\"packedCap\":14939316,\"retainedCap\":115602612},\"root\":\"/workspace/scratch/ae335eba85e3/apple_release/h6-generator-actual-original-custody2\",\"rootAuthorization\":\"Root sole H6 original artifact intake after successful actual run; same previously qualified local single-original receiver, no generation or build replay.\",\"runID\":46386554860,\"schema\":\"pinkha-h6-original-generator-connector-local-custody-v1\",\"source\":\"e32ff91374e1e833089d27aecc7fdf5f2a54bc52\",\"sourceController\":{\"path\":\"app8-local-reader.redacted.py\",\"originalBytes\":11617,\"sha256\":\"0e26c11bc58d6ad1bb0b07283e8d85bc408e79319da34b53a618c7f66d41544a\",\"sameLogic\":true},\"upstreamArtifactDownloads\":1,\"producerSource\":\"2819de8802adb6a658c2f9289fcb2c423bddee6f\",\"originalIntakeFailure\":{\"path\":\"/workspace/scratch/ae335eba85e3/apple_release/h6-generator-actual-original-custody1/receipt.json\",\"bytes\":1626,\"sha256\":\"0580c9a5f94e746c5538c986b8eefd29cc509207f394ae139b22e75561682d9e\",\"connectorFileReadAttempts\":0,\"reason\":\"Private preparer replaced the redaction-template literal as well as the one permitted URLS assignment; original guard refused before any GET.\"}}")
URLS=json.loads("__RUNTIME_CONNECTOR_URLS_JSON__")
START=time.monotonic(); ROOT=pathlib.Path(S["root"]); P=S["profile"]; used=0
def require(value,message):
 if not value:raise ValueError(message)
def digest(body):return hashlib.sha256(body).hexdigest()
def live():
 require(time.monotonic()-START<P["deadlineSeconds"],"finite connector custody deadline")
 require(os.statvfs(ROOT.parent).f_bavail*os.statvfs(ROOT.parent).f_frsize>=P["liveBytes"],"source evidence live floor")
def put(name,body):
 global used
 live();require("/" not in name and name not in (".",".."),"fixed custody leaf")
 require(used+len(body)<=P["retainedCap"],"complete bounded retention")
 fd=os.open(ROOT/name,os.O_WRONLY|os.O_CREAT|os.O_EXCL|os.O_NOFOLLOW,0o600)
 with os.fdopen(fd,"wb") as f:f.write(body);f.flush();os.fsync(f.fileno())
 used+=len(body)
 st=(ROOT/name).lstat()
 require(stat.S_ISREG(st.st_mode) and st.st_nlink==1 and stat.S_IMODE(st.st_mode)==0o600 and st.st_uid==os.geteuid(),"custody regular owner/mode")
 require((ROOT/name).read_bytes()==body,"whole custody readback")
 require(sum(x.lstat().st_blocks*512 for x in ROOT.iterdir())<=P["retainedCap"],"allocated retention cap")
 return {"path":str(ROOT/name),"bytes":len(body),"sha256":digest(body),"mode":stat.S_IMODE(st.st_mode)}
def write_json(name,obj):return put(name,(json.dumps(obj,sort_keys=True,indent=2,allow_nan=False)+"\n").encode())
class NoRedirect(urllib.request.HTTPRedirectHandler):
 def redirect_request(self,*args,**kwargs):raise ValueError("connector file redirect refused")
def local_memory():
 require(sys.platform=="linux" and (os.geteuid(),os.getegid())==(1000,1000),"exact admitted local Linux identity")
 values={}
 with open("/proc/meminfo","r",encoding="ascii") as stream:
  for line in stream:
   key,colon,value=line.partition(":")
   if key in ("MemTotal","MemAvailable"):
    words=value.split()
    require(colon==":" and len(words)==2 and words[1]=="kB" and words[0].isdigit() and key not in values,"original kernel memory grammar")
    values[key]=int(words[0])*1024
 require(set(values)=={"MemTotal","MemAvailable"} and 0<values["MemAvailable"]<=values["MemTotal"],"positive kernel memory availability")
 return {"availableBytes":values["MemAvailable"],"totalBytes":values["MemTotal"],"method":"Local Linux /proc/meminfo MemAvailable kB times1024; no cache or swap estimate"}
memory=local_memory();available=memory["availableBytes"]
v=os.statvfs(ROOT.parent)
admission={"freeBytes":v.f_bavail*v.f_frsize,"MemAvailableBytes":available,"requiredFreeBytes":P["admissionBytes"],"requiredMemoryBytes":P["memoryAdmissionBytes"],"memoryOriginal":memory,"unix":time.time()}
print(json.dumps({"numericAdmission":admission},sort_keys=True),flush=True)
require(admission["freeBytes"]>=P["admissionBytes"] and available>=P["memoryAdmissionBytes"],"connector custody source evidence admission")
require(ROOT.parent.resolve()==ROOT.parent and not ROOT.exists() and not ROOT.is_symlink(),"fresh fixed physical root")
require(set(URLS)=={r["role"] for r in S["files"]} and len(S["files"])==1,"exact one once-fetched connector file")
require(sum(r["bytes"] for r in S["files"])<=P["packedCap"],"packed total bound")
ROOT.mkdir(mode=0o700)
result={"schema":S["schema"],"status":"FAIL","admission":admission,"runID":S["runID"],"source":S["source"],"files":[],"failure":None,"childrenStarted":0,"GitHubDownloads":0,"upstreamArtifactDownloads":S["upstreamArtifactDownloads"],"connectorFileReadAttempts":0,"archivesExpandedOnDisk":False,"originalIntakeFloorChanged":False}
try:
 write_json("input-refs.original.json",S)
 lines=pathlib.Path(__file__).read_text().splitlines(keepends=True)
 require(lines[3].startswith("URLS=json.loads("),"single private capability binding")
 lines[3]='URLS=json.loads("__RUNTIME_CONNECTOR_URLS_JSON__")\n'
 source="".join(lines)
 require(all(url not in source for url in URLS.values()),"credential capability excluded from retained source")
 put("reader.redacted.original.py",source.encode())
 write_json("upstream-metadata.original.json",S["artifactMetadata"])
 expanded_total=0
 for row in S["files"]:
  live();url=URLS[row["role"]];u=urllib.parse.urlparse(url)
  require(u.scheme=="https" and not u.username and not u.password and not u.fragment and u.hostname==row["connectorHost"] and u.path==row["connectorPath"],"exact existing connector file")
  require(u.hostname == "sdmntprnortheu.oaiusercontent.com","exact observed connector host")
  result["connectorFileReadAttempts"]+=1
  request=urllib.request.Request(url,headers={"User-Agent":"Pinkha-Original-Evidence-Custody"})
  with urllib.request.build_opener(NoRedirect()).open(request,timeout=min(15,P["deadlineSeconds"]-(time.monotonic()-START))) as response:
   require(response.status==200,"complete connector file response")
   body=response.read(row["bytes"]+1)
  require(len(body)==row["bytes"] and digest(body)==row["sha256"],"whole original Actions ZIP bytes and SHA")
  archive=put(row["role"]+".evidence.original.zip",body)
  members=[];names=set();expanded=0;summaries=[]
  with zipfile.ZipFile(io.BytesIO(body)) as z:
   infos=z.infolist();require(len(infos)<=5000,"finite original member count")
   require(expanded_total+sum(x.file_size for x in infos)<=P["expandedCap"],"combined expanded original byte cap")
   for info in infos:
    live();p=pathlib.PurePosixPath(info.filename);mode=(info.external_attr>>16)&0xffff
    require(not p.is_absolute() and ".." not in p.parts and "\\" not in info.filename and info.filename not in names,"original safe member path")
    names.add(info.filename);require(not stat.S_ISLNK(mode) and not info.flag_bits&1,"original nonalias unencrypted member")
    if info.is_dir():members.append({"path":info.filename,"directory":True,"mode":mode});continue
    require(info.file_size<=P["expandedCap"],"per member expansion bound")
    h=hashlib.sha256();n=0;parts=[]
    capture=p.name in ("job-failure.json","job-receipt.json","receipt.json","phase-closure.json")
    require(not capture or info.file_size<=1024**2,"bounded primary receipt")
    with z.open(info) as f:
     for chunk in iter(lambda:f.read(65536),b""):
      live();n+=len(chunk);h.update(chunk)
      if capture:parts.append(chunk)
    require(n==info.file_size,"whole original member length")
    expanded+=n;members.append({"path":info.filename,"bytes":n,"sha256":h.hexdigest(),"mode":mode,"CRC":info.CRC})
    if capture:
     payload=b"".join(parts)
     try:
      ob=json.loads(payload)
      summaries.append({"member":info.filename,"bytes":n,"sha256":h.hexdigest(),"status":ob.get("status"),"firstFailure":ob.get("firstFailure"),"failure":ob.get("failure"),"error":ob.get("error"),"allKnownGroupsClosed":ob.get("allKnownGroupsClosed"),"commands":ob.get("commands"),"completedPhases":ob.get("completedPhases"),"original":ob if p.name=="job-failure.json" else None})
     except (UnicodeError,json.JSONDecodeError):pass
  expanded_total+=expanded
  idx=write_json(row["role"]+".zip-members.original.json",{"archive":archive,"members":members,"expandedBytes":expanded,"allMembersWholeRead":True})
  result["files"].append({"role":row["role"],"archive":archive,"memberIndex":idx,"memberCount":len(members),"expandedBytes":expanded,"summaries":summaries})
 result["status"]="PASS_ONE_EXISTING_CONNECTOR_ZIP_WHOLE_MEMBERS_NO_EXECUTION"
except BaseException as exc:
 text=str(exc);tb=traceback.format_exc()
 for url in URLS.values():text=text.replace(url,"[connector capability]");tb=tb.replace(url,"[connector capability]")
 result["failure"]={"type":type(exc).__name__,"message":text,"traceback":tb}
finally:
 result.update(finishedUnix=time.time(),elapsedSeconds=time.monotonic()-START,freeAfter=os.statvfs(ROOT.parent).f_bavail*os.statvfs(ROOT.parent).f_frsize,peakResidentBytes=resource.getrusage(resource.RUSAGE_SELF).ru_maxrss*1024,retainedLogicalBytesBeforeReceipt=used)
 ref=write_json("receipt.json",result)
 print(json.dumps({"receipt":ref,"status":result["status"],"failure":result["failure"],"elapsedSeconds":result["elapsedSeconds"],"freeAfter":result["freeAfter"],"peakResidentBytes":result["peakResidentBytes"],"files":[{k:r[k] for k in ("role","archive","memberIndex","memberCount","expandedBytes")} for r in result["files"]],"summaries":[{k:v.get(k) for k in ("member","bytes","sha256","status","firstFailure","failure","error","allKnownGroupsClosed")} for r in result["files"] for v in r["summaries"]]},sort_keys=True),flush=True)
sys.exit(0 if result["status"].startswith("PASS_") else 1)
