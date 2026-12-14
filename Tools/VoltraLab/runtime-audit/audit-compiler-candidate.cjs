'use strict';
const fs=require('node:fs'),vm=require('node:vm'),assert=require('node:assert/strict'),{performance}=require('node:perf_hooks');
const read=n=>fs.readFileSync(__dirname+'/'+n,'utf8');
const original=read('prepare-widget.js');
const old="return transformScriptWidget(wrapped, {\n      presets:";
assert.equal(original.split(old).length,2);
const candidate=original.replace(old,"return transformScriptWidget(wrapped, {\n      filename: input.entry,\n      presets:");
let deadline=performance.now()+5000;
const context=vm.createContext({console,__scriptWidgetBeginCompile:()=>{deadline=performance.now()+5000;},__scriptWidgetCompileActive:()=>performance.now()<deadline});
vm.runInContext(read('core.js'),context,{timeout:5000});vm.runInContext(candidate,context,{timeout:5000});
const tests=[];
for(const [id,format] of [['legacy-tsx','tsx'],['module-tsx','tsx'],['legacy-jsx','jsx']]){
 const source=read('scriptwidget-'+id+'.'+format),entry='fixture.'+format;
 context.input={engine:'scriptwidget',format,entry,files:{[entry]:source},actions:[],sourceByteLimit:4096};
 const output=vm.runInContext('__hanlinCompileWidget(input)',context,{timeout:5000});
 assert(output.includes('$render')&&output.includes('$main')&&output.includes('__scriptWidgetCheckExecution'));
 tests.push({id,status:'PASS',compiledBytes:Buffer.byteLength(output)});
}
console.log(JSON.stringify({scope:'lab-only one-line candidate on pinned original compiler, original source unchanged; native execution NOT_RUN',change:'filename: input.entry in legacy ScriptWidget wrapped transform',tests},null,2));
