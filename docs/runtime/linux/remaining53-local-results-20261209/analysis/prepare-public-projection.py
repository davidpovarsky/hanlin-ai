from pathlib import Path
import json,hashlib,subprocess,datetime
WORK=Path('/Users/m1/builds/hanlin-linux-source53-public-ff770f81')
OLD_WORK=Path('/Users/m1/builds/hanlin-linux-ci-controls-ff770f81')
BASE='5773ba9be29a93161c055f54b399319abdff7986'
RAW='48054a37d5c2b184e0407f4e7c0f5b75b6f4b3c0'
PREFIX='docs/runtime/linux/remaining53-local-results-20261209'
DEST=WORK/PREFIX
PRIVATE=Path('/Users/m1/builds/hanlin-linux-remaining53-result-preparation-ff770f81')
ORDER=['ada','bash','gcc-01','gcc-02','git','openssl','zstd']
OUTER_NAMES=['dispatch-result.json','sentinel-job.json','root-closeout.json','dispatch-start.json','collector.stdout','collector.stderr']
def sha(data):return hashlib.sha256(data).hexdigest()
def enc(value):return (json.dumps(value,indent=2,sort_keys=True,allow_nan=False)+'\n').encode()
def git(*args,data=None):
    return subprocess.run(['git','--no-optional-locks','-C',str(WORK),*args],input=data,stdout=subprocess.PIPE,stderr=subprocess.PIPE,check=True,timeout=30).stdout
def frozen(path):
    n=int(git('cat-file','-s',RAW+':'+path));assert 0<=n<=8*1024*1024
    b=git('cat-file','blob',RAW+':'+path);assert len(b)==n
    oid=git('rev-parse',RAW+':'+path).decode().strip()
    assert hashlib.sha1(b'blob '+str(len(b)).encode()+b'\0'+b).hexdigest()==oid
    assert b'\0' not in b;b.decode('utf-8')
    return b,{'privateCommit':RAW,'path':path,'bytes':len(b),'sha256':sha(b),'gitBlobID':oid}
assert git('rev-parse','HEAD').decode().strip()==BASE and not git('status','--porcelain').strip()
assert subprocess.check_output(['git','rev-parse','HEAD'],cwd=str(OLD_WORK)).decode().strip()==RAW
assert not DEST.exists()
manifest_raw,manifest_identity=frozen(PREFIX+'/manifest.json')
assert sha(manifest_raw)=='3147cfcf5f7d96b2beb6f98e96632a1462a6d8c9ddb8ec8d948c7fccf016f3cb'
manifest=json.loads(manifest_raw);payload={};private_ident={}
for row in manifest['files']:
    path=row['path'];assert not Path(path).is_absolute() and '..' not in Path(path).parts
    b,i=frozen(PREFIX+'/'+path);assert len(b)==row['bytes'] and sha(b)==row['sha256']
    payload[path]=b;private_ident[path]=i
