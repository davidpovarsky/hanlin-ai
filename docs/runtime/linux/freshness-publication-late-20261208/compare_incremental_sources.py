from pathlib import Path
import subprocess,json,hashlib,datetime
root=Path('/Users/m1/builds/hanlin-linux-admission-ff770f81');out=Path('/Users/m1/builds/hanlin-linux-freshness-late-ff770f81')
def git(*a):return subprocess.run(['git','--no-optional-locks',*a],cwd=root,stdout=subprocess.PIPE,stderr=subprocess.PIPE,timeout=15,check=True).stdout
prior=json.loads((out/'previous-source-comparison.json').read_bytes());obs=json.loads((out/'observations.json').read_bytes())
heads={}
for line in (out/'source-refs.stdout').read_text().splitlines():
 value,ref=line.split('\t');heads[ref]=value
labels={'app160':'codex/hanlin-app160-original-host-20261208','miniapps':'hanlin/miniapp-response-contract-20261208-3be487f3','apple_leaf':'hanlin/apple-data-snapshot-failure-20261208-8c41bf36','reviewed_integration':'hanlin/main-reviewed-integration-20261208-8c41bf36'}
current={k:heads['refs/heads/'+v] for k,v in labels.items()}
contracts=list(prior['maintainedContractObjects']['app160']['objects'])
def objects(c,paths):return dict(zip(paths,git('rev-parse',*[c+':'+p for p in paths]).decode().splitlines()))
roothead='48996e7eca0428153b5dfec254779d0147750912'
increment=git('diff','--name-only',prior['observedHeads']['miniapps'],current['miniapps'])
owned=git('diff','--name-only',prior['rootHead'],roothead)
allours=git('diff','--name-only',current['app160'],roothead)
release=git('diff','--name-only',prior['observedHeads']['reviewed_integration'],current['reviewed_integration'])
for name,b in [('miniapps-incremental-paths.txt',increment),('owned-incremental-paths.txt',owned),('owned-all-changed-paths.txt',allours),('release-incremental-paths.txt',release)]:
 assert len(b)<=2*1024*1024 and not (out/name).exists();(out/name).write_bytes(b)
by={k:objects(v,contracts) for k,v in current.items()}
protected=prior['protectedProductObjects']['paths'];nodes=prior['knownFourNodeHostPaths'];nodehost='AI_HLY/Downstream/RuntimeCore/Node/Host'
paths=increment.decode().splitlines();ownpaths=allours.decode().splitlines();ownset=set(ownpaths)
data={'schemaVersion':1,'observedUTC':datetime.datetime.now(datetime.timezone.utc).isoformat(),'headSnapshot':roothead,'liveHeadAtAnalysis':git('rev-parse','HEAD').decode().strip(),'previousRoot':prior['rootHead'],'heads':current,'previousHeads':prior['observedHeads'],'contracts':by,'rootContracts':objects(roothead,contracts),'protectedBase':objects(current['app160'],protected),'protectedRoot':objects(roothead,protected),'updater':{k:objects(v,['.github/workflows/check-runtime-dependency-updates.yml']) for k,v in current.items()},'rootUpdater':objects(roothead,['.github/workflows/check-runtime-dependency-updates.yml']),'miniappsIncrementalPaths':paths,'miniappsOverlap':sorted(set(paths)&ownset),'releaseIncrementalPaths':release.decode().splitlines(),'releasePriorPaths':prior['otherReleasePreviouslyReviewedPaths'],'releasePriorOverlap':sorted(set(prior['otherReleasePreviouslyReviewedPaths'])&ownset),'ownIncrementalSourcePaths':[p for p in owned.decode().splitlines() if not p.startswith(('docs/','Docs/','Evidence/'))],'ownIncrementalPathCount':len(owned.decode().splitlines()),'ownAllChangedPathCount':len(ownpaths),'nodeKnownPaths':nodes,'nodesBefore':objects(prior['observedHeads']['miniapps'],nodes),'nodesAfter':objects(current['miniapps'],nodes),'nodeHostBefore':objects(prior['observedHeads']['miniapps'],[nodehost]),'nodeHostAfter':objects(current['miniapps'],[nodehost]),'rootMergeBaseWithApp160':git('merge-base',current['app160'],roothead).decode().strip()}
assert not (out/'comparison-inputs.json').exists();(out/'comparison-inputs.json').write_text(json.dumps(data,indent=2,sort_keys=True)+'\n')
print(json.dumps(data,sort_keys=True))
