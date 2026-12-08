"""Observed compiler ownership only. Never signal the shared Xcode build service."""
from pathlib import Path
import os,shlex,subprocess,time,errno,hashlib,signal
COMPILERS={"swift-frontend","swiftc","clang","clang++","ld","swift-autolink-extract","appintentsmetadataprocessor"}
OUTPUT_OPTIONS={"-o","-emit-module-path","-output-file-map","-serialize-diagnostics-path","-output","--output"}
def clock(): return time.clock_gettime(time.CLOCK_MONOTONIC)
def read_rows():
    result=subprocess.run(["/bin/ps","-axo","uid=,pid=,ppid=,pgid=,rss=,lstart=,command="],text=True,capture_output=True,timeout=1)
    if result.returncode: raise RuntimeError("Owned-worker ps failed: "+result.stderr)
    rows=[]
    for line in result.stdout.splitlines():
        fields=line.split(None,10)
        if len(fields)!=11: raise RuntimeError("Unparseable full process identity")
        uid,pid,ppid,pgid,rss=map(int,fields[:5])
        rows.append({"uid":uid,"pid":pid,"ppid":ppid,"pgid":pgid,"rssBytes":rss*1024,
                     "startIdentity":" ".join(fields[5:10]),"command":fields[10]})
    return rows
def owned_output(row,root):
    if row["uid"]!=os.getuid(): return False
    try: args=shlex.split(row["command"])
    except ValueError: return False
    if not args: return False
    executable=Path(args[0])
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
        rows=read_rows();self.samples+=1;current={r["pid"]:r for r in rows}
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
        fresh=read_rows()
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
