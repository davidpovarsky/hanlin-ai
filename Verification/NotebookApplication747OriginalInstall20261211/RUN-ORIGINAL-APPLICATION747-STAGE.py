from pathlib import Path
import subprocess,os,signal,time,json,hashlib,datetime,traceback
BASE=Path("/mnt/development/projects/evidence/notebook-hanlin-application473-5d1c1ec6")
EV=BASE/"original-application747-stage-02"
EV.mkdir(exist_ok=False)
started=time.monotonic();deadline=started+240
HOST="scaleway-mac"
REMOTE="/Users/m1/builds/notebook-hanlin-application473-5d1c1ec6"
INPUT=REMOTE+"/original-application747-continuation-01"
packet=BASE/"APPLICATION747-CONTROL-INPUTS.tar.gz"
proof=Path("/dev/shm/notebook-hanlin-runtime473-work-5d1c1ec6/transfer-cache/native-proof-objects.pack")
result={"state":"FAIL","startedAt":datetime.datetime.now(datetime.timezone.utc).isoformat(),"wholeSeconds":240,"commands":[],"remoteInput":INPUT}
def call(args,label,budget,data=None):
    remaining=min(budget,deadline-time.monotonic()-15)
    assert remaining>0,"Original staging whole budget exhausted"
    p=subprocess.Popen(args,stdin=subprocess.PIPE if data is not None else subprocess.DEVNULL,stdout=subprocess.PIPE,stderr=subprocess.PIPE,start_new_session=True)
    item={"label":label,"pid":p.pid,"pgid":os.getpgid(p.pid),"timeout":remaining}
    assert item["pgid"]==p.pid
    try:
        out,err=p.communicate(data,timeout=remaining)
    except subprocess.TimeoutExpired:
        if p.poll() is None and os.getpgid(p.pid)==p.pid:
            os.killpg(p.pid,signal.SIGTERM)
        try: out,err=p.communicate(timeout=5)
        except subprocess.TimeoutExpired:
            if p.poll() is None and os.getpgid(p.pid)==p.pid:os.killpg(p.pid,signal.SIGKILL)
            out,err=p.communicate(timeout=5)
        item["timedOut"]=True
    (EV/(label+".stdout")).write_bytes(out);(EV/(label+".stderr")).write_bytes(err)
    item["returncode"]=p.returncode;item["reaped"]=p.poll() is not None
    try:os.killpg(p.pid,0);item["groupAbsent"]=False
    except ProcessLookupError:item["groupAbsent"]=True
    result["commands"].append(item)
    assert p.returncode==0 and not item.get("timedOut") and item["groupAbsent"],item
    return out.decode()
def ssh(code,label,budget):
    return call(["sudo","-n","-u","d_povarsky","--","ssh","-oBatchMode=yes","-oConnectTimeout=5",HOST,"/opt/homebrew/bin/python3.12","-"],label,budget,code.encode())
