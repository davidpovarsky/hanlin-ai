from pathlib import Path
import datetime, hashlib, json, os, stat, sys, traceback

# Bind only after Root has materialized the owned data and completed the
# unchanged six-module installer. No historical host tuple is a current fact.
W_PATH = '/mnt/development/projects/worktrees/hanlin-sdk-consumer-first-insertion-uid999-3be487f3-01/source'
E_PATH = '/mnt/development/projects/worktrees/hanlin-sdk-consumer-first-insertion-uid999-3be487f3-01/evidence'
BASELINE_GIT = '223709242006af875f46961903f46c7d96689c7c'
INPUTS_GIT = '4a2a600a6d010bf4a961c0de7c16524f245f8f25'
if sys.flags.optimize or not sys.dont_write_bytecode:
 raise RuntimeError('This operator requires ordinary Python assertions and -B')
if any(value is None for value in (W_PATH, E_PATH, BASELINE_GIT)):
 raise RuntimeError('Actual owned source, evidence and post-installer baseline are unbound')
if os.getuid() != 999 or os.geteuid() != 999:
 raise RuntimeError('This isolated GCP data operator requires the admitted ordinary UID999')
W=Path(W_PATH);E=Path(E_PATH)
sha=lambda b:hashlib.sha256(b).hexdigest()
git=lambda b:hashlib.sha1(b'blob '+str(len(b)).encode()+b'\0'+b).hexdigest()
assert W.is_absolute() and E.is_absolute() and W.parent==E.parent and W!=E
assert W.resolve(strict=True)==W and E.resolve(strict=True)==E
assert not (W/'.git').exists() and not (W/'.git').is_symlink()

def physical(s):
 return {'device':s.st_dev,'inode':s.st_ino,'uid':s.st_uid,'gid':s.st_gid,
         'mode':stat.S_IMODE(s.st_mode),'nlink':s.st_nlink,'size':s.st_size,
         'mtime_ns':s.st_mtime_ns,'ctime_ns':s.st_ctime_ns}

def read_owned(path):
 assert path.resolve(strict=True)==path
 fd=os.open(path,os.O_RDONLY|os.O_NOFOLLOW|os.O_CLOEXEC)
 with os.fdopen(fd,'rb') as stream:
  first=os.fstat(stream.fileno())
  assert stat.S_ISREG(first.st_mode) and first.st_nlink==1 and first.st_uid==os.getuid()
  data=stream.read()
  last=os.fstat(stream.fileno())
 assert physical(first)==physical(last)==physical(path.lstat()),str(path)
 assert len(data)==last.st_size
 return data,{'git':git(data),'sha256':sha(data),'bytes':len(data),
              'physical':physical(last),'allocatedBytes':last.st_blocks*512}

def stable(row):
 return {key:row[key] for key in ('git','sha256','bytes','physical')}

inputs_raw,inputs_actual=read_owned(E/'FIRST-INSERTION-INPUTS.json')
assert inputs_actual['git']==INPUTS_GIT
inputs=json.loads(inputs_raw)
assert inputs['schema']=='hanlin-sdk-first-insertion-inputs.v1'
baseline_raw,baseline_actual=read_owned(E/'BASELINE.json')
assert baseline_actual['git']==BASELINE_GIT
baseline=json.loads(baseline_raw)
assert baseline['schema']=='hanlin-sdk-first-insertion-baseline.v1'
assert baseline['sourceCommit']==inputs['receiving']['commit']
assert baseline['sourceTree']==inputs['receiving']['tree']
assert baseline['sdkCommit']==inputs['product']['commit']
for path,key in ((W,'rootTuple'),(E,'evidenceTuple')):
 s=path.lstat()
 assert stat.S_ISDIR(s.st_mode) and s.st_uid==os.getuid()
 assert baseline[key]=={'path':str(path),'device':s.st_dev,'inode':s.st_ino,
                        'uid':s.st_uid,'gid':s.st_gid,'mode':stat.S_IMODE(s.st_mode)}
