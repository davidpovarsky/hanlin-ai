import pathlib,subprocess,json,hashlib,os,datetime,time,shutil,signal,traceback,sys,plistlib,stat,re,fcntl
ROOT=pathlib.Path('/Users/m1/builds/hanlin-reviewed-mediab318-5d1c1ec6')
SDK_ROOT=pathlib.Path('/Users/m1/builds/notebook-hanlin-appb318-5d1c1ec6')
EV=pathlib.Path(__file__).parent
assert EV.name=='original59-native-mac2-06','Use the new isolated original b318 native59 evidence directory'
SRC=ROOT/'source'
assert len(sys.argv)==2
BUILD=ROOT/sys.argv[1]
assert BUILD.parent==ROOT and BUILD.name=='original59-build-01'
assert not os.environ.get('SWIFTPM_MIRROR_CONFIG'),'Original union10 uses no mirror override'
ENV=dict(os.environ,DEVELOPER_DIR='/Applications/Xcode.app/Contents/Developer')
TARGET='HanlinReviewedMediaPolicyNativeTests'
SOURCE='b3184a0beeb9af105ab4f574cb175165d9bf9e92'
LOCK=ROOT/'native-original59/HanlinReviewedMediaPolicyNativeHost.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved'
manifest=json.loads((ROOT/'inputs/B318-NATIVE59-SOURCE.json').read_text())
phases=[];owned=None;source_locks=[]
def utc():return datetime.datetime.now(datetime.timezone.utc).isoformat()
def sha(p):return hashlib.sha256(pathlib.Path(p).read_bytes()).hexdigest()
def write(name,value):(EV/name).write_text(json.dumps(value,indent=2,default=str)+'\n')
def verify():
    return [f['path'] for f in manifest['files'] if not (SRC/f['path']).is_file() or sha(SRC/f['path'])!=f['sha256'] or ('100755' if (SRC/f['path']).stat().st_mode&0o111 else '100644')!=f['mode'] or stat.S_IMODE((SRC/f['path']).stat().st_mode)!=f['permissionMode']]

# Resource orchestration only: a NEW sampled 3.5 GiB owned physical-footprint
# contract. The previous 2 GiB trial reached zero native cases; another real
# iOS boot used 2.362 GiB. This is an explicit larger capacity reservation,
# not a product assertion, historical native59 peak, unique host RAM or quota.
# All original native cases, timeouts, ownership and cleanup gates remain.
RESOURCE_HELPER_SHA='38c5210a008a3aedced8db51bf0c41a80180c948defe3be39e2297eca05ef41b'
RESOURCE_WARM_WORKER_SHA='09ef9608be3bac6a4be731896d089d424d6d6eee2802a6fd7c5d6a43edb3c475'
resource_observer=None
resource_log=None
resource_abort=None
resource_cleanup=False
def resource_note(reason,detail=None):
    global resource_abort
    if resource_abort is None:
        resource_abort={'state':'RESOURCE_ABORT','at':utc(),'reason':reason,'detail':detail,'originalRunnerOwnsCleanup':True,'nativeAcceptanceClaim':False}
        write('RESOURCE-ABORT-RECEIPT.json',resource_abort)
    return resource_abort
def resource_problem():
    if resource_observer is None:return None
    directory=EV/'resource-observer'
    try:
        if (directory/'RESOURCE-ABORT.json').exists():
            return {'reason':'observer requested abort','detail':json.loads((directory/'RESOURCE-ABORT.json').read_text())}
        if resource_observer.poll() is not None:
            return {'reason':'observer exited unexpectedly','detail':resource_observer.returncode}
        live=json.loads((directory/'LIVE.json').read_text())
        age=time.time()-datetime.datetime.fromisoformat(live['at'].replace('Z','+00:00')).timestamp()
        if age < -2 or age > 8:return {'reason':'observer LIVE is stale or future-dated','detail':age}
        if live['policy']['violations']:return {'reason':'observer LIVE contains violations','detail':live['policy']['violations']}
        if live['policy'].get('memoryMetric')!='physical-footprint':return {'reason':'wrong resource metric for NEW footprint contract','detail':live['policy'].get('memoryMetric')}
        if live['policy'].get('ownPhysicalFootprintCeilingBytes')!=int(3.5*1024**3) or live['policy'].get('ownRSSCeilingBytes') is not None:return {'reason':'wrong ceiling for NEW footprint contract','detail':live['policy']}
        footprint=live['owned'].get('ownedPhysicalFootprintBytes')
        raw_rss=live['owned'].get('ownedRSSBytes')
        if type(footprint) is not int or footprint<0:return {'reason':'owned physical-footprint coverage unavailable','detail':footprint}
        if type(raw_rss) is not int or raw_rss<0:return {'reason':'separate raw RSS counter unavailable','detail':raw_rss}
        if footprint>int(3.5*1024**3):return {'reason':'owned physical footprint exceeds 3.5 GiB','detail':footprint}
        if live['machine']['pressure']>=4:return {'reason':'host memory pressure is critical','detail':live['machine']['pressure']}
        if live['machine']['availableBytes']<2.5*1024**3:return {'reason':'OS available-memory margin below 2.5 GiB','detail':live['machine']['availableBytes']}
    except BaseException as error:
        return {'reason':'observer coverage or sample unavailable','detail':repr(error)}
    return None
