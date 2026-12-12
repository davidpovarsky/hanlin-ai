import subprocess,json,sys,hashlib,io,zipfile,datetime,os,signal,stat,resource
from pathlib import Path,PurePosixPath
rows=json.loads(sys.argv[1])
assert rows==[{"id":16605932804,"run":48948741841,"head":"3657b16492ab3309b52c689d56a984369c449c11","name":"a2ui-media-replay-ui-48948741841","bytes":156556,"sha256":"2a7542973b66c50ec8d3833d48f152113b815cc0b38bab5b51aa0a6afd3463ea"}],"one authenticated artifact only"
signal.signal(signal.SIGALRM,lambda n,f:(_ for _ in ()).throw(TimeoutError("artifact read deadline")))
signal.alarm(35)
assert os.getuid()==999 and os.uname().nodename=="development-server","qualified normal-user host"
mem={p[0].rstrip(":"):int(p[1])*1024 for p in (x.split() for x in Path("/proc/meminfo").read_text().splitlines()) if len(p)>=3 and p[2]=="kB"}
v=os.statvfs("/mnt/development/projects")
t=os.statvfs("/dev/shm")
source=Path(__file__).read_bytes()
admission={"atUTC":datetime.datetime.now(datetime.timezone.utc).isoformat(),"MemAvailable":mem["MemAvailable"],"primaryFree":v.f_bavail*v.f_frsize,"tmpfsFree":t.f_bavail*t.f_frsize,"pid":os.getpid(),"pgid":os.getpgrp(),"sourceBytes":len(source),"sourceSHA256":hashlib.sha256(source).hexdigest()}
assert admission["MemAvailable"]>=512*1024**2 and admission["primaryFree"]>=125829120,"fresh tiny-reader admission"
print(json.dumps({"kind":"READ_ONLY_ARTIFACT_ENTRY","admission":admission}),flush=True)
allowed=set(["MediaReplay.xcresult.tar.gz","Package.resolved","attachment-export.log","build-and-test-duration-seconds.txt","ci-performance-report.json","devices.json","diagnostics-duration-seconds.txt","disk.txt","final.png","owned-device.txt","pin-validation.json","preflight-duration-seconds.txt","preflight.txt","preparation-duration-seconds.txt","preparation.json","process-status.json","project.json","proof-inputs.json","raw-result-status.json","resolution-duration-seconds.txt","resolve.log","resolved-before.json","result-validation.json","result-verification-duration-seconds.txt","runtimes.json","selected-cases.txt","selected-device.txt","selection.json","source-sha.txt","step-summary.md","tests.json","verified-environment.json","xcodebuild.log","xcodegen-install.log","xcodegen-version.txt","xcodegen.log"])
priority=["resolve.log","process-status.json","source-sha.txt","resolution-duration-seconds.txt","selection.json","selected-cases.txt","preflight.txt","xcodegen-version.txt","xcodegen.log","xcodegen-install.log","preflight-duration-seconds.txt","preparation-duration-seconds.txt","diagnostics-duration-seconds.txt","ci-performance-report.json","pin-validation.json","raw-result-status.json","result-validation.json","xcodebuild.log","attachment-export.log","step-summary.md","project.json","verified-environment.json","disk.txt","owned-device.txt","selected-device.txt"]
result={"kind":"EXACT_ONE_TASKWORKSPACE_FAILURE_ARTIFACT_READ_ONLY","atUTC":datetime.datetime.now(datetime.timezone.utc).isoformat(),"hostname":os.uname().nodename,"uid":os.getuid(),"filesWritten":0,"extractedToFilesystem":False,"admission":admission,"limits":{"wholeSeconds":35,"artifactGETSeconds":12,"zipExpectedBytes":156556,"maximumMembers":64,"maximumExpandedBytes":8388608,"maximumMemberBytes":4194304,"terminalUTF8Bytes":24576},"provenance":{"readerParent":"b72b036723dbc593de2f56c7c5ba89b1d8620d8a","originalRunner":"f2199933a76f7d2dfbd942515fe7e9e4ffa14d87","memberAndOutputCapsAreNew":True,"ZIPDurablyPublished":False,"ghPIDCaptured":False,"globalProcessClosureClaimed":False,"liveRSSSamplerOrKernelRSSLimit":False},"artifacts":[]}
for a in rows:
 p=subprocess.run(["/usr/bin/gh","api","--method","GET","repos/davidpovarsky/hanlin-ai/actions/artifacts/"+str(a["id"])+"/zip"],capture_output=True,timeout=12)
 assert p.returncode==0,{"artifact":a["id"],"code":p.returncode,"error":p.stderr.decode(errors="replace")[:1000]}
 raw=p.stdout
 assert len(raw)==a["bytes"] and hashlib.sha256(raw).hexdigest()==a["sha256"],"artifact size/hash"
 z=zipfile.ZipFile(io.BytesIO(raw))
 infos=z.infolist()
 assert 1<=len(infos)<=64 and sum(x.file_size for x in infos)<=8388608,"bounded original evidence members"
 assert len({x.filename for x in infos})==len(infos),"unique ZIP names"
 members=[]; texts={}
 for info in infos:
  path=PurePosixPath(info.filename)
  assert not path.is_absolute() and ".." not in path.parts and "." not in path.parts and "\\" not in info.filename,"relative canonical path"
  assert str(path)==info.filename.rstrip("/"),info.filename
  assert info.filename in allowed or path.parts[0]=="attachments",info.filename
  assert not info.flag_bits&1 and 0<=info.file_size<=4194304,"member encryption/size"
  mode=info.external_attr>>16
  assert stat.S_IFMT(mode) in (0,stat.S_IFREG,stat.S_IFDIR),"not a regular original member"
  data=z.read(info)
  assert len(data)==info.file_size,"whole member"
  row={"path":info.filename,"kind":"directory" if info.is_dir() else "file","bytes":len(data),"sha256":hashlib.sha256(data).hexdigest(),"gitBlob":hashlib.sha1(b"blob "+str(len(data)).encode()+b"\0"+data).hexdigest(),"CRC32":info.CRC,"fullCRCVerifiedByZipfile":True,"rawRetained":False}
  if info.is_dir(): assert not data
  elif info.filename in priority:
   try: texts[info.filename]=data.decode("utf-8")
   except UnicodeDecodeError: row["rawOmission"]="non-UTF8"
  else: row["rawOmission"]="large proof inventory or binary; complete byte/hash/CRC row only"
  members.append(row)
 artifact={"id":a["id"],"run":a["run"],"head":a["head"],"name":a["name"],"bytes":len(raw),"sha256":hashlib.sha256(raw).hexdigest(),"gitBlob":hashlib.sha1(b"blob "+str(len(raw)).encode()+b"\0"+raw).hexdigest(),"members":members,"downloadReturncode":p.returncode}
 result["artifacts"].append(artifact)
 for name in priority:
  if name not in texts: continue
  row=next(x for x in members if x["path"]==name)
  row["raw"]=texts[name];row["rawRetained"]=True
  if len(json.dumps(result,ensure_ascii=False).encode("utf-8"))>22528:
   del row["raw"];row["rawRetained"]=False;row["rawOmission"]="complete body omitted to preserve finite response"
   if name in ("resolve.log","xcodebuild.log","xcodegen-install.log"):
    selected=[line for line in texts[name].splitlines() if any(s in line.lower() for s in ("error:","failed","could not","fatal:","unable","unsupported"))]
    row["diagnosticExcerptOnly"]="\n".join(selected).encode("utf-8")[:2048].decode("utf-8",errors="ignore")
 result["postReadUsage"]={"selfMaxRSSKiB":resource.getrusage(resource.RUSAGE_SELF).ru_maxrss,"reapedChildrenMaxRSSKiB":resource.getrusage(resource.RUSAGE_CHILDREN).ru_maxrss,"note":"reported high-water statistics, not a live inclusive limit or global closure"}
signal.alarm(0)
terminal=json.dumps(result,ensure_ascii=False)
assert len(terminal.encode("utf-8"))<=24576,"finite complete terminal"
print(terminal)
