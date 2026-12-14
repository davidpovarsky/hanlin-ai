import ast,datetime,hashlib,json,pathlib,stat
ACTUAL=pathlib.Path('/Users/m1/builds/hanlin-linux-current-g4-publication-ff770f81')
PREP=pathlib.Path('/Users/m1/builds/hanlin-linux-current-g4-publication-preparation-ff770f81')
ROOT=pathlib.Path('/Users/m1/builds/hanlin-linux-current-g4-publication-review-ff770f81')
PACKAGE='12384d711b95fce50da5ec43acba78e3be45c0b6'
PRODUCER='3e36254af48c34214e739f5b5a0c09ae220a49ca'
APP='b597867b63772a6bf8e691348466bafaf7fbe5b6'
SOURCE='8364fcac2037815c04db6afccdfd0275a1a00968ba148764dac4649385873749'
EXPECTED_ASSETS=[
 {'id':850511066,'name':'LibSwipterm.xcframework.zip','size':24422555,'digest':'sha256:696058db22d4052f45a321d1fd4cdb937f4539b414ef519f2e9b09d4167a61e8'},
 {'id':850511068,'name':'LibSwiptermKernel.xcframework.zip','size':30842714,'digest':'sha256:b257c5e38fc9f3b4650fcdaede7ef918ab527837d01e2dd4d1153e166cec104b'}
]
EXPECTED_ROUTES=[
 ('kit-latest','repos/swipt-automation/SwiptermKit/releases/latest'),
 ('kit-0804-tag','repos/swipt-automation/SwiptermKit/git/ref/tags/0.2.2026120804'),
 ('kit-main','repos/swipt-automation/SwiptermKit/git/ref/heads/main'),
 ('kit-binary','repos/swipt-automation/SwiptermKit/releases/tags/binary.b5c4478e10b3'),
 ('own-pr48','repos/davidpovarsky/hanlin-ai/pulls/48'),
 ('app160-base','repos/davidpovarsky/hanlin-ai/git/ref/heads/codex/hanlin-app160-original-host-20261208')
]
checks=[]; retained={}; identities={}; aggregate=0
started=datetime.datetime.now(datetime.timezone.utc).isoformat()
def sha(raw): return hashlib.sha256(raw).hexdigest()
def encoded(obj): return (json.dumps(obj,sort_keys=True,indent=2)+'\n').encode()
def check(ok,label):
 if not ok: raise AssertionError(label)
 checks.append(label)
def pairs(items):
 result={}
 for k,v in items:
  if k in result: raise ValueError('Duplicate JSON key')
  result[k]=v
 return result
def parse(raw):
 return json.loads(raw.decode('utf-8'),object_pairs_hook=pairs,parse_constant=lambda _:(_ for _ in ()).throw(ValueError('Nonfinite JSON')))
def dt(value):
 result=datetime.datetime.fromisoformat(value.replace('Z','+00:00'))
 check(result.tzinfo is not None,'timestamp has an explicit timezone')
 return result
def read(root,name,expected=None):
 global aggregate
 path=root/name
 s=path.lstat()
 check(stat.S_ISREG(s.st_mode) and not stat.S_ISLNK(s.st_mode),'regular nonsymlink retained input '+str(path))
 check(s.st_size<=131072,'per-input 128KiB read bound '+str(path))
 raw=path.read_bytes()
 check(len(raw)==s.st_size,'stable read length '+str(path))
 raw.decode('utf-8')
 aggregate+=len(raw)
 check(aggregate<=1048576,'aggregate retained-text read within 1MiB')
 if expected: check(sha(raw)==expected,'expected SHA256 '+str(path))
 retained[str(path)]=raw
 identities[str(path)]={'bytes':len(raw),'sha256':sha(raw),'inode':s.st_ino,'mtimeNs':s.st_mtime_ns,'mode':stat.S_IMODE(s.st_mode)}
 return raw
check(not ROOT.exists() and not ROOT.is_symlink(),'new private review destination absent')
pmraw=read(PREP,'manifest.json','0f1135fc652937ea6c4a6957fa8914e41d9bacadbb9a1f694f8acbb391482835')
pm=parse(pmraw)
check(pm['payloadFiles']==7 and len(pm['files'])==7,'seven original preparation payloads')
check(set(p.name for p in PREP.iterdir())==set(pm['files'])|{'manifest.json'},'exact eight-file preparation inventory')
prep_bytes={'manifest.json':pmraw}
for name,identity in sorted(pm['files'].items()):
 check(pathlib.PurePosixPath(name).name==name,'flat safe preparation path '+name)
 raw=read(PREP,name,identity['sha256'])
 check(len(raw)==identity['bytes'],'preparation manifest length '+name)
 prep_bytes[name]=raw
