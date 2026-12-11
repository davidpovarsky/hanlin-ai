import pathlib,subprocess,hashlib,json,datetime,os,signal,time,shutil,sys
work=pathlib.Path('/home/runner/work/hanlin-ai/hanlin-ai')
source=work/'docs/runtime/linux/pax-utils-source-ci-20261210/collect_pax_utils_source.py'
plan=source.parent/'plan.json'
expectedHead='95811db52a2503d2eceee2c5980fa4ee904ee1ea'
expectedSource='cdb3eb7f48b46403bc77ed32e717b1b122e8ee8a222465b7f89500c8f92086d4'
expectedPlan='39410f9545768c22ca19edb8b303e1b1c2097bf674080e07453cd14b7833b0b6'
output=pathlib.Path('/home/runner/work/hanlin-ai/hanlin-linux-pax-utils-ci-execution-ff770f81-r1')
outer=pathlib.Path('/home/runner/work/hanlin-ai/hanlin-linux-pax-utils-ci-dispatch-ff770f81-r1')
review=pathlib.Path('/home/runner/work/hanlin-ai/hanlin-linux-pax-utils-ci-bound-ff770f81-r1/hosted-source-peer.json')
delta=review.parent/'/home/runner/work/hanlin-ai/hanlin-linux-pax-utils-ci-bound-ff770f81-r1/collector-delta.patch'
assert hashlib.sha256(source.read_bytes()).hexdigest()==expectedSource
assert hashlib.sha256(plan.read_bytes()).hexdigest()==expectedPlan
assert hashlib.sha256(review.read_bytes()).hexdigest()=='716b6c3297dd2f0d7c20647c277c5177396f25bcc1e9ad1848813d9ac671944a'
assert hashlib.sha256(delta.read_bytes()).hexdigest()=='5887f67c9b1bbe3985bcf6fb85da157a00380aea79eb3c48ab3459ce3150f22d'
assert subprocess.check_output(['git','rev-parse','HEAD'],cwd=work,text=True).strip()==expectedHead
assert not subprocess.check_output(['git','status','--porcelain'],cwd=work).strip()
assert not output.exists() and not output.is_symlink()
assert not outer.exists()
os.umask(0o077)
outer.mkdir(mode=0o700)
(outer/'tmp').mkdir()
(outer/'.storage-pin').write_text('conv-ff770f81be75451e8b0afb40f1d7e7da UNIT7 source custody; root owns archival\n')
shutil.copyfile(review,outer/'root-review.json')
shutil.copyfile(delta,outer/'source-delta.patch')
(outer/'dispatch.py').write_bytes(pathlib.Path(__file__).read_bytes())
env={'PATH':'/usr/bin:/bin:/usr/sbin:/sbin','LANG':'C','LC_ALL':'C','PYTHONDONTWRITEBYTECODE':'1','PYTHONNOUSERSITE':'1','GIT_CONFIG_NOSYSTEM':'1','GIT_CONFIG_GLOBAL':'/dev/null','GIT_TERMINAL_PROMPT':'0','TMPDIR':str(outer/'tmp')}
argv=['/usr/bin/nice','-n','19','/usr/bin/python3',str(source),'--execute-authorized-once','--expected-commit',expectedHead,'--expected-plan-sha256',expectedPlan]
started=datetime.datetime.now(datetime.timezone.utc).isoformat()
t0=time.monotonic()
record={'schema':1,'unit':'UNIT7_PAX_UTILS_ORIGINAL_SOURCE_ARCHIVE_HOSTED_R1','startedUTC':started,'argv':argv,'cwd':str(work),'environment':env,'expectedCommit':expectedHead,'collectorSHA256':expectedSource,'planSHA256':expectedPlan,'rootReviewSHA256':'716b6c3297dd2f0d7c20647c277c5177396f25bcc1e9ad1848813d9ac671944a','outerProcessDeadlineSeconds':600,'terminationGraceSeconds':10,'killGraceSeconds':5,'retryCount':0,'actions':[]}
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
