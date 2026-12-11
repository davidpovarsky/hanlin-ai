#!/usr/bin/env python3
"""Prepare three unresolved original npm/pip local inputs with the existing UNIT6 collector; source only."""
import ast
import datetime
import difflib
import hashlib
import json
from pathlib import Path
import re
import subprocess
import urllib.parse

WORK=Path('/Users/m1/builds/hanlin-linux-ci-controls-ff770f81')
HEAD='964d79ac701676fb11605236c7fb8b24806e3b09'
PREFIX='docs/runtime/linux/npm-pip-local-source-20261209'
BASE='8d0ae363524dfd3f16233b7bad224a4143b963a6'
BASE_PREFIX='docs/runtime/linux/musl-local-inputs-unit6-20261208'
BASE_SHA='6017fd1cffa47b46995cd72091972c97df38bda3f4cc6e5e14f940075c49d9eb'
REFERENCE='24aa7058009ff57c1d0363cb8846a91b1dff87ae'
RECIPES='docs/runtime/linux/apk-recipe-recovery-20261208/result/run/requests/'
OUTER_REF='e18bc0373c4f4316cf3165fa585e91613e584f52'
OUTER_PATH=BASE_PREFIX+'/execution/dispatch/dispatch.py'
OUTER_SHA='bc5487757e3d80cdab85af86409acbdcda890513d362f2d711dc18505e3df87e'
LEDGER_PATH='docs/runtime/linux/libffi-python-brotli-results-20261209/ledger-delta.json'
LEDGER_SHA='fc738e1bc54a16c51f1e5ca199e21c80a6e93b0346793e822120978beaf1137b'
ORIGINAL='4dbcbe5d5768fdf8b0b5c0458aa2e01fc280e2d5'
ORIGINAL_PATH='docs/runtime/linux/apk-runtime-sbom-20261208/source-recovery-ledger/result/source-coverage.json'
ORIGINAL_SHA='daba8e818b02fe6f0e61bd12fbe91337372347451574bd7cd9a3637d6117349b'
CONFIG=json.loads('[{"aports": "1f81e150c97ef27dfe07a8739fc128dc3bdab4c9", "archive": "npm-12.2.3.tgz", "authSHA": "1d2ab260e15ecde671903792a2bdc11071985828cb1919d364dbbc344950b3e9", "checksumCount": 3, "excludedAppended": [], "lexicalSHA": "5aafa78487b25f2fda4b635babb48c7523e084cc293132fe6c01d4344d98bea2", "names": ["dont-check-for-last-version.patch", "npmrc"], "origin": "npm", "pkgrel": "0", "pkgver": "12.2.3", "recipeIndex": "26-npm-community", "recipeSHA": "851e0cd22771c614c86d3f1ecc27c2e07c8d89d10aeec916f0f6f26253aaf0e8", "repository": "community", "requestSHA": "d01dcf07d4d62b55dfb9f1d64f5641ed156232f797611d75686603e610e0f698", "sourceFirstLine": "source=\\"https://registry.npmjs.org/npm/-/npm-$pkgver.tgz"}, {"aports": "f9fb1b13f5dc2c04ee1f4659ca2600393581a6f0", "archive": "pip-26.2.1.tar.gz", "authSHA": "0455eb7fbf13aac004bbf3bc28c1cf94c47e201e34ff8a53bcff327d30584f71", "checksumCount": 2, "excludedAppended": [], "lexicalSHA": "4797bd3679c65ff62b626c03e02069cb5f43901557b7796fcbe995c73aa451d5", "names": ["certifi-cacert-2026.10.23.patch"], "origin": "py3-pip", "pkgrel": "1", "pkgver": "26.2.1", "recipeIndex": "30-py3-pip-main", "recipeSHA": "37a2fcae59156f5bd448d739a6a21f9c2f49385667a59825ff961a801b66b745", "repository": "main", "requestSHA": "1015feead81e64eea3eabe043153dcf7d1730f16ecd8d80951a0ed22c4643271", "sourceFirstLine": "source=\\"https://github.com/pypa/pip/archive/$pkgver/pip-$pkgver.tar.gz"}]')


def git(*args):
    return subprocess.check_output(['git',*args],cwd=WORK,timeout=15)

def sha(data):
    return hashlib.sha256(data).hexdigest()

def enc(data):
    return (json.dumps(data,indent=2,sort_keys=True)+'\n').encode()

