# Source-only proposal: reconstruct the already-verified row stream from one fixed index.
# No payload-tree read, extraction, host output file, or retirement action.
import os,pathlib,stat,socket,json,hashlib,signal,time,datetime,codecs,base64,subprocess,gzip,select,selectors
assert os.getuid()==999 and socket.gethostname()=="development-server" and __debug__
START=time.monotonic();DEADLINE=START+55
INDEX=pathlib.Path("/dev/shm/shortcuts-host48824027610-nested-3be487f3-01/nested-archive-index.json")
INDEX_BYTES=8975700
INDEX_SHA="9ead7745c52a7db251cfe4289263c44ecea98bb8aac7567ac3a1500671f39cee"
INDEX_GIT="e07506df28d6949b60d251f2edaecf03b0e96f31"
EXPECTED_FILES=28872;EXPECTED_BYTES=357835652;EXPECTED_DIRS=4399
EXPECTED_ROW_SHA="ab13e39e8f5832c25f5f95d1c858636b5a8cb0e8876837fd20d2dbe3493f2668"
EXPECTED_INDEX_ID={"device":26,"inode":244641,"uid":999,"gid":991,"mode":384,"bytes":8975700,"nlink":1,"mtimeNS":"1797013292054881892","ctimeNS":"1797013292054881892"}
CHUNK=65536;RSS_LIMIT=128*1024**2;ROW_LIMIT=8*1024**2
STDOUT_LIMIT=16*1024**2;STDERR_LIMIT=65536
PAGE=os.sysconf("SC_PAGE_SIZE");peak=0;active=None;active_identity=None;last_sample=0.0
commands=[];resource_samples=[];expected_git=None;published_git=None;custody=None
API="repos/davidpovarsky/hanlin-ai/git/blobs"
ENV=dict(os.environ);ENV["GH_PROMPT_DISABLED"]="1";ENV["GIT_TERMINAL_PROMPT"]="0"
def hard_exit(*_):
 if active is not None:
  try:os.killpg(active.pid,signal.SIGKILL)
  except ProcessLookupError:pass
 os._exit(124)
def interrupted(*_):raise InterruptedError("interrupted")
signal.signal(signal.SIGALRM,hard_exit)
signal.signal(signal.SIGTERM,interrupted);signal.signal(signal.SIGINT,interrupted)
signal.alarm(60)
def now():return datetime.datetime.now(datetime.timezone.utc).isoformat()
def current_rss():
 with open("/proc/self/statm") as f:return int(f.read().split()[1])*PAGE
def canonical(name):
 assert isinstance(name,str) and name and "\\" not in name and "\0" not in name
 p=pathlib.PurePosixPath(name)
 assert not p.is_absolute() and ".." not in p.parts and str(p)==name
 return name
def stable(s):
 return tuple(s)+(s.st_atime_ns,s.st_mtime_ns,s.st_ctime_ns,s.st_blocks,s.st_blksize,s.st_rdev)
def identity(s):
 return {"device":s.st_dev,"inode":s.st_ino,"uid":s.st_uid,"gid":s.st_gid,"mode":stat.S_IMODE(s.st_mode),"bytes":s.st_size,"nlink":s.st_nlink,"mtimeNS":str(s.st_mtime_ns),"ctimeNS":str(s.st_ctime_ns)}
