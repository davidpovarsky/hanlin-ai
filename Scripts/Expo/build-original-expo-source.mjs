#!/usr/bin/env node
// Some current Expo publications intentionally contain source, not XCFrameworks.
// Build the original podspecs with Expo's own generated CocoaPods project.
import {createHash} from 'node:crypto';
import {existsSync} from 'node:fs';
import {mkdir,readFile,writeFile,rm,symlink,cp,readdir} from 'node:fs/promises';
import {execFileSync} from 'node:child_process';
import path from 'node:path';
import {fileURLToPath,pathToFileURL} from 'node:url';

const here=path.dirname(fileURLToPath(import.meta.url));
const sha=bytes=>createHash('sha256').update(bytes).digest('hex');
const readJSON=async file=>JSON.parse(await readFile(file,'utf8'));
const run=(command,args,options={})=>execFileSync(command,args,{stdio:'inherit',...options});
async function originalCocoaPods() {
  try {return {command:'pod',version:execFileSync('pod',['--version'],{encoding:'utf8'}).trim()};}
  catch(error) {
    if(error.code!=='ENOENT')throw error;
    // Install the original RubyGem into this build user's tools, never into the
    // application payload or into a handwritten CocoaPods replacement.
    run('gem',['install','cocoapods','--user-install','--no-document']);
    const directory=execFileSync('ruby',['-e','print Gem.user_dir'],{encoding:'utf8'}).trim();
    const command=path.join(directory,'bin/pod');
    return {command,version:execFileSync(command,['--version'],{encoding:'utf8'}).trim()};
  }
}
async function firstFramework(root,name) {
  if(!existsSync(root))return null;
  for(const entry of await readdir(root,{withFileTypes:true})) {
    const file=path.join(root,entry.name);if(entry.isDirectory()&&entry.name===name+'.framework')return file;
    if(entry.isDirectory()) {const found=await firstFramework(file,name);if(found)return found;}
  }
  return null;
}
// A source wrapper must be rebuilt when any native dependency changes, even
// when the npm source version and Xcode identity remain the same.
export function sourceBuildIdentity(lock,packageLock,xcode,producer,nativeCohort=null) {
  return sha(JSON.stringify({schemaVersion:1,artifacts:lock.artifacts.filter(item=>item.source==='npm-source'),expo:lock.expo,packageLockSHA256:sha(packageLock),xcode,producerSHA256:sha(producer),...(nativeCohort?{nativeCohort}:{})}));
}
async function verifyOriginalNativeCohort(input,tooling,packageLock) {
  if(!input)return null;
  if(input.schemaVersion!==1||!path.isAbsolute(input.expoPrecompiledModulesPath))throw new Error('Invalid original native cohort input');
  const names=['reactNative','reactNativeDependencies','hermes','ExpoModulesJSI','ExpoModulesCore','ExpoModulesWorklets','ExpoBrownfield'];
  if(JSON.stringify(Object.keys(input.artifacts).sort())!==JSON.stringify([...names].sort()))throw new Error('Original native cohort must contain all seven runtime inputs');
  async function verifyFile(item,label) {
    if(!item||!path.isAbsolute(item.path)||!/^[a-f0-9]{64}$/.test(item.sha256)||sha(await readFile(item.path))!==item.sha256)throw new Error('Original native cohort differs: '+label);
    return item.sha256;
  }
  const artifacts={};
  for(const name of names)artifacts[name]=await verifyFile(input.artifacts[name],name);
  for(const [name,packageName] of [['ExpoModulesCore','expo-modules-core'],['ExpoModulesWorklets','expo-modules-core'],['ExpoBrownfield','expo-brownfield']]) {
    const expected=path.resolve(input.expoPrecompiledModulesPath,packageName,'output/release/xcframeworks',name+'.tar.gz');
    if(path.resolve(input.artifacts[name].path)!==expected)throw new Error('Original Expo local artifact route differs: '+name);
  }
  const inventorySHA256=await verifyFile(input.jsiInventory,'JSI complete source-native inventory');
  const inventory=await readJSON(input.jsiInventory.path),expectedInventory={};
  for(const member of inventory) {
    if(expectedInventory[member.path])throw new Error('Duplicate admitted JSI inventory path');
    expectedInventory[member.path]=member.symlink!==undefined?{symlink:member.symlink}:{bytes:member.bytes,sha256:member.sha256};
  }
  const qualificationSHA256=await verifyFile(input.nativeQualification,'native qualification');
  const qualification=await readJSON(input.nativeQualification.path);
  if(qualification.status!=='PASS_ORIGINAL_EXPO_CORE_WORKLETS_BROWNFIELD_NATIVE_AND_EXTENSION_SAFETY')throw new Error('Original native cohort qualification is incomplete');
  const compilerSHA256=await verifyFile(input.hermesCompiler,'original locked Hermes compiler');
  const compilerPackage=packageLock.packages?.['node_modules/hermes-compiler'];
  if(compilerPackage?.version!==input.hermesVersion)throw new Error('Original locked Hermes compiler/runtime version differs');
  const compilerVersion=execFileSync(input.hermesCompiler.path,['-version'],{encoding:'utf8'});
  if(!compilerVersion.includes('Hermes release version: '+input.hermesVersion))throw new Error('Actual original Hermes compiler version differs');
  const originalPodspec=path.join(tooling,'node_modules/expo-modules-jsi/apple/ExpoModulesJSI.podspec');
  const helper=path.join(tooling,'original-jsi-pod-input.rb');
  const identity={schemaVersion:1,artifacts,jsiInventorySHA256:inventorySHA256,nativeQualificationSHA256:qualificationSHA256,jsiOriginalPodspecSHA256:sha(await readFile(originalPodspec)),jsiHelperSHA256:sha(await readFile(helper)),hermesCompiler:{sha256:compilerSHA256,version:compilerPackage.version,integrity:compilerPackage.integrity},extensionChecks:{clang:'-fapplication-extension',swift:'-application-extension',swiftClangImport:['-Xcc','-fapplication-extension']}};
  return {input,identity,originalPodspec,helper,expectedInventory};
}
async function applyOriginalUIExtensionSources(root,tooling) {
  const profileFile=path.join(tooling,'OriginalSources/expo-ui-58.0.29-extension-safe.json');
  const profile=await readJSON(profileFile),patch=path.join(root,profile.patch);
  if(sha(await readFile(patch))!==profile.patchSHA256)throw new Error('Original ExpoUI overlay patch differs');
  const packageRoot=path.join(tooling,'node_modules/@expo/ui');
  const packageJSON=await readJSON(path.join(packageRoot,'package.json'));
  if(packageJSON.name!==profile.original_source.package||packageJSON.version!==profile.original_source.version)throw new Error('Original ExpoUI source package differs');
  for(const [relative,hash] of Object.entries(profile.original_source_inputs))
    if(sha(await readFile(path.join(tooling,'node_modules',relative)))!==hash)throw new Error('Original UI responder input differs: '+relative);
  const current=await Promise.all(profile.source_transforms.map(async item=>sha(await readFile(path.join(packageRoot,item.path)))));
  const before=profile.source_transforms.every((item,index)=>current[index]===item.beforeSHA256);
  const after=profile.source_transforms.every((item,index)=>current[index]===item.afterSHA256);
  if(!before&&!after)throw new Error('Original ExpoUI source is neither the exact original nor the admitted overlay');
  if(before) {
    const directory=path.relative(root,packageRoot);
    run('git',['apply','--check','--directory='+directory,patch],{cwd:root});
    run('git',['apply','--directory='+directory,patch],{cwd:root});
  }
  for(const item of profile.source_transforms)
    if(sha(await readFile(path.join(packageRoot,item.path)))!==item.afterSHA256)throw new Error('Original ExpoUI overlay postimage differs: '+item.path);
  return {profileSHA256:sha(await readFile(profileFile)),patchSHA256:profile.patchSHA256,sourceFiles:Object.fromEntries(profile.source_transforms.map(item=>[item.path,item.afterSHA256]))};
}
async function prepareOriginalNativePodInputs(cohort,staging) {
  const input=cohort.input,root=path.join(staging,'native-inputs');
  await mkdir(path.join(root,'hermes'),{recursive:true});
  const members=execFileSync('tar',['-tzf',input.artifacts.hermes.path],{encoding:'utf8'}).trim().split('\n');
  if(members.some(name=>path.isAbsolute(name)||name.split('/').includes('..')||!name.replace(/^\.\//,'').startsWith('destroot')))throw new Error('Original Hermes source export has an unexpected layout');
  run('tar',['-xzf',input.artifacts.hermes.path,'-C',path.join(root,'hermes')]);
  // CocoaPods' original local HTTP downloader flattens one outer directory.
  // Retain destroot and every original runtime byte below a container, and
  // supply the exact compiler from React Native's locked hermes-compiler package.
  await mkdir(path.join(root,'hermes/destroot/bin'),{recursive:true});
  await cp(input.hermesCompiler.path,path.join(root,'hermes/destroot/bin/hermesc'));
  const hermesArchive=path.join(root,'hermes-pods.tar.gz');
  run('tar',['-czf',hermesArchive,'-C',root,'hermes']);
  return {hermesArchive,hermesArchiveSHA256:sha(await readFile(hermesArchive)),environment:{
    EXPO_USE_PRECOMPILED_MODULES:'1',EXPO_PRECOMPILED_MODULES_PATH:input.expoPrecompiledModulesPath,EXPO_PRECOMPILED_FLAVOR:'release',
    RCT_USE_PREBUILT_RNCORE:'1',RCT_TESTONLY_RNCORE_TARBALL_PATH:input.artifacts.reactNative.path,RCT_USE_LOCAL_RN_DEP:input.artifacts.reactNativeDependencies.path,
    HERMES_ENGINE_TARBALL_PATH:hermesArchive,HERMES_CLI_PATH:input.hermesCompiler.path
  }};
}
async function bindOriginalJSIPodInput(cohort,ios) {
  const original={helper:cohort.helper,root:ios,original_podspec:cohort.originalPodspec,podspec_sha256:cohort.identity.jsiOriginalPodspecSHA256,archive:cohort.input.artifacts.ExpoModulesJSI.path,archive_sha256:cohort.identity.artifacts.ExpoModulesJSI,expected_inventory:cohort.expectedInventory,output:path.join(ios,'ExpoModulesJSI.original.podspec.json')};
  await writeFile(path.join(ios,'original-jsi-input.json'),JSON.stringify(original,null,2)+'\n');
  const file=path.join(ios,'Podfile'),text=await readFile(file,'utf8'),marker='post_install do |installer|';
  if(text.split(marker).length!==2)throw new Error('Original Expo post-install hook changed');
  const prefix="require 'json'\nhanlin_original_jsi = JSON.parse(File.read(File.join(__dir__, 'original-jsi-input.json')))\nrequire hanlin_original_jsi.delete('helper')\nHanlinOriginalJSIPodInput.configure!(**hanlin_original_jsi.transform_keys(&:to_sym))\n\n";
  await writeFile(file,prefix+text.replace(marker,marker+'\n    HanlinOriginalJSIPodInput.verify_installed!(installer)'));
}
export async function buildOriginalExpoSource({root=path.resolve(here,'../..'),nativeCohort=null}={}) {
  const tooling=path.join(root,'Scripts/Expo');
  if(!nativeCohort&&process.env.HANLIN_EXPO_NATIVE_COHORT_INPUT)nativeCohort=await readJSON(process.env.HANLIN_EXPO_NATIVE_COHORT_INPUT);
  const lock=await readJSON(path.join(tooling,'dependency-lock.json'));
  const selected=lock.artifacts.filter(item=>item.source==='npm-source'&&item.sourceBuild?.producer==='original-cocoapods');
  if(!selected.length)return;
  if(process.platform!=='darwin')throw new Error('Current original Expo modules contain source only; building their native frameworks requires the macOS Xcode host build. No older binary will be substituted.');
  const xcode=execFileSync('xcodebuild',['-version'],{encoding:'utf8'}).trim();
  const packageLockBytes=await readFile(path.join(tooling,'package-lock.json'));
  const packageLock=JSON.parse(packageLockBytes);
  const cohort=await verifyOriginalNativeCohort(nativeCohort,tooling,packageLock);
  if(cohort)cohort.identity.sourceOverlays={ExpoUI:await applyOriginalUIExtensionSources(root,tooling)};
  const input=sourceBuildIdentity(lock,packageLockBytes,xcode,await readFile(fileURLToPath(import.meta.url)),cohort?.identity);
  const pending=[];
  for(const item of selected) {
    const original=packageLock.packages?.['node_modules/'+item.package];
    if(!original||original.version!==item.version||original.integrity!==item.sourceBuild.packageIntegrity||original.resolved!==item.tarball)
      throw new Error('Original native source publication differs from the installed npm lock: '+item.package);
    const target=path.join(root,item.target),receiptPath=path.join(target,'.source-build-receipt.json');
    if(existsSync(receiptPath)) {
      const receipt=await readJSON(receiptPath);
      if(receipt.inputSHA256===input&&existsSync(path.join(target,'Info.plist'))) {
        console.log('[HanlinExpo] Exact original '+item.name+' source build reused: '+input);continue;
      }
    }
    pending.push(item);
  }
  if(!pending.length)return;
  // The original CocoaPods local-source cache keys include archive URLs.
  // Bind those URLs to the qualified input identity as well as file contents.
  const staging=path.join(root,'build/miniapp-upstreams/expo-native-source',...(cohort?[input]:[]));
  await rm(staging,{recursive:true,force:true});await mkdir(staging,{recursive:true});
  const dependencies={};
  const manifest=await readJSON(path.join(tooling,'package.json'));
  const packages=new Set(['expo','react','react-native','@expo/ui','expo-brownfield','expo-modules-core','expo-modules-jsi','react-native-worklets',...selected.map(item=>item.package)]);
  for(const name of packages) {
    const installed=await readJSON(path.join(tooling,'node_modules',name,'package.json'));
    const expected=manifest.dependencies[name]??packageLock.packages?.['node_modules/'+name]?.version;
    if(installed.version!==expected)throw new Error(`Original source producer graph mismatch: ${name} ${installed.version}, expected ${expected}`);
    dependencies[name]=installed.version;
  }
  await writeFile(path.join(staging,'package.json'),JSON.stringify({name:'hanlin-original-expo-framework-producer',version:'1.0.0',private:true,main:'index.js',dependencies},null,2)+'\n');
  await writeFile(path.join(staging,'app.json'),JSON.stringify({expo:{name:'HanlinOriginalFrameworkProducer',slug:'hanlin-original-framework-producer',platforms:['ios'],ios:{bundleIdentifier:'app.hanlin.original-framework-producer'},newArchEnabled:true}},null,2)+'\n');
  await writeFile(path.join(staging,'index.js'),"import {registerRootComponent} from 'expo';\nimport React from 'react';\nregisterRootComponent(() => null);\n");
  await symlink(path.join(tooling,'node_modules'),path.join(staging,'node_modules'),'dir');
  const nativeInputs=cohort?await prepareOriginalNativePodInputs(cohort,staging):null;
  const env={...process.env,CI:'1',USE_FRAMEWORKS:'static',EXPO_NO_TELEMETRY:'1',RCT_NEW_ARCH_ENABLED:'1',...nativeInputs?.environment};
  // This only generates the isolated producer project; Hanlin's real app targets
  // and their entitlements are never replaced by Expo prebuild.
  run(process.execPath,[path.join(tooling,'node_modules/expo/bin/cli'),'prebuild','--platform','ios','--no-install'],{cwd:staging,env});
  const ios=path.join(staging,'ios'),propertiesPath=path.join(ios,'Podfile.properties.json');
  const properties=existsSync(propertiesPath)?await readJSON(propertiesPath):{};
  properties['ios.deploymentTarget']='27.0';properties['ios.useFrameworks']='static';
  await writeFile(propertiesPath,JSON.stringify(properties,null,2)+'\n');
  if(cohort)await bindOriginalJSIPodInput(cohort,ios);
  const cocoaPods=await originalCocoaPods();
  run(cocoaPods.command,['install','--project-directory='+ios],{cwd:staging,env});
  const project=path.join(ios,'Pods/Pods.xcodeproj');
  const listing=JSON.parse(execFileSync('xcodebuild',['-list','-json','-project',project],{encoding:'utf8'}));
  for(const item of pending) {
    const name=item.name,target=path.join(root,item.target);
    if(!(listing.project?.schemes??[]).includes(name))throw new Error('Original Expo/CocoaPods project did not generate the '+name+' scheme');
    const outputs=[];
    for(const [sdk,destination,architectures] of [['iphoneos','generic/platform=iOS','arm64'],['iphonesimulator','generic/platform=iOS Simulator','arm64 x86_64']]) {
      const products=path.join(staging,'products',sdk),derived=path.join(staging,'derived',sdk);
      run('xcodebuild',['build','-project',project,'-scheme',name,'-configuration','Release','-sdk',sdk,'-destination',destination,'-derivedDataPath',derived,
        'CONFIGURATION_BUILD_DIR='+products,'BUILD_LIBRARY_FOR_DISTRIBUTION=NO','SKIP_INSTALL=NO','ONLY_ACTIVE_ARCH=NO','ARCHS='+architectures,
        'CODE_SIGNING_ALLOWED=NO','CODE_SIGNING_REQUIRED=NO','CODE_SIGN_IDENTITY=','IPHONEOS_DEPLOYMENT_TARGET=27.0',
        ...(cohort?['OTHER_CFLAGS=$(inherited) -fapplication-extension','OTHER_CPLUSPLUSFLAGS=$(inherited) -fapplication-extension','OTHER_SWIFT_FLAGS=$(inherited) -application-extension -Xcc -fapplication-extension']:[])],{cwd:staging,env});
      const framework=await firstFramework(products,name);
      if(!framework)throw new Error('Original '+name+' did not emit an '+sdk+' framework at '+products);
      outputs.push(framework);
    }
    const output=path.join(staging,name+'.xcframework');
    // Expo's original precompiled_modules.rb deliberately disables textual Swift
    // interfaces for prebuilt React compatibility. These frameworks are private
    // build inputs consumed with the exact Xcode identity included in input,
    // never independently distributed as a compiler-stable binary SDK.
    // Preserve the original compiled Swift modules when packaging both slices.
    run('xcodebuild',['-create-xcframework','-allow-internal-distribution',...outputs.flatMap(file=>['-framework',file]),'-output',output],{env});
    const plist=JSON.parse(execFileSync('plutil',['-convert','json','-o','-',path.join(output,'Info.plist')],{encoding:'utf8'}));
    const slices=plist.AvailableLibraries??[];
    for(const simulator of [false,true])if(!slices.some(slice=>slice.SupportedPlatform==='ios'&&(slice.SupportedPlatformVariant==='simulator')===simulator&&slice.SupportedArchitectures?.includes('arm64')))throw new Error('Original '+name+' output is missing a required iOS device/simulator slice');
    await rm(target,{recursive:true,force:true});await mkdir(path.dirname(target),{recursive:true});await cp(output,target,{recursive:true,verbatimSymlinks:true});
    const receipt={schemaVersion:1,inputSHA256:input,xcode,...(cohort?{nativeCohort:cohort.identity,originalHermesPodArchiveSHA256:nativeInputs.hermesArchiveSHA256}:{}),cocoaPods:cocoaPods.version,podLockSHA256:sha(await readFile(path.join(ios,'Podfile.lock'))),originalPackage:{name:item.package,version:item.version,sha256:item.sha256,integrity:item.sourceBuild.packageIntegrity},nativeBuild:'original Expo CLI prebuild + original CocoaPods podspec + Xcode device/simulator frameworks',swiftModuleDistribution:'same-Xcode internal build input; exact compiler identity is part of inputSHA256',slices};
    await writeFile(path.join(target,'.source-build-receipt.json'),JSON.stringify(receipt,null,2)+'\n');
    await writeFile(path.join(target,'.artifact-manifest.json'),JSON.stringify({name,version:item.version,sha256:item.sha256,sourceBuildInputSHA256:input},null,2)+'\n');
    console.log('[HanlinExpo] Built original current '+name+' for device and simulator: '+input);
  }
}
if(process.argv[1]&&pathToFileURL(path.resolve(process.argv[1])).href===import.meta.url)buildOriginalExpoSource().catch(error=>{console.error(error.stack);process.exitCode=1;});