check(sum(len(x) for n,x in prep_bytes.items() if n!='manifest.json')==pm['payloadBytes'],'preparation aggregate payload length')
check(sha(prep_bytes['capture-source.py'])==SOURCE,'prepared execution source exact')
check(sha(prep_bytes['original-capture-source.py'])=='b5dfc578c23c1eeebc929a5a8acc69a3269c3cd76b105141bd7aafdf1115eac7','original refresh source exact')
old='/Users/m1/builds/hanlin-linux-current-gates-r5-ff770f81'
new=str(ACTUAL)
check(prep_bytes['original-capture-source.py'].count(old.encode())==1,'one original output-directory occurrence')
check(prep_bytes['original-capture-source.py'].replace(old.encode(),new.encode())==prep_bytes['capture-source.py'],'output-directory-only exact-byte source change')
ast.parse(prep_bytes['capture-source.py'].decode())
routes=parse(prep_bytes['original-endpoint-records.json'])
check([(r['name'],r['endpoint']) for r in routes]==EXPECTED_ROUTES,'exact endpoint dependency and order')
check(sha(prep_bytes['original-endpoint-records.json'])=='f5e99e7bd402b85c1bbb8a4bff0740ff7c8ae7999e562d73e1e92cb8a640f141','endpoint-input dependency SHA')
expected_actual={'capture-source.py','current-gates.json','activation-readiness.json','request-records.json','activation-names.stdout.json','activation-names.stderr','sentinel-job.json'}
for name,_ in EXPECTED_ROUTES: expected_actual.update((name+'.stdout.json',name+'.stderr'))
check({p.name for p in ACTUAL.iterdir()}==expected_actual,'exact nineteen-file actual refresh inventory')
actual_bytes={}
expected_hashes={
 'capture-source.py':SOURCE,
 'current-gates.json':'ccfac3eb44939188b5cea18387b467ebab559425c37758a7afd86349aa023019',
 'activation-readiness.json':'cf6294230465e2d5dd7079fa8e45ddb948caf6d8221a95d6d559d3aed415d199',
 'sentinel-job.json':'63a8e6c2a4f2c3dcc837ea0dbb213ee8221e39b0e354e8cb68047a9bb9f733d8'}
for name in sorted(expected_actual):
 actual_bytes[name]=read(ACTUAL,name,expected_hashes.get(name))
 if name.endswith('.json'):check(actual_bytes[name].endswith(b'\n'),'retained JSON terminal newline '+name)
check(actual_bytes['capture-source.py']==prep_bytes['capture-source.py'],'actual self-retained source equals reviewed prepared bytes')
records=parse(actual_bytes['request-records.json'])
check(type(records) is list and len(records)==6,'exact six request receipts')
check([(r['name'],r['endpoint']) for r in records]==EXPECTED_ROUTES,'actual six request names endpoints and order')
terminal=parse(actual_bytes['sentinel-job.json']);job=terminal['job']
check(terminal.get('ok') is True and job['id']=='job_f47e5b2c6f02','exact retained actual terminal identity')
check(job['host']=='host_4b47bdb65d00e49d' and job['tool']=='script_run','recorded Mac1 script-run identity')
check(job['status']=='succeeded' and type(job['exit_code']) is int and job['exit_code']==0 and job['error'] is None,'actual successful terminal')
check(job['output_truncated'] is False and job['timeout_s']==90,'terminal untruncated and 90-second outer allowance')
jstart,jend=dt(job['started_at']),dt(job['finished_at'])
check(0<(jend-jstart).total_seconds()<=90,'recorded job duration within outer allowance')
check(abs((jend-jstart).total_seconds()-job['duration_s'])<0.02,'terminal rounded duration agrees')
data={};response_bindings=[];previous=jstart
for rec in records:
 name=rec['name'];out=actual_bytes[name+'.stdout.json'];err=actual_bytes[name+'.stderr']
 check(type(rec['exit']) is int and rec['exit']==0,'original gh exit0 '+name)
 check(rec['stdoutBytes']==len(out) and rec['stdoutSHA256']==sha(out),'exact response bytes/hash '+name)
 check(rec['stderrBytes']==len(err) and rec['stderrSHA256']==sha(err) and err==b'','exact empty stderr '+name)
 a,b=dt(rec['startedUTC']),dt(rec['finishedUTC'])
 check(previous<=a<=b<=jend,'sequential retained request timing '+name)
 check((b-a).total_seconds()<=8.1,'recorded request within original subprocess allowance '+name)
 previous=b;data[name]=parse(out)
 response_bindings.append({'name':name,'endpoint':rec['endpoint'],'startedUTC':rec['startedUTC'],'finishedUTC':rec['finishedUTC'],'ghExit':rec['exit'],'rawResponse':{'privatePath':str(ACTUAL/(name+'.stdout.json')),'bytes':len(out),'sha256':sha(out)},'stderr':{'privatePath':str(ACTUAL/(name+'.stderr')),'bytes':len(err),'sha256':sha(err)},'rawResponseIncludedInPublicBundle':False})
