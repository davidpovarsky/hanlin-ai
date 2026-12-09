import pathlib,subprocess,json,hashlib,os,datetime,time,shutil,signal,traceback,sys
ROOT=pathlib.Path('/Users/m1/builds/hanlin-swiftsoup-compat-f19b6fc7')
EV=pathlib.Path(__file__).parent
SRC=ROOT/'source'
assert len(sys.argv)==2
BUILD=ROOT/sys.argv[1]
assert BUILD.parent==ROOT and BUILD.name.startswith('evidence-native-')
ENV=dict(os.environ,DEVELOPER_DIR='/Applications/Xcode_27.2.app/Contents/Developer',SWIFTPM_MIRROR_CONFIG=str(ROOT/'inputs/mirrors.json'))
TARGET='HanlinSwiftSoupCompatibilityNativeTests'
SOURCE='4c82825f28eb539fa2ce22885dc9ac5c72aa935d'
LOCK=SRC/'Packages/HanlinPresentationSDK/Verification/SwiftSoupCompatibilityNativeHost/HanlinSwiftSoupCompatibilityNativeHost.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved'
manifest=json.loads((ROOT/'inputs/source-4c82825f/SOURCE.json').read_text())
phases=[];owned=None
def utc():return datetime.datetime.now(datetime.timezone.utc).isoformat()
def sha(p):return hashlib.sha256(pathlib.Path(p).read_bytes()).hexdigest()
def write(name,value):(EV/name).write_text(json.dumps(value,indent=2,default=str)+'\n')
def verify():
    return [f['path'] for f in manifest['files'] if not (SRC/f['path']).is_file() or sha(SRC/f['path'])!=f['sha256']]
def phase(name,command,timeout=120,check=True):
    start=time.time();record={'name':name,'command':list(map(str,command)),'startedAt':utc(),'timeoutSeconds':timeout}
    write('RUN-'+name+'.json',record)
    with (EV/(name+'.log')).open('wb') as log:
        p=subprocess.Popen(list(map(str,command)),cwd=SRC,env=ENV,stdout=log,stderr=subprocess.STDOUT,start_new_session=True)
        write('PROCESS-'+name+'.json',{'pid':p.pid,'processGroup':p.pid,'runnerPID':os.getpid(),'startedAt':utc()})
        timed_out=False
        try:rc=p.wait(timeout=timeout)
        except subprocess.TimeoutExpired:
            timed_out=True;os.killpg(p.pid,signal.SIGTERM)
            try:rc=p.wait(timeout=20)
            except subprocess.TimeoutExpired:os.killpg(p.pid,signal.SIGKILL);rc=p.wait(timeout=20)
    record.update(exitCode=rc,timedOut=timed_out,finishedAt=utc(),elapsedSeconds=round(time.time()-start,3),logBytes=(EV/(name+'.log')).stat().st_size,logSHA256=sha(EV/(name+'.log')))
    phases.append(record);write('RESULT-'+name+'.json',record)
    print(json.dumps({'phase':name,'exit':rc,'seconds':record['elapsedSeconds'],'timedOut':timed_out}),flush=True)
    if check and (rc!=0 or timed_out):raise RuntimeError(name+' failed: '+str(rc))
    return record
