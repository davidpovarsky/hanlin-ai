"""Materialize only eight reviewed original test-controller files; no phase or device action."""
from pathlib import Path
import ast,base64,datetime,gzip,hashlib,json,os,re,signal,subprocess,sys,time,types,uuid

root=Path('/Users/m1/builds/hanlin-rich-state-7e906-3be487f3/native-reuse-attempt01')
prior=root/'controller-runtime-packaging03-build'
dest=root/'controller-test-packaging03-source01'
fixture=root/'fixture-runtime-packaging03'
receipt=root/'STAGE-LIFECYCLE-PACKAGING03-CONTROLLER02.json'
admission_sha=sys.argv[1]
peer=int(sys.argv[2])
assert re.fullmatch(r'[0-9a-f]{64}',admission_sha),'Exact root stage-only admission SHA required'
packet_raw=gzip.decompress(base64.b64decode(sys.argv[3],validate=True))
packet=json.loads(packet_raw)
assert packet['owner']=='/root/presentation_sdk' and packet['destination']==str(dest)
assert packet['rootAdmissionSHA256']==admission_sha
sha=lambda p:hashlib.sha256(p.read_bytes()).hexdigest()
decoded={}
for row in packet['files']:
    rel=Path(row['path']);assert len(rel.parts)==1 and row['mode']==0o644
    data=base64.b64decode(row['base64'],validate=True)
    assert len(data)==row['bytes'] and hashlib.sha256(data).hexdigest()==row['sha256']
    assert row['path'] not in decoded;decoded[row['path']]=data
assert set(decoded)=={'RUN_CONFIG.json','run_phase.py','LOOKUP_EXPECTED.json','phase_guard.py','owned_workers.py','prepare_native.py','resource_probe.py','test_app_identity.py'}
cfg=json.loads(decoded['RUN_CONFIG.json'])
assert hashlib.sha256(decoded['RUN_CONFIG.json']).hexdigest()=='9e968ae76918ecadad4e5587a7dece18e9575b837aa7b8a9d97984296bedc5b9'
assert hashlib.sha256(decoded['run_phase.py']).hexdigest()=='d497913bcd5ff2f4b6476b741f9f1a6f31e3e11b7be27e7caa0194b254244db6'
assert cfg['nativeBuildAuthorized'] is False
assert peer>=cfg['minimumPeerReserveBytes']==1610612736
assert cfg['phases']['test']==240 and cfg['deviceGrowthCapBytes']==1073741824 and cfg['ownAllocationCapBytes']==2147483648
assert cfg['osPeerDiskMarginBytes']==4294967296
locked_paths=[root/'PACKAGING03-LIFECYCLE-ADMISSION.json',root/'PACKAGING03-DEVICE-HANDOFF.json',root/'execution-test-packaging03-01']
for p in [dest,receipt,*locked_paths]:
    assert not p.exists() and not p.is_symlink(),str(p)
assert sha(prior/'RUN_CONFIG.json')=='cde1d03e60b484c9453057f8e67948c688c773f900b357cc7dc6fa0aefc483cd'
assert sha(prior/'run_phase.py')=='4c2cf4f75c690fa6bf11699576abb1f276d6e9c47728ef5cd9865ed38a6a93f7'
prior_cfg=json.loads((prior/'RUN_CONFIG.json').read_text())
for row in cfg['controllerFiles']:
    assert len(decoded[row['path']])==row['bytes'] and hashlib.sha256(decoded[row['path']]).hexdigest()==row['sha256']
assert len(cfg['controllerFiles'])==7 and {r['path'] for r in cfg['controllerFiles']}==set(decoded)-{'RUN_CONFIG.json'}
assert sha(Path('/usr/bin/codesign'))==prior_cfg['codeSignExecutableSHA256']

def source_fences():
    assert sha(fixture/'FIXTURE_COMPLETE_MANIFEST.json')==cfg['fixtureManifestSHA256']
    rows=json.loads((fixture/'FIXTURE_COMPLETE_MANIFEST.json').read_text())['files']
    assert len(rows)==175
    original_stage=root/'STAGE-RUNTIME-PACKAGING03.json'
    assert sha(original_stage)=='4ae88a0615133691b1a2f2f69eed4db87fe78d8602c62cf56904b7738bd71f7b'
    original_rows=json.loads(original_stage.read_text())['fixturePayloads']
    mode_rows={item['path']:item for item in original_rows}
    assert len(original_rows)==len(mode_rows)==175 and set(mode_rows)=={item['path'] for item in rows}
    for row in rows:
        mode_source=mode_rows[row['path']]
        assert mode_source['bytes']==row['bytes'] and mode_source['sha256']==row['sha256']
        assert type(mode_source['mode']) is int
        p=fixture/row['path']
        assert p.is_file() and not p.is_symlink()
        assert p.stat().st_size==row['bytes'] and p.stat().st_mode&0o777==mode_source['mode'] and sha(p)==row['sha256'],row['path']
    names={'verify_lookup_inputs','verify_cached_inputs','verify_original_products','verify_signed_runtime_products'}
    selected=[n for n in ast.parse(decoded['run_phase.py']).body if isinstance(n,ast.FunctionDef) and n.name in names]
    assert len(selected)==4
    ns={'root':root,'controller':prior,'fixture':fixture,'cfg':cfg,'Path':Path,'json':json,'hashlib':hashlib,'sha':sha,'re':re,'uuid':uuid,
        'args':types.SimpleNamespace(phase='test'),'selected_run_path':None}
    exec(compile(ast.Module(body=selected,type_ignores=[]),'<reviewed-original-input-fences-only>','exec'),ns)
    assert ns['verify_cached_inputs']() and ns['verify_original_products']() and ns['verify_signed_runtime_products']()
    assert sha(prior/'run_phase.py')=='4c2cf4f75c690fa6bf11699576abb1f276d6e9c47728ef5cd9865ed38a6a93f7'
    assert sha(prior/'RUN_CONFIG.json')=='cde1d03e60b484c9453057f8e67948c688c773f900b357cc7dc6fa0aefc483cd'
    assert all(not p.exists() and not p.is_symlink() for p in locked_paths),'Stage-only must not admit or invoke test lifecycle'

