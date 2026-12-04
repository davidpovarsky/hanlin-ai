import {createRequire} from 'node:module';
import {readFileSync} from 'node:fs';
const [compiler,...files]=process.argv.slice(2);
const ts=createRequire(import.meta.url)(compiler);
const rows=files.map(file=>{
 const source=ts.createSourceFile(file,readFileSync(file,'utf8'),ts.ScriptTarget.ES2022,true,ts.ScriptKind.TS);
 const errors=source.parseDiagnostics.map(d=>({code:d.code,start:d.start,message:ts.flattenDiagnosticMessageText(d.messageText,'\n')}));
 return {file,errors};
});
console.log(JSON.stringify({compilerVersion:ts.version,scope:'TypeScript syntax only, not SDK or native typecheck',files:rows}));
if(rows.some(row=>row.errors.length))process.exitCode=1;
