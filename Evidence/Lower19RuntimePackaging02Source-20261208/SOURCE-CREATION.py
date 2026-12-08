import ast
import datetime
import difflib
import hashlib
import json
import pathlib
import shutil

base = pathlib.Path('/mnt/development/projects/evidence/hanlin-openui-share-3be487f3/native-plan/rich-state19-7e906-reuse')
prior = base / 'runtime-packaging02-source-proposal'
out = base / 'runtime-packaging02-source-proposal-v2'
share = pathlib.Path('/mnt/development/projects/evidence/hanlin-shortcuts-request-file-3be487f3/native11-build01-control-source01/controller-build01/run_phase.py')
sha = lambda data: hashlib.sha256(data).hexdigest()
old = (prior / 'controller/run_phase.py').read_text()
assert sha(old.encode()) == '990c4538d55f2e088043e5e167153656a6f19c3e645626ebd9122736a3de327a'
assert sha(share.read_bytes()) == '055a4fed8b2993f2c642803a6cc778e31f52aefa85bf141160b29060f87339ac'
assert not out.exists(), 'Keep every prior proposal immutable'

changes = []
def replace_once(text, before, after):
    assert text.count(before) == 1, before[:180]
    changes.append((before, after))
    return text.replace(before, after, 1)

new = replace_once(old, 'args=ap.parse_args()\n', 'ap.add_argument("--generation-result-sha256")\nargs=ap.parse_args()\n')
new = replace_once(new,
    'assert args.peer_reserve_bytes>=cfg["minimumPeerReserveBytes"]\n',
    '''assert args.peer_reserve_bytes>=cfg["minimumPeerReserveBytes"]
if args.phase=="generate":
 assert cfg["nativeGenerationAuthorized"] is True,"Generation remains separately admitted"
 assert args.generation_result_sha256 is None,"Generation cannot consume its own future receipt"
else:
 assert cfg["nativeBuildAuthorized"] is True,"Build remains separately admitted after actual generation review"
''')

project_guard = '''# Reuse the original Share generation-to-build receipt and file fences.
generation_project=fixture/"host/HanlinRichStateLab.xcodeproj"
generation_result_path=root/"execution-runtime-packaging02-generate/RESULT.json"
def read_generated_project():
 assert generation_project.is_dir() and not generation_project.is_symlink()
 expected={"project.pbxproj","project.xcworkspace/contents.xcworkspacedata","xcshareddata/xcschemes/HanlinRichStateLab.xcscheme"}
 paths=list(generation_project.rglob("*"))
 assert all(not path.is_symlink() for path in paths),"Generated project must not contain links"
 files=[path for path in paths if path.is_file()]
 assert {path.relative_to(generation_project).as_posix() for path in files}==expected,"Unexpected generated project file set"
 return [{"path":path.relative_to(fixture).as_posix(),"bytes":path.stat().st_size,"mode":path.stat().st_mode&0o777,"sha256":sha(path)} for path in sorted(files)]
def verify_build_inputs():
 if args.phase!="build":return True
 policy=cfg["acceptedGeneration"]
 assert policy["requiredResult"]=="execution-runtime-packaging02-generate/RESULT.json"
 assert re.fullmatch(r"[0-9a-f]{64}",args.generation_result_sha256 or ""),"An exact accepted generation receipt hash is required"
 assert args.generation_result_sha256==policy["resultSHA256"]
 assert generation_result_path.is_file() and not generation_result_path.is_symlink()
 assert sha(generation_result_path)==args.generation_result_sha256,"Generation receipt changed"
 generation=json.loads(generation_result_path.read_text())
 assert generation["owner"]==cfg["owner"] and generation["sourceCommit"]==cfg["sourceCommit"]
 assert generation["phase"]=="generate" and generation["runtimePackagingNamespace"]=="runtime-packaging02"
 assert generation["fixturePath"]==str(fixture)
 assert generation["status"]=="PHASE_COMPLETED_REQUIRES_SCOPE_REVIEW"
 assert generation["sourceManifestSHA256"]==cfg["sourceManifestSHA256"]
 assert generation["fixtureManifestSHA256"]==cfg["fixtureManifestSHA256"]
 assert generation["runtimePackagingBindingSHA256"]==cfg["runtimePackagingBindingSHA256"]
 assert generation["originalPreparedInputsSHA256"]==cfg["originalPreparedInputsSHA256"]
 assert generation["originalConsumerBindingSHA256"]==cfg["originalConsumerBindingSHA256"]
 assert generation["originalSourceUnchanged"] is True and generation["cachedInputsUnchanged"] is True
 assert generation["unsignedBuild06ProductsUnchanged"] is True
 assert generation["projectOnlyGeneration"] is True and generation["generationPostflightPassed"] is True
 assert generation["postflightResourcePassed"] is True
 assert generation["guardianExit"]==0 and generation["ownGroupObserved"]=="ABSENT_ESRCH"
 assert generation["guardianGroupObserved"]=="ABSENT_ESRCH" and generation["privateSpecRemoved"] is True
 assert not generation["errors"] and generation["nativeTestsExecuted"]==0
 assert str(uuid.UUID(generation["runUUID"]))==generation["runUUID"]==policy["runUUID"]
 guard=generation["guardianResult"]
 for key in ("owner","sourceCommit","phase","runUUID"):assert guard[key]==generation[key],key
 assert guard["childReturnCode"]==0 and guard["status"]=="CHILD_FINISHED_GROUP_ABSENT"
 assert guard["finalGroupState"]=="ABSENT_ESRCH" and guard.get("terminationReason") is None
 assert not guard.get("signals") and not guard.get("error")
 assert generation["generatedProjectFiles"]==policy["generatedProjectFiles"]
 assert read_generated_project()==generation["generatedProjectFiles"],"Generated project changed after accepted generation"
 return True
if args.phase=="generate":
 assert not generation_project.exists() and not generation_project.is_symlink(),"A new generation requires an absent project"
assert verify_build_inputs()
'''
new = replace_once(new, 'assert verify_original_products(),"Unsigned build06 originals changed"\n',
    'assert verify_original_products(),"Unsigned build06 originals changed"\n' + project_guard)