latest=data['kit-latest'];tag=data['kit-0804-tag'];main=data['kit-main'];binary=data['kit-binary'];pr=data['own-pr48'];app=data['app160-base']
check(latest['id']==473751750 and latest['tag_name']=='0.2.2026120804','latest actual release id and tag')
check(latest['published_at']=='2026-12-08T13:08:39Z','latest actual release publication time')
check(latest['url']=='https://api.github.com/repos/swipt-automation/SwiptermKit/releases/473751750','latest official response URL identity')
check(tag['ref']=='refs/tags/0.2.2026120804' and tag['object']['type']=='commit' and tag['object']['sha']==PACKAGE,'0804 actual direct-commit tag object')
check(main['ref']=='refs/heads/main' and main['object']['type']=='commit' and main['object']['sha']==PRODUCER,'actual producer main direct-commit ref')
check(binary['id']==473751631 and binary['tag_name']=='binary.b5c4478e10b3','actual fixed binary release identity')
check(binary['target_commitish']==PRODUCER,'actual binary target producer identity')
assets=[{key:x[key] for key in ('id','name','size','digest')} for x in binary['assets']]
check(assets==EXPECTED_ASSETS,'exact advertised two asset id/name/size/digest identities')
for asset in binary['assets']:
 check(asset['url']=='https://api.github.com/repos/swipt-automation/SwiptermKit/releases/assets/'+str(asset['id']),'official asset API identity '+asset['name'])
 check(asset['browser_download_url']=='https://github.com/swipt-automation/SwiptermKit/releases/download/binary.b5c4478e10b3/'+asset['name'],'fixed official advertised artifact URL '+asset['name'])
check(pr['number']==48 and pr['state']=='open' and pr['draft'] is True,'own PR48 actual open/draft identity')
check(pr['head']['sha']=='e9feb4fc9df42a106d963e7ff796710518388fbd' and pr['base']['sha']==APP,'own PR head and original App160 base')
check(pr['base']['repo']['full_name']=='davidpovarsky/hanlin-ai','own PR repository identity')
check(type(pr['body']) is str,'own PR body is text')
check(app['ref']=='refs/heads/codex/hanlin-app160-original-host-20261208' and app['object']['type']=='commit' and app['object']['sha']==APP,'actual original App160 direct-commit ref')
gates=parse(actual_bytes['current-gates.json'])
activation=parse(actual_bytes['activation-readiness.json'])
namesdoc=parse(actual_bytes['activation-names.stdout.json'])
check(set(namesdoc)=={'total_count','names'},'actual secret metadata projection has only total_count and names')
names=namesdoc['names']
check(type(namesdoc['total_count']) is int and type(names) is list and all(type(x) is str and x for x in names),'secret-name-only schema')
check(len(names)==len(set(names))==namesdoc['total_count']==14 and len(names)<=100,'complete fourteen distinct repository secret names')
check(actual_bytes['activation-names.stderr']==b'','names-only request empty stderr')
check(activation['reportedTotal']==activation['repositorySecretNamesReturned']==14,'activation projection exact counts')
check(activation['rawNamesBytes']==len(actual_bytes['activation-names.stdout.json']) and activation['rawNamesSHA256']==sha(actual_bytes['activation-names.stdout.json']),'private raw-name hash and bytes')
check(activation['protectionReadTokenPresent']==('HANLIN_UPSTREAM_PROTECTION_READ_TOKEN' in names) is False,'first required repository name absent')
check(activation['renovateTokenPresent']==('RENOVATE_TOKEN' in names) is False,'second required repository name absent')
check(activation['secretValuesRead'] is False and activation['credentialMutation'] is False and activation['rawNamesRemainPrivate'] is True,'names-only no-value no-mutation flags')
check(activation['request']['endpoint']=='repos/davidpovarsky/hanlin-ai/actions/secrets?per_page=100' and activation['request']['selection']=='total_count and secret names only' and activation['request']['exit']==0,'exact original names-only request projection')
check(previous<=dt(activation['request']['startedUTC'])<=dt(activation['observedAtUTC'])<=dt(gates['atUTC'])<=jend,'seventh names-only request and final projection timing')
expected={
 'atUTC':gates['atUTC'],'metadataGETs':6,'secretNameGETs':1,'archiveBodyRequests':0,
 'latestTag':latest['tag_name'],'latestReleaseID':latest['id'],'latestPublishedAt':latest['published_at'],
 'packageRevision':tag['object']['sha'],'kitMainRevision':main['object']['sha'],
 'binaryReleaseID':binary['id'],'assets':assets,'ownPRHead':pr['head']['sha'],'ownPRBase':pr['base']['sha'],
 'ownPRDraft':pr['draft'],'ownPRState':pr['state'],'ownPRBodySHA256':sha(pr['body'].encode()),
 'app160Ref':app['object']['sha'],'activation':activation,'runtimeOrDistributionAcceptance':False}