assert len(payload)==337
raw_closure=json.loads(payload['closure.json'])
raw_ledger=json.loads(payload['ledger-delta.json'])
assert raw_closure['status']=='ALL_FIFTY_THREE_EXACT_ORIGINAL_LOCAL_INPUT_RECORDS_BOUND'
assert raw_closure['sourceCommit']==BASE and raw_closure['newDistinctLiteralRows']==53
assert raw_ledger['literalChecksumRowAccountingOnly']['withReferencedCustodyBefore']==148
assert raw_ledger['literalChecksumRowAccountingOnly']['withReferencedCustodyAfter']==201
assert sha(payload['ledger-delta.json'])=='8603514093b190fdbbe70df9bb1231c0ab1e861e1d929aa845e7edefcbf7f43d'
assert [a['profile'] for a in raw_closure['attempts']]==ORDER
excluded=[];projections=[];public_attempts=[];bindings=[]
private_origin_map={c['path']:c['origin'] for c in json.loads(payload['copy-map.json'])['copies']}
for a in raw_closure['attempts']:
    name=a['profile'];outer={}
    evidence=[]
    for filename in OUTER_NAMES:
        rel=name+'/dispatch/'+filename
        raw=payload.pop(rel);ident=private_ident[rel]
        if filename.endswith('.json'):outer[filename]=json.loads(raw)
        item={**ident,'privateOriginalPath':private_origin_map[rel],
              'payloadPublished':False,'reason':'Original observed outer/process/terminal record remains private'}
        excluded.append(item);evidence.append(item)
    d=outer['dispatch-result.json'];t=outer['sentinel-job.json'];c=outer['root-closeout.json']
    assert d['exitCode']==0 and t['ok'] and t['job']['status']=='succeeded'
    assert d['expectedCommit']==BASE and d['collectorSHA256']==a['source']['sha256']
    assert c['authenticatedInputs']==a['authenticatedInputs'] and c['summarySHA256']==a['summary']['sha256']
    assert d['pid']==c['savedPID']==a['pid']
    safe={
      'schema':1,'type':'SAFE_PROJECTION_OF_PRIVATE_SAVED_OUTER_RECORDS','profile':name,'originPackage':a['originPackage'],
      'executedControllerCommit':BASE,'source':a['source'],'specification':a['specification'],
      'summary':a['summary'],'originalCaptureManifest':a['originalCaptureManifest'],
      'httpRequests':a['httpRequests'],'authenticatedInputs':a['authenticatedInputs'],
      'decodedBytes':a['decodedBytes'],'rawResponseBytes':a['rawResponseBytes'],
      'observedOutcome':{'jobSucceeded':True,'jobExitCode':t['job']['exit_code'],'outerExitCode':d['exitCode'],
       'collectorStatus':a['collectorStatus'],'sourceAndSpecificationUnchanged':c['sourceAndSpecUnchanged'],
       'outerTimedOut':bool(d.get('outerTimedOut',False)),'originalRetries':d['retryCount'],
       'originalSignalActionCount':len(d['actions']),'savedTerminalOutputTruncated':t['job']['output_truncated']},
      'bounds':{'sentinelSeconds':t['job']['timeout_s'],'outerWaitSeconds':d['outerProcessDeadlineSeconds'],
       'terminationGraceSeconds':d['terminationGraceSeconds'],'killGraceSeconds':d['killGraceSeconds']},
      'custodyDurationsOnly':{'collectorSeconds':a['collectorSeconds'],'outerSeconds':a['outerSeconds'],'sentinelSeconds':a['sentinelSeconds']},
      'savedCleanup':{'normalLeaderReaped':c['normalLeaderReaped'],
       'oneLaterNumericPIDObservedAbsent':c['laterNumericPIDProbe']=={'exit':1,'stdout':'','stderr':''},
       'ownedTemporaryDirectoryEmpty':c['tmpEmpty'],'arbitraryDescendantOrHostClearanceClaimed':False},
      'rootSerialNextDecisionAccepted':c['acceptedForSerialNextDecision'],
      'privateRawEvidence':evidence,
      'omittedObservedFields':['PID','PGID','argv','environment','captured start/finish identities','raw terminal/stdout/stderr'],
      'derivedProjectionNotOriginalRawJSON':True,'originalRawBytesRewritten':False,
      'privateOriginalValidationReplayed':False,'processOrJobQueried':False,
      'productAcceptance':False,'distributionAllowed':False}
    rel=name+'/outer-projection.json';payload[rel]=enc(safe)
    pident={'path':rel,'bytes':len(payload[rel]),'sha256':sha(payload[rel])};projections.append(pident)
    allowed=['profile','originPackage','controllerCommit','summary','originalCaptureManifest','originalCapturePayloadCount',
             'source','specification','sourceScope','collectorStatus','httpRequests','authenticatedInputs','decodedBytes','rawResponseBytes',
             'collectorSeconds','outerSeconds','sentinelSeconds','sentinelTimeoutSeconds','normalLeaderReaped',
             'signalsSentByOriginalOuter','rootAcceptedOnlyForSerialNextDecision','oneSavedLaterNumericPIDProbeAbsent',
             'savedTmpEmpty','arbitraryDescendantOrHostClearanceClaimed','requestRetries','alternateRequests','profileQualified']
    pa={k:a[k] for k in allowed};pa['safeOuterProjection']=pident
    pa['observedPIDArgvEnvironmentAndStartIdentitiesPublished']=False
    public_attempts.append(pa)
    bindings.append({'profile':name,'projection':pident,'privateRawEvidence':evidence,
      'fieldMapping':{
       'observedOutcome':'Only listed outcome/limit booleans and scalar status values from private dispatch/terminal/closeout',
       'savedCleanup':'Private normal-leader and empty probe/tmp observations projected without observed PID',
       'sourceAndCounts':'Correspondence to the already-validated private closure attempt and saved closeout',
       'durations':'Derived custody durations; no raw JSON identity claim'},
      'privateObservedPIDEqualityCheckedOnlyForProjectionCorrespondence':True,
      'originalRequestOrAuthenticationValidationReplayed':False,'rawCapturesCopiedUnchanged':True})