def require_resource():
    if resource_cleanup:return
    problem=resource_problem()
    if problem:resource_note(problem['reason'],problem.get('detail'))
    if resource_abort is not None:raise RuntimeError('RESOURCE_ABORT: '+resource_abort['reason'])
def terminate_owned_phase(process):
    # The Popen child was created with start_new_session=True by this runner.
    if process.poll() is not None:return
    try:os.killpg(process.pid,signal.SIGTERM)
    except ProcessLookupError:pass
    try:process.wait(timeout=20)
    except subprocess.TimeoutExpired:
        try:os.killpg(process.pid,signal.SIGKILL)
        except ProcessLookupError:pass
        process.wait(timeout=20)
def start_resource_observer():
    global resource_observer,resource_log
    helper=EV/'owned_rss_observer.py'
    assert sha(helper)==RESOURCE_HELPER_SHA,'Resource helper changed'
    assert sha(EV/'warm_snapshot_worker.py')==RESOURCE_WARM_WORKER_SHA,'Warm snapshot worker changed'
    assert not (EV/'resource-observer').exists()
    command=[sys.executable,str(helper),'--owner-pid',str(os.getpid()),'--phase-dir',str(EV),'--device-uuid',owned['uuid'],'--footprint-cap-gib','3.5','--peer-remaining-gib','0.5','--os-margin-gib','2.5','--max-pressure','3','--interval','1','--max-seconds','1800','--snapshot-transport','warm-serial']
    resource_log=(EV/'resource-observer.log').open('wb')
    resource_observer=subprocess.Popen(command,cwd=SRC,env=ENV,stdout=resource_log,stderr=subprocess.STDOUT,start_new_session=True)
    write('RESOURCE-OBSERVER-DISPATCH.json',{'at':utc(),'pid':resource_observer.pid,'processGroup':resource_observer.pid,'runnerPID':os.getpid(),'helperSHA256':RESOURCE_HELPER_SHA,'warmWorkerSHA256':RESOURCE_WARM_WORKER_SHA,'snapshotTransport':'warm-serial','command':command,'resourceContract':'NEW_OWNED_PHYSICAL_FOOTPRINT_3POINT5_GIB_V2','sampledPhysicalFootprintCeilingBytes':int(3.5*1024**3),'rawRSSRetainedAsSeparateCounter':True,'peerForecastStatus':'Mac2 isolated06 reuses actual original Mac1 BFT65728/full91368 and exact Mac2 intakeb687/descriptor relocationa0f10; original294e retained. W32 actual full12fe returns its scope at16:20:50, as authenticated by current Hanlin coordinator; final direct receipt/current-peer/process/lock/capacity checks are required before entry. Mac1 Gauge remains separately active; Mac1-06 stays unentered and is not a concurrent allocation. No new SDK, resolver, BFT or large product transfer. FRESH CURRENT peer join required for isolated06 after actual current PRO02 S07, Gauge and all root/UI/Inspector handoffs. Original05 RESULTb551867d/observer954f9453/full08f8 and published raw1a040642 are preserved:11complete owned samples,0nativecases, final request19 deadline; no exclusive API or last-PID causal claim. Operational source1c9586d0 preserves full original census/API/OwnedScope/3s request/8s freshness/four attempts; only optional warm diagnostic wire is sampled50ms with forcederror attempts, whole-request64read cap, socket-first frame validation and bounded receive facts. Actual focused Linux qualificationbc1bb540 is2distinct methods/3invocations, not Darwin/native59 acceptance. Owned3.5GiB physical cap, ordinary remaining peer0.5GiB RAM, OS RAM2.5GiB and total6.5GiB unchanged; any actually active additional peer requires explicit truthful join or refusal. Disk3GiB NEW/0.875GiB peer/2GiB OS, outer8GiB and postboot6GiB unchanged. Original BFT65728/294e/source761/app267/36methods59args unchanged. Fresh owned device06 route only, no adoption of old or transferred devices. No graph-edge replacement, unproved owned-terminal metrics or automatic retry.','peerRemainingBytes':int(0.5*1024**3),'osMarginBytes':int(2.5*1024**3),'maximumLiveAgeSeconds':8,'historicalPeakClaim':False,'osEnforcedHardLimit':False})
    deadline=time.monotonic()+10
    while time.monotonic()<deadline:
        directory=EV/'resource-observer'
        if (directory/'LIVE.json').exists() or (directory/'RESOURCE-ABORT.json').exists() or resource_observer.poll() is not None:
            require_resource()
            write('RESOURCE-FIRST-LIVE.json',json.loads((directory/'LIVE.json').read_text()))
            return
        time.sleep(0.1)
    resource_note('observer did not produce a first fresh, clean LIVE within 10 seconds')
    require_resource()
