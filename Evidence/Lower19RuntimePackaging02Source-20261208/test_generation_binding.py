import ast
import contextlib
import copy
import hashlib
import io
import json
import pathlib
import re
import shutil
import tempfile
import types
import unittest
import uuid

base=pathlib.Path('/mnt/development/projects/evidence/hanlin-openui-share-3be487f3/native-plan/rich-state19-7e906-reuse')
proposal=base/'runtime-packaging02-source-proposal-v2'
assert not (proposal/'SOURCE-GUARD-CHECKS.json').exists() and not (proposal/'SOURCE-GUARD-CHECKS.log').exists()
old_path=base/'runtime-packaging02-source-proposal/controller/run_phase.py'
new_path=proposal/'controller/run_phase.py'
old=old_path.read_text();new=new_path.read_text()
sha=lambda p:hashlib.sha256(p.read_bytes()).hexdigest()
assert sha(old_path)=='990c4538d55f2e088043e5e167153656a6f19c3e645626ebd9122736a3de327a'
assert sha(new_path)=='7d4179c83d4056b739ee2401d8431e23594e3266a6de627a816c887e8bb5d8b0'
old_ast=ast.parse(old);new_ast=ast.parse(new)
dump=lambda n:ast.dump(n,include_attributes=False)
old_functions={n.name:n for n in old_ast.body if isinstance(n,ast.FunctionDef)}
new_functions={n.name:n for n in new_ast.body if isinstance(n,ast.FunctionDef)}
assert all(dump(node)==dump(new_functions[name]) for name,node in old_functions.items())
assert set(new_functions)-set(old_functions)=={'read_generated_project','verify_build_inputs'}
def assignments(tree,name):
 return [dump(n.value) for n in ast.walk(tree) if isinstance(n,ast.Assign) and any(isinstance(t,ast.Name) and t.id==name for t in n.targets)]
for name in ('argv','common','budget','own_cap','margin','spec','env'):
 assert assignments(old_ast,name)==assignments(new_ast,name),name
old_loops=[dump(n) for n in ast.walk(old_ast) if isinstance(n,ast.While)]
new_loops=[dump(n) for n in ast.walk(new_ast) if isinstance(n,ast.While)]
assert old_loops==new_loops
old_existence=[n for n in ast.walk(old_ast) if isinstance(n,ast.Assert) and 'PREPARED_INPUTS.json' in ast.unparse(n) and 'HanlinRichStateLab.xcodeproj' in ast.unparse(n)]
assert len(old_existence)==1
old_existence_code=compile(ast.fix_missing_locations(ast.Module(body=old_existence,type_ignores=[])),'<original990c-project-existence>','exec')
functions_code=compile(ast.fix_missing_locations(ast.Module(body=[new_functions[n] for n in ('sha','read_generated_project','verify_build_inputs')],type_ignores=[])),'<actual7d4179-source-functions>','exec')
phase_flag=[n for n in new_ast.body if isinstance(n,ast.If) and 'nativeGenerationAuthorized' in ast.unparse(n)]
assert len(phase_flag)==1
flag_code=compile(ast.fix_missing_locations(ast.Module(body=phase_flag,type_ignores=[])),'<actual-phase-authorization>','exec')
original_project=base/'actual-build-observer06/Native/fixture-lookup02/host/HanlinRichStateLab.xcodeproj'
source_cfg=json.loads((proposal/'controller/RUN_CONFIG.json').read_text())
assert source_cfg['nativeBuildAuthorized'] is False and source_cfg['nativeGenerationAuthorized'] is False
assert source_cfg['acceptedGeneration']['resultSHA256'] is None

