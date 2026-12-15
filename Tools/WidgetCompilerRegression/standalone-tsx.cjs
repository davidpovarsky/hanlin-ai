'use strict';
// Regression runner for the original Hanlin install-time Babel adapter.
// Uses only fictional local fixtures and a small element recording stub.
// No device runtime, app installation, network or provider calls.
const fs = require('node:fs');
const vm = require('node:vm');
const assert = require('node:assert/strict');
const { performance } = require('node:perf_hooks');
const path = require('node:path');
const original = fs.readFileSync(process.argv[2], 'utf8');
const candidate = fs.readFileSync(process.argv[3], 'utf8');
const core = fs.readFileSync(process.argv[4], 'utf8');
const cases = [
 ['legacy-typed-text', 'tsx', 'native/text.tsx', "const title:string='שלום'; $render(<text>{title}</text>);", true],
 ['legacy-typed-loop', 'tsx', 'widgets/progress.tsx', "const values:number[]=[1,2,3]; $render(<vstack>{values.map(v=><text>{v}</text>)}</vstack>);", true],
 ['legacy-typed-component', 'tsx', 'nested/card.tsx', "type P={title:string}; function Card(p:P){ return <text>{p.title}</text>; } $render(<Card title='בדיקות'/>);", true],
 ['legacy-typed-conditional', 'tsx', 'widget.tsx', "const show:boolean=true; $render(<text>{show?'פעיל':'סגור'}</text>);", true],
 ['legacy-jsx-control', 'jsx', 'widget.jsx', "const title='שלום'; $render(<text>{title}</text>);", false],
 ['legacy-js-control', 'javascript', 'widget.js', "const title='שלום'; $render(ScriptWidget.createElement('text',{},title));", false],
 ['module-tsx-control', 'tsx', 'native/widget.tsx', "export default function render(){const title:string='שלום'; $render(<text>{title}</text>);}", false],
 ['module-jsx-control', 'jsx', 'native/widget.jsx', "export default function render(){ $render(<text>שלום</text>); }", false],
 ['module-with-import', 'tsx', 'native/widget.tsx', "import {title} from './text'; export default function render(){ $render(<text>{title}</text>); }", false, {'native/text.ts':"export const title:string='שלום';"}],
 ['legacy-typed-handler', 'tsx', 'widget.tsx', "let count:number=1; function increment(){ count += 1; $render(<text>{count}</text>); } $render(<text>{count}</text>);", true, {}, [{id:'increment',handler:'increment'}]]
];
function compile(adapter,input){
 let deadline=performance.now()+5000;
 const c=vm.createContext({console,__scriptWidgetBeginCompile:()=>{deadline=performance.now()+5000;},__scriptWidgetCompileActive:()=>performance.now()<deadline});
 vm.runInContext(core,c,{timeout:5000});
 vm.runInContext(adapter,c,{timeout:5000});
 c.input=input;
 try {return {ok:true,program:vm.runInContext('__hanlinCompileWidget(input)',c,{timeout:5000})};}
 catch(e){return {ok:false,message:String(e.message)};}
}
async function evaluate(program, action){
 let tree, errors=[];
 const createElement=(tag,props,...children)=> typeof tag==='function'?tag({...props,children}):{tag,props:props||{},children};
 const c=vm.createContext({console,ScriptWidget:{createElement,Fragment:'Fragment'},__scriptWidgetCheckExecution:()=>{},__hanlinAction:action||null,__hanlinActionOnly:false,__hanlinEvent:{},$render:n=>{tree=n;},$error:e=>errors.push(e)});
 vm.runInContext(program,c,{timeout:2000});
 await vm.runInContext('$main()',c,{timeout:2000});
 assert.equal(errors.length,0,errors.join(';'));
 assert(tree);
 return JSON.parse(JSON.stringify(tree));
}
(async()=>{
 const results=[];
 for(const [id,format,entry,source,broken,other={},actions=[]] of cases){
  const input={engine:'scriptwidget',format,entry,files:{[entry]:source,...other},actions,sourceByteLimit:4096};
  const before=compile(original,input),after=compile(candidate,input);
  assert.equal(before.ok,!broken,id+' baseline');
  if(broken) assert.match(before.message,/requires a filename/);
  assert(after.ok,id+': '+after.message);
  assert(after.program.includes('__scriptWidgetCheckExecution'),id);
  const sameBytes=before.ok ? before.program===after.program : null;
  if(before.ok) assert(sameBytes,id+' changed unaffected compiled output');
  const tree=await evaluate(after.program,actions[0]?.id);
  const result=JSON.stringify(tree);
  assert(result.includes('text'),id);
  if(id==='legacy-typed-loop')assert.deepEqual(tree.children.flat().map(x=>x.children[0]),[1,2,3]);
  else if(id==='legacy-typed-handler')assert.equal(tree.children[0],2);
  else if(id==='legacy-typed-component')assert(result.includes('בדיקות'));
  else if(id==='legacy-typed-conditional')assert(result.includes('פעיל'));
  else assert(result.includes('שלום'));
  if(before.ok)assert.deepEqual(await evaluate(before.program,actions[0]?.id),tree);
  results.push({id,baseline:before.ok?'PASS':'FAIL_FILENAME',candidate:'PASS',unchangedOutput:sameBytes,recordedTree:tree});
 }
 console.log(JSON.stringify({scope:'original pinned Babel adapter on Node, fixture element stub; not native runtime or OS',runtime:process.version,baselineFailures:results.filter(x=>x.baseline!=='PASS').length,candidatePass:results.length,unchangedOutput:results.filter(x=>x.unchangedOutput).length,results},null,2));
})().catch(e=>{console.error(e.message);process.exitCode=1;});
