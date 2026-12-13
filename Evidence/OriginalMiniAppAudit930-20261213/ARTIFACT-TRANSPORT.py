import sys,json,hashlib,urllib.request,urllib.parse,io,zipfile,stat,subprocess,time,datetime,base64,os
started=time.monotonic()
D=json.loads(sys.argv[1])
assert D["artifactID"]==16688554885
assert urllib.parse.urlparse(D["url"]).scheme=="https"
g="/usr/bin/gh"
b=open(g,"rb").read()
assert len(b)==41373856 and hashlib.sha256(b).hexdigest()=="8b9e0e460b7373a42296b83d2683b12af7f2c6e0c7007d01252fc066acbf83cb"
del b
with urllib.request.urlopen(D["url"],timeout=20) as r: payload=r.read(4*1024*1024+1)
assert len(payload)==2371281
assert hashlib.sha256(payload).hexdigest()=="79c5d7ed2bbb56ceae8418c765e70e4247dc9bbe7151115fab272a1f3d6c467b"
z=zipfile.ZipFile(io.BytesIO(payload))
rows=z.infolist()
assert len(rows)==41 and len({x.filename for x in rows})==41
assert sum(x.file_size for x in rows)<=32*1024*1024
for x in rows:
 assert not x.is_dir() and not x.filename.startswith("/") and ".." not in x.filename.split("/") and "\\" not in x.filename
 assert not stat.S_ISLNK(x.external_attr>>16)
 assert x.file_size<=8*1024*1024
print(json.dumps({"kind":"archive","artifactID":D["artifactID"],"at":datetime.datetime.now(datetime.timezone.utc).isoformat(),"bytes":len(payload),"sha256":hashlib.sha256(payload).hexdigest(),"files":len(rows),"uncompressed":sum(x.file_size for x in rows),"extracted":False,"sourceCommandsExecuted":False}),flush=True)
for x in rows:
 assert time.monotonic()-started<100,"transport budget exhausted"
 data=z.read(x)
 expected=hashlib.sha1(b"blob "+str(len(data)).encode()+b"\0"+data).hexdigest()
 inp=json.dumps({"content":base64.b64encode(data).decode(),"encoding":"base64"}).encode()
 p=subprocess.run([g,"api","--method","POST","repos/davidpovarsky/hanlin-ai/git/blobs","--input","-"],input=inp,stdout=subprocess.PIPE,stderr=subprocess.PIPE,timeout=15)
 assert p.returncode==0, "blob publication failed for "+x.filename+": "+p.stderr[:800].decode(errors="replace")
 out=json.loads(p.stdout);assert out["sha"]==expected
 print(json.dumps({"kind":"member","path":x.filename,"bytes":len(data),"sha256":hashlib.sha256(data).hexdigest(),"git":expected}),flush=True)
print(json.dumps({"kind":"complete","elapsedSeconds":time.monotonic()-started,"files":len(rows),"sourceCommandsExecuted":False,"sourceFilesystemMutated":False}),flush=True)