def blob(commit,path,expected,maximum=256*1024):
    identity=commit+':'+path
    assert git('cat-file','-t',identity).strip()==b'blob'
    size=int(git('cat-file','-s',identity))
    assert 0<=size<=maximum
    data=git('cat-file','blob',identity)
    assert len(data)==size and sha(data)==expected
    oid=git('rev-parse',identity).decode().strip()
    assert hashlib.sha1(b'blob '+str(size).encode()+b'\0'+data).hexdigest()==oid
    return data,{'gitCommit':commit,'path':path,'bytes':size,'sha256':sha(data),'gitBlobID':oid}

def once(text,old,new):
    assert text.count(old)==1,(old,text.count(old))
    return text.replace(old,new)

def definitions(text):
    lines=text.splitlines(keepends=True)
    return {n.name:{'ast':ast.dump(n,include_attributes=False),
                    'text':''.join(lines[n.lineno-1:n.end_lineno])}
            for n in ast.parse(text).body if isinstance(n,(ast.FunctionDef,ast.AsyncFunctionDef,ast.ClassDef))}

def string_normalized(text):
    tree=ast.parse(text)
    for node in ast.walk(tree):
        if isinstance(node,ast.Constant) and isinstance(node.value,str):
            node.value='<string literal>'
    return ast.dump(tree,include_attributes=False)

assert git('rev-parse','HEAD').decode().strip()==HEAD
assert not git('status','--porcelain').strip()
target=WORK/PREFIX
assert not target.exists()
baseline_raw,baseline_id=blob(BASE,BASE_PREFIX+'/collect_support.py',BASE_SHA)
baseline=baseline_raw.decode()
spec_raw,_=blob(BASE,BASE_PREFIX+'/specification.json','44ef15c95cc84c0838e826d0b79d42b9833fc5e7bf24fe92d40a50acc3442da6')
base_spec=json.loads(spec_raw)
outer_raw,outer_id=blob(OUTER_REF,OUTER_PATH,OUTER_SHA)
ledger_raw,ledger_id=blob(HEAD,LEDGER_PATH,LEDGER_SHA)
ledger=json.loads(ledger_raw)
assert ledger['literalChecksumRowAccountingOnly']['withReferencedCustodyAfter']==114
assert ledger['literalChecksumRowAccountingOnly']['total']==266
# Reconstruct only saved row identities. No old source/archive payload is opened.
original_raw,original_id=blob(ORIGINAL,ORIGINAL_PATH,ORIGINAL_SHA,2*1024*1024)
original=json.loads(original_raw)
groups={g['originPackage']:g for g in original['originGroups']}
assert len(groups)==40 and original['counts']['literalChecksumRows']==266
all_rows={(g['originPackage'],r['filename'],r['declaredSHA512']):r for g in original['originGroups'] for r in g['literalChecksumRows']}
assert len(all_rows)==266
custodied={key for key,row in all_rows.items() if row['custody']!='NOT_ESTABLISHED_IN_REFERENCED_RECOVERY_EVIDENCE'}
assert len(custodied)==original['counts']['literalChecksumRowsWithReferencedCustody']==76
chain=[];record=ledger;ref=ledger_id
for depth in range(8):
    rows=record.get('rows')
    if rows is None:
        rows=[record]
    normalized=[]
    for row in rows:
        origin=row.get('originPackage',record.get('originPackage'))
        filename=row.get('declaredFilename',row.get('filename'))
        key=(origin,filename,row['declaredSHA512'])
        assert key in all_rows
        normalized.append(key)
    assert len(normalized)==len(set(normalized))
    account=record['literalChecksumRowAccountingOnly']
    assert account['total']==266 and account['withReferencedCustodyAfter']-account['withReferencedCustodyBefore']==len(normalized)
    chain.append({'reference':ref,'accounting':account,'rows':[{'origin':o,'filename':n,'declaredSHA512':s} for o,n,s in normalized]})
    previous=record.get('precedingAdditiveDelta')
    if previous is None:
        break
    data,ref=blob(previous['gitCommit'],previous['path'],previous['sha256'],2*1024*1024)
    assert len(data)==previous['bytes']
    record=json.loads(data)
else:
    raise AssertionError('saved additive chain exceeds fixed bound')
assert len(chain)==7
for entry in reversed(chain):
    account=entry['accounting']
    assert account['withReferencedCustodyBefore']==len(custodied)
    for row in entry['rows']:
        key=(row['origin'],row['filename'],row['declaredSHA512'])
        assert key not in custodied
        assert all_rows[key]['custody']=='NOT_ESTABLISHED_IN_REFERENCED_RECOVERY_EVIDENCE'
        custodied.add(key)
    assert account['withReferencedCustodyAfter']==len(custodied)
