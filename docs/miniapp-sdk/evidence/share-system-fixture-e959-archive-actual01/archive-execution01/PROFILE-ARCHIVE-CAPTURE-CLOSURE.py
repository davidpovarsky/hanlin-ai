import pathlib,hashlib,json,os,time,datetime,subprocess
D=pathlib.Path('/dev/shm/shortcuts-share-e959-1f1-3be487f3-archive-execution01')
P=pathlib.Path('/dev/shm/shortcuts-share-e959-1f1-3be487f3-relay01/archive-profile-receipt01')
t=json.loads((P/'TERMINAL.json').read_bytes())
assert t['captureComplete'] and t['captureWithinForecast'] and not t['timedOut'] and t['returncode']==0 and not t['captureErrors'] and not t['signalsToDirectChild'] and t['directChildReaped']
for row in t['files']:
 p=pathlib.Path(row['path']);st=p.lstat();b=p.read_bytes()
 assert st.st_size==row['bytes'] and hashlib.sha256(b).hexdigest()==row['sha256'] and st.st_mtime_ns==row['mtimeNS'] and st.st_ino==row['inode'] and st.st_mode&511==row['mode']
raw=(P/'stdout.raw').read_bytes()
assert len(raw)==406812 and hashlib.sha256(raw).hexdigest()=='37071abb24ab9d694b05137c14dbb2c767d44141143c6ab2ecabd3af9acab416'
r=json.loads(raw);m=json.loads(pathlib.Path('/dev/shm/shortcuts-share-e959-1f1-3be487f3-source-archives01/INPUT-IDENTITIES.json').read_bytes())
expected=[{'path':x['archiveMember'],'bytes':x['bytes'],'sha256':x['sha256'],'mode':420} for x in m['files'] if x['role']=='profile']
assert r['verifiedPayloads']==expected and len(expected)==1204
def absent(n,g=False):
 try:os.killpg(n,0) if g else os.kill(n,0)
 except ProcessLookupError:return 'ABSENT_ESRCH'
 except PermissionError:return 'PRESENT_EPERM'
 return 'PRESENT'
obs=[]
for i in range(2):
 v={'utc':datetime.datetime.now(datetime.timezone.utc).isoformat(),'pids':{str(n):absent(n) for n in [t['collectorPID'],t['transportPID']]},'groups':{str(n):absent(n,True) for n in [t['collectorPGID'],t['transportPGID']]}}
 assert all(x=='ABSENT_ESRCH' for x in list(v['pids'].values())+list(v['groups'].values()));obs.append(v)
 if not i:time.sleep(.5)
proof={'status':'ROOT_FULL_PROFILE_RECEIPT_CAPTURE_AND_LOCAL_TRANSPORT_CLOSED','rawReceiptBytes':len(raw),'rawReceiptSHA256':hashlib.sha256(raw).hexdigest(),'all1204SourceManifestRowsExact':True,'observations':obs,'terminalSHA256':hashlib.sha256((P/'TERMINAL.json').read_bytes()).hexdigest()}
for name,b in [('PROFILE-ARCHIVE-RESULT.json',raw),('PROFILE-ARCHIVE-CAPTURE-CLOSURE.json',(json.dumps(proof,indent=2)+'\n').encode())]:
 p=D/name
 if p.exists():assert p.read_bytes()==b
 else:
  with os.fdopen(os.open(p,os.O_WRONLY|os.O_CREAT|os.O_EXCL,0o600),'wb') as f:f.write(b)
 print(json.dumps({'path':str(p),'bytes':len(b),'sha256':hashlib.sha256(b).hexdigest()}))
hb=['python3','/opt/project-heartbeat/heartbeat.py','--project','iTorahShortcutsKit','--run','chat-8ea7f5dc9db845ce8db88a9a3260f32d','--state','working','--conversation-id','conv-3be487f363704f81bcec61339386b15f','--agent-id','agent-d14b8a6f85cc47e1a22c53d1d47477a3','--agent-kind','chatgpt','--stage','Root archive full1204 closure; Source/P Mac1 stage data bindings; Share hosted Get19 acquisition cause and native route','--evidence','Host PUT/GET53 Root1e351; profile job_e118b84effc0 actual0/1204 raw37071 captured406812B; Get19 run48525578689 no runner/0 steps NOT_RUN; Gmail131 SENT1a25f967d5f2b08e verified']
print('HEARTBEAT',subprocess.run(hb,stdout=subprocess.PIPE,stderr=subprocess.STDOUT,text=True,timeout=10).stdout)
print('INBOX',subprocess.run(['python3','/opt/project-heartbeat/agent_inbox.py','list','--agent','agent-d14b8a6f85cc47e1a22c53d1d47477a3','--conversation','conv-3be487f363704f81bcec61339386b15f','--project','iTorahShortcutsKit','--limit','12'],stdout=subprocess.PIPE,stderr=subprocess.STDOUT,text=True,timeout=10).stdout)
