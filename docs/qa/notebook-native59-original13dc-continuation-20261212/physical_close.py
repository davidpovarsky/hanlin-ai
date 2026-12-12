#!/usr/bin/env python3
"""New factual adapter of actual BFT FULL91368; historical closer source was not retained.
Uses the source-bound maintained9370 continuation's unchanged process/custody helpers.
No build, native test, source repair, deletion, successor or foreign-process signal.
"""
from pathlib import Path
import argparse, fcntl, hashlib, importlib.util, json, os, plistlib, re, signal, stat, sys, time, traceback

ROOT=Path('/Users/m1/builds/hanlin-reviewed-media13dc-5d1c1ec6')
CONTROL=ROOT/'control/run_union10_native_host.py'
CONTROLLER_SHA='adc3b84d83d217f245f14aa9e984635636061a73ec849537eb7e638b396ec6d8'
PROTOCOL_SHA='91368bebd071548b9378e1d41d09f9e8222146b9af79e42c51005da37f33c8b8'
SOURCE='13dcbbf42c4d30126716c17632b8866a6dc2ccee'

def digest(path):
    return hashlib.sha256(Path(path).read_bytes()).hexdigest()

def collect_children(ev, controller):
    """Reconcile every started child, including qualified EXIT-only records."""
    entries={p.name[len('PROCESS-'):-5]:p for p in ev.glob('PROCESS-*.json')}
    exits={p.name[len('OWNED-PHASE-EXIT-'):-5]:p for p in ev.glob('OWNED-PHASE-EXIT-*.json')}
    known,groups,receipts=set(),set(),{}
    for name in sorted(set(entries)|set(exits)):
        assert name in exits, 'A started original phase lacks its reaping receipt: '+name
        closed=json.loads(exits[name].read_text())
        assert closed['phase']==name
        pid=closed['pid']
        if pid is None:
            assert name not in entries and closed['identity'] is None
            assert closed['returncode'] is None and closed['childReaped'] is False
            assert closed['ownedGroupStillExists'] is None
            receipts[name]=dict(spawnRefused=True,exitSHA256=digest(exits[name]))
            continue
        assert type(pid) is int and pid>1
        identity=closed['identity']
        assert isinstance(identity,dict), 'Started child identity is unqualified'
        assert identity['pid']==identity['pgid']==pid and identity['ppid']==controller['pid']
        assert len(identity['birth'])==2 and identity['birth'][0]>0
        assert closed['childReaped'] is True and closed['ownedGroupClosed'] is True
        assert closed['ownedGroupStillExists'] is False and closed['leaderIdentityAfter'] is None
        assert 'closureError' not in closed
        if name in entries:
            process=json.loads(entries[name].read_text())
            assert process['identity']==identity and process['runnerPID']==controller['pid']
            assert process['phase']==name
        known.add(pid);groups.add(pid)
        receipts[name]=dict(identity=identity,exitSHA256=digest(exits[name]),
             processSHA256=digest(entries[name]) if name in entries else None,
             qualifiedExitOnly=name not in entries,cleanupActions=closed['cleanupActions'])
    return known,groups,receipts

def sample_absence(module,pids,groups):
    sample=dict(at=module.utc(),
        pids={str(p):module.process_identity(p) for p in sorted(pids)},
        groups={str(g):module.group_exists(g) for g in sorted(groups)})
    assert all(x is None for x in sample['pids'].values()),sample
    assert not any(sample['groups'].values()),sample
    return sample

