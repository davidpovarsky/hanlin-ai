#!/usr/bin/env python3
"""One bounded read of the original NotebookKit close11 inputs and caches.
No resolve, compiler, restore, source/cache mutation or native acceptance.
--close independently binds the original two-sample/normal-lock return protocol.
"""
from pathlib import Path
import datetime, fcntl, hashlib, json, os, re, signal, stat, subprocess, sys, time

ROOT = Path("/Users/m1/builds/notebook-miniapp-close-010da439")
E = ROOT / "nativekit16-known-inputs-qualification-01"
LOCKS = [ROOT / "native11-02/.run.lock"] + [Path("/Users/m1/.local/state/mac-storage/locks") / n for n in (
    "dde899df3714561f81316351.workspace.lock",
    "55bc72f51ba5154daa176d47.lock",
    "e4c21eb7ee12213e52f381db.packages.lock")]
BASELINE = ROOT / "source/Packages/NotebookKit/Package.resolved"
LOCK_SHA = "35b29641565c16aaffddf1e853ae6ef3ac79b467fb17123c548b9f8498476660"
MANIFEST = ROOT / "inputs/SOURCE-b032809.json"
MANIFEST_SHA = "803f33adcb9a035672db7ac3e6f182a4c3c98dcb1e4e884415d1f4a74370aa50"
PINS = [{"identity":"beautiful-mermaid-swift","kind":"remoteSourceControl","location":"https://github.com/lukilabs/beautiful-mermaid-swift","state":{"revision":"6a23a29e91af8f5b3e9fc09945332ca193bd69ec","version":"1.0.4"}},{"identity":"elk-swift","kind":"remoteSourceControl","location":"https://github.com/lukilabs/elk-swift","state":{"revision":"32f8042e3509a4819f00ff9cd46e829ec2b26da0","version":"1.0.2"}},{"identity":"swiftmath","kind":"remoteSourceControl","location":"https://github.com/mgriebling/SwiftMath","state":{"revision":"fa8244ed032f4a1ade4cb0571bf87d2f1a9fd2d7","version":"1.7.3"}},{"identity":"swiftsoup","kind":"remoteSourceControl","location":"https://github.com/scinfu/SwiftSoup.git","state":{"revision":"8397a860c6955924b584c50c5265c6aac0970015","version":"2.14.4"}}]
NAMES = {"swiftmath":"SwiftMath","swiftsoup":"SwiftSoup",
         "beautiful-mermaid-swift":"beautiful-mermaid-swift","elk-swift":"elk-swift"}
CACHE = Path("/Users/m1/caches/managed")
LEASE = Path("/Users/m1/.local/state/mac-storage/leases/55bc72f51ba5154daa176d47.json")
EXPECTED_PLAN = {"workspace":"/Users/m1/builds/notebook-miniapp-close-010da439/source","workspace_lock_key":"dde899df3714561f81316351.workspace.lock","project":"Notebook","profile":"macOS-NotebookEmbeddedContentClose-Debug","job_key":"55bc72f51ba5154daa176d47","package_key":"e4c21eb7ee12213e52f381db","derived":"/Users/m1/caches/managed/derived/55bc72f51ba5154daa176d47","sources":"/Users/m1/caches/managed/sources/55bc72f51ba5154daa176d47","packages":"/Users/m1/caches/managed/packages/e4c21eb7ee12213e52f381db"}
GIB = 1024 ** 3
DEADLINE_EPOCH = float(sys.argv[-1])
deadline = time.monotonic() + max(0, DEADLINE_EPOCH - time.time())
assert 0 < deadline - time.monotonic() <= 61
assert os.getuid() == 501

def now():
    return datetime.datetime.now(datetime.timezone.utc).isoformat()

def sha(path):
    return hashlib.sha256(Path(path).read_bytes()).hexdigest()

def save(name, value):
    path = E / name
    with path.open("x") as stream:
        json.dump(value, stream, indent=2)
        stream.write("\n")

