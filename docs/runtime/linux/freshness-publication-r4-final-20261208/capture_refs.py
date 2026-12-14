from pathlib import Path
from datetime import datetime,timezone
import subprocess,json,hashlib,os,time
root=Path('/Users/m1/builds/hanlin-linux-admission-ff770f81')
out=Path('/Users/m1/builds/hanlin-linux-freshness-r4-final-ff770f81')
assert not out.exists();os.umask(0o077);out.mkdir()
(out/'.storage-pin').write_text('conv-ff770f81be75451e8b0afb40f1d7e7da /root/mac2_inventory final read-only publication checkpoint; retain\n')
(out/'capture_refs.py').write_bytes(Path(__file__).read_bytes())
def now():return datetime.now(timezone.utc).isoformat()
def sha(b):return hashlib.sha256(b).hexdigest()
def git(*args):return subprocess.check_output(['git','--no-optional-locks',*args],cwd=root,timeout=10)
head=git('rev-parse','HEAD').decode().strip()
metadata_path=Path('/Users/m1/builds/hanlin-linux-current-publication-r4-ff770f81/current-metadata.json')
b=metadata_path.read_bytes();assert sha(b)=='6d1120853aec6275fc1b294ef9cebf1d34e5286847cd6e39228271268535b3fe'
(out/'reused-current-metadata.json').write_bytes(b)
prior=git('show','b15114104b981f10e1e06caee8edd7adfdbebd0e:docs/runtime/linux/freshness-publication-late-20261208/source-comparison.json')
(out/'previous-source-comparison.json').write_bytes(prior)
argv=['git','ls-remote','origin','refs/heads/hanlin/miniapp-response-contract-20261208-3be487f3','refs/heads/hanlin/apple-data-snapshot-failure-20261208-8c41bf36','refs/heads/hanlin/main-reviewed-integration-20261208-8c41bf36']
started=now();t=time.monotonic();error=None;timed=False;rc=None
try:
 r=subprocess.run(argv,cwd=root,stdout=subprocess.PIPE,stderr=subprocess.PIPE,timeout=20);stdout,stderr,rc=r.stdout,r.stderr,r.returncode
except subprocess.TimeoutExpired as e:stdout,stderr=e.stdout or b'',e.stderr or b'';timed=True
except OSError as e:stdout,stderr=b'',str(e).encode();error=type(e).__name__
(out/'source-refs.stdout').write_bytes(stdout);(out/'source-refs.stderr').write_bytes(stderr)
row={'argv':argv,'cwd':str(root),'startedUTC':started,'finishedUTC':now(),'elapsedSeconds':time.monotonic()-t,'exitCode':rc,'timedOut':timed,'launchError':error,'timeoutSeconds':20,'stdoutBytes':len(stdout),'stdoutSHA256':sha(stdout),'stderrBytes':len(stderr),'stderrSHA256':sha(stderr)}
(out/'source-refs.command.json').write_text(json.dumps(row,indent=2,sort_keys=True)+'\n')
result={'schema':1,'observedUTC':now(),'rootHeadAtStart':head,'rootHeadAtFinish':git('rev-parse','HEAD').decode().strip(),'assessedRootSnapshot':'7af662dcaf9eda324141db783be57fc29fee8f90','previousCheckpointSHA256':sha(prior),'commands':{'source-refs':row},'reusedMetadata':{'path':str(metadata_path),'bytes':len(b),'sha256':sha(b),'originalAtUTC':json.loads(b)['atUTC'],'sixGETsRepeated':False},'sourceOrOwnerFilesModified':False,'newFetches':0,'buildsTestsDevicesOrInventory':0}
(out/'observations.json').write_text(json.dumps(result,indent=2,sort_keys=True)+'\n')
print(json.dumps({'directory':str(out),'observation':result,'sourceRefs':stdout.decode() if rc==0 else None},sort_keys=True))