def index_rows(pass_records):
 guard();before=INDEX.lstat()
 assert stat.S_ISREG(before.st_mode) and before.st_uid==999 and before.st_size==INDEX_BYTES
 assert INDEX.resolve(strict=True)==INDEX
 fd=os.open(INDEX,os.O_RDONLY|os.O_NOFOLLOW|os.O_NOATIME)
 sha=hashlib.sha256();git=hashlib.sha1(b"blob "+str(INDEX_BYTES).encode()+b"\0")
 total=0;buf="";eof=False;decoder=codecs.getincrementaldecoder("utf-8")();j=json.JSONDecoder()
 try:
  assert stable(os.fstat(fd))==stable(before)
  def fill():
   nonlocal total,buf,eof
   guard();raw=os.read(fd,CHUNK)
   total+=len(raw);assert total<=INDEX_BYTES
   sha.update(raw);git.update(raw)
   if raw:buf+=decoder.decode(raw)
   else:eof=True;buf+=decoder.decode(b"",final=True)
   assert len(buf)<=262144,"bounded JSON row buffer"
  def token():
   nonlocal buf
   while True:
    buf=buf.lstrip()
    if buf or eof:return
    fill()
  token();assert buf.startswith("[");buf=buf[1:];token()
  first=True
  while not buf.startswith("]"):
   if not first:
    assert buf.startswith(",");buf=buf[1:];token()
   while True:
    try:row,end=j.raw_decode(buf);break
    except json.JSONDecodeError:
     assert not eof;fill()
   assert isinstance(row,dict);buf=buf[end:];yield row
   first=False;token()
  buf=buf[1:]
  while not eof:fill()
  assert not buf.strip(),"trailing index data"
  assert total==INDEX_BYTES and sha.hexdigest()==INDEX_SHA and git.hexdigest()==INDEX_GIT
  assert stable(os.fstat(fd))==stable(before) and stable(INDEX.lstat())==stable(before)
  pass_records.append({"bytes":total,"sha256":sha.hexdigest(),"gitBlob":git.hexdigest(),"metadata":identity(before),"fullStatPreserved":True})
 finally:os.close(fd)

def frame(value):
 print(json.dumps(value,ensure_ascii=False,separators=(",",":")),flush=True)
def owned_group_rows(pgid):
 rows=[];count=0
 with os.scandir("/proc") as entries:
  for e in entries:
   if not e.name.isdigit():continue
   count+=1;assert count<=4096
   try:
    if e.stat(follow_symlinks=False).st_uid!=999:continue
    p=pathlib.Path(e.path)
    fields=(p/"stat").read_text().rsplit(")",1)[1].split()
    if int(fields[2])!=pgid:continue
    rss=int((p/"statm").read_text().split()[1])*PAGE
    rows.append({"pid":int(e.name),"pgid":int(fields[2]),"state":fields[0],"startTicks":fields[19],"rssBytes":rss})
   except FileNotFoundError:continue
 return rows
def sample(force=False):
 global peak,last_sample
 tick=time.monotonic()
 parent=current_rss()
 if active is None:
  peak=max(peak,parent);assert parent<=RSS_LIMIT
  return {"parentRSSBytes":parent,"ownedGroupRSSBytes":0,"inclusiveRSSBytes":parent,"members":[]}
 if not force and tick-last_sample<0.1:
  assert parent<=RSS_LIMIT
  return None
 rows=owned_group_rows(active.pid);total=parent+sum(x["rssBytes"] for x in rows)
 peak=max(peak,total);last_sample=time.monotonic()
 value={"atUTC":now(),"parentRSSBytes":parent,"ownedGroupRSSBytes":total-parent,"inclusiveRSSBytes":total,"members":rows}
 assert total<=RSS_LIMIT,"sampled inclusive current RSS guard"
 return value
def guard():
 assert time.monotonic()<DEADLINE,"55-second work deadline"
 return sample()
def stop_owned(p):
 try:os.killpg(p.pid,signal.SIGTERM)
 except ProcessLookupError:pass
 try:return p.communicate(timeout=3)
 except subprocess.TimeoutExpired:
  try:os.killpg(p.pid,signal.SIGKILL)
  except ProcessLookupError:pass
  return p.communicate(timeout=2)
