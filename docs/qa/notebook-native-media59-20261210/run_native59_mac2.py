import pathlib,subprocess,json,hashlib,os,datetime,time,shutil,signal,traceback,sys,plistlib,stat,re
ROOT=pathlib.Path('/Users/m1/builds/notebook-media-010da439')
EV=pathlib.Path(__file__).parent
SRC=ROOT/'source'
assert len(sys.argv)==2
BUILD=ROOT/sys.argv[1]
assert BUILD.parent==ROOT and BUILD.name.startswith('evidence-native-')
ENV=dict(os.environ,DEVELOPER_DIR='/Applications/Xcode_27.2.app/Contents/Developer',SWIFTPM_MIRROR_CONFIG=str(ROOT/'inputs/mirrors.json'))
TARGET='HanlinMediaPolicyNativeTests'
SOURCE='6b32cc043d3742effa757b25cbf348e525796258'
LOCK=SRC/'Packages/HanlinPresentationSDK/Verification/MediaPolicyNativeHost/HanlinMediaPolicyNativeHost.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved'
manifest=json.loads((ROOT/'inputs/SOURCE.json').read_text())
phases=[];owned=None
def utc():return datetime.datetime.now(datetime.timezone.utc).isoformat()
def sha(p):return hashlib.sha256(pathlib.Path(p).read_bytes()).hexdigest()
def write(name,value):(EV/name).write_text(json.dumps(value,indent=2,default=str)+'\n')
def verify():
    return [f['path'] for f in manifest['files'] if not (SRC/f['path']).is_file() or sha(SRC/f['path'])!=f['sha256'] or ('100755' if (SRC/f['path']).stat().st_mode&0o111 else '100644')!=f['mode']]
def phase(name,command,timeout=120,check=True):
    start=time.time();record={'name':name,'command':list(map(str,command)),'startedAt':utc(),'timeoutSeconds':timeout}
    write('RUN-'+name+'.json',record)
    with (EV/(name+'.log')).open('wb') as log:
        p=subprocess.Popen(list(map(str,command)),cwd=SRC,env=ENV,stdout=log,stderr=subprocess.STDOUT,start_new_session=True)
        write('PROCESS-'+name+'.json',{'pid':p.pid,'processGroup':p.pid,'runnerPID':os.getpid(),'startedAt':utc()})
        timed_out=False
        samples=[];stop_reason=None
        while p.poll() is None:
            left=timeout-(time.time()-start)
            available=shutil.disk_usage('/System/Volumes/Data').free
            samples.append({'at':utc(),'freeBytes':available})
            if left<=0 or available<2*1024**3:
                timed_out=left<=0
                stop_reason='timeout' if timed_out else 'actual disk pressure'
                os.killpg(p.pid,signal.SIGTERM)
                try:p.wait(timeout=20)
                except subprocess.TimeoutExpired:os.killpg(p.pid,signal.SIGKILL);p.wait(timeout=20)
                break
            try:p.wait(timeout=min(10,left))
            except subprocess.TimeoutExpired:pass
        rc=p.returncode
        record['terminationReason']=stop_reason
        write('MONITOR-'+name+'.json',{'samples':samples,'terminationReason':stop_reason})
    record.update(exitCode=rc,timedOut=timed_out,finishedAt=utc(),elapsedSeconds=round(time.time()-start,3),logBytes=(EV/(name+'.log')).stat().st_size,logSHA256=sha(EV/(name+'.log')))
    phases.append(record);write('RESULT-'+name+'.json',record)
    print(json.dumps({'phase':name,'exit':rc,'seconds':record['elapsedSeconds'],'timedOut':timed_out}),flush=True)
    if check and (rc!=0 or timed_out):raise RuntimeError(name+' failed: '+str(rc))
    return record
