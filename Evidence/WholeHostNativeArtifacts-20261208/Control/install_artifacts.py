"""Thin task adapter for the ORIGINAL native_artifacts CLI; no alternate installer or validator."""
from pathlib import Path, PurePosixPath
import argparse, configparser, datetime, hashlib, json, os, re, stat, subprocess, sys, time, unicodedata, uuid

ROOT=Path('/Users/m1/builds/hanlin-response-wholehost-47b3-3be487f3')
SOURCE=ROOT/'source'
CONTROL=ROOT/'controller-artifacts01'
PHASE=ROOT/'execution-artifacts01'
CACHE=ROOT/'native-artifact-cache'
COMMIT='85f65dcc13da3810dc8bd59d1b9fc8ecc9afd005'
TREE='6b172faf59f1cf922cc68ddf1d0aab44dfdc97e8'
REMOTE='https://github.com/davidpovarsky/hanlin-ai.git'
MANIFEST_SHA='b371c0a0108111bce2717451c8c495ee750762c8416039f7a647c80230259bc9'
INSTALLER_SHA='2e608da621da4205e738d75bd9143ef1164183db85acf4220bdd099603cd6570'
CATALOG_SHA='c43be9d4b0558cac48e460243a696d06edd60c26a6ba427188528ecaa2ea591b'

def digest(path):
    h = hashlib.sha256()
    with path.open('rb') as stream:
        for part in iter(lambda: stream.read(1024 * 1024), b''):
            h.update(part)
    return h.hexdigest()

def now():
    return datetime.datetime.now(datetime.timezone.utc).isoformat()

ap=argparse.ArgumentParser();ap.add_argument('--run-uuid',required=True);args=ap.parse_args()
assert str(uuid.UUID(args.run_uuid))==args.run_uuid
assert os.getuid()==501
assert ROOT.is_dir() and not ROOT.is_symlink() and ROOT.resolve()==ROOT and ROOT.stat().st_uid==501
assert SOURCE.is_dir() and not SOURCE.is_symlink() and SOURCE.resolve()==SOURCE
assert PHASE.is_dir() and not PHASE.is_symlink()
cfg=json.loads((CONTROL/'RUN_CONFIG.json').read_text())
assert cfg['owner']=='/root/shortcuts_source' and cfg['sourceCommit']==COMMIT
assert cfg['installAuthorized'] is True
assert all(cfg[k] is False for k in ['sourceStageAuthorized','resolveAuthorized','nativeBuildAuthorized','runtimeAuthorized'])
assert not os.path.lexists(CACHE), 'One new own cache; no reuse or automatic retry'
installed_receipt=SOURCE/'.hanlin-sdk/native-artifacts-installed.json'
assert not os.path.lexists(installed_receipt), 'First original15 installation only'
manifest_path=ROOT/'controller-update85-tip-source02/SOURCE-MANIFEST.json'
assert manifest_path.is_file() and not manifest_path.is_symlink() and digest(manifest_path)==MANIFEST_SHA
manifest=json.loads(manifest_path.read_text());rows=manifest['files']
assert manifest['sourceCommit']==COMMIT and manifest['tree']==TREE and len(rows)==23846
assert manifest['logicalBlobBytes']==741727678 and manifest['gitlinks']==0 and manifest['filterAttributesPresent'] is False
installer=SOURCE/'Scripts/SDK/native_artifacts.py';catalog_path=SOURCE/'docs/native-artifacts.json'
assert digest(installer)==INSTALLER_SHA and digest(catalog_path)==CATALOG_SHA
catalog=json.loads(catalog_path.read_text())
records=catalog['artifacts'];expected_targets=[x['target'] for x in records]
assert catalog['state']=='published' and catalog['scope']=='full'
assert len(records)==15 and len(set(expected_targets))==15 and set(expected_targets)==set(catalog['requiredTargets'])
assert len(catalog['inputSHA256'])==16 and sum(x['bytes'] for x in records)==189196813
assert sum(len(x['libraries']) for x in records)==36
assert all(x['kind']=='xcframework' for x in records)
for name,expected in catalog['inputSHA256'].items():assert digest(SOURCE/name)==expected,name

