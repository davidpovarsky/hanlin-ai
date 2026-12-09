#!/usr/bin/env python3
"""Prepare 31 unresolved baselayout/ICU/guest Node local inputs with the existing UNIT6 collector; source only."""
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
HEAD='872973f39cd81e480f87a6a770c5476479fd3a4f'
PREFIX='docs/runtime/linux/baselayout-icu-node-local-source-20261209'
BASE='8d0ae363524dfd3f16233b7bad224a4143b963a6'
BASE_PREFIX='docs/runtime/linux/musl-local-inputs-unit6-20261208'
BASE_SHA='6017fd1cffa47b46995cd72091972c97df38bda3f4cc6e5e14f940075c49d9eb'
REFERENCE='24aa7058009ff57c1d0363cb8846a91b1dff87ae'
RECIPES='docs/runtime/linux/apk-recipe-recovery-20261208/result/run/requests/'
OUTER_REF='e18bc0373c4f4316cf3165fa585e91613e584f52'
OUTER_PATH=BASE_PREFIX+'/execution/dispatch/dispatch.py'
OUTER_SHA='bc5487757e3d80cdab85af86409acbdcda890513d362f2d711dc18505e3df87e'
LEDGER_PATH='docs/runtime/linux/npm-pip-local-results-20261209/ledger-delta.json'
LEDGER_SHA='8dd33e54dd835e175d3e978d501b989288b47f0c0a1c485b7dc70962ed50874c'
ORIGINAL='4dbcbe5d5768fdf8b0b5c0458aa2e01fc280e2d5'
ORIGINAL_PATH='docs/runtime/linux/apk-runtime-sbom-20261208/source-recovery-ledger/result/source-coverage.json'
ORIGINAL_SHA='daba8e818b02fe6f0e61bd12fbe91337372347451574bd7cd9a3637d6117349b'
AUTHOR_HISTORY=json.loads("[{\"name\":\"author-attempt-r1.py\",\"path\":\"/Users/m1/builds/hanlin-linux-baselayout-icu-node-preparation-history-ff770f81/author-attempt-r1.py\",\"bytes\":42051,\"sha256\":\"a85543e037d7166af6a74e6cc5bd6f9fd98c290c9d58ad5a88c0cdc4ba8706ee\"},{\"name\":\"author-attempt-r1-result.json\",\"path\":\"/Users/m1/builds/hanlin-linux-baselayout-icu-node-preparation-history-ff770f81/author-attempt-r1-result.json\",\"bytes\":602,\"sha256\":\"584a6cf8f1b42b35ca9fbc948c711d6bb6fb0d8a31e118d1698086f28cca01c9\"},{\"name\":\"author-correction.json\",\"path\":\"/Users/m1/builds/hanlin-linux-baselayout-icu-node-preparation-history-ff770f81/author-correction.json\",\"bytes\":611,\"sha256\":\"295740bc3ea7da5f91a7b1b8061c9ebec5892937dfb7e6494cde8f2cdbf48b02\"}]")
CONFIG=json.loads('[{"aports": "5b1304f9d08f9bd7f8780f7d0cf47f99518b6a65", "authSHA": "301f54fd20ffd0272b205104bfa82ff06723750855cf50dde859b30685c100a4", "checksumCount": 14, "excluded": [{"category": "EXTERNAL_NONARCHIVE_SUPPORT", "filename": "protocols-6.4", "sha512": "3a00083bcdf5a9e884c9d07877d52311e3d99e79cbee656e236ba06e08ba0dddb7ba76494fdc9dd1a826c48e197a790a69e6bb458e9df64832d6b5e904e9fd15"}, {"category": "EXTERNAL_NONARCHIVE_SUPPORT", "filename": "services-6.4", "sha512": "47b0f3ee73af2d259bd206a026204be0ea25531a895a0b035a904b38fe5407bc3dd2beab7f8fcb3d760587e6159702ebdb9cbc4f508942befdf7f10c10c87888"}], "excludedTokens": ["protocols-$_nbver::https://salsa.debian.org/md/netbase/-/raw/v$_nbver/etc/protocols", "services-$_nbver::https://salsa.debian.org/md/netbase/-/raw/v$_nbver/etc/services"], "lexicalSHA": "d7651052a283193a668ddcfea4f3190d6f487bfe1ab18a9d54b8eefee2b7257a", "names": ["crontab", "color_prompt.sh.disabled", "20locale.sh", "usr_merge_nag.sh", "aliases.conf", "blacklist.conf", "i386.conf", "group", "inittab", "passwd", "profile", "hier.7"], "origin": "alpine-baselayout", "pkgrel": "0", "pkgver": "3.8.0", "rawSource": "source=\\"crontab\\n\\tcolor_prompt.sh.disabled\\n\\t20locale.sh\\n\\tusr_merge_nag.sh\\n\\n\\taliases.conf\\n\\tblacklist.conf\\n\\ti386.conf\\n\\n\\tgroup\\n\\tinittab\\n\\tpasswd\\n\\tprofile\\n\\tprotocols-$_nbver::https://salsa.debian.org/md/netbase/-/raw/v$_nbver/etc/protocols\\n\\tservices-$_nbver::https://salsa.debian.org/md/netbase/-/raw/v$_nbver/etc/services\\n\\thier.7\\n\\t\\"", "recipeIndex": "03-alpine-baselayout-main", "recipeSHA": "3fe6822a5c196cbd2c9deef7d29a79719e87574fd32b0ddbb9bb45b9936a720f", "repository": "main", "requestSHA": "a2d24a94e6c959f67f818e931b2fcb020fa6ae728a97aa68caf51276b55445c8"}, {"aports": "272562d96b1c5b44645b90b79985b1e9530fa1e3", "authSHA": "fcb6921b00d47869fd2719a7ac27163e8d94de631d291d7d22217ecdc72b5e3c", "checksumCount": 8, "excluded": [{"category": "ARCHIVE_DECLARATION", "filename": "icu4c-78.3-sources.tgz", "sha512": "04a49455e1489030c520a4bfd2664fa2171e7938d08f2acdbbcb1fda976639fd8b1f0704f2eec89ba59a7b6d118ceaab6ec5a096e40d9085a0895d91ce225245"}, {"category": "ARCHIVE_DECLARATION", "filename": "icu4c-78.3-data.zip", "sha512": "d584523acb319be1e05489469cda580fb2929f0950c176a59244ef6565faf44f3506fd25d145dce6d8b57be3ff432af033e9ea6d324d2d3538944c5313edf327"}, {"category": "ARCHIVE_DECLARATION", "filename": "icu4c-78.3-data-bin-b.zip", "sha512": "99e984f706423eccd14507c43d479a116a69ccbcf28af765d4dad7d6397eaa9be60208febf45efefc1932479c7b26d3246d2c08b20f99ad9b81512761726b5a4"}, {"category": "ARCHIVE_DECLARATION", "filename": "icu4c-78.3-data-bin-l.zip", "sha512": "4f0f083fe62c35da76a150498e04230bc2dfba6c07f32781f5173c13c3e1237e4157fa312dabb69909f495b84334f1ef544244268efa667927b20350a1d3d455"}], "excludedTokens": ["https://github.com/unicode-org/icu/releases/download/release-$pkgver/icu4c-$pkgver-sources.tgz", "https://github.com/unicode-org/icu/releases/download/release-$pkgver/icu4c-$pkgver-data.zip", "https://github.com/unicode-org/icu/releases/download/release-$pkgver/icu4c-$pkgver-data-bin-b.zip", "https://github.com/unicode-org/icu/releases/download/release-$pkgver/icu4c-$pkgver-data-bin-l.zip"], "lexicalSHA": "d282fda3e6b78f6e17039ad8f9b8057026714c49841e2d70c1a4174fd591dde0", "names": ["standardize-vtzone-output.patch", "pc.patch", "data-filter-en.yml", "fix-32-bit-test.patch"], "origin": "icu", "pkgrel": "0", "pkgver": "78.3", "rawSource": "source=\\"https://github.com/unicode-org/icu/releases/download/release-$pkgver/icu4c-$pkgver-sources.tgz\\n\\thttps://github.com/unicode-org/icu/releases/download/release-$pkgver/icu4c-$pkgver-data.zip\\n\\thttps://github.com/unicode-org/icu/releases/download/release-$pkgver/icu4c-$pkgver-data-bin-b.zip\\n\\thttps://github.com/unicode-org/icu/releases/download/release-$pkgver/icu4c-$pkgver-data-bin-l.zip\\n\\tstandardize-vtzone-output.patch\\n\\tpc.patch\\n\\tdata-filter-en.yml\\n\\tfix-32-bit-test.patch\\n\\t\\"", "recipeIndex": "15-icu-main", "recipeSHA": "9d61d494a1846e104d5bfdd8b8beb89db085b55fe6a899e3d195af65db9f4a54", "repository": "main", "requestSHA": "a903e504f997f2392110b4150cf867c61e597c26ee702ac5257949dec3c591b8"}, {"aports": "6bdcbceabf866c50d9253a5294be9cbe946b4288", "authSHA": "9ad7daabac9bc26facca1a3ad2a5f60f66f68057c438240bafcf3877be2d98d6", "checksumCount": 17, "excluded": [{"category": "ARCHIVE_DECLARATION", "filename": "node-v26.13.1.tar.gz", "sha512": "0e29dabf41d531efb0f35b751c1afeee1b1a7d5711f6bbc3f482b348287c30f87e6e7cb60864a715751a2e850cdc349571d25795aa48addb82006ca0c329a56d"}, {"category": "SIMPLE_VARIABLE_DERIVATION_NOT_SELECTED", "filename": "nodejs.pc.in", "sha512": "f908fa93f6194ec4f6c5e9d76ed7c918721c7f5d46afcc12de1f84683c185401a27a174b7a7c6a76085a4d0826f964e7088bf5596d4e6901a15bf751846299a6"}], "excludedTokens": ["https://nodejs.org/dist/v$pkgver/node-v$pkgver.tar.gz", "$pkgname.pc.in"], "lexicalSHA": "5efb982d32b461df1cfaa6ac371cd50099ceed829a2707f653ddba27cc00b460", "names": ["remove-unused-openssl-config.patch", "fix-shared-simdutf.patch", "ppc64le-adjust-gcc-toc-flags.patch", "crates-auditable.patch", "install-no-build.patch", "v8-riscv-trap-handler.patch", "v8-no-static-zlib.patch", "v8-disable-trap-handler-on-riscv-sv39.patch", "v8-ppc_vsx-inl.patch", "v8-x86_mm_cvtsi128_si64.patch", "v8-yield-processor.patch", "v8-armhf_fixedtag.patch", "v8-s390x_mmap.patch", "v8-maglev-ir-riscv.patch", "v8-temporal-zoneinfo64-length.patch"], "origin": "nodejs", "pkgrel": "1", "pkgver": "26.13.1", "rawSource": "source=\\"https://nodejs.org/dist/v$pkgver/node-v$pkgver.tar.gz\\n\\tremove-unused-openssl-config.patch\\n\\tfix-shared-simdutf.patch\\n\\tppc64le-adjust-gcc-toc-flags.patch\\n\\tcrates-auditable.patch\\n\\tinstall-no-build.patch\\n\\tv8-riscv-trap-handler.patch\\n\\tv8-no-static-zlib.patch\\n\\tv8-disable-trap-handler-on-riscv-sv39.patch\\n\\tv8-ppc_vsx-inl.patch\\n\\tv8-x86_mm_cvtsi128_si64.patch\\n\\tv8-yield-processor.patch\\n\\tv8-armhf_fixedtag.patch\\n\\tv8-s390x_mmap.patch\\n\\tv8-maglev-ir-riscv.patch\\n\\tv8-temporal-zoneinfo64-length.patch\\n\\t$pkgname.pc.in\\n\\t\\"", "recipeIndex": "25-nodejs-main", "recipeSHA": "e005df019a21702a058973e320c3df792c62d1703ccaa50633b2dbe527aeffaf", "repository": "main", "requestSHA": "306fb2211e84e5bdd5ed10070c8703a292fabc30fec3ef304de3973cd5b20cdb"}]')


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
assert ledger['literalChecksumRowAccountingOnly']['withReferencedCustodyAfter']==117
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
for depth in range(10):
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
assert len(chain)==8
for entry in reversed(chain):
    account=entry['accounting']
    assert account['withReferencedCustodyBefore']==len(custodied)
    for row in entry['rows']:
        key=(row['origin'],row['filename'],row['declaredSHA512'])
        assert key not in custodied
        assert all_rows[key]['custody']=='NOT_ESTABLISHED_IN_REFERENCED_RECOVERY_EVIDENCE'
        custodied.add(key)
    assert account['withReferencedCustodyAfter']==len(custodied)
