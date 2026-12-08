"""One attributed read-only metadata observation; no solver, fetch or owner import."""
import base64
from collections import defaultdict
from datetime import datetime, timezone
import hashlib
import json
from pathlib import Path
import re
import subprocess

RUN=Path('/Users/m1/builds/hanlin-linux-compatibility-0804-ff770f81-r5')
SNAP=Path('/Users/m1/builds/hanlin-linux-compatibility-inputs-ff770f81-r3')
REPO=Path('/Users/m1/builds/hanlin-linux-compatibility-source-ff770f81')
SRC=REPO/'docs/runtime/linux/functional-compatibility-source-20261208/cli-references/original/src'
OUT=Path('/Users/m1/builds/hanlin-linux-compatibility-uniqueness-r5-ff770f81')
R5='8d2a4be9ab848b07576cf22d5d0047ba76279c7f'
INPUTS={}
def sha(b): return hashlib.sha256(b).hexdigest()
def read(p,expected=None):
    assert p.is_file() and not p.is_symlink() and p.stat().st_size<=16*1024**2,p
    b=p.read_bytes();INPUTS[str(p)]={'path':str(p),'bytes':len(b),'sha256':sha(b)}
    if expected: assert sha(b)==expected,(p,sha(b))
    return b
def doc(p,h=None):return json.loads(read(p,h))
def one(f,k,required=True):
    a=f.get(k,[]);assert len(a)<=1,(k,a)
    if required:assert len(a)==1,(k,f)
    return a[0] if a else None
def words(f,k):return [s for v in f.get(k,[]) for s in v.split()]
def records(b,repo):
    rows=[]
    for block in b.split(b'\n\n'):
        block=block.strip(b'\n')
        if not block:continue
        f={}
        for line in block.decode().splitlines():
            assert len(line)>=2 and line[1]==':',line
            f.setdefault(line[0],[]).append(line[2:])
        name,version,arch,control=[one(f,k) for k in ('P','V','A','C')]
        assert re.fullmatch(r'[A-Za-z0-9_+.-]+',name) and '/' not in version
        rows.append({'name':name,'version':version,'architecture':arch,'repository':repo,'indexControlChecksum':control,
          'archiveBytesFromMetadata':int(one(f,'S')),'installedBytesFromMetadata':int(one(f,'I')),'licenseFromMetadata':one(f,'L'),
          'originPackage':one(f,'o',False),'aportsCommit':one(f,'c',False),'dependencies':words(f,'D'),'provides':words(f,'p'),
          'installIf':words(f,'i'),'providerPriority':one(f,'k',False),
          'downloadURL':'https://dl-cdn.alpinelinux.org/alpine/v3.25/'+repo+'/aarch64/'+name+'-'+version+'.apk',
          'recordTextSHA256':sha(block),'recordTextHashScope':'Exact record bytes excluding blank separator newlines',
          'parsedFieldsSHA256':sha(json.dumps(f,sort_keys=True,separators=(',',':')).encode()),'archiveSHA256':'NOT_DOWNLOADED'})
    return rows
