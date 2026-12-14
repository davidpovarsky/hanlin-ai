import json,sys,subprocess,hashlib,shutil,datetime,zipfile,stat,resource,importlib.util
from pathlib import Path,PurePosixPath
root=Path.cwd();stage=sys.argv[1];aid=int(sys.argv[2]);assert stage in ('guest','kernel','native');head='08eb5e7c245fa31dfc2050c16def565f97a31599';runid=48077466209
script=root/'collect-artifact.py'
if not script.exists():script.write_bytes(Path(__file__).read_bytes())
else:assert script.read_bytes()==Path(__file__).read_bytes()
result={'stage':stage,'artifact_id':aid,'started_at':datetime.datetime.now(datetime.timezone.utc).isoformat(),'status':'FAILED','native_execution_performed':False}
def api(suffix,path):
 with path.open('xb') as out,path.with_suffix('.stderr.txt').open('xb') as err:r=subprocess.run(['/opt/homebrew/bin/gh','api','--hostname','github.com','repos/davidpovarsky/hanlin-ai/actions/artifacts/'+str(aid)+suffix],stdout=out,stderr=err,timeout=90 if suffix else 30)
 assert r.returncode==0,(r.returncode,str(path));return json.loads(path.read_text()) if not suffix else None
def sha(p):
 h=hashlib.sha256()
 with p.open('rb') as f:
  for b in iter(lambda:f.read(1024*1024),b''):h.update(b)
 return h.hexdigest()
try:
 pre=root/'api'/(stage+'-artifact-before.json');metadata=api('',pre);wr=metadata['workflow_run'];expected=metadata['digest'].removeprefix('sha256:');size=metadata['size_in_bytes']
 assert metadata['id']==aid and metadata['name']==f'linux-source-{stage}-{runid}-1' and metadata['expired'] is False and wr['id']==runid and wr['head_sha']==head and wr['repository_id']==wr['head_repository_id']==1295277723
 assert len(expected)==64 and all(c in '0123456789abcdef' for c in expected) and 0<size<=512*1024**2
 free=shutil.disk_usage(root).free;assert free>=max(8*1024**3,size*4);result.update(free_bytes_before=free,api_before_sha256=sha(pre),expected_bytes=size,expected_sha256=expected)
 target=root/'artifacts'/(stage+'-artifact.zip');assert not target.exists();err=root/'logs'/(stage+'-artifact-download.stderr.log')
 def limit():resource.setrlimit(resource.RLIMIT_FSIZE,(size,size))
 with target.open('xb') as out,err.open('xb') as errors:r=subprocess.run(['/opt/homebrew/bin/gh','api','--hostname','github.com','repos/davidpovarsky/hanlin-ai/actions/artifacts/'+str(aid)+'/zip'],stdout=out,stderr=errors,timeout=90,preexec_fn=limit)
 assert r.returncode==0,(r.returncode,str(err));assert target.stat().st_size==size and sha(target)==expected
 post=root/'api'/(stage+'-artifact-after.json');after=api('',post)
 for k in ('id','name','size_in_bytes','digest','workflow_run','expired'):assert after[k]==metadata[k],k
 extracted=root/'artifacts'/stage;assert not extracted.exists();extracted.mkdir();members={}
 with zipfile.ZipFile(target) as bundle:
  infos=bundle.infolist();names=[i.filename for i in infos];assert len(names)<=2048 and len(names)==len(set(names))==len(set(n.casefold() for n in names)) and sum(i.file_size for i in infos)<=1024*1024**2
  for info in infos:
   n=PurePosixPath(info.filename);mode=info.external_attr>>16;assert not n.is_absolute() and '..' not in n.parts and str(n)==info.filename.rstrip('/') and not info.flag_bits&1 and not stat.S_ISLNK(mode) and stat.S_IFMT(mode) in (0,stat.S_IFREG,stat.S_IFDIR)
   dest=extracted.joinpath(*n.parts);assert dest.absolute()==dest.resolve() and dest.resolve().is_relative_to(extracted.resolve())
   if info.is_dir():dest.mkdir(parents=True,exist_ok=True);continue
   assert info.file_size<=512*1024**2;dest.parent.mkdir(parents=True,exist_ok=True);count=0;h=hashlib.sha256()
   with bundle.open(info) as inp,dest.open('xb') as out:
    for block in iter(lambda:inp.read(1024*1024),b''):
     count+=len(block);assert count<=info.file_size;h.update(block);out.write(block)
   assert count==info.file_size;members[info.filename]={'sizeBytes':count,'sha256':h.hexdigest()}
 spec=importlib.util.spec_from_file_location('original_source_controls',root/'source/Scripts/Runtime/swipterm-source-poc.py');helper=importlib.util.module_from_spec(spec);spec.loader.exec_module(helper);helper.select_profile('original-0804','hosted')
 receipt=helper.read_json(extracted/'receipt.json');preflight=helper.read_json(extracted/'preflight.json');execution={'GITHUB_REPOSITORY':'davidpovarsky/hanlin-ai','GITHUB_SHA':head,'GITHUB_RUN_ID':str(runid),'GITHUB_RUN_ATTEMPT':'1'}
 for row in (receipt,preflight):
  helper.validate_profile(row);assert row['execution']==execution and row['sourceRevision']=='3e36254af48c34214e739f5b5a0c09ae220a49ca' and row['stage']==stage and row['goVersion']=='go1.26.8' and row['distributionAllowed'] is False
 assert receipt['status']=='BUILT' and receipt['producerOutcome']=='success' and set(receipt['outputs'])==set(helper.OUTPUTS[stage])
 for name,observed in receipt['outputs'].items():assert helper.digest(extracted/'payload'/name)==observed
 (root/'artifacts'/(stage+'-members.json')).write_text(json.dumps(members,indent=2,sort_keys=True)+'\n');target.chmod(0o444)
 result.update(status='AUTHENTICATED_BUILT_STAGE',container=str(target),container_sha256=expected,bytes=size,api_after_sha256=sha(post),member_count=len(members),full_member_crc_and_sha=True,receipt_sha256=sha(extracted/'receipt.json'),source_profile=receipt['sourceProfile'],outputs=receipt['outputs'],source_archive=receipt.get('sourceArchive'),extracted=str(extracted),top_level=sorted(p.name for p in extracted.iterdir()))
except BaseException as e:result['error']=type(e).__name__+': '+str(e);raise
finally:
 result['finished_at']=datetime.datetime.now(datetime.timezone.utc).isoformat();(root/'artifacts'/(stage+'-closure.json')).write_text(json.dumps(result,indent=2,sort_keys=True)+'\n');print(json.dumps(result,indent=2))