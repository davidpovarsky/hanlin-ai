"""Read-only identity observer for the original nonshipping test host.
No boot, install, launch, terminate, shutdown, or app-PID signal is performed here.
"""
from pathlib import Path
import os,sys,json,time,subprocess,hashlib,plistlib,shlex,errno,argparse,datetime,math,stat
def clock():return time.clock_gettime(time.CLOCK_MONOTONIC)
def digest(path):
    h=hashlib.sha256()
    with Path(path).open("rb") as stream:
        for block in iter(lambda:stream.read(1024*1024),b""):h.update(block)
    return h.hexdigest()
def read_json(path,maximum):
    resolved=Path(path).resolve(strict=True)
    fd=os.open(resolved,os.O_RDONLY|os.O_NOFOLLOW)
    with os.fdopen(fd,"rb") as stream:
        info=os.fstat(stream.fileno())
        assert stat.S_ISREG(info.st_mode) and 0<=info.st_size<=maximum,"JSON size/type limit"
        raw=stream.read(maximum+1)
    assert len(raw)<=maximum,"JSON grew beyond bound"
    return json.loads(raw),raw
ap=argparse.ArgumentParser()
ap.add_argument("spec")
ap.add_argument("mode",choices=["device-shutdown","preinstall","installed","observe","validate","process"])
ap.add_argument("--native-start-epoch",type=float)
ap.add_argument("--deadline-clock",type=float)
ap.add_argument("--observed-json")
args=ap.parse_args()
cfg,_=read_json(args.spec,1024*1024)
life=cfg["testLifecycle"]
root=Path(cfg["root"]).resolve()
assert cfg["owner"]=="/root/presentation_sdk"
assert cfg["sourceCommit"]=="7e906e280cf60ff4ddb4121aca8b480706fa3727"
assert life["deviceID"]=="1BD85C21-37D8-42FB-85A8-369C6D01FE63"
assert life["bundleIdentifier"]=="com.hanlin.richstate.lower19.conv3be487f3"
assert life["runMarker"]==cfg["runUUID"] and len(life["runMarker"])==36
manifest_path=Path(life["runtimeManifestPath"])
assert manifest_path.resolve().is_relative_to(root)
assert digest(manifest_path)==life["runtimeManifestSHA256"]
manifest,_=read_json(manifest_path,2*1024*1024)
assert manifest["owner"]==cfg["owner"] and manifest["sourceCommit"]==cfg["sourceCommit"]
assert manifest["bundleIdentifier"]==life["bundleIdentifier"]
assert manifest["binaryRelativePath"]=="HanlinRichStateHost"
rows=manifest["files"];assert len(rows)>=4
expected={row["path"]:row for row in rows}
assert len(expected)==len(rows) and "Info.plist" in expected and "HanlinRichStateHost" in expected
framework_relative="Frameworks/HanlinRichStateNativeHost.framework/HanlinRichStateNativeHost"
assert framework_relative in expected
device_root=Path("/Users/m1/Library/Developer/CoreSimulator/Devices")/life["deviceID"]
last=None
verified_container=None
def command(argv,bound=2):
    p=subprocess.run(argv,capture_output=True,timeout=bound)
    assert len(p.stdout)+len(p.stderr)<=8*1024*1024,"Read-only CLI output exceeds bound"
    if p.returncode:raise RuntimeError(json.dumps({"argv":argv,"exit":p.returncode,"stderr":p.stderr[-1024:].decode(errors="replace")}))
    return p.stdout
def device_state(expected_state):
    data=json.loads(command(["/usr/bin/xcrun","simctl","list","-j","devices",life["deviceID"]]))
    entries=[(runtime,row) for runtime,values in data["devices"].items() for row in values if row["udid"]==life["deviceID"]]
    assert len(entries)==1
    runtime,device=entries[0]
    assert runtime==life["runtimeIdentifier"] and device["name"]==life["deviceName"]
    assert device["isAvailable"] is True and device["state"]==expected_state
    return {"status":"EXACT_DEVICE_STATE_VERIFIED","deviceID":device["udid"],"state":device["state"],"runtime":runtime,"name":device["name"]}
def query(kind):
    raw=command(["/usr/bin/xcrun","simctl","get_app_container",life["deviceID"],life["bundleIdentifier"],kind])
    path=Path(raw.decode().strip()).resolve()
    prefix=device_root/"data/Containers"/("Bundle/Application" if kind=="app" else "Data/Application")
    assert path.is_relative_to(prefix.resolve()),"Container outside exact owned device"
    return path
def installed():
    global verified_container
    app=query("app");data=query("data")
    key=(str(app),str(data))
    if key!=verified_container:
        with (app/"Info.plist").open("rb") as f:info=plistlib.load(f)
        assert info["CFBundleIdentifier"]==life["bundleIdentifier"] and info["CFBundleExecutable"]=="HanlinRichStateHost"
        actual={str(p.relative_to(app)) for p in app.rglob("*") if p.is_file()}
        assert actual==set(expected),"Installed bundle payload inventory differs"
        for name,row in expected.items():
            rel=Path(name);assert not rel.is_absolute() and ".." not in rel.parts
            p=(app/rel).resolve();assert p.is_relative_to(app)
            assert p.stat().st_size==row["bytes"] and digest(p)==row["sha256"],"Installed product differs: "+name
        verified_container=key
    return app,data