assert len(excluded)==42 and len(projections)==7
old_reader_rel='analysis/retain-result-text.py'
old_reader=payload.pop(old_reader_rel)
assert sha(old_reader)=='d193e614da15859b1bfc41e7c2f890b4381a54a43c58bece32c9e7d53d8b528f'
payload['analysis/private-retention-reader-reference.json']=enc({
 'schema':1,'type':'PRIVATE_ALREADY_EXECUTED_RETENTION_SOURCE_REFERENCE',
 'source':private_ident[old_reader_rel],'sourcePayloadPublished':False,
 'reason':'The historical private reader source includes observed terminal/job binding literals; this public projection retains only its identity.',
 'originalValidationExecutionCount':1,'rerunForPublicProjection':False})
capture_paths=sorted(k for k in payload if '/capture/' in k)
assert len(capture_paths)==286
assert all(payload[k]==git('cat-file','blob',RAW+':'+PREFIX+'/'+k) for k in capture_paths)
closure=dict(raw_closure)
closure['status']='ALL_FIFTY_THREE_SAVED_RECORDS_BOUND_PUBLIC_SAFE_PROJECTION'
closure['attempts']=public_attempts
closure['publicRawTextCopies']=286
closure['privateValidatedRawTextCopies']=328
closure['publicOuterProjectionCount']=7
closure['privateOuterRawFileCount']=42
closure['observedOuterPIDArgvEnvironmentStartIdentitiesPublished']=False
closure['rawTerminalOrOuterStreamsPublished']=False
closure['privateValidation']={'commit':RAW,'manifest':manifest_identity,'closure':private_ident['closure.json'],
 'source':private_ident[old_reader_rel],'status':raw_closure['status'],'alreadyExecutedOnce':True,'replayed':False,
 'privateCommitMustNotBePublicAncestor':True}
closure['publicProjectionMethod']='Separate sibling off executed source parent; exact original source/API blobs plus whitelisted outer projections and private hashes.'
closure['originalRawEvidenceUnchanged']=True
closure['rootAcceptancePendingIndependentResultReviewAndIntake']=True
payload['closure.json']=enc(closure)
copies=[r for r in json.loads(payload['copy-map.json'])['copies'] if '/capture/' in r['path']]
assert len(copies)==286
payload['copy-map.json']=enc({'schema':1,'copies':copies,'rawCaptureCopies':286,
 'scope':'Original source/API capture bytes only. Observed outer/process/start/terminal raw data remains private.',
 'privateOuterRawFilesExcluded':42,'derivedOuterProjectionCount':7,
 'privateOriginalValidation':private_ident['closure.json'],'rawSourceOrAPIPayloadsModified':False})
