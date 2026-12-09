import pathlib,json,hashlib,subprocess,datetime,time,sys
root=pathlib.Path('/Users/m1/builds/hanlin-linux-admission-ff770f81');base=pathlib.Path('/Users/m1/builds/hanlin-linux-r5-publication-preparation-ff770f81');ex=base/'execution';head='e9feb4fc9df42a106d963e7ff796710518388fbd'
def sha(b):return hashlib.sha256(b).hexdigest()
def now():return datetime.datetime.now(datetime.timezone.utc).isoformat()
def write(name,value):
 p=ex/name;assert not p.exists();p.write_text(json.dumps(value,indent=2,sort_keys=True)+'\n')
def run(label,argv,limit):
 t=time.monotonic();p=subprocess.run(argv,cwd=str(root),capture_output=True,timeout=limit)
 (ex/(label+'.stdout')).write_bytes(p.stdout);(ex/(label+'.stderr')).write_bytes(p.stderr)
 rec={'argv':argv,'atUTC':now(),'durationSeconds':time.monotonic()-t,'exitCode':p.returncode,'stdoutBytes':len(p.stdout),'stdoutSHA256':sha(p.stdout),'stderrBytes':len(p.stderr),'stderrSHA256':sha(p.stderr)};write(label+'.json',rec)
 if p.returncode:raise RuntimeError(label+' exited '+str(p.returncode))
 return p.stdout
assert sha((base/'publication-audit-r5-cohort.json').read_bytes())=='d02ab96d6f8eb5f841a097128dc8aa2910ee49e6a4b46f48a2e3316b1b838b7d'
assert sha((base/'pr-body-r5-cohort.md').read_bytes())=='f0eb537022742ea2a3d4ea9f8979dd679b812a8e1df6b35d4e46076b47df4a1c'
assert subprocess.check_output(['git','rev-parse','HEAD'],cwd=str(root),timeout=10).decode().strip()==head
assert subprocess.check_output(['git','status','--porcelain'],cwd=str(root),timeout=10).decode() in ('','?? .storage-pin\n')
assert not (ex/'intent.json').exists()
(ex/'publication-source.py').write_text(sys.argv[1])
write('intent.json',{'atUTC':now(),'head':head,'previousPublishedHead':'69a8ee5af611303677d73bea6945038cdabc44db','operation':'normal fast-forward owned branch and draft PR body update','force':False,'merge':False,'release':False,'bodySHA256':'f0eb537022742ea2a3d4ea9f8979dd679b812a8e1df6b35d4e46076b47df4a1c'})
out={'atStartUTC':now(),'head':head,'status':'FAILED','pushCompleted':False,'bodyEditCompleted':False,'readbackVerified':False}
try:
 run('push',['git','push','--porcelain','origin',head+':refs/heads/hanlin/linux-admission-20261208-ff770f81'],45);out['pushCompleted']=True
 run('pr-edit',['/opt/homebrew/bin/gh','pr','edit','48','--repo','davidpovarsky/hanlin-ai','--body-file',str(base/'pr-body-r5-cohort.md')],25);out['bodyEditCompleted']=True
 pr=json.loads(run('pr-readback',['/opt/homebrew/bin/gh','api','repos/davidpovarsky/hanlin-ai/pulls/48'],20))
 remote=run('remote-readback',['git','ls-remote','origin','refs/heads/hanlin/linux-admission-20261208-ff770f81'],20).decode().split()[0]
 assert pr['head']['sha']==head==remote and pr['base']['sha']=='b597867b63772a6bf8e691348466bafaf7fbe5b6'
 assert pr['state']=='open' and pr['draft'] is True and sha(pr['body'].encode())=='f0eb537022742ea2a3d4ea9f8979dd679b812a8e1df6b35d4e46076b47df4a1c'
 out.update({'status':'PUBLISHED_AND_READBACK_VERIFIED','readbackVerified':True,'url':pr['html_url'],'draft':True,'state':'open','bodySHA256':sha(pr['body'].encode()),'remoteHead':remote})
except BaseException as error:
 out['exceptionType']=type(error).__name__;out['exception']=str(error)
finally:
 out['finishedUTC']=now();write('terminal.json',out);print(json.dumps(out))
if out['status']!='PUBLISHED_AND_READBACK_VERIFIED':raise SystemExit(1)
