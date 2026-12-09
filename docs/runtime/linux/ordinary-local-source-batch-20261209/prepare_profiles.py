#!/usr/bin/env python3
"""Prepare three profiles of the original UNIT6 collector from retained Git text only."""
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
HEAD='edcd0866ce8e72822978a5ce52d34b57c796be1f'
PREFIX='docs/runtime/linux/ordinary-local-source-batch-20261209'
BASE='8d0ae363524dfd3f16233b7bad224a4143b963a6'
BASE_PREFIX='docs/runtime/linux/musl-local-inputs-unit6-20261208'
BASE_SHA='6017fd1cffa47b46995cd72091972c97df38bda3f4cc6e5e14f940075c49d9eb'
REFERENCE='24aa7058009ff57c1d0363cb8846a91b1dff87ae'
RECIPES='docs/runtime/linux/apk-recipe-recovery-20261208/result/run/requests/'
OUTER_REF='e18bc0373c4f4316cf3165fa585e91613e584f52'
OUTER_PATH=BASE_PREFIX+'/execution/dispatch/dispatch.py'
OUTER_SHA='bc5487757e3d80cdab85af86409acbdcda890513d362f2d711dc18505e3df87e'
LEDGER_PATH='docs/runtime/linux/ordinary-gzip-source-results-20261209/ledger-delta.json'
LEDGER_SHA='89a179220a1cd4ef41dedf421c89d57d557ac3e0727634df48e9c940530f1dca'
CONFIG=[
 {'origin':'bzip2','recipeIndex':'07-bzip2-main','pkgver':'1.0.8','pkgrel':'6',
  'aports':'33283848034c9885d984c8e8697c645c57324938',
  'recipeSHA':'7e046e9c4b1c265af9791a790049ed864c361c0949b9cd68564a48bc0f672de2',
  'lexicalSHA':'b21bfa864f9bbeea505bc2ee437a48ba5f04abdeb820131e14277a4c2b6fccb8',
  'authSHA':'93ea8ca22b6cc4d0b4ea448b79fbfc07876855341ed8d39d00fe9fceac94f764',
  'requestSHA':'9a6539b6e0e7487b65ead265c8e38476bf6a6dca8d3779798ee29c066117a140',
  'scopeCommit':'8ed5f6372fe27d7bb2a133411232e8a371f5e5a0',
  'scopePath':'docs/runtime/linux/ordinary-gzip-source-batch-20261208/bzip2/source-scope.json',
  'scopeSHA':'e8ab2b9d506ae4e2c3c80243df75192516ccc8413747aac9c44f266496e5652a',
  'sourceFirstLine':'source="https://sourceware.org/pub/bzip2/bzip2-$pkgver.tar.gz',
  'names':['bzip2-1.0.4-makefile-CFLAGS.patch','bzip2-1.0.4-man-links.patch',
           'bzip2-1.0.2-progress.patch','bzip2-1.0.3-no-test.patch','saneso.patch','bzip2.pc.in'],
  'archive':'bzip2-1.0.8.tar.gz','checksumCount':7,'excludedAppended':[],
  'archiveCommit':HEAD,'archivePath':'docs/runtime/linux/ordinary-gzip-source-results-20261209/bzip2/capture/receipt.json',
  'archiveReceiptSHA':'0f930976c82f549e74d139ff146b57d66d2d3764186e6d11e8f4ac644235b4fd'},
 {'origin':'ncurses','recipeIndex':'23-ncurses-main','pkgver':'6.6_p20261114','pkgrel':'0',
  'aports':'ab3642382454a22a21319ef99ee271d18233b069',
  'recipeSHA':'e1b6ab22668312d3c41b55155a581e52590a6dece0cef5d823cdabfaf114e022',
  'lexicalSHA':'ff4c29b732e52b37cd49af5eab1f005c9665990471ae2fc72abaedd1d6981f30',
  'authSHA':'6ca15bef59659b2dfa168e06358b9b4d809189bfdb75052fecff9afcf47da4e1',
  'requestSHA':'9e7bc4468ef0e85ad8d10e70e347bcab3bd314657c60fb14607759df477f6b2a',
  'scopeCommit':'8ed5f6372fe27d7bb2a133411232e8a371f5e5a0',
  'scopePath':'docs/runtime/linux/ordinary-gzip-source-batch-20261208/ncurses/source-scope.json',
  'scopeSHA':'0e1484b473ff4a8ac36884f2b0ecb1172c0fa5e3d037285f4324e1fee479db6b',
  'sourceFirstLine':'source="https://invisible-mirror.net/archives/ncurses/current/ncurses-$_pkgver.tgz',
  'names':['cleanup-pkgconfig-ldflags.patch'],'archive':'ncurses-6.6-20261114.tgz',
  'checksumCount':2,'excludedAppended':[],
  'archiveCommit':HEAD,'archivePath':'docs/runtime/linux/ordinary-gzip-source-results-20261209/ncurses/capture/receipt.json',
  'archiveReceiptSHA':'d80da27b0a90b6fd0830ad5bcfe021b22caaba81312628588c8dbf4ad662239e'},
 {'origin':'readline','recipeIndex':'32-readline-main','pkgver':'8.3.3','pkgrel':'1',
  'aports':'a854c03acdac188901fb012f7acbee70a36e8041',
  'recipeSHA':'d6ea7771ae1475b0f0843ed543664beba1beea893a99000dbb34ef20878cf4e9',
  'lexicalSHA':'cfd0bee9047697e392204607316484cbd226db627d60dcfd7401a895b4a85f90',
  'authSHA':'8df6f150be82e3bb577cee7150403e71a53239f22bebfc80bfaf68af4968d2cc',
  'requestSHA':'df97f686b5d97d3906b14d83652e54994d996fac1f656d195f63f0c40e087a04',
  'scopeCommit':'579a452ef1b8d75661f8226527f3373d410ff212',
  'scopePath':'docs/runtime/linux/readline-source-unit7-20261208/source-scope.json',
  'scopeSHA':'c17566abfcbce51078f3903a133dbf4779c8591f1172b3765cc246b397957481',
  'sourceFirstLine':'source="https://ftp.gnu.org/gnu/readline/readline-$_myver.tar.gz',
  'names':['fix-ncurses-underlinking.patch','inputrc'],'archive':'readline-8.3.tar.gz',
  'checksumCount':6,'excludedAppended':['readline83-001.patch','readline83-002.patch','readline83-003.patch'],
  'archiveCommit':'2e8158935368738ae91c80e6e504ed0c61aa917c',
  'archivePath':'docs/runtime/linux/readline-source-unit7-20261208/execution/capture/receipt.json',
  'archiveReceiptSHA':'a7c2c6d2b11d8b2d6523ee796197f992940c7dffa39b29b08a3bda192f068195'}
]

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
assert ledger['literalChecksumRowAccountingOnly']['withReferencedCustodyAfter']==97
assert ledger['literalChecksumRowAccountingOnly']['total']==266
base_defs=definitions(baseline)
assert len(base_defs)==20
files={};profiles=[];outer_map=[];scopes=[];reference_count=0