payload['analysis/root-terminal-handoff.json']=enc({
 'schema':1,'rootFinalState':'ALL_DONE','executedControllerCommit':BASE,'allSevenTerminalHandoffsRequiredBeforeReader':True,
 'scope':'Safe identity projection of the already-closed private handoff; original job/process/start/terminal fields remain private.',
 'profiles':[{'profile':a['profile'],'originPackage':a['originPackage'],'authenticatedInputs':a['authenticatedInputs'],
  'safeOuterProjection':projections[n],'rawIdentities':bindings[n]['privateRawEvidence']} for n,a in enumerate(raw_closure['attempts'])],
 'capturedIdentifiersOrRawTerminalPublished':False})
method=json.loads(payload['analysis/retention-method.json'])
method['privateOriginalRetainedValidation']={'commit':RAW,'closure':private_ident['closure.json'],'source':private_ident[old_reader_rel],'executedOnce':True}
method['publicProjectionIsSeparatePostprocessing']=True
method['originalValidationReplayedForProjection']=False
method['rawOuterRecordsPublished']=False
method['publicProjectionCorrespondenceVerifiedFromPrivateFrozenRecords']=True
payload['analysis/retention-method.json']=enc(method)
payload['analysis/excluded-private-outer-records.json']=enc({
 'schema':1,'scope':'Exact42 raw outer records excluded from this public sibling; originals and their private Git closure are unchanged.',
 'privateCommit':RAW,'files':excluded,'count':42,'privateCommitMustNotBePublicAncestor':True,
 'omittedObservedFields':['PID','PGID','argv','environment','captured start/finish identities','raw terminal/stdout/stderr']})
payload['analysis/public-projection-bindings.json']=enc({
 'schema':1,'profiles':bindings,'rawCaptureCount':286,'derivedProjectionCount':7,
 'privateManifest':manifest_identity,'privateClosure':private_ident['closure.json'],
 'allSourceAndAPIBytesUnchanged':True,'reviewerMayUsePrivateInputsWithoutPublishingThem':True,
 'originalRequestOrCollectorOrProcessOrJobOperations':0})
payload['README.md']=("""# Fifty-three original local inputs — safe public evidence

Seven original root-dispatched operations authenticated ada1, bash3, GCC30, GCC15, git2, openssl1 and zstd1. The existing private saved-record validation bound all53 responses and293 capture payloads once, with119,029 decoded source bytes and185,446 raw API-response bytes. This sibling preserves that validation; it does not rerun a collector, authentication, request, job, process probe, test or native operation.

This public set retains286 original source/API capture files byte-for-byte and seven explicit safe outer projections. Forty-two original outer records containing observed process/start/argument/environment/terminal data remain private. Their exact paths and cryptographic identities are listed separately; raw fields are not copied into the projections. Twenty-eight collector/specification/outer-source/review payloads continue to reference canonical custody. Reviewed source argv literals are source; captured execution values remain private.

The original private closure is48054a37d5c2b184e0407f4e7c0f5b75b6f4b3c0. This public sibling starts directly from5773ba9be29a93161c055f54b399319abdff7986, so the private closure is not an ancestor. Its original raw bytes, validation result and private custody remain immutable. Derived projections are identified as derived; they make no raw-JSON byte identity claim. The exact source/API bytes and additive ledger are unchanged.

Both GCC execution profiles map to original origin gcc. Their30/15 sets are disjoint, the frozen complementary sets reconcile, and the shared uncollected archive is counted once. The local mapping adds53 distinct rows to the full148-row prior set, yielding201/266 and65 unresolved. Root acceptance remains pending independent result review and canonical intake. Six source archives and nine Bash appended patches in these origins remain excluded; the separate32 archive hints remain unchanged.

Saved cleanup means normal leader reap, one later numeric PID absence and empty owned temporary directories only, with no arbitrary descendant or host-clearance claim. The source-only snapshots, first authoring failures and their exact attribution remain preserved. No recipe expression, patch, shell body or security behavior is executed or analyzed.

This is ordinary source custody. Complete corresponding source, notice completeness, target-selected build obligations, source-to-binary correspondence, device/product acceptance, legal/security clearance and distribution permission remain unestablished. All such gates remain false.
""").encode()
payload['analysis/prepare-public-projection.py']=Path(__file__).read_bytes()
assert all(not (('/dispatch/' in k) or k==old_reader_rel) for k in payload)
assert len(payload)==305
assert sha(payload['ledger-delta.json'])=='8603514093b190fdbbe70df9bb1231c0ab1e861e1d929aa845e7edefcbf7f43d'
DEST.mkdir(parents=True)
for path,b in payload.items():
    f=DEST/path;f.parent.mkdir(parents=True,exist_ok=True);f.write_bytes(b)
