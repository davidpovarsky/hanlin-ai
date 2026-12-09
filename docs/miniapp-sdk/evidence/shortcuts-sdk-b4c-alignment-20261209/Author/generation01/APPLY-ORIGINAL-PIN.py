from pathlib import Path
import datetime, hashlib, json, os, stat, sys
W=Path('/mnt/development/projects/worktrees/hanlin-shortcuts-sdk-b4c-alignment-3be487f3')
E=Path('/mnt/development/projects/evidence/hanlin-fullhost-response-native-3be487f3/hanlin-shortcuts-sdk-b4c-alignment-source01')
sha=lambda b:hashlib.sha256(b).hexdigest()
baseline=json.loads((E/'BASELINE.json').read_bytes())
by_path={row['path']:row for row in baseline['rows']}
for row in baseline['rows']:
 p=W/row['path'];s=p.lstat()
 assert not p.is_symlink() and stat.S_ISREG(s.st_mode) and s.st_nlink==row['physicalNlink']
 assert sha(p.read_bytes())==row['sha256'] and stat.S_IMODE(s.st_mode)==row['physicalMode'],row['path']
for path,digest in [
 ('Scripts/SDK/update_project.py','7bdf045f2f998d7e2b4912d777c3680a556fb9bf01ad84c491e9a0d05690236b'),
 ('Scripts/CI/IntegrationValidation/project_graph.py','93482ac56e1d6ace5e9773ee998d3522c996b3b8578318a1e306e9d027780586'),
 ('Scripts/ProductSplit/extension_inventory.py','020031dea84ec3e5b5f09e399807b9fc1ea594c5bc0b7053b1fcade17cf4e3b0')]:
 assert sha((W/path).read_bytes())==digest
sys.path.insert(0,str(W/'Scripts/SDK'))
import update_project
assert update_project.ROOT==W and update_project.FILE==W/'AI_HLY.xcodeproj/project.pbxproj'
manifest=W/'Scripts/SDK/miniapps_shortcuts.json'
pbx=W/'AI_HLY.xcodeproj/project.pbxproj'
before_manifest=manifest.read_bytes();before_pbx=pbx.read_bytes()
old='5361c3a2bf1dab155d70bd04e1ca30a3d58d98ed'
new='b4c9891f9f941096a31b653615ef2a66c69a4a8d'
assert before_manifest.count(old.encode())==1 and before_manifest.count(new.encode())==0
cfg=json.loads(before_manifest);assert cfg['revision']==old
after_manifest=before_manifest.replace(old.encode(),new.encode(),1)
proposed=json.loads(after_manifest);assert {k for k in cfg if cfg[k]!=proposed[k]}=={'revision'}
assert proposed['modules']==['bridge','pickers','data','devices','spotlight','diagnostics']
before_graph=update_project.parse_project(before_pbx.decode())
manifest.write_bytes(after_manifest)
# The original production generator function is the sole PBX producer.
rendered=update_project.wire_miniapps_shortcuts(before_pbx.decode())
after_pbx=rendered.encode()
after_graph=update_project.parse_project(rendered)
assert set(after_graph)==set(before_graph)
assert all(after_graph[k]==before_graph[k] for k in before_graph if k!='objects')
assert set(after_graph['objects'])==set(before_graph['objects'])
changed=[k for k in before_graph['objects'] if before_graph['objects'][k]!=after_graph['objects'][k]]
assert changed==['AC1E55973218BB779E3F09F3'],changed
key=changed[0];oldobj=before_graph['objects'][key];newobj=after_graph['objects'][key]
assert newobj['isa']=='XCRemoteSwiftPackageReference'
assert newobj['repositoryURL']=='https://github.com/davidpovarsky/iTorahShortcutsKit'
assert oldobj['requirement']=={'kind':'revision','revision':old}
assert newobj['requirement']=={'kind':'revision','revision':new}
assert {k for k in oldobj if oldobj[k]!=newobj[k]}=={'requirement'}
assert after_pbx.count(new.encode())==1
assert after_pbx.replace(new.encode(),old.encode(),1)==before_pbx
pbx.write_bytes(after_pbx)
changed_paths={'Scripts/SDK/miniapps_shortcuts.json','AI_HLY.xcodeproj/project.pbxproj'}
for row in baseline['rows']:
 p=W/row['path'];s=p.lstat()
 assert not p.is_symlink() and stat.S_ISREG(s.st_mode) and s.st_nlink==row['physicalNlink']
 assert stat.S_IMODE(s.st_mode)==row['physicalMode']
 if row['path'] not in changed_paths:assert sha(p.read_bytes())==row['sha256'],row['path']
receipt={
 'schema':'HANLIN_ORIGINAL_SHORTCUTS_PIN_GENERATION01','status':'PASS',
 'utc':datetime.datetime.now(datetime.timezone.utc).isoformat(),
 'originalGenerator':'Scripts/SDK/update_project.py:wire_miniapps_shortcuts',
 'generatorSHA256':'7bdf045f2f998d7e2b4912d777c3680a556fb9bf01ad84c491e9a0d05690236b',
 'generatorInvocationsWithRealOutput':1,
 'changedGraphObjects':changed,'originalObject':oldobj,'currentObject':newobj,
 'allOtherGraphObjectsExact':True,'fullPBXSingleRevisionReverseExact':True,
 'manifestChangedFields':['revision'],'sameSixModuleSelection':True,
 'files':[
  {'path':'Scripts/SDK/miniapps_shortcuts.json','beforeSHA256':sha(before_manifest),'afterSHA256':sha(after_manifest),'bytes':len(after_manifest)},
  {'path':'AI_HLY.xcodeproj/project.pbxproj','beforeSHA256':sha(before_pbx),'afterSHA256':sha(after_pbx),'bytes':len(after_pbx)}
 ],
 'other23MaterializedInputsExact':True,'sixBindingsExact':True,'allTenMaterializedLocksExact':True,
 'sourceChmod':False,'compiler':False,'resolver':False,'testInvocation':False,
 'A2UIorS3FilesWritten':False,'nativeAcceptance':'NOT_RUN','MacCalls':0
}
p=E/'generation01/RECEIPT.json'
with p.open('xb') as f:f.write((json.dumps(receipt,indent=2)+'\n').encode())
p.chmod(420)
print(json.dumps(receipt,sort_keys=True))
