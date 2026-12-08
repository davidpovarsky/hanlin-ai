#!/usr/bin/env python3
"""Close existing source0804 execution bytes only; no producer, runtime or upload."""
from datetime import datetime, timezone
import hashlib,json,os,pathlib,shutil,stat,subprocess,time,zipfile
ROOT=pathlib.Path('/Users/m1/builds/hanlin-linux-native-0804-ff770f81')
HOSTED=pathlib.Path('/Users/m1/builds/hanlin-linux-ci-0804-ff770f81')
PUBLISHED=pathlib.Path('/Users/m1/builds/hanlin-linux-upstream-0804-assets-ff770f81')
CONTROL='1b12fd54fcf7ad8377b84b0b4ffd2998b5c9cf96'
NATIVE=ROOT/'evidence/native-r2'
PREFIX='closed-source-0804-1b12fd54'
START=time.monotonic()
DEADLINE=180
MAX_FILE=512*1024**2
MAX_TOTAL=1024**3
TARGET=ROOT/'closed-source-0804-1b12fd54.zip'
PARTIAL=ROOT/'closed-source-0804-1b12fd54.partial.zip'

def utc():return datetime.now(timezone.utc).isoformat()
def bounded_guard():
    if time.monotonic()-START>DEADLINE:raise TimeoutError('Finite closure deadline exceeded')
    if shutil.disk_usage(ROOT).free<4*1024**3:raise RuntimeError('Insufficient remaining disk for owned closure')
def fingerprint(path):
    h=hashlib.sha256()
    with path.open('rb') as f:
        for b in iter(lambda:f.read(1024*1024),b''):h.update(b)
    return {'sizeBytes':path.stat().st_size,'sha256':h.hexdigest()}

assert not TARGET.exists() and not PARTIAL.exists()
assert json.loads((ROOT/'outcome.json').read_bytes())['status']=='BUILT_AND_FUNCTIONALLY_EXECUTED'
assert json.loads((ROOT/'closure/local-source-0804-summary.json').read_bytes())['postClosureOwnedProcesses']==[]
bounded_guard()
source_archive=ROOT/'closure'/('controller-'+CONTROL+'.tar.gz')
subprocess.run(['git','archive','--format=tar.gz','--output',str(source_archive),CONTROL,
    'Scripts/Runtime/swipterm-source-poc.py','Scripts/Runtime/linux-poc/Package.swift',
    'Scripts/Runtime/linux-poc/run_poc.py','Scripts/Runtime/linux-poc/Sources/HanlinLinuxUpstreamPOC/main.swift',
    '.github/workflows/check-runtime-dependency-updates.yml'],cwd=ROOT/'source',check=True,timeout=20)
entries={}
def add(path,name):
    info=path.lstat()
    if not stat.S_ISREG(info.st_mode) or info.st_size>MAX_FILE:raise ValueError('Not a bounded regular source: '+str(path))
    rel=pathlib.PurePosixPath(name)
    if rel.is_absolute() or '..' in rel.parts or name in entries:raise ValueError('Unsafe or duplicate payload name')
    entries[name]=path

def tree(folder,prefix):
    for path in sorted(folder.rglob('*')):
        if path.is_symlink():raise ValueError('Unexpected link in evidence payload: '+str(path))
        if path.is_file():add(path,prefix+'/'+path.relative_to(folder).as_posix())

for folder,prefix in [(NATIVE,'native'),(ROOT/'evidence/native','initial-auth-only'),(ROOT/'inspection','inspection'),
                      (ROOT/'comparison','comparison'),(ROOT/'license-binding','license-binding'),(ROOT/'closure','closure')]:tree(folder,prefix)
for name in ['execute-local-0804.py','execute-local-0804-r2.py','local-spec.json','local-spec-r2.json','capacity-plan.json','capacity-plan-r2.json',
             'environment.json','capacity-admission.json','outcome.json','progress.json','toolchain-consumed.json',
             'compare-local-0804.py','bind-local-0804-go-license-sources.py','close-source-0804.py']:
    add(ROOT/name,'run/'+name)
for name in ['gomobile','gobind']:add(ROOT/'go/bin'/name,'bootstrap-bin/'+name)
for name in ['go1.26.8.darwin-arm64.tar.gz','original-installer-receipt.json']:add(ROOT/'toolchain'/name,'toolchain/'+name)
add(ROOT/'functional/alpine-minirootfs-3.25.0-aarch64.tar.gz','functional-input/alpine-minirootfs-3.25.0-aarch64.tar.gz')
add(ROOT/'functional/Package.swift','functional-input/Package.swift')
for stage in ['guest','kernel']:
    add(HOSTED/'artifacts'/(stage+'-artifact.zip'),'hosted/artifacts/'+stage+'-artifact.zip')
    for suffix in ['closure','members']:add(HOSTED/'artifacts'/(stage+'-'+suffix+'.json'),'hosted/artifacts/'+stage+'-'+suffix+'.json')
