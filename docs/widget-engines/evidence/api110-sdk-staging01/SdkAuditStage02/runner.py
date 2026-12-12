import datetime,hashlib,json,os,pathlib,signal,subprocess,time
root=pathlib.Path('/mnt/development/projects/shortcuts-api110-sdk-stage-20261211-0750-3be487f3');repo=root/'repo';e=root/'Evidence/SdkAuditStage02';sdk=root/'staged-sdk01'
assert not e.exists() and not sdk.exists();e.mkdir(mode=0o700)
assert json.loads((root/'Evidence/PreparationValidationRedGreen01/PostVerification01/RESULT.json').read_bytes())['status']=='PASS_ORIGINAL_POST_REGRESSION_GRAPH_VERIFY'
assert subprocess.run(['/usr/bin/git','-C',str(repo),'rev-parse','HEAD'],capture_output=True,text=True,check=True).stdout.strip()=='2aae6add681965db0d03fed5c6da608e669ffa13'
assert hashlib.sha256((repo/'Scripts/Expo/node_modules/.hanlin-miniapp-install.json').read_bytes()).hexdigest()=='637635a1d94bb2073f64fb21bdcbb679e85fa95938bf7c9cc4f02fc457b3648e'
expected=json.loads("[{\"path\":\"Scripts/MiniApps/scriptwidget/original-api.d.ts\",\"bytes\":70881,\"sha256\":\"bb3704a063f905dd5b73202181ce8068be4539303aec7e8f1a22f537a79affe1\",\"gitBlob\":\"70bda2655831ca38ccc700cf7a02babb178194cb\"},{\"path\":\"Scripts/MiniApps/scriptwidget/native-api.json\",\"bytes\":101587,\"sha256\":\"4910ef5d75ae9253d120276a5cffd6453a964b51b9bd46fb6af2d6b476391353\",\"gitBlob\":\"f13b18f4830a802cacb5e261c8ff958fda8fd5e6\"},{\"path\":\"Scripts/MiniApps/scriptwidget/widget-manifest.d.ts\",\"bytes\":2616,\"sha256\":\"17b4d863d29b55f47e7caff0854363de4a27a7122d5e3e845048382685b36a42\",\"gitBlob\":\"20aaab30b1d159b4064201ad5ba2c47488ca0000\"},{\"path\":\"Scripts/MiniApps/scriptwidget/widget-manifest.schema.json\",\"bytes\":16073,\"sha256\":\"332b4aa376ed3f212e4d8bbb2bd83f1bb6d40167270f0e66f137745a1cfc074b\",\"gitBlob\":\"9564aae30277b52138363d0680eb80db3d3a1135\"}]")
def alloc():
 for attempt in range(7):
  p=subprocess.run(['/usr/bin/du','-sk',str(root)],capture_output=True,text=True,timeout=12)
  if p.returncode==0:return int(p.stdout.split()[0])*1024
  lines=[s for s in p.stderr.splitlines() if s]
  assert lines and all('No such file or directory' in s and str(root) in s for s in lines),p.stderr
  if attempt==6:raise RuntimeError('Owned staging rename remained unstable after bounded remeasurement')
  time.sleep(.1)
def free():s=os.statvfs(root);return s.f_bavail*s.f_frsize
def rssgroup(pgid):
 total=0;pids=[]
 for entry in pathlib.Path('/proc').iterdir():
  if not entry.name.isdigit():continue
  try:
   s=(entry/'stat').read_text();f=s[s.rfind(')')+2:].split()
   if int(f[2])==pgid:total+=int(f[21])*os.sysconf('SC_PAGE_SIZE');pids.append(int(entry.name))
  except (FileNotFoundError,PermissionError,ValueError):pass
 return total,pids