def metadata(path):
    path = Path(path)
    try:
        s = path.lstat()
    except FileNotFoundError:
        return {"path":str(path),"exists":False}
    return {"path":str(path),"exists":True,"mode":stat.S_IMODE(s.st_mode),
            "uid":s.st_uid,"gid":s.st_gid,"dev":s.st_dev,"ino":s.st_ino,
            "bytes":s.st_size,"allocatedBytes":s.st_blocks * 512,
            "symlink":stat.S_ISLNK(s.st_mode),"directory":stat.S_ISDIR(s.st_mode)}

def acquire():
    held = []
    try:
        for p in LOCKS:
            assert p.is_file() and not p.is_symlink(), str(p)
            f = p.open("rb")
            try:
                fcntl.flock(f, fcntl.LOCK_EX | fcntl.LOCK_NB)
            except BaseException:
                f.close()
                raise
            held.append(f)
        return held
    except BaseException:
        for f in reversed(held):
            f.close()
        raise

def close_worker():
    record = {"state":"CLOSURE_NOT_PROVEN","startedAt":now(),"samples":[]}
    held = []
    try:
        result = json.loads((E / "RESULT.json").read_bytes())
        entry = json.loads((E / "ENTRY.json").read_bytes())
        assert sha(__file__) == entry["scriptSHA256"]
        assert result["pid"] == entry["pid"] > 1
        assert result["pgid"] == entry["pgid"] == entry["pid"]
        assert result["normalLocksReleased"] is True
        assert result["allStartedChildrenReaped"] is True
        pids, groups = {entry["pid"]}, {entry["pgid"]}
        processes = sorted(E.glob("PROCESS-*.json"))
        assert len(processes) == len(result["commands"])
        for p in processes:
            started = json.loads(p.read_bytes())
            ended = json.loads((E / p.name.replace("PROCESS-","EXIT-")).read_bytes())
            assert started["pid"] > 1 and started["pgid"] == started["pid"]
            assert ended["pid"] == started["pid"] and ended["childReaped"] is True
            assert isinstance(ended["returncode"], int)
            pids.add(started["pid"]); groups.add(started["pgid"])
        assert len(list(E.glob("EXIT-*.json"))) == len(processes)
        held = acquire()
        assert [metadata(p) for p in LOCKS] == entry["lockMetadata"]
        for i in range(2):
            assert deadline - time.monotonic() > 3
            ps = subprocess.run(["/bin/ps","-axo","pid=,pgid="],
                                capture_output=True,text=True,timeout=2)
            assert ps.returncode == 0
            matching = []
            for line in ps.stdout.splitlines():
                a, b = map(int,line.split())
                if a in pids or b in groups:
                    matching.append({"pid":a,"pgid":b})
            record["samples"].append({"at":now(),"matched":matching})
            assert not matching
            if i == 0:
                time.sleep(1)
        current = {p:sha(p) if Path(p).is_file() and not Path(p).is_symlink() else None
                   for p in result.get("protectedHashes",{})}
        record["protectedFilesUnchanged"] = current == result.get("protectedHashes",{})
        assert record["protectedFilesUnchanged"]
        record.update(state="PHYSICALLY_CLOSED",resultSHA256=sha(E/"RESULT.json"),
                      qualificationStatus=result["status"],pids=sorted(pids),
                      processGroups=sorted(groups),allNormalLocksAvailable=True,
                      nextPhaseAllocation=0,freeBytes=os.statvfs("/System/Volumes/Data").f_bavail *
                          os.statvfs("/System/Volumes/Data").f_frsize)
    except BaseException as error:
        record["error"] = repr(error)
    finally:
        for f in reversed(held):
            f.close()
        record["normalLocksReleased"] = True
        record["endedAt"] = now()
        save("PHYSICAL-CLOSURE.json",record)
        print(json.dumps(record),flush=True)
    return 0 if record["state"] == "PHYSICALLY_CLOSED" else 1

if "--close" in sys.argv:
    raise SystemExit(close_worker())

if os.getpgrp() != os.getpid():
    os.setsid()
assert os.getpgrp() == os.getpid()
E.mkdir(exist_ok=True)
assert not (E / "ENTRY.json").exists() and not (E / "RESULT.json").exists()
entry = {"pid":os.getpid(),"pgid":os.getpgrp(),"at":now(),
         "scriptSHA256":sha(__file__),"deadlineEpoch":DEADLINE_EPOCH,
         "lockMetadata":[metadata(p) for p in LOCKS]}