assert len(custodied)==117 and len(all_rows)-len(custodied)==149
base_defs=definitions(baseline)
assert len(base_defs)==20
files={};profiles=[];outer_map=[];scopes=[];reference_count=0

for c in CONFIG:
    origin=c['origin'];count=len(c['names'])
    assert count=={'alpine-baselayout':12,'icu':4,'nodejs':15}[origin]
    assert c['repository']=='main'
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
    assert raw_source==c['rawSource'] and raw_source.startswith('source="') and raw_source.endswith('"')
    # Preparation-only literal projection of the already captured declaration.
    # The runtime validator below uses whole-declaration equality and a fixed list.
    initial_tokens=[line.strip() for line in raw_source[len('source="'):-1].splitlines() if line.strip()]
    assert [token for token in initial_tokens if token in c['names']]==c['names']
    assert [token for token in initial_tokens if token not in c['names']]==c['excludedTokens']
    assert len(initial_tokens)==len(c['names'])+len(c['excludedTokens'])
    assert all(re.fullmatch(r'[A-Za-z0-9_.+-]+',name) and '/' not in name and '..' not in name for name in c['names'])
    pairs=re.findall(r'(?m)^([0-9a-f]{128})  ([^\s]+)\s*$',recipe)
    checksums={name:value for value,name in pairs}
    assert len(pairs)==len(checksums)==c['checksumCount']
    assert set(checksums)==set(c['names'])|{x['filename'] for x in c['excluded']}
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
    for excluded in c['excluded']:
        assert checksums[excluded['filename']]==excluded['sha512']
        assert (origin,excluded['filename'],excluded['sha512']) in all_rows
        assert (origin,excluded['filename'],excluded['sha512']) not in custodied
    # Excluded remote/archive/variable tokens remain uninterpreted and unrequested.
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
    original_declaration_block = """    lines = raw_source.splitlines()
    require(lines[0] == 'source="https://musl.libc.org/releases/musl-$pkgver.tar.gz'
            and lines[-1].strip() == '"', 'Original literal declaration boundaries')
    source_names = [line.strip() for line in lines[1:-1] if line.strip()]"""
    specialized_declaration_block = (
      '    require(raw_source == '+repr(c['rawSource'])+',\n'
      "            'Exact complete initial declaration including excluded tokens; no evaluation')\n"
      '    source_names = '+repr(c['names']))
    source=once(source,original_declaration_block,specialized_declaration_block)
    source=once(source,"'Exact14 declared local names; no source URL or shell evaluation'",
      repr('Exact '+str(count)+' declared initial local names; no source URL or shell evaluation'))
    excluded=[x['filename'] for x in c['excluded']]
    source=once(source,"require(len(checksums) == 15 and set(checksums) == ALLOWED_FILES | {'musl-1.2.6.tar.gz'},",
      'require(len(checksums) == '+str(c['checksumCount'])+' and set(checksums) == ALLOWED_FILES | {'+', '.join(repr(x) for x in excluded)+'},')
    source=once(source,"'Exact original15 checksum rows; archive is excluded from this unit'",
      repr('Exact original '+str(c['checksumCount'])+' checksum rows; fixed excluded declarations cannot be requested'))
    excluded_identifiers=sorted(set(excluded)|set(c['excludedTokens']))
    source=once(source,
      "    require(spec['inputs'] == expected_inputs, 'Exact frozen14-input scope, recipe order and original SHA512')",
      '    excluded_inputs = frozenset('+repr(tuple(excluded_identifiers))+')\n'
      "    require(all(row['filename'] not in excluded_inputs for row in spec['inputs']),\n"
      "            'Excluded remote/archive/variable tokens or checksum names cannot be requested')\n"
      "    require(spec['inputs'] == expected_inputs, "+repr('Exact frozen '+str(count)+'-input scope, original literal order and SHA512')+")")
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
    validator_tree=ast.parse(defs['validate_spec']['text'])
    fixed_names=[n.value for n in ast.walk(validator_tree) if isinstance(n,ast.Assign) and
                 any(isinstance(t,ast.Name) and t.id=='source_names' for t in n.targets)]
    assert len(fixed_names)==1 and isinstance(fixed_names[0],ast.List)
    assert [n.value for n in fixed_names[0].elts if isinstance(n,ast.Constant)]==c['names']
    raw_equalities=[n for n in ast.walk(validator_tree) if isinstance(n,ast.Compare) and
                    isinstance(n.left,ast.Name) and n.left.id=='raw_source' and
                    len(n.ops)==1 and isinstance(n.ops[0],ast.Eq)]
    assert len(raw_equalities)==1 and len(raw_equalities[0].comparators)==1
    assert raw_equalities[0].comparators[0].value==c['rawSource']
    assert string_normalized(defs['validate_spec']['text'])!=string_normalized(base_defs['validate_spec']['text'])
    excluded_assignments=[n.value for n in ast.walk(validator_tree) if isinstance(n,ast.Assign) and
                          any(isinstance(t,ast.Name) and t.id=='excluded_inputs' for t in n.targets)]
    assert len(excluded_assignments)==1 and isinstance(excluded_assignments[0],ast.Call)
    assert excluded_assignments[0].func.id=='frozenset'
    assert [n.value for n in excluded_assignments[0].args[0].elts]==excluded_identifiers
    assert set(excluded_identifiers).isdisjoint(c['names'])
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
      'literalSelectionProof':{'initialTokens':initial_tokens,'selectedFixedNames':c['names'],
        'excludedRawTokens':c['excludedTokens'],'selectedTokensInExactOriginalOrder':True,
        'runtimeSelection':'Fixed literal names only, guarded by whole raw-declaration equality; no runtime parser or dynamic source selection.'},
      'excludedDeclaredInputs':[{'filename':x['filename'],'declaredSHA512':x['sha512'],
        'classification':x['category'],'referencedCustodyEstablished':False,
        'sourceTokenExpansionPerformed':False,'archivePayloadOpened':False,
        'requestPrepared':False} for x in c['excluded']],
      'excludedAppendedUpstreamPatches':[],
      'stoppedAWKVulnerabilityReproducerExcluded':True,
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
      'changeScope':'Fixed identities, whole raw initial-declaration equality, fixed selected-name list, explicit excluded-token rejection, allowlists, counts, paths and labels. validate_spec has a declared structural specialization; run changes string literals only.',
      'entireValidatorLiteralOnlyASTClaimed':False,
      'validatorSpecialization':{'completeRawDeclarationBytes':len(raw_source.encode()),
        'completeRawDeclarationSHA256':sha(raw_source.encode()),'selectedFixedNames':c['names'],
        'excludedFixedTokenAndChecksumIdentifiers':excluded_identifiers,
        'wholeDeclarationEqualityRequired':True,'fixedLiteralListRequired':True,
        'explicitExcludedTokenGuardRequired':True,'noRuntimeParserOrDynamicSourceSelection':True},
      'authenticationTransportPredecodeBoundsAndDeadlinesUnchanged':True,
      'networkRequests':0,'collectorImports':0,'collectorCalls':0,'testsExecuted':0}
    refs_doc={'schema':1,'documents':references,
      'collectorRechecks':['APKBUILD','lexical-declarations.json','authenticated-source.json'],
      'preparationAlsoCompared':['request.json','original source ledger row identities','saved eight-delta cumulative custody chain'],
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
      'excludedDeclaredInputs':scope['excludedDeclaredInputs'],'stoppedAWKVulnerabilityReproducerExcluded':True,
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

assert [p['profile'] for p in profiles]==['alpine-baselayout','icu','nodejs']
assert sum(p['inputCount'] for p in profiles)==31
batch={'schema':1,'status':'SOURCE_PREPARED_ACTUAL_NOT_RUN','profilesInRootDecisionOrder':profiles,
 'rootAloneDispatchesEachOriginalOuter':True,'newBatchRunnerOrScheduler':False,'serialOnly':True,
 'stopAfterFirstNonAcceptingOrUnknownOutcome':True,'maximumProfiles':3,'maximumTotalRequestsIfAllPredecessorsPass':31,
 'limitsPerProfile':{k:v for k,v in base_spec['limits'].items() if k!='maximum_requests'},
 'maximumOwnRetainedStorageBytesAcrossProfiles':3*64*1024**2,'proposedBatchFreeSpaceEnvelopeBytes':4*64*1024**2,
 'envelopeMeaning':'192 MiB maximum own outputs plus original 64 MiB margin; no current capacity observation or guarantee.',
 'maximumTotalCollectorTimeSecondsIfAllProfilesPass':1800,'eachOuterOriginalTimeoutSeconds':600,
 'outerTerminationGraceSeconds':10,'outerKillGraceSeconds':5,'sizesAreProposedCapsNotObservedDownloads':True,
 'currentCoverage':{'reference':ledger_id,'withReferencedCustody':117,'withoutReferencedCustody':149,'total':266},
 'newRowsAfterPreparation':0,'maximumPotentialAdditionalRowsOnlyAfterActualVerifiedCustody':31,
 'hypotheticalCoverageIfAllSelectedRowsLaterQualify':148,'hypotheticalMissingRowsAfter':118,
 'excludedDeclaredInputs':[{'originPackage':s['originPackage'],**x} for s in scopes for x in s['excludedDeclaredInputs']],
 'excludedDeclaredInputCounts':{'total':8,'archives':5,'externalNonArchiveSupport':2,'variableDerivedLocal':1},
 'excludedUpstreamPatchCount':0,'excludedUpstreamPatches':[],
 'stoppedAWKVulnerabilityReproducerExcluded':True,
 'publicationBoundary':'Remain agent-owned; root intake/dispatch is deferred until the current 13 Host/117 source publication is verified.',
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
 'savedAdditiveChainNewestFirst':chain,'custodiedRowsBefore':117,'missingRowsBefore':149,'total':266,
 'allCumulativeRowIdentitiesDistinctAndInOriginalLedger':True,
 'selectedRows':[{'origin':s['originPackage'],'filename':r['filename'],
   'declaredSHA512':r['expectedSHA512FromExactRecipe'],'alreadyReferenced':False}
   for s in scopes for r in s['selectedLiteralLocalInputs']],
 'selectedRowsAreOriginalUnresolvedAndNotPreviouslyCollectedInReferencedChain':True,
 'separateArchivedObjectCountNotReinterpretedAsSourceRows':True,
 'archiveObjectsReopened':0,'priorLedgerOrPayloadChanged':False})
