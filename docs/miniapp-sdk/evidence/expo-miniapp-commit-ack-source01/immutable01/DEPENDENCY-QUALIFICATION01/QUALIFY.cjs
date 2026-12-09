const {createRequire} = require('node:module');
const path = require('node:path');
const r = createRequire(path.resolve('package.json'));
const ts = r('typescript');
const base64 = r('base64-js');
console.log(JSON.stringify({node:process.version,typescriptResolved:r.resolve('typescript'),aliasPackage:r('typescript/package.json'),reportedVersion:ts.version,base64Resolved:r.resolve('base64-js'),base64Package:r('base64-js/package.json'),exports:{transpileModule:typeof ts.transpileModule,fromByteArray:typeof base64.fromByteArray,toByteArray:typeof base64.toByteArray},loadedFiles:Object.keys(require.cache)}));
