import assert from 'node:assert/strict';
import {readFile,writeFile} from 'node:fs/promises';
import {createHash} from 'node:crypto';
import {pathToFileURL} from 'node:url';
const [modulePath,source,destination,resultFile]=process.argv.slice(2);
const {collectSDKSourceInputs,copySDKExamples}=await import(pathToFileURL(modulePath));
const input=await collectSDKSourceInputs(source,'Scripts/MiniApps/Examples');
const original=JSON.parse(await readFile(source+'/index.json','utf8'));
const projects=await copySDKExamples(source,destination);
const output=await collectSDKSourceInputs(destination,'examples');
const outputMap=new Map(output.map(file=>[file.path,file.sha256]));
for(const file of input) {
 if(file.path==='Scripts/MiniApps/Examples/index.json') continue;
 assert.equal(outputMap.get(file.path.replace('Scripts/MiniApps/Examples/','examples/')),file.sha256,file.path);
}
assert.equal(projects.length,original.projects.length);
for(const [i,project] of projects.entries()){
 const {path,entry,...record}=project;
 assert.deepEqual(record,original.projects[i]);
 assert.equal(path,'examples/'+record.directory);
 assert.equal(entry,JSON.parse(await readFile(source+'/'+record.directory+'/hanlin.authoring.json','utf8')).entry);
}
const names=['expo-form-quiz','expo-reading-study','expo-study-dashboard','expo-lights-game'];
for(const name of names) {
 assert(projects.some(project=>project.directory===name&&project.engine==='expo'));
 assert.equal(input.filter(file=>file.path.startsWith('Scripts/MiniApps/Examples/'+name+'/')).length,10);
}
const after=await collectSDKSourceInputs(source,'Scripts/MiniApps/Examples');
assert.deepEqual(after,input);
const copiedIndex=JSON.parse(await readFile(destination+'/index.json','utf8'));
assert.deepEqual(copiedIndex,{schemaVersion:1,projects});
const result={scope:'original source collector and example copy helpers only',projects,input,output,inputUnchanged:true,newFiles:40,copiedProjectFiles:input.length-1,shippingSDK:'NOT_GENERATED',nativeAcceptance:'NOT_RUN'};
await writeFile(resultFile,JSON.stringify(result,null,2)+'\n');
console.log(JSON.stringify({projects:projects.length,newProjects:names.length,newFiles:40,copiedProjectFiles:input.length-1,inputUnchanged:true}));
