"""Original one-body Python AST/compile qualifier, fixed to the OpenUI test projection updater."""
import ast,base64,datetime,hashlib,json,os,pathlib,resource,stat,subprocess,sys,time
if sys.flags.optimize!=0:raise SystemExit("normal nonoptimized Python required")
assert os.getuid()==os.geteuid()==999
def filehash(p):
 h=hashlib.sha256()
 with p.open("rb") as f:
  for chunk in iter(lambda:f.read(1048576),b""):h.update(chunk)
 return h.hexdigest()
def executable_observation(path,expected_resolved,expected_sha,expected_bytes=None):
 p=pathlib.Path(path);rp=p.resolve();assert str(rp)==expected_resolved
 s=rp.stat();assert stat.S_ISREG(s.st_mode) and (expected_bytes is None or s.st_size==expected_bytes)
 sha=filehash(rp);e=rp.stat()
 first=(s.st_dev,s.st_ino,s.st_uid,s.st_gid,s.st_mode,s.st_size,s.st_mtime_ns,s.st_ctime_ns)
 second=(e.st_dev,e.st_ino,e.st_uid,e.st_gid,e.st_mode,e.st_size,e.st_mtime_ns,e.st_ctime_ns)
 assert first==second and str(p.resolve())==str(rp) and sha==expected_sha
 return {"path":str(p),"resolved":str(rp),"dev":s.st_dev,"inode":s.st_ino,"uid":s.st_uid,"gid":s.st_gid,"mode":oct(stat.S_IMODE(s.st_mode)),"bytes":s.st_size,"mtime_ns":str(s.st_mtime_ns),"ctime_ns":str(s.st_ctime_ns),"sha256":sha}
def selected_python_observation():
 expected=python_expected;p=pathlib.Path(expected["requested"])
 assert sys.version==expected["version"] and tuple(sys.version_info[:3])==(3,12,3) and sys.flags.optimize==0
 assert pathlib.Path(sys.executable).resolve(strict=True)==pathlib.Path(expected["resolved"]) and os.access(p,os.X_OK)
 link=p.lstat();physical=p.resolve(strict=True).stat()
 for name,value in expected["link"].items():assert getattr(link,name)==value,"selected Python link tuple changed:"+name
 for name,value in expected["physical"].items():assert getattr(physical,name)==value,"selected Python binary tuple changed:"+name
 observation=executable_observation(expected["requested"],expected["resolved"],expected["sha256"],expected["bytes"])
 for name,value in expected["link"].items():assert getattr(p.lstat(),name)==value,"selected Python link changed during observation:"+name
 return {"binary":observation,"link":{k:str(getattr(link,k)) if k.endswith("_ns") else getattr(link,k) for k in expected["link"]},"version":sys.version}