add(HOSTED/'artifacts/linux-stage-authentication.json','hosted/artifacts/linux-stage-authentication.json')
tree(HOSTED/'api','hosted/api');tree(HOSTED/'logs','hosted/logs')
for library in ['LibSwipterm','LibSwiptermKernel']:add(PUBLISHED/'archives'/(library+'.xcframework.zip'),'published0804/'+library+'.xcframework.zip')
add(PUBLISHED/'closed-assets.json','published0804/closed-assets.json')
assert len(entries)<=1024 and sum(p.stat().st_size for p in entries.values())<=MAX_TOTAL
pins={
 'hosted/artifacts/guest-artifact.zip':'525cf5cc543b2c718741ae5a5148ea083bd3739ccb199b717c1b453cb9912c33',
 'hosted/artifacts/kernel-artifact.zip':'708aec8f419f611abfb251028a19323a949a4a1940791fc4bd7735b2183cce33',
 'published0804/LibSwipterm.xcframework.zip':'696058db22d4052f45a321d1fd4cdb937f4539b414ef519f2e9b09d4167a61e8',
 'published0804/LibSwiptermKernel.xcframework.zip':'b257c5e38fc9f3b4650fcdaede7ef918ab527837d01e2dd4d1153e166cec104b',
 'native/functional/HanlinLinuxUpstreamPOC':'eb8572f5e29976a5162f50b865d260e7cfa1c11383b082347950b79d0e549c58',
 'toolchain/go1.26.8.darwin-arm64.tar.gz':'a012b25b571bd0138a03dcd25375ceba866fe5ca822f426d2c66a4de56fd3f4b',
}
manifest={'schemaVersion':1,'sourceProfile':'original-0804','controllerRevision':CONTROL,'localRunID':'hanlin-local-0804-ff770f81-20261208-02',
          'originRunID':48077466209,'originAttempt':1,'payloads':{}}
started=utc()
with zipfile.ZipFile(PARTIAL,'x',allowZip64=True,compresslevel=6) as bundle:
    for name,path in sorted(entries.items()):
        bounded_guard();before=path.stat();z=zipfile.ZipInfo.from_file(path,PREFIX+'/'+name)
        z.compress_type=zipfile.ZIP_STORED if path.suffix.lower() in ['.zip','.gz'] else zipfile.ZIP_DEFLATED
        h=hashlib.sha256();count=0
        with path.open('rb') as src,bundle.open(z,'w',force_zip64=True) as dest:
            for chunk in iter(lambda:src.read(1024*1024),b''):
                bounded_guard();count+=len(chunk)
                if count>before.st_size:raise RuntimeError('Payload grew while closing')
                h.update(chunk);dest.write(chunk)
        after=path.stat()
        if (before.st_ino,before.st_size,before.st_mtime_ns)!=(after.st_ino,after.st_size,after.st_mtime_ns) or count!=before.st_size:raise RuntimeError('Payload mutated while closing')
        if name in pins and h.hexdigest()!=pins[name]:raise RuntimeError('Core immutable input/output pin mismatch: '+name)
        manifest['payloads'][name]={'sizeBytes':count,'sha256':h.hexdigest(),'mode':oct(stat.S_IMODE(before.st_mode)),'sourcePath':str(path)}
    manifest_raw=(json.dumps(manifest,indent=2,sort_keys=True)+'\n').encode()
    bundle.writestr(PREFIX+'/payload-manifest.json',manifest_raw,compress_type=zipfile.ZIP_DEFLATED)
(ROOT/'closure/payload-manifest.json').write_bytes(manifest_raw)
with zipfile.ZipFile(PARTIAL) as bundle:
    assert len(bundle.infolist())==len(manifest['payloads'])+1
    for name,expected in manifest['payloads'].items():
        bounded_guard();h=hashlib.sha256();count=0
        with bundle.open(PREFIX+'/'+name) as f:
            for chunk in iter(lambda:f.read(1024*1024),b''):count+=len(chunk);h.update(chunk)
        if {'sizeBytes':count,'sha256':h.hexdigest()}!={k:expected[k] for k in ['sizeBytes','sha256']}:raise RuntimeError('Archive payload failed SHA/CRC closure')
    assert bundle.read(PREFIX+'/payload-manifest.json')==manifest_raw
assert not TARGET.exists();PARTIAL.rename(TARGET);TARGET.chmod(0o444)
receipt={'schemaVersion':1,'status':'CLOSED_BYTES_AND_CRC_VERIFIED','startedAt':started,'completedAt':utc(),'archive':str(TARGET),**fingerprint(TARGET),
         'payloadCount':len(manifest['payloads']),'zipMemberCount':len(manifest['payloads'])+1,'payloadBytes':sum(v['sizeBytes'] for v in manifest['payloads'].values()),
         'payloadManifest':{'sizeBytes':len(manifest_raw),'sha256':hashlib.sha256(manifest_raw).hexdigest()},
         'scope':'Current hosted480774 Linux containers + separately authenticated local0804 native producer and its actually executed consumer; exact original published0804 comparison pair; sources/notices/tools/raw evidence.',
         'producerOrRuntimeReexecuted':False,'uploadPerformed':False,'originalGitHubWorkflowPassed':False,'distributionAllowed':False,'physicalDeviceAcceptance':False,'productAcceptance':False}
(ROOT/'closure/archive-closure.json').write_text(json.dumps(receipt,indent=2)+'\n');print(json.dumps(receipt))