def process_identity(pid,app):
    q=subprocess.run(["/bin/ps","-p",str(pid),"-o","uid=,pid=,ppid=,pgid=,lstart=,command="],text=True,capture_output=True,timeout=1)
    assert len(q.stdout)+len(q.stderr)<=32768
    if q.returncode!=0:raise RuntimeError("No live app process identity")
    fields=q.stdout.strip().split(None,9);assert len(fields)==10
    uid,actual_pid,ppid,pgid=map(int,fields[:4]);argv=shlex.split(fields[9])
    assert uid==os.getuid() and actual_pid==pid and argv
    assert Path(argv[0]).resolve()==(app/"HanlinRichStateHost").resolve(),"PID is not the verified installed executable"
    start=" ".join(fields[4:9])
    epoch=datetime.datetime.strptime(start,"%a %b %d %H:%M:%S %Y").astimezone(datetime.timezone.utc).timestamp()
    return {"uid":uid,"pid":pid,"ppid":ppid,"pgid":pgid,"startIdentity":start,"startEpoch":epoch,"command":fields[9]}
def original_record(app,data,require_live):
    path=data/"Documents/native-link-identity.json"
    if not path.is_file():raise FileNotFoundError("Original app identity record not present")
    assert path.resolve(strict=True).is_relative_to(data.resolve()),"Identity record escaped current data container"
    record,raw=read_json(path,1024*1024)
    assert record["run"]==life["runMarker"] and record["bundle"]==life["bundleIdentifier"],"Wrong original run/bundle marker"
    pid=record["pid"];assert type(pid) is int and pid>1
    images=record["hostImages"];framework=(app/framework_relative).resolve()
    assert len(images)==1 and Path(images[0]).resolve()==framework,"Original record does not prove one shared image"
    types=record["typeImages"]
    assert len(types)==3 and {x["type"] for x in types}=={"HanlinPreparedRichPresentation","HanlinValue","HanlinNativePresentationMetadata"}
    assert all(x["resolved"] is True and Path(x["image"]).resolve()==framework for x in types),"Type metadata image mismatch"
    identity=None
    if require_live:
        assert args.native_start_epoch is not None
        identity=process_identity(pid,app)
        assert identity["startEpoch"]>=math.floor(args.native_start_epoch),"Matching app predates admitted native launch"
        assert identity["startEpoch"]<=time.time()+1,"App process start is in the future"
    return {"recordPath":str(path),"recordSHA256":hashlib.sha256(raw).hexdigest(),"pid":pid,"liveIdentity":identity,"singleImageVerified":True,"runtimeManifestSHA256":life["runtimeManifestSHA256"]}
try:
    if args.mode=="device-shutdown":
        print(json.dumps(device_state("Shutdown")),flush=True);sys.exit(0)
    if args.mode=="preinstall":
        device=device_state("Booted")
        raw=command(["/usr/bin/xcrun","simctl","listapps",life["deviceID"]])
        converted=subprocess.run(["/usr/bin/plutil","-convert","json","-o","-","-"],input=raw,capture_output=True,timeout=2)
        assert converted.returncode==0 and len(converted.stdout)<=8*1024*1024
        apps=json.loads(converted.stdout)
        assert isinstance(apps,dict) and life["bundleIdentifier"] not in apps,"Unique test host is already installed"
        print(json.dumps({"status":"UNIQUE_BUNDLE_ABSENT_BEFORE_INSTALL","device":device,"bundleIdentifier":life["bundleIdentifier"]}),flush=True);sys.exit(0)
    if args.mode=="process":
        assert args.observed_json and len(args.observed_json)<=32768
        observed=json.loads(args.observed_json)
        assert observed["status"]=="LIVE_ORIGINAL_APP_IDENTITY_VERIFIED"
        identity=observed["liveIdentity"];pid=identity["pid"]
        assert type(pid) is int and pid>1 and identity["uid"]==os.getuid()
        try:os.kill(pid,0)
        except OSError as exc:
            state="ABSENT_ESRCH" if exc.errno==errno.ESRCH else "INDETERMINATE_EPERM" if exc.errno==errno.EPERM else "ERROR_"+str(exc.errno)
        else:
            current=process_identity(pid,Path(observed["appContainer"]))
            state="PRESENT_SAME_IDENTITY" if all(current[k]==identity[k] for k in ("uid","pid","startIdentity","command")) else "PRESENT_DIFFERENT_IDENTITY"
        print(json.dumps({"status":state,"pid":pid,"admittedStartIdentity":identity["startIdentity"]}),flush=True)
        sys.exit(0 if state=="ABSENT_ESRCH" else 1)
    while True:
        try:
            app,data=installed()
            result={"status":"OWNED_INSTALLED_PRODUCT_VERIFIED","appContainer":str(app),"dataContainer":str(data),"bundleIdentifier":life["bundleIdentifier"],"runtimeManifestSHA256":life["runtimeManifestSHA256"]}
            if args.mode=="installed":
                assert not os.path.lexists(data/"Documents/native-link-identity.json"),"Identity record predates this one-shot run"
            elif args.mode=="observe":
                assert args.deadline_clock is not None and clock()<args.deadline_clock
                result.update(original_record(app,data,True));result["status"]="LIVE_ORIGINAL_APP_IDENTITY_VERIFIED"
            else:
                try:result["originalRecord"]=original_record(app,data,False)
                except FileNotFoundError:result["originalRecord"]=None
                except BaseException as exc:result["originalRecordError"]=type(exc).__name__+": "+str(exc)
            print(json.dumps(result),flush=True);sys.exit(0)
        except FileNotFoundError as exc:
            last=str(exc)
            if args.mode!="observe" or clock()>=args.deadline_clock:raise
            time.sleep(.25)
except BaseException as exc:
    if isinstance(exc,SystemExit):raise
    print(json.dumps({"status":"IDENTITY_NOT_VERIFIED","error":type(exc).__name__+": "+str(exc),"lastObservation":last}),flush=True)
    sys.exit(1)
