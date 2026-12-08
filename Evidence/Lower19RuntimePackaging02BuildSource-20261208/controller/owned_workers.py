"""Observed compiler ownership only. Never signal the shared Xcode build service."""
from pathlib import Path
import os,shlex,subprocess,time,errno,hashlib,signal
COMPILERS={"swift-frontend","swiftc","clang","clang++","ld","swift-autolink-extract","appintentsmetadataprocessor","codesign"}
OUTPUT_OPTIONS={"-o","-emit-module-path","-output-file-map","-serialize-diagnostics-path","-output","--output"}
def clock(): return time.clock_gettime(time.CLOCK_MONOTONIC)
def _parse_rows(output,last_field):
    if output and not output.endswith("\n"):
        raise RuntimeError("Incomplete process identity output")
    rows=[];seen=set()
    for line in output.splitlines():
        fields=line.split(None,10)
        if len(fields)!=11: raise RuntimeError("Unparseable full process identity")
        uid,pid,ppid,pgid,rss=map(int,fields[:5])
        if pid in seen: raise RuntimeError("Duplicate process identity")
        seen.add(pid)
        row={"uid":uid,"pid":pid,"ppid":ppid,"pgid":pgid,"rssBytes":rss*1024,
             "startIdentity":" ".join(fields[5:10]),"command":""}
        # ps right-pads ucomm; preserve original command argument bytes.
        row[last_field]=fields[10].rstrip() if last_field=="accountingName" else fields[10];rows.append(row)
    return rows
def _remaining(deadline):
    remaining=deadline-clock()
    if remaining<=0: raise TimeoutError("Owned-worker observation deadline exceeded")
    return remaining
def read_rows(known_pids=()):
    # One original one-second budget covers both public queries and reconciliation.
    deadline=clock()+1
    inventory=subprocess.run(["/bin/ps","-axo","uid=,pid=,ppid=,pgid=,rss=,lstart=,ucomm="],
                             text=True,capture_output=True,timeout=_remaining(deadline))
    if inventory.returncode: raise RuntimeError("Owned-worker inventory failed: "+inventory.stderr)
    rows=_parse_rows(inventory.stdout,"accountingName")
    if not rows: raise RuntimeError("Empty process identity inventory")
    by_pid={r["pid"]:r for r in rows};known=set(known_pids)
    # Accounting names may be kernel-truncated. They are only a conservative shortlist,
    # never ownership evidence. Actual installed swiftc/clang++ aliases resolve to
    # swift-frontend/clang, both already in the original compiler set.
    selected=[r for r in rows if r["pid"] in known or (
        r["uid"]==os.getuid() and any(name.startswith(r["accountingName"]) for name in COMPILERS))]
    if selected:
        requested={r["pid"] for r in selected}
        detail=subprocess.run(["/bin/ps","-ww","-p",",".join(str(p) for p in sorted(requested)),
                               "-o","uid=,pid=,ppid=,pgid=,rss=,lstart=,command="],
                              text=True,capture_output=True,timeout=_remaining(deadline))
        if detail.returncode not in (0,1) or (detail.returncode==1 and detail.stderr):
            raise RuntimeError("Owned-worker arguments failed: "+detail.stderr)
        detailed=_parse_rows(detail.stdout,"command");found=set()
        for row in detailed:
            pid=row["pid"]
            if pid not in requested: raise RuntimeError("Unexpected targeted process identity")
            original=by_pid[pid]
            if key(row)!=key(original):
                raise RuntimeError("Process identity changed between inventory and arguments")
            if row["command"].startswith("[") and row["command"].endswith("]"):
                raise RuntimeError("Candidate process arguments are unavailable")
            row["accountingName"]=original["accountingName"];by_pid[pid]=row;found.add(pid)
        for pid in requested-found:
            # A candidate that exits between snapshots is absent only after actual ESRCH.
            try: os.kill(pid,0)
            except OSError as exc:
                if exc.errno==errno.ESRCH:
                    del by_pid[pid];continue
                raise RuntimeError("Targeted process absence is unknown") from exc
            raise RuntimeError("Targeted process is present without arguments")
    _remaining(deadline)
    return list(by_pid.values())
