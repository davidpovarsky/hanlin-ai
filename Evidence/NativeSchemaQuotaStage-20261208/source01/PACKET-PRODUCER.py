from pathlib import Path
import json,hashlib,stat,io,tarfile,gzip,datetime,subprocess
repo=Path('/mnt/development/projects/worktrees/hanlin-schema-quota-fixture-3be487f3')
e=repo/'Evidence'
fixture=e/'NativeSchemaQuota-20261208/candidate04/fixture'
control=e/'NativeSchemaQuotaControl-20261208/candidate01'
out=Path('/mnt/development/projects/evidence/hanlin-shortcuts-request-file-3be487f3/schema-quota59-stage-source01')
assert not out.exists()
def sha(b):return hashlib.sha256(b).hexdigest()
fmbytes=(fixture/'FIXTURE_COMPLETE_MANIFEST.json').read_bytes()
smbytes=(fixture/'SOURCE_MANIFEST.json').read_bytes()
assert sha(fmbytes)=='07ad77b01944ced3314b3167bb605ca0f1f3e83a398afbd0f892199f39192240'
assert sha(smbytes)=='cb9b63be180bd351ac8cd3caa03789f1c799b91a4c2c03e26c38dedaa772de53'
fm=json.loads(fmbytes);sm=json.loads(smbytes)
assert len(fm['files'])==190 and len(sm['sourceFiles'])==173
assert sum(r['bytes'] for r in fm['files'])==1971623 and len(fmbytes)==47471
assert {p.relative_to(fixture).as_posix() for p in fixture.rglob('*') if p.is_file()}=={r['path'] for r in fm['files']}|{'FIXTURE_COMPLETE_MANIFEST.json'}
for r in sm['sourceFiles']:
 matches=[x for x in fm['files'] if x['path']==r['path']]
 assert len(matches)==1 and all(matches[0][k]==r[k] for k in ['bytes','sha256','mode'])
original_swift={r['path'] for r in sm['sourceFiles'] if r['path'].endswith('.swift')}
target_test=original_swift-{'provenance/OriginalHanlinPlatformPackage.swift'}
private={'host/Sources/HanlinSchemaQuotaHost.swift','host/Sources/NativeLinkIdentity.swift','packages/HanlinSchemaQuotaNativeHost/Sources/HanlinSchemaQuotaNativeHost/NativeHost.swift'}
projected={'packages/HanlinPlatform/Package.swift','packages/HanlinSchemaQuotaNativeHost/Package.swift'}
fixture_swift={r['path'] for r in fm['files'] if r['path'].endswith('.swift')}
assert len(original_swift)==160 and len(target_test)==159 and len(fixture_swift)==165
assert fixture_swift==original_swift|private|projected
assert sm['freshWholeOriginalTargets']=={'HanlinMiniAppCore':10,'HanlinScriptStore':6,'HanlinScriptExtensions':88}
cfgbytes=(control/'controller/RUN_CONFIG.json').read_bytes()
assert sha(cfgbytes)=='91cfc7323b885592a6a1a6f9c932fcc7d43f9bf4957975e9b56bb668cbaa7376'
cfg=json.loads(cfgbytes)
for field in ['nativeBuildAuthorized','nativeTestAuthorized','preparationAuthorized','projectGenerationAuthorized']:assert cfg[field] is False
assert cfg['acceptedPreparationResultSHA256'] is None
cmbytes=(control/'CONTROLLER-MANIFEST.json').read_bytes();assert sha(cmbytes)=='7e9f2ee885c80cc965bf5117b404fd1bb110eea624b227a72ee294dde0e40668'
cm=json.loads(cmbytes);assert len(cm['files'])==6
blobs={};rows=[]
def add(source,destination,expected_hash=None,expected_bytes=None,mode=0o644,category=''):
 assert not source.is_symlink() and source.is_file() and destination not in blobs
 b=source.read_bytes()
 if expected_hash:assert sha(b)==expected_hash,destination
 if expected_bytes is not None:assert len(b)==expected_bytes,destination
 assert mode==0o644
 p=Path(destination);assert not p.is_absolute() and '..' not in p.parts and p.as_posix()==destination
 assert not destination.endswith(('.o','.a','.swiftmodule','.dylib'))
 actual=stat.S_IMODE(source.stat().st_mode)
 blobs[destination]=(b,mode)
 rows.append({'path':destination,'bytes':len(b),'sha256':sha(b),'mode':mode,'sourcePath':str(source),'observedSourceMode':actual,'modeNormalized':actual!=mode,'category':category})
