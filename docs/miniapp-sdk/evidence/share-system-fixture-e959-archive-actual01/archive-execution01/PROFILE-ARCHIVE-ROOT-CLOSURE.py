import pathlib,hashlib,json,os,stat,time,datetime,tarfile,re
R=pathlib.Path('/Users/m1/builds/shortcuts-share-e959-1f1-3be487f3-archive-retention01')
P=R/'profile-archive01'
def sha(p):
 h=hashlib.sha256()
 with p.open('rb') as f:
  for c in iter(lambda:f.read(65536),b''):h.update(c)
 return h.hexdigest()
raw=(P/'RESULT.json').read_bytes()
assert len(raw)==406812 and hashlib.sha256(raw).hexdigest()=='37071abb24ab9d694b05137c14dbb2c767d44141143c6ab2ecabd3af9acab416'
r=json.loads(raw)
assert r['status']=='ENCRYPTED_PUT_GET_AND_1204_TAR_MEMBERS_VERIFIED' and r['nativeTestsExecuted']==0 and r['localDeleted'] is False
assert r['peerReserveBytes']==10741612544 and r['currentResourceNotice']=='msg-9e2884566dfb4938a16566708423c63a'
assert sha(P/'controller.py')==r['controllerSHA256']=='a98c014ed6fc30714aeda60b2bfc05e806ad5642b35728947a905f1c10353df0'
mp=R/'profile-inputs01/INPUT-IDENTITIES.json'
assert sha(mp)==r['manifestSHA256']=='1e8d79dd330f96d3134a33a700dbe68547e66cb486f9feb6b03d411aafa7ef2c'
m=json.loads(mp.read_bytes()); selected=[x for x in m['files'] if x['role']=='profile']
assert len(selected)==1204
expected=[{'path':x['archiveMember'],'bytes':x['bytes'],'sha256':x['sha256'],'mode':420} for x in selected]
assert r['verifiedPayloads']==expected and r['verifiedPayloadCount']==r['verifiedTarMembers']==1204
logproof=[]
for c in r['commands']:
 assert c['returncode']==0 and c['finalGroupState']=='ABSENT_ESRCH' and c['signals']==[] and c['cleanupErrors']==[]
 p=P/(c['name']+'.log')
 assert p.stat().st_size==c['logBytes'] and sha(p)==c['logSHA256']
 logproof.append({'name':c['name'],'bytes':c['logBytes'],'sha256':c['logSHA256'],'pid':c['pid'],'pgid':c['pgid']})
assert [x['name'] for x in logproof]==['status','put','get']
source=R/'profile-inputs01/HANLIN-SELECTED-PROFILE.tar.gz'
restored=P/'restored-HANLIN-SELECTED-PROFILE.tar.gz'
for p in [source,restored]:
 assert p.is_file() and not p.is_symlink() and p.stat().st_size==17536936
 assert sha(p)=='9b79d7e17d066fa132dbef83723d2e727c59b59fcd6c5ae19fed588958c0a8d5'
count=0
with tarfile.open(restored,'r:gz') as tf:
 for member,row in zip(tf,selected,strict=True):
  assert member.isfile() and member.name==row['archiveMember'] and member.size==row['bytes']
  assert member.mode==420 and member.uid==member.gid==member.mtime==0 and not member.pax_headers
  stream=tf.extractfile(member);h=hashlib.sha256();size=0
  while True:
   chunk=stream.read(65536)
   if not chunk:break
   h.update(chunk);size+=len(chunk)
  assert size==row['bytes'] and h.hexdigest()==row['sha256']
  count+=1
assert count==1204
pids=[r['pid']]+[c['pid'] for c in r['commands']]
groups=sorted(set([r['pgid']]+[c['pgid'] for c in r['commands']]))
def absent(n,group=False):
 try:os.killpg(n,0) if group else os.kill(n,0)
 except ProcessLookupError:return 'ABSENT_ESRCH'
 except PermissionError:return 'PRESENT_EPERM'
 return 'PRESENT'
observations=[]
for i in range(2):
 obs={'utc':datetime.datetime.now(datetime.timezone.utc).isoformat(),'pids':{str(n):absent(n) for n in pids},'groups':{str(n):absent(n,True) for n in groups}}
 assert all(x=='ABSENT_ESRCH' for x in list(obs['pids'].values())+list(obs['groups'].values()))
 observations.append(obs)
 if not i:time.sleep(.5)
absent_paths=['/Users/m1/builds/shortcuts-share-e959-1f1-3be487f3','/Users/m1/sentinelx/uploads/shortcuts-share-e959-1f1-3be487f3/stage01']
assert all(not os.path.lexists(x) for x in absent_paths)
allocated=R.lstat().st_blocks*512+sum(p.lstat().st_blocks*512 for p in R.rglob('*'))
assert allocated<=67108864
helper=pathlib.Path('/Users/m1/.local/bin/archive-object.py')
assert helper.stat().st_size==5010 and sha(helper)=='349ddeef7939daec47d3685c2537b807cbff24de835ea2d31182d5f70b58defe'
route=[{'line':i,'source':l} for i,l in enumerate(helper.read_text().splitlines(),1) if 'rclone.conf' in l or 'RCLONE_CONFIG' in l or 'dev_archive_crypt' in l or re.match(r'^(CONFIG|REMOTE|RCLONE)\s*=',l)]
print(json.dumps({'status':'ROOT_PROFILE_ENCRYPTED_PUT_GET_FULL1204_AND_KNOWN_PROCESS_CLOSURE_ACCEPTED','rawReceiptSHA256':hashlib.sha256(raw).hexdigest(),'rawReceiptBytes':len(raw),'sourceAndRestoredSHA256':sha(source),'all1204FullPayloadHashesVerified':True,'protectedInputManifestExact':True,'nativeWorkspaceAbsent':True,'nativeStageAbsent':True,'nativeTests':0,'observations':observations,'commands':logproof,'wholeOwnedRootAllocatedBytes':allocated,'helperPath':str(helper),'helperBytes':5010,'helperSHA256':sha(helper),'documentedRouteSourceLines':route},sort_keys=True))
