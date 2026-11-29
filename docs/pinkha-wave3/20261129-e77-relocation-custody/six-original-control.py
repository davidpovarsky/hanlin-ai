import os,sys,io,json,time,hashlib,stat,selectors,subprocess,signal,zipfile,base64,re
sys.dont_write_bytecode=True
MIB=1024*1024
START=time.monotonic()
END=START+135
MAX_ZIP=80*MIB
EXACT_ZIP=77398215
ZIP_SHA="84d304fcf2eee3edbccba4a4acc44c53521ed05e205b2f3c14c450b79d1e95a5"
RECEIPT="app-split-evidence/composition-prepare.receipt.json"
RECEIPT_BYTES=113029
RECEIPT_SHA="b5c9e00f1c972f0bac508ae92b476b4a21ecfc8fcd67a202dfeb5f4b5ca5f487"
R={"schema":"hanlin-original-artifact-memory-intake-v1","status":"RUNNING","artifactID":15327946464,"runID":46306224541,"jobID":141482085159,"commit":"e77ccaa7b534d87d6ea77d9ea4fc9072bc79b815","requests":[],"artifactFilesWritten":0,"sourceMutation":False,"failure":None}
minimumMemory=None
def require(value,message):
 if not value:raise ValueError(message)
def memory():
 global minimumMemory
 values={}
 with open("/proc/meminfo","rt") as stream:
  for line in stream:
   fields=line.split()
   if fields and fields[0]=="MemAvailable:":values["available"]=int(fields[1])*1024
 require("available" in values,"MemAvailable_missing")
 n=values["available"];minimumMemory=n if minimumMemory is None else min(minimumMemory,n)
 return n
def check():
 require(time.monotonic()<END,"135s_work_deadline_with_15s_cleanup_headroom")
 require(memory()>=256*MIB,"256MiB_live_memory_floor")
def absent(pid):
 try:os.killpg(pid,0)
 except ProcessLookupError:return True
 except PermissionError:return False
 return False
def cleanup(p,row):
 if p is None or row.get("closureObserved"):return
 for sig,seconds in ((signal.SIGTERM,2),(signal.SIGKILL,3)):
  if absent(p.pid):row["allKnownGroupsClosed"]=True;row["closureObserved"]=True;break
  try:os.killpg(p.pid,sig);row["signals"].append({"pgid":p.pid,"signal":int(sig)})
  except ProcessLookupError:pass
  try:p.wait(timeout=seconds)
  except subprocess.TimeoutExpired:pass
  stop=time.monotonic()+seconds
  while time.monotonic()<stop:
   if absent(p.pid):row["allKnownGroupsClosed"]=True;row["closureObserved"]=True;break
   time.sleep(.05)
  if row.get("closureObserved"):break
 try:p.wait(timeout=1)
 except subprocess.TimeoutExpired:pass
 if not row.get("closureObserved"):row["allKnownGroupsClosed"]=absent(p.pid);row["closureObserved"]=row["allKnownGroupsClosed"]

