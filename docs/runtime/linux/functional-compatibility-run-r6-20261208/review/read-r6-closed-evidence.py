from pathlib import Path
import datetime,hashlib,json,stat
W=Path('/Users/m1/builds/hanlin-linux-compatibility-0804-ff770f81-r6')
S=Path('/Users/m1/builds/hanlin-linux-compatibility-source-ff770f81/Scripts/Runtime/linux-poc')
RUN='compatibility-0804-ff770f81-r6'
def sha(b):return hashlib.sha256(b).hexdigest()
def rb(p,cap=1048576):
 st=p.lstat();assert stat.S_ISREG(st.st_mode) and st.st_size<=cap
 b=p.read_bytes();assert len(b)==st.st_size;return b
def item(p,value=True):
 b=rb(p);r={'path':str(p),'bytes':len(b),'sha256':sha(b)}
 if value:r['value']=json.loads(b) if p.suffix=='.json' else b.decode()
 return r
out={'atUTC':datetime.datetime.now(datetime.timezone.utc).isoformat(),
 'readerCorrection':'Prior read-only reader assumed status was a string; original installed-query status is the array [installed]. Its AssertionError is preserved separately and is not a runtime result. This successor uses the retained actual schema and reports mismatches explicitly.',
 'testsOrPackageOrSignatureOrNativeOrProviderEnumerationExecuted':False}
phase_data=rb(W/'compatibility-phase.json');phase=json.loads(phase_data);phase_sha=sha(phase_data)
runtime=[json.loads(l) for l in rb(W/'receipts/compatibility-runtime.stdout.log').splitlines()]
assert all(r.get('run_id')==RUN for r in runtime)
commands={r['id']:r for r in phase['commands']}
gate_rows=[];requests=[]
for stage in ('cli','indexes','fetch','install','tools','complete'):
 qpath=W/'gates'/(stage+'.request.json');apath=W/'gates'/(stage+'.admission.json')
 qd=rb(qpath);ad=rb(apath);q=json.loads(qd);a=json.loads(ad);requests.append((stage,q))
 matching=[r for r in runtime if r.get('check')=='compatibility_admission' and r.get('stage')==stage]
 assert len(matching)==1
 row={'stage':stage,'request':item(qpath,False),'admission':item(apath,False),
  'requestRunMatches':q.get('run_id')==RUN,'requestPhaseMatches':q.get('phase_spec_sha256')==phase_sha,
  'requestSHAInAdmissionMatches':a['request_sha256']==sha(qd),
  'runtimeHashBindingsMatch':matching[0]['request_sha256']==sha(qd) and matching[0]['admission_sha256']==sha(ad),
  'savedReceiptByteEqual':rb(W/'receipts'/('gate-'+stage+'.json'))==ad,
  'requestKeys':list(q),'admissionStatus':a.get('status'),'admissionRun':a.get('run_id')}
 assert all(row[k] for k in ('requestRunMatches','requestPhaseMatches','requestSHAInAdmissionMatches','runtimeHashBindingsMatch','savedReceiptByteEqual'))
 if stage in ('cli','fetch'):row['requestValue']=q
 for c in a.get('commands',[]):
  assert c['id'] not in commands;commands[c['id']]=c
 gate_rows.append(row)
out['gates']=gate_rows
raw_commands=[]
for p in sorted((W/'raw').glob('*.command.json')):
 row=json.loads(rb(p));cid=row['command']['id'];assert row['run_id']==RUN and row['command']==commands[cid]
 streams={}
 for label in ('stdout','stderr'):
  expect=row[label];path=W/expect['path'];assert path.resolve().is_relative_to(W)
  b=rb(path,4194304);assert (len(b),sha(b))==(expect['bytes'],expect['sha256'])
  streams[label]={'bytes':len(b),'sha256':sha(b)}
  if cid.startswith('tool-') or cid in ('apk-version','apk-update','apk-fetch','apk-verify','apk-simulate','apk-simulate-local','apk-install'):
   streams[label]['text']=b.decode()
 raw_commands.append({'id':cid,'commandSHA256':sha(rb(p)),'argvMatchesAdmittedOrFixed':True,'environmentMatchesPhase':row['environment']==phase['environment'],
  'shellExit':row['shell_exit'],'seconds':row['seconds'],'timedOut':row['timed_out'],'streams':streams})
 assert row['environment']==phase['environment'] and not row['timed_out']
 assert row['shell_exit']==(1 if cid in ('apk-help','apk-help-add','apk-help-query','apk-help-fetch','apk-help-verify') else 0)
