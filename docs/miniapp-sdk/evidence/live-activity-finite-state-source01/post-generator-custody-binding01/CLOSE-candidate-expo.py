import os,json,pathlib,hashlib,datetime,time,stat,subprocess,sys
E=pathlib.Path('/mnt/development/projects/evidence/hanlin-fullhost-response-native-3be487f3/live-activity-finite-state-source01')
W=pathlib.Path('/mnt/development/projects/worktrees/hanlin-live-activity-finite-state-3be487f3')
phase="candidate-expo"
D=E/('actual-'+phase+'01')
sha=lambda p:hashlib.sha256(p.read_bytes()).hexdigest()
raw=json.loads((D/'RESULT.json').read_bytes())
provider=json.loads((D/'PROVIDER-TERMINAL.json').read_bytes())
assert provider['ok'] and provider['job']['status']=='succeeded' and provider['job']['exit_code']==0
assert json.loads(provider['job']['output'])['result']==raw
assert json.loads(provider['job']['output'])['resultSHA256']==sha(D/'RESULT.json')
assert sha(D/'stdout.log')==raw['stdoutSHA256'] and sha(D/'stderr.log')==raw['stderrSHA256']
setup=json.loads((E/'EXECUTION-INPUTS-POST-GENERATOR.json').read_bytes())
freeze=json.loads((E/"EXPO-CANDIDATE-SOURCE-FREEZE.json").read_bytes())
observations=[]
for i in range(2):
 pid=raw['pid'];assert raw['pgid']==pid
 closure={}
 for k,f in [('pid',lambda:os.kill(pid,0)),('pgid',lambda:os.killpg(pid,0))]:
  try:f();closure[k]='PRESENT'
  except ProcessLookupError:closure[k]='ESRCH'
  except PermissionError:closure[k]='EPERM'
 identities=[]
 for row in freeze['rows']:
  p=W/row['path'];s=p.lstat();assert stat.S_ISREG(s.st_mode)
  now={'path':row['path'],'bytes':s.st_size,'sha256':sha(p),'mode':oct(stat.S_IMODE(s.st_mode)),'uid':s.st_uid,'nlink':s.st_nlink,'inode':s.st_ino,'device':s.st_dev,'mtimeNs':s.st_mtime_ns}
  assert now==row,(row['path'],now,row);identities.append(now)
 for cohort in ('dependencyInputs','ownMetadata','protected'):
  for row in setup[cohort]:
   p=pathlib.Path(row['path']);s=p.lstat();assert stat.S_ISREG(s.st_mode)
   now={'path':str(p),'bytes':s.st_size,'sha256':sha(p),'mode':oct(stat.S_IMODE(s.st_mode)),'uid':s.st_uid,'nlink':s.st_nlink,'inode':s.st_ino,'device':s.st_dev,'mtimeNs':s.st_mtime_ns}
   assert now==row,(str(p),now,row);identities.append(now)
 for row in setup['dependencyLinks']:
  p=pathlib.Path(row['path']);s=p.lstat()
  assert p.is_symlink() and os.readlink(p)==row['target'] and str(p.resolve())==row['canonical']
  assert s.st_ino==row['inode'] and s.st_mtime_ns==row['mtimeNs']
 observations.append({'atUTC':datetime.datetime.now(datetime.timezone.utc).isoformat(),'pid':pid,'pgid':raw['pgid'],'closure':closure,'all196IdentitiesExact':True,'identitiesSHA256':hashlib.sha256(json.dumps(identities,sort_keys=True,separators=(',',':')).encode()).hexdigest(),'dependencyLinksExact':2})
 assert closure=={'pid':'ESRCH','pgid':'ESRCH'},closure
 if i==0:time.sleep(.25)
cmd=['/usr/bin/git','-c','core.packedGitWindowSize=8m','-c','core.packedGitLimit=16m','-c','core.preloadIndex=false','-c','index.threads=1','-C',str(W),'status','--porcelain=v1','--untracked-files=all']
p=subprocess.run(cmd,capture_output=True,text=True,timeout=15,env=dict(os.environ,GIT_OPTIONAL_LOCKS='0'))
assert p.returncode==0,p.stderr
expected=" M AI_HLY/Downstream/RuntimeCore/Node/Host/workspace-types.mjs\n M Packages/HanlinExpoUI/src/host-services.ts\n M Packages/HanlinNativeScriptRuntime/Sources/HanlinNativeScriptRuntime/Resources/NativeScriptSharedRuntime/@hanlin/host-services/apple-services.d.ts\n M Packages/HanlinNativeScriptRuntime/Sources/HanlinNativeScriptRuntime/Resources/NativeScriptSharedRuntime/@hanlin/host-services/apple-services.mjs\n M Packages/HanlinNativeScriptRuntime/Sources/HanlinNativeScriptRuntime/Resources/NativeScriptSharedRuntime/@hanlin/host-services/index.d.ts\n M Packages/HanlinNativeScriptRuntime/Sources/HanlinNativeScriptRuntime/Resources/NativeScriptSharedRuntime/@hanlin/host-services/index.mjs\n M Packages/HanlinNativeScriptRuntime/Sources/HanlinNativeScriptRuntime/Resources/NativeScriptSharedRuntime/@hanlin/host-services/miniapp-assistant.d.ts\n M Packages/HanlinNativeScriptRuntime/Sources/HanlinNativeScriptRuntime/Resources/NativeScriptSharedRuntime/@hanlin/host-services/miniapp-assistant.mjs\n M Packages/HanlinNativeScriptRuntime/Sources/HanlinNativeScriptRuntime/Resources/NativeScriptSharedRuntime/@hanlin/host-services/system-surfaces.d.ts\n M Packages/HanlinNativeScriptRuntime/Sources/HanlinNativeScriptRuntime/Resources/NativeScriptSharedRuntime/@hanlin/host-services/system-surfaces.mjs\n M Scripts/Expo/Tests/host-services.test.mjs\n M Scripts/NativeScript/Tests/live-activities.test.mjs\n M Scripts/NativeScript/host-services.ts\n"
assert p.stdout==expected,p.stdout
out={'phase':phase,'atUTC':datetime.datetime.now(datetime.timezone.utc).isoformat(),'providerJob':provider['job']['id'],'providerSHA256':sha(D/'PROVIDER-TERMINAL.json'),'resultSHA256':sha(D/'RESULT.json'),'commandExit':raw['exit'],'timedOut':raw['timedOut'],'signals':raw['signals'],'observations':observations,'sourceRows':40,'dependencyRows':144,'ownedMetadataRows':6,'retainedRows':6,'knownProcessClosureOnly':True,'status':p.stdout,'native':'NOT_RUN'}
b=(json.dumps(out,indent=2)+'\n').encode();fd=os.open(D/'PAIRED-CLOSURE.json',os.O_WRONLY|os.O_CREAT|os.O_EXCL,0o644)
with os.fdopen(fd,'wb') as f:f.write(b)
print(json.dumps({'path':str(D/'PAIRED-CLOSURE.json'),'bytes':len(b),'sha256':hashlib.sha256(b).hexdigest(),'result':out}))
