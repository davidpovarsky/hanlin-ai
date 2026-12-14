from pathlib import Path
import datetime, hashlib, json, os, re, shutil, stat, subprocess, sys, time, traceback
sys.dont_write_bytecode = True
REPO = Path('/Users/m1/builds/hanlin-linux-compatibility-source-ff770f81')
SOURCE = REPO/'Scripts/Runtime/linux-poc'
OUT = Path('/Users/m1/builds/hanlin-linux-compatibility-preflight-ff770f81-r6')
WORK = Path('/Users/m1/builds/hanlin-linux-compatibility-0804-ff770f81-r6')
REV = 'a57e71263429906c7dd95b1124313a82b0833cab'
SPEC = REPO/'docs/runtime/linux/functional-compatibility-source-20261208/fetch-binding-r6/compatibility-spec-r6.json'
SPEC_SHA = 'f194fbaaae10d8f428f4acc560001544b8a844a903729afdd8e11630b556efbc'
PROOF_SHA = '14be98be3cd150752e5284af403e2c79fd8a663bf66a6d3e458c37fd06d81930'
CLOSURE_SHA = '0d36e42fde8f23e89ef7b3693280f6839f81179899cd9c1e95e3662208155c3d'
BINDING_SHA = 'b8bde241f099096f4732970542e4c359a4b58b087847a4146d4f78a9f616dbb6'
PREFLIGHT_SCOPE = 'One read-only original-input and capacity preflight; no test, compiler, guest, package, network, signature or provider enumeration execution'
def now(): return datetime.datetime.now(datetime.timezone.utc).isoformat()
def sha(data): return hashlib.sha256(data).hexdigest()
def encode(value): return (json.dumps(value,indent=2,sort_keys=True,allow_nan=False)+'\n').encode()
def save(path,data):
    if not isinstance(data,bytes): data=encode(data)
    with path.open('xb') as out: out.write(data)
    return {'path':str(path),'bytes':len(data),'sha256':sha(data)}
def bounded(path,maximum):
    st=path.lstat()
    assert stat.S_ISREG(st.st_mode) and 0<=st.st_size<=maximum, str(path)
    data=path.read_bytes()
    assert len(data)==st.st_size
    return data
def git(*args):
    return subprocess.check_output(['git',*args],cwd=REPO,timeout=15)
assert not OUT.exists(), 'preflight destination already exists; no overwrite'
OUT.mkdir(mode=0o700)
(OUT/'raw').mkdir()
save(OUT/'preflight-script.py',Path(__file__).read_bytes())
start=now()
summary={'schema':1,'scope':PREFLIGHT_SCOPE,'startedAtUTC':start,
 'controllerRevision':REV,'sourceWorktree':str(REPO),'intendedWorkspace':str(WORK),
 'noExecutionAuthorizationInferred':True,
 'capacityRule':'Measured memory/swap/disk envelope; no CPU idle, load or job count gate',
 'providerEnumerationRepeated':False,'signatureVerificationRepeated':False,
 'commands':{}}
def command(label,argv):
    began=now()
    r=subprocess.run(argv,capture_output=True,timeout=12)
    assert len(r.stdout)<=2*1024**2 and len(r.stderr)<=65536
    a=save(OUT/'raw'/(label+'.stdout'),r.stdout); b=save(OUT/'raw'/(label+'.stderr'),r.stderr)
    summary['commands'][label]={'command':argv,'returncode':r.returncode,'startedAtUTC':began,'endedAtUTC':now(),'stdout':a,'stderr':b}
    assert r.returncode==0, label
    return r.stdout.decode('utf-8','strict')
