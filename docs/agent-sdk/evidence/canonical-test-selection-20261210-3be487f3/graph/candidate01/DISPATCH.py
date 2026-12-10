import os,json,datetime,pathlib,hashlib
p=pathlib.Path("/dev/shm/hanlin-sdk-canonical-test-selection-3be487f3/RUN.py")
assert hashlib.sha256(p.read_bytes()).hexdigest()=="80d349c652a91af62d4ddd16211c24960ca91a47f51b3bfb68245ee81d71e913"
print(json.dumps({"kind":"ACTUAL_GRAPH_CONTROLLER_LAUNCH","atUTC":datetime.datetime.now(datetime.timezone.utc).isoformat(),"phase":"candidate01","pid":os.getpid(),"pgid":os.getpgid(0),"argv":["/usr/bin/python3","-B",str(p),"candidate01"],"driverSHA256":"80d349c652a91af62d4ddd16211c24960ca91a47f51b3bfb68245ee81d71e913","resourceNotice":"msg-8bb60eb2621642bd8d2fa068d08b8678"}),flush=True)
os.execve("/usr/bin/python3",["/usr/bin/python3","-B",str(p),"candidate01"],dict(os.environ,PYTHONDONTWRITEBYTECODE="1"))