files['classification-reference.json']=enc({'schema':1,'status':'PRIVATE_SAVED_DECLARATION_CLASSIFICATION_ONLY',
 'classification':{'path':'/Users/m1/builds/hanlin-linux-remaining149-classification-ff770f81/classification.json','bytes':147692,'sha256':'f2d7feb9f65dd2e1a40469309d2100ea319e0e6e830500f44e93952f3f17a266'},
 'proposal':{'path':'/Users/m1/builds/hanlin-linux-remaining149-classification-ff770f81/selected-proposal.json','bytes':30544,'sha256':'5055c191a5a13eae416165c12b547501f0b02632376865351c8adf8db0f5b992'},
 'remaining149Counts':{'fixedLiteralLocal':84,'archiveDeclarations':32,'generatedOrConditionalKeys':18,'appendedUpstreamPatches':12,'externalNonArchiveSupport':2,'simpleVariableDerivedLocal':1},
 'currentProfilesDoNotDependOnPrivateClassificationAtRuntime':True,
 'initialMetadataToolReturnWasTruncatedAndPreservedInPrivateObservation':True,
 'newActualCustodyRows':0})
for record in AUTHOR_HISTORY:
    historical=Path(record['path']).read_bytes()
    assert len(historical)==record['bytes'] and sha(historical)==record['sha256']
    files['authoring-history/'+record['name']]=historical
