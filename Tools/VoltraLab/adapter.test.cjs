'use strict';
const test=require('node:test'),assert=require('node:assert/strict');
const {brotliDecompressSync}=require('node:zlib');
const {assertEnvelopeBudget,byteSize}=require('./adapter.cjs');
const {render,renderWidget}=require('./lab-renderer.cjs');
const now=1800000000;
const base={revision:1,title:'בדיקות פיתוח',layout:'progress',progressPermille:780,metrics:[{label:'עברו',value:'156/200'}],symbol:'hammer'};
const unpack=r=>JSON.parse(brotliDecompressSync(Buffer.from(r.contentState.uiJsonData,'base64')).toString('utf8'));
test('original renderer produces all eight native regions and Hebrew text',async()=>{
 const r=await render({state:base},now),p=unpack(r);
 for(const k of ['ls','isl_exp_c','isl_exp_l','isl_exp_t','isl_exp_b','isl_cmp_l','isl_cmp_t','isl_min'])assert.ok(p[k],k);
 assert.ok(JSON.stringify(p).includes('בדיקות פיתוח'));
 assert.ok(JSON.stringify(p).includes('156/200'));
 assert.ok(JSON.stringify(p).includes('78%'));
 assert.ok(r.contentStateBytes<4096);
});
test('all four existing Hanlin layouts render without changing their schema',async()=>{
 for(const s of [base,{revision:2,title:'טיימר',layout:'countdown',timerEndsAt:now+900},{revision:3,title:'הושלם',layout:'status',symbol:'checkmark.circle'},{revision:4,title:'מדדים',layout:'metrics',metrics:[{label:'א',value:'1'}]}])assert.ok(unpack(await render({state:s},now)).ls);
});
test('native timer translates Unix seconds to milliseconds',async()=>{
 const p=JSON.stringify(unpack(await render({state:{revision:2,title:'טיימר',layout:'countdown',timerEndsAt:now+900}},now)));
 assert.ok(p.includes(String((now+900)*1000)));
});
test('expired timer displays zero and does not run backwards',async()=>{
 const p=JSON.stringify(unpack(await render({state:{revision:2,title:'טיימר',layout:'countdown',timerEndsAt:now-1}},now)));
 assert.ok(p.includes('00:00'));
});
test('custom presentation composes a real native component tree',async()=>{
 const p=unpack(await render({state:base,presentation:{lockScreen:{type:'column',spacing:8,children:[{type:'text',value:'עיצוב מותאם',style:'title'},{type:'row',children:[{type:'symbol',name:'hammer'},{type:'progress',permille:780,color:'#16A34A'}]}]}}},now));
 assert.ok(JSON.stringify(p.ls).includes('עיצוב מותאם')||JSON.stringify(p).includes('עיצוב מותאם'));
 assert.ok(p.isl_min);
});
test('rejects arbitrary components, raw props and code-like nodes',async()=>{
 for(const n of [{type:'script',code:'x'},{type:'text',value:'ok',onPress:'x'},{type:'link',url:'https://example.com'},{type:'progress',permille:1,color:'red'}])await assert.rejects(render({state:base,presentation:{lockScreen:n}},now),TypeError);
});
test('rejects unknown region and state fields',async()=>{
 await assert.rejects(render({state:{...base,unexpected:1}},now),TypeError);
 await assert.rejects(render({state:base,presentation:{bogus:{type:'text',value:'x'}}},now),TypeError);
});
test('rejects invalid existing state values',async()=>{
 for(const s of [{...base,revision:0},{...base,progressPermille:1001},{...base,title:'א'.repeat(129)},{...base,symbol:'other'},{revision:1,title:'x',layout:'countdown',timerEndsAt:now+259201},{revision:1,title:'x',layout:'metrics',metrics:[]}])await assert.rejects(render({state:s},now),TypeError);
});
test('bounded depth and aggregate node count',async()=>{
 let deep={type:'text',value:'x'};
 for(let i=0;i<7;i++)deep={type:'column',children:[deep]};
 await assert.rejects(render({state:base,presentation:{lockScreen:deep}},now),/tree limit/);
 const large={type:'column',children:Array.from({length:8},()=>({type:'row',children:Array.from({length:8},()=>({type:'text',value:'x'}))}))};
 await assert.rejects(render({state:base,presentation:{lockScreen:large}},now),/tree limit/);
});
test('bounded complete APNs fixture, not only compressed bytes',async()=>{
 const r=await render({state:base},now);
 for(const event of ['start','update','end']){
  const aps={event,timestamp:now,'content-state':r.contentState};
  if(event==='start')Object.assign(aps,{'attributes-type':'VoltraAttributes',attributes:{name:'lab-fixture'},alert:{title:base.title,body:'Live Activity'}});
  if(event==='end')aps['dismissal-date']=now;
  assertEnvelopeBudget({aps});
 }
 assert.throws(()=>assertEnvelopeBudget({aps:{extra:'x'.repeat(4096)}}),/4096/);
});
test('server-driven home screen fixture via upstream widget renderer',()=>{
 const raw=JSON.parse(renderWidget(base,now));
 assert.ok(raw.systemSmall);
 assert.ok(JSON.stringify(raw).includes('בדיקות פיתוח'));
});
test('sizes are UTF-8 and native compressed buffer limit is respected',async()=>{
 assert.equal(byteSize({x:'א'}),10);
 const r=await render({state:base},now);
 assert.ok(r.rawBytes<=r.compressedBytes*8);
});