check(gates==expected,'entire actual current-gates projection independently matches saved responses')
printed=parse(job['output'].encode())
expected_print={'result':gates,'currentGatesSHA256':sha(actual_bytes['current-gates.json']),'activationSHA256':sha(actual_bytes['activation-readiness.json']),'sourceSHA256':SOURCE}
check(printed==expected_print,'entire retained terminal output matches exact saved projection hashes')
check(job['notify_spec']=={} and all(v is None for v in job['notified'].values()),'terminal contains no notification addresses or payloads')
for path,identity in identities.items():
 s=pathlib.Path(path).lstat()
 check(stat.S_ISREG(s.st_mode) and (s.st_ino,s.st_size,s.st_mtime_ns)==(identity['inode'],identity['bytes'],identity['mtimeNs']),'retained input stat stable during review '+path)
safe_identity={
 'latestRelease':{'id':latest['id'],'tag':latest['tag_name'],'publishedAt':latest['published_at'],'url':latest['url']},
 'packageTag':{'ref':tag['ref'],'objectType':tag['object']['type'],'objectSHA':tag['object']['sha'],'peeledLookupPerformed':False,'interpretation':'Direct commit object returned; no annotated-tag peeling needed for this retained response.'},
 'producerMain':{'ref':main['ref'],'objectType':main['object']['type'],'objectSHA':main['object']['sha']},
 'binaryRelease':{'id':binary['id'],'tag':binary['tag_name'],'targetCommitish':binary['target_commitish'],'assets':assets,'combinedAdvertisedAssetBytes':sum(a['size'] for a in assets),'artifactBodiesRequestedOrRehashedInThisReview':False},
 'ownPR':{'number':pr['number'],'state':pr['state'],'draft':pr['draft'],'headSHA':pr['head']['sha'],'baseSHA':pr['base']['sha'],'bodySHA256':sha(pr['body'].encode()),'fullRawBodyPublic':False},
 'app160Ref':{'ref':app['ref'],'objectType':app['object']['type'],'objectSHA':app['object']['sha']},
 'repositorySecretNames':{'reportedTotal':14,'distinctReturnedNames':14,'requiredProtectionReadNamePresent':False,'requiredRenovateNamePresent':False,'rawNamesPublic':False,'secretValuesRead':False,'credentialMutation':False}}