PYTHON_RECORD_TEXT=r'''{"schema": "FIRST_CURRENT_READONLY_INTERPRETER_AND_CAPACITY_OBSERVATION", "utc": "2026-12-13T20:30:54.779275+00:00", "uid": 999, "sysExecutable": "/usr/bin/python3", "version": "3.12.3 (main, Nov 25 2026, 18:13:16) [GCC 13.3.0]", "optimization": 0, "requested": "/usr/bin/python3", "resolved": "/usr/bin/python3.12", "link": {"st_dev": 2049, "st_ino": 1393, "st_mode": 41471, "st_uid": 0, "st_gid": 0, "st_size": 10, "st_mtime_ns": 1762949744000000000, "st_ctime_ns": 1795594193506384245}, "physical": {"st_dev": 2049, "st_ino": 4291, "st_mode": 33261, "st_uid": 0, "st_gid": 0, "st_size": 8025024, "st_mtime_ns": 1795630396000000000, "st_ctime_ns": 1796191442105927517}, "bytes": 8025024, "sha256": "6aadb2fdb67d93edade833a074619e6be6b060d25ef47b0cebb6f0aa952bd410", "stableRead": true, "plannedRoot": "/mnt/development/projects/worktrees/hanlin-portable32-uid999-3be487f3-01", "rootExists": false, "parentPhysical": {"st_dev": 2049, "st_ino": 1312303, "st_mode": 17917, "st_uid": 1000, "st_gid": 1003, "st_size": 65536, "st_mtime_ns": 1797172018854709634, "st_ctime_ns": 1797172018854709634}, "availableRAMBytes": 8985034752, "swapTotalBytes": 0, "swapFreeBytes": 0, "freeDiskBytes": 9249382400, "topResidentProcesses": [{"pid": 1049, "name": "otelopscol", "uid": 0, "rssBytes": 92672000}, {"pid": 545, "name": "MainThread", "uid": 0, "rssBytes": 71065600}, {"pid": 1269536, "name": "git", "uid": 999, "rssBytes": 67563520}, {"pid": 1269100, "name": "rclone", "uid": 0, "rssBytes": 67559424}, {"pid": 512, "name": "sentinelx-cloud", "uid": 999, "rssBytes": 65122304}, {"pid": 551, "name": "MainThread", "uid": 63839, "rssBytes": 57606144}, {"pid": 557, "name": "tailscaled", "uid": 0, "rssBytes": 39895040}, {"pid": 1267318, "name": "du", "uid": 0, "rssBytes": 34209792}, {"pid": 1133, "name": "python3", "uid": 999, "rssBytes": 33452032}, {"pid": 1269492, "name": "python3", "uid": 999, "rssBytes": 31506432}, {"pid": 136, "name": "systemd-journal", "uid": 0, "rssBytes": 27897856}, {"pid": 535, "name": "snapd", "uid": 0, "rssBytes": 27271168}], "note": "Read only. No source materialization, import, test or capacity reservation. Not a later execution admission."}'''
start=time.monotonic()
m={k:int(v.split()[0])*1024 for k,v in (line.split(":",1) for line in open("/proc/meminfo"))}
v=os.statvfs("/mnt/development")
assert m["MemAvailable"]>=6*1024**3 and v.f_bavail*v.f_frsize>=4*1024**3
gh="/usr/bin/gh";gb=open(gh,"rb").read()
assert len(gb)==41373856 and hashlib.sha256(gb).hexdigest()=="8b9e0e460b7373a42296b83d2683b12af7f2c6e0c7007d01252fc066acbf83cb"
del gb
python_raw=PYTHON_RECORD_TEXT.encode()
assert len(python_raw)==2169 and hashlib.sha256(python_raw).hexdigest()=="033deb667684ca7b42b3a45c57d2dfd1e17ff0ece6cecbc6802c9b5eeeacdbbc"
assert hashlib.sha1(b"blob "+str(len(python_raw)).encode()+b"\0"+python_raw).hexdigest()=="dae98c05652b001746bf56fefedf16bf510592c6"
python_expected=json.loads(python_raw)
assert python_expected["requested"]=="/usr/bin/python3" and python_expected["resolved"]=="/usr/bin/python3.12" and python_expected["uid"]==999 and python_expected["optimization"]==0 and python_expected["stableRead"] is True
python_before=selected_python_observation()
pins=json.loads("[{\"name\":\"openUIInputCommitPublicTestsProjectUpdater\",\"repository\":\"davidpovarsky/hanlin-ai\",\"git\":\"b16291f3453b40219992c06204108b1b406fdd1d\",\"bytes\":48677,\"sha256\":\"1bb60b956446a560c7810a64087a0749901f5220d0815bccaa62c5cee68e1b7b\"}]")
results=[]
for p in pins:
 assert p["repository"] in ("davidpovarsky/hanlin-ai","davidpovarsky/iTorahShortcutsKit")
 r=subprocess.run([gh,"api","repos/"+p["repository"]+"/git/blobs/"+p["git"]],capture_output=True,timeout=12)
 assert r.returncode==0 and len(r.stdout)<=150000 and not r.stderr
 j=json.loads(r.stdout);assert j["sha"]==p["git"] and j["encoding"]=="base64"
 b=base64.b64decode(j["content"])
 assert len(b)==p["bytes"] and hashlib.sha256(b).hexdigest()==p["sha256"]
 assert hashlib.sha1(b"blob "+str(len(b)).encode()+b"\0"+b).hexdigest()==p["git"]
 tree=ast.parse(b,filename=p["name"]);compile(tree,p["name"],"exec",dont_inherit=True,optimize=0)
 results.append({**p,"status":"AST_AND_BYTECODE_COMPILE_ONLY","topLevelFunctions":[n.name for n in tree.body if isinstance(n,(ast.FunctionDef,ast.AsyncFunctionDef))]})
assert hashlib.sha256(open(gh,"rb").read()).hexdigest()=="8b9e0e460b7373a42296b83d2683b12af7f2c6e0c7007d01252fc066acbf83cb"
python_after=selected_python_observation()
assert python_after==python_before,"selected Python changed during inert qualification"
print(json.dumps({"schema":"ROOT_OPENUI_INPUT_PROJECT_UPDATER_INERT_SYNTAX_QUALIFICATION","utc":datetime.datetime.now(datetime.timezone.utc).isoformat(),"status":"PASS_SYNTAX_ONLY","uid":os.getuid(),"python":sys.version,"optimization":sys.flags.optimize,"availableRAMBytes":m["MemAvailable"],"freeDiskBytes":v.f_bavail*v.f_frsize,"pythonBefore":python_before,"pythonAfter":python_after,"results":results,"elapsedSeconds":time.monotonic()-start,"peakSelfKiB":resource.getrusage(resource.RUSAGE_SELF).ru_maxrss,"bodyExecuted":False,"updaterBody":"NOT_RUN","wholeRootGeneratorAndTests":"NOT_RUN","workflowYAML":"NOT_PARSED_BY_THIS_QUALIFIER","bashSyntax":"NOT_CHECKED_BY_THIS_QUALIFIER","native":"NOT_RUN","sourceMutated":False}))