new = replace_once(new,
    ' assert (root/"PREPARED_INPUTS.json").exists() and (fixture/"host/HanlinRichStateLab.xcodeproj").exists()\n',
    ' assert (root/"PREPARED_INPUTS.json").exists() and verify_build_inputs()\n')

postflight = ''' generation_postflight_ok=args.phase!="generate"
 generation_output_rows=None
 if args.phase=="generate":
  try:
   generation_output_rows=read_generated_project()
   generation_postflight_ok=True
  except BaseException as exc:errors.append("Project generation postflight: "+type(exc).__name__+": "+str(exc))
 build_postflight_ok=args.phase!="build"
 if args.phase=="build":
  try:build_postflight_ok=verify_build_inputs()
  except BaseException as exc:errors.append("Generated build input postflight: "+type(exc).__name__+": "+str(exc))
 postflight_resource_ok=False
 try:
  post=probe();resources.append(post)
  (phase/"POSTFLIGHT-RESOURCE.json").write_text(json.dumps(post,indent=2)+"\\n")
  assert post["ownAllocatedBytes"]<=own_cap,"POSTFLIGHT_OWN_ALLOCATION_CAP"
  assert post["freeBytes"]>=margin+args.peer_reserve_bytes,"POSTFLIGHT_OS_AND_PEER_MARGIN"
  assert post["pressure"]==1,"POSTFLIGHT_MEMORY_PRESSURE"
  assert post["availablePagesEstimateBytes"]>=cfg["minimumAvailablePagesEstimateBytes"],"POSTFLIGHT_AVAILABLE_RAM"
  assert post["observedOwnCompilerAndGroupRSSBytes"]<=cfg["maximumObservedOwnGroupRSSBytes"],"POSTFLIGHT_OWN_RSS_CAP"
  assert (post["swapouts"]-fresh["swapouts"])*post["pageSize"]<=64*1024**2,"POSTFLIGHT_SWAPOUT_GROWTH"
  postflight_resource_ok=True
 except BaseException as exc:errors.append("Packaging postflight resource: "+type(exc).__name__+": "+str(exc))
'''
new = replace_once(new,
    ' except BaseException as exc:errors.append("Protected unsigned product verification: "+str(exc))\n',
    ' except BaseException as exc:errors.append("Protected unsigned product verification: "+str(exc))\n' + postflight)