result={'sourceSHA':SOURCE,'state':'PREPARING','nativeStatus':'NOT_RUN','startedAt':utc(),'expectedMethodCount':36,'expectedInvocationCount':59}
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
    original_descriptor=descriptor
    descriptor=original_descriptor.with_name('HanlinMediaPolicyNativeHost_iphonesimulator27.2-arm64.mac2-execution.xctestrun')
    assert sha(original_descriptor)=='f874942dc866e7efaa72f970a78ea50df3cebdff32c83bdb71b622e6695a06fc'
    assert sha(descriptor)=='214572c582e31f43efa39cd71a099556947e209a55f2d7d0fed332bed5b63f4f'
    original_plist=plistlib.loads(original_descriptor.read_bytes())
    relocated_plist=plistlib.loads(descriptor.read_bytes())
    old_checker='/var/run/com.apple.security.cryptexd/mnt/com.apple.iPhoneOS.SimulatorRuntime-v24.1.434.0.dmYYVr/Library/Developer/CoreSimulator/Profiles/Runtimes/iOS 27.0.simruntime/Contents/Resources/RuntimeRoot/usr/lib/libMainThreadChecker.dylib'
    new_checker=old_checker.replace('.dmYYVr/','.2aItPV/')
    assert sha(new_checker)=='1ab99e516a208f4ce91fcde55af17ee83a4aedfc9687ec1eeade456943ea32e8'
    values=original_plist[TARGET]['TestingEnvironmentVariables']
    assert values['DYLD_INSERT_LIBRARIES'].count(old_checker)==1
    values['DYLD_INSERT_LIBRARIES']=values['DYLD_INSERT_LIBRARIES'].replace(old_checker,new_checker)
    assert original_plist==relocated_plist,'Only qualified runtime checker path may differ'
    assert descriptor.parent==original_descriptor.parent,'Preserve original __TESTROOT__ meaning'
    result.update(buildOriginHost='Mac1',executionHost='Mac2',originalBuildDescriptorSHA256=sha(original_descriptor),executionDescriptorSHA256=sha(descriptor),descriptorRelocation='Single host-specific MainThreadChecker path; identical original signed Apple checker retained')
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
    assert pressure!=4 and available_memory>=12*1024**3,{'pressure':pressure,'available':available_memory,'ownForecast6GiB':6*1024**3,'peerForecast4GiB':4*1024**3,'OS2GiB':2*1024**3}
    assert free>10*1024**3,{'free':free,'ownNEW4GiB':4*1024**3,'peerNEW4GiB':4*1024**3,'OS2GiB':2*1024**3}
    copied=json.loads((ROOT/'inputs/MAC1-PRODUCTS-FULL-BEFORE.json').read_text())
    assert len(copied['records'])==270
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
    name='Notebook-Hanlin-Media59-6b32-010da439-Mac2'
    assert not [x for group in current['devices'].values() for x in group if x['name']==name],'Owned simulator name already exists; reconcile custody before retry'
    write('PREFLIGHT.json',{'utc':utc(),'uid':os.getuid(),'manager':manager,'manageruid':manageruid,'freeBytes':free,'incrementalBudgetBytes':4*1024**3,'peerRemainingBudgetBytes':4*1024**3,'osMarginBytes':2*1024**3,'memoryAvailableEstimateBytes':available_memory,'memoryPressureLevel':pressure,'ownRAMForecastBytes':6*1024**3,'peerRAMForecastBytes':4*1024**3,'sourceFiles':len(manifest['files']),'sourceUnchanged':True,'copiedOriginalAppRecordsVerified':270,'buildReceiptSHA256':sha(BUILD/'RESULT-BUILD.json'),'originalDescriptorSHA256':sha(original_descriptor),'executionDescriptorSHA256':sha(descriptor),'runtime':runtime_rows[0],'developerStatus':developer,'environment':{k:ENV[k] for k in ['DEVELOPER_DIR','SWIFTPM_MIRROR_CONFIG']}})
    phase('create-simulator',['/usr/bin/xcrun','simctl','create',name,device_types[0]['identifier'],runtime],60)
    device=(EV/'create-simulator.log').read_text().strip()
    assert re.fullmatch(r'[A-F0-9]{8}(?:-[A-F0-9]{4}){3}-[A-F0-9]{12}',device),device
    owned={'uuid':device,'name':name,'runtime':runtime,'runtimeBuild':'24A434','deviceType':device_types[0]['identifier'],'createdByThisRun':True,'ownerAgent':'agent-59c1a58904ab4494a660a555d22a11c7','conversation':'conv-010da43911c748439d4d1c5e92a92114','creationReceiptSHA256':sha(EV/'RESULT-create-simulator.json'),'sourceSHA':SOURCE}
    write('OWNED-SIMULATOR.json',owned)
    products=json.loads((BUILD/'PRODUCTS.json').read_text())
    import stat
    product_records=[]
    for q in sorted(pathlib.Path(products['app']).rglob('*')):
        if q.is_symlink():product_records.append({'path':str(q),'kind':'symlink','target':os.readlink(q),'mode':stat.S_IMODE(q.lstat().st_mode)})
        elif q.is_file():product_records.append({'path':str(q),'kind':'file','bytes':q.stat().st_size,'sha256':sha(q),'mode':stat.S_IMODE(q.stat().st_mode)})
    write('PRODUCTS-FULL-BEFORE.json',{'root':products['app'],'records':product_records})
    write('RUN.json',{**result,'state':'RUNNING','runnerPID':os.getpid(),'ownedSimulator':owned})
    phase('boot-simulator',['/usr/bin/xcrun','simctl','boot',device],60)
    phase('bootstatus',['/usr/bin/xcrun','simctl','bootstatus',device,'-b'],180)
    command=['/Users/m1/.local/bin/mac-storage','build','--workspace',str(SRC),'--project','HanlinPresentationSDK','--profile','notebook-media-recovery-27.2','--dependency-file',str(LOCK),'--need-gib','4','--margin-gib','6','--','test-without-building','-xctestrun',str(descriptor),'-destination','platform=iOS Simulator,id='+device,'-resultBundlePath',str(EV/'Tests.xcresult'),'-parallel-testing-enabled','NO','-test-timeouts-enabled','YES','-maximum-test-execution-time-allowance','300','-only-testing:'+TARGET]
    actual=phase('test-without-building',command,900,False)
    lines=(EV/'test-without-building.log').read_text(errors='replace').splitlines()
    case_starts=[line for line in lines if ('◇ Test ' in line and 'started' in line) or ('Test Case ' in line and 'started' in line)]
    result['nativeStatus']='EXECUTED_REQUIRES_RECONCILIATION' if case_starts else 'NOT_RUN'
    result['observedTestCaseStartCount']=len(case_starts)
    write('EXECUTION-TERMINAL.json',{'phase':actual,'testCaseStarts':case_starts,'nativeStatus':result['nativeStatus']})
    result.update(testProcessExitCode=actual['exitCode'],testTimedOut=actual['timedOut'],state='EXECUTED_REQUIRES_EXACT_RECONCILIATION' if actual['exitCode']==0 and not actual['timedOut'] else 'FAIL_NATIVE_EXECUTION')
    if not case_starts: result['state']='NOT_RUN_LAUNCH_FAILED'
    if (EV/'Tests.xcresult/Info.plist').exists():
        for name in ['tests','summary']:
            phase('test-results-'+name,['/usr/bin/xcrun','xcresulttool','get','test-results',name,'--path',str(EV/'Tests.xcresult'),'--format','json'],60,False)
    capture={'scope':'Actual original test-authored mounted UIWindow screenshots; never a generated image','files':[]}
    container=subprocess.run(['/usr/bin/xcrun','simctl','get_app_container',device,'com.itorah.hanlin.media-policy-native','data'],env=ENV,text=True,capture_output=True,timeout=30)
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
    assert sha(descriptor)=='214572c582e31f43efa39cd71a099556947e209a55f2d7d0fed332bed5b63f4f'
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
    result.update(state='FAIL_NATIVE_OR_ADMISSION',error=repr(error),traceback=traceback.format_exc())
