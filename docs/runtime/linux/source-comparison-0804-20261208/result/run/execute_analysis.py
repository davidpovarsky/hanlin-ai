from pathlib import Path
import subprocess, os, json, hashlib, datetime, time, signal, sys, stat
repo=Path('/Users/m1/builds/hanlin-linux-comparator-source-ff770f81')
outer=Path('/Users/m1/builds/hanlin-linux-comparator-analysis-ff770f81')
expected_head='e963164ec459722731803cf19ca8a85765fee0c2'
source=repo/'Scripts/Runtime/compare_framework_artifact_sections.py'
prior=repo/'docs/runtime/linux/source-native-0804-20261208/raw/comparison/local-native-artifact-comparison.json'
expected_source='414816fe5fd57e2ccf3e2391c5ac42c1d670cd9b62106afc06dc7490031b85b5'
expected_prior='d164876b3848c70b8e24846add5c4b24f1d5db56d902f85b61726b462c8f8fa8'
def now(): return datetime.datetime.now(datetime.timezone.utc).isoformat()
def digest(path):
    path=Path(path)
    assert path.is_file() and not path.is_symlink() and path.stat().st_size<=512*1024**2
    value=hashlib.sha256()
    with path.open('rb') as f:
        for block in iter(lambda:f.read(1024*1024),b''): value.update(block)
    return value.hexdigest()
def save(path,value):
    with Path(path).open('x') as f: json.dump(value,f,indent=2,sort_keys=True);f.write('\n')