def body_diagnostic(data):
 prefix=data[:8192].decode("utf-8","replace");redacted=0
 for line in prefix.splitlines():
  value=line.lstrip();lower=value.lower();key=value.partition(":")[0]
  header=":" in value and key and all(c.isascii() and (c.isalnum() or c=="-") for c in key) and key.lower() not in ("gh","error","warning")
  protocol=value.startswith(("<",">","*")) or value.upper().startswith(("HTTP/","GET ","POST ","PUT ","PATCH ","DELETE ","HEAD "))
  sensitive=any(x in lower for x in ("authorization","cookie","password","secret","token","credential","bearer ","basic ","signature=","access_key","@"))
  if header or protocol or sensitive:redacted+=1
 text=("[redacted body: protocol/header or sensitive content]" if redacted else prefix).encode("utf-8")[:8192].decode("utf-8","ignore")
 return {"text":text,"sourcePrefixBytes":min(len(data),8192),"completeSourceWithinBound":len(data)<=8192,
         "retainedUTF8Bytes":len(text.encode("utf-8")),"redactedLines":redacted,"policy":"Plain body prefix only; any protocol/header or sensitive line suppresses the whole prefix"}
def command(argv,input_bytes=None):
 global active,active_identity
 guard();began=time.monotonic()
 assert began+17<START+60,"insufficient time for API and owned cleanup"
 p=None;out=err=b"";observed=[];failure=None
 stdout_buf=bytearray();stderr_buf=bytearray();input_view=memoryview(input_bytes or b"")
 input_written=0;input_broken=False;stdin_pipe=None
 try:
  p=subprocess.Popen(argv,env=ENV,stdin=subprocess.PIPE if input_bytes is not None else subprocess.DEVNULL,
                     stdout=subprocess.PIPE,stderr=subprocess.PIPE,start_new_session=True)
  stdin_pipe=p.stdin
  active=p;active_identity={"pid":p.pid,"expectedPGID":p.pid,"pgid":None,"startTicks":None}
  frame({"kind":"index-export-child-created","atUTC":now(),"identity":active_identity,"argv":argv})
  assert os.getpgid(p.pid)==p.pid
  fields=pathlib.Path("/proc",str(p.pid),"stat").read_text().rsplit(")",1)[1].split()
  active_identity={"pid":p.pid,"expectedPGID":p.pid,"pgid":p.pid,"startTicks":fields[19]}
  frame({"kind":"index-export-child-start","atUTC":now(),"identity":active_identity,"argv":argv})
  resource_samples.append(sample(True))
  with selectors.DefaultSelector() as io:
   if p.stdin is not None:
    if input_bytes:io.register(p.stdin,selectors.EVENT_WRITE,"stdin")
    else:
     try:p.stdin.close()
     finally:
      if stdin_pipe.closed:p.stdin=None
   io.register(p.stdout,selectors.EVENT_READ,"stdout")
   io.register(p.stderr,selectors.EVENT_READ,"stderr")
   while io.get_map() or p.poll() is None:
    guard()
    left=min(began+12,DEADLINE)-time.monotonic()
    assert left>0,"12-second original gh API command deadline"
    if not io.get_map():
     time.sleep(min(0.1,left));continue
    for key,_ in io.select(min(0.1,left)):
     guard()
     assert time.monotonic()<min(began+12,DEADLINE),"12-second original gh API command deadline"
     if key.data=="stdin":
      try:
       amount=os.write(key.fd,input_view[input_written:input_written+select.PIPE_BUF])
       assert amount>0,"request stdin write made no progress"
       input_written+=amount
      except BrokenPipeError:
       input_broken=True
      if input_broken or input_written==len(input_view):
       io.unregister(key.fileobj)
       try:key.fileobj.close()
       except BrokenPipeError:input_broken=True
       finally:
        if key.fileobj.closed:p.stdin=None
     else:
      buf=stdout_buf if key.data=="stdout" else stderr_buf
      limit=STDOUT_LIMIT if key.data=="stdout" else STDERR_LIMIT
      data=os.read(key.fd,min(32768,limit-len(buf)+1))
      if data:
       buf.extend(data)
       assert len(buf)<=limit,"command output bounds"
      else:
       io.unregister(key.fileobj);key.fileobj.close()
  assert time.monotonic()<min(began+12,DEADLINE),"12-second original gh API command deadline"
  out,err=bytes(stdout_buf),bytes(stderr_buf)
  assert not input_broken and input_written==len(input_view),"request stdin was not fully delivered"
  assert len(out)<=STDOUT_LIMIT and len(err)<=STDERR_LIMIT
  resource_samples.append(sample(True))
  assert p.returncode==0,"gh API failed"
  for _ in range(2):
   rows=owned_group_rows(p.pid)
   observed.append({"atUTC":now(),"knownPIDExists":pathlib.Path("/proc",str(p.pid)).exists(),"ownedGroupMembers":rows})
   assert not observed[-1]["knownPIDExists"] and not rows,"owned API group remains"
   time.sleep(0.1)
 except BaseException as exc:
  failure=type(exc).__name__
  out,err=bytes(stdout_buf),bytes(stderr_buf)
  if p is not None:
   try:
    tail_out,tail_err=stop_owned(p);out+=tail_out;err+=tail_err
   except BaseException:pass
  raise
 finally:
  if p is not None:
   row={"argv":argv,"identity":active_identity,"exit":p.poll(),"seconds":time.monotonic()-began,
        "failure":failure,"stdinBytesExpected":len(input_view),"stdinBytesWritten":input_written,
        "stdinBrokenPipe":input_broken,"stdinPipeClosed":stdin_pipe.closed if stdin_pipe is not None else None,
        "stdoutBytes":len(out),"stdoutSHA256":hashlib.sha256(out).hexdigest(),
        "stderrBytes":len(err),"stderrSHA256":hashlib.sha256(err).hexdigest(),"closureSamples":observed,
        "stdoutBodyDiagnostic":body_diagnostic(out),"stderrBodyDiagnostic":body_diagnostic(err)}
   commands.append(row);frame({"kind":"index-export-command-terminal",**row})
   if p.poll() is not None and not owned_group_rows(p.pid):active=None;active_identity=None
 return out
