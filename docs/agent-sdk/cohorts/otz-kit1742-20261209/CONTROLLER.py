import pathlib,subprocess,json,os,hashlib,datetime,sys,traceback
ROOT=pathlib.Path('/Users/m1/builds/otz-hanlin-kit-cohort-05536079/source')
OUT=ROOT.parent/'evidence/manifest-attempt01'
BASE='284b54803ab9708526cb19afcd5b89f36b72b141'
OLD='fc4b0aca347e6ad9f9172231b3f06d0fba184fea'
NEW='1742ca3814f4722cc180c351c1e65ec54fd6b6fb'
REAL='/Applications/Xcode.app/Contents/Developer/Toolchains/XcodeDefault.xctoolchain/usr/bin/swift'
paths=['Package.swift','Packages/HanlinTorahTools/Package.swift','AI_HLY.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved','docs/agent-sdk/unified-package-manifest.json']
def now():return datetime.datetime.now(datetime.timezone.utc).isoformat()
def sha(b):return hashlib.sha256(b).hexdigest()
def git(*args):
 r=subprocess.run(['git','-C',str(ROOT),*args],capture_output=True,text=True,timeout=40)
 if r.returncode:raise RuntimeError(str(args)+': '+r.stderr)
 return r.stdout
assert git('rev-parse','HEAD').strip()==BASE
assert not git('status','--porcelain','-uno').strip()
assert not OUT.exists()
OUT.mkdir(parents=True)
(OUT/'CONTROLLER.py').write_text(sys.argv[1])
result={'started_at':now(),'status':'RUNNING','base':BASE,'target_kit':NEW,'root':str(ROOT),'scope':'original source manifest evaluation only; no SDK production/native app/build/resolve'}
try:
 free=os.statvfs(ROOT).f_bavail*os.statvfs(ROOT).f_frsize
 assert free>8*1024**3
 result['free_bytes_before']=free
 git('sparse-checkout','add','Vendor/NodeMobile')
 before={p:(ROOT/p).read_bytes() for p in paths}
 for p,b in before.items():
  q=OUT/'preimage'/p;q.parent.mkdir(parents=True,exist_ok=True);q.write_bytes(b)
 result['before']={p:{'bytes':len(b),'sha256':sha(b)} for p,b in before.items()}
 generator=ROOT/'Scripts/SDK/generate_manifest.py'
 result['generator_sha256']=sha(generator.read_bytes())
 assert result['generator_sha256']=='edf657f0ddf9db379a3a1ce82f8e19076a44d6c347bb4cd02da895cb7c4a4bd3'
 canonical=paths[1];lock=paths[2]
 for p in [canonical,lock]:
  b=before[p];assert b.count(OLD.encode())==1
  (ROOT/p).write_bytes(b.replace(OLD.encode(),NEW.encode()))
 cache=ROOT.parent/'manifest-cache-attempt01'
 for name in ['bin','shared','config','security','scratch','module']:
  (cache/name).mkdir(parents=True,exist_ok=False)
 wrapper='''#!/usr/bin/python3
import sys,os,json,pathlib,hashlib
REAL = REAL_VALUE
CACHE = pathlib.Path(CACHE_VALUE)
args = sys.argv[1:]
if args[:1] != ['package'] or args[-1:] != ['dump-package'] or '--package-path' not in args:
    raise SystemExit('This private manifest-only wrapper refuses non-dump-package commands')
package = pathlib.Path(args[args.index('--package-path')+1]).resolve()
scratch = CACHE/'scratch'/hashlib.sha256(str(package).encode()).hexdigest()[:20]
command = [REAL,'package','--cache-path',str(CACHE/'shared'),'--config-path',str(CACHE/'config'),'--security-path',str(CACHE/'security'),'--scratch-path',str(scratch),'--manifest-cache','local',*args[1:]]
with open(CACHE/'COMMANDS.jsonl','a') as f:
    f.write(json.dumps({'package':str(package),'command':command})+'\\n')
os.execv(REAL,command)
'''.replace('REAL_VALUE',json.dumps(REAL)).replace('CACHE_VALUE',json.dumps(str(cache)))
 sw=cache/'bin/swift';sw.write_text(wrapper);sw.chmod(0o755)
 (OUT/'manifest-only-swift-wrapper.py').write_text(wrapper)
 result['wrapper_sha256']=sha(wrapper.encode())
 env=dict(os.environ);env['PATH']=str(cache/'bin')+os.pathsep+env.get('PATH','')
 env['SWIFTPM_MODULECACHE_OVERRIDE']=str(cache/'module')
 cmd=['/opt/homebrew/bin/python3.12',str(generator)]
 result['command']=cmd;result['cache_root']=str(cache)
 started=now()
 with (OUT/'generator.stdout.json').open('w') as stdout,(OUT/'generator.stderr.log').open('w') as stderr:
  run=subprocess.run(cmd,cwd=ROOT,env=env,stdout=stdout,stderr=stderr,timeout=200)
 result['generator']={'started_at':started,'finished_at':now(),'returncode':run.returncode}
 if run.returncode:raise RuntimeError('original generator failed; raw stderr retained')
 after={p:(ROOT/p).read_bytes() for p in paths}
 expected_root=before['Package.swift'].replace(OLD.encode(),NEW.encode())
 assert before['Package.swift'].count(OLD.encode())==1
 assert after['Package.swift']==expected_root,'unexpected generated Package.swift delta'
 expected_receipt=json.loads(before[paths[3]])
 expected_receipt['inputs'][canonical]=sha(after[canonical])
 assert json.loads(after[paths[3]])==expected_receipt,'unexpected generated provenance delta'
 receipt=json.loads((OUT/'generator.stdout.json').read_text())
 assert receipt==expected_receipt,'generator output differs from persisted receipt'
 oldlock=json.loads(before[lock]);newlock=json.loads(after[lock])
 for pin in oldlock['pins']:
  if pin['identity']=='torahinspectorkit':
   assert pin['state']=={'revision':OLD}
   pin['state']['revision']=NEW
 assert newlock==oldlock,'unrelated lock entry changed'
 changed=git('diff','--name-only').splitlines()
 assert sorted(changed)==sorted(paths),changed
 git('diff','--check')
 result['after']={p:{'bytes':len(b),'sha256':sha(b)} for p,b in after.items()}
 result['changed_files']=changed
 commands=[json.loads(l) for l in (cache/'COMMANDS.jsonl').read_text().splitlines()]
 (OUT/'MANIFEST-COMMANDS.json').write_text(json.dumps(commands,indent=2)+'\n')
 result['manifest_evaluations']=len(commands)
 result['graph']={k:receipt[k] for k in ['applicationSourceCount','products','targets','localPackageEdgesRemaining','localPackageEdgesInClosure']}
 result['constraints']={'only_canonical_kit_revision_and_generated_projection_changed':True,'all_other_generated_source_bytes_preserved':True,'all_other_generated_receipt_fields_preserved':True,'all_other_lock_fields_preserved':True,'original_generator_unchanged':True,'private_manifest_caches':True,'dependency_resolution':False,'original_sdk_production':False,'native_app_acceptance':False}
 result['status']='SOURCE_GRAPH_PASS'
 (OUT/'source.patch').write_text(git('diff','--',*paths))
except BaseException as exc:
 result['status']='FAILED';result['error']=str(exc);result['traceback']=traceback.format_exc()
finally:
 result['finished_at']=now()
 result['free_bytes_after']=os.statvfs(ROOT).f_bavail*os.statvfs(ROOT).f_frsize
 (OUT/'RESULT.json').write_text(json.dumps(result,indent=2)+'\n')
 print(json.dumps(result,sort_keys=True))
raise SystemExit(0 if result['status']=='SOURCE_GRAPH_PASS' else 1)