for c in CONFIG:
    origin=c['origin'];count=len(c['names'])
    assert count=={'bzip2':6,'ncurses':1,'readline':2}[origin]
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
    prior_raw,prior_id=blob(c['scopeCommit'],c['scopePath'],c['scopeSHA'])
    prior=json.loads(prior_raw);references.append(prior_id)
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
    assert prior.get('staticLocalInputsNotFetched',prior.get('staticLocalInputs'))==c['names']
    assert prior['aportsRevision']==c['aports'] and prior['rawInitialSourceDeclaration']==raw_source
    prior_rows={r['filename']:r['declaredSHA512'] for r in prior['remainingRecipeInputsNotFetched']}
    assert all(prior_rows[name]==checksums[name] for name in c['names']+c['excludedAppended'])
    assert prior['archiveDeclaration']['declaredSHA512']==checksums[c['archive']]
    if origin=='readline':
        assert prior['upstreamPatchChecksumRowsNotFetched']==c['excludedAppended']
    else:
        assert not c['excludedAppended']
    _,archive_id=blob(c['archiveCommit'],c['archivePath'],c['archiveReceiptSHA'])
    references.append(archive_id)
    # Existing receipt text only: no archive payload is opened, statted, hashed or parsed.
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
      'installedPackagesInClosedLedger':prior['installedPackagesInClosedLedger'],
      'exactRecipe':identities['APKBUILD'],'aportsRevision':c['aports'],'rawInitialSourceDeclaration':raw_source,
      'sourceDeclarationLines':{'start':source_decl[0]['startLine'],'end':source_decl[0]['endLine']},
      'selectedLiteralLocalInputs':rows,'selectedLocalInputCount':count,'originalChecksumRowCount':len(pairs),
      'allOriginalChecksumRows':[{'filename':name,'declaredSHA512':value} for value,name in pairs],
      'excludedAlreadyClosedArchive':{'filename':c['archive'],'declaredSHA512':checksums[c['archive']],
        'retainedResultReceipt':archive_id,'archivePayloadOpened':False,'refetch':False},
      'excludedAppendedUpstreamPatches':[{'filename':name,'declaredSHA512':checksums[name],
        'reason':'Outside initial literal local-source block; no append-loop evaluation or upstream-patch request.'} for name in c['excludedAppended']],
      'rawControlFlowHintsNotEvaluated':prior['rawControlFlowHints'],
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
      'preparationAlsoCompared':['request.json','prior source-scope.json','closed archive receipt text'],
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

