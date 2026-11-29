import os,sys,io,json,time,hashlib,stat,selectors,subprocess,signal,zipfile,base64,re,struct
sys.dont_write_bytecode=True
MIB=1024*1024
START=time.monotonic()
END=START+135
MAX_ZIP=24*MIB
R={"schema":"hanlin-mode-only-zip-reproduction-v1","status":"RUNNING","requests":[],"artifactFilesWritten":0,"sourceMutation":False,"failure":None}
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
 require(len(R["requests"])<2,"exactly_two_original_donor_downloads_only")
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
 initial=memory();R["memoryAdmission"]={"MemAvailable":initial,"required":512*MIB,"liveFloor":256*MIB,"perArchiveCap":MAX_ZIP}
 print(json.dumps({"stage":"memory_admission",**R["memoryAdmission"],"artifactFilesWritten":0}),flush=True)
 require(initial>=512*MIB,"512MiB_fresh_memory_admission")
 donors=json.loads(r'''[{"assetID":808003417,"bytes":2220184,"sha256":"813426d03e3fbce37346923554ee3abb169d0afe3adbc263e68de4e2386304b7","target":"ReactNativeHeaders","memberCount":1915,"changes":[{"name":"ReactNativeHeaders.xcframework/ios-arm64/Headers/","externalAttr":1103101952,"afterExternalAttr":1106051072},{"name":"ReactNativeHeaders.xcframework/ios-arm64_x86_64-simulator/Headers/","externalAttr":1103101952,"afterExternalAttr":1106051072}],"expectedFailureSHA256":"7a3f4b8b843a1366395f85fb7a2f851874467f9281a7cdaea9d8736579af2e9e"},{"assetID":808003470,"bytes":21788218,"sha256":"1dbe7763a2f14aebe5c4e0e6917d711a44604c7c30b3b677b7f7432621f4e7af","target":"React","memberCount":7626,"changes":[{"name":"React.xcframework/ios-arm64/React.framework/Headers/","externalAttr":1103101952,"afterExternalAttr":1106051072},{"name":"React.xcframework/ios-arm64_x86_64-simulator/React.framework/Headers/","externalAttr":1103101952,"afterExternalAttr":1106051072}],"expectedFailureSHA256":"8e7ae2b64b8e3be6293df7a8523253b9a5d837198438db680c7b77f9c858556e"}]''')
 R["observations"]=[]
 for donor in donors:
  archive=gh("original_"+donor["target"]+"_asset",
   ["repos/davidpovarsky/hanlin-ai/releases/assets/"+str(donor["assetID"]),"-H","Accept: application/octet-stream"],MAX_ZIP)
  require(archive.getbuffer().nbytes==donor["bytes"] and hashlib.sha256(archive.getbuffer()).hexdigest()==donor["sha256"],"exact_original_donor_bytes")
  original=archive.getvalue()
  with zipfile.ZipFile(archive) as z:
   infos=z.infolist();start=z.start_dir
   require(len(infos)==donor["memberCount"],"exact_original_member_count")
   candidate=bytearray(original);offset=start;changes=[]
   requested={row["name"]:row for row in donor["changes"]}
   for info in infos:
    check()
    require(original[offset:offset+4]==b"PK\x01\x02","original_central_directory_signature")
    flags=struct.unpack_from("<H",original,offset+8)[0]
    lengths=struct.unpack_from("<3H",original,offset+28)
    size=46+sum(lengths)
    name=original[offset+46:offset+46+lengths[0]].decode("utf-8" if flags&0x800 else "cp437")
    mode=struct.unpack_from("<I",original,offset+38)[0]
    require(name==info.filename and mode==info.external_attr,"whole_central_directory_member_join")
    if name in requested:
     row=requested.pop(name)
     require(mode==row["externalAttr"] and info.is_dir() and info.file_size==0
      and stat.S_IFMT(mode>>16)==stat.S_IFDIR and stat.S_IMODE(mode>>16)==0o700,"exact_observed_directory0700")
     struct.pack_into("<I",candidate,offset+38,row["afterExternalAttr"])
     changes.append({"name":name,"offset":offset+38,"beforeExternalAttr":mode,
      "afterExternalAttr":row["afterExternalAttr"],"beforeHex":original[offset+38:offset+42].hex(),
      "afterHex":bytes(candidate[offset+38:offset+42]).hex()})
    offset+=size
   require(not requested and len(changes)==2 and original[offset:offset+4]==b"PK\x05\x06","two_exact_changes_and_unchanged_EOCD")
   require(candidate[:start]==original[:start] and candidate[offset:]==original[offset:],"all_local_headers_compressed_bytes_and_EOCD_unchanged")
   inverse=bytearray(candidate)
   for row in changes:struct.pack_into("<I",inverse,row["offset"],row["beforeExternalAttr"])
   require(inverse==original,"whole_inverse_restores_original_byte_for_byte")
   candidate_sha=hashlib.sha256(candidate).hexdigest()
   R["observations"].append({"original":{k:donor[k] for k in ("target","assetID","bytes","sha256")},
    "changes":changes,"candidateBytes":len(candidate),"candidateSHA256":candidate_sha,
    "expectedOriginalFailedExportSHA256":donor["expectedFailureSHA256"],
    "matchesActualFailedExport":candidate_sha==donor["expectedFailureSHA256"],
    "allOtherBytesUnchanged":True,"wholeInverseVerified":True,"sourceExporterInvoked":False,
    "archiveExtractionOrFileWrites":False})
   del candidate,inverse
  archive.close();del archive,original
 R["status"]=("PASS_EXACT_MODE_ONLY_REPRODUCTION" if all(x["matchesActualFailedExport"] for x in R["observations"])
              else "MODE_ONLY_CANDIDATE_DOES_NOT_MATCH_RETAINED_FAILURE")
except BaseException as caught:
 R["status"]="FAIL_NO_RETRY";R["failure"]={"type":type(caught).__name__,"message":str(caught)}
finally:
 R["elapsedSeconds"]=time.monotonic()-START;R["minimumMemAvailable"]=minimumMemory
 R["allKnownGroupsClosed"]=all(x.get("closureObserved") and x.get("allKnownGroupsClosed") for x in R["requests"])
 R["finishedUnix"]=time.time();signal.alarm(0)
 print(json.dumps(R,sort_keys=True,separators=(",",":")),flush=True)
sys.exit(0 if R["status"]=="PASS_EXACT_MODE_ONLY_REPRODUCTION" and R["allKnownGroupsClosed"] else 1)
