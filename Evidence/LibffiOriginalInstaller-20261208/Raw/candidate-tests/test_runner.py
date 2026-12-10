import json, unittest, pathlib
class EvidenceResult(unittest.TextTestResult):
 def __init__(self,*a,**k): super().__init__(*a,**k); self.methods=[];self.subtests=[]
 def addSuccess(self,test): super().addSuccess(test);self.methods.append({'id':test.id(),'status':'PASS'})
 def addError(self,test,err): super().addError(test,err);self.methods.append({'id':test.id(),'status':'ERROR'})
 def addFailure(self,test,err): super().addFailure(test,err);self.methods.append({'id':test.id(),'status':'FAIL'})
 def addSubTest(self,test,subtest,err): super().addSubTest(test,subtest,err);self.subtests.append({'method':test.id(),'case':str(subtest),'status':'PASS' if err is None else 'FAIL'})
suite=unittest.defaultTestLoader.loadTestsFromNames(['test_native_artifacts.NativeLibffiInstallTests','test_native_artifacts.NativeArtifactsTests.test_selected_install_does_not_download_unrelated_runtime_or_host_support'])
result=unittest.TextTestRunner(verbosity=2,resultclass=EvidenceResult).run(suite)
pathlib.Path(__import__('sys').argv[1]).write_text(json.dumps({'methodsRun':result.testsRun,'errors':len(result.errors),'failures':len(result.failures),'skips':len(result.skipped),'methodEvents':result.methods,'subtestEvents':result.subtests},indent=2)+'\n')
raise SystemExit(0 if result.wasSuccessful() else 1)