for r in fm['files']:add(fixture/r['path'],'fixture/'+r['path'],r['sha256'],r['bytes'],int(r['mode'],8),'fixtureManifestPayload')
add(fixture/'FIXTURE_COMPLETE_MANIFEST.json','fixture/FIXTURE_COMPLETE_MANIFEST.json',sha(fmbytes),len(fmbytes),category='fixtureManifestItself')
for r in cm['files']:add(control/r['path'],r['path'],r['sha256'],r['bytes'],int(r['mode'],8),'frozenController')
provenance=[
(control/'CONTROLLER-MANIFEST.json','SourceOnly/CONTROLLER-MANIFEST.json','7e9f2ee885c80cc965bf5117b404fd1bb110eea624b227a72ee294dde0e40668'),
(control/'PLAN.json','SourceOnly/CONTROL-PLAN.json','14e5bfb00b9a7389bdd9303ec114d21991b396e86e2743bd6b9184a9a6e62051'),
(e/'NativeSchemaQuotaControl-20261208/ResourcePolicyReview/RESOURCE-PROPOSAL-02.json','SourceOnly/RESOURCE-PROPOSAL-02.json','649e86554dd57cebfd48825e3aef7c09c649728df6242602a9e1ae42ae1eb239'),
(Path('/mnt/development/projects/evidence/hanlin-shortcuts-request-file-3be487f3/peer-reviews/schema-quota-control59-candidate01/REVIEW.json'),'SourceOnly/PEER-CONTROL-REVIEW.json','f0c9c04c33d6cd6c9d32fa50745e09771ced8496687b5e3f6c1c4283d317670f')]
for p,d,h in provenance:add(p,d,h,category='sourceOnlyProvenance')
assert len(rows)==201 and len({r['path'].casefold() for r in rows})==201
projection=json.loads(blobs['fixture/PROJECTION.json'][0])
archive=projection['retainedArchive']
assert archive['sourceMembers']==113 and archive['members']==112 and archive['sha256'] is None and archive['status']=='NOT_CREATED_SOURCE_PLAN_ONLY' and archive['remove']==['HanlinMiniAppCore.o']
manifest={'status':'SOURCE_PACKET_ONLY_UNADMITTED','owner':'/root/miniapps_share','controllerOwner':'/root/shortcuts_source','sourceCommit':'e16e1618d059975aafb97f210b173d04c41d9c43','fixtureEvidenceCommit':'740af86799eef2d1ab527163363f7cfbf1c9d4e9','controllerEvidenceCommit':'bf98702798c9cd139ef27b46dbb096325e269ad9','nativeBuildAuthorized':False,'nativeTestAuthorized':False,'preparationAuthorized':False,'projectGenerationAuthorized':False,'fileCount':len(rows),'totalBytes':sum(r['bytes'] for r in rows),'fixtureManifestRows':190,'fixtureFilesIncludingManifest':191,'fixtureBytesIncludingManifest':2019094,'originalSourceRows':173,'originalSwiftSuffixRows':160,'targetAndTestSwiftRows':159,'originalPackageManifestProvenanceSwift':1,'freshOriginalTargetSwiftFiles':104,'retainedOriginalTargetSwiftFiles':52,'wholeTestSwiftFiles':3,'privateHarnessSwiftFiles':3,'projectedPackageManifests':2,'allFixtureSwiftSuffixFiles':165,'modeRule':'Explicitly normalize packaged target files to frozen manifest/Git regular-file0644. observedSourceMode is retained; not a source-mode-preservation claim.','files':rows}
mb=(json.dumps(manifest,indent=2)+'\n').encode();mhash=sha(mb)
blobs['SOURCE-PAYLOAD-MANIFEST.json']=(mb,0o644)
tarbuf=io.BytesIO()
with tarfile.open(fileobj=tarbuf,mode='w',format=tarfile.PAX_FORMAT) as tar:
 for name,(b,mode) in sorted(blobs.items()):
  t=tarfile.TarInfo(name);t.size=len(b);t.mode=mode;t.uid=0;t.gid=0;t.uname='';t.gname='';t.mtime=0;tar.addfile(t,io.BytesIO(b))
