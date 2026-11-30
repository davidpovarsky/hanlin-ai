from pathlib import Path
import hashlib,json
B=Path(__file__).resolve().parent

def identity(p):
    b=p.read_bytes()
    return {'path':str(p.relative_to(B)),'bytes':len(b),'sha256':hashlib.sha256(b).hexdigest(),
      'gitBlob':hashlib.sha1(b'blob '+str(len(b)).encode()+b'\0'+b).hexdigest()}

files=[]
for p in sorted(B.rglob('*')):
    if not p.is_file() or p.name in ['source-index.json','handoff.json','publication-readback.json']:continue
    row=identity(p)
    row['role']='PRIMARY_ORIGINAL_SOURCE_BODY' if p.parent.name=='source' else (
        'REENCODED_PRIMARY_METADATA' if p.name.endswith('.original.json') and p.name!='candidate-spec.original.json'
        else 'PRIMARY_ROOT_ACTIVATED_SPECIFICATION' if p.name=='candidate-spec.original.json'
        else 'SOURCE_ONLY_DERIVATION_OR_REVIEW')
    row['repository']='davidpovarsky/anytype-swift' if p.name in ['application-authored78-seed.json','application-constraints.json'] else 'davidpovarsky/hanlin-ai'
    files.append(row)
report=identity(B/'packet/compatibility.json')
index={'schema':'hanlin-cross-app-compatibility-source-index-v1','status':'PASS_SOURCE_ONLY',
 'files':files,'fileCount':len(files),'bytes':sum(r['bytes'] for r in files),
 'sourceMutation':False,'runtime':False,'authorityNote':'Primary source bodies retain their existing immutable Git blob identities. Reencoded metadata is identified explicitly; no metadata copy is presented as a compiler receipt.'}
(B/'packet/source-index.json').write_text(json.dumps(index,indent=2)+'\n')
handoff={'schema':'hanlin-cross-app-compatibility-handoff-v1','status':'PASS_SOURCE_SCOPED_CROSS_APP_COMPATIBILITY',
 'repository':'davidpovarsky/hanlin-ai','compatibility':report,'sourceIndex':identity(B/'packet/source-index.json'),
 'companionCommit':'39a9301028d07a2fcc5f9d9d496d482501e985c3','companionProductBase':'4f1be30b4ee52e1d7836eea87464cf082382a4bf',
 'applicationSDK':'d07c467bd4f7fc18c81ab1a6ac543f3fc1e36830',
 'conclusion':'Retain the exact existing companion production source and current Application SDK as independently built products. Their declared cross-app protocol and original non-local compact configuration are source-compatible; do not claim whole 1025 source or binary ABI equality.',
 'facts':{'rootProducts':38,'localTargets':69,'appAndExtensionTargets':8,'trackedDeclaredInputs':2201,
   'classifiedChangedPaths':48,'consumedChatCoreChanges':4,'consumedResourceChanges':1,'boundaryWholeReads':13,
   'receiverWholeHashRows':18,'nativeInputPins':16,'companionOriginalRemotePins':41,'applicationAuthoredPins':78},
 'runtimeAcceptance':{'companionProduct':None,'applicationProduct':None,'crossAppBehavior':None},
 'remaining':'Root reviews and dispatches the original companion build; actual product/signature/source/dependency and paired runtime admission remain mandatory. Application78 is authored input only. Two source-only boundary roles have no invented paired physical row.',
 'newTestsExecuted':0,'artifactDownloads':0,'refsChanged':0}
(B/'packet/handoff.json').write_text(json.dumps(handoff,indent=2)+'\n')
print(json.dumps({'handoff':identity(B/'packet/handoff.json'),'index':identity(B/'packet/source-index.json'),'report':report,'files':len(files)},indent=2))
