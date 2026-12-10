"""Root-only SSH transport storage adapter; no observer validation or Mac writes.
BINDING and DISPATCH_BYTES remain explicit late-bound data. Only this collector
owns the retained raw-file descriptors; the SSH child receives nonblocking pipes.
Original operation deadlines are followed by at most two seconds of direct-child
reaping. An incomplete capture never supplies complete-stream terminal aliases.
"""
import base64,datetime,hashlib,json,os,pathlib,re,selectors,stat,subprocess,time
RELAY=pathlib.Path('/dev/shm/shortcuts-share-e959-1f1-3be487f3-relay01')
PHASE_SECONDS={'upload01':45,'stage01':45,'poststage01':45,'manual01':45,'postmanual01':45,'activation-generate01':45,'postcas-generate01':45,'generate01':100,'postgeneration01':45,'activation-overlay01':45,'overlay01':100,'postoverlay01':45}
RELAY_LIMIT=4*1024**2
METADATA_RESERVE=65536
BINDING_LIMIT=16384
LAUNCH_LIMIT=4096
TERMINAL_LIMIT=32768
CHUNK=65536
REAP_SECONDS=2
def utc():return datetime.datetime.now(datetime.timezone.utc).isoformat()
def h(b):return hashlib.sha256(b).hexdigest()
def directory(p):
 s=p.lstat()
 assert stat.S_ISDIR(s.st_mode) and s.st_uid==0 and stat.S_IMODE(s.st_mode)==0o700 and s.st_dev==26
 return s
def identity(p,limit):
 s=p.lstat()
 assert stat.S_ISREG(s.st_mode) and s.st_uid==0 and s.st_nlink==1 and s.st_dev==26 and stat.S_IMODE(s.st_mode)==0o600
 assert type(limit) is int and 0<=s.st_size<=limit
 fd=os.open(p,os.O_RDONLY|os.O_NOFOLLOW)
 sha=hashlib.sha256();blob=hashlib.sha1(b'blob '+str(s.st_size).encode()+b'\0');count=0
 with os.fdopen(fd,'rb',buffering=0) as f:
  opened=os.fstat(f.fileno())
  while count<s.st_size:
   chunk=f.read(min(CHUNK,s.st_size-count))
   assert chunk,"retained file shortened during identity read"
   sha.update(chunk);blob.update(chunk);count+=len(chunk)
  inside=os.fstat(f.fileno())
 a=p.lstat()
 key=lambda x:(x.st_dev,x.st_ino,x.st_mode,x.st_uid,x.st_nlink,x.st_size,x.st_mtime_ns)
 assert key(s)==key(opened)==key(inside)==key(a) and count==s.st_size
 return {'path':str(p),'bytes':count,'sha256':sha.hexdigest(),'gitBlob':blob.hexdigest(),'mode':stat.S_IMODE(a.st_mode),'uid':a.st_uid,'nlink':a.st_nlink,'device':a.st_dev,'inode':a.st_ino,'mtimeNS':a.st_mtime_ns}
def create_file(p):
 return os.fdopen(os.open(p,os.O_WRONLY|os.O_CREAT|os.O_EXCL|os.O_NOFOLLOW,0o600),'wb',buffering=0)
def write_all(fd,raw):
 view=memoryview(raw);written=0
 while written<len(view):
  n=os.write(fd,view[written:])
  if n<=0:raise OSError("zero-length write")
  written+=n
def save(p,obj,limit):
 raw=(json.dumps(obj,indent=2,sort_keys=True)+'\n').encode()
 assert len(raw)<=limit,"metadata exceeds its reserved bound"
 with create_file(p) as f:
  write_all(f.fileno(),raw);os.fsync(f.fileno())
 return identity(p,limit)
def relay_allocation():
 total=0;count=0;pending=[RELAY]
 while pending:
  item=pending.pop();s=item.lstat();count+=1
  assert count<=256,"relay metadata census exceeds its finite bound"
  assert s.st_dev==26 and s.st_uid==0 and not stat.S_ISLNK(s.st_mode)
  total+=s.st_blocks*512
  assert total<=RELAY_LIMIT,"relay already exceeds its allocation cap"
  if stat.S_ISDIR(s.st_mode):
   assert stat.S_IMODE(s.st_mode)==0o700
   with os.scandir(item) as entries:
    for entry in entries:
     assert count+len(pending)<256,"relay metadata census exceeds its finite bound"
     pending.append(pathlib.Path(entry.path))
  else:
   assert stat.S_ISREG(s.st_mode) and s.st_nlink==1 and stat.S_IMODE(s.st_mode)==0o600
 return total
