import pathlib,subprocess,hashlib,json,datetime,os,signal,time,shutil,sys
work=pathlib.Path('/Users/m1/builds/hanlin-linux-netbase-raw-source-ff770f81')
source=work/'docs/runtime/linux/netbase-raw-text-source-20261209/netbase-services/collect_raw_text.py'
plan=source.parent/'plan.json'
expectedHead='d51797c9192d1f07e8723fa82b84cd623ffebdd2'
expectedSource='2f7b7b256b7c455bf046b5638bc3d6aa4723f66ac79ffcb544c8e17502e7d1ef'
expectedPlan='e558ce17ab07dace3679fbf64fa10b1c1e01244f3c4241d04123dcf7161f591a'
output=pathlib.Path('/Users/m1/builds/hanlin-linux-netbase-services-raw-text-ff770f81-r1')
outer=pathlib.Path('/Users/m1/builds/hanlin-linux-netbase-services-raw-text-dispatch-ff770f81')
review=pathlib.Path('/Users/m1/builds/hanlin-linux-netbase-raw-source-review-ff770f81/closed/netbase-raw-source-review.json')
delta=review.parent/'/Users/m1/builds/hanlin-linux-netbase-raw-source-ff770f81/docs/runtime/linux/netbase-raw-text-source-20261209/netbase-services/collector-delta.patch'
assert hashlib.sha256(source.read_bytes()).hexdigest()==expectedSource
assert hashlib.sha256(plan.read_bytes()).hexdigest()==expectedPlan
assert hashlib.sha256(review.read_bytes()).hexdigest()=='65bb7ae555245694bc8af4031b46d332926fd932e60c4fa1ea0ce49a56ec4be4'
assert hashlib.sha256(delta.read_bytes()).hexdigest()=='250dd72ae21c2e6c94defc856666cc3b86a2a8d6a9b3f6e5113ecb60e7a86e39'
assert subprocess.check_output(['git','rev-parse','HEAD'],cwd=work,text=True).strip()==expectedHead
assert not subprocess.check_output(['git','status','--porcelain'],cwd=work).strip()
assert not output.exists() and not output.is_symlink()
assert not outer.exists()
os.umask(0o077)
outer.mkdir(mode=0o700)
(outer/'tmp').mkdir()
(outer/'.storage-pin').write_text('conv-ff770f81be75451e8b0afb40f1d7e7da original netbase-services raw-text source custody; root owns archival\n')
shutil.copyfile(review,outer/'root-review.json')
shutil.copyfile(delta,outer/'source-delta.patch')
(outer/'dispatch.py').write_bytes(pathlib.Path(__file__).read_bytes())
env={'PATH':'/usr/bin:/bin:/usr/sbin:/sbin','LANG':'C','LC_ALL':'C','PYTHONDONTWRITEBYTECODE':'1','PYTHONNOUSERSITE':'1','GIT_CONFIG_NOSYSTEM':'1','GIT_CONFIG_GLOBAL':'/dev/null','GIT_TERMINAL_PROMPT':'0','TMPDIR':str(outer/'tmp')}
argv=['/usr/bin/nice','-n','19','/Applications/Xcode.app/Contents/Developer/usr/bin/python3',str(source),'--execute-authorized-once','--expected-commit',expectedHead,'--expected-plan-sha256',expectedPlan]
started=datetime.datetime.now(datetime.timezone.utc).isoformat()
t0=time.monotonic()
record={'schema':1,'unit':'NETBASE_SERVICES_ORIGINAL_RAW_TEXT','startedUTC':started,'argv':argv,'cwd':str(work),'environment':env,'expectedCommit':expectedHead,'collectorSHA256':expectedSource,'planSHA256':expectedPlan,'rootReviewSHA256':'65bb7ae555245694bc8af4031b46d332926fd932e60c4fa1ea0ce49a56ec4be4','outerProcessDeadlineSeconds':600,'terminationGraceSeconds':10,'killGraceSeconds':5,'retryCount':0,'actions':[]}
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