files['prepare_profiles.py']=Path(__file__).read_bytes()
files['README.md']="# Original local inputs for Alpine baselayout, ICU and guest Node.js\n\nThis source-only preparation reuses the original UNIT6/UNIT2 fixed GitLab API collector for 31 unresolved original inputs: 12 baselayout files, four ICU files and 15 guest Node.js files. It makes no request, imports no collector and applies or executes no source or patch. The completed 117-row evidence and all earlier source/results remain immutable.\n\n| Root decision order | Exact original package | Fixed repository path | Selected local inputs | Explicit exclusions |\n|---|---|---|---:|---|\n| 1 | alpine-baselayout 3.8.0-r0 | main/alpine-baselayout | 12 | Two external protocols/services metadata declarations |\n| 2 | icu 78.3-r0 | main/icu | 4 | Four source/data archives |\n| 3 | nodejs 26.13.1-r1 | main/nodejs | 15 | Original archive and variable-derived nodejs.pc.in |\n\nThe baselayout input crontab appears on the source assignment's first line. ICU mixes four remote archive tokens with local filenames, and Node includes the excluded variable token $pkgname.pc.in. Each profile therefore explicitly specializes validate_spec: it requires byte-exact equality with the complete retained initial declaration, uses the fixed selected literal names in original order, and rejects the fixed excluded tokens/checksum filenames before the existing exact input-list and allowlist checks. No source token, URL or variable is evaluated or expanded. This validator change is structural and is not described as a merely string-literal AST change. Independent review must assess the exact delta before any execution.\n\nAll 18 original helper/class definitions are unchanged in source bytes and AST, including HTTP, base64 pre-decode bounds, original ref/path/content/Git-blob/SHA512 authentication, evidence writing and deadlines. All imports are unchanged. The run function preserves its control AST and changes only fixed origin/completion string labels. No parser, downloader, batch runner, package manager, updater or runtime is added.\n\nThe complete original 40-origin ledger plus eight saved additive deltas reconstruct 117 distinct referenced checksum rows out of 266. Every proposed identity is in the original unresolved set and absent from that full custody chain. Preparation adds zero rows. Only a later fully accepted 31-input result could advance custody to 148, leaving 118 unresolved. These are declaration-custody counts, not target-selected build completeness or complete corresponding-source proof.\n\nOriginal per-profile bounds remain 20 seconds per request, 570 seconds work plus 30 seconds closure, 1 MiB decoded per file, 2 MiB response per file, 8 MiB aggregate decoded, 16 MiB aggregate response, and 64 MiB owned storage. No profile exceeds 15 sequential requests. The prospective three-profile serial envelope is 192 MiB outputs plus the original 64 MiB margin. These are caps, not measured sizes or a current capacity guarantee. An access/rate/hash/path/format/size/deadline failure stops that profile and all later root decisions. Root alone may bind each final reviewed HEAD/spec/new peer receipt into the original 600-second outer, with the proposed unchanged 660-second Sentinel margin.\n\nThe eight excluded checksum rows are explicit in each source-scope and the batch plan. The five archives, two external metadata files and Node variable-derived file remain uncollected. No old archive payload is reopened and no prior archived-object count is substituted for row custody. The stopped AWK vulnerability-reproducer lane is excluded entirely.\n\nThe concrete outers and new independent review do not exist yet. Their identity map remains pending; no prior review is relabeled, no active output/outer directory is created and no capacity, process or job probe occurs. This source group stays agent-owned until root verifies the current 13 Host/117 source evidence publication boundary.\n\nReceived original source text would retain all headers, notices and attribution byte-for-byte. Source custody is not redistribution approval. No patch application, shell/source evaluation, native work, test, security behavior analysis or vulnerability reproduction occurs. Full build/toolchain/notice obligations, G1 correspondence, G0/legal/security clearance, product acceptance and distribution permission remain unresolved.\n".encode()
files['preparation.json']=enc({'schema':1,'finishedAtUTC':datetime.datetime.now(datetime.timezone.utc).isoformat(),
 'baseHead':HEAD,'profiles':profiles,'sourceOnly':True,'networkRequests':0,'testsExecuted':0,
 'collectorImportsOrCalls':0,'archivePayloadOperations':0,'retainedReferenceCount':reference_count,
 'newFunctionDefinitions':0,'perProfileUnchangedDefinitions':18,'perProfileChangedDefinitions':['validate_spec','run'],'validatorStructuralSpecializationDeclared':True,
 'onlyRunASTIsStringLiteralOnly':True,
 'firstAuthoringAttemptStoppedBeforeSourceWrites':True,
 'authoringPredicateCorrection':'Filter raw_source AST comparison by ast.Eq, excluding the original membership check.',
 'authoringHistory':AUTHOR_HISTORY,'collectorReplayedDuringCorrection':False,
 'sourceOnlyAuthoringScriptSHA256':sha(files['prepare_profiles.py']),
 'outerIdentityMapPendingNewReview':True,'priorFilesChanged':False})
manifest={'schema':1,'purpose':'Source-only exact 31 unresolved baselayout/ICU/guest Node local inputs',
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