def finish_resource_observer():
    if resource_observer is None:return
    problem=resource_problem()
    if problem:resource_note(problem['reason'],problem.get('detail'))
    temporary=EV/'RESOURCE-STOP.tmp'
    temporary.write_text(json.dumps({'ownerPID':os.getpid(),'at':utc()})+'\n')
    os.replace(temporary,EV/'RESOURCE-STOP.json')
    try:resource_observer.wait(timeout=10)
    except subprocess.TimeoutExpired:
        resource_note('observer failed to stop after original owned-device cleanup')
        terminate_owned_phase(resource_observer)
    if resource_log is not None:resource_log.close()
    try:
        report=json.loads((EV/'resource-observer/RESULT.json').read_text())
        if resource_observer.returncode!=0 or report['state']!='OBSERVATION_STOPPED_BY_ORIGINAL_RUNNER':
            resource_note('observer terminal state requires resource abort',report)
    except BaseException as error:
        resource_note('observer terminal receipt unavailable',repr(error))
        report=None
    write('RESOURCE-OBSERVER-CLOSURE.json',{'at':utc(),'pid':resource_observer.pid,'exitCode':resource_observer.returncode,'report':report,'resourceAbort':resource_abort})
def wait_owned_phase(process,start,timeout,samples):
    timed_out=False;stop_reason=None
    while process.poll() is None:
        left=timeout-(time.time()-start)
        available=shutil.disk_usage('/System/Volumes/Data').free
        samples.append({'at':utc(),'freeBytes':available})
        problem=None if resource_cleanup else resource_problem()
        if problem:resource_note(problem['reason'],problem.get('detail'))
        if left<=0 or available<2*1024**3 or (resource_abort is not None and not resource_cleanup):
            timed_out=left<=0
            stop_reason='timeout' if timed_out else ('RESOURCE_ABORT' if resource_abort is not None and not resource_cleanup else 'actual disk pressure')
            terminate_owned_phase(process)
            break
        try:process.wait(timeout=min(1,left))
        except subprocess.TimeoutExpired:pass
    if not resource_cleanup:
        problem=resource_problem()
        if problem:resource_note(problem['reason'],problem.get('detail'))
    return timed_out,stop_reason

def phase(name,command,timeout=120,check=True):
    require_resource()
    start=time.time();record={'name':name,'command':list(map(str,command)),'startedAt':utc(),'timeoutSeconds':timeout}
    write('RUN-'+name+'.json',record)
    with (EV/(name+'.log')).open('wb') as log:
        p=subprocess.Popen(list(map(str,command)),cwd=SRC,env=ENV,stdout=log,stderr=subprocess.STDOUT,start_new_session=True)
        write('PROCESS-'+name+'.json',{'pid':p.pid,'processGroup':p.pid,'runnerPID':os.getpid(),'startedAt':utc()})
        samples=[]
        timed_out,stop_reason=wait_owned_phase(p,start,timeout,samples)
        rc=p.returncode
        record['terminationReason']=stop_reason
        write('MONITOR-'+name+'.json',{'samples':samples,'terminationReason':stop_reason})
    record.update(exitCode=rc,timedOut=timed_out,finishedAt=utc(),elapsedSeconds=round(time.time()-start,3),logBytes=(EV/(name+'.log')).stat().st_size,logSHA256=sha(EV/(name+'.log')))
    phases.append(record);write('RESULT-'+name+'.json',record)
    print(json.dumps({'phase':name,'exit':rc,'seconds':record['elapsedSeconds'],'timedOut':timed_out}),flush=True)
    if check:
        require_resource()
        if rc!=0 or timed_out:raise RuntimeError(name+' failed: '+str(rc))
    return record
def capture_owned_container(command,timeout):
    # Preserve the original container query and 30-second timeout, now in an
    # isolated, observed child group instead of an uninterruptible run() wait.
    require_resource()
    name='get-original-app-container'
    start=time.time()
    record={'name':name,'command':command,'startedAt':utc(),'timeoutSeconds':timeout}
    write('RUN-'+name+'.json',record)
    out_path=EV/(name+'.stdout');err_path=EV/(name+'.stderr')
    with out_path.open('wb') as out,err_path.open('wb') as err:
        process=subprocess.Popen(command,env=ENV,stdout=out,stderr=err,start_new_session=True)
        write('PROCESS-'+name+'.json',{'pid':process.pid,'processGroup':process.pid,'runnerPID':os.getpid(),'startedAt':utc()})
        samples=[]
        timed_out,stop_reason=wait_owned_phase(process,start,timeout,samples)
    record.update(exitCode=process.returncode,timedOut=timed_out,finishedAt=utc(),terminationReason=stop_reason)
    write('RESULT-'+name+'.json',record)
    write('MONITOR-'+name+'.json',{'samples':samples,'terminationReason':stop_reason})
    require_resource()
    if timed_out:raise subprocess.TimeoutExpired(command,timeout)
    return subprocess.CompletedProcess(command,process.returncode,out_path.read_text(),err_path.read_text())
