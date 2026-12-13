import test from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {motionLibrary,motionV2Library} from './.catalogs.generated.mjs';
import {NativeRuntime} from './native-runtime.mjs';
const nodes=x=>x && typeof x==='object'?[...(x.typeName?[x]:[]),...Object.values(x).flatMap(nodes)]:[];
test('v1 preserved; v2 original study answer parses and reacts with real source data',async()=>{
 assert.equal(Object.keys(motionLibrary.components).length,73);
 assert.deepEqual(Object.keys(motionV2Library.components).filter(n=>!motionLibrary.components[n]).sort(),
  ['MotionParallaxPhotos','MotionProgressRing','MotionStudyCard']);
 const blocks=JSON.parse(readFileSync(new URL('./fixtures/motion-v2-study.json',import.meta.url),'utf8')).map(program=>[null,program]);
 assert.equal(blocks.length,3);
 let tree,errors=[],state={},calls=0;
 for(const [,program] of blocks){
  const runtime=new NativeRuntime({library:motionV2Library,policy:'localPreview',onTree:t=>tree=t,onState:s=>state=s,onError:e=>errors.push(e),onAction:()=>calls++,toolProvider:{callTool:async()=>{calls++;throw Error('unexpected')}}});
  runtime.update(program.split('\n').map(x=>x.trim()).join('\n'),true,{});
  const list=nodes(tree);assert.ok(list.length);
  const carousel=list.find(n=>n.typeName==='MotionParallaxPhotos');
  if(carousel){assert.equal(carousel.props.items.length,4);assert.equal(carousel.props.style,'layered');assert.ok(carousel.props.items.every(x=>x.src.startsWith('https://')))}
  const ring=list.find(n=>n.typeName==='MotionProgressRing');if(ring)assert.equal(ring.props.value,0.71);
  const cards=list.filter(n=>n.typeName==='MotionStudyCard');
  if(cards.length){assert.equal(cards.length,2);assert.equal(cards[0].props.currentValue,false);runtime.setField(cards[0].id,true);await new Promise(r=>setImmediate(r));assert.equal(state.$venus,true);assert.equal(nodes(tree).find(n=>n.typeName==='MotionStudyCard').props.currentValue,true)}
  runtime.dispose();
 }
 assert.deepEqual(errors,[]);assert.equal(calls,0);
});