assert not outer.exists()
outer.mkdir()
(outer/'execute_analysis.py').write_bytes(Path(__file__).read_bytes())
result={'schema':1,'attempt':1,'startedAt':now(),'status':'FAILED','nativeExecution':False,'automaticRetry':False}
proc=None
try:
    head=subprocess.check_output(['git','rev-parse','HEAD'],cwd=repo,text=True,timeout=10).strip()
    status=subprocess.check_output(['git','status','--porcelain'],cwd=repo,text=True,timeout=10)
    assert head==expected_head and not status.strip()
    assert digest(source)==expected_source and digest(prior)==expected_prior
    v=json.loads(prior.read_text());refs=v['inputs']['archives']
    expected={
      ('local','LibSwipterm'):('9d53363bfda7854f364ee03a6d8666e3bd60ab841321a84d64ea6a01331c8757',24432993),
      ('published0804','LibSwipterm'):('696058db22d4052f45a321d1fd4cdb937f4539b414ef519f2e9b09d4167a61e8',24422555),
      ('local','LibSwiptermKernel'):('dca7b3abf07bc22df218976b7f4623b1af37b6cd521e7b89c0af0639dbe4369b',30842556),
      ('published0804','LibSwiptermKernel'):('b257c5e38fc9f3b4650fcdaede7ef918ab527837d01e2dd4d1153e166cec104b',30842714)}
    assert len(refs)==4 and {(x['kind'],x['library']) for x in refs}==set(expected)
    before=[]
    for ref in refs:
        path=Path(ref['path']);sha,size=expected[(ref['kind'],ref['library'])]
        assert path.resolve()==path and path.name==ref['library']+'.xcframework.zip'
        prefix='/Users/m1/builds/hanlin-linux-native-0804-ff770f81/evidence/native-r2/payload/build/' if ref['kind']=='local' else '/Users/m1/builds/hanlin-linux-upstream-0804-assets-ff770f81/archives/'
        assert str(path)==prefix+path.name and ref['sha256']==sha and ref['sizeBytes']==size
        st=path.stat();actual=digest(path);assert st.st_size==size and actual==sha
        before.append({'path':str(path),'sha256':actual,'bytes':st.st_size,'device':st.st_dev,'inode':st.st_ino,'mtimeNs':st.st_mtime_ns,'ctimeNs':st.st_ctime_ns})
    python=Path('/Applications/Xcode.app/Contents/Developer/usr/bin/python3')
    save(outer/'preflight.json',{'at':now(),'head':head,'status':status,'sourceSHA256':expected_source,'priorReportSHA256':expected_prior,'archives':before,'tool':{'path':str(python),'resolved':str(python.resolve()),'sha256':digest(python.resolve()),'version':subprocess.check_output([str(python),'--version'],text=True,timeout=5).strip()},'nativeExecution':False})
    (outer/'comparator-executed.py').write_bytes(source.read_bytes())
    argv=['/usr/bin/time','-l','-o',str(outer/'time.log'),'/usr/bin/nice','-n','19',str(python),str(source),'--prior-report',str(prior),'--prior-report-sha256',expected_prior,'--output-dir',str(outer/'analysis-r1'),'--maximum-seconds','120']
    save(outer/'command.json',{'argv':argv,'cwd':str(repo),'cliBudgetSeconds':120,'outerProcessTimeoutSeconds':150,'outerSentinelTimeoutSeconds':175,'environmentKeys':['PATH','LANG','LC_ALL','PYTHONDONTWRITEBYTECODE'],'executedControllerCommit':head,'sourceSHA256':expected_source})
    tick=time.monotonic()
    with (outer/'stdout.log').open('xb') as out,(outer/'stderr.log').open('xb') as err:
        proc=subprocess.Popen(argv,cwd=repo,env={'PATH':'/usr/bin:/bin:/usr/sbin:/sbin','LANG':'C','LC_ALL':'C','PYTHONDONTWRITEBYTECODE':'1'},stdout=out,stderr=err,start_new_session=True)
        result.update(processStartedAt=now(),ownedPID=proc.pid,ownedPGID=proc.pid)
        save(outer/'running.json',result)
        try: result['exit']=proc.wait(timeout=150);result['timedOut']=False
        except subprocess.TimeoutExpired:
            result['timedOut']=True
            try: os.killpg(proc.pid,signal.SIGTERM)
            except ProcessLookupError: pass
            try: proc.wait(timeout=2)
            except subprocess.TimeoutExpired:
                try: os.killpg(proc.pid,signal.SIGKILL)
                except ProcessLookupError: pass
                proc.wait(timeout=2)
            result['exit']=proc.returncode
    result.update(processFinishedAt=now(),durationSeconds=time.monotonic()-tick)
    after=[]
    for item in before:
        path=Path(item['path']);st=path.stat()
        observed={'path':str(path),'sha256':digest(path),'bytes':st.st_size,'device':st.st_dev,'inode':st.st_ino,'mtimeNs':st.st_mtime_ns,'ctimeNs':st.st_ctime_ns}
        after.append(observed)
    save(outer/'inputs-after.json',{'at':now(),'archives':after,'unchanged':after==before,'sourceSHA256':digest(source),'priorReportSHA256':digest(prior)})
    assert after==before and digest(source)==expected_source and digest(prior)==expected_prior
    result.update(inputsUnchanged=True,sourceUnchanged=True,priorUnchanged=True)
    report=outer/'analysis-r1/comparison.json'
    if report.exists():
        data=json.loads(report.read_text());result.update(analysisStatus=data['status'],reportBytes=report.stat().st_size,reportSHA256=digest(report),slices=len(data.get('details',[])),status='CLOSED_ANALYSIS_'+data['status'])
    result.update(stdoutSHA256=digest(outer/'stdout.log'),stderrSHA256=digest(outer/'stderr.log'),timeSHA256=digest(outer/'time.log'))
except BaseException as error:
    result['error']=type(error).__name__+': '+str(error)
    if proc is not None and proc.poll() is None:
        try: os.killpg(proc.pid,signal.SIGKILL)
        except ProcessLookupError: pass
        try: proc.wait(timeout=2)
        except subprocess.TimeoutExpired: result['cleanupIncomplete']=True
finally:
    result['finishedAt']=now()
    save(outer/'execution-result.json',result)
print(json.dumps(result,indent=2))
