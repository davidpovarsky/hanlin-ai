import subprocess,json,sys,hashlib,io,zipfile,datetime,os,signal
rows=json.loads(sys.argv[1])
assert os.getuid()==999 and isinstance(rows,list) and len(rows)==1,"normal UID999 and exactly one artifact"
signal.signal(signal.SIGALRM,lambda n,f:(_ for _ in ()).throw(TimeoutError("artifact read deadline")))
signal.alarm(35)
result={"kind":"EXACT_ONE_GITHUB_WIDGET_ARTIFACT_READ_ONLY","atUTC":datetime.datetime.now(datetime.timezone.utc).isoformat(),"hostname":os.uname().nodename,"uid":os.getuid(),"filesWritten":0,"extractedToFilesystem":False,"artifacts":[]}
for a in rows:
 p=subprocess.run(["/usr/bin/gh","api","--method","GET","repos/davidpovarsky/hanlin-ai/actions/artifacts/"+str(a["id"])+"/zip"],capture_output=True,timeout=12)
 assert p.returncode==0,{"artifact":a["id"],"code":p.returncode,"error":p.stderr.decode(errors="replace")[:1000]}
 raw=p.stdout
 assert len(raw)==a["bytes"] and hashlib.sha256(raw).hexdigest()==a["sha256"],"artifact size/hash"
 z=zipfile.ZipFile(io.BytesIO(raw))
 assert len(z.infolist())==3 and sum(x.file_size for x in z.infolist())<1048576,"original three small evidence files"
 members=[]
 for info in z.infolist():
  assert not info.is_dir() and info.filename in ("javascript-tests.log","package-tests.log","toolchain.log"),info.filename
  assert not info.flag_bits&1,"unexpected encrypted ZIP member"
  data=z.read(info)
  text=data.decode("utf-8")
  members.append({"path":info.filename,"bytes":len(data),"sha256":hashlib.sha256(data).hexdigest(),"gitBlob":hashlib.sha1(b"blob "+str(len(data)).encode()+b"\0"+data).hexdigest(),"CRC32":info.CRC,"raw":text})
 result["artifacts"].append({"id":a["id"],"run":a["run"],"head":a["head"],"bytes":len(raw),"sha256":hashlib.sha256(raw).hexdigest(),"gitBlob":hashlib.sha1(b"blob "+str(len(raw)).encode()+b"\0"+raw).hexdigest(),"members":members,"downloadReturncode":p.returncode})
signal.alarm(0)
print(json.dumps(result,ensure_ascii=False))
