import pathlib,json,hashlib,stat,re,subprocess,os,datetime
root=pathlib.Path('/mnt/development/projects/evidence/hanlin-fullhost-response-native-3be487f3/presentation-radial-metadata-source01/immutable01')
work=pathlib.Path('/mnt/development/projects/worktrees/hanlin-radial-metadata-3be487f3')
base='1ce285f3b9e18c9387588aba888b5ca21c0882d2'
env=dict(os.environ,GIT_OPTIONAL_LOCKS='0',GIT_NO_LAZY_FETCH='1')
def sha(b):return hashlib.sha256(b).hexdigest()
def git(*args):
    p=subprocess.run(['git','--no-optional-locks','-C',str(work),*args],env=env,stdout=subprocess.PIPE,stderr=subprocess.PIPE,timeout=8)
    return p
manifest_bytes=(root/'MANIFEST.json').read_bytes()
assert sha(manifest_bytes)=='b1155ee7c634e63bec8f4b0f9e67e4656920791a9df0ac84ed79dad03751530d'
manifest=json.loads(manifest_bytes)
checked=[]
for row in manifest['rows']:
    path=root/row['path'];info=path.lstat();data=path.read_bytes()
    assert stat.S_ISREG(info.st_mode) and not path.is_symlink()
    assert (len(data),sha(data),stat.S_IMODE(info.st_mode))==(row['bytes'],row['sha256'],int(row['mode'],8)),row['path']
    checked.append(row)
assert len(checked)==21 and sum(x['bytes'] for x in checked)==461268
operations=json.loads((root/'EDIT-OPERATIONS.json').read_bytes())
assert len(operations)==3
paths=list(dict.fromkeys(x['path'] for x in operations))
reversals=[]
for path in paths:
    original=(root/'readset/original'/path).read_bytes()
    source=(root/'source'/path).read_bytes()
    baseline=git('show',base+':'+path);assert baseline.returncode==0 and baseline.stdout==original
    assert (work/path).read_bytes()==source
    actual_mode=stat.S_IMODE((work/path).lstat().st_mode)
    text=source.decode()
    for op in reversed([x for x in operations if x['path']==path]):
        assert text.count(op['after'])==1
        text=text.replace(op['after'],op['before'],1)
    assert text.encode()==original
    reversals.append({'path':path,'originalSHA256':sha(original),'candidateSHA256':sha(source),'fullReverseExact':True,'baseGitBytesExact':True,'liveBytesExact':True,'physicalMode':oct(actual_mode)})
head=git('rev-parse','HEAD');assert head.returncode==0 and head.stdout.decode().strip()==base
index=git('diff','--cached','--name-only');assert index.returncode==0 and not index.stdout
changed=git('diff','--name-only');assert changed.returncode==0 and set(changed.stdout.decode().splitlines())==set(paths)
diff=git('diff','--no-ext-diff','--',*paths);assert diff.returncode==0 and diff.stdout==(root/'PRODUCT.patch').read_bytes()
metadata_path=next(p for p in paths if p.endswith('/OpenUIComponentMetadata.swift'))
test_path=next(p for p in paths if p.endswith('/OpenUIComponentMetadataTests.swift'))
old_metadata=(root/'readset/original'/metadata_path).read_text();new_metadata=(root/'source'/metadata_path).read_text()
old_test=(root/'readset/original'/test_path).read_text();new_test=(root/'source'/test_path).read_text()
names=lambda x:re.findall(r'\bdefinition\("([^"]+)"',x)
old_names=names(old_metadata);new_names=names(new_metadata)
assert len(old_names)==22 and new_names==['RadialChart']+old_names
start=old_metadata.index('    private static let reviewedResourceTuples')
end=old_metadata.index('    /// The manifest',start)
old_tuple_block=old_metadata[start:end]
ns=new_metadata.index('    private static let reviewedResourceTuples');ne=new_metadata.index('    /// The manifest',ns)
assert new_metadata[ns:ne]==old_tuple_block and old_tuple_block.count('"catalog-manifest.json":')==4
old_child=next(x for x in old_metadata.splitlines() if 'childOnlyComponentNames: [' in x)
new_child=next(x for x in new_metadata.splitlines() if 'childOnlyComponentNames: [' in x)
assert old_child==new_child and 'RadialChart' not in new_child
method_names=lambda x:re.findall(r'^\s*(?:@Test\s+)?func\s+(\w+)\(',x,re.M)
old_methods=method_names(old_test);new_methods=method_names(new_test)
assert len(old_methods)==11 and new_methods==old_methods+['radialMetadataPreservesOriginalArraysAndLocalStateBoundaries']
new_method=operations[2]['after'].split('\n}\n\nprivate func requiredMetadata')[0]
assert '@Test(arguments: ["original", "torah"])' in new_method
schema=(root/'readset/upstream/src/genui-lib/Charts/RadialChart.ts').read_bytes()
assert sha(schema)=='d1e8330957f09123a4cf90db6a2e2f5d09b3a7e71381242e7bc903c84e750de6'
assert json.loads((root/'readset/upstream/package.json').read_text())['version']=='0.18.9'
source_reads=json.loads((root/'readset/inventory/SOURCE-READS.json').read_text())
up=next(x for x in source_reads['upstreamFull'] if x['relativePath']=='src/genui-lib/Charts/RadialChart.ts')
assert up['sha256']==sha(schema) and up['text'].encode()==schema
protected=json.loads((root/'readset/PROVENANCE.json').read_text())['consumerGitEquality']
for row in protected:
    proof=git('rev-parse',base+':'+row['path'])
    assert proof.returncode==0 and proof.stdout.decode().strip()==row['radarBaseBlob']==row['rootSnapshotBlob']
unique=git('grep','-l','-F','hanlin.component.radial-chart',base,'--','Packages')
assert unique.returncode==1 and not unique.stdout
print(json.dumps({'atUTC':datetime.datetime.now(datetime.timezone.utc).isoformat(),'scope':'INDEPENDENT_STATIC_SOURCE_REVIEW_NO_CANDIDATE_EXECUTION','manifestSHA256':sha(manifest_bytes),'rowsExact':len(checked),'bytesExact':sum(x['bytes'] for x in checked),'base':base,'literalReversals':3,'reversals':reversals,'liveGitDiffEqualsFrozenPatch':True,'indexEmpty':True,'exactTwoChangedPaths':paths,'oldDefinitions':old_names,'newDefinitions':new_names,'all22RelativeOrderAndBodiesRetained':True,'fourResourceTupleBlockExact':True,'resourceTupleBlockSHA256':sha(old_tuple_block.encode()),'childOnlyListExact':old_child,'oldMethodNames':old_methods,'newMethodNames':new_methods,'oldMethodBodiesExactAfterOneAggregateMemberAndAppendReversal':True,'newParameterCases':['original','torah'],'baselineAndCandidateAuthoredCounts':{'oldMethods':11,'oldCases':22,'newMethods':12,'newCases':24,'oldCaseBasis':'Accepted Radar1c52 original methods/cases and identical baseline bytes; not reexecuted'},'pinnedUpstreamSchemaExact':True,'protectedConsumerGitRows':len(protected),'semanticIDAbsentAtBase':True,'swiftTestsExecuted':0,'metadataHelperExecuted':0,'macCalls':0},ensure_ascii=False))
