import {promises as fs} from 'node:fs';
import path from 'node:path';
import assert from 'node:assert/strict';
import {createHash} from 'node:crypto';
import {pathToFileURL} from 'node:url';
const base='/Users/m1/builds/hanlin-agents-nextwave-7d404929';
const evidence=path.join(base,'evidence/actual-native-sdk');
const sdkRoot='/Users/m1/builds/hanlin-integration-p0-native-7d404929/host-sdk-readonly/MiniAppSDK';
const authoring=path.join(base,'source/AI_HLY/Downstream/RuntimeCore/Node/Host/miniapp-authoring.mjs');
const {inspectMiniAppSource,runMiniAppOperation}=await import(pathToFileURL(authoring).href);
const hash=b=>createHash('sha256').update(b).digest('hex');
const scalar=scalar=>({kind:'scalar',scalar});
const value=(unit,number)=>({kind:'record',members:[{name:'unit',value:scalar(unit)},{name:'value',value:scalar(number)}]});
const source='import {StackLayout} from "@nativescript/core";\nconst layout = new StackLayout();\n// שלום 😀 e\u0301\r\nlayout.width = {unit:"dip",value:8};\r\nexport const tail = 42;\n';
const original='// Original saved source remains unchanged during proposal analysis.\nexport const saved = "שמור";\n';
const project=path.join(evidence,'project-01');
const filename=path.join(project,'index.ts');
const context={sdkRoot};
const request=(text,extra={})=>({projectRoot:project,engine:'nativescript',file:'index.ts',source:text,version:31,position:text.indexOf('layout.width')+2,includeVisualStructuredValues:true,...extra});
const query=(text,extra={})=>inspectMiniAppSource(request(text,extra),context);
const branch=(target,unit)=>{const result=target.branches.find(b=>b.schema.fields.some(f=>f.name==='unit'&&f.schema.choices.includes(unit)));assert.ok(result,unit);return result;};
const edit=(result,unit,number)=>{const snap=result.visualNativeValues,target=snap.property,c=snap.context;return {schemaVersion:1,version:c.version,sourceSHA256:c.sourceSHA256,manifestSHA256:c.manifestSHA256,appleTypesSHA256:c.appleTypesSHA256,propertyID:target.id,branchID:branch(target,unit).id,value:value(unit,number)};};
const steps=[];const save=async(name,data)=>fs.writeFile(path.join(evidence,name),JSON.stringify(data,null,2)+'\n');
const record=(name,detail)=>{steps.push({name,status:'PASS',...detail});console.log('PASS '+name);};
const manifestBefore=await fs.readFile(path.join(sdkRoot,'miniapp-sdk.json'));
const before=JSON.parse(await fs.readFile(path.join(evidence,'actual-sdk-opening.json')));
const target=before.visualNativeValues.property;
assert.equal(before.visualNativeValues.status,'supported');assert.equal(target.name,'width');assert.equal(target.branches.length,3);
assert.equal(before.visualStructuredValues.reasonCode,'EXPO_ONLY');
for(const b of target.branches){
 assert.equal(b.provenance.packageName,'@nativescript/core');assert.equal(b.provenance.packageVersion,'9.1.4');
 assert.equal(hash(await fs.readFile(path.join(sdkRoot,b.provenance.declarationFile))),b.provenance.sha256);
}
assert.match(branch(target,'%').documentation,/50% is represented as 0\.5/);
assert.deepEqual(before.diagnostics,[]);
record('actual SDK branch identity and unit documentation',{branches:target.branches.map(b=>b.type),declarationSHA256:target.branches[0].provenance.sha256});
let opening=before,text=source,last;
for(const [unit,number] of [['px',12.5],['%',0.25]]){
 const input=edit(opening,unit,number);
 const response=await query(text,{visualStructuredValuesEdit:input});await save('proposal-'+(unit==='%'?'percent':unit)+'.json',response);
 const proposal=response.visualNativeValuesEdit;assert.equal(proposal.status,'proposed',JSON.stringify(proposal));
 const originalTarget=opening.visualNativeValues.property;
 assert.equal(proposal.source,text.slice(0,originalTarget.start)+proposal.replacement+text.slice(originalTarget.start+originalTarget.length));
 assert.equal(proposal.sourceSHA256,hash(proposal.source));assert.deepEqual(proposal.value,value(unit,number));
 assert.deepEqual(response.diagnostics,[]);
 assert.equal(await fs.readFile(filename,'utf8'),original);
 const reopened=await query(proposal.source);await save('reopened-'+(unit==='%'?'percent':unit)+'.json',reopened);
 assert.deepEqual(reopened.visualNativeValues.property.opening.value,value(unit,number));
 assert.equal(reopened.visualNativeValues.property.opening.branchID,branch(reopened.visualNativeValues.property,unit).id);
 assert.deepEqual(reopened.diagnostics,[]);
 record('original compiler proposal and reopened '+unit,{value:number,sourceSHA256:proposal.sourceSHA256});
 text=proposal.source;opening=reopened;last=proposal;
}
for(const [name,mutation,expected] of [
 ['stale source',{sourceSHA256:'0'.repeat(64)},'NATIVE_VALUES_STALE_SOURCE'],
 ['wrong selected unit',{value:value('dip',3)},'NATIVE_VALUES_INVALID_VALUE'],
 ['unknown alternative',{branchID:'0'.repeat(64)},'NATIVE_VALUES_UNSUPPORTED_TARGET']
]){
 const response=await query(source,{visualStructuredValuesEdit:{...edit(before,'px',3),...mutation}});
 assert.equal(response.visualNativeValuesEdit.code,expected,JSON.stringify(response.visualNativeValuesEdit));
 assert.equal(await fs.readFile(filename,'utf8'),original);
 await save('rejected-'+name.replaceAll(' ','-')+'.json',response);record(name+' is rejected without writing',{code:expected});
}
const applied=path.join(evidence,'applied-project-01');await fs.mkdir(applied);
for(const name of ['script.json','package.json','hanlin.authoring.json','tsconfig.json']) await fs.copyFile(path.join(project,name),path.join(applied,name));
await fs.writeFile(path.join(applied,'index.ts'),text);
const validation=await runMiniAppOperation({operation:'validate',engine:'nativescript',projectRoot:applied},{sdkRoot});
await save('actual-sdk-validation.json',validation);
assert.equal(validation.succeeded,true,JSON.stringify(validation.diagnostics));assert.deepEqual(validation.diagnostics,[]);
assert.equal(validation.sdk.compilerVersion,'5.9.3');
assert.equal(await fs.readFile(path.join(applied,'index.ts'),'utf8'),text);
assert.equal(await fs.readFile(filename,'utf8'),original);
record('proposed source passes original actual SDK validate',{compilerVersion:validation.sdk.compilerVersion});
assert.deepEqual(await fs.readFile(path.join(sdkRoot,'miniapp-sdk.json')),manifestBefore);
const report={scope:'Real original SDK authoring service and compiler, no App UI or authored code execution',node:process.version,sdkZipSHA256:'324f990b8c122de4d60f8d0a70b882a71381839658e815e002e88fcd67ba0868',sdkManifestSHA256:hash(manifestBefore),sourceSHA256:hash(source),finalSourceSHA256:hash(text),compiler:validation.sdk.compilerVersion,steps,pending:['Actual app native Studio UI Apply/save/cancel/RTL/owner replacement']};
await save('ACTUAL-SDK-ACCEPTANCE.json',report);console.log(JSON.stringify({passed:steps.length,failed:0,receipt:'ACTUAL-SDK-ACCEPTANCE.json'}));