entries=[{'path':k,'bytes':len(v),'sha256':sha(v)} for k,v in sorted(payload.items())]
m={'schema':1,'files':entries,'fileCount':len(entries),'totalBytes':sum(x['bytes'] for x in entries),
 'scope':'Every safe public sibling text payload except this manifest. Original source/API bytes are exact; observed outer raw records remain private.',
 'sourceAndAPITextBytesPreserved':True,'rawCaptureFiles':286,'outerProjections':7,'privateOuterRawFilesExcluded':42,
 'privateCommitExcludedFromAncestry':RAW,'productAcceptance':False,'distributionAllowed':False}
(DEST/'manifest.json').write_bytes(enc(m))
paths=sorted(p for p in DEST.rglob('*') if p.is_file())
assert len(paths)==306
oids=git('hash-object','-w','--stdin-paths',data=('\n'.join(str(p) for p in paths)+'\n').encode()).decode().splitlines()
git('update-index','--index-info',data=''.join('100644 '+oid+'\t'+str(p.relative_to(WORK))+'\n' for p,oid in zip(paths,oids)).encode())
assert git('diff','--cached','--name-only').decode().splitlines()==sorted(str(p.relative_to(WORK)) for p in paths)
git('diff','--cached','--check','--',*[PREFIX+'/'+x for x in ('README.md','closure.json','ledger-delta.json','manifest.json','copy-map.json')])
git('commit','-m','docs(runtime): retain safe public evidence for 53 source inputs')
head=git('rev-parse','HEAD').decode().strip()
assert git('rev-parse','HEAD^').decode().strip()==BASE
assert not git('status','--porcelain').strip()
a=subprocess.run(['git','merge-base','--is-ancestor',RAW,head],cwd=str(WORK));assert a.returncode==1
assert subprocess.check_output(['git','rev-parse','HEAD'],cwd=str(OLD_WORK)).decode().strip()==RAW
files=[{'path':str(p.relative_to(WORK)),'bytes':p.stat().st_size,'sha256':sha(p.read_bytes()),'gitBlobID':oid} for p,oid in zip(paths,oids)]
result={'schema':1,'publicCommit':head,'parent':BASE,'privateCommit':RAW,'privateCommitAncestor':False,
 'publicWorktree':str(WORK),'prefix':PREFIX,'clean':True,'files':files,'publicFileCount':len(files),
 'publicBytes':sum(r['bytes'] for r in files),'manifest':{'bytes':(DEST/'manifest.json').stat().st_size,'sha256':sha((DEST/'manifest.json').read_bytes())},
 'closure':{'bytes':len(payload['closure.json']),'sha256':sha(payload['closure.json'])},
 'ledger':{'bytes':len(payload['ledger-delta.json']),'sha256':sha(payload['ledger-delta.json'])},
 'privateCustody':raw_closure['privateCustody'],'publicRawCaptureFiles':286,'outerProjectionCount':7,
 'excludedPrivateOuterFiles':42,'originalValidationReplayed':False,'collectorOrRequestOrRuntimeOperations':0}
(PRIVATE/'public-freeze.json').write_bytes(enc(result))
print(json.dumps({k:v for k,v in result.items() if k!='files'},sort_keys=True))