save("ENTRY.json",entry)
print(json.dumps({"entry":entry,"RAMGiB":0.25,"NEWBytes":32 * 1024 ** 2}),flush=True)
result = {"status":"QUALIFICATION_FAILED","pid":os.getpid(),"pgid":os.getpgrp(),
          "startedAt":entry["at"],"commands":[],"protectedHashes":{},"cachePaths":[]}
held = []
active_deadline = deadline - 35
env = os.environ.copy()
env["GIT_OPTIONAL_LOCKS"] = "0"
env["GIT_NO_LAZY_FETCH"] = "1"

def run_read(argv, maximum=3):
    remaining = active_deadline - time.monotonic()
    assert remaining > 0.25, "Bounded read phase exhausted; no additional command admitted"
    index = len(result["commands"])
    child = subprocess.Popen(argv,stdout=subprocess.PIPE,stderr=subprocess.PIPE,
                             env=env,start_new_session=True)
    item = {"index":index,"pid":child.pid,"pgid":child.pid,"argv":argv,"at":now()}
    result["commands"].append(item)
    save("PROCESS-%02d.json" % index,item)
    try:
        out, err = child.communicate(timeout=min(maximum,remaining))
    except subprocess.TimeoutExpired:
        os.killpg(child.pid,signal.SIGTERM)
        try:
            out, err = child.communicate(timeout=10)
        except subprocess.TimeoutExpired:
            os.killpg(child.pid,signal.SIGKILL)
            out, err = child.communicate(timeout=10)
        item["timedOut"] = True
    item["returncode"] = child.returncode
    item["childReaped"] = child.returncode is not None
    save("EXIT-%02d.json" % index,{"pid":child.pid,"returncode":child.returncode,
         "childReaped":item["childReaped"],"timedOut":item.get("timedOut",False)})
    item["stdoutSHA256"] = hashlib.sha256(out).hexdigest()
    item["stderrSHA256"] = hashlib.sha256(err).hexdigest()
    assert not item.get("timedOut"), "Owned read command timed out"
    return child.returncode, out.decode("utf-8",errors="replace"), err.decode("utf-8",errors="replace")

