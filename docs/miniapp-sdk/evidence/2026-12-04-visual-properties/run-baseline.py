import pathlib,subprocess,json,os,time,hashlib,datetime
r=pathlib.Path('/mnt/development/projects/worktrees/hanlin-final05-runtime-20261204')
e=pathlib.Path(__file__).parent
node='/mnt/development/tooling/hanlin-node-24.5.0/node_modules/node/bin/node'
cmd=[node,'--jitless','--test','--test-reporter=tap','--test-name-pattern=visual Expo literals|visual NativeScript assignment','AI_HLY/Downstream/RuntimeCore/Node/Host/Tests/miniapp-editor.test.mjs']
env=os.environ.copy();env['HANLIN_AUTHORING_TYPESCRIPT']='/mnt/development/projects/worktrees/hanlin-pro03-host-fd154-20261204/Scripts/Expo/node_modules/typescript'
started=datetime.datetime.now(datetime.timezone.utc).isoformat();begin=time.monotonic()
with (e/'baseline.tap').open('w') as out,(e/'baseline.stderr').open('w') as err:
 try:
  p=subprocess.run(cmd,cwd=r,env=env,stdout=out,stderr=err,timeout=300);code=p.returncode
 except subprocess.TimeoutExpired:code=124
receipt={'command':cmd,'exit':code,'seconds':time.monotonic()-begin,'startedAt':started,'finishedAt':datetime.datetime.now(datetime.timezone.utc).isoformat(),'sourceSHA256':{f:hashlib.sha256((r/f).read_bytes()).hexdigest() for f in ['AI_HLY/Downstream/RuntimeCore/Node/Host/miniapp-authoring.mjs','AI_HLY/Downstream/RuntimeCore/Node/Host/Tests/miniapp-editor.test.mjs']},'node':'24.5.0','compiler':'6.0.3','jitless':True,'gate':'original language-service fixture; not native SDK/application acceptance'}
(e/'baseline.receipt.json').write_text(json.dumps(receipt,indent=2))