def gb(b):return hashlib.sha1(b'blob '+str(len(b)).encode()+b'\0'+b).hexdigest()
prior=root/'Evidence/SdkAuditStage01';assert prior.exists() and list(prior.iterdir())==[]
(prior/'ENTRY-REFUSAL.json').write_text(json.dumps({'status':'NOT_ADMITTED_BEFORE_PRODUCERS','actualJob':'job_8ce68bfe54a8','adoptedSource':'2aae6add681965db0d03fed5c6da608e669ffa13','failedAssertion':'free > 1GiB + original prospective256MiB','exactAtEntryFree':'NOT_CAPTURED','producerCommandsStarted':0,'scope':'Root resource admission, not product FAIL; originalfailedtransport retained'},indent=2)+'\n')
(e/'ADMISSION-BASIS.json').write_text(json.dumps({'originalFreeFloorBytes':1073741824,'prospectiveNewBudgetBytes':67108864,'measuredLogicalUpperBoundBeforeJSONLogs':29009507,'roundedKnownFilesBytes':29896704,'remainingNewMarginBytes':37212160,'stage':'original62e40 --engines=scriptwidget, one stagingtree/rename, no installer/archive','retiredOnlyReproducibleNpmContentBytes':187543552,'noOriginalProductGuardChanged':True},indent=2)+'\n')
baseline=alloc();floor=1024**3;newBudget=64*1024**2;rssBudget=1536*1024**2
assert free()>floor+newBudget
env=os.environ.copy();env['npm_config_cache']=str(root/'npm-cache');env['TMPDIR']=str(root/'tmp');env['GIT_TERMINAL_PROMPT']='0';env.pop('HANLIN_AUTHORING_TYPESCRIPT',None)
node='/usr/local/bin/node';python='/usr/bin/python3'
commands=[
 ('candidate-original-types-check',[node,'Scripts/Expo/prepare-types.mjs','--check'],90),
 ('original-sdk-audit-write',[node,'Scripts/Audit/audit-miniapp-sdk.mjs','--write'],60),
 ('original-sdk-audit-check',[node,'Scripts/Audit/audit-miniapp-sdk.mjs','--check'],60),
 ('original-reachability-generate',[python,'Scripts/Audit/audit_miniapp_reachability.py'],60),
 ('original-reachability-check',[python,'Scripts/Audit/audit_miniapp_reachability.py','--check'],60),
 ('original-sdk-stage',[node,'Scripts/MiniApps/stage-sdk.mjs','--repository='+str(repo),'--output='+str(sdk),'--engines=scriptwidget'],120),
 ('original-public-sdk-discovery',[node,'Scripts/MiniApps/miniapp.mjs','sdk','--sdk',str(sdk),'--engine','scriptwidget','--report',str(e/'Consumer/sdk-engine.json')],30)]
for i,resource in enumerate(['scriptwidget/native-api.json','scriptwidget/original-api.d.ts','scriptwidget/widget-manifest.d.ts','scriptwidget/widget-manifest.schema.json']):
 commands.append(('original-public-resource-'+str(i+1),[node,'Scripts/MiniApps/miniapp.mjs','sdk','--sdk',str(sdk),'--engine','scriptwidget','--resource',resource,'--report',str(e/('Consumer/resource-'+str(i+1)+'.json'))],30))
