'use strict';
const fs=require('node:fs'), vm=require('node:vm'), assert=require('node:assert/strict'), {performance}=require('node:perf_hooks');
const read=n=>fs.readFileSync(__dirname+'/'+n,'utf8');
const core=read('core.js'), adapter=read('prepare-widget.js'), bundle=read('ExpoWidgets.bundle'), interactions=read('HanlinExpoWidgetInteractions.js');
const source=`import {VStack,HStack,Text,Spacer,ProgressView} from '@expo/ui/swift-ui';
type Props = {label:string; value:number; rows:number};
export default function Widget(props:Props) {
  return <VStack spacing={4}><Text>{props.label}</Text><ProgressView value={props.value}/>{Array.from({length:props.rows},(_,i)=><HStack key={i}><Text>{'שלב '+(i+1)}</Text><Spacer/><Text>{String(i+1)}</Text></HStack>)}</VStack>;
}`;
const compiler=vm.createContext({console});
vm.runInContext(core,compiler,{timeout:5000}); vm.runInContext(adapter,compiler,{timeout:5000});
compiler.input={engine:'expo',format:'tsx',entry:'fixture.tsx',files:{'fixture.tsx':source},actions:[]};
const program=vm.runInContext('__hanlinCompileWidget(input)',compiler,{timeout:5000});
assert.equal(typeof program,'string');
function render(props){
  const c=vm.createContext({console,props,environment:{widgetFamily:'systemMedium',family:'systemMedium',timestamp:1800000000000},__scriptWidgetCheckExecution:()=>{}});
  vm.runInContext(bundle,c,{timeout:2000});vm.runInContext(interactions,c,{timeout:2000});
  vm.runInContext('__expoWidgetLayout = ('+program+')',c,{timeout:2000});
  return vm.runInContext('JSON.stringify(__expoWidgetRender(props,environment))',c,{timeout:2000});
}
function stats(xs){xs.sort((a,b)=>a-b);return {p50_ms:xs[Math.floor(xs.length/2)],p95_ms:xs[Math.ceil(xs.length*.95)-1]};}
const results=[];
for(const rows of [1,6,24]){
 const props={label:'בדיקות פיתוח',value:.78,rows};
 const first=render(props);assert(first.includes('בדיקות פיתוח'));assert(first.includes('שלב '+rows));
 const changed=render({...props,label:'עדכון',value:.91});assert(changed.includes('עדכון'));assert.notEqual(first,changed);
 const cold=[],parse=[];
 for(let i=0;i<30;i++){const t=performance.now();const v=render(props);cold.push(performance.now()-t);assert.equal(v,first);}
 for(let i=0;i<1000;i++){const t=performance.now();const x=JSON.parse(first);parse.push(performance.now()-t);assert(x);}
 fs.writeFileSync(__dirname+'/expo-tree-'+rows+'.json',first+'\n');
 results.push({rows,treeBytes:Buffer.byteLength(first),renderSamples:cold.length,parseSamples:parse.length,coldOriginalJS:stats(cold),preparedJSONParse:stats(parse)});
}
fs.writeFileSync(__dirname+'/expo-fixture.tsx',source);
fs.writeFileSync(__dirname+'/expo-compiled.js',program);
console.log(JSON.stringify({runtime:process.version,scope:'original pinned Hanlin compiler + Expo JS runtime in Node VM; trusted fixture, not Apple JavaScriptCore, SwiftUI, WidgetKit, app or network timing',results},null,2));