assert [p['profile'] for p in profiles]==['bzip2','ncurses','readline']
assert sum(p['inputCount'] for p in profiles)==9
batch={'schema':1,'status':'SOURCE_PREPARED_ACTUAL_NOT_RUN','profilesInRootDecisionOrder':profiles,
 'rootAloneDispatchesEachOriginalOuter':True,'newBatchRunnerOrScheduler':False,'serialOnly':True,
 'stopAfterFirstNonAcceptingOrUnknownOutcome':True,'maximumProfiles':3,'maximumTotalRequestsIfAllPredecessorsPass':9,
 'limitsPerProfile':{k:v for k,v in base_spec['limits'].items() if k!='maximum_requests'},
 'maximumOwnRetainedStorageBytesAcrossProfiles':3*64*1024**2,'proposedBatchFreeSpaceEnvelopeBytes':4*64*1024**2,
 'envelopeMeaning':'192MiB maximum own outputs plus original64MiB margin; no current capacity observation or guarantee.',
 'maximumTotalCollectorTimeSecondsIfAllThreePass':1800,'eachOuterOriginalTimeoutSeconds':600,
 'outerTerminationGraceSeconds':10,'outerKillGraceSeconds':5,'sizesAreProposedCapsNotObservedDownloads':True,
 'currentCoverage':{'reference':ledger_id,'withReferencedCustody':97,'withoutReferencedCustody':169,'total':266},
 'newRowsAfterPreparation':0,'maximumPotentialAdditionalRowsOnlyAfterActualVerifiedCustody':9,
 'excludedUpstreamPatchCount':3,'excludedUpstreamPatches':scopes[2]['excludedAppendedUpstreamPatches'],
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
files['original-unit6-outer.py.txt']=outer_raw
files['prepare_profiles.py']=Path(__file__).read_bytes()
files['README.md']=('''# Nine exact original local source inputs

This source-only proposal reuses the original UNIT6/UNIT2 GitLab API custody collector. It qualifies six bzip2 local names, one ncurses name and two readline names from initial literal source blocks of already authenticated recipes. Each name binds to its original SHA512. The three appended readline upstream patch rows are excluded; no append loop is evaluated.

Completed archive source/results remain immutable. Preparation makes no request and adds no custody rows: the accepted literal-row ledger remains **97 / 266**. Nine further rows are prospective until root separately authorizes and closes exact operations.

| Root decision order | Exact recipe | Static local inputs |
|---|---|---:|
| 1 | bzip2 1.0.8-r6 | 6 |
| 2 | ncurses 6.6_p20261114-r0 | 1 |
| 3 | readline 8.3.3-r1 | 2 |

Each profile preserves 18 original function/class definitions byte-for-byte and in AST. Only fixed identities, allowlists, counts and labels in validate_spec and run change. Original HTTP authentication, redirect refusal, base64 pre-decode limits, content/Git-blob/SHA512 checks, deadlines and evidence writer remain unchanged. No collector was imported or executed; no controls or tests ran.

Per profile: at most 6, 1 or 2 sequential requests; 20 seconds per request; 570 seconds work plus 30 closure; 1 MiB decoded/file; 2 MiB response/file; 8 MiB decoded aggregate; 16 MiB response aggregate; 64 MiB owned storage. The serial proposed envelope is 192 MiB retained outputs plus the original 64 MiB margin. These are caps, not observations or a current host-capacity claim.

The original UNIT6 outer is retained as exact text with per-profile identity maps. Concrete copies must bind the new clean source freeze and new attributed peer review before root dispatch; those identities are pending here. Root decides each unit serially and stops after the first nonaccepting or unknown result. No batch runner, scheduler, retry or alternate source is introduced.

Received source headers/notices must stay byte-exact. No patch, source, shell, build, security behavior or reproduction is applied, evaluated or executed. Literal source custody does not establish selected build completeness, full corresponding source, notice/license closure, binary correspondence, product acceptance or distribution permission.
''').encode()
files['preparation.json']=enc({'schema':1,'finishedAtUTC':datetime.datetime.now(datetime.timezone.utc).isoformat(),
 'baseHead':HEAD,'profiles':profiles,'sourceOnly':True,'networkRequests':0,'testsExecuted':0,
 'collectorImportsOrCalls':0,'archivePayloadOperations':0,'retainedReferenceCount':reference_count,
 'newFunctionDefinitions':0,'perProfileUnchangedDefinitions':18,'perProfileChangedDefinitions':['validate_spec','run'],
 'sourceOnlyAuthoringScriptSHA256':sha(files['prepare_profiles.py']),
 'outerIdentityMapPendingNewReview':True,'priorFilesChanged':False})
manifest={'schema':1,'purpose':'Source-only exact nine local-input profiles',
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