result={'status':'RUNNING','root':str(root),'head':'2aae6add681965db0d03fed5c6da608e669ffa13','startedAt':datetime.datetime.now(datetime.timezone.utc).isoformat(),'admission':{'freeBefore':free(),'ownedBaseline':baseline,'newOwnedByteBudget':newBudget,'freeFloor':floor,'ownRSSBudget':rssBudget,'wholeSeconds':480},'steps':[],'nativeTests':'NOT_RUN','fullRuntimeHost':'NOT_RUN_ONLY_ORIGINAL_SDK_PRODUCERS'};active=None;start=time.monotonic()
try:
 for index,(name,argv,deadline) in enumerate(commands):
  outp=e/(str(index+1).zfill(2)+'-'+name+'-stdout.log');errp=e/(str(index+1).zfill(2)+'-'+name+'-stderr.log')
  with outp.open('xb') as fo,errp.open('xb') as fe:
   active=subprocess.Popen(argv,cwd=repo,env=env,stdout=fo,stderr=fe,start_new_session=True);t=time.monotonic();peak=0;known=set();samples=[];reason=None;last=0
   (e/'ACTIVE.json').write_text(json.dumps({'name':name,'pid':active.pid,'pgid':active.pid,'argv':argv,'startedAt':datetime.datetime.now(datetime.timezone.utc).isoformat()},indent=2)+'\n')
   while active.poll() is None:
    now=time.monotonic();rss,pids=rssgroup(active.pid);peak=max(peak,rss);known.update(pids);f=free();owned=None
    if now-last>=8:owned=alloc();last=now
    samples.append({'elapsed':now-t,'rss':rss,'pids':pids,'free':f,'owned':owned})
    if now-t>deadline or now-start>480:reason='deadline'
    elif f<floor:reason='host_free_floor'
    elif rss>rssBudget:reason='own_rss_budget'
    elif owned is not None and owned-baseline>newBudget:reason='own_new_bytes_budget'
    if reason:
     os.killpg(active.pid,signal.SIGTERM)
     try:active.wait(timeout=3)
     except subprocess.TimeoutExpired:os.killpg(active.pid,signal.SIGKILL);active.wait(timeout=2)
     break
    time.sleep(.5)
   code=active.wait(timeout=3);pid=active.pid
  try:os.killpg(pid,0);absent=False
  except ProcessLookupError:absent=True
  rec={'name':name,'argv':argv,'pid':pid,'pgid':pid,'exitCode':code,'seconds':time.monotonic()-t,'resourceStop':reason,'processGroupAbsent':absent,'knownPIDs':sorted(known),'peakAggregateOwnRSS':peak,'stdoutBytes':outp.stat().st_size,'stderrBytes':errp.stat().st_size,'stdoutTail':outp.read_text(errors='replace')[-1200:],'stderrTail':errp.read_text(errors='replace')[-5000:]}
  result['steps'].append(rec);(e/(str(index+1).zfill(2)+'-SAMPLES.json')).write_text(json.dumps(samples,indent=2)+'\n');active=None
  assert code==0 and reason is None and absent,rec
  assert alloc()-baseline<=newBudget and free()>=floor
 allowed={'Packages/HanlinExpoUI/src/modifiers.ts','docs/miniapp-sdk/source-inventory.json','docs/miniapp-sdk/MANIFEST_REFERENCE.md','docs/miniapp-sdk/extension-reachability.json','docs/miniapp-sdk/extension-reachability.md'}
 p=subprocess.run(['/usr/bin/git','-C',str(repo),'diff','--name-only','-z'],capture_output=True,timeout=10);assert p.returncode==0,p.stderr;changed=[x for x in p.stdout.decode().split('\0') if x];assert set(changed)<=allowed,changed
 generated=[]
 for path in sorted(allowed):
  q=repo/path
  if q.is_file():
   b=q.read_bytes();generated.append({'path':path,'bytes':len(b),'gitBlob':gb(b),'sha256':hashlib.sha256(b).hexdigest(),'changed':path in changed})
 staged=[]
 for x in expected:
  rel='scriptwidget/'+pathlib.PurePosixPath(x['path']).name;p=sdk/rel;b=p.read_bytes()
  assert len(b)==x['bytes'] and gb(b)==x['gitBlob'] and hashlib.sha256(b).hexdigest()==x['sha256'],rel
  assert (repo/x['path']).read_bytes()==b
  staged.append({'path':rel,'bytes':len(b),'gitBlob':gb(b),'sha256':hashlib.sha256(b).hexdigest(),'matchesActualTestedGeneratorBytes':True})
 desc=sdk/'miniapp-sdk.json';assert desc.is_file();db=desc.read_bytes();dv=json.loads(db)
 receipt=repo/'Scripts/Expo/node_modules/.hanlin-miniapp-install.json';rb=receipt.read_bytes();(e/'ORIGINAL-TOOLING-RECEIPT-AFTER.json').write_bytes(rb)
 result.update(status='PASS_ORIGINAL_AUDIT_REACHABILITY_STAGE_AND_PUBLIC_CONSUMER',trackedChangedPaths=changed,generatedDocsAndModifier=generated,stagedOutputs=staged,sdkDescriptor={'path':str(desc),'bytes':len(db),'sha256':hashlib.sha256(db).hexdigest(),'gitBlob':gb(db),'keys':list(dv.keys())},newOwnedBytes=alloc()-baseline,remainingFree=free(),testSuiteReplay=False)
except BaseException as exc:result.update(status='FAIL',error={'type':type(exc).__name__,'message':str(exc)[:7000]})
finally:
 if active is not None and active.poll() is None:
  os.killpg(active.pid,signal.SIGTERM)
  try:active.wait(timeout=3)
  except subprocess.TimeoutExpired:os.killpg(active.pid,signal.SIGKILL);active.wait(timeout=2)
 result['finishedAt']=datetime.datetime.now(datetime.timezone.utc).isoformat();result['seconds']=time.monotonic()-start;result['freeAfter']=free();(e/'RESULT.json').write_text(json.dumps(result,indent=2)+'\n');(e/'runner.py').write_bytes(pathlib.Path(__file__).read_bytes())
print(json.dumps(result,ensure_ascii=False))