def owned_output(row,root):
    if row["uid"]!=os.getuid(): return False
    try: args=shlex.split(row["command"])
    except ValueError: return False
    if not args: return False
    executable=Path(args[0])
    # Private packaging-only profile. Never admit signing a shared input or another product.
    if executable.name=="codesign":
        if executable!=Path("/usr/bin/codesign"):return False
        if "--force" not in args or "--sign" not in args:return False
        index=args.index("--sign")
        if index+1>=len(args) or args[index+1]!="-":return False
        target=Path(args[-1])
        if not target.is_absolute() or ".." in target.parts:return False
        prefix=str(root/"xcode-runtime-packaging02/Build/Products")+"/"
        return str(target).startswith(prefix)
    if executable.name not in COMPILERS: return False
    if not str(executable).startswith("/Applications/Xcode_27.2.app/Contents/Developer/"): return False
    prefix=str(root)+"/"
    return any(a in OUTPUT_OPTIONS and i+1<len(args) and args[i+1].startswith(prefix) for i,a in enumerate(args))
def key(row): return (row["uid"],row["pid"],row["startIdentity"])
class OwnedWorkers:
    def __init__(self,root):
        self.root=Path(root);self.known={};self.active=[];self.unknown=[];self.samples=0
        self.signals=[];self.errors=[];self.closures={};self.peakRSS=0;self.finalStatus="NOT_OBSERVED"
    def observe(self):
        rows=read_rows(e["first"]["pid"] for e in self.known.values());self.samples+=1;current={r["pid"]:r for r in rows}
        matches=[r for r in rows if owned_output(r,self.root)]
        for row in matches:
            identity=key(row);entry=self.known.get(identity)
            if entry is None:
                entry={"first":dict(row),"last":dict(row),"firstClock":clock(),"lastClock":clock(),"peakRSSBytes":row["rssBytes"]}
                self.known[identity]=entry
            else:
                entry["last"]=dict(row);entry["lastClock"]=clock();entry["peakRSSBytes"]=max(entry["peakRSSBytes"],row["rssBytes"])
        self.active=matches;self.unknown=[]
        activekeys={key(r) for r in matches}
        for identity,entry in self.known.items():
            row=current.get(entry["first"]["pid"])
            if row is None:
                try:os.kill(entry["first"]["pid"],0)
                except OSError as exc:
                    if exc.errno==errno.ESRCH:self.closures[identity]="ABSENT_ESRCH";continue
                    self.unknown.append({"identity":entry["first"],"state":"SIGNAL_ZERO_UNKNOWN","errno":exc.errno});continue
                self.unknown.append({"identity":entry["first"],"state":"NOT_IN_PS_BUT_SIGNAL_ZERO_PRESENT"});continue
            if key(row)!=identity:
                self.closures[identity]="ORIGINAL_START_IDENTITY_GONE_PID_REUSED";continue
            self.closures.pop(identity,None)
            if identity not in activekeys:
                self.unknown.append({"identity":row,"state":"KNOWN_IDENTITY_PRESENT_WITHOUT_PROVEN_OWN_OUTPUT"})
        self.peakRSS=max(self.peakRSS,sum(r["rssBytes"] for r in matches))
        self.finalStatus="NO_OWN_COMPILER_WORKERS" if not matches and not self.unknown else "OWN_COMPILER_WORKERS_OR_UNKNOWN"
        return not matches and not self.unknown
    def send(self,sig,label,excluded_pgid=None):
        # One fresh identity snapshot precedes signals. A known PID alone is insufficient.
        fresh=read_rows(e["first"]["pid"] for e in self.known.values())
        for row in fresh:
            identity=key(row)
            if identity not in self.known or not owned_output(row,self.root):continue
            if excluded_pgid is not None and row["pgid"]==excluded_pgid:continue
            event={"label":label,"clock":clock(),"identity":row}
            try:os.kill(row["pid"],sig);event["sent"]=True
            except OSError as exc:event["errno"]=exc.errno;event["sent"]=False
            self.signals.append(event)
    def report(self):
        return {"scope":"Exact original compiler executable plus own output path, UID, PID and start identity; shared build service is excluded.",
                "samples":self.samples,"peakObservedCompilerRSSBytes":self.peakRSS,
                "workers":[dict(v,closure=self.closures.get(k,"NOT_PROVEN_CLOSED")) for k,v in self.known.items()],
                "active":self.active,"unknown":self.unknown,"signals":self.signals,"errors":self.errors,"finalStatus":self.finalStatus}