result={'sourceSHA':SOURCE,'state':'PREPARING','nativeStatus':'NOT_RUN','startedAt':utc(),'expectedMethodCount':13,'expectedInvocationCount':20}
try:
    assert not (EV/'RUN.json').exists()
    assert manifest['sourceSHA']==SOURCE and not verify(),verify()
    assert sha(LOCK)=='9dbbeaa414de035b1810ab27f206f936c9ed267d6a111861eaa9193e19b41e87'
    build=json.loads((BUILD/'RESULT-BUILD.json').read_text())
    assert build['state']=='BUILT_FOR_TESTING' and build['signatures']=='PASS' and not build['changedInputs']
    assert build['sourceSHA']==SOURCE
    descriptor=pathlib.Path(build['descriptorPath'])
    assert sha(descriptor)==build['descriptorSHA256']
    for product in build['products']:assert sha(product['path'])==product['sha256'],product['path']
    owned=json.loads((BUILD/'OWNED-SIMULATOR.json').read_text())
    assert owned['createdByThisRun'] and owned['runtime']=='com.apple.CoreSimulator.SimRuntime.iOS-27-0'
    assert owned['name']=='Notebook-Hanlin-SwiftSoup20-f19b6fc7'
    device=owned['uuid']
    manager=subprocess.check_output(['/bin/launchctl','managername'],text=True).strip()
    manageruid=subprocess.check_output(['/bin/launchctl','manageruid'],text=True).strip()
    assert os.getuid()==501 and manager=='Aqua' and manageruid=='501'
    free=shutil.disk_usage('/System/Volumes/Data').free
    assert free>7*1024**3,free
    current=json.loads(subprocess.check_output(['/usr/bin/xcrun','simctl','list','devices','-j'],env=ENV,text=True))
    matches=[x for group in current['devices'].values() for x in group if x['udid']==device]
    assert len(matches)==1 and matches[0]['name']==owned['name'] and matches[0]['state']=='Shutdown',matches
    write('PREFLIGHT.json',{'utc':utc(),'uid':os.getuid(),'manager':manager,'manageruid':manageruid,'freeBytes':free,'incrementalBudgetBytes':3*1024**3,'osMarginBytes':4*1024**3,'sourceFiles':len(manifest['files']),'sourceUnchanged':True,'buildReceiptSHA256':sha(BUILD/'RESULT-BUILD.json'),'descriptorSHA256':sha(descriptor),'ownedSimulator':owned,'environment':{k:ENV[k] for k in ['DEVELOPER_DIR','SWIFTPM_MIRROR_CONFIG']}})
    write('RUN.json',{**result,'state':'RUNNING','runnerPID':os.getpid(),'ownedSimulator':owned})
    phase('boot-simulator',['/usr/bin/xcrun','simctl','boot',device],60)
    phase('bootstatus',['/usr/bin/xcrun','simctl','bootstatus',device,'-b'],180)
    command=['/Users/m1/.local/bin/mac-storage','build','--workspace',str(SRC),'--project','HanlinPresentationSDK','--profile','ios-swiftsoup-compat-xcode27.2-f19b6fc7','--dependency-file',str(LOCK),'--need-gib','3','--margin-gib','4','--','test-without-building','-xctestrun',str(descriptor),'-destination','platform=iOS Simulator,id='+device,'-resultBundlePath',str(EV/'Tests.xcresult'),'-parallel-testing-enabled','NO','-test-timeouts-enabled','YES','-maximum-test-execution-time-allowance','300','-only-testing:'+TARGET]
    actual=phase('test-without-building',command,420,False)
    result.update(testProcessExitCode=actual['exitCode'],testTimedOut=actual['timedOut'],state='EXECUTED_REQUIRES_EXACT_RECONCILIATION' if actual['exitCode']==0 and not actual['timedOut'] else 'FAIL_NATIVE_EXECUTION')
    if (EV/'Tests.xcresult').exists():
        for name in ['tests','summary']:
            phase('test-results-'+name,['/usr/bin/xcrun','xcresulttool','get','test-results',name,'--path',str(EV/'Tests.xcresult'),'--format','json'],60,False)
    assert sha(descriptor)==build['descriptorSHA256']
except BaseException as error:
    result.update(state='FAIL_NATIVE_OR_ADMISSION',error=repr(error),traceback=traceback.format_exc())
finally:
    if owned is not None and (EV/'RUN-boot-simulator.json').exists():
        phase('shutdown-owned-simulator',['/usr/bin/xcrun','simctl','shutdown',owned['uuid']],60,False)
    result.update(finishedAt=utc(),phases=phases,changedInputs=verify(),inputFiles=len(manifest['files']),lockAfterSHA256=sha(LOCK),freeAfterBytes=shutil.disk_usage('/System/Volumes/Data').free)
    write('RESULT.json',result)
    print(json.dumps(result),flush=True)
raise SystemExit(0 if result['state']=='EXECUTED_REQUIRES_EXACT_RECONCILIATION' else 1)
