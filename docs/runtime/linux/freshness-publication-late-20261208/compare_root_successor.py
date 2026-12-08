from pathlib import Path
import json,subprocess,hashlib,datetime
root=Path('/Users/m1/builds/hanlin-linux-admission-ff770f81');out=Path('/Users/m1/builds/hanlin-linux-freshness-late-ff770f81')
def git(*a):return subprocess.run(['git','--no-optional-locks',*a],cwd=root,stdout=subprocess.PIPE,stderr=subprocess.PIPE,timeout=15,check=True).stdout
s=json.loads((out/'comparison-inputs.json').read_bytes());new='161a15ff1a0c79f20b92ad1ae14003efaea0f5a7'
old=s['headSnapshot'];delta=git('diff','--name-only',old,new);paths=delta.decode().splitlines()
own=set((out/'owned-all-changed-paths.txt').read_text().splitlines())|set(paths)
def objects(c,p):return dict(zip(p,git('rev-parse',*[c+':'+x for x in p]).decode().splitlines()))
own_source=[p for p in s['ownIncrementalSourcePaths']+paths if not p.startswith(('docs/','Docs/','Evidence/'))]
source=[]
for p in sorted(set(own_source)):
 oid=git('rev-parse',new+':'+p).decode().strip();b=git('show',new+':'+p);assert len(b)<=2*1024*1024
 source.append({'path':p,'gitBlobID':oid,'bytes':len(b),'sha256':hashlib.sha256(b).hexdigest()})
mini_source=[p for p in s['miniappsIncrementalPaths'] if not p.startswith(('docs/','Docs/','Evidence/'))]
mini_changes=[]
for p in mini_source:
 oid=git('rev-parse',s['heads']['miniapps']+':'+p).decode().strip();size=int(git('cat-file','-s',oid))
 mini_changes.append({'path':p,'gitBlobID':oid,'bytes':size})
data={'schema':1,'oldRootSnapshot':old,'newRootSnapshot':new,'observedUTC':datetime.datetime.now(datetime.timezone.utc).isoformat(),'liveRootAtRead':git('rev-parse','HEAD').decode().strip(),'rootIncrementalPaths':paths,'rootContractObjects':objects(new,list(s['rootContracts'])),'protectedRootObjects':objects(new,list(s['protectedRoot'])),'rootUpdater':objects(new,['.github/workflows/check-runtime-dependency-updates.yml']),'miniappsOverlapWithRootSuccessor':sorted(set(s['miniappsIncrementalPaths'])&own),'releaseOverlapWithRootSuccessor':sorted(set(s['releasePriorPaths'])&own),'allOwnIncrementalSourceBindings':source,'miniappsIncrementalSourceBindings':mini_changes,'miniappsIncrementalCount':len(s['miniappsIncrementalPaths']),'miniappsIncrementalSourceCount':len(mini_source)}
assert not (out/'root-successor-comparison.json').exists();b=(json.dumps(data,indent=2,sort_keys=True)+'\n').encode();(out/'root-successor-comparison.json').write_bytes(b)
print(json.dumps({'path':str(out/'root-successor-comparison.json'),'bytes':len(b),'sha256':hashlib.sha256(b).hexdigest(),'newRootSnapshot':new,'incrementalPaths':paths,'miniappsIncrementalCount':len(s['miniappsIncrementalPaths']),'miniappsIncrementalSourceCount':len(mini_source),'miniappsSourcePaths':mini_source,'miniappsOverlap':data['miniappsOverlapWithRootSuccessor'],'releaseOverlap':data['releaseOverlapWithRootSuccessor'],'ownSourceBindings':source},sort_keys=True))
