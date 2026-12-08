from pathlib import Path
import subprocess,json,hashlib,datetime
root=Path('/Users/m1/builds/hanlin-linux-admission-ff770f81');out=Path('/Users/m1/builds/hanlin-linux-freshness-r4-final-ff770f81')
def git(*a):return subprocess.run(['git','--no-optional-locks',*a],cwd=root,stdout=subprocess.PIPE,stderr=subprocess.PIPE,timeout=15,check=True).stdout
def sha(b):return hashlib.sha256(b).hexdigest()
(out/'compare_incremental_sources.py').write_bytes(Path(__file__).read_bytes())
prior=json.loads((out/'previous-source-comparison.json').read_bytes());obs=json.loads((out/'observations.json').read_bytes());metadata=json.loads((out/'reused-current-metadata.json').read_bytes())
refs={}
for line in (out/'source-refs.stdout').read_text().splitlines():
 value,ref=line.split('\t');refs[ref]=value
labels={'miniapps':'hanlin/miniapp-response-contract-20261208-3be487f3','apple_leaf':'hanlin/apple-data-snapshot-failure-20261208-8c41bf36','reviewed_integration':'hanlin/main-reviewed-integration-20261208-8c41bf36'}
current={k:refs['refs/heads/'+v] for k,v in labels.items()};current['app160']=metadata['baseObject']['sha']
contracts=list(prior['maintainedOriginalEightContracts']['app160']);assert len(contracts)==8
def objects(c,paths):return dict(zip(paths,git('rev-parse',*[c+':'+p for p in paths]).decode().splitlines()))
roothead='7af662dcaf9eda324141db783be57fc29fee8f90';oldroot=prior['assessedRootSnapshot']
increment=git('diff','--name-only',prior['maintainedHeads']['miniapps'],current['miniapps'])
owned=git('diff','--name-only',oldroot,roothead)
allours=git('diff','--name-only',current['app160'],roothead)
release=git('diff','--name-only',prior['maintainedHeads']['reviewed_integration'],current['reviewed_integration'])
apple=git('diff','--name-only',prior['maintainedHeads']['apple_leaf'],current['apple_leaf'])
for name,b in [('miniapps-incremental-paths.txt',increment),('owned-incremental-paths.txt',owned),('owned-all-changed-paths.txt',allours),('release-incremental-paths.txt',release),('apple-incremental-paths.txt',apple)]:
 assert len(b)<=2*1024*1024 and not (out/name).exists();(out/name).write_bytes(b)
by={k:objects(v,contracts) for k,v in current.items()}
protected=list(prior['protectedProductObjects']['base']);nodes=prior['knownFourNodeHostPaths'];nodehost='AI_HLY/Downstream/RuntimeCore/Node/Host'
paths=increment.decode().splitlines();ownpaths=allours.decode().splitlines();ownset=set(ownpaths)
updater=['.github/workflows/check-runtime-dependency-updates.yml']
source=lambda xs:[p for p in xs if not p.startswith(('docs/','Docs/','Evidence/'))]
def bindings(commit,paths):
 rows=[]
 for p in paths:
  r=subprocess.run(['git','--no-optional-locks','cat-file','-e',commit+':'+p],cwd=root,stdout=subprocess.PIPE,stderr=subprocess.PIPE,timeout=10)
  if r.returncode:rows.append({'path':p,'presentAfter':False});continue
  oid=git('rev-parse',commit+':'+p).decode().strip();size=int(git('cat-file','-s',oid))
  row={'path':p,'gitBlobID':oid,'bytes':size,'presentAfter':True}
  if size<=2*1024*1024:row['sha256']=sha(git('cat-file','blob',oid))
  else:row['SHA256NotRead']='Outside original bounded source-read scope'
  rows.append(row)
 return rows
data={'schema':1,'observedUTC':datetime.datetime.now(datetime.timezone.utc).isoformat(),'rootHead':roothead,'liveRootAtAnalysis':git('rev-parse','HEAD').decode().strip(),'previousRoot':oldroot,'maintainedHeads':current,'previousMaintainedHeads':prior['maintainedHeads'],'maintainedOriginalEightContracts':by,'allEightEqualBetweenMaintainedRefs':all(v==by['app160'] for v in by.values()),'rootOriginalContractObjects':objects(roothead,contracts),'protectedProductObjects':{'base':objects(current['app160'],protected),'root':objects(roothead,protected)},'originalUpdaterWorkflowObjects':{'maintained':{k:objects(v,updater) for k,v in current.items()},'root':objects(roothead,updater)},'miniAppsIncremental':{'paths':paths,'sourcePaths':source(paths),'sourceBindings':bindings(current['miniapps'],source(paths)),'exactOverlapWithAllOwnedChanges':sorted(set(paths)&ownset)},'releaseOwner':{'head':current['reviewed_integration'],'incrementalPaths':release.decode().splitlines(),'previouslyReviewedPaths':prior['releaseOwner']['previouslyReviewedPaths'],'exactOverlapWithAllOwnedChanges':sorted(set(prior['releaseOwner']['previouslyReviewedPaths'])&ownset)},'appleIncrementalPaths':apple.decode().splitlines(),'ownedIncremental':{'pathCount':len(owned.decode().splitlines()),'sourcePaths':source(owned.decode().splitlines()),'sourceBindings':bindings(roothead,source(owned.decode().splitlines())),'allOwnedPathCount':len(ownpaths)},'knownFourNodeHostPaths':nodes,'knownNodeHostObjectsBefore':objects(prior['maintainedHeads']['miniapps'],nodes),'knownNodeHostObjectsNow':objects(current['miniapps'],nodes),'knownNodeHostObjectsApp160':objects(current['app160'],nodes),'nodeHostTreeBefore':objects(prior['maintainedHeads']['miniapps'],[nodehost]),'nodeHostTreeNow':objects(current['miniapps'],[nodehost]),'rootMergeBaseWithApp160':git('merge-base',current['app160'],roothead).decode().strip(),'sixPriorMetadataGETsRepeated':False,'rootHeadMovedOrCheckedOut':False,'otherOwnerWorkIntegrated':False,'runtimeAcceptance':False,'physicalDeviceAcceptance':False,'distributionAllowed':False,'wholeHostEquivalenceClaimed':False}
data['protectedProductObjects']['allEqual']=data['protectedProductObjects']['base']==data['protectedProductObjects']['root']
data['rootIntentionallyChangedToolingContracts']=[p for p in contracts if data['rootOriginalContractObjects'][p]!=by['app160'][p]]
assert set(data['rootIntentionallyChangedToolingContracts'])=={'Scripts/Runtime','Scripts/CI/analyze_performance_results.py','Scripts/CI/Tests/test_analyze_performance_results.py'}
b=(json.dumps(data,indent=2,sort_keys=True)+'\n').encode();(out/'source-comparison.json').write_bytes(b)
print(json.dumps({'path':str(out/'source-comparison.json'),'bytes':len(b),'sha256':sha(b),'heads':current,'allEightEqualBetweenMaintainedRefs':data['allEightEqualBetweenMaintainedRefs'],'protectedEqual':data['protectedProductObjects']['allEqual'],'miniAppsIncremental':data['miniAppsIncremental'],'releaseOverlap':data['releaseOwner']['exactOverlapWithAllOwnedChanges'],'nodeHostChanged':data['nodeHostTreeBefore']!=data['nodeHostTreeNow'],'ownIncrementalSourcePaths':data['ownedIncremental']['sourcePaths'],'sourceCodeExecuted':False},sort_keys=True))
