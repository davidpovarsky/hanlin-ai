import datetime,hashlib,json,os,pathlib,re,signal,stat,subprocess,time
root=pathlib.Path('/mnt/development/projects/shortcuts-api110-original-suites-20261211-0736-3be487f3');e=root/'Evidence';source=root/'source';phase=e/'Completion02';assert not phase.exists();phase.mkdir(mode=0o700)
old=json.loads((e/'RESULT.json').read_bytes());rows=json.loads((e/'EFFECTIVE-INPUTS.json').read_bytes());before=json.loads((e/'DEPENDENCIES-BEFORE.json').read_bytes());assert old['status']=='FAIL' and len(old['steps'])==1 and old['steps'][0]['exitCode']==0 and old['steps'][0]['processGroupAbsent']
def h(b):return hashlib.sha256(b).hexdigest()
def gb(b):return hashlib.sha1(b'blob '+str(len(b)).encode()+b'\0'+b).hexdigest()
def snapshot(r):
 p=pathlib.Path(r['path']);s=p.stat();b=p.read_bytes();assert p.is_file() and not p.is_symlink() and len(b)==r['bytes'] and h(b)==r['sha256']
 return {'path':str(p),'bytes':len(b),'sha256':h(b),'mode':oct(stat.S_IMODE(s.st_mode)),'uid':s.st_uid,'inode':s.st_ino,'device':s.st_dev,'nlink':s.st_nlink,'mtimeNs':s.st_mtime_ns}
def checks():
 assert [snapshot(r) for r in before]==before
 assert all(gb((source/r['path']).read_bytes())==r['gitBlob'] for r in rows)
 assert {str(p.relative_to(source)) for p in source.rglob('*') if p.is_file()}=={r['path'] for r in rows}
checks()
def parse(b):
 s=re.sub(r'\x1b\[[0-?]*[ -/]*[@-~]','',b.decode())
 counts={m.group(1):m.group(2) for m in re.finditer(r'^(?:#|ℹ) (tests|suites|pass|fail|cancelled|skipped|todo|duration_ms) (.+)$',s,re.M)}
 top=[re.sub(r' \([0-9.]+ms\)$','',l[2:]) for l in s.splitlines() if l.startswith('✔ ')]
 return counts,top
first=(e/'suite1-stdout.tap').read_bytes();firstcounts,firstnames=parse(first)
assert firstcounts['tests']=='33' and firstcounts['pass']=='33' and firstcounts['fail']=='0' and firstcounts['cancelled']=='0' and firstcounts['skipped']=='0' and len(firstnames)==19
firstrec={**old['steps'][0],'summary':firstcounts,'topLevelTests':firstnames}
result={'status':'RUNNING','root':str(root),'startedAt':datetime.datetime.now(datetime.timezone.utc).isoformat(),'sourceCommit':old['sourceCommit'],'suiteClosureGit':old['suiteClosureGit'],'actualGenerationReceipt':old['actualGenerationReceipt'],'toolchain':old['toolchain'],'dependencyFiles':len(before),'inputs':{'files':len(rows),'bytes':sum(r['bytes'] for r in rows)},'priorCollectorFailure':{'resultSHA256':h((e/'RESULT.json').read_bytes()),'reason':'Original service command exited0 with33PASS. Outer collector expected TAP summaries but genuineNode24 emitted default spec reporter. Original RESULT retained unchanged; no source/test/CLI rerun or weakening. This completion parser reads the actual spec summary and resumes only pending original manifest suite.'},'steps':[firstrec]};active=None
env=os.environ.copy();env['HANLIN_AUTHORING_TYPESCRIPT']=old['compilerPath'];env['HANLIN_AUTHORING_TMP']=str(root/'tmp');env['TMPDIR']=str(root/'tmp')
try:
 argv=['/usr/local/bin/node','--test','Scripts/MiniApps/Tests/scriptwidget-manifest.test.mjs'];start=time.monotonic();active=subprocess.Popen(argv,cwd=source,env=env,stdout=subprocess.PIPE,stderr=subprocess.PIPE,start_new_session=True);timed=False;actions=[]
 try:out,err=active.communicate(timeout=120)
 except subprocess.TimeoutExpired:
  timed=True;os.killpg(active.pid,signal.SIGTERM);actions.append('TERM_OWN_GROUP')
  try:out,err=active.communicate(timeout=3)
  except subprocess.TimeoutExpired:os.killpg(active.pid,signal.SIGKILL);actions.append('KILL_OWN_GROUP');out,err=active.communicate(timeout=2)
 try:os.killpg(active.pid,0);absent=False
 except ProcessLookupError:absent=True
 counts,names=parse(out);rec={'argv':argv,'pid':active.pid,'pgid':active.pid,'exitCode':active.returncode,'seconds':time.monotonic()-start,'timedOut':timed,'actions':actions,'processGroupAbsent':absent,'summary':counts,'topLevelTests':names,'stdoutBytes':len(out),'stderrBytes':len(err),'stdoutSHA256':h(out),'stderrSHA256':h(err),'stderrExcerpt':err.decode(errors='replace')[-3000:],'failureExcerpt':'\n'.join([l for l in out.decode(errors='replace').splitlines() if re.search(r'not ok|error:|expected:|actual:|✖',l)])[-5000:]};active=None
 (phase/'manifest-stdout.log').write_bytes(out);(phase/'manifest-stderr.log').write_bytes(err);result['steps'].append(rec)
 assert rec['exitCode']==0 and not timed and absent,rec
 assert counts['fail']=='0' and counts['cancelled']=='0' and counts['skipped']=='0' and counts['pass']==counts['tests'] and len(names)==12,rec
 checks()
 result.update(status='PASS_ORIGINAL_SERVICE_AND_MANIFEST_SUITES',topLevelTests=31,actualNodeTestCases=int(firstcounts['tests'])+int(counts['tests']),immutableInputsUnchanged=True,toolchainBytesAndPhysicalIdentitiesUnchanged=True,tempRemainingFiles=[str(p.relative_to(root/'tmp')) for p in (root/'tmp').rglob('*') if p.is_file()])
except BaseException as exc:result.update(status='FAIL',error={'type':type(exc).__name__,'message':str(exc)[:6000]})
finally:
 if active is not None and active.poll() is None:
  os.killpg(active.pid,signal.SIGTERM)
  try:active.communicate(timeout=3)
  except subprocess.TimeoutExpired:os.killpg(active.pid,signal.SIGKILL);active.communicate(timeout=2)
 result['finishedAt']=datetime.datetime.now(datetime.timezone.utc).isoformat();(phase/'RESULT.json').write_text(json.dumps(result,indent=2)+'\n');(phase/'runner.py').write_bytes(pathlib.Path(__file__).read_bytes())
print(json.dumps(result,ensure_ascii=False))