def accepted_source_exact():
    bound=cfg['acceptedSourceUpdate']
    assert re.fullmatch(r'[a-f0-9]{64}',bound['rootReviewSHA256'])
    for row in cfg['acceptedS1Proof']:
        p=ROOT/row['path'];assert p.is_file() and not p.is_symlink() and digest(p)==row['sha256'],row['path']
    for name,key in [('RESULT.json','resultSHA256'),('SOURCE-CUSTODY.json','custodySHA256'),('INDEPENDENT-CLOSURE.json','closureSHA256')]:
        p=ROOT/'execution-source-update02'/name
        assert p.is_file() and not p.is_symlink() and digest(p)==bound[key]
    result=json.loads((ROOT/'execution-source-update02/RESULT.json').read_text())
    custody=json.loads((ROOT/'execution-source-update02/SOURCE-CUSTODY.json').read_text())
    assert result['status']=='SOURCE_CHECKOUT_COMPLETED_REQUIRES_SCOPE_REVIEW'
    assert result['sourceCommit']==COMMIT and result['runUUID']==bound['runUUID']
    assert result['guardianExit']==0 and result['ownGroupObserved']==result['guardianGroupObserved']=='ABSENT_ESRCH'
    assert result['errors']==[] and result['originalSourceUnchanged'] is True
    assert result['dump']['sha256']==bound['custodySHA256']
    assert custody['sourceCommit']==COMMIT and custody['tree']==TREE and custody['runUUID']==bound['runUUID']
    assert custody['status']=='CURRENT_SOURCE_CHECKOUT_VERIFIED' and custody['verifiedFiles']==23846
    assert custody['acceptedS1ProofUnchanged'] is True and custody['acceptedOldSourceVerifiedBeforeFetch'] is True
    return True

assert accepted_source_exact()
receipt_path=PHASE/'ARTIFACT-CUSTODY.json';assert not os.path.lexists(receipt_path)
# Retain the configured credential mechanism in memory; never copy or print it.
# All repository scope/alternate overrides are removed only from this child's environment.
env = dict(os.environ)
for name in list(env):
    if name in {'GIT_DIR', 'GIT_WORK_TREE', 'GIT_COMMON_DIR', 'GIT_OBJECT_DIRECTORY',
                'GIT_ALTERNATE_OBJECT_DIRECTORIES', 'GIT_INDEX_FILE', 'GIT_NAMESPACE',
                'GIT_CONFIG', 'GIT_CONFIG_COUNT', 'GIT_CONFIG_PARAMETERS',
                'GIT_LFS_SKIP_SMUDGE', 'GIT_TRACE', 'GIT_TRACE_PACKET', 'GIT_TRACE_CURL',
                'GIT_CURL_VERBOSE'} or name.startswith(('GIT_CONFIG_KEY_', 'GIT_CONFIG_VALUE_', 'GIT_TRACE2')):
        env.pop(name, None)
env.update({'GIT_TERMINAL_PROMPT': '0', 'GIT_NO_LAZY_FETCH': '1',
            'GIT_NO_REPLACE_OBJECTS': '1', 'GIT_OPTIONAL_LOCKS': '0'})
git_base = ['/usr/bin/git', '--no-replace-objects', '-c', 'core.hooksPath=/dev/null',
            '-c', 'core.autocrlf=false', '-c', 'core.attributesFile=/dev/null',
            '-c', 'core.fsmonitor=false', '-c', 'submodule.recurse=false',
            '-c', 'gc.auto=0', '-c', 'maintenance.auto=false']

report={'owner':cfg['owner'],'sourceCommit':COMMIT,'tree':TREE,'runUUID':args.run_uuid,
        'startedAtUTC':now(),'workerPID':os.getpid(),'workerPGID':os.getpgrp(),
        'sourceManifestSHA256':MANIFEST_SHA,'installerSHA256':INSTALLER_SHA,'catalogSHA256':CATALOG_SHA,
        'commands':[],'status':'ARTIFACTS_NOT_QUALIFIED','install':True,'support':False,
        'resolve':False,'nativeBuild':False,'nativeTests':0,'deviceAction':False,
        'foreignRepositoryOrCacheWrites':False,'newInstallerOrNativeValidator':False}
def save_progress():
    (PHASE / 'ARTIFACT-PROGRESS.json').write_text(json.dumps(report, indent=2) + '\n')

def git(label, arguments, *, in_source=True):
    argv = git_base + (['-C', str(SOURCE)] if in_source else []) + arguments
    out_path, err_path = PHASE / (label + '.stdout'), PHASE / (label + '.stderr')
    started = time.monotonic()
    with out_path.open('xb', buffering=0) as out, err_path.open('xb', buffering=0) as err:
        # Inherit the guardian-owned group. There is no detached Git worker/session.
        child = subprocess.Popen(argv, cwd=ROOT, env=env, stdin=subprocess.DEVNULL,
                                 stdout=out, stderr=err)
        try:
            assert os.getpgid(child.pid) == os.getpgrp()
        except ProcessLookupError:
            assert child.poll() is not None
        code = child.wait()
    row = {'label': label, 'argv': argv, 'pid': child.pid,
           'inheritedPGID': os.getpgrp(), 'returncode': code,
           'seconds': time.monotonic() - started,
           'stdoutPath': str(out_path), 'stdoutBytes': out_path.stat().st_size,
           'stdoutSHA256': digest(out_path), 'stderrPath': str(err_path),
           'stderrBytes': err_path.stat().st_size, 'stderrSHA256': digest(err_path)}
    report['commands'].append(row)
    save_progress()
    assert code == 0, 'Original Git command failed: ' + label
    return out_path.read_bytes()

