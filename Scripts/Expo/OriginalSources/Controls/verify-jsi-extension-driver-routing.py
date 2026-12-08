#!/usr/bin/env python3
"""Verify original JSI compiler/link-driver routing without executing native builds."""
import argparse,copy,difflib,gzip,hashlib,io,json,os,pathlib,shutil,subprocess,tarfile
P=pathlib.Path
def require(v,msg):
 if not v:raise RuntimeError(msg)
def sha(p):return hashlib.sha256(P(p).read_bytes()).hexdigest()
def run(argv,cwd,env,log,expected=0):
 r=subprocess.run(argv,cwd=cwd,env=env,capture_output=True,timeout=90)
 log.write_bytes(r.stdout+r.stderr);require(r.returncode==expected,str(argv)+' returned '+str(r.returncode)+': '+r.stderr.decode(errors='replace')[-1500:])
 return r.stdout
def main():
 a=argparse.ArgumentParser();a.add_argument('--control-source',required=True);a.add_argument('--original-expo',required=True);a.add_argument('--pods-root',required=True);a.add_argument('--react-native-path',required=True);a.add_argument('--output',required=True);v=a.parse_args()
 repo=P(v.control_source).resolve();raw=P(v.original_expo).resolve();out=P(v.output).resolve();require(not out.exists(),'Fresh control output required');out.mkdir(parents=True)
 original='e579718110a93144461d58bbebbf32451cfb5f2a';base='ac06c55d08b179fcf517055ce5f46b2cfc1f5b03'
 rel='Scripts/Expo/OriginalSources/expo-modules-jsi-58.0.23-extension-safe.json';profile=json.loads((repo/rel).read_bytes());prior=json.loads(subprocess.check_output(['git','show',base+':'+rel],cwd=repo))
 require(profile['original_source']==prior['original_source'],'Original source identity changed')
 required=copy.deepcopy(profile);prior_required=copy.deepcopy(prior)
 for x in [required,prior_required]:
  x.pop('extension_safety_driver_routing',None)
  for t in x['source_transforms']:
   for k in ['afterSHA256','change','patchSHA256']:t.pop(k)
 require(required==prior_required,'Unrelated original JSI profile contract changed')
 archive=subprocess.check_output(['git','archive',original,'packages/expo-modules-jsi'],cwd=raw)
 env=os.environ.copy();env.update(DEVELOPER_DIR='/Applications/Xcode_27.2.app/Contents/Developer',PATH='/opt/homebrew/opt/node@22/bin:/opt/homebrew/bin:/usr/bin:/bin:/usr/sbin:/sbin',PODS_ROOT=v.pods_root,REACT_NATIVE_PATH=v.react_native_path,RN_ROOT=v.react_native_path)
 env.pop('SDKROOT',None)
 snapshots={}
 for label,pf in [('before',prior),('after',profile)]:
  dst=out/label;dst.mkdir()
  with tarfile.open(fileobj=io.BytesIO(archive),mode='r:') as tf:tf.extractall(dst,filter='data')
  patch_path=pf['source_transforms'][0]['patch']
  patch=(subprocess.check_output(['git','show',base+':'+patch_path],cwd=repo) if label=='before' else (repo/patch_path).read_bytes())
  pp=out/(label+'.patch');pp.write_bytes(patch);require(sha(pp)==pf['source_transforms'][0]['patchSHA256'],'Exact source patch changed')
  for t in pf['source_transforms']:require(sha(dst/t['path'])==t['beforeSHA256'],'Original preimage differs')
  run(['git','apply','--check',str(pp)],dst,env,out/(label+'-apply-check.log'))
  run(['git','apply',str(pp)],dst,env,out/(label+'-apply.log'))
  for t in pf['source_transforms']:require(sha(dst/t['path'])==t['afterSHA256'],'Source postimage differs')
  run(['git','apply','--reverse','--check',str(pp)],dst,env,out/(label+'-inverse.log'))
  pkg=dst/'packages/expo-modules-jsi/apple'
  # Manifest analysis compiles only the Swift package manifest; native targets are not built.
  b=run(['xcrun','swift','package','--package-path',str(pkg),'dump-package'],dst,env,out/(label+'-manifest.log'))
  (out/(label+'-manifest.json')).write_bytes(b);snapshots[label]=json.loads(b)
 before,after=snapshots['before'],copy.deepcopy(snapshots['after'])
 added=[]
 for t in after['targets']:
  wanted=('-application-extension','swift') if t['name']=='ExpoModulesJSI' else ('-fapplication-extension','cxx') if t['name']=='ExpoModulesJSI-Cxx' else None
  if wanted:
   row={'kind':{'unsafeFlags':{'_0':[wanted[0]]}},'tool':wanted[1]}
   require(t['settings'].count(row)==1,'Mandatory production language check missing/ambiguous')
   t['settings'].remove(row);added.append({'target':t['name'],**row})
 normalize=lambda obj,label:json.loads(json.dumps(obj).replace(str(out/label),'<CONTROL_ROOT>'))
 require(normalize(before,'before')==normalize(after,'after'),'Original actual SwiftPM graph changed beyond the two mandatory language flags')
 require(len(added)==2,'Both original production language targets must be guarded')
 for t in snapshots['after']['targets']:
  if t['name']=='ExpoModulesJSI':
   flags=[s['kind']['unsafeFlags']['_0'] for s in t['settings'] if s['tool']=='linker' and 'unsafeFlags' in s['kind']]
   require(flags==[['-Xlinker','-application_extension','-Xlinker','-undefined','-Xlinker','dynamic_lookup']],'Original final linker safety or unresolved-symbol ownership changed')
 old=out/'before/packages/expo-modules-jsi/apple/scripts/build-xcframework.sh';new=out/'after/packages/expo-modules-jsi/apple/scripts/build-xcframework.sh'
 needle=b'    APPLICATION_EXTENSION_API_ONLY=YES \\\n'
 require(old.read_bytes().count(needle)==1 and new.read_bytes()==old.read_bytes().replace(needle,b'',1),'Original factory changed beyond malformed global injection')
 require(sha(new)==profile['preservedOriginalHanlinProducerSHA256'],'Original accepted Hanlin factory bytes no longer preserved')
 command_controls=[]
 for platform in ['iphoneos','iphonesimulator']:
  commands={}
  for label in ['before','after']:
   case=out/(platform+'-'+label);case.mkdir();binpath=case/'bin';binpath.mkdir();record=case/'xcodebuild-argv.json'
   stub='#!/usr/bin/python3\nimport json,sys\nfrom pathlib import Path\nif sys.argv[1:]==[\"-version\"]:\n print(\"Xcode 27.2\\\\nBuild version 27B52\");sys.exit(0)\nPath('+repr(str(record))+').write_text(json.dumps(sys.argv[1:]))\nsys.exit(77)\n'
   xcode=binpath/'xcodebuild';xcode.write_text(stub);xcode.chmod(0o755)
   e=env.copy();e.update(PATH=str(binpath)+':'+env['PATH'],PLATFORM_NAME=platform,EXPO_CUSTOM_BUILD_ROOT=str(case/'custom'))
   package=out/label/'packages/expo-modules-jsi'
   run(['/bin/bash','apple/scripts/build-xcframework.sh'],package,e,case/'script.log',expected=77)
   argv=json.loads(record.read_bytes());require(argv[:3]==['build','-scheme','ExpoModulesJSI'],'Original native command selector changed')
   require(argv[argv.index('-configuration')+1]=='Release','Actual producer flavor changed')
   require(argv[argv.index('-sdk')+1]==platform,'Native platform selector changed')
   commands[label]=[s.replace(str(out/label),'<CONTROL_ROOT>').replace(str(case),'<CASE>') for s in argv]
  require(commands['before'].count('APPLICATION_EXTENSION_API_ONLY=YES')==1,'Original malformed injector not present in control')
  reduced=[x for x in commands['before'] if x!='APPLICATION_EXTENSION_API_ONLY=YES']
  require(reduced==commands['after'],'Any unrelated original native option changed')
  command_controls.append({'platform':platform,'before':commands['before'],'after':commands['after'],'original_arguments_inverse':'PASS','native_executed':False})
 result={'schema':1,'status':'ORIGINAL_JSI_LANGUAGE_DRIVER_ROUTING_CONTROLS_PASS','original_revision':original,'base_manufacturer_revision':base,'profile_sha256':sha(repo/rel),'patch_sha256':sha(repo/profile['source_transforms'][0]['patch']),'source_inverse':'PASS','full_actual_swiftpm_graph_inverse':'PASS','production_language_flags':added,'original_native_command_controls':command_controls,'original_factory_bytes_sha256':sha(new),'native_execution':False,'native_acceptance':False,'runtime_acceptance':False,'distribution_acceptance':False}
 (out/'RESULT.json').write_text(json.dumps(result,indent=2)+'\n');print(json.dumps({'status':result['status'],'result_sha256':sha(out/'RESULT.json'),'profile_sha256':result['profile_sha256']}))
if __name__=='__main__':main()
