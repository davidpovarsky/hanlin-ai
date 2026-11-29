import pathlib, subprocess, hashlib, json, os, stat, gzip, datetime, time, traceback
H=pathlib.Path('/mnt/development/projects/evidence/hanlin-two-wave-native-20261126/handoff')
R=pathlib.Path('/mnt/development/projects/worktrees/hanlin-ci-1aef1ec1-20261128')
O=H/'widget-state-canonical-count-focused48-96cbec4a-r1'
SOURCE='96cbec4aa6c081c3a9f280fa6c2d60800e65f6c7'
G=['runuser','-u','chatgpt-agent','--','git','-c','gc.auto=0','-c','maintenance.auto=false','-C',str(R)]
sha=lambda b:hashlib.sha256(b).hexdigest()
def git(args):
 p=subprocess.run(G+args,stdout=subprocess.PIPE,stderr=subprocess.PIPE,timeout=15)
 assert p.returncode==0,p.stderr.decode()
 return p.stdout
def save(n,v):
 raw=(json.dumps(v,sort_keys=True,indent=2)+'\n').encode();p=O/n;p.open('xb').write(raw);os.chown(p,1002,1002)
 return {'path':str(p),'bytes':len(raw),'sha256':sha(raw)}
def snapshot(name):
 rows=[]
 for row in git(['ls-tree','-r','-z',SOURCE]).split(b'\0'):
  if not row:continue
  meta,path=row.split(b'\t',1);mode,kind,oid=meta.decode().split();rel=path.decode();p=R/rel
  if not p.exists() and not p.is_symlink():
   assert rel.startswith('docs/'),rel
   rows.append({'path':rel,'mode':mode,'gitObject':oid,'missingByPriorSparseRules':True});continue
  st=p.lstat()
  if stat.S_ISLNK(st.st_mode):data=os.fsencode(os.readlink(p));actual='120000'
  else:
   assert stat.S_ISREG(st.st_mode),rel
   data=p.read_bytes();actual='100755' if st.st_mode & 0o111 else '100644'
  assert actual==mode,rel
  assert hashlib.sha1(b'blob '+str(len(data)).encode()+b'\0'+data).hexdigest()==oid,rel
  rows.append({'path':rel,'mode':mode,'gitObject':oid,'bytes':len(data),'sha256':sha(data),'symlink':actual=='120000'})
 raw=(json.dumps(rows,sort_keys=True,separators=(',',':'))+'\n').encode();packed=gzip.compress(raw,mtime=0);assert gzip.decompress(packed)==raw
 p=O/(name+'.json.gz');p.open('xb').write(packed);os.chown(p,1002,1002)
 return rows,{'path':str(p),'bytes':len(packed),'sha256':sha(packed),'rawBytes':len(raw),'rawSHA256':sha(raw),'tracked':len(rows),'present':sum(not x.get('missingByPriorSparseRules',False) for x in rows)}
result={'source':SOURCE,'startedAt':datetime.datetime.now(datetime.timezone.utc).isoformat(),'status':'STARTED','nativeInvocations':0,'testCommandInvocations':0,'imposedTestTimeout':None,'scope':'Three affected Python modules, including the shared VoiceOver reader; synthetic observer/fixture controls are not native WidgetKit acceptance.'}
try:
 assert git(['rev-parse','HEAD']).decode().strip()==SOURCE
 assert not git(['status','--porcelain=v1','--untracked-files=all'])
 before,result['sourceBefore']=snapshot('source-before')
 command=['runuser','-u','chatgpt-agent','--','python3','-m','unittest','discover','-s','Scripts/CI/Tests','-p','test_widget_*.py','-k','WidgetStateEvidenceControls','-k','WidgetResponseWriterControls','-k','WidgetFixtureProducerControls','-k','WidgetVoiceOverEvidenceControls','-v']
 result['command']=command;result['testCommandInvocations']=1
 start=time.monotonic()
 with (O/'stdout.log').open('xb') as stdout,(O/'stderr.log').open('xb') as stderr:
  completed=subprocess.run(command,cwd=R,stdin=subprocess.DEVNULL,stdout=stdout,stderr=stderr)
 result['exitCode']=completed.returncode;result['commandSeconds']=time.monotonic()-start
 after,result['sourceAfter']=snapshot('source-after')
 assert after==before
 result['sourceBeforeAfterExact']=True;result['headAfter']=git(['rev-parse','HEAD']).decode().strip();result['statusAfter']=git(['status','--porcelain=v1','--untracked-files=all']).decode()
 assert result['headAfter']==SOURCE and result['statusAfter']==''
 result['status']='PASS' if completed.returncode==0 else 'FAILED_ORIGINAL_CONTROLS'
except BaseException as error:
 result['status']='STOPPED_WITH_RECORDED_PARTIAL_STATE';result['error']=repr(error);result['traceback']=traceback.format_exc()
finally:
 result['finishedAt']=datetime.datetime.now(datetime.timezone.utc).isoformat()
 for n in ['stdout.log','stderr.log']:
  p=O/n
  if p.exists():
   raw=p.read_bytes();result[n]={'bytes':len(raw),'sha256':sha(raw)};os.chown(p,1002,1002)
 receipt=save('receipt.json',result)
 print(json.dumps({'status':result['status'],'receipt':receipt,'exitCode':result.get('exitCode'),'seconds':result.get('commandSeconds'),'error':result.get('error')}),flush=True)
