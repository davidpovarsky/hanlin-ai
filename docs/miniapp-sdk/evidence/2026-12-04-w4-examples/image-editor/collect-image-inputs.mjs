import assert from 'node:assert/strict';
import {readFile,writeFile} from 'node:fs/promises';
import {pathToFileURL} from 'node:url';
const [root,out]=process.argv.slice(2);
const {collectSDKSourceInputs}=await import(pathToFileURL(root+'/Scripts/MiniApps/stage-sdk.mjs'));
const prefix='Scripts/MiniApps/Examples/nativescript-image-drawing';
const files=await collectSDKSourceInputs(root+'/'+prefix,prefix);
assert.equal(files.length,9);
for(const file of ['model.ts','storage.ts','drawing.ts','index.ts','script.json','package.json','hanlin.authoring.json','tsconfig.json','README.md'])
 assert(files.some(entry=>entry.path===prefix+'/'+file));
const index=JSON.parse(await readFile(root+'/Scripts/MiniApps/Examples/index.json','utf8'));
assert.equal(index.projects.filter(project=>project.directory==='nativescript-image-drawing').length,1);
const result={scope:'Original source collector on the changed image project only; no stageSDK or copy/new index',files,originalIndexProjects:index.projects.length};
await writeFile(out,JSON.stringify(result,null,2)+'\n');
console.log(JSON.stringify({files:files.length,originalIndexProjects:index.projects.length}));