assert isinstance(BINDING,dict) and isinstance(DISPATCH_BYTES,bytes)
phase=BINDING['phase'];assert phase in PHASE_SECONDS
assert BINDING['outerSeconds']==PHASE_SECONDS[phase]
assert BINDING['dispatchBytes']==len(DISPATCH_BYTES) and re.fullmatch('[0-9a-f]{64}',BINDING['dispatchSHA256']) and h(DISPATCH_BYTES)==BINDING['dispatchSHA256']
assert BINDING['target']=='scaleway-mac-2' and BINDING['scope']=='ORIGINAL_SSH_TRANSPORT_RAW_CAPTURE_ONLY'
assert BINDING['relayScope']=='msg-8a2605a89f7049f5a632c0deab1336fa'
assert 0<BINDING['maximumExpectedCaptureBytes']<=2*1024**2
assert type(BINDING['maximumExpectedCaptureBytes']) is int
assert len((json.dumps(BINDING,indent=2,sort_keys=True)+'\n').encode())<=BINDING_LIMIT
directory(RELAY);assert os.stat('/mnt/development').st_dev!=26
mem={line.split(':',1)[0]:int(line.split()[1])*1024 for line in pathlib.Path('/proc/meminfo').read_text().splitlines() if line.split(':',1)[0]=='MemAvailable'}
sv=os.statvfs(RELAY)
assert 0<sv.f_frsize<=4096,"64 KiB reserve assumes allocation units no larger than 4 KiB"
retained=relay_allocation()
assert mem['MemAvailable']>=1024**3 and sv.f_bavail*sv.f_frsize>=BINDING['maximumExpectedCaptureBytes']+65536
assert retained+BINDING['maximumExpectedCaptureBytes']+65536<=4*1024**2
out=RELAY/phase;assert not os.path.lexists(out)
out.mkdir(mode=0o700);assert directory(out).st_blocks*512<=4096
argv=['/usr/bin/sudo','-n','-u','ubuntu','/usr/bin/ssh','-T','-o','BatchMode=yes','-o','ConnectTimeout=5','-o','StrictHostKeyChecking=yes','scaleway-mac-2','bash','-s']
terminal={'scope':'ORIGINAL_SSH_TRANSPORT_RAW_CAPTURE_ONLY','phase':phase,'startedAtUTC':utc(),'collectorPID':os.getpid(),'collectorPGID':os.getpgrp(),'argv':argv,'outerSeconds':BINDING['outerSeconds'],'binding':None,'MemAvailableBefore':mem['MemAvailable'],'tmpfsFreeBefore':sv.f_bavail*sv.f_frsize,'retainedRelayAllocatedBefore':retained,'timedOut':False,'returncode':None,'remoteAcceptance':False,'retryExecuted':False,'dispatchSHA256':BINDING['dispatchSHA256'],'localReapLimitSeconds':REAP_SECONDS,'captureLimitBytes':BINDING['maximumExpectedCaptureBytes'],'captureLimitExceeded':False,'captureErrors':[],'additionalCaptureErrors':0,'signalsToDirectChild':[],'knownProcessPhysicalClosureRequired':True,'remoteClosureClaim':False}
t=time.monotonic();deadline=t+BINDING['outerSeconds'];p=None;selector=None
pipes={};writers={};written={'stdout':0,'stderr':0};observed={'stdout':0,'stderr':0};eof={'stdout':False,'stderr':False};sent=0
raw_paths={name:out/(name+'.raw') for name in ('stdout','stderr')}
def error(where,exc):
 row={'where':where,'type':type(exc).__name__,'message':str(exc)[:256]}
 if 'captureError' not in terminal:terminal['captureError']=row
 if len(terminal['captureErrors'])<8:terminal['captureErrors'].append(row)
 else:terminal['additionalCaptureErrors']+=1
def close_pipe(name):
 pipe=pipes.pop(name,None)
 if pipe is None:return
 if selector is not None:
  try:selector.unregister(pipe)
  except KeyError:pass
  except BaseException as exc:error('unregister '+name,exc)
 try:pipe.close()
 except BaseException as exc:error('close pipe '+name,exc)