class GenerationBindingSourceChecks(unittest.TestCase):
 def setUp(self):
  self.temp=tempfile.TemporaryDirectory(prefix='lower19-generation-source-check-')
  self.root=pathlib.Path(self.temp.name)
  self.fixture=self.root/'fixture-runtime-packaging02'
  self.project=self.fixture/'host/HanlinRichStateLab.xcodeproj'
  shutil.copytree(original_project,self.project)
  (self.root/'PREPARED_INPUTS.json').write_text('{}\n')
  self.receipt=self.root/'execution-runtime-packaging02-generate/RESULT.json'
  self.receipt.parent.mkdir()
  self.cfg=copy.deepcopy(source_cfg)
  self.args=types.SimpleNamespace(phase='build',generation_result_sha256=None)
  self.ns={'Path':pathlib.Path,'hashlib':hashlib,'json':json,'re':re,'uuid':uuid,'root':self.root,'fixture':self.fixture,'generation_project':self.project,'generation_result_path':self.receipt,'cfg':self.cfg,'args':self.args}
  exec(functions_code,self.ns)
  run='00000000-0000-4000-8000-000000000002'
  self.record={
   'unitFixtureOnly':True,'owner':self.cfg['owner'],'sourceCommit':self.cfg['sourceCommit'],
   'phase':'generate','runtimePackagingNamespace':'runtime-packaging02','fixturePath':str(self.fixture),
   'status':'PHASE_COMPLETED_REQUIRES_SCOPE_REVIEW','sourceManifestSHA256':self.cfg['sourceManifestSHA256'],
   'fixtureManifestSHA256':self.cfg['fixtureManifestSHA256'],'runtimePackagingBindingSHA256':self.cfg['runtimePackagingBindingSHA256'],
   'originalPreparedInputsSHA256':self.cfg['originalPreparedInputsSHA256'],'originalConsumerBindingSHA256':self.cfg['originalConsumerBindingSHA256'],
   'originalSourceUnchanged':True,'cachedInputsUnchanged':True,'unsignedBuild06ProductsUnchanged':True,
   'projectOnlyGeneration':True,'generationPostflightPassed':True,'postflightResourcePassed':True,
   'guardianExit':0,'ownGroupObserved':'ABSENT_ESRCH','guardianGroupObserved':'ABSENT_ESRCH','privateSpecRemoved':True,
   'errors':[],'nativeTestsExecuted':0,'runUUID':run,
   'generatedProjectFiles':self.ns['read_generated_project'](),
   'guardianResult':{'owner':self.cfg['owner'],'sourceCommit':self.cfg['sourceCommit'],'phase':'generate','runUUID':run,'childReturnCode':0,'status':'CHILD_FINISHED_GROUP_ABSENT','finalGroupState':'ABSENT_ESRCH','terminationReason':None,'signals':[],'error':None},
  }
  self.pin_record()
 def tearDown(self):self.temp.cleanup()
 def pin_record(self):
  self.receipt.write_text(json.dumps(self.record,indent=2)+'\n')
  self.args.generation_result_sha256=sha(self.receipt)
  self.cfg['acceptedGeneration'].update(resultSHA256=sha(self.receipt),runUUID=self.record['runUUID'],generatedProjectFiles=copy.deepcopy(self.record['generatedProjectFiles']))
 def verify(self):return self.ns['verify_build_inputs']()
 def test_exact_original_three_file_inventory_is_accepted(self):
  self.assertTrue(self.verify())
 def test_changed_generated_pbx_rejected_after_old_existence_guard_accepts(self):
  pbx=self.project/'project.pbxproj'
  pbx.write_bytes(pbx.read_bytes()+b'\n// source-check mutation\n')
  exec(old_existence_code,self.ns)
  with self.assertRaisesRegex(AssertionError,'Generated project changed'):self.verify()
 def test_extra_and_symlinked_files_fail_closed(self):
  extra=self.project/'unexpected.xcconfig';extra.write_text('unexpected')
  with self.assertRaisesRegex(AssertionError,'Unexpected generated project file set'):self.verify()
  extra.unlink()
  pbx=self.project/'project.pbxproj';same=self.root/'identical-pbx';same.write_bytes(pbx.read_bytes());pbx.unlink();pbx.symlink_to(same)
  with self.assertRaisesRegex(AssertionError,'must not contain links'):self.verify()
 def test_replaced_receipt_rejected_by_pinned_actual_bytes(self):
  self.receipt.write_text(self.receipt.read_text()+'\n')
  with self.assertRaisesRegex(AssertionError,'Generation receipt changed'):self.verify()
 def test_failed_or_mismatched_guardian_receipt_rejected_even_if_hash_rebound(self):
  original=copy.deepcopy(self.record)
  mutations=[('failed-status',lambda r:r.update(status='PHASE_FAILED_OR_BLOCKED')),('mismatched-run',lambda r:r['guardianResult'].update(runUUID=str(uuid.uuid4()))),('unclosed-group',lambda r:r.update(ownGroupObserved='PRESENT')),('cleanup-signal',lambda r:r['guardianResult'].update(signals=[{'signal':'TERM'}]))]
  for name,mutate in mutations:
   with self.subTest(name=name):
    self.record=copy.deepcopy(original);mutate(self.record);self.pin_record()
    with self.assertRaises(AssertionError):self.verify()
 def test_source_only_phase_flags_do_not_authorize_generation_or_build(self):
  for phase in ('generate','build'):
   with self.subTest(phase=phase):
    args=types.SimpleNamespace(phase=phase,generation_result_sha256=None)
    with self.assertRaisesRegex(AssertionError,'separately admitted'):exec(flag_code,{'args':args,'cfg':source_cfg})

stream=io.StringIO()
suite=unittest.defaultTestLoader.loadTestsFromTestCase(GenerationBindingSourceChecks)
result=unittest.TextTestRunner(stream=stream,verbosity=2).run(suite)
raw=stream.getvalue()
(proposal/'SOURCE-GUARD-CHECKS.log').write_text(raw)
report={
 'status':'SOURCE_GUARD_CHECKS_PASS' if result.wasSuccessful() else 'SOURCE_GUARD_CHECKS_FAIL',
 'scope':'Actual new guard functions evaluated with the three retained original generated project files in temporary GCP directories and explicitly synthetic receipt fixtures. No controller/native phase was run.',
 'methods':result.testsRun,'failures':len(result.failures),'errors':len(result.errors),
 'baseline':{'runnerSHA256':sha(old_path),'originalExistencePredicateAcceptedChangedPBX':True},
 'candidate':{'runnerSHA256':sha(new_path),'configSHA256':sha(proposal/'controller/RUN_CONFIG.json')},
 'sourceChecks':{'allOriginalFunctionsASTUnchanged':True,'allOriginalWhileLoopsASTUnchanged':True,'argvCommonBudgetOwnCapMarginSpecEnvironmentASTUnchanged':True},
 'oldObserverOrClassifierTestsRerun':0,'nativeTestsExecuted':0,'originalLower19RuntimeCasesExecuted':0,
 'logSHA256':sha(proposal/'SOURCE-GUARD-CHECKS.log'),
}
(proposal/'SOURCE-GUARD-CHECKS.json').write_text(json.dumps(report,indent=2)+'\n')
(proposal/'SOURCE-CHECK-DISPATCH-HISTORY.json').write_text(json.dumps({'firstAttempt':'MCP -32603, no returned process or test result; read-only reconciliation found both output files absent. No test outcome inferred.','currentAttempt':'One source-only execution after absent-output reconciliation; not a native controller phase.'},indent=2)+'\n')
print(json.dumps(report,indent=2))
print(raw)
assert result.wasSuccessful()