def main():
    assert not OUT.exists()
    closure=doc(SNAP/'closure-manifest.json','0d36e42fde8f23e89ef7b3693280f6839f81179899cd9c1e95e3662208155c3d')
    closed={x['path']:x for x in closure['files']}
    selectedReceipt=doc(RUN/'receipts/original-solver-admission.json','9c5879de5d5be37b288fb9975443f515cf1428730ee65f52027a9f0cb407ec2a')
    query=doc(RUN/'raw/apk-query.stdout','146b61bcb9ea7d57e4f562f68df389b41ee123bb791865b3ffe33c798b2f0f06')
    qr=doc(RUN/'raw/apk-query.command.json','ca0c6216b984dddec4cdc2dd860fb1746130b653a560a7b08f9e8ab4552b46da')
    request=doc(RUN/'gates/fetch.request.json','1a85c43a0f72f3833f0fa7bde4e2ed3ac2b1399676609a788c06117bbc3694ab')
    admission=doc(RUN/'gates/fetch.admission.json','98f1a358581e096a55288b8cd000a2335b61946fe5f03b54d1e95e784f83f85d')
    fetch=doc(RUN/'raw/apk-fetch.command.json','65599fe1704846f65f1a1d818aa756ea409b594ba0eb2bc36d574006ddb6e0b0')
    repositories=read(RUN/'raw/repositories','3897f083b3eb170e25083c833baf5e7764431579c98131084f4eb8ae7439db2c').decode().splitlines()
    assert repositories==['v2 https://dl-cdn.alpinelinux.org/alpine/v3.25/main','v2 https://dl-cdn.alpinelinux.org/alpine/v3.25/community']
    cp='Scripts/Runtime/linux-poc/compatibility/catalog.json'
    cb=subprocess.check_output(['git','--no-optional-locks','show',R5+':'+cp],cwd=REPO,timeout=15)
    INPUTS['git:'+R5+':'+cp]={'commit':R5,'path':cp,'bytes':len(cb),'sha256':sha(cb)};catalog=json.loads(cb)
    sources={'query.c':'0eefb3339d1fcd3b257b619f034493d3cbe80aec93963fd6554932ca045e945a','app_fetch.c':'12e4a222fbdf1702f469082bfc6b7c280b0d0135cc59c7441ad53621d2ccc8e1','package.c':'5dc45af4d061dc3d90a14d2f80525ebc707a606791231972c1f92186008dd228','database.c':'73a53770f5e330295a9c0a3be74565b4e2dd259c6e4353e2f9cd882cb8fc21d4'}
    for filename,h in sources.items():read(SRC/filename,h)
    selected={x['name']:x for x in selectedReceipt['packages']};queryByName={x['name']:x for x in query}
    assert len(selected)==len(selectedReceipt['packages'])==40 and len(queryByName)==len(query)==56
    assert selectedReceipt['original_solver'] is True and selectedReceipt['archive_sha256']=='NOT_DOWNLOADED'
    assert qr['shell_exit']==0 and not qr['timed_out'] and len(selectedReceipt['initial_packages'])==16
    assert not request['payload_files_before_fetch'] and set(selected)=={x['name'] for x in admission['packages']}
    assert fetch['shell_exit']==40 and fetch['command']['argv']==admission['commands'][0]['argv']
    allRows=[];indexes=[]
    for repo,count in [('main',6122),('community',22402)]:
        for suffix in ['APKINDEX','APKINDEX.tar.gz','authentication.json','DESCRIPTION']:
            item=closed[repo+'/'+suffix];b=read(SNAP/item['path'],item['sha256']);assert len(b)==item['bytes']
            if suffix=='APKINDEX':plain=b
        archive=closed[repo+'/APKINDEX.tar.gz'];capture=next(x for x in request['indexes'] if x['sha256']==archive['sha256'])
        assert len(read(RUN/capture['path'],archive['sha256']))==archive['bytes']==capture['bytes']
        rs=records(plain,repo);assert len(rs)==count;allRows.extend(rs)
        indexes.append({'repository':repo,'recordCount':count,'archive':archive,'plaintext':closed[repo+'/APKINDEX'],'authenticationReceipt':closed[repo+'/authentication.json'],'actualR5BeforeFetchCapture':capture,'signatureVerificationReexecuted':False})
    direct=defaultdict(list);providers=defaultdict(list);unqualified=[]
    for row in allRows:
        if row['name'] in selected:direct[row['name']].append(row)
        for token in row['provides']:
            plain=token[1:] if token.startswith('!') else token
            m=re.fullmatch(r'([^<>=~]+)([<>=~]*)(.*)',plain);assert m is not None
            name,op,version=m.groups()
            if name in selected:
                providers[name].append({'providedName':name,'declaredToken':token,'declaredOperator':op,'declaredVersion':version,'actualPackage':row,'sourceFilter':'same-name provider' if row['name']==name else 'EXCLUDED by query.c738: actual package name differs'})
            for target in selected:
                if plain.startswith(target) and len(plain)>len(target) and plain[len(target)] not in 'abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_+.-<>=~':
                    unqualified.append({'target':target,'token':token,'package':row['name'],'repository':row['repository']})
    semantic=['name','version','architecture','repository','indexControlChecksum','archiveBytesFromMetadata','installedBytesFromMetadata','licenseFromMetadata','originPackage','aportsCommit','dependencies','provides','installIf','providerPriority']
    qmap={'name':'name','version':'version','arch':'architecture','license':'licenseFromMetadata','origin':'originPackage','commit':'aportsCommit','file-size':'archiveBytesFromMetadata','installed-size':'installedBytesFromMetadata'}
    comparisons=[];ambiguities=[]
    for name in sorted(selected):
        chosen=selected[name];assert chosen==catalog['records'][name],name
        candidates=direct[name];aliases=[x for x in providers[name] if x['actualPackage']['name']!=name];failures=[]
        if len(candidates)!=1:failures.append('Expected exactly one full-index direct-name record')
        else:
            candidate=candidates[0]
            failures.extend('Catalog/solver mismatch: '+key for key in semantic if chosen.get(key)!=candidate.get(key))
            original=queryByName[name]
            failures.extend('Original query mismatch: '+k for k,v in qmap.items() if original.get(k)!=candidate.get(v))
            if original.get('download-url')!=candidate['downloadURL']:failures.append('Original query URL mismatch')
            c=candidate['indexControlChecksum'];assert c.startswith('Q1') and len(base64.b64decode(c[2:],validate=True))==20
        if any(x['target']==name for x in unqualified):failures.append('Unqualified provider token spelling')
        comparisons.append({'requestedBareName':name,'originalSolverSelection':chosen,'originalQuery':queryByName[name],'directNameRecordCount':len(candidates),'directNameCandidates':candidates,'alternateProvidedNameRecordCount':len(aliases),'alternateProvidedNameCandidates':aliases,'samePackageProvidedNameDeclarations':[x for x in providers[name] if x['actualPackage']['name']==name],'metadataUniqueBeforeBareNameFetch':not failures,'failures':failures})
        if failures:ambiguities.append({'name':name,'failures':failures})
    totals={'archiveBytesFromMetadata':sum(x['archiveBytesFromMetadata'] for x in selected.values()),'installedBytesFromMetadata':sum(x['installedBytesFromMetadata'] for x in selected.values()),'packageCount':40}
    assert totals['archiveBytesFromMetadata']==selectedReceipt['archive_bytes_from_metadata']==65581656
    assert totals['installedBytesFromMetadata']==selectedReceipt['installed_bytes_from_metadata']==180502413
    result={'schemaVersion':1,'observer':'/root/mac2_inventory','conversation':'conv-ff770f81be75451e8b0afb40f1d7e7da','observedUTC':datetime.now(timezone.utc).isoformat(),'scope':'Exhaustive read-only direct-name/provides metadata for all40 original R5 selections across two closed full indexes; not a solver','status':'UNIQUE_METADATA_BINDING_FOR_ALL40' if not ambiguities else 'METADATA_BINDING_BLOCKED','runID':'compatibility-0804-ff770f81-r5','sourceCommit':R5,'snapshotClosureSHA256':'0d36e42fde8f23e89ef7b3693280f6839f81179899cd9c1e95e3662208155c3d','inputs':list(INPUTS.values()),'indexes':indexes,'fullIndexRecordCount':len(allRows),'selectedPackageCount':40,'totals':totals,'uniqueDirectNameCount':sum(len(direct[n])==1 for n in selected),'alternateProvidedNameDeclarationCount':sum(len(x['alternateProvidedNameCandidates']) for x in comparisons),'selectedNamesWithAlternateProviders':[x['requestedBareName'] for x in comparisons if x['alternateProvidedNameCandidates']],'unqualifiedProviderTokens':unqualified,'ambiguities':ambiguities,'packages':comparisons,'originalSource':{'revision':'06d2fcf249ff45257f695d422c00aca108c4fb23','fileSHA256':sources,'references':{'directNameAndAliasFilter':'query.c619-623,714-745; aliases with a different actual package name are skipped at738','defaultNonrecursiveExactSelection':'query.c781-794,818-834; no version comparator is needed when exactly one direct package identity exists','providerRegistration':'database.c589-611; own names and provides entries are registered separately','rawProvidesDeclarations':'package.c143-167,193-221,498-502; raw tokens retained, original parser not executed','fetchNoStateAndErrorStop':'app_fetch.c273-288,291-295; NO_STATE and download loop only when errors==0','URLBinding':'database.c667-686,2693-2703; URLs compared to actual original R5 query output'}},'conditionsForLaterBareNameFetch':['Rebind exact full index archive hashes and repository bytes immediately before original fetch.','Require one direct-name record equal to original solver version/arch/control checksum/URL/size; reject multiplicity or mismatch.','Retain original nonrecursive fetch mode; this finding does not transfer to recursive/alternate matching.','Keep original package verification and payload SHA/size/identity checks before installation.'],'signatureVerificationReexecuted':False,'networkRequests':0,'nativeOrGuestExecution':False,'packageDownloadOrInstall':False,'alternateSolverExecuted':False,'ownerModulesImportedOrTestsRun':False,'apkArchiveSHA256':'NOT_DOWNLOADED','fetchSuccessProved':False,'runtimeAcceptance':False,'productAcceptance':False,'distributionAllowed':False,'limitations':['Retained metadata and source-selection inference only; no new fetch, signature, payload or execution proof.','Literal provides declarations are enumerated; differently named packages are excluded by the authenticated original nonrecursive provider loop.','No claim that a future index or payload remains unchanged.']}
    OUT.mkdir();(OUT/'observation.json').write_text(json.dumps(result,indent=2,sort_keys=True)+'\n');(OUT/'observe_uniqueness.py').write_bytes(Path(__file__).read_bytes())
    (OUT/'.storage-pin').write_text(json.dumps({'project':'hanlin-ai','owner':'/root/mac2_inventory','conversation':result['conversation'],'do_not_cleanup':True})+'\n')
    manifest={'schemaVersion':1,'files':[{'path':n,'bytes':(OUT/n).stat().st_size,'sha256':sha((OUT/n).read_bytes())} for n in ['observation.json','observe_uniqueness.py']]}
    (OUT/'manifest.json').write_text(json.dumps(manifest,indent=2,sort_keys=True)+'\n')
    for n in ['observation.json','observe_uniqueness.py','manifest.json']:(OUT/n).chmod(0o444)
    print(json.dumps({'directory':str(OUT),'status':result['status'],'selectedPackageCount':40,'fullIndexRecordCount':len(allRows),'uniqueDirectNameCount':result['uniqueDirectNameCount'],'alternateProvidedNameDeclarationCount':result['alternateProvidedNameDeclarationCount'],'selectedNamesWithAlternateProviders':result['selectedNamesWithAlternateProviders'],'unqualifiedProviderTokens':unqualified,'ambiguities':ambiguities,'totals':totals,'manifest':manifest,'manifestSHA256':sha((OUT/'manifest.json').read_bytes())}))
if __name__=='__main__':main()
