#!/usr/bin/env python3
"""Prepare eight unresolved original local inputs with the existing UNIT6 collector; source only."""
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
HEAD='f398587cb0a065e1fd2ad9c0f2e50216b7dfcf92'
PREFIX='docs/runtime/linux/libffi-python-brotli-source-20261209'
BASE='8d0ae363524dfd3f16233b7bad224a4143b963a6'
BASE_PREFIX='docs/runtime/linux/musl-local-inputs-unit6-20261208'
BASE_SHA='6017fd1cffa47b46995cd72091972c97df38bda3f4cc6e5e14f940075c49d9eb'
REFERENCE='24aa7058009ff57c1d0363cb8846a91b1dff87ae'
RECIPES='docs/runtime/linux/apk-recipe-recovery-20261208/result/run/requests/'
OUTER_REF='e18bc0373c4f4316cf3165fa585e91613e584f52'
OUTER_PATH=BASE_PREFIX+'/execution/dispatch/dispatch.py'
OUTER_SHA='bc5487757e3d80cdab85af86409acbdcda890513d362f2d711dc18505e3df87e'
LEDGER_PATH='docs/runtime/linux/ordinary-local-source-results-20261209/ledger-delta.json'
LEDGER_SHA='f03bded1aac06391af2bad4307bf8cb9f6dd67b84f059601e76cd793e6c3950c'
ORIGINAL='4dbcbe5d5768fdf8b0b5c0458aa2e01fc280e2d5'
ORIGINAL_PATH='docs/runtime/linux/apk-runtime-sbom-20261208/source-recovery-ledger/result/source-coverage.json'
ORIGINAL_SHA='daba8e818b02fe6f0e61bd12fbe91337372347451574bd7cd9a3637d6117349b'
CONFIG=json.loads('[{"aports": "aa6e8637fb04989a94a2584544a9a161b17d42a0", "archive": "libffi-3.8.2.tar.gz", "authSHA": "6ba0732a98517826117f4b9876e1e8b45ec6c4dd1317b1084832609c0789dc64", "checksumCount": 4, "excludedAppended": [], "lexicalSHA": "26e6f9f0fcc24889a02ec2e67ce814fbc1420184c5ddb478640c788af0285bd6", "names": ["fix-tests-fortify.patch", "LoongArch-align-the-by-value-aggregate-arguments-wit.patch", "test-cls-struct-overaligned.patch"], "origin": "libffi", "pkgrel": "1", "pkgver": "3.8.2", "recipeIndex": "16-libffi-main", "recipeSHA": "7617e4bfccd3eb287d097e8e0c46950547156b43d6a4819ac2e6c09b304e2c1f", "requestSHA": "81eb2a6c42814c00086ea3cbf5103e1575dd4adfe5e8c511e27e59705de6c5b3", "sourceFirstLine": "source=\\"https://github.com/libffi/libffi/releases/download/v$pkgver/libffi-$pkgver.tar.gz"}, {"aports": "576bdecb74452b7f9dbc0b7086d746880bf1afc6", "archive": "Python-3.14.10.tar.xz", "authSHA": "bad33ca8d41b8fe6874b40770daaa5454f82753774939f8733f46bb429677b82", "checksumCount": 4, "excludedAppended": [], "lexicalSHA": "b2d64047163ab525de842f20d06195cc315e8b9cb0f11796823f72ca80677b23", "names": ["idle.desktop", "externally-managed", "musl-find_library.patch"], "origin": "python3", "pkgrel": "1", "pkgver": "3.14.10", "recipeIndex": "31-python3-main", "recipeSHA": "0163243dd05588f9bb74f4c61c8aee0a4b0ae0fab218389d07f0a8009ce07297", "requestSHA": "71f0e9a864d601207b6b31691c79c747949d82f2bda2c4e98514cf62273219b9", "sourceFirstLine": "source=\\"https://www.python.org/ftp/python/$pkgver/Python-$pkgver.tar.xz"}, {"aports": "e3aa9d35acbcb4c1f595629ed44299f586ccca59", "archive": "brotli-1.2.1.tar.gz", "authSHA": "312950231e3a64e9b2fc4578641868d68d1aa22293597795a4e1c4dce4c7218e", "checksumCount": 3, "excludedAppended": [], "lexicalSHA": "2ab58e3064997ae29735e16065242394218076d3cf70bc81acaaa689a277ab92", "names": ["optimize-mips.patch", "fix-lp64.patch"], "origin": "brotli", "pkgrel": "0", "pkgver": "1.2.1", "recipeIndex": "06-brotli-main", "recipeSHA": "f9a8f0e7a72518e32c90098916a889a18469aa0148fa0c088be4e4c5d9473f29", "requestSHA": "377fac9a1c3a18a20e88f3c0bc380d52375f6d9e1544245ff0b0b3cb02381af0", "sourceFirstLine": "source=\\"$pkgname-$pkgver.tar.gz::https://github.com/google/brotli/archive/refs/tags/v$pkgver.tar.gz"}]')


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
assert ledger['literalChecksumRowAccountingOnly']['withReferencedCustodyAfter']==106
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
assert len(chain)==6
for entry in reversed(chain):
    account=entry['accounting']
    assert account['withReferencedCustodyBefore']==len(custodied)
    for row in entry['rows']:
        key=(row['origin'],row['filename'],row['declaredSHA512'])
        assert key not in custodied
        assert all_rows[key]['custody']=='NOT_ESTABLISHED_IN_REFERENCED_RECOVERY_EVIDENCE'
        custodied.add(key)
    assert account['withReferencedCustodyAfter']==len(custodied)
