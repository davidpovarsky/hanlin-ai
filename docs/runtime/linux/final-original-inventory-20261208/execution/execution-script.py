import pathlib,json,hashlib,subprocess,datetime,time,sys,os
root=pathlib.Path('/Users/m1/builds/hanlin-linux-admission-ff770f81')
base=pathlib.Path('/Users/m1/builds/hanlin-linux-final-inventory-parity-ff770f81')
run=base/'execution';assert not run.exists(),'Do not redispatch existing inventory execution'
expected='c164f23c5f16c31be5500fb1ddd35287c7bf76e4'
def git(*args):return subprocess.check_output(['git',*args],cwd=str(root),text=True,timeout=30)
assert git('rev-parse','HEAD').strip()==expected
assert not git('diff','--name-only').strip() and not git('diff','--cached','--name-only').strip()
source={}
for name,sha in [('Scripts/Runtime/inventory-upstream-dependencies.mjs','c7ec33ace17d5628f80c25e51081085a083a8a029a9ff8a07ace5b456bbc03f6'),('Scripts/Runtime/upstream-source-monitor.mjs','f330efd4acd61e8544f85dd63c26d369e64fd728b222114fb74f008051c37c9e')]:
 b=(root/name).read_bytes();assert hashlib.sha256(b).hexdigest()==sha
 source[name]={'bytes':len(b),'sha256':sha}
node='/Users/m1/builds/hanlin-linux-upstream-ff770f81/build/upstream-tooling/node-v24.22.1-darwin-arm64/bin/node'
assert pathlib.Path(node).is_file() and pathlib.Path(node).stat().st_size==122545856
run.mkdir();(run/'execution-script.py').write_text(sys.argv[1])
cmd=['/usr/bin/nice','-n','19',node,'Scripts/Runtime/inventory-upstream-dependencies.mjs',str(run/'inventory-report.json')]
r={'schema':1,'conversationID':'conv-ff770f81be75451e8b0afb40f1d7e7da','head':expected,'command':cmd,'source':source,'nodeVersionPreviouslyQualified':'v24.22.1','qualifiedToolingReceiptSHA256':'6738142ef67eddaf9a66dcefe57e81207e790af1a470b66d3e3088543dd699bf','startedAtUTC':datetime.datetime.now(datetime.timezone.utc).isoformat(),'inventoryInvocations':1,'separateMonitorLoaderInvocations':0,'timeoutSeconds':90,'status':'STARTED'}
(run/'intent.json').write_text(json.dumps(r,indent=2,sort_keys=True)+'\n')
start=time.monotonic()
try:
 with (run/'stdout.log').open('wb') as out,(run/'stderr.log').open('wb') as err:
  p=subprocess.run(cmd,cwd=str(root),stdout=out,stderr=err,timeout=90)
 r['exit']=p.returncode;r['status']='ORIGINAL_INVENTORY_EXECUTED_PASS' if p.returncode==0 else 'ORIGINAL_INVENTORY_FAILED'
 if (run/'inventory-report.json').exists():
  b=(run/'inventory-report.json').read_bytes();r['report']={'bytes':len(b),'sha256':hashlib.sha256(b).hexdigest()}
 r['headAfter']=git('rev-parse','HEAD').strip();assert r['headAfter']==expected
except Exception as exc:
 r['status']='WRAPPER_OR_INVENTORY_FAILED';r['error']=str(exc);raise
finally:
 r['durationSeconds']=time.monotonic()-start;r['finishedAtUTC']=datetime.datetime.now(datetime.timezone.utc).isoformat()
 for name in ['stdout.log','stderr.log','execution-script.py']:
  b=(run/name).read_bytes();r[name]={'bytes':len(b),'sha256':hashlib.sha256(b).hexdigest()}
 b=(json.dumps(r,indent=2,sort_keys=True)+'\n').encode();(run/'execution-receipt.json').write_bytes(b)
 print(json.dumps({'receiptSHA256':hashlib.sha256(b).hexdigest(),'receipt':r,'stdout':(run/'stdout.log').read_text()[:1800],'stderr':(run/'stderr.log').read_text()[:1800]}))