assert len(custodied)==114 and len(all_rows)-len(custodied)==152
base_defs=definitions(baseline)
assert len(base_defs)==20
files={};profiles=[];outer_map=[];scopes=[];reference_count=0

for c in CONFIG:
    origin=c['origin'];count=len(c['names'])
    assert count=={'npm':2,'py3-pip':1}[origin]
    assert c['repository']=={'npm':'community','py3-pip':'main'}[origin]
    prefix=PREFIX+'/'+origin
    output='/Users/m1/builds/hanlin-linux-'+origin+'-local-inputs-ff770f81-r1'
    outer_output='/Users/m1/builds/hanlin-linux-'+origin+'-local-inputs-dispatch-ff770f81'
    assert not Path(output).exists() and not Path(output).is_symlink()
    assert not Path(outer_output).exists() and not Path(outer_output).is_symlink()
    loaded={};references=[];identities={}
    for name,key in [('APKBUILD','recipeSHA'),('lexical-declarations.json','lexicalSHA'),
                     ('authenticated-source.json','authSHA'),('request.json','requestSHA')]:
        raw,identity=blob(REFERENCE,RECIPES+c['recipeIndex']+'/'+name,c[key])
        identities[name]=identity;references.append(identity)
        loaded[name]=raw.decode() if name=='APKBUILD' else json.loads(raw)
    group=groups[origin];references.append(original_id)
    assert group['aportsCommitDeclared']==c['aports']
    assert group['exactRecipe']['sha256']==c['recipeSHA']
    recipe=loaded['APKBUILD'];decl=loaded['lexical-declarations.json']['declarations']
    auth=loaded['authenticated-source.json'];request=loaded['request.json']
    assert auth['ref']==auth['commit_id']==c['aports']
    assert auth['file_path']==c['repository']+'/'+origin+'/APKBUILD'
    assert auth['content_sha256']==auth['decodedSHA256']==c['recipeSHA']
    assert auth['blob_id']==auth['computedGitBlob']==identities['APKBUILD']['gitBlobID']
    assert auth['size']==auth['decodedBytes']==len(recipe.encode())
    recipe_url='https://gitlab.alpinelinux.org/api/v4/projects/alpine%2Faports/repository/files/'+urllib.parse.quote(auth['file_path'],safe='')+'?ref='+c['aports']
    assert request['url']==recipe_url and request['expectedPath']==auth['file_path']
    assert request['expectedAportsCommit']==c['aports'] and request['method']=='GET'
    for key,value in [('pkgname',origin),('pkgver',c['pkgver']),('pkgrel',c['pkgrel'])]:
        assert [d['literalValueIfUnambiguous'] for d in decl if d['name']==key]==[value]
    source_decl=[d for d in decl if d['name']=='source']
    assert len(source_decl)==1 and source_decl[0]['simpleLexicalCaptureComplete']
    raw_source=source_decl[0]['rawAssignmentOrFirstLine']
    assert raw_source in recipe
    lines=raw_source.splitlines()
    assert lines[0]==c['sourceFirstLine'] and lines[-1].strip()=='"'
    assert [line.strip() for line in lines[1:-1] if line.strip()]==c['names']
    assert all(re.fullmatch(r'[A-Za-z0-9_.+-]+',name) and '/' not in name and '..' not in name for name in c['names'])
    pairs=re.findall(r'(?m)^([0-9a-f]{128})  ([^\s]+)\s*$',recipe)
    checksums={name:value for value,name in pairs}
    assert len(pairs)==len(checksums)==c['checksumCount']
    assert set(checksums)==set(c['names'])|{c['archive']}|set(c['excludedAppended'])
    sums=[d for d in decl if d['name']=='sha512sums']
    assert len(sums)==1 and sums[0]['interpretation']=='LITERAL_ONLY_NO_SHELL_EVALUATION'
    assert re.findall(r'(?m)^([0-9a-f]{128})  ([^\s]+)\s*$',sums[0]['literalValueIfUnambiguous'])==pairs
    assert decl==group['rawRecipeDeclarations']
    assert group['exactRecipe']['gitBlob']==identities['APKBUILD']['gitBlobID']
    ledger_checksums={r['filename']:r['declaredSHA512'] for r in group['literalChecksumRows']}
    assert ledger_checksums==checksums and len(group['literalChecksumRows'])==len(checksums)
    for name in c['names']:
        key=(origin,name,checksums[name])
        assert key in all_rows and key not in custodied
        assert all_rows[key]['custody']=='NOT_ESTABLISHED_IN_REFERENCED_RECOVERY_EVIDENCE'
    assert (origin,c['archive'],checksums[c['archive']]) not in custodied
    assert not c['excludedAppended']
    # The original archive remains uncollected; no archive payload/metadata read is needed.
    source=baseline
    constants={'LEXICAL_PATH':identities['lexical-declarations.json']['path'],'LEXICAL_SHA':c['lexicalSHA'],
      'AUTHENTICATION_PATH':identities['authenticated-source.json']['path'],'AUTHENTICATION_SHA':c['authSHA'],
      'RECIPE_PATH':identities['APKBUILD']['path'],'RECIPE_SHA':c['recipeSHA'],
      'RECIPE_BLOB':identities['APKBUILD']['gitBlobID'],'APORTS_COMMIT':c['aports'],'PREFIX':prefix}
    for key,value in constants.items():
        pattern=r'(?m)^'+key+r' = [^\n]+$'
        assert len(re.findall(pattern,source))==1
        source=re.sub(pattern,lambda m:key+' = '+repr(value),source)
    source=once(source,
      '"""One bounded exact-recipe musl local-input custody operation; never applies or executes source inputs."""',
      '"""One bounded exact-recipe '+origin+' local-input custody operation; never applies or executes source inputs."""')
    source=once(source,"OUTPUT = Path('/Users/m1/builds/hanlin-linux-musl-local-inputs-ff770f81-r1')",'OUTPUT = Path('+repr(output)+')')
    source=once(source,'MAX_REQUESTS = 14','MAX_REQUESTS = '+str(count))
    start=source.index('ALLOWED_FILES = frozenset((');end=source.index('\n))',start)+3
    source=source[:start]+'ALLOWED_FILES = frozenset((\n'+''.join('    '+repr(name)+',\n' for name in c['names'])+'))'+source[end:]
    purpose='exact-'+origin+'-local-input-custody-profile'
    source=once(source,"'exact-musl-local-input-custody-unit6'",repr(purpose))
    source=source.replace("'main/musl/","'"+c['repository']+"/"+origin+"/")
    source=once(source,"(('pkgname', 'musl'), ('pkgver', '1.2.6'), ('pkgrel', '7'))",
      repr((('pkgname',origin),('pkgver',c['pkgver']),('pkgrel',c['pkgrel']))))
    source=once(source,repr('source="https://musl.libc.org/releases/musl-$pkgver.tar.gz'),repr(c['sourceFirstLine']))
    source=once(source,"'Exact14 declared local names; no source URL or shell evaluation'",
      repr('Exact '+str(count)+' declared initial local names; no source URL or shell evaluation'))
    excluded=[c['archive']]+c['excludedAppended']
    source=once(source,"require(len(checksums) == 15 and set(checksums) == ALLOWED_FILES | {'musl-1.2.6.tar.gz'},",
      'require(len(checksums) == '+str(c['checksumCount'])+' and set(checksums) == ALLOWED_FILES | {'+', '.join(repr(x) for x in excluded)+'},')
    source=once(source,"'Exact original15 checksum rows; archive is excluded from this unit'",
      repr('Exact original '+str(c['checksumCount'])+' checksum rows; archive'+(' and three appended upstream patches' if c['excludedAppended'] else '')+' excluded'))
    source=once(source,"'Exact frozen14-input scope, recipe order and original SHA512'",
      repr('Exact frozen '+str(count)+'-input scope, recipe order and original SHA512'))
    source=once(source,"limits = {'maximum_requests': 14,","limits = {'maximum_requests': "+str(count)+",")
    source=once(source,"row = {'origin': 'musl',","row = {'origin': "+repr(origin)+",")
    source=once(source,"'Exact14-file completion required'",repr('Exact '+str(count)+'-file completion required'))
    assert source.count('ALL_14_EXACT_RECIPE_SUPPORT_CONTENTS_AUTHENTICATED')==2
    source=source.replace('ALL_14_EXACT_RECIPE_SUPPORT_CONTENTS_AUTHENTICATED','ALL_'+str(count)+'_EXACT_RECIPE_SUPPORT_CONTENTS_AUTHENTICATED')
    defs=definitions(source)
    assert set(defs)==set(base_defs)
    changed=[name for name in defs if defs[name]['ast']!=base_defs[name]['ast']]
    assert changed==['validate_spec','run']
    unchanged=[name for name in defs if name not in changed]
    assert len(unchanged)==18 and all(defs[name]['text']==base_defs[name]['text'] for name in unchanged)
    assert string_normalized(defs['run']['text'])==string_normalized(base_defs['run']['text'])
    assert [ast.dump(n,include_attributes=False) for n in ast.parse(source).body if isinstance(n,(ast.Import,ast.ImportFrom))]==[
      ast.dump(n,include_attributes=False) for n in ast.parse(baseline).body if isinstance(n,(ast.Import,ast.ImportFrom))]
    source_raw=source.encode();collector_sha=sha(source_raw)
    limits=dict(base_spec['limits']);limits['maximum_requests']=count
    rows=[{'filename':name,'path':c['repository']+'/'+origin+'/'+name,
      'url':'https://gitlab.alpinelinux.org/api/v4/projects/alpine%2Faports/repository/files/'+urllib.parse.quote(c['repository']+'/'+origin+'/'+name,safe='')+'?ref='+c['aports'],
      'expectedSHA512FromExactRecipe':checksums[name],'expectedBytes':None,'expectedSHA256':None,'status':'NOT_REQUESTED'} for name in c['names']]
    spec={'schema':1,'purpose':purpose,'collector_sha256':collector_sha,'output_root':output,'limits':limits,'inputs':rows}
    spec_raw=enc(spec)
    delta=''.join(difflib.unified_diff(baseline.splitlines(keepends=True),source.splitlines(keepends=True),
      fromfile=BASE+':'+BASE_PREFIX+'/collect_support.py',tofile=prefix+'/collect_support.py'))
    scope={'schema':1,'status':'PREPARED_NOT_REQUESTED','originPackage':origin,
      'installedPackagesInClosedLedger':group['packages'],
      'exactRecipe':identities['APKBUILD'],'aportsRevision':c['aports'],'rawInitialSourceDeclaration':raw_source,
      'sourceDeclarationLines':{'start':source_decl[0]['startLine'],'end':source_decl[0]['endLine']},
      'selectedLiteralLocalInputs':rows,'selectedLocalInputCount':count,'originalChecksumRowCount':len(pairs),
      'allOriginalChecksumRows':[{'filename':name,'declaredSHA512':value} for value,name in pairs],
      'excludedUncollectedArchive':{'filename':c['archive'],'declaredSHA512':checksums[c['archive']],
        'originalSourceFirstLine':c['sourceFirstLine'],'referencedCustodyEstablished':False,
        'archivePayloadOpened':False,'archiveRequestPrepared':False},
      'excludedAppendedUpstreamPatches':[{'filename':name,'declaredSHA512':checksums[name],
        'reason':'Outside initial literal local-source block; no append-loop evaluation or upstream-patch request.'} for name in c['excludedAppended']],
      'rawControlFlowHintsNotEvaluated':group['controlFlowLexicalHintsNotEvaluated'],
      'countsAreFilenameClassificationsOnly':True,'patchFilenameCount':sum(x.endswith('.patch') for x in c['names']),
      'otherSupportFilenameCount':sum(not x.endswith('.patch') for x in c['names']),
      'networkRequests':0,'testsExecuted':0,'sourceExecuted':False,'archivePayloadOperations':0,
      'sourceOrPatchBehaviorAnalyzed':False,'conditionalRecipeScopeEvaluated':False,
      'noticeInventoryComplete':False,'completeCorrespondingSource':False,
      'limits':['Literal checksum custody is not target-selected build-input or complete corresponding-source proof.',
        'No source, shell, patch, control flow, build or security behavior is evaluated or executed.',
        'Received original text headers/notices stay byte-exact; checksum custody is not redistribution approval.']}
    reuse={'schema':1,'baseline':baseline_id,'collectorSHA256':collector_sha,
      'definitionsUnchangedInASTAndBytes':unchanged,'changedDefinitions':changed,'allImportsUnchanged':True,
      'runControlStructureUnchangedExceptStringLiterals':True,
      'changeScope':'Fixed recipe identity, initial source/checksum allowlist, counts, output paths and labels only.',
      'authenticationTransportPredecodeBoundsAndDeadlinesUnchanged':True,
      'networkRequests':0,'collectorImports':0,'collectorCalls':0,'testsExecuted':0}
    refs_doc={'schema':1,'documents':references,
      'collectorRechecks':['APKBUILD','lexical-declarations.json','authenticated-source.json'],
      'preparationAlsoCompared':['request.json','original source ledger row identities','saved seven-delta cumulative custody chain'],
      'scope':'Immutable retained Git text only; no source download, archive payload read or recipe evaluation.'}
    plan={'schema':1,'profile':origin,'state':'FROZEN_SOURCE_PENDING_INDEPENDENT_REVIEW_AND_ROOT_DISPATCH',
      'owner':'/root/mac2_inventory','conversationID':'conv-ff770f81be75451e8b0afb40f1d7e7da',
      'sourceBase':HEAD,'collectorSHA256':collector_sha,'specificationSHA256':sha(spec_raw),
      'collectorDeltaSHA256':sha(delta.encode()),'reuseBaseline':baseline_id,'originalOuterBaseline':outer_id,
      'recipeReferenceCommit':REFERENCE,'recipeSHA256':c['recipeSHA'],'aportsRevision':c['aports'],
      'inputCount':count,'inputs':rows,'limits':limits,'outputRoot':output,'outerRoot':outer_output,
      'expectedDownloadedByteSizes':None,'ownedStorageBytes':limits['maximum_owned_bytes'],
      'minimumHostFreeBytes':limits['minimum_host_free_bytes'],'declaredLimitsAreCapsNotPredictedMeasurements':True,
      'noLoadIdleOrOtherJobGate':True,
      'transport':'Original sequential HTTPS GitLab file API at the exact immutable revision; no redirects, proxies, credentials, retries or alternates.',
      'qualification':'Require API ref/commit/path/base64/content SHA256/Git-blob and exact original recipe SHA512 before each row qualifies.',
      'failureDisposition':'Stop first access/rate/hash/path/size/format/deadline failure; no retry, remaining row or subsequent profile.',
      'dispatch':'Root binds a clean reviewed HEAD/spec/review into the original UNIT6 outer by identity/path strings only; nice19, credential-free allowlist,600s child,570s work plus30s closure.',
      'originalOuterConcreteBinding':'PENDING_NEW_SOURCE_FREEZE_AND_NEW_ATTRIBUTED_PEER_REVIEW',
      'cleanupScope':'Original HTTP context and owned evidence closure; unchanged outer manages only its own child on timeout.',
      'originalSourceAndResultFreezesChanged':False,'rootOwnsReplicationAndPublication':True,
      'sourceOrPatchEvaluation':False,'patchApplication':False,'archiveRequests':0,'archiveParsing':False,
      'sourceShellEvaluation':False,'securityBehaviorTests':False,'vulnerabilityReproduction':False,
      'testsExecuted':0,'requestsMadeDuringPreparation':0,'nativeBuildsOrGuestExecutions':0,'signatureOperations':0,
      'G0Approved':False,'legalClearance':False,'securityClearance':False,'completeCorrespondingSource':False,
      'productAcceptance':False,'distributionAllowed':False,
      'excludedAppendedUpstreamPatches':scope['excludedAppendedUpstreamPatches'],
      'unresolvedAfterPotentialCustody':['Target-selected source/build/toolchain obligations and complete notices remain unproven.',
        'Corresponding-source distribution and legal/product acceptance remain open.']}
    sub=origin+'/'
    for name,data in [('collect_support.py',source_raw),('specification.json',spec_raw),
      ('collector-delta.patch',delta.encode()),('reference-bindings.json',enc(refs_doc)),
      ('source-scope.json',enc(scope)),('reuse-analysis.json',enc(reuse)),('plan.json',enc(plan))]:
        files[sub+name]=data
    profiles.append({'profile':origin,'collectorSHA256':collector_sha,'specificationSHA256':sha(spec_raw),
      'planSHA256':sha(files[sub+'plan.json']),'inputCount':count,'outputRoot':output,'outerRoot':outer_output,
      'aportsRevision':c['aports'],'recipeSHA256':c['recipeSHA']})
    outer_map.append({'profile':origin,'sourcePath':prefix+'/collect_support.py','specPath':prefix+'/specification.json',
      'expectedSource':collector_sha,'expectedSpec':sha(spec_raw),'expectedHead':None,'reviewPath':None,
      'expectedReview':None,'outputRoot':output,'outerRoot':outer_output,
      'identityBindingStatus':'PENDING_NEW_FROZEN_HEAD_AND_NEW_ATTRIBUTED_REVIEW',
      'originalControlASTMustRemainUnchanged':True,'oldReviewMustNotBeRelabeled':True})
    scopes.append(scope);reference_count+=len(references)