payload=gzip.compress(tarbuf.getvalue(),mtime=0)
assert len(payload)<1024**2 and sum(len(x[0]) for x in blobs.values())<3*1024**2
with tarfile.open(fileobj=io.BytesIO(payload),mode='r:gz') as tar:
 members=tar.getmembers();assert len(members)==202 and all(m.isfile() and not m.issym() and not m.islnk() for m in members)
 for m in members:
  b=tar.extractfile(m).read();assert b==blobs[m.name][0] and m.mode==blobs[m.name][1]
out.mkdir(parents=True)
(out/'SOURCE-PAYLOAD-MANIFEST.json').write_bytes(mb)
(out/'source-payload.tar.gz').write_bytes(payload)
(out/'SOURCE-RESOURCE-PROPOSAL-02.json').write_bytes(provenance[2][0].read_bytes())
mapping={'createdAtUTC':datetime.datetime.now(datetime.timezone.utc).isoformat(),'scope':'GCP_SOURCE_ONLY_PACKET_NO_MAC_OR_NATIVE','packetOwner':'/root/miniapps_share','controllerOwner':'/root/shortcuts_source','rootDelegation':'Root stage59 source-only preparation; Source explicit sole-packet handoff, no competing producer.','fixtureManifestRows':190,'fixtureManifestBytes':47471,'fixtureFilesIncludingManifest':191,'fixtureBytesIncludingManifest':2019094,'controllers':6,'sourceOnlyProvenanceFiles':4,'payloadFiles':201,'tarMembersIncludingPayloadManifest':202,'originalSourceRows':173,'swiftPartition':{'freshTargets':104,'retainedTargets':52,'wholeTests':3,'originalPackageProvenance':1,'privateHarness':3,'projectedPackages':2,'total':165},'configFlagsRemainFalse':True,'archive113To112':'Projection declaration only;112 not created or hashed. No producer cached input accessed/copied.','sourceModesNormalized':[{k:r[k] for k in ['path','observedSourceMode','mode']} for r in rows if r['modeNormalized']],'payloadBytes':len(payload),'payloadSHA256':sha(payload),'payloadManifestSHA256':mhash,'uncompressedPayloadBytes':sum(len(x[0]) for x in blobs.values()),'sourceFilePayloadBytes':manifest['totalBytes'],'MacActions':0,'controllerRuns':0,'nativeExecutions':0}
rb=(json.dumps(mapping,indent=2)+'\n').encode();(out/'PACKET-REVIEW.json').write_bytes(rb)
print(json.dumps({'path':str(out),'packetSHA256':sha(payload),'packetBytes':len(payload),'manifestSHA256':mhash,'manifestBytes':len(mb),'reviewSHA256':sha(rb),'sourceRows':173,'fixtureFiles':191,'allPayloadFiles':201,'tarMembers':202,'sourceFilePayloadBytes':manifest['totalBytes'],'uncompressedPayloadBytes':mapping['uncompressedPayloadBytes'],'normalizations':len(mapping['sourceModesNormalized']),'nativeActions':0}))