def append_raw(name,data):
 view=memoryview(data);offset=0
 while offset<len(view):
  n=os.write(writers[name].fileno(),view[offset:])
  if n<=0:raise OSError("zero-length raw write")
  written[name]+=n;offset+=n
try:
 terminal['binding']=save(out/'BINDING.json',BINDING,BINDING_LIMIT)
 for name in ('stdout','stderr'):
  writers[name]=create_file(raw_paths[name])
  assert not os.get_inheritable(writers[name].fileno())
 selector=selectors.DefaultSelector()
 p=subprocess.Popen(argv,stdin=subprocess.PIPE,stdout=subprocess.PIPE,stderr=subprocess.PIPE,bufsize=0,close_fds=True,start_new_session=True)
 terminal['transportPID']=p.pid
 pipes={'stdin':p.stdin,'stdout':p.stdout,'stderr':p.stderr}
 terminal['transportPGID']=os.getpgid(p.pid)
 for name,pipe in pipes.items():
  event=selectors.EVENT_WRITE if name=='stdin' else selectors.EVENT_READ
  os.set_blocking(pipe.fileno(),False);selector.register(pipe,event,name)
 save(out/'LAUNCHED.json',{'atUTC':utc(),'collectorPID':os.getpid(),'transportPID':p.pid,'transportPGID':terminal['transportPGID'],'dispatchSHA256':BINDING['dispatchSHA256']},LAUNCH_LIMIT)
 dispatch=memoryview(DISPATCH_BYTES)
 while True:
  if 'stdin' in pipes and sent==len(DISPATCH_BYTES):close_pipe('stdin')
  remaining=deadline-time.monotonic()
  if remaining<=0:terminal['timedOut']=True;break
  if 'captureError' in terminal:break
  if not pipes:
   if p.poll() is not None:break
   try:p.wait(timeout=remaining)
   except subprocess.TimeoutExpired:terminal['timedOut']=True
   break
  for key,_ in selector.select(remaining):
   if 'captureError' in terminal:break
   if time.monotonic()>=deadline:terminal['timedOut']=True;break
   name=key.data
   if name not in pipes:continue
   if name=='stdin':
    try:n=os.write(key.fd,dispatch[sent:sent+CHUNK])
    except (BlockingIOError,InterruptedError):continue
    except BrokenPipeError:
     terminal['stdinClosedEarly']=True;close_pipe('stdin');continue
    if n<=0:raise OSError("zero-length stdin write")
    sent+=n
   else:
    capacity=BINDING['maximumExpectedCaptureBytes']-sum(written.values())
    assert capacity>=0
    try:chunk=os.read(key.fd,min(CHUNK,capacity+1))
    except (BlockingIOError,InterruptedError):continue
    if not chunk:eof[name]=True;close_pipe(name);continue
    observed[name]+=len(chunk)
    keep=min(capacity,len(chunk))
    append_raw(name,chunk[:keep])
    if len(chunk)>keep:
     terminal['captureLimitExceeded']=True
     terminal['overflowProbe']={'stream':name,'streamOffset':written[name],'base64':base64.b64encode(chunk[keep:]).decode(),'bytes':len(chunk)-keep}
     assert terminal['overflowProbe']['bytes']==1
     break
  if terminal['timedOut'] or terminal['captureLimitExceeded'] or 'captureError' in terminal:break
except BaseException as exc:
 error('capture',exc)
finally:
 terminal['operationElapsedSeconds']=time.monotonic()-t
 # Closing an unbuffered stdin pipe cannot send any remaining dispatch bytes.
 close_pipe('stdin')
 reap_started=time.monotonic()
 if p is not None:
  try:
   if p.poll() is None:
    try:p.kill();terminal['signalsToDirectChild'].append({'pid':p.pid,'signal':'SIGKILL','atUTC':utc()})
    except ProcessLookupError:pass
    p.wait(timeout=max(0,REAP_SECONDS-(time.monotonic()-reap_started)))
  except subprocess.TimeoutExpired:
   terminal['directChildReapTimedOut']=True
  except BaseException as exc:error('direct child reap',exc)
  terminal['returncode']=p.returncode
  terminal['directChildReaped']=p.returncode is not None
 terminal['localReapElapsedSeconds']=time.monotonic()-reap_started
 # A descendant may still hold its pipe end. It never received the raw-file FDs.
 for name in tuple(pipes):close_pipe(name)
 if selector is not None:
  try:selector.close()
  except BaseException as exc:error('selector close',exc)
 for name,writer in writers.items():
  try:os.fsync(writer.fileno())
  except BaseException as exc:error('fsync '+name,exc)
  try:writer.close()
  except BaseException as exc:error('close raw '+name,exc)