assert [p['profile'] for p in profiles]==['npm','py3-pip']
assert sum(p['inputCount'] for p in profiles)==3
batch={'schema':1,'status':'SOURCE_PREPARED_ACTUAL_NOT_RUN','profilesInRootDecisionOrder':profiles,
 'rootAloneDispatchesEachOriginalOuter':True,'newBatchRunnerOrScheduler':False,'serialOnly':True,
 'stopAfterFirstNonAcceptingOrUnknownOutcome':True,'maximumProfiles':2,'maximumTotalRequestsIfAllPredecessorsPass':3,
 'limitsPerProfile':{k:v for k,v in base_spec['limits'].items() if k!='maximum_requests'},
 'maximumOwnRetainedStorageBytesAcrossProfiles':2*64*1024**2,'proposedBatchFreeSpaceEnvelopeBytes':3*64*1024**2,
 'envelopeMeaning':'128 MiB maximum own outputs plus original 64 MiB margin; no current capacity observation or guarantee.',
 'maximumTotalCollectorTimeSecondsIfAllProfilesPass':1200,'eachOuterOriginalTimeoutSeconds':600,
 'outerTerminationGraceSeconds':10,'outerKillGraceSeconds':5,'sizesAreProposedCapsNotObservedDownloads':True,
 'currentCoverage':{'reference':ledger_id,'withReferencedCustody':114,'withoutReferencedCustody':152,'total':266},
 'newRowsAfterPreparation':0,'maximumPotentialAdditionalRowsOnlyAfterActualVerifiedCustody':3,
 'hypotheticalCoverageIfAllSelectedRowsLaterQualify':117,'hypotheticalMissingRowsAfter':149,
 'excludedUncollectedArchives':[s['excludedUncollectedArchive'] for s in scopes],
 'excludedUncollectedArchiveCount':2,'excludedUpstreamPatchCount':0,'excludedUpstreamPatches':[],
 'fixedInitialLocalInputsQualified':True,'sourceAppendLoopEvaluated':False,
 'collectorBaseline':baseline_id,'originalOuterBaseline':outer_id,'sourcePreparationRequests':0,
 'testsExecuted':0,'collectorImportsOrExecutions':0,'archivePayloadOperations':0,
 'priorFrozenSourceOrResultFilesChanged':False,'G0Approved':False,'legalClearance':False,
 'securityClearance':False,'completeCorrespondingSource':False,'productAcceptance':False,'distributionAllowed':False}
