import pathlib,json,subprocess,os,time,datetime,hashlib,signal,resource
root=pathlib.Path(__file__).resolve().parents[1]
evidence=root/'evidence';plan=json.loads((evidence/'COMMAND-MANIFEST.json').read_text());manifest=json.loads((evidence/'SOURCE-MANIFEST.json').read_text())
assert not (evidence/'RESULT.json').exists()
env=os.environ.copy();env.update(plan['environment'])
results=[]
def execute(name,command,timeout):
 start=datetime.datetime.now(datetime.timezone.utc).isoformat();clock=time.monotonic();log=evidence/(name+'.log')
 with log.open('wb') as f:
  p=subprocess.Popen(command,cwd=plan['cwd'],env=env,stdout=f,stderr=subprocess.STDOUT,start_new_session=True)
  (evidence/'RUNNING.json').write_text(json.dumps({'step':name,'source':plan['source_commit'],'pid':p.pid,'command':command,'started_at':start},indent=2)+'\n')
  timed_out=False
  try:rc=p.wait(timeout=timeout)
  except subprocess.TimeoutExpired:
   timed_out=True
   if p.poll() is None and os.getpgid(p.pid)==p.pid:os.killpg(p.pid,signal.SIGTERM)
   try:rc=p.wait(timeout=5)
   except subprocess.TimeoutExpired:
    if p.poll() is None and os.getpgid(p.pid)==p.pid:os.killpg(p.pid,signal.SIGKILL)
    rc=p.wait()
 b=log.read_bytes();result={'step':name,'command':command,'started_at':start,'finished_at':datetime.datetime.now(datetime.timezone.utc).isoformat(),'returncode':rc,'timed_out':timed_out,'seconds':time.monotonic()-clock,'log':log.name,'bytes':len(b),'sha256':hashlib.sha256(b).hexdigest()}
 results.append(result);(evidence/'STEP-RESULTS.json').write_text(json.dumps(results,indent=2)+'\n')
execute('ui-target-typecheck',plan['ui_typecheck'],240)
for i,c in enumerate(plan['swift_syntax']):execute('syntax-'+str(i+1),c,45)
for i,c in enumerate(plan['localization_compile']):execute('localization-'+str(i+1),c,45)
unchanged=all(hashlib.sha256((pathlib.Path(plan['cwd'])/r['path']).read_bytes()).hexdigest()==r['sha256'] for r in manifest['files'])
outputs=[{'path':str(p.relative_to(root)),'bytes':p.stat().st_size,'sha256':hashlib.sha256(p.read_bytes()).hexdigest()} for p in sorted((root/'LocalizationCompiled').rglob('*')) if p.is_file()]
result={'source_commit':plan['source_commit'],'source_tree':manifest['source_tree'],'source_files_verified':len(manifest['files']),'source_unchanged':unchanged,'actual_ui_target_member_count':plan['source_count'],'results':results,'localized_outputs':outputs,'child_max_rss_bytes':resource.getrusage(resource.RUSAGE_CHILDREN).ru_maxrss,'scope':plan['scope'],'app_build':'NOT_RUN','ui_execution':'NOT_RUN','simulator_or_device':'NOT_RUN','signed_distribution':'NOT_RUN','all_commands_passed':all(x['returncode']==0 and not x['timed_out'] for x in results) and unchanged}
(evidence/'RESULT.json').write_text(json.dumps(result,indent=2)+'\n')
print(json.dumps(result))
raise SystemExit(0 if result['all_commands_passed'] else 1)