custody={'schema':'hanlin.retained-private-metadata-response-custody.v1','originalPrivateRoot':str(ACTUAL),'scope':'Exact saved UTF-8 files read for this review; hashes bind bytes, not a new request or archive verification.','files':{name:{'privatePath':str(ACTUAL/name),'bytes':len(raw),'sha256':sha(raw),'rawSecretNames':name=='activation-names.stdout.json','fullRawPR':name=='own-pr48.stdout.json'} for name,raw in sorted(actual_bytes.items())}}
finished=datetime.datetime.now(datetime.timezone.utc).isoformat()
review={
 'schema':'hanlin.current-candidate-metadata-retained-review.v1',
 'disposition':'RETAINED_ORIGINAL_METADATA_REFRESH_CONSISTENT_WITH_SCOPED_OBSERVATION',
 'blockingFindings':[],'reviewStartedUTC':started,'reviewFinishedUTC':finished,
 'sourcePreparation':{'root':str(PREP),'files':8,'manifestSHA256':sha(pmraw),'sourceSHA256':SOURCE,'originalSourceSHA256':sha(prep_bytes['original-capture-source.py']),'onlyChange':'original output directory replaced by current-g4-publication private output','endpointInputSHA256':sha(prep_bytes['original-endpoint-records.json']),'rootReportedPredispatchBindingNotReexecuted':True},
 'actualExecution':{'jobID':job['id'],'startedUTC':job['started_at'],'finishedUTC':job['finished_at'],'durationSecondsRoundedAsRecorded':job['duration_s'],'terminalExit':job['exit_code'],'terminalStatus':job['status'],'outerTimeoutSeconds':job['timeout_s'],'outputTruncated':job['output_truncated'],'metadataGETs':6,'separateNamesOnlyGETs':1,'allOriginalGhRecordedExits':0,'allCapturedStderrBytes':0,'retainedTerminalSHA256':sha(actual_bytes['sentinel-job.json']),'retainedCurrentGatesSHA256':sha(actual_bytes['current-gates.json']),'retainedRequestRecordsSHA256':sha(actual_bytes['request-records.json']),'retainedActivationSHA256':sha(actual_bytes['activation-readiness.json'])},
 'identities':safe_identity,'mechanicalRecordChecks':len(checks),'actualTestsRunByReviewer':0,
 'sourceSupportedScope':{'originalCodeHasNoRetryPath':True,'originalCodeRequestsNoArtifactBody':True,'originalSecretQueryIsNamesOnly':True,'allActualRequestRecordsMatchBoundRoutes':True},
 'custody':{'retainedActualFilesRead':19,'retainedActualBytesRead':sum(len(x) for x in actual_bytes.values()),'retainedPreparationFilesRead':8,'retainedPreparationBytesRead':sum(len(x) for x in prep_bytes.values()),'allInputSizesInodesMtimesStableAtClose':True,'fullPRAndRawSecretNamesRemainInOriginalPrivateRoot':True,'noOriginalFilesChanged':True,'noSecondPrivateRawResponseCopy':True},
 'publicEvidence':{'actualProjectionAndRequestRecordsUnchanged':True,'retainedTerminalUnchanged':True,'originalPreparationEightFilesUnchanged':True,'sixRawAPIResponseBodiesNotCopied':True,'fullPRResponseNotCopied':True,'rawSecretNameListNotCopied':True,'privateResponseHashesRetained':True},
 'limits':['This is a retained-record review, not a new freshness observation.','The original gh exit codes and parsed body identities are retained; no HTTP header/status trace or independent TLS record was collected.','Asset sizes and SHA-256 digests are the advertised API metadata. No archive body was downloaded or rehashed in this operation or review.','Repository secret-name absence does not establish organization/environment inheritance or effective-job permissions.','The original script retains fixed 0804 tag and binary checks alongside latest-release metadata; it does not automatically substitute a candidate.','The self-retained script and terminal source hash agree; root supplied the pre-dispatch verification statement. This review did not reread the root working dependency.','No native, unit-test, process, notification/job, source collector, signature, archive, service, credential, publication or root Git operation was performed by the reviewer.'],
 'acceptance':{'runtime':False,'simulator':False,'physicalDevice':False,'securityClearance':False,'legalClearance':False,'product':False,'distribution':False,'gatePromotion':False}}
ROOT.mkdir(mode=0o700)
public=ROOT/'public';public.mkdir(mode=0o700)
def save(name,raw):
 path=public/name
 path.parent.mkdir(mode=0o700,parents=True,exist_ok=True)
 with path.open('xb') as f:f.write(raw)
 path.chmod(0o444)