def verify_index(index, rows):
    actual_index = {}
    for record in index.split(b'\0'):
        if not record:
            continue
        header, name = record.split(b'\t', 1)
        mode, oid, stage = header.split()
        assert stage == b'0'
        actual_index[name.decode()] = (mode.decode(), oid.decode())
    assert actual_index == {row['path']: (row['mode'], row['oid']) for row in rows}

def verify_independence():
    git_dir = SOURCE / '.git'
    assert git_dir.is_dir() and not git_dir.is_symlink() and git_dir.resolve() == git_dir
    for rel in ['commondir', 'worktrees', 'objects/info/alternates', 'objects/info/http-alternates']:
        assert not os.path.lexists(git_dir / rel), rel
    local_cfg = configparser.RawConfigParser()
    local_cfg.read(git_dir / 'config')
    assert set(local_cfg.sections()) == {'core', 'remote "origin"'}
    assert local_cfg.get('core', 'bare') == 'false'
    assert local_cfg.get('remote "origin"', 'url') == REMOTE
    assert not local_cfg.has_option('core', 'worktree')
    assert not local_cfg.has_option('remote "origin"', 'promisor')
    assert not local_cfg.has_option('remote "origin"', 'partialclonefilter')
    own_git_files = 0
    for current, dirs, names in os.walk(git_dir, followlinks=False):
        for name in dirs + names:
            path = Path(current) / name
            st = path.lstat()
            assert not stat.S_ISLNK(st.st_mode), str(path)
            assert st.st_uid == os.getuid(), str(path)
            if stat.S_ISREG(st.st_mode):
                assert st.st_nlink == 1 and not path.name.endswith('.promisor'), str(path)
                own_git_files += 1
            else:
                assert stat.S_ISDIR(st.st_mode), str(path)

    return own_git_files

def verify_tracked_source(rows):
    verified_bytes = 0
    for row in rows:
        rel = PurePosixPath(row['path'])
        assert not rel.is_absolute() and '..' not in rel.parts and '.git' not in rel.parts
        path = SOURCE / row['path']
        st = path.lstat()
        assert st.st_uid == os.getuid() and st.st_nlink == 1, row['path']
        h = hashlib.sha1(('blob ' + str(row['bytes']) + '\0').encode())
        if row['mode'] == '120000':
            assert stat.S_ISLNK(st.st_mode)
            target = os.readlink(path)
            assert target == row['target']
            payload = os.fsencode(target)
            assert len(payload) == row['bytes']
            assert path.resolve().is_relative_to(SOURCE) and path.exists()
            h.update(payload)
        else:
            assert stat.S_ISREG(st.st_mode) and st.st_size == row['bytes'], row['path']
            assert stat.S_IMODE(st.st_mode) == {'100644': 0o644, '100755': 0o755}[row['mode']], row['path']
            with path.open('rb') as stream:
                for part in iter(lambda: stream.read(1024 * 1024), b''):
                    h.update(part)
        assert h.hexdigest() == row['oid'], row['path']
        verified_bytes += row['bytes']
    return {'verifiedFiles': len(rows), 'verifiedBlobBytes': verified_bytes, 'worktreeBlobOIDsAndModesExact': True}


def original_cli(label, arguments):
    argv=[sys.executable,str(installer)]+arguments
    out_path,err_path=PHASE/(label+'.stdout'),PHASE/(label+'.stderr')
    started=time.monotonic()
    with out_path.open('xb',buffering=0) as out,err_path.open('xb',buffering=0) as err:
        # Exactly the original CLI in the existing guardian-owned group.
        child=subprocess.Popen(argv,cwd=SOURCE,env=env,stdin=subprocess.DEVNULL,stdout=out,stderr=err)
        try:assert os.getpgid(child.pid)==os.getpgrp()
        except ProcessLookupError:assert child.poll() is not None
        code=child.wait()
    row={'label':label,'argv':argv,'pid':child.pid,'inheritedPGID':os.getpgrp(),'returncode':code,
         'seconds':time.monotonic()-started,'stdoutPath':str(out_path),'stdoutBytes':out_path.stat().st_size,
         'stdoutSHA256':digest(out_path),'stderrPath':str(err_path),'stderrBytes':err_path.stat().st_size,'stderrSHA256':digest(err_path)}
    report['commands'].append(row);save_progress()
    assert code==0,'Original native_artifacts CLI failed: '+label
    return out_path.read_bytes()

