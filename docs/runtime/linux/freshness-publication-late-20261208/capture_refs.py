from pathlib import Path
from datetime import datetime,timezone
from concurrent.futures import ThreadPoolExecutor
import subprocess,json,hashlib,os,time
root=Path('/Users/m1/builds/hanlin-linux-admission-ff770f81');prior=root/'docs/runtime/linux/freshness-publication-20261208';out=Path('/Users/m1/builds/hanlin-linux-freshness-late-ff770f81')
assert not out.exists();os.umask(0o077);out.mkdir();(out/'.storage-pin').write_text('conv-ff770f81be75451e8b0afb40f1d7e7da /root/mac2_inventory read-only freshness observation; retain\n')
(out/'capture_refs.py').write_bytes(Path(__file__).read_bytes())
def now():return datetime.now(timezone.utc).isoformat()
def sha(b):return hashlib.sha256(b).hexdigest()
def git(*args):return subprocess.check_output(['git','--no-optional-locks',*args],cwd=root,timeout=10)
head=git('rev-parse','HEAD').decode().strip();checkpoint=git('show',head+':docs/runtime/linux/freshness-publication-20261208/source-comparison.json');assert sha(checkpoint)=='df232b9d3f6561d397b7be538c13a7f2fea5b5174754a837989bb4c6a6278b81'
(out/'previous-source-comparison.json').write_bytes(checkpoint)
names=['source-refs','official-kit-refs','official-kit-latest','official-application-ref']
expected={'source-refs':'aea69169f7849fbe76d200c45a8b883791279e384ba3ab3e3f45906c32a0b8bf','official-kit-refs':'e47b9603891a3d85dfc401b27855d7a9f1a00b8ebdf0db470fe4897b30ff518c','official-kit-latest':'7f94f2227efbd96481670eee32aa66d065259106c0b27e92b0545678321b9683','official-application-ref':'25f1718e364b321ca23c033e09c23343717e3687a1674b99859fd12fb09236dc'}
commands={}
for name in names:
 b=(prior/(name+'.command.json')).read_bytes();assert sha(b)==expected[name];commands[name]=json.loads(b)['argv']
def run(name):
 argv=commands[name];started=now();t=time.monotonic();error=None;timed=False;rc=None
 try:
  r=subprocess.run(argv,cwd=root,stdout=subprocess.PIPE,stderr=subprocess.PIPE,timeout=20);stdout,stderr,rc=r.stdout,r.stderr,r.returncode
 except subprocess.TimeoutExpired as e:stdout,stderr=e.stdout or b'',e.stderr or b'';timed=True
 except OSError as e:stdout,stderr=b'',str(e).encode();error=type(e).__name__
 (out/(name+'.stdout')).write_bytes(stdout);(out/(name+'.stderr')).write_bytes(stderr)
 row={'argv':argv,'cwd':str(root),'startedUTC':started,'finishedUTC':now(),'elapsedSeconds':time.monotonic()-t,'exitCode':rc,'timedOut':timed,'launchError':error,'timeoutSeconds':20,'stdoutBytes':len(stdout),'stdoutSHA256':sha(stdout),'stderrBytes':len(stderr),'stderrSHA256':sha(stderr),'priorCommandSHA256':expected[name]}
 (out/(name+'.command.json')).write_text(json.dumps(row,indent=2,sort_keys=True)+'\n');return name,row
with ThreadPoolExecutor(max_workers=4) as pool:observations=dict(pool.map(run,names))
result={'schema':1,'observedUTC':now(),'rootHeadAtStart':head,'rootHeadAtFinish':git('rev-parse','HEAD').decode().strip(),'previousCheckpointSHA256':sha(checkpoint),'commands':observations,'sourceOrOwnerFilesModified':False,'newFetches':0,'buildsTestsDevicesOrInventory':0}
(out/'observations.json').write_text(json.dumps(result,indent=2,sort_keys=True)+'\n')
parsed={}
for name in names:
 if observations[name]['exitCode']==0:
  b=(out/(name+'.stdout')).read_bytes();assert len(b)<256*1024
  parsed[name]=b.decode() if name.endswith('refs') else json.loads(b)
latest=parsed.get('official-kit-latest',{})
print(json.dumps({'directory':str(out),'rootHeadAtStart':head,'rootHeadAtFinish':result['rootHeadAtFinish'],'commandResults':{k:{x:v[x] for x in ['startedUTC','finishedUTC','exitCode','timedOut','stdoutSHA256','stderrBytes']} for k,v in observations.items()},'sourceRefs':parsed.get('source-refs'),'kitRefs':parsed.get('official-kit-refs'),'latestKit':{k:latest.get(k) for k in ['tag_name','published_at','html_url','id']},'separateApplicationRef':parsed.get('official-application-ref'),'priorObservedHeads':json.loads(checkpoint)['observedHeads'],'observationsSHA256':sha((out/'observations.json').read_bytes())}))