test('requires an explicit canonical host validator',()=>{
 const {createRenderer}=require('./adapter.cjs');
 for(const options of [undefined,{}, {validateState:null}])assert.throws(()=>createRenderer(options),/Canonical host state validator/);
 assert.equal(require('./adapter.cjs').render,undefined);
});
test('canonical deadline window includes its exact past boundary',async()=>{
 const s={revision:1,title:'טיימר',layout:'countdown'};
 assert.ok(unpack(await render({state:{...s,timerEndsAt:now-259200}},now)).ls);
 await assert.rejects(render({state:{...s,timerEndsAt:now-259201}},now),/timestamp/);
});
test('canonical Unicode validation rejects malformed UTF-16 and keeps emoji',async()=>{
 for(const title of ['\ud800','\udfff','ok\ud800']){
  await assert.rejects(render({state:{...base,title}},now),/display text/);
 }
 assert.ok(JSON.stringify(unpack(await render({state:{...base,title:'שלום 🌍'}},now))).includes('🌍'));
});
test('canonical clock and nested fields are used for widgets too',()=>{
 assert.throws(()=>renderWidget(base,0),/server time/);
 assert.throws(()=>renderWidget({...base,metrics:[{label:'\ud800',value:'1'}]},now),/display text/);
});
test('custom presentation text also rejects malformed Unicode',async()=>{
 await assert.rejects(render({state:base,presentation:{lockScreen:{type:'text',value:'\ud800'}}},now),/Invalid text/);
});
test('canonical source and interpreter failures have no local fallback',()=>{
 const {createCanonicalValidator}=require('./canonical-state.cjs');
 assert.throws(()=>createCanonicalValidator(),/source root/);
 assert.throws(()=>createCanonicalValidator('/missing/itorah-push-canonical-source'),/pinned revision/);
 const unavailable=createCanonicalValidator(process.env.ITORAH_PUSH_ROOT,{python:'/missing/python'});
 assert.throws(()=>unavailable(base,now),/could not run/);
});
test('transport rejects non-JSON state without dropping fields',async()=>{
 await assert.rejects(render({state:{...base,extra:undefined}},now),/finite JSON/);
 await assert.rejects(render({state:{...base,progressPermille:NaN}},now),/finite JSON/);
});
test('canonical validation returns a detached state snapshot',()=>{
 const {createCanonicalValidator}=require('./canonical-state.cjs');
 const validate=createCanonicalValidator(process.env.ITORAH_PUSH_ROOT);
 const input={...base,metrics:[{label:'עברו',value:'1'}]};
 const accepted=validate(input,now);
 input.metrics[0].value='changed';
 assert.equal(accepted.metrics[0].value,'1');
});

test('canonical checkout drift is rejected before validator invocation',()=>{
 const {createCanonicalValidator}=require('./canonical-state.cjs');
 const {mkdtempSync,mkdirSync,copyFileSync,appendFileSync,existsSync,rmSync}=require('node:fs');
 const {tmpdir}=require('node:os'),{join}=require('node:path');
 const root=mkdtempSync(join(tmpdir(),'voltra-canonical-drift-'));
 try {
  mkdirSync(join(root,'server'));
  for(const name of Object.keys(require('./canonical-validator.lock.json').sources)) {
   copyFileSync(join(process.env.ITORAH_PUSH_ROOT,name),join(root,name));
  }
  const validate=createCanonicalValidator(root);
  assert.equal(validate(base,now).title,base.title);
  const marker=join(root,'unexpected-import');
  appendFileSync(join(root,'server/agent_live_activity.py'),
   '\nwith open('+JSON.stringify(marker)+', "w") as marker:\n    marker.write("unexpected import")\n');
  assert.throws(()=>validate(base,now),/differs from the pinned revision/);
  assert.equal(existsSync(marker),false,'changed validator must not be imported');
 } finally {
  rmSync(root,{recursive:true,force:true});
 }
});
