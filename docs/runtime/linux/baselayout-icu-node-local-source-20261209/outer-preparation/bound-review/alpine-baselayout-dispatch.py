import pathlib,subprocess,hashlib,json,datetime,os,signal,time,shutil,sys
work=pathlib.Path('/Users/m1/builds/hanlin-linux-ci-controls-ff770f81')
source=work/'docs/runtime/linux/baselayout-icu-node-local-source-20261209/alpine-baselayout/collect_support.py'
spec=source.parent/'specification.json'
review=source.parent/'/Users/m1/builds/hanlin-linux-baselayout-icu-node-source-review-ff770f81/closed/baselayout-icu-node-source-review.json'
expectedHead='d30e9ee98b56263bf6fdc29b8bd4020cae36b6d6'
expectedSource='6897c49e06931bb7fd9889194862d228066770ad68321639f2037795b485dc38'
expectedSpec='376a47a3370435a0a92fb874a78b75a979b28d33cd917d0e22545a9170c01e0c'
expectedReview='97d6e09a84a8c083b3a4e8887afd09db6c882a9a30cf5fa65db16fa55a650408'
out=pathlib.Path('/Users/m1/builds/hanlin-linux-alpine-baselayout-local-inputs-ff770f81-r1')
outer=pathlib.Path('/Users/m1/builds/hanlin-linux-alpine-baselayout-local-inputs-dispatch-ff770f81')
assert hashlib.sha256(source.read_bytes()).hexdigest()==expectedSource
assert hashlib.sha256(spec.read_bytes()).hexdigest()==expectedSpec
assert hashlib.sha256(review.read_bytes()).hexdigest()==expectedReview
assert subprocess.check_output(['git','rev-parse','HEAD'],cwd=work,text=True).strip()==expectedHead
assert not subprocess.check_output(['git','status','--porcelain'],cwd=work).strip()
assert not out.exists() and not out.is_symlink()
assert not outer.exists()
os.umask(0o077)
outer.mkdir(mode=0o700);(outer/'tmp').mkdir()
(outer/'.storage-pin').write_text('conv-ff770f81be75451e8b0afb40f1d7e7da Original alpine-baselayout local-input source custody; root owns archival\n')
(outer/'dispatch.py').write_bytes(pathlib.Path(__file__).read_bytes())
shutil.copyfile(review,outer/'independent-source-review.json')
env={'PATH':'/usr/bin:/bin:/usr/sbin:/sbin','LANG':'C','LC_ALL':'C','PYTHONDONTWRITEBYTECODE':'1','PYTHONNOUSERSITE':'1','GIT_CONFIG_NOSYSTEM':'1','GIT_CONFIG_GLOBAL':'/dev/null','GIT_TERMINAL_PROMPT':'0','TMPDIR':str(outer/'tmp')}
argv=['/usr/bin/nice','-n','19','/Applications/Xcode.app/Contents/Developer/usr/bin/python3',str(source),'--execute-authorized-once','--expected-commit',expectedHead,'--expected-spec-sha256',expectedSpec]
started=datetime.datetime.now(datetime.timezone.utc).isoformat();t0=time.monotonic()
record={'schema':1,'unit':'ORIGINAL_ALPINE-BASELAYOUT_LOCAL_INPUTS_PROFILE','startedUTC':started,'argv':argv,'cwd':str(work),'environment':env,'expectedCommit':expectedHead,'collectorSHA256':expectedSource,'specSHA256':expectedSpec,'independentSourceReviewSHA256':expectedReview,'outerProcessDeadlineSeconds':600,'terminationGraceSeconds':10,'killGraceSeconds':5,'retryCount':0,'actions':[]}
(outer/'dispatch-start.json').write_text(json.dumps(record,indent=2,sort_keys=True)+'\n')
with (outer/'collector.stdout').open('xb') as stdout,(outer/'collector.stderr').open('xb') as stderr:
 p=subprocess.Popen(argv,cwd=work,env=env,stdout=stdout,stderr=stderr,start_new_session=True)
 record['pid']=p.pid;record['pgid']=os.getpgid(p.pid)
 try:
  record['exitCode']=p.wait(timeout=600)
 except subprocess.TimeoutExpired:
  record['outerTimedOut']=True
  for sig,grace in [(signal.SIGTERM,10),(signal.SIGKILL,5)]:
   if p.poll() is not None:break
   try:
    if os.getpgid(p.pid)==p.pid:
     os.killpg(p.pid,sig);record['actions'].append({'signal':int(sig),'ownedPGID':p.pid})
   except ProcessLookupError:pass
   try:record['exitCode']=p.wait(timeout=grace)
   except subprocess.TimeoutExpired:continue
  record['exitCode']=p.poll()
record['finishedUTC']=datetime.datetime.now(datetime.timezone.utc).isoformat();record['elapsedSeconds']=time.monotonic()-t0
record['ownedLeaderExited']=p.poll() is not None
for name in ['collector.stdout','collector.stderr']:
 b=(outer/name).read_bytes();record[name]={'bytes':len(b),'sha256':hashlib.sha256(b).hexdigest()}
record['sourceUnchangedAfter']=hashlib.sha256(source.read_bytes()).hexdigest()==expectedSource
record['specUnchangedAfter']=hashlib.sha256(spec.read_bytes()).hexdigest()==expectedSpec
(outer/'dispatch-result.json').write_text(json.dumps(record,indent=2,sort_keys=True)+'\n')
print(json.dumps(record,sort_keys=True))
sys.exit(0 if record.get('exitCode')==0 and record['ownedLeaderExited'] and not record.get('outerTimedOut') else 1)
