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
const project=path.join(evidence,'project-01');
await fs.mkdir(project);
const original='// Original saved source remains unchanged during proposal analysis.\nexport const saved = "שמור";\n';
const source='import {StackLayout} from "@nativescript/core";\nconst layout = new StackLayout();\n// שלום 😀 e\u0301\r\nlayout.width = {unit:"dip",value:8};\r\nexport const tail = 42;\n';
for(const [name,content] of Object.entries({
 'script.json':{name:'Native values actual SDK acceptance',version:'1.0.0',hanlinRuntime:'hanlin-nativescript',entry:'bundle.js',runInApp:true},
 'package.json':{name:'native-values-actual-sdk-acceptance',version:'1.0.0',type:'module'},
 'hanlin.authoring.json':{schemaVersion:1,engine:'nativescript',entry:'index.ts'},
 'tsconfig.json':{compilerOptions:{strict:true},include:['index.ts']},
})) await fs.writeFile(path.join(project,name),JSON.stringify(content,null,2)+'\n');
await fs.writeFile(path.join(project,'index.ts'),original);
const request=(text,extra={})=>({projectRoot:project,engine:'nativescript',file:'index.ts',source:text,version:31,position:text.indexOf('layout.width')+2,includeVisualStructuredValues:true,...extra});
const result=await inspectMiniAppSource(request(source),{sdkRoot});
await fs.writeFile(path.join(evidence,'actual-sdk-opening.json'),JSON.stringify(result,null,2)+'\n');
const manifest=await fs.readFile(path.join(sdkRoot,'miniapp-sdk.json'));
const report={node:process.version,sdkZipSHA256:'324f990b8c122de4d60f8d0a70b882a71381839658e815e002e88fcd67ba0868',sdkManifestSHA256:hash(manifest),compiler:JSON.parse(manifest).engines.nativescript.typescript,sourceSHA256:hash(source),opening:result.visualNativeValues,diagnostics:result.diagnostics};
await fs.writeFile(path.join(evidence,'actual-sdk-probe.json'),JSON.stringify(report,null,2)+'\n');
assert.equal(await fs.readFile(path.join(project,'index.ts'),'utf8'),original);
console.log(JSON.stringify({status:result.visualNativeValues?.status,reason:result.visualNativeValues?.reasonCode,property:result.visualNativeValues?.property?.name,branches:result.visualNativeValues?.property?.branches.map(b=>({type:b.type,provenance:b.provenance,documentation:b.documentation,schema:b.schema})),opening:result.visualNativeValues?.property?.opening,diagnostics:result.diagnostics},null,2));
