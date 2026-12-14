import pathlib,json,hashlib,subprocess,datetime,sys
root=pathlib.Path('/Users/m1/builds/hanlin-linux-admission-ff770f81')
expected='95c3eca524a969e1c24c8a017075dbff63f00b39'
ci_head='d5a4d78471cb4c4f7ab1e4e213a7ddc6222832d8'
inventory_head='c164f23c5f16c31be5500fb1ddd35287c7bf76e4'
base=root/'docs/runtime/linux/evidence-continuity-20261208'
def git(*args,**kw):return subprocess.check_output(['git',*args],cwd=str(root),timeout=45,**kw)
assert git('rev-parse','HEAD',text=True).strip()==expected
assert not git('diff','--cached','--name-only',text=True).strip() and not git('diff','--name-only',text=True).strip()
assert not base.exists()
review=json.loads((root/'docs/runtime/linux/upstream-poc-controls-ci-20261208/hosted183/independent-review/review.json').read_text())
assert review['headSHA']==ci_head and review['actualPassedTests']==183 and not review['findings']
bindings=review['sourceBindings'];assert len(bindings)==39
requests=[expected+':'+x['path'] for x in bindings]
rows=git('cat-file','--batch-check',input=('\n'.join(requests)+'\n').encode()).decode().splitlines()
assert len(rows)==39
sources=[]
for x,line in zip(bindings,rows):
 oid,kind,size=line.split();assert kind=='blob' and oid==x['gitBlobID'] and int(size)==x['bytes'],x['path']
 sources.append({'path':x['path'],'gitBlobID':oid,'bytes':int(size),'matchesExecutedCIInput':True,'executedInputSHA256':x['sha256']})
trees=[]
for x in review['sourceTreeBindings']:
 actual=git('rev-parse',expected+':'+x['path'],text=True).strip();assert actual==x['gitObjectID']
 trees.append({'path':x['path'],'type':x['type'],'gitObjectID':actual,'matchesExecutedCIObject':True})
delta_ci=git('diff','--name-status',ci_head,expected,text=True).splitlines()
assert all(x.split('\t')[-1].startswith('docs/runtime/linux/') for x in delta_ci)
delta_inventory=git('diff','--name-status',inventory_head,expected,text=True).splitlines()
names={'Package.swift','Package.resolved','package.json','package-lock.json','dependency-lock.json','RuntimeDependencies.lock.json'}
assert all(not any(pathlib.PurePosixPath(p).name in names for p in x.split('\t')[1:]) for x in delta_inventory)
parity=json.loads((root/'docs/runtime/linux/final-original-inventory-20261208/verification.json').read_text())
assert parity['status']=='PASS' and parity['sourceSHA']==inventory_head
explicit=[]
for x in parity['explicitInputParity']:
 oid=git('rev-parse',expected+':'+x['path'],text=True).strip();assert oid==x['gitBlobID']
 explicit.append({'path':x['path'],'gitBlobID':oid,'matchesInventoryInput':True,'executedInputSHA256':x['sha256']})
assert git('rev-parse','HEAD',text=True).strip()==expected
result={'schema':1,'conversationID':'conv-ff770f81be75451e8b0afb40f1d7e7da','observedAtUTC':datetime.datetime.now(datetime.timezone.utc).isoformat(),'assessedHead':expected,'ciExecutedHead':ci_head,'ciRunID':48150539677,'ciAttempt':1,'ciActualPassedTests':183,'ciInputContinuity':sources,'ciTreeContinuity':trees,'deltaSinceCI':delta_ci,'inventoryExecutedHead':inventory_head,'inventoryManifestCount':1925,'deltaSinceInventory':delta_inventory,'recognizedInventoryBasenameChanged':False,'inventoryExplicitInputContinuity':explicit,'originalSourceAndIndexClean':True,'status':'EXECUTED_INPUTS_UNCHANGED_ON_LATER_DOCUMENTATION_HEAD','ciRerun':False,'inventoryRerun':False,'monitorLoaderRerun':False,'runtimeRerun':False,'productAcceptance':False,'distributionAllowed':False,'limitation':'Source/input continuity justifies scoped reuse of the retained actual observations; neither CI nor inventory executed this documentation head. Later commits need their own changed-path check.'}
base.mkdir()
(base/'compare_continuity.py').write_text(sys.argv[1])
(base/'result.json').write_text(json.dumps(result,indent=2,sort_keys=True)+'\n')
(base/'README.md').write_text("""# Continuity of executed evidence after documentation additions

The actual CI183 run tested d5a4d784, and the original1925-manifest inventory plus independent parity tested c164f23c. This bounded comparison assesses later documentation head95c3eca5 and does not rerun either operation.

All39 CI input Git blobs and all3 recorded Git objects are unchanged. Every change since the CI head is under docs/runtime/linux. No original inventory-selected basename changed since the inventory head; its original reader, monitor, registry, candidate and passed-gate payload objects are also unchanged. The full changed-path lists and precise bindings are retained in result.json.

The prior actual execution remains attached to its exact original head, host and command. This is input-continuity evidence supporting scoped reuse, not a new CI/inventory/native result or product/distribution acceptance. The current repository index and tracked working tree were clean before recording this comparison.
""")
records=[]
for p in sorted(base.iterdir()):
 b=p.read_bytes();records.append({'path':p.name,'bytes':len(b),'sha256':hashlib.sha256(b).hexdigest()})
(base/'manifest.json').write_text(json.dumps({'schema':1,'files':records},indent=2,sort_keys=True)+'\n')
paths=[str(p.relative_to(root)) for p in sorted(base.iterdir())];lines=[]
for p in paths:
 b=(root/p).read_bytes();oid=git('hash-object','-w','--stdin',input=b).decode().strip();lines.append('100644 '+oid+'\t'+p+'\n')
subprocess.run(['git','update-index','--index-info'],cwd=str(root),input=''.join(lines).encode(),check=True,timeout=45)
assert set(git('diff','--cached','--name-only',text=True).splitlines())==set(paths)
subprocess.run(['git','diff','--cached','--check'],cwd=str(root),check=True,timeout=45)
subprocess.run(['git','commit','-m','docs(runtime): bind later evidence to executed CI and inventory inputs'],cwd=str(root),capture_output=True,check=True,timeout=45)
print(json.dumps({'head':git('rev-parse','HEAD',text=True).strip(),'assessedHead':expected,'ciSourcesUnchanged':len(sources),'inventoryManifestCount':1925,'resultSHA256':hashlib.sha256((base/'result.json').read_bytes()).hexdigest(),'manifestSHA256':hashlib.sha256((base/'manifest.json').read_bytes()).hexdigest(),'paths':paths,'status':git('status','--short',text=True)}))