assert len(raw_commands)==len(commands)==22
out['commands']=raw_commands
out['fetchBinding']=item(W/'receipts/fetch-name-binding.json')
binding=out['fetchBinding']['value'];selection=json.loads(rb(W/'receipts/original-solver-admission.json'))
out['solverReceipt']=item(W/'receipts/original-solver-admission.json',False)
out['solverProjection']={k:v for k,v in selection.items() if k!='packages'}
out['payloadReceipt']=item(W/'receipts/authenticated-package-payloads.json')
out['toolReceipt']=item(W/'receipts/tool-results.json')
out['bindingActualRunChecks']={
 'runMatches':binding['run_id']==RUN,'phaseMatches':binding['phase_spec_sha256']==phase_sha,
 'requestMatches':binding['request_sha256']==sha(rb(W/'gates/fetch.request.json')),
 'queryStdoutMatches':binding['original_query_stdout_sha256']==sha(rb(W/'raw/apk-query.stdout')),
 'selectionSHA256Matches':binding['original_solver_selection_sha256']==sha(json.dumps(selection,sort_keys=True,allow_nan=False).encode())}
assert all(out['bindingActualRunChecks'].values())
catalog=json.loads(rb(S/'compatibility/catalog.json'));fm=json.loads(rb(S/'compatibility/fixtures.json'))
out['installedQueries']=[]
for name,expected_names in [('apk-installed-before',catalog['installed_names']),('apk-query',list(catalog['records'])),('apk-installed',list(catalog['records']))]:
 b=rb(W/'raw'/(name+'.stdout'));rows=json.loads(b);assert isinstance(rows,list)
 by={r['name']:r for r in rows};assert len(by)==len(rows) and set(by)==set(expected_names)
 mismatches=[]
 for n,row in by.items():
  expected=catalog['records'][n]
  for field,k in [('version','version'),('arch','architecture'),('origin','originPackage'),('license','licenseFromMetadata'),('commit','aportsCommit')]:
   if row.get(field,'')!=expected.get(k,''):mismatches.append({'name':n,'field':field,'actual':row.get(field),'expected':expected.get(k)})
  for field,k in [('file-size','archiveBytesFromMetadata'),('installed-size','installedBytesFromMetadata')]:
   if type(row.get(field,0)) is not int or row.get(field,0)!=expected[k]:mismatches.append({'name':n,'field':field,'actual':row.get(field),'expected':expected[k]})
  if name!='apk-query' and row.get('status')!=['installed']:mismatches.append({'name':n,'status':row.get('status')})
 out['installedQueries'].append({'id':name,'bytes':len(b),'sha256':sha(b),'recordCount':len(rows),'matchesFrozenExpectedNames':True,'mismatches':mismatches,'statusValues':sorted({json.dumps(r.get('status')) for r in rows})})
out['toolOutputs']=[]
for tool,expected in fm['expected_outputs'].items():
 b=rb(W/'raw'/('tool-output-'+tool),65536)
 out['toolOutputs'].append({'tool':tool,'bytes':len(b),'sha256':sha(b),'matchesExactFixture':len(b)==expected['bytes'] and sha(b)==expected['sha256'] and b.hex()==expected['hex'],'text':b.decode()})