result={'sourceSHA':SOURCE,'state':'PREPARING','nativeStatus':'NOT_RUN','startedAt':utc(),'expectedMethodCount':36,'expectedInvocationCount':59}
try:
    assert not (EV/'RUN.json').exists()
    for lock_path,lock_mode in [(ROOT/'operation.lock',fcntl.LOCK_EX),(SDK_ROOT/'operation.lock',fcntl.LOCK_SH)]:
        assert lock_path.is_file() and not lock_path.is_symlink(),lock_path
        handle=lock_path.open('r+')
        fcntl.flock(handle,lock_mode|fcntl.LOCK_NB)
        source_locks.append(handle)
    assert sha(ROOT/'inputs/B318-NATIVE59-SOURCE.json')=='8ef220bc4ce8d0659a8eb2f3c44f44fb95728175b4a5df3e4ff42c096ab94865'
    assert manifest['allowedSourceRoots']==[str(ROOT),str(SDK_ROOT)] and len(manifest['files'])==761
    assert all(pathlib.Path(f['path']).is_absolute() and any(pathlib.Path(f['path']).resolve().is_relative_to(root) for root in (ROOT,SDK_ROOT)) for f in manifest['files'])
    assert manifest['sourceSHA']==SOURCE and not verify(),verify()
    assert sha(LOCK)=='1aa0548b051f41eb79b1b3bb5892c98f30b99fef176756fd695de21dd8eb4108'
    assert sha(BUILD/'RESULT.json')=='65728d77057e25a401727ad93ab38cbce40cd5b720a68abdd892178e2db454d6'
    assert sha(BUILD/'PHYSICAL-CLOSURE.json')=='91368bebd071548b9378e1d41d09f9e8222146b9af79e42c51005da37f33c8b8'
    assert sha(BUILD/'SOURCE-after.json')=='ad6e573eefd7d4352706cf91408ab6cf6974576479371444a5aef0f6ac711e67'
    build=json.loads((BUILD/'RESULT.json').read_text())
    build_source=json.loads((BUILD/'SOURCE-after.json').read_text())
    assert build['state']=='BUILT_FOR_TESTING' and build['signatures']=='PASS' and build_source['currentSourceExact'] is True
    assert build_source['sourceRevision']==SOURCE and build_source['hostFiles']==17 and build_source['sdkFiles']==736
    assert build['sourceSHA']==SOURCE and build['declaredMethods']==36 and build['expectedNativeInvocations']==59
    assert sha(BUILD/'DESCRIPTOR.json')=='3bf50159214310994d56c8947d1232721f63d702a170c835a4a987f0cc3b40ad'
    descriptor=pathlib.Path(json.loads((BUILD/'DESCRIPTOR.json').read_text())['path'])
    assert sha(descriptor)==build['descriptorSHA256']
    for product in build['products']:assert sha(product['path'])==product['sha256'],product['path']
    original_descriptor=descriptor
    assert descriptor == pathlib.Path('/Users/m1/caches/managed/derived/35bc46f414164281a2585ee3/Build/Products/HanlinReviewedMediaPolicyNativeHost_iphonesimulator27.0-arm64.xctestrun')
    assert sha(original_descriptor)=='294eec253be1b2b15d1e1e03067a88b94e024f2e25e4300821e7361d51d162fb'
    original_plist=plistlib.loads(original_descriptor.read_bytes())
    original_checker='/var/run/com.apple.security.cryptexd/mnt/com.apple.iPhoneOS.SimulatorRuntime-v24.1.434.0.dmYYVr/Library/Developer/CoreSimulator/Profiles/Runtimes/iOS 27.0.simruntime/Contents/Resources/RuntimeRoot/usr/lib/libMainThreadChecker.dylib'
    execution_checker='/private/var/run/com.apple.security.cryptexd/mnt/com.apple.iPhoneOS.SimulatorRuntime-v24.1.434.0.2aItPV/Library/Developer/CoreSimulator/Profiles/Runtimes/iOS 27.0.simruntime/Contents/Resources/RuntimeRoot/usr/lib/libMainThreadChecker.dylib'
    assert sha(execution_checker)=='1ab99e516a208f4ce91fcde55af17ee83a4aedfc9687ec1eeade456943ea32e8'
    assert original_plist[TARGET]['TestingEnvironmentVariables']['DYLD_INSERT_LIBRARIES'].count(original_checker)==1
    descriptor=original_descriptor.with_name('HanlinReviewedMediaPolicyNativeHost_Mac2_runtime24A434.xctestrun')
    assert sha(descriptor)=='a0f10bcae1bc02c0c30f54b0401bfac339be5d840b281e04acebf0e03260554a'
    assert original_descriptor.read_bytes().count(original_checker.encode())==1
    assert descriptor.read_bytes()==original_descriptor.read_bytes().replace(original_checker.encode(),execution_checker.encode())
    expected_plist=plistlib.loads(original_descriptor.read_bytes())
    expected_plist[TARGET]['TestingEnvironmentVariables']['DYLD_INSERT_LIBRARIES']=expected_plist[TARGET]['TestingEnvironmentVariables']['DYLD_INSERT_LIBRARIES'].replace(original_checker,execution_checker)
    assert plistlib.loads(descriptor.read_bytes())==expected_plist
    assert sha('/Users/m1/builds/hanlin-reviewed-mediab318-transfer-5d1c1ec6/INTAKE.json')=='b687316f63e9904b52a04b9b730709ccaa0ed0f1f2cfcd8bf977a0053bde8b91'
    phase('signature-apple-checker',['/usr/bin/codesign','--verify','--strict','--verbose=3',execution_checker],30)
    assert subprocess.check_output(['/usr/bin/xcodebuild','-version'],env=ENV,text=True,timeout=10).strip()=='Xcode 27.0\nBuild version 27A266a'
    result.update(buildOriginHost='Mac1',executionHost='Mac2',originalBuildDescriptorSHA256=sha(original_descriptor),executionDescriptorSHA256=sha(descriptor),descriptorRelocation='Exactly one Apple MainThreadChecker mount path, original retained and reverse-byte/parsed equality proven; identical Apple dylib SHA/signature',artifactIntakeSHA256='b687316f63e9904b52a04b9b730709ccaa0ed0f1f2cfcd8bf977a0053bde8b91')
    manager=subprocess.check_output(['/bin/launchctl','managername'],text=True,timeout=10).strip()
    manageruid=subprocess.check_output(['/bin/launchctl','manageruid'],text=True,timeout=10).strip()
    assert os.getuid()==501 and manager=='Aqua' and manageruid=='501'
    developer=subprocess.check_output(['/usr/sbin/DevToolsSecurity','-status'],text=True,timeout=10)
    assert 'currently enabled' in developer
    free=shutil.disk_usage('/System/Volumes/Data').free
    memory_report=subprocess.check_output(['/usr/bin/memory_pressure'],text=True,timeout=15)
    match=re.search(r'System-wide memory free percentage:\s*(\d+)%',memory_report)
    assert match,memory_report
    physical=int(subprocess.check_output(['/usr/sbin/sysctl','-n','hw.memsize'],text=True,timeout=10))
    pressure=int(subprocess.check_output(['/usr/sbin/sysctl','-n','kern.memorystatus_vm_pressure_level'],text=True,timeout=10))
    available_memory=physical*int(match.group(1))/100
    assert pressure!=4 and available_memory>=6.5*1024**3,{'pressure':pressure,'available':available_memory,'ownPhysicalFootprint3point5GiB':int(3.5*1024**3),'joinedOrdinaryPeer0point5GiB':int(0.5*1024**3),'OS2point5GiB':int(2.5*1024**3)}
    assert free>5.875*1024**3,{'free':free,'ownNEW3GiB':3*1024**3,'joinedPeerMetadataNEW0point875GiB':int(0.875*1024**3),'OS2GiB':2*1024**3}
    assert sha(ROOT/'inputs/MAC1-B318-PRODUCTS-FULL-BEFORE.json')=='e4e353674224574b40c3474e0e808c5c00fc73f3aee0e7153d06cef3cb832a97'
    copied=json.loads((ROOT/'inputs/MAC1-B318-PRODUCTS-FULL-BEFORE.json').read_text())
    assert len(copied['records'])==267
    intake_changes=[]
    for item in copied['records']:
        path=pathlib.Path(item['path'])
        if item['kind']=='file':
            if not path.is_file() or sha(path)!=item['sha256'] or stat.S_IMODE(path.stat().st_mode)!=item['mode']:intake_changes.append(item['path'])
        elif not path.is_symlink() or os.readlink(path)!=item['target']:intake_changes.append(item['path'])
    assert not intake_changes,intake_changes
    for path in [json.loads((BUILD/'PRODUCTS.json').read_text())['app'],json.loads((BUILD/'PRODUCTS.json').read_text())['testBundle']]:
        phase('signature-'+('host' if path.endswith('.app') else 'tests'),['/usr/bin/codesign','--verify','--deep','--strict','--verbose=3',path],30)
    current=json.loads(subprocess.check_output(['/usr/bin/xcrun','simctl','list','-j'],env=ENV,text=True,timeout=30))
    runtime='com.apple.CoreSimulator.SimRuntime.iOS-27-0'
    runtime_rows=[x for x in current['runtimes'] if x['identifier']==runtime]
    assert len(runtime_rows)==1 and runtime_rows[0]['buildversion']=='24A434' and runtime_rows[0]['isAvailable'],runtime_rows
    device_types=[x for x in current['devicetypes'] if x['name']=='iPhone 18 Pro']
    assert len(device_types)==1,device_types
    name='Notebook-Hanlin-Media59-b318-5d1c1ec6-Mac2-06'
    assert not [x for group in current['devices'].values() for x in group if x['name']==name],'Owned simulator name already exists; reconcile custody before retry'
    write('PREFLIGHT.json',{'utc':utc(),'uid':os.getuid(),'manager':manager,'manageruid':manageruid,'freeBytes':free,'incrementalBudgetBytes':3*1024**3,'peerRemainingBudgetBytes':int(0.875*1024**3),'osMarginBytes':2*1024**3,'memoryAvailableEstimateBytes':available_memory,'memoryPressureLevel':pressure,'ownRAMForecastBytes':int(3.5*1024**3),'ownRAMControl':'NEW sampled3.5GiB sum of owned process physical-footprint counters; expanded reservation replaces unqualified2GiB operational trial, not a product assertion, unique host RAM, measured native59 peak or OS quota','resourceContract':'NEW_OWNED_PHYSICAL_FOOTPRINT_3POINT5_GIB_V2','rawRSSRetainedAsSeparateCounter':True,'peerRAMForecastStatus':'Mac2 isolated06 reuses actual original Mac1 BFT65728/full91368 and exact Mac2 intakeb687/descriptor relocationa0f10; original294e retained. W32 actual full12fe returns its scope at16:20:50, as authenticated by current Hanlin coordinator; final direct receipt/current-peer/process/lock/capacity checks are required before entry. Mac1 Gauge remains separately active; Mac1-06 stays unentered and is not a concurrent allocation. No new SDK, resolver, BFT or large product transfer. FRESH CURRENT peer join required for isolated06 after actual current PRO02 S07, Gauge and all root/UI/Inspector handoffs. Original05 RESULTb551867d/observer954f9453/full08f8 and published raw1a040642 are preserved:11complete owned samples,0nativecases, final request19 deadline; no exclusive API or last-PID causal claim. Operational source1c9586d0 preserves full original census/API/OwnedScope/3s request/8s freshness/four attempts; only optional warm diagnostic wire is sampled50ms with forcederror attempts, whole-request64read cap, socket-first frame validation and bounded receive facts. Actual focused Linux qualificationbc1bb540 is2distinct methods/3invocations, not Darwin/native59 acceptance. Owned3.5GiB physical cap, ordinary remaining peer0.5GiB RAM, OS RAM2.5GiB and total6.5GiB unchanged; any actually active additional peer requires explicit truthful join or refusal. Disk3GiB NEW/0.875GiB peer/2GiB OS, outer8GiB and postboot6GiB unchanged. Original BFT65728/294e/source761/app267/36methods59args unchanged. Fresh owned device06 route only, no adoption of old or transferred devices. No graph-edge replacement, unproved owned-terminal metrics or automatic retry.','resourceHelperSHA256':RESOURCE_HELPER_SHA,'warmWorkerSHA256':RESOURCE_WARM_WORKER_SHA,'snapshotTransport':'warm-serial','peerRAMForecastBytes':int(0.5*1024**3),'OSRAMMarginBytes':int(2.5*1024**3),'sourceFiles':len(manifest['files']),'sourceUnchanged':True,'copiedOriginalAppRecordsVerified':267,'buildReceiptSHA256':sha(BUILD/'RESULT.json'),'originalDescriptorSHA256':sha(original_descriptor),'executionDescriptorSHA256':sha(descriptor),'runtime':runtime_rows[0],'developerStatus':developer,'environment':{'DEVELOPER_DIR':ENV['DEVELOPER_DIR'],'SWIFTPM_MIRROR_CONFIG':ENV.get('SWIFTPM_MIRROR_CONFIG')}})
    phase('create-simulator',['/usr/bin/xcrun','simctl','create',name,device_types[0]['identifier'],runtime],60)
    device=(EV/'create-simulator.log').read_text().strip()
    assert re.fullmatch(r'[A-F0-9]{8}(?:-[A-F0-9]{4}){3}-[A-F0-9]{12}',device),device
    owned={'uuid':device,'name':name,'runtime':runtime,'runtimeBuild':'24A434','deviceType':device_types[0]['identifier'],'createdByThisRun':True,'ownerAgent':'agent-be124d18093f4c47ba0bcb1781de807a','conversation':'conv-5d1c1ec613fe40c59493eafc1452cfdb','creationReceiptSHA256':sha(EV/'RESULT-create-simulator.json'),'sourceSHA':SOURCE}
    write('OWNED-SIMULATOR.json',owned)
    products=json.loads((BUILD/'PRODUCTS.json').read_text())
    import stat
    product_records=[]
    for q in sorted(pathlib.Path(products['app']).rglob('*')):
        if q.is_symlink():product_records.append({'path':str(q),'kind':'symlink','target':os.readlink(q),'mode':stat.S_IMODE(q.lstat().st_mode)})
        elif q.is_file():product_records.append({'path':str(q),'kind':'file','bytes':q.stat().st_size,'sha256':sha(q),'mode':stat.S_IMODE(q.stat().st_mode)})
    write('PRODUCTS-FULL-BEFORE.json',{'root':products['app'],'records':product_records})
    write('RUN.json',{**result,'state':'RUNNING','runnerPID':os.getpid(),'ownedSimulator':owned})
    start_resource_observer()
    phase('boot-simulator',['/usr/bin/xcrun','simctl','boot',device],60)
    phase('bootstatus',['/usr/bin/xcrun','simctl','bootstatus',device,'-b'],180)
    command=['/Users/m1/.local/bin/mac-storage','build','--workspace',str(ROOT),'--project','HanlinPresentationSDK','--profile','notebook-reviewedb318-union10-27.0-5d1c1ec6','--dependency-file',str(LOCK),'--need-gib','3','--margin-gib','3','--','test-without-building','-xctestrun',str(descriptor),'-destination','platform=iOS Simulator,id='+device,'-resultBundlePath',str(EV/'Tests.xcresult'),'-parallel-testing-enabled','NO','-test-timeouts-enabled','YES','-maximum-test-execution-time-allowance','300','-only-testing:'+TARGET]
    actual=phase('test-without-building',command,900,False)
    lines=(EV/'test-without-building.log').read_text(errors='replace').splitlines()
    case_starts=[line for line in lines if ('◇ Test ' in line and 'started' in line) or ('Test Case ' in line and 'started' in line)]
    result['nativeStatus']='EXECUTED_REQUIRES_RECONCILIATION' if case_starts else 'NOT_RUN'
    result['observedTestCaseStartCount']=len(case_starts)
    write('EXECUTION-TERMINAL.json',{'phase':actual,'testCaseStarts':case_starts,'nativeStatus':result['nativeStatus']})
    result.update(testProcessExitCode=actual['exitCode'],testTimedOut=actual['timedOut'],state='EXECUTED_REQUIRES_EXACT_RECONCILIATION' if actual['exitCode']==0 and not actual['timedOut'] else 'FAIL_NATIVE_EXECUTION')
    if not case_starts: result['state']='NOT_RUN_LAUNCH_FAILED'
    require_resource()
    if (EV/'Tests.xcresult/Info.plist').exists():
        for name in ['tests','summary']:
            phase('test-results-'+name,['/usr/bin/xcrun','xcresulttool','get','test-results',name,'--path',str(EV/'Tests.xcresult'),'--format','json'],60,False)
    capture={'scope':'Actual original test-authored mounted UIWindow screenshots; never a generated image','files':[]}
    container=capture_owned_container(['/usr/bin/xcrun','simctl','get_app_container',device,'com.itorah.hanlin.reviewed-media-policy-native','data'],timeout=30)
    capture.update(containerCommandExit=container.returncode,containerError=container.stderr)
    if container.returncode==0:
        originalImages=pathlib.Path(container.stdout.strip())/'tmp/HanlinMediaPolicyEvidence'
        targetImages=EV/'mounted-original-ui'
        targetImages.mkdir(exist_ok=True)
        for name in ['original-editor-input.png','original-view-input.png','original-react-bundled-image.png']:
            image=originalImages/name
            if image.is_file():
                dest=targetImages/name;shutil.copy2(image,dest)
                capture['files'].append({'source':str(image),'path':str(dest),'bytes':dest.stat().st_size,'sha256':sha(dest)})
    write('MOUNTED-UI-CAPTURES.json',capture)
    assert sha(original_descriptor)==build['descriptorSHA256']
    assert sha(descriptor)=='a0f10bcae1bc02c0c30f54b0401bfac339be5d840b281e04acebf0e03260554a'
    changed_products=[]
    for item in product_records:
        q=pathlib.Path(item['path'])
        if item['kind']=='file':
            if not q.is_file() or sha(q)!=item['sha256'] or stat.S_IMODE(q.stat().st_mode)!=item['mode']:changed_products.append(item['path'])
        elif not q.is_symlink() or os.readlink(q)!=item['target']:changed_products.append(item['path'])
    after_paths={str(q) for q in pathlib.Path(products['app']).rglob('*') if q.is_file() or q.is_symlink()}
    before_paths={item['path'] for item in product_records}
    changed_products.extend(sorted(after_paths.symmetric_difference(before_paths)))
    write('PRODUCTS-FULL-AFTER.json',{'unchanged':not changed_products,'changed':changed_products,'beforeSHA256':sha(EV/'PRODUCTS-FULL-BEFORE.json')})
    assert not changed_products,changed_products