for name,raw in sorted(prep_bytes.items()):save('original-preparation/'+name,raw)
for name in ('capture-source.py','current-gates.json','activation-readiness.json','request-records.json','sentinel-job.json'):save('actual/'+name,actual_bytes[name])
save('observations/response-bindings.json',encoded({'responses':response_bindings,'safeIdentityProjection':safe_identity}))
save('observations/verification.json',encoded({'status':'ALL_RETAINED_RECORD_CHECKS_PASSED','checks':checks,'scope':'Source/text comparisons only; no tests or replay.'}))
save('private-response-custody.json',encoded(custody))
save('review.json',encoded(review))
reader=pathlib.Path(__file__).read_bytes()
save('readers/verify_retained_metadata.py',reader)
readme="""# Original candidate metadata refresh — retained result review

The original prepared refresh ran once as job_f47e5b2c6f02 on 2026-12-09, from 02:11:28.418782 to 02:11:31.585553 UTC. Its retained terminal reports success/exit 0 and untruncated output. Six metadata requests and one separate repository-secret-name request completed. This review used saved text only and made no requests or job queries.

The saved official response fields still identify release 0.2.2026120804, package commit 12384d711b95fce50da5ec43acba78e3be45c0b6, producer main commit 3e36254af48c34214e739f5b5a0c09ae220a49ca and binary release 473751631. The tag response names a direct commit object. Both advertised asset IDs, sizes and SHA-256 digests equal the prior qualified values; their combined advertised size is 55,265,269 bytes. No artifact body was requested or rehashed.

Own PR48 was open and draft at head e9feb4fc9df42a106d963e7ff796710518388fbd, with App160 base b597867b63772a6bf8e691348466bafaf7fbe5b6. Its body digest is retained; its full raw response stays private. The names-only repository inventory contained 14 distinct names of 14 reported. HANLIN_UPSTREAM_PROTECTION_READ_TOKEN and RENOVATE_TOKEN were absent at repository level. No values were read or credentials changed. Organization/environment inheritance and effective-job permissions remain outside this evidence.

The unchanged actual projection, six request records and exact terminal are under actual/. The eight-file source preparation is retained under original-preparation/. All six raw API responses and the raw secret-name list remain in the original private directory; private-response-custody.json records exact paths, lengths and hashes without their contents. The original gh code captures process exits and response bodies, not HTTP header/status or TLS traces.

The review verifies every prepared file, every recorded response hash and timing, exact IDs/digests, the complete projection, names-only flags, and terminal-to-file binding. It does not advance any runtime, simulator, device, security, legal, product or distribution acceptance. The source preparation's historical NOT_EXECUTED state is unchanged; this additive result describes the later actual operation.

Only this frozen public directory is proposed for root intake. Root remains the sole Git, publication and archive owner.
"""
save('README.md',readme.encode())
files={}
for path in sorted(public.rglob('*')):
 if path.is_file():
  raw=path.read_bytes()
  check(actual_bytes['activation-names.stdout.json'] not in raw,'raw secret-name response not embedded '+str(path.relative_to(public)))
  check(actual_bytes['own-pr48.stdout.json'] not in raw,'full raw PR response not embedded '+str(path.relative_to(public)))
  files[str(path.relative_to(public))]={'bytes':len(raw),'sha256':sha(raw)}
manifest={'schema':'hanlin.frozen-public-text-manifest.v1','status':'FROZEN_PUBLIC_CANDIDATE_NOT_ROOT_INTAKEN','files':files,'payloadFiles':len(files),'payloadBytes':sum(x['bytes'] for x in files.values()),'excludedPrivateBodies':['six actual API response bodies','raw repository-secret-name list'],'rootOnlyIntakePublicationAndArchive':True}
save('manifest.json',encoded(manifest))
for path in sorted((p for p in public.rglob('*') if p.is_dir()),reverse=True):path.chmod(0o555)
public.chmod(0o555);ROOT.chmod(0o555)
print(json.dumps({'status':review['disposition'],'publicRoot':str(public),'report':{'path':str(public/'review.json'),**files['review.json']},'manifest':{'path':str(public/'manifest.json'),'bytes':len(encoded(manifest)),'sha256':sha(encoded(manifest))},'filesIncludingManifest':len(files)+1,'payloadBytes':manifest['payloadBytes'],'totalBytesIncludingManifest':manifest['payloadBytes']+len(encoded(manifest)),'actualRequestRecordsSHA256':sha(actual_bytes['request-records.json']),'privateCustody':files['private-response-custody.json'],'mechanicalRecordChecks':review['mechanicalRecordChecks'],'actualWindow':[job['started_at'],job['finished_at']],'metadataGETs':6,'namesOnlyGETs':1,'secretNameCount':14,'rawPRPublic':False,'rawNamesPublic':False,'newRequests':0,'rootGitMutation':False},sort_keys=True))