fields = '''"runtimePackagingNamespace":"runtime-packaging02","fixturePath":str(fixture),"sourceManifestSHA256":sha(fixture/"SOURCE_MANIFEST.json"),"runtimePackagingBindingSHA256":cfg["runtimePackagingBindingSHA256"],"originalPreparedInputsSHA256":sha(root/"PREPARED_INPUTS.json"),"originalConsumerBindingSHA256":sha(root/"PREPARED_CONSUMER_BINDING.json"),"projectOnlyGeneration":args.phase=="generate","generationPostflightPassed":generation_postflight_ok,"generatedProjectFiles":generation_output_rows,"buildGenerationResultSHA256":args.generation_result_sha256 if args.phase=="build" else None,"buildGenerationRunUUID":cfg["acceptedGeneration"]["runUUID"] if args.phase=="build" else None,"buildProjectFiles":cfg["acceptedGeneration"]["generatedProjectFiles"] if args.phase=="build" else None,"buildPostflightPassed":build_postflight_ok,"postflightResourcePassed":postflight_resource_ok,'''
new = replace_once(new, ' final={"unsignedBuild06ProductsUnchanged":protected_ok,',
    ' final={' + fields + '"unsignedBuild06ProductsUnchanged":protected_ok,')
new = replace_once(new, ' and source_ok and cached_ok and protected_ok and not errors else ',
    ' and source_ok and cached_ok and protected_ok and generation_postflight_ok and build_postflight_ok and postflight_resource_ok and not errors else ')

ast.parse(new)
compile(new, '<source-only-runner>', 'exec')
restored = new
for before, after in reversed(changes):
    assert restored.count(after) == 1
    restored = restored.replace(after, before, 1)
assert restored == old

cfg = json.loads((prior / 'controller/RUN_CONFIG.json').read_text())
cfg['nativeGenerationAuthorized'] = False
cfg['acceptedGeneration'] = {
    'requiredResult': 'execution-runtime-packaging02-generate/RESULT.json',
    'resultSHA256': None,
    'runUUID': None,
    'generatedProjectFiles': [],
}
cfg['purpose'] = 'SOURCE_ONLY_NOT_ADMITTED: separate explicit XcodeGen admission; build additionally requires an accepted actual generation receipt and exact three-file pre/post inventory. No tests or device actions.'
for row in cfg['controllerFiles']:
    if row['path'] == 'run_phase.py':
        row.update(bytes=len(new.encode()), sha256=sha(new.encode()))
assert cfg['nativeBuildAuthorized'] is False
cfg_bytes = (json.dumps(cfg, indent=2) + '\n').encode()

fixture_manifest = json.loads((prior / 'fixture/FIXTURE_COMPLETE_MANIFEST.json').read_text())
assert len(fixture_manifest['files']) == 175
for row in fixture_manifest['files']:
    p = prior / 'fixture' / row['path']
    assert p.is_file() and not p.is_symlink() and p.stat().st_size == row['bytes'] and sha(p.read_bytes()) == row['sha256']
original_rows = json.loads((prior / 'fixture/SOURCE_MANIFEST.json').read_text())['sourceFiles']
assert len(original_rows) == 159

shutil.copytree(prior, out)
(out / 'controller/run_phase.py').write_text(new)
(out / 'controller/RUN_CONFIG.json').write_bytes(cfg_bytes)
for artifact in ('PLAN.json', 'SUCCESSOR.patch'):
    (out / artifact).rename(out / ('PREDECESSOR-' + artifact))
patch = ''.join(difflib.unified_diff(old.splitlines(True), new.splitlines(True), fromfile='990c/run_phase.py', tofile='generation-binding-v2/run_phase.py'))
patch += ''.join(difflib.unified_diff((prior / 'controller/RUN_CONFIG.json').read_text().splitlines(True), cfg_bytes.decode().splitlines(True), fromfile='af026/RUN_CONFIG.json', tofile='generation-binding-v2/RUN_CONFIG.json'))
(out / 'GENERATION-BINDING.patch').write_text(patch)
(out / 'REVERSE-OPERATIONS.json').write_text(json.dumps([{'before':b,'after':a} for b,a in changes], indent=2) + '\n')