stage_cap=16*1024**2;first=None

def new_allocated():
    return sum(p.lstat().st_blocks*512 for p in dest.rglob('*'))+dest.lstat().st_blocks*512 if dest.exists() else 0

def gate(sample):
    assert sample['pressure']==1,'MEMORY_PRESSURE'
    assert sample['availablePagesEstimateBytes']>=cfg['minimumAvailablePagesEstimateBytes'],'AVAILABLE_RAM'
    assert sample['ownAllocatedBytes']<cfg['ownAllocationCapBytes'],'ABSOLUTE_OWN_CAP'
    growth=max(0,sample['ownAllocatedBytes']-first['ownAllocatedBytes']) if first is not None else 0
    assert growth<=stage_cap,'STAGE_16_MIB_GROWTH_CAP'
    assert sample['freeBytes']>=max(0,stage_cap-growth)+cfg['osPeerDiskMarginBytes']+peer,'STAGE_16_MIB_AND_OS_PEER_MARGIN'
    assert sample['observedOwnCompilerAndGroupRSSBytes']<=cfg['maximumObservedOwnGroupRSSBytes'],'OWN_RSS'
    assert not sample['observedOwnCompilerPIDs'],'Own producer already active'

def probe():
    p=subprocess.run([sys.executable,str(prior/'resource_probe.py'),str(root)],text=True,capture_output=True,timeout=4)
    assert p.returncode==0,p.stderr
    sample=json.loads(p.stdout);sample['boundedProbeProgress']=p.stderr
    return sample

start=time.monotonic()
def deadline(signum,frame):raise TimeoutError('Original source materialization30s deadline')
signal.signal(signal.SIGALRM,deadline);signal.alarm(30)
report={'owner':cfg['owner'],'sourceCommit':cfg['sourceCommit'],'rootAdmissionSHA256':admission_sha,
    'packetSHA256':hashlib.sha256(packet_raw).hexdigest(),'destination':str(dest),'pid':os.getpid(),'pgid':os.getpgrp(),
    'startedAtUTC':datetime.datetime.now(datetime.timezone.utc).isoformat(),'peerReserveBytes':peer,'changedFiles':0,
    'nativeBuilds':0,'runtimeTests':0,'phaseInvocations':0,'deviceActions':0,'samples':[],'status':'BEFORE_SOURCE_ADMISSION'}
try:
    source_fences()
    for i in range(2):
        sample=probe();report['samples'].append(sample)
        if first is None:first=sample
        gate(sample)
        if i==0:time.sleep(1)
    first,second=report['samples']
    assert (second['swapouts']-first['swapouts'])*second['pageSize']<=67108864,'PAIRED_SWAP_GROWTH'
    assert time.monotonic()-start<25,'Insufficient original source-copy interval'
    dest.mkdir()
    for row in packet['files']:
        p=dest/row['path']
        with p.open('xb') as stream:stream.write(decoded[row['path']])
        p.chmod(row['mode']);report['changedFiles']+=1
        assert new_allocated()<=stage_cap,'STAGE_16_MIB_WRITE_CAP'
    assert report['changedFiles']==8
    assert {p.name for p in dest.iterdir()}==set(decoded)
    for row in packet['files']:
        p=dest/row['path']
        assert p.is_file() and not p.is_symlink() and p.stat().st_mode&0o777==row['mode']
        assert p.stat().st_size==row['bytes'] and sha(p)==row['sha256']
    source_fences()
    post=probe();report['postflight']=post;gate(post)
    assert (post['swapouts']-first['swapouts'])*post['pageSize']<=67108864,'POSTFLIGHT_SWAP_GROWTH'
    assert new_allocated()<=stage_cap,'STAGE_16_MIB_POSTFLIGHT_CAP'
    report.update(status='EIGHT_TEST_CONTROLLER_FILES_STAGED_LIFECYCLE_LOCKED',phaseIncrementCapBytes=stage_cap,liveAdmissionAndHandoffAbsent=True,sourceCacheProductsAndGenerationUnchanged=True,
        configSHA256=sha(dest/'RUN_CONFIG.json'),controllerFiles=[{k:v for k,v in row.items() if k!='base64'} for row in packet['files']])
except BaseException as exc:
    report['status']='STAGE_REFUSED_OR_FAILED';report['error']=repr(exc);raise
finally:
    signal.alarm(0)
    report['finishedAtUTC']=datetime.datetime.now(datetime.timezone.utc).isoformat();report['elapsedSeconds']=time.monotonic()-start
    report['sourceBodyAlarmCancelledBeforeReceipt']=True
    report['newControllerAllocatedBytes']=sum(p.lstat().st_blocks*512 for p in dest.rglob('*'))+dest.lstat().st_blocks*512 if dest.exists() else 0
    with receipt.open('x') as stream:stream.write(json.dumps(report,indent=2)+'\n')
    print(json.dumps({'path':str(receipt),'sha256':sha(receipt),'status':report['status'],'pid':os.getpid(),'pgid':os.getpgrp(),'changedFiles':report['changedFiles']}),flush=True)
