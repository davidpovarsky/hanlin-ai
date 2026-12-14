import pathlib,subprocess,hashlib,json,datetime,os,signal,time,shutil,sys
work=pathlib.Path('/Users/m1/builds/hanlin-linux-netbase-raw-source-ff770f81')
source=work/'docs/runtime/linux/netbase-raw-text-source-20261209/netbase-protocols/collect_raw_text.py'
plan=source.parent/'plan.json'
expectedHead='d51797c9192d1f07e8723fa82b84cd623ffebdd2'
expectedSource='ad570279beecc4cea11717ef456e78fb159bc3ac8ba488eadfbd9084cbd45a7f'
expectedPlan='6181e2b0b9974a5418c15eac3f361d73b82ec143565abe7287c06499f85c49a2'
output=pathlib.Path('/Users/m1/builds/hanlin-linux-netbase-protocols-raw-text-ff770f81-r1')
outer=pathlib.Path('/Users/m1/builds/hanlin-linux-netbase-protocols-raw-text-dispatch-ff770f81')
review=pathlib.Path('/Users/m1/builds/hanlin-linux-netbase-raw-source-review-ff770f81/closed/netbase-raw-source-review.json')
delta=review.parent/'/Users/m1/builds/hanlin-linux-netbase-raw-source-ff770f81/docs/runtime/linux/netbase-raw-text-source-20261209/netbase-protocols/collector-delta.patch'
assert hashlib.sha256(source.read_bytes()).hexdigest()==expectedSource
assert hashlib.sha256(plan.read_bytes()).hexdigest()==expectedPlan
assert hashlib.sha256(review.read_bytes()).hexdigest()=='65bb7ae555245694bc8af4031b46d332926fd932e60c4fa1ea0ce49a56ec4be4'
assert hashlib.sha256(delta.read_bytes()).hexdigest()=='ff7df95f6df37480e8304998410f959ba16d0497b3f3519c732c706f13b4efa0'
assert subprocess.check_output(['git','rev-parse','HEAD'],cwd=work,text=True).strip()==expectedHead
assert not subprocess.check_output(['git','status','--porcelain'],cwd=work).strip()
assert not output.exists() and not output.is_symlink()
assert not outer.exists()
os.umask(0o077)
outer.mkdir(mode=0o700)
(outer/'tmp').mkdir()
(outer/'.storage-pin').write_text('conv-ff770f81be75451e8b0afb40f1d7e7da original netbase-protocols raw-text source custody; root owns archival\n')
shutil.copyfile(review,outer/'root-review.json')
shutil.copyfile(delta,outer/'source-delta.patch')
(outer/'dispatch.py').write_bytes(pathlib.Path(__file__).read_bytes())
env={'PATH':'/usr/bin:/bin:/usr/sbin:/sbin','LANG':'C','LC_ALL':'C','PYTHONDONTWRITEBYTECODE':'1','PYTHONNOUSERSITE':'1','GIT_CONFIG_NOSYSTEM':'1','GIT_CONFIG_GLOBAL':'/dev/null','GIT_TERMINAL_PROMPT':'0','TMPDIR':str(outer/'tmp')}
argv=['/usr/bin/nice','-n','19','/Applications/Xcode.app/Contents/Developer/usr/bin/python3',str(source),'--execute-authorized-once','--expected-commit',expectedHead,'--expected-plan-sha256',expectedPlan]
started=datetime.datetime.now(datetime.timezone.utc).isoformat()
t0=time.monotonic()
record={'schema':1,'unit':'NETBASE_PROTOCOLS_ORIGINAL_RAW_TEXT','startedUTC':started,'argv':argv,'cwd':str(work),'environment':env,'expectedCommit':expectedHead,'collectorSHA256':expectedSource,'planSHA256':expectedPlan,'rootReviewSHA256':'65bb7ae555245694bc8af4031b46d332926fd932e60c4fa1ea0ce49a56ec4be4','outerProcessDeadlineSeconds':600,'terminationGraceSeconds':10,'killGraceSeconds':5,'retryCount':0,'actions':[]}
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
