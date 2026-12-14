import ast,base64,datetime,difflib,hashlib,json,re,subprocess,sys
from pathlib import Path
R=Path('/Users/m1/builds/hanlin-linux-ci-controls-ff770f81')
C='579a452ef1b8d75661f8226527f3373d410ff212'
P='docs/runtime/linux/readline-source-unit7-20261208/'
O=Path('/Users/m1/builds/hanlin-linux-readline-unit7-root-review-ff770f81')
OLD='a6f89e41e6eeb4f6cd836cc732110ef781977773'
OLDP='docs/runtime/linux/musl-source-unit5-20261208/collect_musl_source.py'
def git(*a): return subprocess.check_output(['git','-C',str(R),*a],timeout=15)
def sha(b): return hashlib.sha256(b).hexdigest()
def blob(c,p): return git('cat-file','blob',c+':'+p)
def ident(b): return {'bytes':len(b),'sha256':sha(b)}
assert not O.exists()
assert git('rev-parse','HEAD').decode().strip()==C
assert not git('status','--porcelain').strip()
paths=git('ls-tree','-r','--name-only',C,'--',P).decode().splitlines()
assert len(paths)==10
docs={p[len(P):]:blob(C,p) for p in paths}
manifest=json.loads(docs['manifest.json'])
assert sha(docs['manifest.json'])=='d4384e5dbbde055fabc5378fe82b3b849e4c3efab638a21110c932c2e37ede3b'
assert manifest['fileCount']==len(manifest['files'])==9
assert {r['path'] for r in manifest['files']}==set(docs)-{'manifest.json'}
for row in manifest['files']:
 assert ident(docs[row['path']])=={'bytes':row['bytes'],'sha256':row['sha256']}
 assert (R/P/row['path']).read_bytes()==docs[row['path']]
assert sum(len(docs[x]) for x in docs if x!='manifest.json')==manifest['totalBytes']==90971
source=docs['collect_readline_source.py']; prior=blob(OLD,OLDP)
assert sha(source)=='b7a4fcc314dcccd6f15a73fbb82a9fd874bc796cdbf5c2bcbde8823bc8517a70'
assert sha(prior)=='9a35af65914d8663180d0d4169cb678ad69914d4831cb068ec37be35cd0ab7aa'
newtree=ast.parse(source); oldtree=ast.parse(prior)
defs=lambda t:{n.name:n for n in t.body if isinstance(n,(ast.FunctionDef,ast.ClassDef))}
a,b=defs(oldtree),defs(newtree);dump=lambda n:ast.dump(n,include_attributes=False)
assert set(a)==set(b)
changed=sorted(n for n in a if dump(a[n])!=dump(b[n]))
unchanged=sorted(set(a)-set(changed))
assert changed==['authenticate_references','collect','main'] and len(unchanged)==14
substitutions=[('musl.libc.org','ftp.gnu.org'),('ORIGINAL_MUSL_RELEASE_ARCHIVE_RECIPE_SHA512_VERIFIED','ORIGINAL_READLINE_RELEASE_ARCHIVE_RECIPE_SHA512_VERIFIED'),('UNIT5_MUSL_ORIGINAL_SOURCE','UNIT7_READLINE_ORIGINAL_SOURCE'),('collect_musl_source.py','collect_readline_source.py')]
for name in ['collect','main']:
 expected=ast.get_source_segment(prior.decode(),a[name])
 for x,y in substitutions: expected=expected.replace(x,y)
 assert ast.get_source_segment(source.decode(),b[name])==expected,name