expected={row['path']:row for row in inputs['sourceRows']}
by_path={row['path']:row['actual'] for row in baseline['rows']}
assert len(inputs['sourceRows'])==len(expected)==len(baseline['rows'])==len(by_path)==20
assert set(expected)==set(by_path)
for path,row in expected.items():
 assert row['mode']=='100644' and not Path(path).is_absolute() and '..' not in Path(path).parts
 assert {key:by_path[path][key] for key in ('git','sha256','bytes')}=={key:row[key] for key in ('git','sha256','bytes')}
 assert by_path[path]['physical']['uid']==os.getuid() and by_path[path]['physical']['nlink']==1
PBX_PATH='AI_HLY.xcodeproj/project.pbxproj'
phase=E/'generation01'
assert phase.resolve(strict=True)==phase and stat.S_ISDIR(phase.lstat().st_mode)
assert phase.lstat().st_uid==os.getuid()
receipt_path=phase/'RECEIPT.json'
assert not receipt_path.exists() and not receipt_path.is_symlink()

def snapshot():
 files=[]
 for path in W.rglob('*'):
  s=path.lstat()
  assert not stat.S_ISLNK(s.st_mode) and s.st_uid==os.getuid(),str(path)
  assert stat.S_ISREG(s.st_mode) or stat.S_ISDIR(s.st_mode),str(path)
  if stat.S_ISREG(s.st_mode):files.append(path.relative_to(W).as_posix())
 assert set(files)==set(expected) and len(files)==20,files
 return {path:read_owned(W/path)[1] for path in sorted(expected)}

before=snapshot()
assert all(stable(before[path])==stable(by_path[path]) for path in expected)
for path,digest in [
 ('Scripts/SDK/update_project.py','b969dca4c5a86d6bb99327458e5d0c0467b225460e45d19806b256114eada28d'),
 ('Scripts/CI/IntegrationValidation/project_graph.py','3eee7fff804cb8cf6b51b5636a4388eae8759f11d314d109d8808378c0b513ef'),
 ('Scripts/ProductSplit/extension_inventory.py','020031dea84ec3e5b5f09e399807b9fc1ea594c5bc0b7053b1fcade17cf4e3b0')]:
 assert before[path]['sha256']==digest,path
sys.path.insert(0,str(W/'Scripts/SDK'))
import update_project
assert Path(update_project.__file__).resolve()==W/'Scripts/SDK/update_project.py'
assert update_project.ROOT==W and update_project.FILE==W/PBX_PATH
assert Path(sys.modules['project_graph'].__file__).resolve()==W/'Scripts/CI/IntegrationValidation/project_graph.py'
assert Path(sys.modules['extension_inventory'].__file__).resolve()==W/'Scripts/ProductSplit/extension_inventory.py'
manifest=W/'Scripts/SDK/miniapps_shortcuts.json'
pbx=W/PBX_PATH
before_manifest,manifest_actual=read_owned(manifest)
before_pbx,pbx_actual=read_owned(pbx)
assert stable(manifest_actual)==stable(before['Scripts/SDK/miniapps_shortcuts.json'])
assert stable(pbx_actual)==stable(before[PBX_PATH])
cfg=json.loads(before_manifest)
assert cfg==inputs['config'] and cfg['revision']=='6f3f6cd0a4ce92a7694e714c9dc8045354a1880d'
assert cfg['modules']==['bridge','pickers','data','devices','spotlight','diagnostics']
before_graph=update_project.parse_project(before_pbx.decode('utf-8'))
new_objects={row['id']:row['value'] for row in inputs['graph']['newObjects']}
modified={row['id']:row for row in inputs['graph']['modifiedExistingObjects']}
assert len(new_objects)==len(modified)==5
assert not set(new_objects)&set(before_graph['objects'])
assert not any(value.get('isa')=='XCRemoteSwiftPackageReference' and
 value.get('repositoryURL','').removesuffix('.git')==cfg['repositoryURL']
 for value in before_graph['objects'].values())