try:
    held = acquire()
    peer = json.loads((E/"PEER-JOIN.json").read_bytes())
    assert sha(E/"PEER-JOIN.json") == sys.argv[1]
    assert 0 <= time.time() - peer["observedAtEpoch"] < 180
    assert peer["ownRAMGiB"] == 0.25 and peer["ownNEWBytes"] == 32 * 1024 ** 2
    assert peer["osDiskGiB"] >= 4 and peer["osRAMGiB"] >= 2.5
    assert peer["ordinaryDiskGiB"] >= 0.5 and peer["ordinaryRAMGiB"] >= 0.5
    assert all(x["RAMGiB"] >= 0 and x["NEWBytes"] >= 0 and x["receipt"]
               for x in peer["actualPeers"])
    st = os.statvfs("/System/Volumes/Data")
    free = st.f_bavail * st.f_frsize
    disk_required = ((peer["osDiskGiB"] + peer["ordinaryDiskGiB"]) * GIB +
                     peer["ownNEWBytes"] + sum(x["NEWBytes"] for x in peer["actualPeers"]))
    assert free >= disk_required, ("disk",free,disk_required)
    rc, pressure, _ = run_read(["/usr/sbin/sysctl","-n","kern.memorystatus_vm_pressure_level"])
    assert rc == 0 and pressure.strip() == "1"
    rc, vm, _ = run_read(["/usr/bin/vm_stat"])
    assert rc == 0
    page = int(re.search(r"page size of (\d+) bytes",vm).group(1))
    pages = {m.group(1):int(m.group(2)) for m in re.finditer(r"(?m)^([^:]+):\s+(\d+)\.",vm)}
    available = page * sum(pages[k] for k in ("Pages free","Pages inactive","Pages speculative"))
    ram_required = max(3.5,peer["osRAMGiB"] + peer["ordinaryRAMGiB"] + 0.25 +
                       sum(x["RAMGiB"] for x in peer["actualPeers"])) * GIB
    result["capacity"] = {"freeBytes":free,"diskRequiredBytes":int(disk_required),
                          "availableRAMBytes":available,"RAMRequiredBytes":int(ram_required),
                          "peerSHA256":sha(E/"PEER-JOIN.json"),"pressure":1}
    assert available >= ram_required
    result["originalRoots"] = [metadata(p) for p in (ROOT,ROOT/"source",BASELINE,MANIFEST)]
    assert sha(BASELINE) == LOCK_SHA and sha(MANIFEST) == MANIFEST_SHA
    manifest = json.loads(MANIFEST.read_bytes())
    assert manifest["sourceSHA"] == "b032809446cb046d011f75062256b1eb9068168a"
    assert len(manifest["files"]) == 433
    for p in (BASELINE,MANIFEST,ROOT/"native11-02/storage-plan.json",
              ROOT/"native11-02/BUILD-RESULT.json",ROOT/"native11-02/RESULT.json",
              ROOT/"native11-02/NATIVE-PHYSICAL-CLOSURE.json"):
        if p.is_file() and not p.is_symlink():
            result["protectedHashes"][str(p)] = sha(p)
    mismatches = []
    for row in manifest["files"]:
        assert time.monotonic() < active_deadline
        p = ROOT / "source" / row["path"]
        okay = p.is_file() and not p.is_symlink() and (p.stat().st_mode & 0o777) == int(row["mode"],8)
        body = p.read_bytes() if p.is_file() and not p.is_symlink() else b""
        blob = hashlib.sha1(("blob " + str(len(body)) + "\0").encode()+body).hexdigest()
        if not okay or hashlib.sha256(body).hexdigest() != row["sha256"] or blob != row["gitBlob"]:
            mismatches.append(row["path"])
    result["historicalSource"] = {"manifestSHA256":MANIFEST_SHA,"inputs":433,
                                  "sourceSHA":manifest["sourceSHA"],"mismatches":mismatches}
    rc, value, _ = run_read(["/Users/m1/.local/bin/mac-storage","plan",
        "--workspace",str(ROOT/"source"),"--project","Notebook",
        "--profile","macOS-NotebookEmbeddedContentClose-Debug","--dependency-file",str(BASELINE)])
    assert rc == 0
    plan = json.loads(value)
    result["plan"] = plan
    assert plan == EXPECTED_PLAN
    result["lease"] = metadata(LEASE)
    if result["lease"]["exists"]:
        assert LEASE.is_file() and not LEASE.is_symlink()
        lease_bytes = LEASE.read_bytes()
        lease = json.loads(lease_bytes)
        result["protectedHashes"][str(LEASE)] = hashlib.sha256(lease_bytes).hexdigest()
        result["lease"].update(sha256=result["protectedHashes"][str(LEASE)],
            fields={k:lease.get(k) for k in ("state","status","pid","started_at","finished_at",
                       "startedAt","finishedAt","owner","job_key","workspace") if k in lease})
    result["workspaceStates"] = []
    for p in (CACHE/"derived/55bc72f51ba5154daa176d47/workspace-state.json",
              CACHE/"sources/55bc72f51ba5154daa176d47/workspace-state.json"):
        row = metadata(p)
        if row["exists"] and p.is_file() and not p.is_symlink():
            row["sha256"] = sha(p)
            result["protectedHashes"][str(p)] = row["sha256"]
            state = json.loads(p.read_bytes())
            row["topLevelKeys"] = sorted(state)
            obj = state.get("object",state)
            row["dependencyCount"] = len(obj.get("dependencies",[]))
        result["workspaceStates"].append(row)
    roots = [(CACHE/"derived/55bc72f51ba5154daa176d47/checkouts","checkout"),
             (CACHE/"sources/55bc72f51ba5154daa176d47/checkouts","checkout"),
             (CACHE/"packages/e4c21eb7ee12213e52f381db/repositories","bare")]
    result["cacheRoots"] = [metadata(p) for p,_ in roots]
    for folder,kind in roots:
        candidates = []
        if kind == "checkout":
            candidates = [(folder/NAMES[pin["identity"]],pin) for pin in PINS]
        elif folder.exists():
            assert folder.is_dir() and not folder.is_symlink()
            children = sorted(folder.iterdir())
            assert len(children) <= 16
            for path in children:
                row = metadata(path)
                if not row["directory"] or row["symlink"]:
                    result.setdefault("unqualifiedNamespaceEntries",[]).append(row)
                    continue
                rc, origin, _ = run_read(["/usr/bin/git","--no-optional-locks","-C",str(path),
                                         "config","--get","remote.origin.url"])
                matched = [pin for pin in PINS if origin.strip() == pin["location"]]
                row.update(originReadExit=rc,originSHA256=hashlib.sha256(origin.encode()).hexdigest())
                if rc != 0 or len(matched) != 1:
                    result.setdefault("unqualifiedNamespaceEntries",[]).append(row)
                    continue
                candidates.append((path,matched[0]))
        for path,pin in candidates:
            row = metadata(path)
            row.update(identity=pin["identity"],kind=kind,expectedRevision=pin["state"]["revision"])
            result["cachePaths"].append(row)
            if not row["exists"]:
                continue
            assert row["directory"] and not row["symlink"] and row["uid"] == 501
            rc, heads, _ = run_read(["/usr/bin/git","--no-optional-locks","-C",str(path),
                                    "rev-parse","HEAD",pin["state"]["revision"]+"^{commit}"])
            row["objectReadExit"] = rc
            row["heads"] = heads.splitlines()
            row["requiredObjectPresent"] = rc == 0 and row["heads"][-1:] == [pin["state"]["revision"]]
            row["headMatchesPin"] = rc == 0 and row["heads"][:1] == [pin["state"]["revision"]]
            rc, origin, _ = run_read(["/usr/bin/git","--no-optional-locks","-C",str(path),
                                     "config","--get","remote.origin.url"])
            row["originReadExit"] = rc
            row["originMatchesExactly"] = rc == 0 and origin.strip() == pin["location"]
            row["originSHA256"] = hashlib.sha256(origin.encode()).hexdigest()
            row["cleanCheckout"] = "NOT_CHECKED_BY_THIS_METADATA_READ"
    build_path = ROOT / "native11-02/BUILD-RESULT.json"
    assert sha(build_path) == "713fd5aa96a5dc28d8d1640c411a56dd102433822929624f94d58c21cab98d21"
    build = json.loads(build_path.read_bytes())
    result["historicalProducts"] = []
    for expected in build["builtTestExecutables"]:
        p = Path(expected["path"])
        assert p.is_relative_to(CACHE/"derived/55bc72f51ba5154daa176d47")
        row = metadata(p)
        row["historicalSHA256"] = expected["sha256"]
        if p.is_file() and not p.is_symlink():
            assert p.stat().st_size <= 128 * 1024 ** 2
            row["actualSHA256"] = sha(p)
            row["matchesHistorical"] = row["actualSHA256"] == expected["sha256"]
            result["protectedHashes"][str(p)] = row["actualSHA256"]
        result["historicalProducts"].append(row)
    result["current731aSourceStaged"] = False
    result["currentNative16Compiled"] = False
    result["warmReuseQualified"] = False
    result["status"] = "EXACT_INPUT_READ_COMPLETE"
    result["historicalSourceQualified"] = not mismatches
except BaseException as error:
    result["error"] = repr(error)
finally:
    for f in reversed(held):
        f.close()
    result["normalLocksReleased"] = True
    result["allStartedChildrenReaped"] = all(x.get("childReaped") is True for x in result["commands"])
    result["endedAt"] = now()
    result["freeBytesAfter"] = os.statvfs("/System/Volumes/Data").f_bavail * os.statvfs("/System/Volumes/Data").f_frsize
    save("RESULT.json",result)
    print(json.dumps({"status":result["status"],"error":result.get("error"),"resultSHA256":sha(E/"RESULT.json"),
                      "pid":result["pid"],"pgid":result["pgid"],"normalLocksReleased":True}),flush=True)
raise SystemExit(0 if result["status"] == "EXACT_INPUT_READ_COMPLETE" else 1)