assert len(custodied)==106 and len(all_rows)-len(custodied)==160
base_defs=definitions(baseline)
assert len(base_defs)==20
files={};profiles=[];outer_map=[];scopes=[];reference_count=0

for c in CONFIG:
    origin=c['origin'];count=len(c['names'])
    assert count=={'libffi':3,'python3':3,'brotli':2}[origin]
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
    assert auth['file_path']=='main/'+origin+'/APKBUILD'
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
    source=source.replace("'main/musl/","'main/"+origin+"/")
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
    rows=[{'filename':name,'path':'main/'+origin+'/'+name,
      'url':'https://gitlab.alpinelinux.org/api/v4/projects/alpine%2Faports/repository/files/'+urllib.parse.quote('main/'+origin+'/'+name,safe='')+'?ref='+c['aports'],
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
      'preparationAlsoCompared':['request.json','original source ledger row identities','saved six-delta cumulative custody chain'],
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

assert [p['profile'] for p in profiles]==['libffi','python3','brotli']
assert sum(p['inputCount'] for p in profiles)==8
batch={'schema':1,'status':'SOURCE_PREPARED_ACTUAL_NOT_RUN','profilesInRootDecisionOrder':profiles,
 'rootAloneDispatchesEachOriginalOuter':True,'newBatchRunnerOrScheduler':False,'serialOnly':True,
 'stopAfterFirstNonAcceptingOrUnknownOutcome':True,'maximumProfiles':3,'maximumTotalRequestsIfAllPredecessorsPass':8,
 'limitsPerProfile':{k:v for k,v in base_spec['limits'].items() if k!='maximum_requests'},
 'maximumOwnRetainedStorageBytesAcrossProfiles':3*64*1024**2,'proposedBatchFreeSpaceEnvelopeBytes':4*64*1024**2,
 'envelopeMeaning':'192MiB maximum own outputs plus original64MiB margin; no current capacity observation or guarantee.',
 'maximumTotalCollectorTimeSecondsIfAllThreePass':1800,'eachOuterOriginalTimeoutSeconds':600,
 'outerTerminationGraceSeconds':10,'outerKillGraceSeconds':5,'sizesAreProposedCapsNotObservedDownloads':True,
 'currentCoverage':{'reference':ledger_id,'withReferencedCustody':106,'withoutReferencedCustody':160,'total':266},
 'newRowsAfterPreparation':0,'maximumPotentialAdditionalRowsOnlyAfterActualVerifiedCustody':8,
 'hypotheticalCoverageIfAllEightLaterQualify':114,'hypotheticalMissingRowsAfter':152,
 'excludedUncollectedArchives':[s['excludedUncollectedArchive'] for s in scopes],
 'excludedUncollectedArchiveCount':3,'excludedUpstreamPatchCount':0,'excludedUpstreamPatches':[],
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
 'savedAdditiveChainNewestFirst':chain,'custodiedRowsBefore':106,'missingRowsBefore':160,'total':266,
 'allCumulativeRowIdentitiesDistinctAndInOriginalLedger':True,
 'selectedRows':[{'origin':s['originPackage'],'filename':r['filename'],
   'declaredSHA512':r['expectedSHA512FromExactRecipe'],'alreadyReferenced':False}
   for s in scopes for r in s['selectedLiteralLocalInputs']],
 'selectedRowsAreOriginalUnresolvedAndNotPreviouslyCollectedInReferencedChain':True,
 'separateArchivedObjectCountNotReinterpretedAsSourceRows':True,
 'archiveObjectsReopened':0,'priorLedgerOrPayloadChanged':False})
files['prepare_profiles.py']=Path(__file__).read_bytes()
files['README.md']=('''# Original local inputs for libffi, Python and Brotli

This source-only preparation reuses the original UNIT6/UNIT2 fixed GitLab API collector for eight unresolved inputs from already authenticated recipes. It makes no request, imports no collector and applies or executes no source or patch. The completed nine-input result and all previous source/results remain immutable.

| Root decision order | Exact original recipe | Initial local inputs | Original archive excluded |
|---|---|---:|---|
| 1 | libffi 3.8.2-r1 | 3 | libffi-3.8.2.tar.gz |
| 2 | python3 3.14.10-r1 | 3 | Python-3.14.10.tar.xz |
| 3 | brotli 1.2.1-r0 | 2 | brotli-1.2.1.tar.gz |

The original 40-origin ledger and six saved additive deltas establish 106 distinct referenced checksum rows out of 266. Each proposed row matches an original unresolved row and is absent from that complete referenced set. Preparation adds zero custody rows. A later accepted result for all eight would bring referenced rows to 114 and leave 152 missing. These counts concern literal recipe declarations, not target-selected build completeness or complete corresponding source. Prior archived-object counts are not treated as equivalent source-row counts, and no archived payload is opened.

The three fixed profiles preserve all 18 original helper/class definitions in source bytes and AST, including transport, base64 bounds, ref/path/content/Git-blob/SHA512 authentication, evidence writing and deadlines. Only fixed identities, allowlists, counts and labels in validate_spec and run change. There is no new downloader, parser, batch runner, package manager, updater or runtime.

Each profile permits only its 3, 3 or 2 sequential official requests at the exact retained aports revision. Original caps remain: 20 seconds per request; 570 seconds work plus 30 seconds closure; 1 MiB decoded per file; 2 MiB response per file; 8 MiB aggregate decoded; 16 MiB aggregate responses; 64 MiB owned storage. The prospective serial envelope is 192 MiB retained outputs plus the original 64 MiB margin. These are unchanged caps, not downloaded sizes or a current capacity observation. Access/rate/hash/path/size/format/deadline errors stop the profile and require root to stop subsequent profiles.

Root remains the sole dispatcher. The original outer is bound by exact Git identity; new concrete identity-only copies must use the final clean reviewed HEAD and the newly attributed review before any operation. The pending maps do not invent approval or execution identities. No output/outer directories are created by preparation.

The initial source blocks are literal lists, including Brotli's untouched archive-rename token. The collector requests only the eight fixed local paths; it neither derives nor follows any source archive URL. All three archives, transitive build/toolchain inputs and notice obligations remain unresolved. Original source headers/notices would be retained byte-for-byte without patch application, shell evaluation, source behavior analysis or vulnerability reproduction. The stopped AWK lane is entirely outside this work.

This work supplies prospective missing original source custody for dependencies in the frozen guest inventory. It grants no G1 source-to-binary correspondence, G0/legal/security clearance, product acceptance, automatic engine routing or distribution permission. All such gates remain false.
''').encode()
files['preparation.json']=enc({'schema':1,'finishedAtUTC':datetime.datetime.now(datetime.timezone.utc).isoformat(),
 'baseHead':HEAD,'profiles':profiles,'sourceOnly':True,'networkRequests':0,'testsExecuted':0,
 'collectorImportsOrCalls':0,'archivePayloadOperations':0,'retainedReferenceCount':reference_count,
 'newFunctionDefinitions':0,'perProfileUnchangedDefinitions':18,'perProfileChangedDefinitions':['validate_spec','run'],
 'sourceOnlyAuthoringScriptSHA256':sha(files['prepare_profiles.py']),
 'outerIdentityMapPendingNewReview':True,'priorFilesChanged':False})
manifest={'schema':1,'purpose':'Source-only exact eight unresolved libffi/Python/Brotli local inputs',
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
