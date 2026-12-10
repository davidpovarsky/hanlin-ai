import os,json,datetime,pathlib,hashlib
p=pathlib.Path("/dev/shm/hanlin-sdk-canonical-test-selection-installer-3be487f3/RUN.py")
assert hashlib.sha256(p.read_bytes()).hexdigest()=="ef13bec1bade7c3be54f65bd65616860d7804b4dfcd8efcfa63d65401b4b4490"
print(json.dumps({"kind":"ACTUAL_INSTALLER_CONTROLLER_LAUNCH","atUTC":datetime.datetime.now(datetime.timezone.utc).isoformat(),"phase":"candidate01","pid":os.getpid(),"pgid":os.getpgid(0),"argv":["/usr/bin/python3","-B",str(p),"candidate01"],"driverSHA256":"ef13bec1bade7c3be54f65bd65616860d7804b4dfcd8efcfa63d65401b4b4490","resourceNotice":"msg-6fb747241d904e699000589649b939d4"}),flush=True)
os.execve("/usr/bin/python3",["/usr/bin/python3","-B",str(p),"candidate01"],dict(os.environ,PYTHONDONTWRITEBYTECODE="1"))