ad=lambda t:{n.targets[0].id:n for n in t.body if isinstance(n,ast.Assign) and len(n.targets)==1 and isinstance(n.targets[0],ast.Name)}
oa,na=ad(oldtree),ad(newtree)
changed_assignments=sorted(n for n in oa if dump(oa[n])!=dump(na[n]))
assert changed_assignments==sorted(['PREFIX','OUTPUT','REF_PREFIX','URL','HTTP_PATH','ARCHIVE_NAME','ROOT_NAME','ORIGINAL_VERSION','APORTS_REVISION','EXPECTED_SHA512'])
assert set(oa)==set(na)
def rest(t): return [dump(n) for n in t.body if not isinstance(n,(ast.FunctionDef,ast.ClassDef,ast.Assign))]
assert rest(oldtree)==rest(newtree)
plan=json.loads(docs['plan.json']);bindings=json.loads(docs['reference-bindings.json']);scope=json.loads(docs['source-scope.json'])
assert sha(docs['plan.json'])=='82ebb7eae4d9bbaab78eea6d8097371c630bce5a2be4d5fdf7e046b8f2077236'
assert plan['collectorSHA256']==sha(source)
assert plan['referenceBindingsSHA256']==sha(docs['reference-bindings.json'])
assert plan['sourceScopeSHA256']==sha(docs['source-scope.json'])
refs={}
for row in bindings['documents']:
 data=blob(row['gitCommit'],row['path'])
 assert len(data)==row['bytes'] and sha(data)==row['sha256']
 assert hashlib.sha1(b'blob '+str(len(data)).encode()+b'\0'+data).hexdigest()==row['gitBlobID']
 refs[row['path']]=data
assert len(refs)==7
RP='docs/runtime/linux/apk-recipe-recovery-20261208/result/run/requests/32-readline-main/'
recipe=refs[RP+'APKBUILD'];api=json.loads(refs[RP+'response.body'])
receipt=json.loads(refs[RP+'response-receipt.json']);request=json.loads(refs[RP+'request.json'])
auth=json.loads(refs[RP+'authenticated-source.json']);lex=json.loads(refs[RP+'lexical-declarations.json'])
ledger=json.loads(refs[plan['ledgerReference']['path']])
origin=[x for x in ledger['originGroups'] if x['originPackage']=='readline']
assert len(origin)==1;origin=origin[0]
rev='a854c03acdac188901fb012f7acbee70a36e8041'
assert api['ref']==api['commit_id']==rev==origin['aportsCommitDeclared']
assert api['file_path']=='main/readline/APKBUILD' and api['encoding']=='base64'
assert base64.b64decode(api['content'],validate=True)==recipe
assert api['content_sha256']==sha(recipe)==plan['aportsRecipeSHA256']
assert api['size']==len(recipe)
assert api['blob_id']==hashlib.sha1(b'blob '+str(len(recipe)).encode()+b'\0'+recipe).hexdigest()
assert receipt['decodedRecipeSHA256']==sha(recipe) and receipt['decodedRecipeBytes']==len(recipe)
assert request['expectedAportsCommit']==rev and request['expectedPath']=='main/readline/APKBUILD'
assert request['url']==receipt['responseURL']
assert auth['ref']==auth['commit_id']==rev and auth['computedGitBlob']==api['blob_id']
assert origin['packages']==plan['installedPackagesInClosedLedger']
assert lex['declarations']==origin['rawRecipeDeclarations']
rt=recipe.decode()
for line in ['pkgname=readline','pkgver=8.3.3','pkgrel=1','_myver=$'+'{pkgver%.*}','while [ $_i -le $'+'{pkgver##*.} ]; do']:
 assert rt.splitlines().count(line)==1
