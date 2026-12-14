'use strict';
const fs=require('node:fs'),vm=require('node:vm'),assert=require('node:assert/strict'),z=require('node:zlib'),{performance}=require('node:perf_hooks');
const read=n=>fs.readFileSync(__dirname+'/'+n,'utf8');
let deadline=performance.now()+5000;
const compiler=vm.createContext({console,__scriptWidgetBeginCompile:()=>{deadline=performance.now()+5000;},__scriptWidgetCompileActive:()=>performance.now()<deadline});
vm.runInContext(read('core.js'),compiler,{timeout:5000});vm.runInContext(read('prepare-widget.js'),compiler,{timeout:5000});
const jsx="const rows=[1,2,3,4,5,6];\nconst title='בדיקות פיתוח';\n$render(<vstack><text>{title}</text>{rows.map(i=><hstack><text>{'שלב '+i}</text><spacer/><text>{i}</text></hstack>)}</vstack>);";
const tsx=jsx.replace('const rows=','const rows:number[]=').replace('const title=','const title:string=');
const scriptwidget=[];
for(const [id,format,source] of [['legacy-tsx','tsx',tsx],['module-tsx','tsx','export default function render(){\n'+tsx+'\n}'],['legacy-jsx','jsx',jsx]]){
 const entry='fixture.'+format;compiler.input={engine:'scriptwidget',format,entry,files:{[entry]:source},actions:[],sourceByteLimit:4096};
 fs.writeFileSync(__dirname+'/scriptwidget-'+id+'.'+format,source);
 try{const compiled=vm.runInContext('__hanlinCompileWidget(input)',compiler,{timeout:5000});
 assert(typeof compiled==='string'&&compiled.includes('$render')&&compiled.includes('$main')&&compiled.includes('__scriptWidgetCheckExecution'));
 fs.writeFileSync(__dirname+'/scriptwidget-'+id+'-compiled.js',compiled);
 scriptwidget.push({id,compile:'PASS',sourceBytes:Buffer.byteLength(source),compiledBytes:Buffer.byteLength(compiled)});
 }catch(e){scriptwidget.push({id,compile:'FAIL',message:String(e.message).slice(0,500)});}
}
const results=[];
for(const rows of [1,6,24]){
 const raw=Buffer.from(read('expo-tree-'+rows+'.json').trim());
 for(const [codec,encode,decode] of [
 ['deflate-raw',x=>z.deflateRawSync(x,{level:9}),x=>z.inflateRawSync(x)],
 ['brotli-q2',x=>z.brotliCompressSync(x,{params:{[z.constants.BROTLI_PARAM_QUALITY]:2}}),x=>z.brotliDecompressSync(x)]
 ]){
 const packed=encode(raw);assert(decode(packed).equals(raw));
 const state={codec,ui:packed.toString('base64')};
 const envelope={aps:{timestamp:1800000000,event:'start','attributes-type':'HanlinAuditExample','attributes':{id:'00000000-0000-4000-8000-000000000001'},'content-state':state,alert:{title:'בדיקות פיתוח',body:'נתוני דוגמה'}}};
 results.push({rows,rawBytes:raw.length,codec,compressedBytes:packed.length,stateBytes:Buffer.byteLength(JSON.stringify(state)),syntheticEnvelopeBytes:Buffer.byteLength(JSON.stringify(envelope)),roundTrip:true,voltraPinned8xCompatible:codec==='brotli-q2'?raw.length<=packed.length*8:null});
 }
}
console.log(JSON.stringify({scope:'offline original ScriptWidget compilation only; generic compression of exact Expo tree, not Lykta codec, actual Voltra wire or APNs delivery',scriptwidget,results},null,2));