finally:
    terminal_state=result.get('state')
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
    owned_groups=[]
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
    if lock_after!='9dbbeaa414de035b1810ab27f206f936c9ed267d6a111861eaa9193e19b41e87':
        custody_errors.append('Original dependency lock changed or is unreadable')
    result.update(finishedAt=utc(),phases=phases,changedInputs=source_changes,inputFiles=len(manifest['files']),lockAfterSHA256=lock_after,freeAfterBytes=shutil.disk_usage('/System/Volumes/Data').free,executionStateBeforePostflight=terminal_state,postflightIntegrityAndClosure=not custody_errors,postflightErrors=custody_errors,ownedProcessGroups=owned_groups,physicalClosureSamples=closure_samples)
    if custody_errors:result['state']='FAIL_POSTFLIGHT_INTEGRITY_OR_CUSTODY'
    write('RESULT.json',result)
    write('PHYSICAL-CLOSURE.json',{'at':utc(),'sourceSHA':SOURCE,'ownedSimulator':owned,'ownedSimulatorFinalState':result.get('ownedSimulatorFinalState'),'ownedProcessGroups':owned_groups,'samples':closure_samples,'sourceUnchanged':not source_changes,'lockUnchanged':lock_after=='9dbbeaa414de035b1810ab27f206f936c9ed267d6a111861eaa9193e19b41e87','closed':not custody_errors,'errors':custody_errors,'nativeStatus':result.get('nativeStatus'),'executedTestCaseStarts':result.get('observedTestCaseStartCount',0)})
    print(json.dumps(result),flush=True)
raise SystemExit(0 if result['state']=='EXECUTED_REQUIRES_EXACT_RECONCILIATION' and result['postflightIntegrityAndClosure'] else 1)