def row_bytes(value):
 return (json.dumps(value,ensure_ascii=False,separators=(",",":"))+"\n").encode()
def gitblob(data):
 return hashlib.sha1(b"blob "+str(len(data)).encode()+b"\0"+data).hexdigest()

try:
 guard();initial=INDEX.lstat()
 assert identity(initial)==EXPECTED_INDEX_ID
 before=stable(initial)
 frame({"kind":"index-export-start","atUTC":now(),"pid":os.getpid(),"pgid":os.getpgrp(),
        "historicalComparisonReceipt":"17f12efa27a836e765b1f431d3fd348f6a730a94",
        "index":EXPECTED_INDEX_ID,"indexSHA256":INDEX_SHA,"expectedRowStreamSHA256":EXPECTED_ROW_SHA,
        "currentRSS":sample(True),"hardSeconds":60,"workSeconds":55,"apiSecondsEach":12,
        "inclusiveRSSLimitBytes":RSS_LIMIT,"streamChunkBytes":CHUNK,"hostOutputFiles":0})
 seen=set();directories=set();rows=bytearray();count=logical=0;index_passes=[]
 for item in index_rows(index_passes):
  name=canonical(item["path"]);assert name not in seen and not item.get("directory")
  size=item["bytes"];digest=item["sha256"]
  assert isinstance(size,int) and not isinstance(size,bool) and size>=0
  assert isinstance(digest,str) and len(digest)==64 and all(x in "0123456789abcdef" for x in digest)
  seen.add(name);directories.update(str(p) for p in pathlib.PurePosixPath(name).parents if str(p)!=".")
  count+=1;logical+=size;assert count<=EXPECTED_FILES and logical<=EXPECTED_BYTES
  rows.extend(row_bytes([name,"file",size,digest,True]))
  assert len(rows)<=ROW_LIMIT;guard()
 assert count==EXPECTED_FILES and logical==EXPECTED_BYTES and len(directories)==EXPECTED_DIRS
 for name in sorted(directories):
  rows.extend(row_bytes([name,"directory",None,None,True]));assert len(rows)<=ROW_LIMIT;guard()
 assert stable(INDEX.lstat())==before
 row_sha=hashlib.sha256(rows).hexdigest();assert row_sha==EXPECTED_ROW_SHA
 expected_git=gitblob(rows)
 frame({"kind":"index-export-row-stream-ready","atUTC":now(),"rows":count+len(directories),
        "bytes":len(rows),"gitBlob":expected_git,"sha256":row_sha,"reconstructedFromIndexOnly":True,
        "historicalPayloadChecksReplayed":False})
 del seen,directories
 guard()
 compressed=gzip.compress(rows,compresslevel=9,mtime=0);guard()
 assert len(compressed)<len(rows)<=ROW_LIMIT and compressed[:3]==b"\x1f\x8b\x08" and compressed[4:8]==b"\0"*4
 custody={"encoding":"gzip","compressionLevel":9,"mtime":0,"headerHex":compressed[:10].hex(),
          "bytes":len(compressed),"sha256":hashlib.sha256(compressed).hexdigest(),"gitBlob":gitblob(compressed)}
 frame({"kind":"index-export-gzip-custody-ready","atUTC":now(),"custodyObject":custody,
        "rowStreamGitBlob":expected_git,"rowStreamBytes":len(rows),"rowStreamSHA256":row_sha})
 request=json.dumps({"content":base64.b64encode(compressed).decode(),"encoding":"base64"},separators=(",",":")).encode()
 assert len(request)<=STDOUT_LIMIT;guard()
 posted=command(["/usr/bin/gh","api","--method","POST",API,"--input","-"],request)
 del request
 response=json.loads(posted);assert response["sha"]==custody["gitBlob"];published_git=response["sha"]
 del posted,response
 guard()
 returned=command(["/usr/bin/gh","api",API+"/"+custody["gitBlob"]])
 full=json.loads(returned);guard();assert full["sha"]==custody["gitBlob"] and full["size"]==custody["bytes"] and full["encoding"]=="base64"
 restored=base64.b64decode(full["content"]);guard()
 assert restored==compressed and hashlib.sha256(restored).hexdigest()==custody["sha256"] and gitblob(restored)==custody["gitBlob"]
 expanded=gzip.decompress(restored);guard()
 assert expanded==rows and len(expanded)<=ROW_LIMIT and hashlib.sha256(expanded).hexdigest()==EXPECTED_ROW_SHA and gitblob(expanded)==expected_git
 del expanded,restored,full,returned
 guard();assert stable(INDEX.lstat())==before
 assert active is None
 frame({"kind":"index-export-terminal","status":"PASS_RECONSTRUCTED_GZIP_CUSTODY_DURABLE_FULL_READBACK",
        "atUTC":now(),"durationSeconds":time.monotonic()-START,"pid":os.getpid(),"pgid":os.getpgrp(),
        "rowStream":{"computedGitBlob":expected_git,"bytes":len(rows),"sha256":row_sha,
                     "fileRows":EXPECTED_FILES,"directoryRows":EXPECTED_DIRS,"directBlobPublished":False,"decompressedReadbackExact":True},
        "custodyObject":{"repository":"davidpovarsky/hanlin-ai",**custody,"fullReadbackExact":True},
        "indexPasses":index_passes,"finalIndexFullStatPreserved":True,"sampledInclusiveCurrentRSSPeakBytes":peak,
        "resourceSamples":resource_samples,"commands":commands,"originalGitHubBlobRoute":True,
        "payloadTreeReads":0,"newHostFiles":0,"extractions":0,"deletions":0,"retirementAuthorized":False,
        "limits":"Sampled current parent plus currently visible owned API group RSS; not a kernel quota or proof against unseen detached descendants. Root still verifies controller/known-group physical closure. No automatic retry after uncertain publication."})
 signal.alarm(0)
except BaseException as exc:
 if active is not None:
  try:stop_owned(active)
  except BaseException:pass
 frame({"kind":"index-export-failure","type":type(exc).__name__,"message":str(exc)[:500],
        "atUTC":now(),"seconds":time.monotonic()-START,"expectedRowGitBlob":expected_git,
        "expectedCompressedCustody":custody,"observedPublishedGitBlob":published_git,"activeChild":active_identity,"commands":commands,
        "payloadTreeReads":0,"retirementAuthorized":False,"retryAuthorized":False})
 raise
