exec /usr/bin/python3 -B - <<'__FINAL_CONSUMER_READER_OWN_RETURN__'
import os,sys,time,datetime,json,pathlib,signal,resource
EXPECTED_READER_TEXT=r'''{"pid":1666829,"startTicks":12808430,"pgid":1666829,"sid":1666829}'''
if sys.flags.optimize:raise RuntimeError("Non-optimized Python is required")
if os.getuid()!=999 or os.geteuid()!=999:raise RuntimeError("UID and EUID 999 are required")
prior=json.loads(EXPECTED_READER_TEXT)
if not isinstance(prior,dict) or set(prior)!={"pid","startTicks","pgid","sid"} or not all(type(v) is int and v>0 for v in prior.values()):
 raise RuntimeError("Root must bind the actual reader PID, birth, PGID and SID")
START=time.monotonic()
signal.signal(signal.SIGALRM,signal.SIG_DFL)
signal.setitimer(signal.ITIMER_REAL,30.0)
resource.setrlimit(resource.RLIMIT_AS,(67108864,67108864))
def procrows():
 out={}
 for p in pathlib.Path("/proc").iterdir():
  if not p.name.isdigit():continue
  try:
   if p.stat().st_uid!=999:continue
   text=(p/"stat").read_text();right=text.rfind(")");a=text[right+2:].split()
   pid=int(p.name);out[pid]={"pid":pid,"state":a[0],"ppid":int(a[1]),"pgid":int(a[2]),"sid":int(a[3]),"startTicks":int(a[19]),"rssBytes":int(a[21])*os.sysconf("SC_PAGE_SIZE")}
  except (FileNotFoundError,ProcessLookupError,PermissionError,ValueError,IndexError):continue
 return out

if time.monotonic()-START>=30:raise TimeoutError("Own-return deadline")
samples=[]
for _ in range(2):
 matches=[v for v in procrows().values() if (v["pid"],v["startTicks"])==(prior["pid"],prior["startTicks"]) or v["pgid"]==prior["pgid"] or v["sid"]==prior["sid"]]
 samples.append({"at":datetime.datetime.now(datetime.timezone.utc).isoformat(),"matches":matches});assert not matches
 time.sleep(.25)
elapsed=time.monotonic()-START
if elapsed>=30:raise TimeoutError("Own-return deadline")
record={"schema":"ROOT_CONSUMER_STAGE_READER_OWN_RETURN.v1","status":"KNOWN_READER_RETURN_QUALIFIED","sourceKind":"NEW_FINITE_READ_ONLY_CARRIER","priorObserver":prior,"samples":samples,"qualifiedKnownScopeOnly":True,"uid":os.getuid(),"euid":os.geteuid(),"pythonOptimize":sys.flags.optimize,"elapsedSeconds":elapsed,"internalDeadlineSeconds":30,"hardAddressSpaceBytes":67108864,"locksRechecked":False,"sourceFilesystemMutated":False,"testsExecuted":False,"carrierOwnReturnQualified":False}
raw=json.dumps(record,ensure_ascii=False,sort_keys=True)+"\n"
if len(raw.encode())>65536:raise RuntimeError("Own-return receipt exceeds 65536 bytes")
sys.stdout.write(raw);sys.stdout.flush()
__FINAL_CONSUMER_READER_OWN_RETURN__
