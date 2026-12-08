"""Read-only identity observer for the original nonshipping test host."""
from pathlib import Path
import os,sys,json,time,subprocess,hashlib,plistlib,shlex,errno
def clock():return time.clock_gettime(time.CLOCK_MONOTONIC)
def digest(path):
    h=hashlib.sha256()
    with Path(path).open("rb") as stream:
        for block in iter(lambda:stream.read(1024*1024),b""):h.update(block)
    return h.hexdigest()
cfg=json.loads(Path(sys.argv[1]).read_text())
mode=sys.argv[2]
assert mode in {"observe","validate"}
life=cfg["testLifecycle"]
root=Path(cfg["root"]).resolve()
assert cfg["owner"]=="/root/presentation_sdk"
assert cfg["sourceCommit"]=="7e906e280cf60ff4ddb4121aca8b480706fa3727"
assert life["deviceID"]=="1BD85C21-37D8-42FB-85A8-369C6D01FE63"
assert life["bundleIdentifier"]=="com.hanlin.richstate.lower19.conv3be487f3"
manifest_path=Path(life["runtimeManifestPath"])
assert manifest_path.resolve().is_relative_to(root)
assert digest(manifest_path)==life["runtimeManifestSHA256"]
manifest=json.loads(manifest_path.read_text())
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
def query(kind):
    argv=["/usr/bin/xcrun","simctl","get_app_container",life["deviceID"],life["bundleIdentifier"],kind]
    p=subprocess.run(argv,text=True,capture_output=True,timeout=2)
    if p.returncode:raise FileNotFoundError(json.dumps({"argv":argv,"exit":p.returncode,"stderr":p.stderr[-1024:]}))
    path=Path(p.stdout.strip()).resolve()
    prefix=device_root/"data/Containers"/("Bundle/Application" if kind=="app" else "Data/Application")
    assert path.is_relative_to(prefix.resolve()),"Container outside exact owned device"
    return path
def installed():
    app=query("app");data=query("data")
    with (app/"Info.plist").open("rb") as f:info=plistlib.load(f)
    assert info["CFBundleIdentifier"]==life["bundleIdentifier"] and info["CFBundleExecutable"]=="HanlinRichStateHost"
    actual={str(p.relative_to(app)) for p in app.rglob("*") if p.is_file()}
    assert actual==set(expected),"Installed bundle payload inventory differs"
    for name,row in expected.items():
        rel=Path(name);assert not rel.is_absolute() and ".." not in rel.parts
        p=(app/rel).resolve();assert p.is_relative_to(app)
        assert p.stat().st_size==row["bytes"] and digest(p)==row["sha256"],"Installed product differs: "+name
    return app,data
def original_record(app,data,require_live):
    path=data/"Documents/native-link-identity.json"
    if not path.is_file():raise FileNotFoundError("Original app identity record not present")
    raw=path.read_bytes();assert len(raw)<=1024*1024
    record=json.loads(raw)
    assert record["run"]==life["runMarker"] and record["bundle"]==life["bundleIdentifier"],"Wrong original run/bundle marker"
    pid=record["pid"];assert type(pid) is int and pid>1
    images=record["hostImages"];framework=(app/framework_relative).resolve()
    assert len(images)==1 and Path(images[0]).resolve()==framework,"Original record does not prove one shared image"
    types=record["typeImages"]
    expected_types={"HanlinPreparedRichPresentation","HanlinValue","HanlinNativePresentationMetadata"}
    assert len(types)==3 and {x["type"] for x in types}==expected_types
    assert all(x["resolved"] is True and Path(x["image"]).resolve()==framework for x in types),"Type metadata image mismatch"
    q=subprocess.run(["/bin/ps","-p",str(pid),"-o","uid=,pid=,ppid=,pgid=,lstart=,command="],text=True,capture_output=True,timeout=1)
    identity=None
    if q.returncode==0:
        fields=q.stdout.strip().split(None,9);assert len(fields)==10
        uid,actual_pid,ppid,pgid=map(int,fields[:4]);command=shlex.split(fields[9])
        assert uid==os.getuid() and actual_pid==pid and command
        assert Path(command[0]).resolve()==(app/"HanlinRichStateHost").resolve(),"Live PID is not the verified installed executable"
        identity={"uid":uid,"pid":pid,"ppid":ppid,"pgid":pgid,"startIdentity":" ".join(fields[4:9]),"command":fields[9]}
    elif require_live:
        raise RuntimeError("Original record exists but no live app identity was observed")
    return {"recordPath":str(path),"recordSHA256":hashlib.sha256(raw).hexdigest(),"pid":pid,
            "liveIdentity":identity,"singleImageVerified":True,"runtimeManifestSHA256":life["runtimeManifestSHA256"]}
try:
    while True:
        try:
            app,data=installed()
            result={"status":"OWNED_INSTALLED_PRODUCT_VERIFIED","appContainer":str(app),"dataContainer":str(data),
                    "bundleIdentifier":life["bundleIdentifier"],"runtimeManifestSHA256":life["runtimeManifestSHA256"]}
            if mode=="observe":
                result.update(original_record(app,data,True));result["status"]="LIVE_ORIGINAL_APP_IDENTITY_VERIFIED"
            else:
                try:result["originalRecord"]=original_record(app,data,False)
                except FileNotFoundError:result["originalRecord"]=None
            print(json.dumps(result),flush=True);sys.exit(0)
        except FileNotFoundError as exc:
            last=str(exc)
            if mode=="validate" or clock()>=cfg["nativeDeadlineClock"]:raise
            time.sleep(.1)
except BaseException as exc:
    if isinstance(exc,SystemExit):raise
    print(json.dumps({"status":"IDENTITY_NOT_VERIFIED","error":type(exc).__name__+": "+str(exc),"lastObservation":last}),flush=True)
    sys.exit(1)
