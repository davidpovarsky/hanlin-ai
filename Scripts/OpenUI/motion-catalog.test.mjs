import test, { after } from 'node:test';
import assert from 'node:assert/strict';
import { build } from 'esbuild';
import { writeFile, unlink } from 'node:fs/promises';
import { NativeRuntime } from './native-runtime.mjs';

const output = new URL('./.motion-test.generated.mjs', import.meta.url);
const { outputFiles } = await build({ entryPoints: [new URL('./catalogs.jsx', import.meta.url).pathname],
  bundle: true, write: false, platform: 'node', format: 'esm', packages: 'external', jsx: 'automatic' });
await writeFile(output, outputFiles[0].contents);
const { motionLibrary, motionNames, nativeComponentNames, openuiLibrary, torahLibrary } = await import(output.href);
after(() => unlink(output));
const nodes = tree => !tree || typeof tree !== 'object' ? []
  : [...(tree.typeName ? [tree] : []), ...Object.values(tree).flatMap(nodes)];
const settle = async () => { await new Promise(r => setImmediate(r)); await new Promise(r => setImmediate(r)); };
function mount(program, complete = true, state = {}) {
 const h = { tree:undefined, state:{}, errors:[], calls:[], events:[] };
 h.runtime = new NativeRuntime({library:motionLibrary, policy:'localPreview', allowsPreviewAction:true,
  toolProvider:{callTool:async(...args)=>{h.calls.push(args); return null}},
  onTree:tree=>h.tree=tree, onState:state=>h.state=state, onError:e=>h.errors.push(e), onAction:e=>h.events.push(e)});
 h.runtime.update(program, complete, state);
 h.find = name => nodes(h.tree).find(n=>n.typeName === name);
 return h;
}

test('native-only catalog preserves the original catalog and admits exactly native names plus 11 source-backed components', () => {
 assert.equal(Object.keys(openuiLibrary.components).length,82);
 assert.ok(torahLibrary.components.SourceQuote);
 assert.deepEqual([...motionNames].sort(),[
  'MotionNumber','MotionGauge','MotionTicker','MotionBars','MotionLine','MotionRating','MotionCheck',
  'MotionBoard','MotionMorphText','MotionDownload','MotionFan'].sort());
 assert.deepEqual(Object.keys(motionLibrary.components).sort(),[...nativeComponentNames,'Icon',...motionNames].sort());
 assert.ok(!openuiLibrary.components.MotionNumber);
 assert.ok(!motionLibrary.components.VisualCardBlock);
});

const program = [
 '$rating = 3', '$total = 42', '$spread = false', '$progress = null',
 'n = MotionNumber($total,"Revenue",1)',
 'g = MotionGauge(0.65,"65%")',
 't = MotionTicker(32.1,"$",2)',
 'b = MotionBars([10,23,18,32],"Bars")',
 'l = MotionLine([1,4,2,6],"Trend")',
 'r = MotionRating("rating",5,3,$rating)',
 'c = MotionCheck($rating == 5,"Finished")',
 'board = MotionBoard("READY")',
 'm = MotionMorphText(["First","Second"],0)',
 'd = MotionDownload("Run example",$progress,@Set($progress,1))',
 'f = MotionFan([{title:"A",value:"42"},{title:"B",value:"18"}],$spread)',
 'root = Stack([Card([CardHeader("Metrics"),n,g,t,b,l]),Card([r,c,board,m,d,f])])'
].join('\n');

test('all eleven source-backed types survive upstream parsing and nested native projection', async () => {
 const h = mount(program);
 try {
  await settle();
  assert.deepEqual(h.errors,[]);
  for(const name of motionNames) assert.ok(h.find(name),name);
  assert.equal(h.find('MotionGauge').props.value,0.65);
  assert.equal(h.find('MotionNumber').props.value,42);
  assert.equal(h.find('MotionRating').props.currentValue,3);
  assert.deepEqual(h.find('MotionFan').props.items,[{title:'A',value:'42'},{title:'B',value:'18'}]);
 } finally {h.runtime.dispose()}
});

test('real field binding and canonical action update the original shared store', async () => {
 const h = mount(program);
 try {
  await settle();
  h.runtime.setField(h.find('MotionRating').id,5); await settle();
  assert.equal(h.state.$rating,5);
  assert.equal(h.find('MotionCheck').props.checked,true);
  await h.runtime.act(h.find('MotionDownload').id); await settle();
  assert.equal(h.state.$progress,1);
  assert.equal(h.find('MotionDownload').props.progress,1);
  assert.deepEqual(h.calls,[]);
 } finally {h.runtime.dispose()}
});

test('streaming controls disabled; local preview rejects external action and cannot call tools', async () => {
 const streaming = mount(program,false);
 try { assert.equal(streaming.find('MotionRating').enabled,false); assert.equal(streaming.find('MotionDownload').enabled,false); }
 finally {streaming.runtime.dispose()}
 const h = mount('$progress = null\nd = MotionDownload("Open",$progress,@OpenUrl("https://example.invalid"))\nroot = Stack([d])');
 try {
  await settle();
  assert.ok(h.find('MotionDownload'),JSON.stringify({tree:h.tree,errors:h.errors}));
  assert.equal(h.find('MotionDownload').enabled,false);
  await h.runtime.act(h.find('MotionDownload').id);
  assert.deepEqual(h.calls,[]);assert.deepEqual(h.events,[]);
 } finally {h.runtime.dispose()}
});