try:
    assert git('rev-parse','HEAD').decode().strip()==REV
    assert not git('diff','--name-only').strip() and not git('diff','--cached','--name-only').strip()
    summary['trackedSourceUnchanged']=True
    status=git('status','--porcelain','--untracked-files=all')
    assert len(status)<=65536
    summary['sourceStatus']=save(OUT/'source-status.txt',status)
    assert not WORK.exists() and not WORK.is_symlink()
    summary['workspaceAbsent']=True
    spec_data=bounded(SPEC,65536)
    assert sha(spec_data)==SPEC_SHA
    spec=json.loads(spec_data)
    assert spec['run_id']=='compatibility-0804-ff770f81-r6'
    files=[]
    assert len(spec['source_files_sha256'])==12
    for name,want in spec['source_files_sha256'].items():
        path=SOURCE/name
        assert path.resolve().is_relative_to(SOURCE.resolve())
        data=bounded(path,2*1024**2)
        assert sha(data)==want
        relative=path.relative_to(REPO).as_posix()
        assert data==git('show',REV+':'+relative)
        files.append({'path':name,'bytes':len(data),'sha256':want,'equalsFrozenGit':True})
    source_identity=save(OUT/'consumed-source-identity.json',{'revision':REV,'files':files})
    summary['consumedSourceCount']=12
    summary['consumedSourceIdentity']=source_identity
    summary['spec']=save(OUT/'compatibility-spec-r6.json',spec_data)
    # Imported functions below are the reviewed, read-only validators only.
    sys.path.insert(0,str(SOURCE))
    import compatibility_driver as driver
    import pairing_driver as original
    import compatibility_contract as c
    checked,fixtures=driver.read_spec(SPEC,SOURCE)
    assert checked==spec and len(fixtures['files'])==11
    summary['fixtureCount']=11
    summary['fixtureManifest']=save(OUT/'fixtures.json',bounded(SOURCE/'compatibility/fixtures.json',65536))
    swap_before=command('swap-before',['/usr/sbin/sysctl','vm.swapusage'])
    original_proof=original.verify_original_inputs()
    original_bytes=encode(original_proof)
    assert sha(original_bytes)==PROOF_SHA
    summary['originalInputProof']=save(OUT/'original-input-proof.json',original_bytes)
    summary['originalInputSourceFileCount']=len(original_proof['source_files'])
    summary['originalInputFrameworkMemberCount']=sum(len(a['members']) for a in original_proof['artifacts'].values())
    # Only closed-file hashing: do not call verify_metadata or enumerate index records.
    closure_data=bounded(c.INPUT_ROOT/'closure-manifest.json',65536)
    assert sha(closure_data)==CLOSURE_SHA
    closure=json.loads(closure_data)
    assert closure['privateRoot']==str(c.INPUT_ROOT) and len(closure['files'])==23
    rows=[]
    seen=set()
    for item in closure['files']:
        rel=item['path']
        assert rel not in seen
        seen.add(rel)
        path=c.INPUT_ROOT/rel
        assert not path.is_symlink() and path.resolve().is_relative_to(c.INPUT_ROOT.resolve())
        data=bounded(path,16*1024**2)
        assert len(data)==item['bytes'] and sha(data)==item['sha256']
        assert not path.stat().st_mode & 0o222, 'closed metadata writable'
        rows.append({'path':rel,'bytes':len(data),'sha256':sha(data),'matchesClosedManifest':True,'noWriteModeBits':True})
    binding=bounded(SOURCE/'compatibility/fetch-name-bindings.json',131072)
    assert sha(binding)==BINDING_SHA
    summary['metadataCustody']=save(OUT/'metadata-custody.json',{
      'inputRoot':str(c.INPUT_ROOT),'closureBytes':len(closure_data),'closureSHA256':CLOSURE_SHA,
      'files':rows,'bindingSHA256':BINDING_SHA,'providerEnumerationRepeated':False,
      'signatureVerificationRepeated':False,
      'attributedProofs':{
        'initialObservationSHA256':'32d73de0b8695e044307326b1b1ad561cc4d5c77d31486392f377f3f8a2d6264',
        'zeroDispositionSHA256':'c66d76906ec2356afdd32532cbc56d02299320144373ce180bf8bcefcd3591c9'}})
    summary['metadataClosedFileCount']=23
    summary['fetchBindingSHA256']=BINDING_SHA
    mem=command('memory-pressure',['/usr/bin/memory_pressure','-Q'])
    command('vm-stat',['/usr/bin/vm_stat'])
    command('host-cpu',['/usr/sbin/sysctl','hw.ncpu','hw.memsize','vm.loadavg'])
    command('xcode',['/usr/bin/xcodebuild','-version'])
    # Retain only rows pertaining to this still-uncreated owned run.
    p=subprocess.run(['/bin/ps','-axo','pid=,ppid=,pgid=,lstart=,command='],capture_output=True,timeout=12)
    assert p.returncode==0 and len(p.stdout)<=2*1024**2
    owned=[line for line in p.stdout.decode().splitlines() if str(WORK) in line]
    summary['ownedProcessObservation']=save(OUT/'owned-process-observation.json',{
      'atUTC':now(),'command':['/bin/ps','-axo','pid=,ppid=,pgid=,lstart=,command='],
      'returncode':p.returncode,'filter':str(WORK),'matchingRows':owned,
      'unrelatedProcessRowsRetained':False})
    assert not owned, 'a process already references intended new workspace'
    swap_after=command('swap-after',['/usr/sbin/sysctl','vm.swapusage'])
    free=shutil.disk_usage('/Users/m1/builds').free
    m=re.search(r'System-wide memory free percentage:\s*(\d+)%',mem)
    assert m, 'memory observation missing'
    percent=int(m.group(1))
    def used_swap(text):
        match=re.search(r'used\s*=\s*([0-9.]+)([MG])',text)
        assert match, 'swap observation missing'
        return int(float(match.group(1))*(1024**2 if match.group(2)=='M' else 1024**3))
    growth=used_swap(swap_after)-used_swap(swap_before)
    summary.update(initialMinimumFreeDiskBytes=8*1024**3,minimumFreeMemoryPercent=20,
       incrementalOwnedAllocationEstimateBytes=1024**3,
       limits=spec['limits'],watchdogLimits=spec['watchdog_limits'],
       observed={'freeDiskBytes':free,'memoryPressureFreePercent':percent,
         'swapObservedGrowthBytes':growth,'workspaceAbsent':not WORK.exists(),
         'observedOwnedProcesses':owned,'inputClosureSHA256':CLOSURE_SHA,
         'originalInputProofSHA256':PROOF_SHA,'specSHA256':SPEC_SHA,
         'fetchBindingSHA256':BINDING_SHA,
         'capacityDisposition':'GO_RESOURCE_ENVELOPE_ONLY' if free>=8*1024**3 and percent>=20 and growth<=0 else 'STOP_RESOURCE_ENVELOPE'})
    assert free>=8*1024**3 and percent>=20 and growth<=0
    assert git('rev-parse','HEAD').decode().strip()==REV
    assert not git('diff','--name-only').strip() and not git('diff','--cached','--name-only').strip()
    assert not WORK.exists()
    summary['result']='READ_ONLY_PREFLIGHT_PASS'
except BaseException as exc:
    summary['result']='READ_ONLY_PREFLIGHT_FAILED'
    summary['error']={'type':type(exc).__name__,'message':str(exc),'traceback':traceback.format_exc()}
    raise
finally:
    summary['endedAtUTC']=now()
    identity=save(OUT/'preflight.json',summary)
    files=[]
    for p in sorted(OUT.rglob('*')):
        if p.is_file():
            b=p.read_bytes(); files.append({'path':p.relative_to(OUT).as_posix(),'bytes':len(b),'sha256':sha(b)})
    manifest=save(OUT/'manifest.json',{'schema':1,'scope':PREFLIGHT_SCOPE,'files':files})
    print(json.dumps({'preflight':identity,'manifest':manifest,'result':summary['result'],
        'observed':summary.get('observed'),'error':summary.get('error')},sort_keys=True))