assert before_graph['rootObject']==inputs['graph']['rootObject']
assert sum(value.get('isa')=='PBXNativeTarget' for value in before_graph['objects'].values())==18
result={'schema':'HANLIN_ORIGINAL_SHORTCUTS_FIRST_INSERTION01','status':'FAILED',
 'sourceCommit':inputs['receiving']['commit'],'sourceTree':inputs['receiving']['tree'],
 'sdkCommit':inputs['product']['commit'],'inputGit':INPUTS_GIT,'baselineGit':BASELINE_GIT,
 'originalApplyGit':'d5a88c07a206afe9904a754bc6e7cbd69842d88a',
 'originalGenerator':'Scripts/SDK/update_project.py:wire_miniapps_shortcuts',
 'generatorGit':before['Scripts/SDK/update_project.py']['git'],
 'generatorSHA256':before['Scripts/SDK/update_project.py']['sha256'],
 'startedUTC':datetime.datetime.now(datetime.timezone.utc).isoformat(),
 'before':before,'sourceKind':'ISOLATED_SOURCE_COMPOSITION_ON_RECEIVING_COMMIT',
 'generatorInvocationAttempts':0,'generatorInvocationsWithRealOutput':0,'idempotencyInvocations':0,
 'pbxWriteAttempted':False,'pbxWriteCompleted':False,'manifestChangedFields':[],
 'sourceChmod':False,'compiler':False,'resolver':False,'testInvocation':False,
 'wholeUpdaterCLI':False,'providerWideValidateGraph':False,'automaticRollback':False,
 'nativeAcceptance':'NOT_RUN','executionRoute':'ISOLATED_GCP_ORIGINAL_DATA_FUNCTION'}