files['batch-plan.json']=enc(batch)
files['outer-preparation.json']=enc({'schema':1,'status':'PREPARED_IDENTITY_MAP_NOT_EXECUTABLE_DISPATCH',
 'baseline':outer_id,'profiles':outer_map,
 'deferredReason':'Execution HEAD and new attributed review hash do not exist before source freeze/review; do not invent them or relabel old approval.',
 'perProfileOriginalOuterCopyMustBeReviewedBeforeRootDispatch':True,
 'outputOrOuterDirectoriesCreated':False,'newExecutor':False,'networkRequests':0})
# Original outer is referenced by its immutable Git identity, without another payload copy.
files['cumulative-custody-binding.json']=enc({'schema':1,'originalLedger':original_id,
 'savedAdditiveChainNewestFirst':chain,'custodiedRowsBefore':114,'missingRowsBefore':152,'total':266,
 'allCumulativeRowIdentitiesDistinctAndInOriginalLedger':True,
 'selectedRows':[{'origin':s['originPackage'],'filename':r['filename'],
   'declaredSHA512':r['expectedSHA512FromExactRecipe'],'alreadyReferenced':False}
   for s in scopes for r in s['selectedLiteralLocalInputs']],
 'selectedRowsAreOriginalUnresolvedAndNotPreviouslyCollectedInReferencedChain':True,
 'separateArchivedObjectCountNotReinterpretedAsSourceRows':True,
 'archiveObjectsReopened':0,'priorLedgerOrPayloadChanged':False})