try:
    assert packet.stat().st_size==155431 and hashlib.sha256(packet.read_bytes()).hexdigest()=="e131302ff39ddd2cd443aae219e24a72ab2e9e94c9028aae6f182cdeabf627a5"
    assert proof.stat().st_size==123166559 and hashlib.sha256(proof.read_bytes()).hexdigest()=="d4400a5cc931e7e58e7f92e0c2469d977d6dbbd9873051459dc73a4f9cc387b0"
    bootstrap="""from pathlib import Path
import os,json,hashlib,shutil,fcntl,importlib.util,time,datetime,subprocess
root=Path('/Users/m1/builds/notebook-hanlin-application473-5d1c1ec6')
target=root/'original-application747-continuation-01'
assert os.getuid()==501 and os.uname().nodename=='109bcd84-6a7a-475f-9c53-0cf427912d04'
assert not target.exists()
control=root/'original-install-inputs/original-control-f871/run_union10_native_host.py'
assert hashlib.sha256(control.read_bytes()).hexdigest()=='f8714617ac9e4a61a58756ec0be7191b254c72afbe2f6f1cac3a7ccce793eb68'
s=importlib.util.spec_from_file_location('original_stage_custody',control);m=importlib.util.module_from_spec(s);s.loader.exec_module(m)
memory=m.memory_state();free=shutil.disk_usage('/System/Volumes/Data').free
assert memory['pressureLevel']!=4 and memory['availableEstimateBytes']>=6*1024**3
assert free>=(2.125+4+.5)*1024**3,'Original complete installation floor before input staging'
rows=subprocess.check_output(['/bin/ps','-axo','pid,ppid,pgid,comm'],text=True,timeout=10).splitlines()[1:]
heavy=[x for x in rows if len(x.strip().split(None,3))==4 and Path(x.strip().split(None,3)[3]).name in ('xcodebuild','swift-frontend','clang','clang++','simctl','rsync','scp')]
assert not heavy,heavy
owner=json.loads((root/'STAGING-OWNER.json').read_text());assert owner['agentID']=='agent-0e80c0871bea4a80bdf397acc3a9c03c'
with (root/'operation.lock').open('a+') as lock:
 fcntl.flock(lock,fcntl.LOCK_EX|fcntl.LOCK_NB)
 target.mkdir()
 receipt={'agentID':owner['agentID'],'source':'7473538ac5e008fd27733f6f429af2d1cc3582c3','base':owner['source'],'at':datetime.datetime.now(datetime.timezone.utc).isoformat(),'stageStartedEpoch':time.time(),'stagePID':os.getpid(),'stagePGID':os.getpgid(0),'freeBeforeBytes':free,'memory':memory,'ownTotalNEWGiB':2.125,'ownStageRAMGiB':.25,'actualPeers':[],'originalInstallNotStarted':True}
 (target/'STAGING-OWNER.json').write_text(json.dumps(receipt,indent=2)+'\\n')
 fcntl.flock(lock,fcntl.LOCK_UN)
print(json.dumps(receipt))
"""
    result["admission"]=json.loads(ssh(bootstrap,"mac-stage-admission",30))
    call(["sudo","-n","-u","d_povarsky","--","scp","-oBatchMode=yes","-oConnectTimeout=5",str(packet),str(proof),HOST+":"+INPUT+"/"],"copy-exact-source-and-proof",180)
    verify="""from pathlib import Path,PurePosixPath
import os,json,hashlib,tarfile,shutil,fcntl,datetime,stat
root=Path('/Users/m1/builds/notebook-hanlin-application473-5d1c1ec6');target=root/'original-application747-continuation-01'
p=target/'APPLICATION747-CONTROL-INPUTS.tar.gz'
assert hashlib.sha256(p.read_bytes()).hexdigest()=='e131302ff39ddd2cd443aae219e24a72ab2e9e94c9028aae6f182cdeabf627a5'
with (root/'operation.lock').open('a+') as lock:
 fcntl.flock(lock,fcntl.LOCK_EX|fcntl.LOCK_NB)
 with tarfile.open(p) as t:
  entries=t.getmembers()
  for x in entries:
   n=PurePosixPath(x.name);assert not n.is_absolute() and '..' not in n.parts and x.isfile()
  for x in entries:
   dest=target/x.name;assert not dest.exists();dest.parent.mkdir(parents=True,exist_ok=True)
   data=t.extractfile(x).read();dest.write_bytes(data);dest.chmod(x.mode & 0o777)
 manifest=json.loads((target/'INPUTS.json').read_text())
 assert hashlib.sha256((target/'INPUTS.json').read_bytes()).hexdigest()=='92e9d508bb8ec801164a61a43bdb740aee999ae93e4656a0ab87007fd000e160'
 for name,item in manifest['files'].items():
  fp=target/name;assert fp.is_file() and not fp.is_symlink();assert fp.stat().st_size==item['bytes'] and hashlib.sha256(fp.read_bytes()).hexdigest()==item['sha256'],name
 owner=json.loads((target/'STAGING-OWNER.json').read_text())
 allocation=sum(x.lstat().st_blocks*512 for x in [target,*target.rglob('*')])+32768
 result={'state':'STAGED_EXACT_APPLICATION747_INPUTS','at':datetime.datetime.now(datetime.timezone.utc).isoformat(),'source':manifest['source'],'files':len(manifest['files']),'inputSHA256':'92e9d508bb8ec801164a61a43bdb740aee999ae93e4656a0ab87007fd000e160','verifyPID':os.getpid(),'verifyPGID':os.getpgid(0),'newAllocatedBytes':allocation,'freeBeforeBytes':owner['freeBeforeBytes'],'freeAfterBytes':shutil.disk_usage('/System/Volumes/Data').free,'originalInstallNotStarted':True,'newAllocatedIncludesConservative32KiBReceiptAllowance':True}
 (target/'STAGING-VERIFIED.json').write_text(json.dumps(result,indent=2)+'\\n')
 fcntl.flock(lock,fcntl.LOCK_UN)
print(json.dumps(result))
"""
    result["verification"]=json.loads(ssh(verify,"mac-stage-verification",30))
    result["state"]="PASS_EXACT_APPLICATION747_STAGING"
except BaseException as e:
    result["error"]=repr(e);result["traceback"]=traceback.format_exc()
finally:
    result.update(finishedAt=datetime.datetime.now(datetime.timezone.utc).isoformat(),seconds=time.monotonic()-started,remoteInstallNotStarted=True,physicalClosure="INDEPENDENT_CHECK_REQUIRED")
    (EV/"RESULT.json").write_text(json.dumps(result,indent=2)+"\n");print(json.dumps(result))
raise SystemExit(0 if result["state"]=="PASS_EXACT_APPLICATION747_STAGING" else 1)