def main():
    parser=argparse.ArgumentParser()
    parser.add_argument('phase',choices=['prepare','resolve','build'])
    parser.add_argument('--attempt',type=int,required=True)
    args=parser.parse_args()
    assert args.attempt>0 and os.getuid()==501 and sys.platform=='darwin'
    assert os.uname().nodename=='b9c3396a-d75c-4700-870e-9cb7387c97ae'
    assert ROOT.is_dir() and not ROOT.is_symlink()
    ev=ROOT/('original59-'+args.phase+'-%02d'%args.attempt)
    assert not (ev/'PHYSICAL-CLOSURE.json').exists()
    assert digest(CONTROL)==CONTROLLER_SHA==digest(ev/'CONTROLLER.py')
    spec=importlib.util.spec_from_file_location('original13dc_return_custody',CONTROL)
    module=importlib.util.module_from_spec(spec);spec.loader.exec_module(module)
    signal.signal(signal.SIGTERM,module.stop_requested)
    signal.signal(signal.SIGINT,module.stop_requested)
    result=json.loads((ev/'RESULT.json').read_text())
    assert result['sourceSHA']==SOURCE and result['controllerSHA256']==CONTROLLER_SHA
    assert result['actualClosureProtocolSHA256']==PROTOCOL_SHA and result['phase']==args.phase
    assert result['nativeTests']=='NOT_RUN'
    identity=json.loads((ev/'CONTROLLER-IDENTITY.json').read_text())
    assert identity['pid']==identity['pgid']==result['controllerPID']
    pids,groups,receipts=collect_children(ev,identity)
    assert {p['name'] for p in result['phases']}==set(receipts)
    pids.add(identity['pid']);groups.add(identity['pgid'])
    first_samples=[sample_absence(module,pids,groups)]
    time.sleep(1)
    first_samples.append(sample_absence(module,pids,groups))

    physical_ev=ev/'physical-return-01'
    physical_ev.mkdir(exist_ok=False)
    (physical_ev/'CONTROLLER.py').write_bytes(Path(__file__).read_bytes())
    module.EV=physical_ev
    module.PHASE='physical-return'
    module.WHOLE_DEADLINE=time.monotonic()+max(0,result['wholeDeadlineUnix']-time.time())
    started=time.monotonic()
    own_identity=module.process_identity(os.getpid())
    assert own_identity is not None
    module.save('CONTROLLER-IDENTITY.json',own_identity)
    commands,locks,lock_records=[],[],[]
    source_ok=False;gui_absent=False;locks_free=False;physical=False
    source_details={};failure=None
    def timeout(signum,frame):
        raise TimeoutError('Original phase physical-return work deadline exhausted')
    signal.signal(signal.SIGALRM,timeout)
    remaining_work=module.WHOLE_DEADLINE-time.monotonic()-20
    if remaining_work>0:
        signal.setitimer(signal.ITIMER_REAL,remaining_work)

    def read_command(name,command,allow=(0,)):
        remaining=module.WHOLE_DEADLINE-time.monotonic()-20
        assert remaining>0,'No original cleanup reserve remains'
        rc,closed=module.run_owned(command,ROOT,module.ENV,timeout=min(8,remaining),phase=name)
        commands.append(dict(phase=name,command=command,exitCode=rc,closure=closed))
        text=(physical_ev/(name+'.log')).read_text(errors='replace')
        assert rc in allow,(name,rc,text)
        return rc,text

    try:
        assert remaining_work>0,'The original allocation no longer has its close reserve'
        gui=json.loads((ev/'GUI-BINDING.json').read_text())
        assert gui['domain']=='gui/501'
        assert re.fullmatch(r'com\.notebook\.qa\.1e6\.original13dc-(prepare|resolve|build)-[a-z0-9-]+',gui['label'])
        assert gui['label'].startswith('com.notebook.qa.1e6.original13dc-'+args.phase+'-')
        gui_path=ROOT/'control/GUI'/(gui['label'].removeprefix('com.notebook.qa.1e6.')+'.plist')
        assert Path(gui['plist'])==gui_path and digest(gui_path)==gui['plistSHA256']
        actual_gui=plistlib.loads(gui_path.read_bytes())
        assert actual_gui['Label']==gui['label'] and actual_gui['ProgramArguments']==gui['programArguments']
        domain='gui/501/'+gui['label']
        rc,text=read_command('owned-gui-before',['/bin/launchctl','print',domain],(0,113))
        if rc==0:
            assert str(gui_path) in text
            assert not re.search(r'^\s*pid\s*=\s*[1-9]\d*\s*$',text,re.M), 'Own GUI job still has a live process'
            read_command('owned-gui-bootout',['/bin/launchctl','bootout',domain])
        else:
            assert 'Could not find service' in text and gui['label'] in text
        rc,text=read_command('owned-gui-after',['/bin/launchctl','print',domain],(113,))
        assert 'Could not find service' in text and gui['label'] in text
        gui_absent=True

        paths=[ROOT/'operation.lock',module.SDK_OWNER/'operation.lock']
        plan_path=ev/'MANAGED-PLAN.json'
        managed_started=any(name in receipts and not receipts[name].get('spawnRefused',False)
                            for name in ('resolve','build-settings','build-for-testing'))
        plan=None
        if plan_path.exists():
            plan=json.loads(plan_path.read_text())
            assert plan['workspace']==str(ROOT) and plan['profile']==module.PROFILE
            assert re.fullmatch(r'[a-f0-9]{24}\.workspace\.lock',plan['workspace_lock_key'])
            assert re.fullmatch(r'[a-f0-9]{24}',plan['job_key'])
            assert re.fullmatch(r'[a-f0-9]{24}',plan['package_key'])
            storage=Path('/Users/m1/.local/state/mac-storage/locks')
            paths += [storage/plan['workspace_lock_key'],storage/(plan['job_key']+'.lock'),
                      storage/(plan['package_key']+'.packages.lock')]
        for path in paths:
            if not path.exists():
                assert path not in paths[:2] and not managed_started
                lock_records.append(dict(path=str(path),exists=False,
                    neverEnteredManagedOperationInThisPhase=True))
                continue
            details=path.lstat()
            assert stat.S_ISREG(details.st_mode) and not path.is_symlink() and details.st_uid==501
            f=path.open('r+')
            fcntl.flock(f,fcntl.LOCK_EX|fcntl.LOCK_NB)
            locks.append(f)
            lock_records.append(dict(path=str(path),exists=True,normalExclusiveLockAcquired=True))
        locks_free=True
        lease=None
        if managed_started:
            assert plan is not None
            lease_path=Path('/Users/m1/.local/state/mac-storage/leases')/(plan['job_key']+'.json')
            lease=json.loads(lease_path.read_text())
            assert lease['state']=='finished' and lease['workspace']==str(ROOT) and lease['profile']==module.PROFILE
            source_details['managedLease']=dict(path=str(lease_path),sha256=digest(lease_path),state=lease['state'])

        installation=json.loads((ev/'INSTALLATION-BINDING.json').read_text())
        module.installation_binding(installation['bindingPath'],installation['bindingSHA256'])
        admission_path=ev/'RESOURCE-ADMISSION.json'
        if admission_path.exists():
            module.ADMISSION=json.loads(admission_path.read_text())['joined']
        snapshot=module.source_snapshot(generated=module.PROJECT.exists())
        # Require unchanged source metadata when the worker reached its postcheck.
        after=ev/'SOURCE-after.json'
        if after.exists():
            before=json.loads(after.read_text());before.pop('at',None)
            assert snapshot==before
        rc,head=read_command('physical-sdk-head',['/usr/bin/git','-C',str(module.SDK),'rev-parse','HEAD'])
        assert head.strip()==SOURCE
        rc,status=read_command('physical-sdk-status',['/usr/bin/git','-C',str(module.SDK),
            'status','--porcelain=v1','--untracked-files=all'])
        assert sorted(status.splitlines())==sorted([' M Package.swift',' M docs/agent-sdk/unified-package-manifest.json'])
        if result['state'] in ('PREPARED_ORIGINAL_HOST','RESOLVED','BUILT_FOR_TESTING'):
            assert snapshot['generatedHostPresent'] is True
            assert module.sha(ROOT/'native-original59/INPUTS.json')==result['generatedInputSHA256']
            assert module.pin_map(module.LOCK)==module.pin_map(module.INPUT/'APP20-Package.resolved')
            assert len(module.pin_map(module.LOCK))==20
        if result['state'] in ('RESOLVED','BUILT_FOR_TESTING'):
            assert plan is not None and module.sha(module.LOCK)==result['resolvedLockSHA256']
            assert module.sha(Path(plan['sources'])/'workspace-state.json')==result['workspaceStateSHA256']
            source_details['actual20LockSHA256']=result['resolvedLockSHA256']
        if result['state']=='BUILT_FOR_TESTING':
            product_manifest=ev/'SIGNED-PRODUCTS-BEFORE-RETURN.json'
            assert digest(product_manifest)==result['signedProductsMetadataSHA256']
            products=json.loads((ev/'PRODUCTS.json').read_text())
            actual=module.product_snapshot([products['app'],products['testBundle']])
            assert actual==json.loads(product_manifest.read_text())['records']
            descriptor=json.loads((ev/'DESCRIPTOR.json').read_text())
            assert digest(descriptor['path'])==digest(ev/'GENERATED.xctestrun')==result['descriptorSHA256']==descriptor['sha256']
            signatures=json.loads((ev/'SIGNATURES.json').read_text())
            assert signatures['productionSigningUnchanged'] is True and len(signatures['records'])==4
            assert all(r['exitCode']==0 for r in signatures['records'])
            owner=json.loads((ev/'SIMULATOR-OWNERSHIP.json').read_text())
            assert owner['udid']==result['simulator'] and owner['owner']=='agent-12ad56289a0a4cf98defcf62e1a38c4e'
            rc,devices=read_command('physical-own-shutdown-device',['/usr/bin/xcrun','simctl','list','devices','--json'])
            selected=[r for rows in json.loads(devices)['devices'].values() for r in rows if r['udid']==owner['udid']]
            assert len(selected)==1 and selected[0]['state']=='Shutdown'
            source_details.update(signedProductsMetadataSHA256=digest(product_manifest),
                descriptorSHA256=descriptor['sha256'],simulator=dict(udid=owner['udid'],state='Shutdown',bootedByBFT=False))
        source_details['sourceSnapshot']=snapshot
        source_ok=True
    except BaseException as error:
        failure=dict(error=repr(error),traceback=traceback.format_exc())
    finally:
        signal.setitimer(signal.ITIMER_REAL,0)
        for f in reversed(locks):
            f.close()
    try:
        own_pids,own_groups,own_receipts=collect_children(physical_ev,own_identity)
        all_pids=pids|own_pids;all_groups=groups|own_groups
        final_samples=[sample_absence(module,all_pids,all_groups)]
        time.sleep(1)
        final_samples.append(sample_absence(module,all_pids,all_groups))
        physical=gui_absent and locks_free
    except BaseException as error:
        own_receipts={}
        final_samples=[]
        failure=failure or dict(error=repr(error),traceback=traceback.format_exc())
        physical=False
    whole_satisfied=time.time()<=result['wholeDeadlineUnix']
    successful=result['state'] in ('PREPARED_ORIGINAL_HOST','RESOLVED','BUILT_FOR_TESTING')
    full=dict(at=module.utc(),state='PHYSICALLY_CLOSED' if physical else 'PHYSICAL_RETURN_UNQUALIFIED',
        sourceSHA=SOURCE,hostSourceCommit=module.HOST_SOURCE_SHA,originalResultState=result['state'],
        resultSHA256=digest(ev/'RESULT.json'),controllerSHA256=CONTROLLER_SHA,
        adapterSHA256=digest(Path(__file__)),actualOriginalProtocolSHA256=PROTOCOL_SHA,
        historicalCloserIdentity='SOURCE_NOT_RETAINED; this is an explicitly new factual adapter',
        knownPIDs=sorted(pids),knownGroups=sorted(groups),startedAndExitedUnion=receipts,
        firstSamples=first_samples,finalSamples=final_samples,guiJobAbsent=gui_absent,
        normalOwnLocksFree=locks_free,locks=lock_records,allOriginalRecordedChildrenClosed=physical,
        sourceAndProductsReverified=source_ok,
        nextPhaseEligible=physical and source_ok and successful and whole_satisfied,
        originalWholeSatisfied=whole_satisfied,wholeDeadlineUnix=result['wholeDeadlineUnix'],
        ownPhysicalCommands=commands,ownChildReceipts=own_receipts,failure=failure,
        signalsSentByVerifier=[a for r in own_receipts.values() for a in r.get('cleanupActions',[]) if 'signal' in a],
        sourceDetails=source_details,retainedProductsAndSource=True,nativeTests='NOT_RUN',
        controllerAllocationReturned=physical,verifierProviderTerminalStillRequired=True,
        automaticSuccessor=False,elapsedCloserSeconds=time.monotonic()-started)
    module.EV=ev
    module.save('PHYSICAL-CLOSURE.json',full)
    print(json.dumps(full,default=str),flush=True)
    return 0 if physical and source_ok and whole_satisfied else 1

if __name__=='__main__':
    raise SystemExit(main())