try:
    os.umask(0o022)
    assert git('01-before-head',['rev-parse','HEAD']).decode().strip()==COMMIT
    assert git('02-before-tree',['rev-parse','HEAD^{tree}']).decode().strip()==TREE
    verify_index(git('03-before-index',['ls-files','--stage','-z']),rows)
    assert git('04-before-status',['status','--porcelain=v1','-z','--untracked-files=all'])==b''
    report['beforeIndependentGitFiles']=verify_independence()
    report['beforeTrackedSource']=verify_tracked_source(rows)
    for item in records:
        dest=SOURCE/item['installPath']
        if item['target']=='Libffi':
            assert dest.is_dir() and not dest.is_symlink()
        else:
            assert not os.path.lexists(dest),'Unexpected pre-existing native destination: '+item['target']
    assert accepted_source_exact()
    report['acceptedCurrentSourceVerifiedBeforeInstall']=True;save_progress()
    original_cli('05-install',['install','--catalog','docs/native-artifacts.json','--root','.',
                             '--cache',str(CACHE),'--without-host-support'])
    verified=json.loads(original_cli('06-verify-source',['verify-source','--catalog','docs/native-artifacts.json',
                                                       '--root','.','--without-host-support']))
    assert verified['sourceCommit']==COMMIT and verified['declaredPreparationInputs']==16
    assert verified['nodeHostSourceValidated'] is False and verified['selectedRecords']==expected_targets
    inventory=json.loads(original_cli('07-inventory',['inventory','--root','.']))
    assert inventory['sourceCommit']==COMMIT and inventory['inputSHA256']==catalog['inputSHA256']
    assert inventory['missingTargets']==[] and set(inventory['availableTargets'])==set(expected_targets)
    assert inventory['requiredTargets']=={x['target']:x['installPath'] for x in records}
    assert installed_receipt.is_file() and not installed_receipt.is_symlink()
    installed=json.loads(installed_receipt.read_text())
    assert installed['paths']=={x['installPath']:x['checksum'] for x in records}
    assert installed['releaseTag']==catalog['releaseTag']
    cache_rows=[]
    for item in records:
        p=CACHE/(item['checksum']+'-'+item['archive']);st=p.lstat()
        assert stat.S_ISREG(st.st_mode) and st.st_uid==501 and st.st_nlink==1
        assert st.st_size==item['bytes'] and digest(p)==item['checksum']
        cache_rows.append({'path':p.name,'bytes':st.st_size,'sha256':item['checksum'],'target':item['target']})
    assert {p.name for p in CACHE.iterdir()}=={x['path'] for x in cache_rows}
    verify_index(git('08-after-index',['ls-files','--stage','-z']),rows)
    report.update(verify_tracked_source(rows));verify_independence()
    git('09-tracked-diff',['diff','--quiet','--no-ext-diff','HEAD'])
    assert git('10-after-head',['rev-parse','HEAD']).decode().strip()==COMMIT
    status=git('11-after-status',['status','--porcelain=v1','-z','--untracked-files=all'])
    untracked=[]
    for entry in status.split(b'\0'):
        if not entry:continue
        assert entry[:3]==b'?? ', 'Tracked or unexpected status after original installation'
        name=entry[3:].decode();assert name=='.hanlin-sdk/native-artifacts-installed.json',name;untracked.append(name)
    assert digest(installer)==INSTALLER_SHA and digest(catalog_path)==CATALOG_SHA and digest(manifest_path)==MANIFEST_SHA
    assert accepted_source_exact()
    report.update({'status':'ORIGINAL_NATIVE_ARTIFACTS_VERIFIED','acceptedSourceProofUnchanged':True,
                   'gitIndexExact':True,'trackedSourceBytesModesUnchanged':True,
                   'selectedRecords':expected_targets,'declaredPreparationInputs':16,
                   'catalogSliceIdentitiesValidatedByOriginalVerifier':36,'hostSupportInstalled':False,
                   'originalVerifySource':verified,'originalInventory':inventory,'cacheArchives':cache_rows,
                   'installerReceiptSHA256':digest(installed_receipt),'installerReceipt':installed,
                   'allowedUntrackedInstallerReceipt':untracked})
except BaseException as exc:
    report['error']=type(exc).__name__+': '+str(exc)
finally:
    report['finishedAtUTC']=now();report['cacheExists']=os.path.lexists(CACHE)
    report['installerReceiptExists']=os.path.lexists(installed_receipt)
    save_progress()
    with receipt_path.open('x') as stream:json.dump(report,stream,indent=2);stream.write('\n')
    print(json.dumps({'status':report['status'],'receipt':str(receipt_path),'sha256':digest(receipt_path),'error':report.get('error')}),flush=True)
sys.exit(0 if report['status']=='ORIGINAL_NATIVE_ARTIFACTS_VERIFIED' else 1)