files['prepare_profiles.py']=Path(__file__).read_bytes()
files['README.md']=('''# Original local inputs for npm and pip

This source-only preparation reuses the original UNIT6/UNIT2 fixed GitLab API collector for three unresolved inputs from retained authenticated recipes. It makes no request, imports no collector and applies or executes no source or patch. The completed eight-input result and all earlier source/results remain immutable.

| Root decision order | Exact original recipe | Fixed repository path | Initial local inputs | Original archive excluded |
|---|---|---|---:|---|
| 1 | npm 12.2.3-r0 | community/npm | 2 | npm-12.2.3.tgz |
| 2 | py3-pip 26.2.1-r1 | main/py3-pip | 1 | pip-26.2.1.tar.gz |

The selected names are dont-check-for-last-version.patch and npmrc for npm, and certifi-cacert-2026.10.23.patch for pip. Each appears literally in the initial source block and has a literal original SHA512. The community/npm path is authenticated from the saved recipe/API identity and embedded as a fixed string; it adds no new API route, discovery, option or package manager.

The original 40-origin ledger and seven saved additive deltas establish 114 distinct referenced checksum rows out of 266. Each proposed row is an original unresolved identity absent from that full set. Preparation adds zero custody rows. A later accepted result for all three would bring referenced rows to 117 and leave 149 missing. These counts concern literal recipe declarations, not target-selected build completeness or complete corresponding source. Prior archive objects are not reopened or reinterpreted as source-row counts.

The two fixed profiles preserve all 18 original helper/class definitions in source bytes and AST, including HTTP, base64 bounds, ref/path/content/Git-blob/SHA512 authentication, evidence writing and deadlines. Only fixed identities, allowlists, counts and labels in validate_spec and run change. No collector is imported, and no new downloader, parser, batch runner, package manager, updater or runtime is introduced.

Each profile permits only its 2 or 1 sequential official requests at the exact original aports revision. Original caps remain: 20 seconds per request; 570 seconds work plus 30 seconds closure; 1 MiB decoded per file; 2 MiB response per file; 8 MiB aggregate decoded; 16 MiB aggregate responses; 64 MiB owned storage. The prospective serial envelope is 128 MiB retained outputs plus the original 64 MiB margin. These are caps, not observations or a current capacity guarantee. The first access/rate/hash/path/size/format/deadline failure stops the profile and all subsequent root decisions.

Root remains the sole dispatcher. The original outer is referenced by immutable Git identity; concrete copies must bind the final clean source HEAD and a new attributed review before any operation. Pending maps do not invent review or execution identities. Preparation creates no active output or outer directory.

Both original source archives, transitive build/toolchain inputs and full notice obligations remain unresolved. This is source custody only: no package installation, npm/pip behavior change, certificate/trust modification, patch application, source evaluation, tests, security behavior analysis or vulnerability reproduction. The stopped AWK lane is excluded. Received original headers/notices would be retained byte-for-byte. No G1 correspondence, G0/legal/security clearance, product acceptance or distribution permission is granted.
''').encode()
files['preparation.json']=enc({'schema':1,'finishedAtUTC':datetime.datetime.now(datetime.timezone.utc).isoformat(),
 'baseHead':HEAD,'profiles':profiles,'sourceOnly':True,'networkRequests':0,'testsExecuted':0,
 'collectorImportsOrCalls':0,'archivePayloadOperations':0,'retainedReferenceCount':reference_count,
 'newFunctionDefinitions':0,'perProfileUnchangedDefinitions':18,'perProfileChangedDefinitions':['validate_spec','run'],
 'sourceOnlyAuthoringScriptSHA256':sha(files['prepare_profiles.py']),
 'outerIdentityMapPendingNewReview':True,'priorFilesChanged':False})
manifest={'schema':1,'purpose':'Source-only exact three unresolved npm/pip local inputs',
 'files':[{'path':p,'bytes':len(b),'sha256':sha(b)} for p,b in sorted(files.items())],
 'sourceBase':HEAD,'actualRequests':0,'collectorExecuted':False,'testsExecuted':0,'archivePayloadOperations':0}
files['manifest.json']=enc(manifest)
assert sum(len(b) for b in files.values())<512*1024
target.mkdir(parents=True,exist_ok=False)
for rel,data in sorted(files.items()):
    path=target/rel;path.parent.mkdir(parents=True,exist_ok=True)
    with path.open('xb') as stream:stream.write(data)
print(json.dumps({'status':'SOURCE_PREPARATION_ONLY','baseHead':HEAD,'prefix':PREFIX,'fileCount':len(files),
 'totalBytes':sum(len(b) for b in files.values()),'profiles':profiles,
 'manifestSHA256':sha(files['manifest.json']),'batchPlanSHA256':sha(files['batch-plan.json']),
 'outerPreparationSHA256':sha(files['outer-preparation.json']),
 'networkRequests':0,'testsExecuted':0,'collectorImportsOrCalls':0,'archivePayloadOperations':0},sort_keys=True))