terminal['dispatchBytesSent']=sent
terminal['dispatchCompletelySent']=sent==len(DISPATCH_BYTES)
terminal['observedStreamBytes']=observed
terminal['writtenStreamBytes']=written
terminal['streamEOF']=eof
terminal['rawPaths']={name:str(path) for name,path in raw_paths.items()}
for name,path in raw_paths.items():
 try:
  row=identity(path,BINDING['maximumExpectedCaptureBytes'])
  assert row['bytes']==written[name],"retained bytes disagree with collector writes"
  terminal[name]=row
 except BaseException as exc:
  terminal[name]=None;error('final identity '+name,exc)
try:
 directory(RELAY);directory(out)
 terminal['retainedRelayAllocatedBeforeTerminal']=relay_allocation()
 assert terminal['retainedRelayAllocatedBeforeTerminal']+TERMINAL_LIMIT<=RELAY_LIMIT
except BaseException as exc:error('relay final allocation',exc)
terminal['finishedAtUTC']=utc();terminal['elapsedSeconds']=time.monotonic()-t
terminal['rawCapturedBytes']=sum(row['bytes'] for row in (terminal['stdout'],terminal['stderr']) if row is not None)
terminal['captureWithinForecast']=not terminal['captureLimitExceeded'] and terminal['rawCapturedBytes']<=BINDING['maximumExpectedCaptureBytes']
terminal['captureComplete']=bool(p is not None and terminal['returncode'] is not None and terminal['dispatchCompletelySent'] and all(eof.values()) and not terminal['timedOut'] and not terminal['captureLimitExceeded'] and 'captureError' not in terminal)
terminal['transportTimeout']=terminal['timedOut']
# Original observer aliases name only complete, stable streams. Partial raw files
# remain preserved in stdout/stderr/rawPaths but cannot pass the old files[] join.
terminal['files']=[terminal['stdout'],terminal['stderr']] if terminal['captureComplete'] else []
terminal['filesScope']='COMPLETE_STABLE_CAPTURE_STREAMS_ONLY'
terminal['status']='TRANSPORT_CAPTURE_PRESERVED_REMOTE_ACCEPTANCE_NOT_ASSESSED' if terminal['captureComplete'] else 'TRANSPORT_CAPTURE_INCOMPLETE_REMOTE_ACCEPTANCE_NOT_ASSESSED'
terminal['transportSucceeded']=terminal['captureComplete'] and terminal['returncode']==0
terminal_identity=None
try:terminal_identity=save(out/'TERMINAL.json',terminal,TERMINAL_LIMIT)
except BaseException as exc:
 error('terminal retention',exc)
 terminal['captureComplete']=False;terminal['transportSucceeded']=False;terminal['files']=[]
 terminal['status']='TRANSPORT_TERMINAL_RETENTION_FAILED_REMOTE_ACCEPTANCE_NOT_ASSESSED'
 # A partial TERMINAL.json is never overwritten or promoted as an exact receipt.
 terminal['terminalPath']=str(out/'TERMINAL.json')
summary={'terminal':terminal_identity,'transportPID':terminal.get('transportPID'),'transportPGID':terminal.get('transportPGID'),'returncode':terminal['returncode'],'timedOut':terminal['timedOut'],'stdout':terminal['stdout'],'stderr':terminal['stderr'],'status':terminal['status'],'captureWithinForecast':terminal['captureWithinForecast'],'captureComplete':terminal['captureComplete'],'knownProcessPhysicalClosureRequired':True,'remoteAcceptance':False}
if terminal_identity is None:summary['retentionFailureTerminal']=terminal
summary_raw=json.dumps(summary,sort_keys=True)
assert len(summary_raw.encode())<=TERMINAL_LIMIT
print(summary_raw,flush=True)
raise SystemExit(0 if terminal_identity is not None and terminal['transportSucceeded'] else 1)