assert '8.3.3'.rsplit('.',1)[0]==plan['originalSourceVersion']=='8.3'
assert plan['url']=='https://ftp.gnu.org/gnu/readline/readline-8.3.tar.gz'
decl={n:h for h,n in re.findall(r'^([0-9a-f]{128})  (\S+)$',rt,re.M)}
assert len(decl)==6 and decl=={x['filename']:x['declaredSHA512'] for x in origin['literalChecksumRows']}
assert decl['readline-8.3.tar.gz']==plan['expectedSHA512']
assert len(scope['remainingRecipeInputsNotFetched'])==scope['remainingRecipeInputCount']==5
assert set(decl)-{'readline-8.3.tar.gz'}=={x['filename'] for x in scope['remainingRecipeInputsNotFetched']}
assert plan['bounds']==json.loads(blob(OLD,'docs/runtime/linux/musl-source-unit5-20261208/plan.json'))['bounds']
for key in ['G0Approved','completeCorrespondingSource','distributionAllowed','licenseClearance','productAcceptance','securityClearance']: assert plan[key] is False
for key in ['deviceProbes','nativeExecutions','networkRequestsExecuted','packageInstallations','testsExecuted']: assert plan[key]==0
assert not Path(plan['outputDirectory']).exists()
diff=''.join(difflib.unified_diff(prior.decode().splitlines(True),source.decode().splitlines(True),fromfile=OLDP,tofile=P+'collect_readline_source.py'))
assert diff.encode()==docs['collector-delta.patch']
report={'schema':1,'status':'SOURCE_REVIEW_QUALIFIED_FOR_ONE_ROOT_CONTROLLED_CUSTODY_ATTEMPT','reviewer':'/root','createdUTC':datetime.datetime.now(datetime.timezone.utc).isoformat(),'sourceCommit':C,'sourcePrefix':P,'sourceManifest':ident(docs['manifest.json']),'sourceFiles':{n:ident(v) for n,v in docs.items()},'collector':ident(source),'plan':ident(docs['plan.json']),'referenceDocumentsVerified':bindings['documents'],'independentBindings':{'sevenReferenceBlobsMatch':True,'originalAPIBodyRecipeAndLedgerMatch':True,'allSixLiteralSHA512RowsMatch':True,'fiveOtherInputsExcluded':True,'installedPackage':'readline 8.3.3-r1 aarch64','archiveVersion':'8.3','shellOrAppendLoopEvaluated':False},'sourceReuse':{'baselineCommit':OLD,'baselinePath':OLDP,'baseline':ident(prior),'unchangedDefinitions':unchanged,'changedDefinitions':changed,'collectAndMainOnlyDeclaredIdentitySubstitutions':True,'changedTopLevelAssignments':changed_assignments,'otherTopLevelASTUnchanged':True,'exactDiffMatchesOwnerReceipt':True,'originalParserAndAllBoundsUnchanged':True},'bounds':plan['bounds'],'scope':'Original source custody only; no vulnerability or security reproduction, source execution, package installation, runtime, native or device activity.','reviewObservations':['First metadata read returned MCP -32603 Internal error; no action/result claimed.','One read used Mac2 for a worktree on Mac1 and failed git chdir; no source or workload executed. Correct Mac1 then supplied exact immutable Git blobs.','Large read display was truncated; complete saved structured output retained locally and missing lines read from that saved output.','First root review orchestration failed JavaScript parsing before any tool invocation; corrected only source quoting.'],'actualCollection':'NOT_RUN','productAcceptance':False,'licenseClearance':False,'securityClearance':False,'distributionAllowed':False,'qualifications':['Original recipe checksum authenticates bytes relative to already retained official recipe; no upstream signature verification claimed.','Actual archive size/format/member count unknown until bounded original collector runs.','Exactly one new output directory and one original HTTPS endpoint; no retry, redirects, alternate URL, proxy or credential access.','Final dispatch must bind clean controller HEAD and exact plan plus collector hashes and reuse original bounded outer.'],'testsOrCollectorImportsExecuted':0,'httpRequestsExecuted':0}
O.mkdir(mode=0o700)
data=(json.dumps(report,indent=2,sort_keys=True)+'\n').encode()
(O/'source-review.json').write_bytes(data)
(O/'review_source.py').write_bytes(Path(sys.argv[0]).read_bytes())
print(json.dumps({'status':report['status'],'path':str(O/'source-review.json'),'report':ident(data),'sourceFiles':len(docs),'references':len(refs),'unchangedDefinitions':len(unchanged),'sourceCommit':C}))