except BaseException as error:
    if resource_abort is not None:result['nativeExecutionStateBeforeResourceAbort']=result.get('state')
    result.update(state='RESOURCE_ABORT' if resource_abort is not None else 'FAIL_NATIVE_OR_ADMISSION',error=repr(error),traceback=traceback.format_exc())
finally:
    terminal_state=result.get('state')
    resource_cleanup=True  # Resource failure must never block original owned cleanup.
    custody_errors=[]
    shutdown_record=None
    if owned is not None:
        try:
            if (EV/'RUN-boot-simulator.json').exists():
                shutdown_record=phase('shutdown-owned-simulator',['/usr/bin/xcrun','simctl','shutdown',owned['uuid']],60,False)
                if shutdown_record['exitCode']!=0 or shutdown_record['timedOut']:
                    custody_errors.append('Owned simulator shutdown command did not complete successfully')
            check=phase('verify-owned-simulator-closed',['/usr/bin/xcrun','simctl','list','devices','-j'],30,False)
            if check['exitCode']!=0 or check['timedOut']:
                custody_errors.append('Owned simulator final state could not be read')
            else:
                devices=json.loads((EV/'verify-owned-simulator-closed.log').read_text())
                matches=[d for group in devices['devices'].values() for d in group if d['udid']==owned['uuid']]
                result['ownedSimulatorFinalState']=matches
                if len(matches)!=1 or matches[0]['state']!='Shutdown':
                    custody_errors.append('Owned simulator is not verified Shutdown')
        except BaseException as closing_error:
            custody_errors.append('Owned simulator closure exception: '+repr(closing_error))
            result['closureTraceback']=traceback.format_exc()
    try:finish_resource_observer()
    except BaseException as observer_close_error:
        resource_note('Observer closure exception',repr(observer_close_error))
        if resource_observer is not None:terminate_owned_phase(resource_observer)
    owned_groups=[]
    if resource_observer is not None:owned_groups.append(resource_observer.pid)
    for process_file in sorted(EV.glob('PROCESS-*.json')):
        data=json.loads(process_file.read_text())
        owned_groups.append(data['processGroup'])
    closure_samples=[]
    try:
        for sample in range(2):
            output=subprocess.check_output(['/bin/ps','-axo','pid=,ppid=,pgid=,stat=,command='],text=True,timeout=15)
            live=[]
            for line in output.splitlines():
                fields=line.strip().split(None,4)
                if len(fields)>=4 and fields[0].isdigit() and int(fields[2]) in owned_groups:
                    live.append({'pid':int(fields[0]),'ppid':int(fields[1]),'processGroup':int(fields[2]),'state':fields[3],'command':fields[4] if len(fields)>4 else ''})
            closure_samples.append({'at':utc(),'matchingOwnedProcesses':live})
            if sample==0:time.sleep(1)
        if any(s['matchingOwnedProcesses'] for s in closure_samples):
            custody_errors.append('An owned process group remains after phase completion')
    except BaseException as process_error:
        custody_errors.append('Owned process-group closure not proven: '+repr(process_error))
    try:
        source_changes=verify()
        lock_after=sha(LOCK)
    except BaseException as source_error:
        source_changes=['Could not verify final source: '+repr(source_error)]
        lock_after=None
    if source_changes:custody_errors.append('Final source content or Git executable mode changed')
    if lock_after!='1aa0548b051f41eb79b1b3bb5892c98f30b99fef176756fd695de21dd8eb4108':
        custody_errors.append('Original dependency lock changed or is unreadable')
    result.update(finishedAt=utc(),phases=phases,changedInputs=source_changes,inputFiles=len(manifest['files']),lockAfterSHA256=lock_after,freeAfterBytes=shutil.disk_usage('/System/Volumes/Data').free,executionStateBeforePostflight=terminal_state,postflightIntegrityAndClosure=not custody_errors,postflightErrors=custody_errors,ownedProcessGroups=owned_groups,physicalClosureSamples=closure_samples)
    if custody_errors:result['state']='FAIL_POSTFLIGHT_INTEGRITY_OR_CUSTODY'
    result['resourceAbort']=resource_abort
    result['resourceObservation']='NOT_STARTED' if resource_observer is None else ('RESOURCE_ABORT' if resource_abort is not None else 'OBSERVED_WITHIN_SAMPLED_CEILING')
    if resource_abort is not None:result['state']='RESOURCE_ABORT'
    write('RESULT.json',result)
    write('PHYSICAL-CLOSURE.json',{'at':utc(),'sourceSHA':SOURCE,'ownedSimulator':owned,'ownedSimulatorFinalState':result.get('ownedSimulatorFinalState'),'ownedProcessGroups':owned_groups,'samples':closure_samples,'sourceUnchanged':not source_changes,'lockUnchanged':lock_after=='1aa0548b051f41eb79b1b3bb5892c98f30b99fef176756fd695de21dd8eb4108','closed':not custody_errors,'errors':custody_errors,'nativeStatus':result.get('nativeStatus'),'executedTestCaseStarts':result.get('observedTestCaseStartCount',0)})
    for handle in reversed(source_locks):
        fcntl.flock(handle,fcntl.LOCK_UN)
        handle.close()
    print(json.dumps(result),flush=True)
raise SystemExit(0 if result['state']=='EXECUTED_REQUIRES_EXACT_RECONCILIATION' and result['postflightIntegrityAndClosure'] else 1)