try:
 # The original production generator function is the sole PBX producer.
 result['generatorInvocationAttempts']=1
 rendered=update_project.wire_miniapps_shortcuts(before_pbx.decode('utf-8'))
 after_pbx=rendered.encode('utf-8')
 result['generatorInvocationsWithRealOutput']=1
 after_graph=update_project.parse_project(rendered)
 expected_graph=json.loads(json.dumps(before_graph))
 expected_graph['objects'].update(new_objects)
 for key,spec in modified.items():
  previous=before_graph['objects'][key]
  if 'onlyField' in spec:
   field=spec['onlyField']
   assert previous[field]==spec['originalOrderedValues']
   expected_graph['objects'][key][field]=spec['expectedOrderedValues']
  else:
   assert spec['onlyNestedField']=='buildSettings.SWIFT_ACTIVE_COMPILATION_CONDITIONS'
   assert 'SWIFT_ACTIVE_COMPILATION_CONDITIONS' not in previous['buildSettings']
   expected_graph['objects'][key]['buildSettings']['SWIFT_ACTIVE_COMPILATION_CONDITIONS']=spec['expectedValue']
 assert after_graph==expected_graph,'Not the exact five-addition/five-object first insertion'
 added=sorted(set(after_graph['objects'])-set(before_graph['objects']))
 changed=sorted(key for key in before_graph['objects'] if before_graph['objects'][key]!=after_graph['objects'][key])
 assert added==sorted(new_objects) and changed==sorted(modified)
 for key in before_graph['objects']:
  if key not in modified:
   assert update_project.object_span(before_pbx.decode('utf-8'),key).group()==update_project.object_span(rendered,key).group(),key
 inverse_groups=[]
 for key in added+changed:
  span=update_project.object_span(rendered,key)
  old='' if key in new_objects else update_project.object_span(before_pbx.decode('utf-8'),key).group()
  inverse_groups.append({'object':key,'afterOffsetCharacters':span.start(),
                         'afterOffsetUTF8':len(rendered[:span.start()].encode('utf-8')),
                         'before':old,'after':span.group()})
 reverse=rendered
 for group in sorted(inverse_groups,key=lambda item:item['afterOffsetCharacters'],reverse=True):
  offset=group['afterOffsetCharacters'];current=group['after']
  assert reverse[offset:offset+len(current)]==current
  reverse=reverse[:offset]+group['before']+reverse[offset+len(current):]
 assert reverse.encode('utf-8')==before_pbx,'Complete first-insertion inverse failed'
 result['idempotencyInvocations']=1
 assert update_project.wire_miniapps_shortcuts(rendered)==rendered
 before_write=snapshot()
 assert all(stable(before_write[path])==stable(before[path]) for path in expected)
 assert stable(read_owned(E/'FIRST-INSERTION-INPUTS.json')[1])==stable(inputs_actual)
 assert stable(read_owned(E/'BASELINE.json')[1])==stable(baseline_actual)
 result.update(addedGraphObjects=added,changedGraphObjects=changed,
  allOtherGraphObjectsExact=True,allOtherExistingRawObjectSpansExact=True,
  allTopLevelGraphFieldsExact=True,fullPBXFirstInsertionReverseExact=True,
  idempotencyExact=True,inverseGroups=inverse_groups,
  originalPBX={'git':git(before_pbx),'sha256':sha(before_pbx),'bytes':len(before_pbx)},
  producedPBX={'git':git(after_pbx),'sha256':sha(after_pbx),'bytes':len(after_pbx)})
 result['pbxWriteAttempted']=True
 assert pbx.write_bytes(after_pbx)==len(after_pbx)
 result['pbxWriteCompleted']=True
 actual_pbx,actual_pbx_row=read_owned(pbx)
 assert actual_pbx==after_pbx
 after=snapshot()
 assert all(stable(after[path])==stable(before[path]) for path in expected if path!=PBX_PATH)
 for key in ('device','inode','uid','gid','mode','nlink'):
  assert after[PBX_PATH]['physical'][key]==before[PBX_PATH]['physical'][key],key
 assert {key:after[PBX_PATH][key] for key in ('git','sha256','bytes')}==result['producedPBX']
 assert manifest.read_bytes()==before_manifest
 result.update(status='PASS',after=after,allOther19SourceFilesExact=True,
               sixBindingsExact=True,configUnchanged=True,
               singleActualProductWrite=PBX_PATH)
except BaseException as exc:
 result['error']={'type':type(exc).__name__,'message':str(exc),'traceback':traceback.format_exc()}
 try:result['failureSourceSnapshot']=snapshot()
 except BaseException as scan_error:result['failureSnapshotError']={'type':type(scan_error).__name__,'message':str(scan_error)}
finally:
 result['finishedUTC']=datetime.datetime.now(datetime.timezone.utc).isoformat()
 result['originalInputsAfter']=read_owned(E/'FIRST-INSERTION-INPUTS.json')[1]
 result['originalBaselineAfter']=read_owned(E/'BASELINE.json')[1]
 if stable(result['originalInputsAfter'])!=stable(inputs_actual) or stable(result['originalBaselineAfter'])!=stable(baseline_actual):
  result['status']='FAILED';result['controlIdentityError']='Original input or baseline changed'
 raw=(json.dumps(result,ensure_ascii=False,indent=2)+'\n').encode('utf-8')
 # Root's original outer controller owns deadline, resource and process closure.
 # Exclusive evidence creation cannot overwrite a previous result or roll back PBX.
 fd=os.open(receipt_path,os.O_WRONLY|os.O_CREAT|os.O_EXCL|os.O_NOFOLLOW,0o600)
 with os.fdopen(fd,'wb') as stream:stream.write(raw)
 assert read_owned(receipt_path)[0]==raw
 print(json.dumps(result,ensure_ascii=False,sort_keys=True))
raise SystemExit(0 if result['status']=='PASS' else 1)
