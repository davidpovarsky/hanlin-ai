import pathlib,subprocess,hashlib,json,datetime,os,signal,time,shutil,sys
work=pathlib.Path('/Users/m1/builds/hanlin-linux-ci-controls-ff770f81')
source=work/'docs/runtime/linux/musl-source-unit5-20261208/collect_musl_source.py'
plan=source.parent/'plan.json'
expectedHead='9edf4c18acf78159debb52f1b7441cfd1e228cb1'
expectedSource='9a35af65914d8663180d0d4169cb678ad69914d4831cb068ec37be35cd0ab7aa'
expectedPlan='195571473feb68b7c1eecb5526c88ff4f6f268c1390e1f1329ac3747a33169c7'
output=pathlib.Path('/Users/m1/builds/hanlin-linux-musl-source-ff770f81-r1')
outer=pathlib.Path('/Users/m1/builds/hanlin-linux-musl-unit5-dispatch-ff770f81')
review=pathlib.Path('/Users/m1/builds/hanlin-linux-musl-root-review-ff770f81/review.json')
delta=review.parent/'source-delta.patch'
assert hashlib.sha256(source.read_bytes()).hexdigest()==expectedSource
assert hashlib.sha256(plan.read_bytes()).hexdigest()==expectedPlan
assert hashlib.sha256(review.read_bytes()).hexdigest()=='527fac20ba6ea1d3a937b5092a0610ec9af8e7443a35a82689cc5426b84f95e8'
assert hashlib.sha256(delta.read_bytes()).hexdigest()=='df2ab3bff5acacbfb51ea5c7f931f1c22054834a44fadbc1ac61bd8c35b487b3'
assert subprocess.check_output(['git','rev-parse','HEAD'],cwd=work,text=True).strip()==expectedHead
assert not subprocess.check_output(['git','status','--porcelain'],cwd=work).strip()
assert not output.exists() and not output.is_symlink()
assert not outer.exists()
os.umask(0o077)
outer.mkdir(mode=0o700)
(outer/'tmp').mkdir()
(outer/'.storage-pin').write_text('conv-ff770f81be75451e8b0afb40f1d7e7da UNIT5 source custody; root owns archival\n')
shutil.copyfile(review,outer/'root-review.json')
shutil.copyfile(delta,outer/'source-delta.patch')
(outer/'dispatch.py').write_bytes(pathlib.Path(__file__).read_bytes())
env={'PATH':'/usr/bin:/bin:/usr/sbin:/sbin','LANG':'C','LC_ALL':'C','PYTHONDONTWRITEBYTECODE':'1','PYTHONNOUSERSITE':'1','GIT_CONFIG_NOSYSTEM':'1','GIT_CONFIG_GLOBAL':'/dev/null','GIT_TERMINAL_PROMPT':'0','TMPDIR':str(outer/'tmp')}
argv=['/usr/bin/nice','-n','19','/Applications/Xcode.app/Contents/Developer/usr/bin/python3',str(source),'--execute-authorized-once','--expected-commit',expectedHead,'--expected-plan-sha256',expectedPlan]
started=datetime.datetime.now(datetime.timezone.utc).isoformat()
t0=time.monotonic()
record={'schema':1,'unit':'UNIT5_MUSL_ORIGINAL_SOURCE','startedUTC':started,'argv':argv,'cwd':str(work),'environment':env,'expectedCommit':expectedHead,'collectorSHA256':expectedSource,'planSHA256':expectedPlan,'rootReviewSHA256':'527fac20ba6ea1d3a937b5092a0610ec9af8e7443a35a82689cc5426b84f95e8','outerProcessDeadlineSeconds':600,'terminationGraceSeconds':10,'killGraceSeconds':5,'retryCount':0,'actions':[]}
(outer/'dispatch-start.json').write_text(json.dumps(record,indent=2,sort_keys=True)+'\n')
p=None
with (outer/'collector.stdout').open('xb') as stdout,(outer/'collector.stderr').open('xb') as stderr:
 p=subprocess.Popen(argv,cwd=work,env=env,stdout=stdout,stderr=stderr,start_new_session=True)
 record['pid']=p.pid
 record['pgid']=os.getpgid(p.pid)
 try:
  record['exitCode']=p.wait(timeout=600)
 except subprocess.TimeoutExpired:
  record['outerTimedOut']=True
  for sig,grace in [(signal.SIGTERM,10),(signal.SIGKILL,5)]:
   if p.poll() is not None:break
   try:
    if os.getpgid(p.pid)==p.pid:
     os.killpg(p.pid,sig)
     record['actions'].append({'signal':int(sig),'ownedPGID':p.pid})
   except ProcessLookupError:
    pass
   try:
    record['exitCode']=p.wait(timeout=grace)
   except subprocess.TimeoutExpired:
    continue
  record['exitCode']=p.poll()
record['finishedUTC']=datetime.datetime.now(datetime.timezone.utc).isoformat()
record['elapsedSeconds']=time.monotonic()-t0
record['ownedLeaderExited']=p.poll() is not None
for name in ['collector.stdout','collector.stderr']:
 b=(outer/name).read_bytes()
 record[name]={'bytes':len(b),'sha256':hashlib.sha256(b).hexdigest()}
record['sourceUnchangedAfter']=hashlib.sha256(source.read_bytes()).hexdigest()==expectedSource
record['planUnchangedAfter']=hashlib.sha256(plan.read_bytes()).hexdigest()==expectedPlan
(outer/'dispatch-result.json').write_text(json.dumps(record,indent=2,sort_keys=True)+'\n')
print(json.dumps(record,sort_keys=True))
sys.exit(0 if record.get('exitCode')==0 and record['ownedLeaderExited'] and not record.get('outerTimedOut') else 1)
