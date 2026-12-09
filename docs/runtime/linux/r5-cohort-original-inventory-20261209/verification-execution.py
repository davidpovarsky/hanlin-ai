import pathlib,json,hashlib,subprocess,datetime,time,sys
root=pathlib.Path('/Users/m1/builds/hanlin-linux-admission-ff770f81')
base=pathlib.Path('/Users/m1/builds/hanlin-linux-r5-cohort-inventory-ff770f81')
def digest(b):return hashlib.sha256(b).hexdigest()
raw=(json.dumps(json.loads(sys.argv[1]),indent=2,sort_keys=True)+'\n').encode()
terminal=base/'execution/sentinel-job.json'
assert not terminal.exists(),'terminal already retained; inspect instead of overwriting'
terminal.write_bytes(raw)
expected='82b485c3a96feb708811d2b9c670e8979455ff87'
assert subprocess.check_output(['git','rev-parse','HEAD'],cwd=str(root),text=True,timeout=15).strip()==expected
src=(root/'docs/runtime/linux/r4-cohort-original-inventory-20261208/verify_final_inventory.py').read_bytes()
assert digest(src)=='fb32400fa871acaf1f1615ff754d10e890d20998b1edad953a1557676c676b5c'
verifier=base/'verify_final_inventory.py';assert not verifier.exists();verifier.write_bytes(src)
report=base/'execution/inventory-report.json';report_bytes=report.read_bytes()
assert digest(report_bytes)=='3288620aca061a7ab613576aed232abf5a430bddcfa6bea7430b8a2b40d42925'
argv=['/usr/bin/nice','-n','19','/Applications/Xcode.app/Contents/Developer/usr/bin/python3',str(verifier),'--root',str(root),'--expected-head',expected,'--report',str(report),'--report-sha256',digest(report_bytes),'--output',str(base/'verification.json')]
intent={'schema':1,'startedUTC':datetime.datetime.now(datetime.timezone.utc).isoformat(),'head':expected,'argv':argv,'timeoutSeconds':120,'originalVerifierSHA256':digest(src),'originalInventoryInvocationsByThisVerification':0,'nativeOrTestExecutions':0,'terminal':{'bytes':len(raw),'sha256':digest(raw)}}
(base/'verification-intent.json').write_text(json.dumps(intent,indent=2,sort_keys=True)+'\n')
(base/'verification-execution.py').write_text(sys.argv[2])
rec=dict(intent);start=time.monotonic()
try:
 with (base/'verification-stdout.log').open('xb') as out,(base/'verification-stderr.log').open('xb') as err:
  p=subprocess.run(argv,cwd=str(root),stdout=out,stderr=err,timeout=120)
 rec['exit']=p.returncode;rec['status']='ORIGINAL_PARITY_VERIFIER_PASS' if p.returncode==0 else 'ORIGINAL_PARITY_VERIFIER_FAILED'
finally:
 rec['durationSeconds']=time.monotonic()-start;rec['finishedUTC']=datetime.datetime.now(datetime.timezone.utc).isoformat()
 rec['outputs']={}
 for name in ['verification.json','verification-stdout.log','verification-stderr.log','verification-execution.py']:
  q=base/name
  if q.exists():
   b=q.read_bytes();rec['outputs'][name]={'bytes':len(b),'sha256':digest(b)}
 out=(json.dumps(rec,indent=2,sort_keys=True)+'\n').encode();(base/'verification-execution.json').write_bytes(out)
 print(json.dumps({'receipt':rec,'receiptSHA256':digest(out),'stdout':(base/'verification-stdout.log').read_text()[-2500:],'stderr':(base/'verification-stderr.log').read_text()[-2500:]}))