def gh(role,args,cap,payload=None):
 check()
 require(len(R["requests"])<3,"one_download_one_blob_create_one_readback_only")
 argv=["/usr/sbin/runuser","-u","ubuntu","--","/usr/local/bin/gh","api"]+args
 row={"role":role,"argv":argv,"signals":[],"startedUnix":time.time(),"allKnownGroupsClosed":True}
 R["requests"].append(row)
 p=None; selector=None; failure=None;out=io.BytesIO();err=bytearray();sent=0;phase=time.monotonic()
 try:
  p=subprocess.Popen(argv,cwd="/",stdin=subprocess.PIPE if payload is not None else subprocess.DEVNULL,
      stdout=subprocess.PIPE,stderr=subprocess.PIPE,start_new_session=True)
  row["process"]={"pid":p.pid,"pgid":p.pid};row["allKnownGroupsClosed"]=False
  selector=selectors.DefaultSelector()
  for stream,tag in ((p.stdout,"stdout"),(p.stderr,"stderr")):
   os.set_blocking(stream.fileno(),False);selector.register(stream,selectors.EVENT_READ,tag)
  if payload is not None:
   os.set_blocking(p.stdin.fileno(),False);selector.register(p.stdin,selectors.EVENT_WRITE,"stdin")
  while selector.get_map():
   check()
   for key,mask in selector.select(.1):
    if key.data=="stdin":
     try:n=os.write(key.fileobj.fileno(),memoryview(payload)[sent:sent+65536])
     except BrokenPipeError:selector.unregister(key.fileobj);key.fileobj.close();raise ValueError("gh_stdin_broken")
     sent+=n
     if sent==len(payload):selector.unregister(key.fileobj);key.fileobj.close()
     continue
    block=os.read(key.fileobj.fileno(),65536)
    if not block:selector.unregister(key.fileobj);continue
    if key.data=="stdout":
     require(out.tell()+len(block)<=cap,"bounded_stdout_cap");out.write(block)
    else:
     require(len(err)+len(block)<=65536,"bounded_stderr_cap");err.extend(block)
  p.wait(timeout=max(.01,min(1,END-time.monotonic())))
  row["returncode"]=p.returncode
  require(p.returncode==0,"original_gh_command_nonzero")
  require(payload is None or sent==len(payload),"complete_blob_input")
 except BaseException as caught:
  failure=caught;row["failure"]={"type":type(caught).__name__,"message":str(caught)}
 finally:
  if selector is not None:selector.close()
  cleanup(p,row)
  if p is not None:
   row["directChildReturnCode"]=p.poll()
   if p.poll() is None:row["allKnownGroupsClosed"]=False
   for stream in (p.stdin,p.stdout,p.stderr):
    if stream is not None and not stream.closed:stream.close()
  row["stdoutBytes"]=out.tell();row["stdoutSHA256"]=hashlib.sha256(out.getbuffer()).hexdigest()
  row["stderrBytes"]=len(err);row["stderrSHA256"]=hashlib.sha256(err).hexdigest()
  row["elapsedSeconds"]=time.monotonic()-phase
 if failure is not None:raise failure
 require(row.get("closureObserved") is True and row["allKnownGroupsClosed"],"positive_owned_group_absence")
 out.seek(0);return out
def ref(data):
 return {"bytes":len(data),"sha256":hashlib.sha256(data).hexdigest()}
def alarm(signum,frame):raise TimeoutError("150s_total_memory_intake_deadline")
signal.signal(signal.SIGALRM,alarm);signal.alarm(150)
try:
 require(os.geteuid()==0,"existing_root_controller_identity")
 initial=memory();require(initial>=512*MIB,"512MiB_fresh_memory_admission")
 R["memoryAdmission"]={"MemAvailable":initial,"required":512*MIB,"liveFloor":256*MIB}
 response=gh("one_preserved_e77_Git_bundle_read",["repos/davidpovarsky/hanlin-ai/git/blobs/473a362676682cec85cdd73440a34fc0f951d489"],12*MIB).getvalue()
 returned=json.loads(response);require(returned.get("encoding")=="base64","Git_encoding")
 body=base64.b64decode(returned["content"],validate=False)
 require(returned.get("sha")=="473a362676682cec85cdd73440a34fc0f951d489" and len(body)==returned.get("size")==7390358 and hashlib.sha256(body).hexdigest()=="9a9c482178a4550afe519294064121762d42f8d45032df334db83c713bb01774" and hashlib.sha1(b"blob 7390358\0"+body).hexdigest()==returned["sha"],"whole_e77_custody")
 bundle=json.loads(body)
 wanted={"app-split-evidence/composition-host-reuse-explicit-reuse-six-regressions.log","app-split-evidence/composition-host-reuse-explicit-reuse-six-regressions.command.json"}
 rows=[r for r in bundle["originals"] if r["path"] in wanted]
 require(len(rows)==2 and sum(r["bytes"] for r in rows)<=8192,"finite_original_six_evidence")
 for row in rows:
  data=base64.b64decode(row["base64"],validate=True)
  require(ref(data)=={k:row[k] for k in ("bytes","sha256")},"whole_original_six")
  data.decode("utf-8")
 R["selectedOriginals"]=rows
 R["originalBundle"]={"gitBlob":returned["sha"],**ref(body)}
 R["status"]="PASS_ORIGINAL_MEMORY_INTAKE_AND_GIT_CUSTODY"
except BaseException as caught:
 R["status"]="FAIL_NO_RETRY";R["failure"]={"type":type(caught).__name__,"message":str(caught)}
finally:
 R["elapsedSeconds"]=time.monotonic()-START;R["minimumMemAvailable"]=minimumMemory
 R["allKnownGroupsClosed"]=all(x.get("closureObserved") and x.get("allKnownGroupsClosed") for x in R["requests"])
 R["finishedUnix"]=time.time()
 signal.alarm(0)
 print(json.dumps(R,sort_keys=True,separators=(",",":")),flush=True)
sys.exit(0 if R["status"]=="PASS_ORIGINAL_MEMORY_INTAKE_AND_GIT_CUSTODY" and R["allKnownGroupsClosed"] else 1)