# Rehash only retained payload/capture files, with no signature, index parser or package operation.
refs={}
def walk(stage,node):
 if isinstance(node,dict):
  if {'path','bytes','sha256'}.issubset(node) and isinstance(node['path'],str):
   rel=node['path'];p=W/rel
   assert not p.is_symlink() and p.resolve().is_relative_to(W)
   identity={'bytes':node['bytes'],'sha256':node['sha256']}
   if rel in refs:assert {k:refs[rel][k] for k in identity}==identity;refs[rel]['stages'].append(stage)
   else:
    st=p.lstat();assert stat.S_ISREG(st.st_mode) and 0<=st.st_size<=104857600
    h=hashlib.sha256();count=0
    with p.open('rb') as f:
     for b in iter(lambda:f.read(1048576),b''):h.update(b);count+=len(b)
    assert count==st.st_size==node['bytes'] and h.hexdigest()==node['sha256']
    refs[rel]={'path':rel,'bytes':count,'sha256':h.hexdigest(),'guestPath':node.get('guest_path'),'stages':[stage],'matchesRecordedIdentity':True}
  for value in node.values():walk(stage,value)
 elif isinstance(node,list):
  for value in node:walk(stage,value)
for stage,q in requests:walk(stage,q)
assert len(refs)<=256 and sum(r['bytes'] for r in refs.values())<=512*1024**2
out['capturedFileCustody']=list(refs.values())
payloads=out['payloadReceipt']['value'];assert isinstance(payloads,list)
expected={p['name']+'-'+p['version']+'.apk':p for p in selection['packages']}
manifest={r['filename']:r for r in payloads};assert len(manifest)==len(expected)==40 and set(manifest)==set(expected)
captured={Path(r['guestPath']).name:r for r in refs.values() if r['guestPath'] and r['guestPath'].startswith('/work/hanlin-compat/payload/')}
assert set(captured)==set(manifest)
for name,r in manifest.items():
 assert r['bytes']==expected[name]['archiveBytesFromMetadata']==captured[name]['bytes']
 assert r['sha256']==captured[name]['sha256'] and r['index_control_checksum']==expected[name]['indexControlChecksum']
out['payloadCustodySummary']={'payloadCount':40,'actualArchiveBytes':sum(p['bytes'] for p in payloads),'allCapturedBytesMatchManifestAndSelection':True,
 'signatureVerificationRepeated':False,'scope':'Retained file hashes and original run receipts only'}
allowed={(r['bytes'],r['sha256']) for r in payloads}
index_pairs={(539859,'e35bba8d209f28d517ca8b4e991c282d2d7d9c05a30a11d9203cdd039bcd6191'),(2498430,'2ec0ed465d00bd863eeb4a7174f6e7f285517fad0f7817f8e264bc861c6686a5')}
out['cacheCustody']=[]
for stage,q in requests:
 if 'indexes' in q:
  rows=q['indexes'];indexrows=[r for r in rows if Path(r['guest_path']).name.startswith('APKINDEX.')]
  others=[r for r in rows if r not in indexrows]
  exactindexes={(r['bytes'],r['sha256']) for r in indexrows}==index_pairs and len(indexrows)==2
  exactcopies=all((r['bytes'],r['sha256']) in allowed for r in others)
  out['cacheCustody'].append({'stage':stage,'indexCount':len(indexrows),'payloadCacheCopies':len(others),'indexesMatchFrozenSnapshot':exactindexes,'otherFilesMatchActualPayloadBytes':exactcopies})
out['databaseCustody']=[]
for label in ('initial-db','simulated-db','installed-db','final-db'):
 b=rb(W/'raw'/label);records={}
 for para in b.decode().split('\n\n'):
  fields={}
  for line in para.splitlines():
   if len(line)>1 and line[1]==':':fields.setdefault(line[0],[]).append(line[2:])
  if 'P' in fields:
   name=fields['P'][0];assert name not in records;records[name]=fields
 expected_names=set(catalog['installed_names']) if label in ('initial-db','simulated-db') else set(catalog['records'])
 matches=set(records)==expected_names and all(all(f.get(k,[''])[0]==catalog['records'][n][ek] for k,ek in [('V','version'),('A','architecture'),('L','licenseFromMetadata'),('C','indexControlChecksum')]) for n,f in records.items())
 out['databaseCustody'].append({'label':label,'bytes':len(b),'sha256':sha(b),'recordCount':len(records),'matchesExactCatalogIdentity':matches})
out['worldCustody']=[item(W/'raw'/n) for n in ('initial-world','simulated-world','installed-world','final-world')]
print(json.dumps(out,separators=(',',':')))