unchanged = []
for p in sorted(prior.rglob('*')):
    if p.is_file() and p.relative_to(prior).as_posix() not in ('controller/run_phase.py','controller/RUN_CONFIG.json','PLAN.json','SUCCESSOR.patch'):
        q = out / p.relative_to(prior)
        assert q.read_bytes() == p.read_bytes()
        unchanged.append(p.relative_to(prior).as_posix())
control_delta = [p.name for p in (prior / 'controller').iterdir() if p.is_file() and p.read_bytes() != (out / 'controller' / p.name).read_bytes()]
assert sorted(control_delta) == ['RUN_CONFIG.json','run_phase.py']

plan = json.loads((out / 'PREDECESSOR-PLAN.json').read_text())
plan.update(
    utc=datetime.datetime.now(datetime.timezone.utc).isoformat(),
    status='SOURCE_ONLY_GENERATION_BINDING_REVIEW_REQUIRED_NO_NATIVE_ADMISSION',
    predecessor={'path':str(prior),'runnerSHA256':sha(old.encode()),'configSHA256':sha((prior/'controller/RUN_CONFIG.json').read_bytes()),'peerReviewSHA256':'20c09ac3281eb258434240bb5f1c528c6da763d67ee5003e01ae9c95744f0fcb'},
    successor={'runnerSHA256':sha(new.encode()),'configSHA256':sha(cfg_bytes),'generationBindingPatchSHA256':sha(patch.encode())},
    reusedOriginalMechanism={'path':str(share),'sha256':sha(share.read_bytes()),'scope':'Original generation receipt owner/source/run/closure and exact generated project pre/post file fences; adapted to the actual Lower result schema. No copying of Share phase-growth budgets or test assertions.'},
    generationAuthorized=False,
    nativeBuildAuthorized=False,
    testOrDeviceAuthorized=False,
    originalHelperUnchanged='be290f62f1ce5e3ea09fa1d01aadf976bfead1680a0e272b86827eec8e6ee2cb',
    originalSourceFiles=159,
    fixturePayloadsUnchanged=175,
    controlChangedFiles=sorted(control_delta),
    newAcceptance=['Explicit nativeGenerationAuthorized flag is checked before any phase directory or OS probe.','Generation starts only with absent exact project, and seals exactly the same three original project file names with bytes/mode/SHA, rejecting links.','Generation RESULT includes source/fixture/namespace/prepared binding, immutable run UUID, actual guardian/native closure, and postflight resource outcome.','Build flag stays false and acceptedGeneration hash/run/files stay empty until parent reviews an actual successful generation result.','Build requires matching pinned receipt and run identity, strict success/closure/no errors or signals, and exact project files before command creation and after completion.','Both phases retain a bounded final original resource sample and unchanged predicates.'],
    unchangedControls=['Original generator30s/build180s','Original commands including jobs2/arm64/signing flags','Original independent guardian, owned worker observer, resource probe and preparer','Original paired and monitoring resource predicates and absolute2GiB budget','Original private spec retention/PGID/worker closure','Unsigned40, reused57, lookup80, all175 fixture entries and all159 original sources'],
    executionPlan={'generate':'run_phase.py --phase generate --peer-reserve-bytes <fresh admitted exact forecast>','build':'run_phase.py --phase build --peer-reserve-bytes <fresh admitted exact forecast> --generation-result-sha256 <actual reviewed generation RESULT SHA256>','activation':'Separate reviewed immutable config activation per phase; no result hash, run UUID, generated file hash or runtime claim is fabricated in this source-only proposal.'},
    sourceReverseChecks={'runnerBytesEqualAfterListedReverse':True,'onlyTwoControllerFilesChanged':True,'allFiveHelpersUnchanged':True,'all175FixturePayloadsUnchanged':True},
    runtimeTestsExecuted=0,
    nativeActions=0,
)
(out / 'PLAN.json').write_text(json.dumps(plan,indent=2) + '\n')
print(json.dumps({'path':str(out),'files':[{ 'path':r,'bytes':(out/r).stat().st_size,'sha256':sha((out/r).read_bytes())} for r in ['controller/run_phase.py','controller/RUN_CONFIG.json','GENERATION-BINDING.patch','REVERSE-OPERATIONS.json','PLAN.json']],'unchangedFixturePayloads':175,'originalSourceRows':159,'nativeActions':0},indent=2))
