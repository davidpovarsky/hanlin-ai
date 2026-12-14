'use strict';
// Experimental pure renderer only. Host owns authorization, installation identity,
// activity lifecycle, token routing and delivery. No provider calls or arbitrary JSX.
const {createElement: h} = require('react');
const {Voltra: V, renderLiveActivityToJson, renderLiveActivityToString, renderWidgetToString} = require('@use-voltra/ios-server');
const {brotliDecompressSync} = require('node:zlib');
const LIMIT = 4096;
const SYMBOLS = new Set(['sparkles','clock','timer','checkmark.circle','list.bullet','hammer','shippingbox','bus','book','calendar','chart.bar','hourglass']);
const REGIONS = ['lockScreen','expandedCenter','expandedLeading','expandedTrailing','expandedBottom','compactLeading','compactTrailing','minimal'];
const COLORS = new Set(['#1D4ED8','#60A5FA','#16A34A','#DC2626','#64748B']);
const STYLES = new Set(['body','headline','caption','title']);
function fail(reason){throw new TypeError(reason);}
function object(value, allowed, required=[]){
  if(!value || Object.getPrototypeOf(value)!==Object.prototype) fail('Expected plain JSON object');
  for(const key of Object.keys(value)) if(!allowed.includes(key)) fail('Unknown field: '+key);
  for(const key of required) if(!Object.hasOwn(value,key)) fail('Missing field: '+key);
}
function string(value, max){
  if(typeof value!=='string' || !value.length || Buffer.byteLength(value,'utf8')>max || /[\x00-\x1f\x7f-\x9f]/u.test(value)) fail('Invalid text');
  return value;
}
function int(value,min,max){if(!Number.isSafeInteger(value)||value<min||value>max)fail('Invalid integer');return value;}
function nowValue(now){return int(now,0,Math.floor(Number.MAX_SAFE_INTEGER/1000)-259200);}
function progress(value){return int(value,0,1000);}
function timer(value,now){return int(value,0,now+259200);}
function symbol(value){if(!SYMBOLS.has(value))fail('Unknown symbol');return value;}
function validateState(s,now){
  object(s,['revision','title','layout','subtitle','symbol','progressPermille','timerEndsAt','metrics'],['revision','title','layout']);
  int(s.revision,1,Number.MAX_SAFE_INTEGER);string(s.title,256);
  if(!['status','progress','countdown','metrics'].includes(s.layout))fail('Unknown layout');
  if(Object.hasOwn(s,'subtitle'))string(s.subtitle,384);
  if(Object.hasOwn(s,'symbol'))symbol(s.symbol);
  if(Object.hasOwn(s,'progressPermille'))progress(s.progressPermille);
  if(Object.hasOwn(s,'timerEndsAt'))timer(s.timerEndsAt,now);
  if(Object.hasOwn(s,'metrics')){
    if(!Array.isArray(s.metrics)||s.metrics.length<1||s.metrics.length>3)fail('Invalid metrics');
    for(const m of s.metrics){object(m,['label','value'],['label','value']);string(m.label,96);string(m.value,96);}
  }
  if(s.layout==='progress'&&!Object.hasOwn(s,'progressPermille'))fail('Missing progress');
  if(s.layout==='countdown'&&!Object.hasOwn(s,'timerEndsAt'))fail('Missing deadline');
  if(s.layout==='metrics'&&!Object.hasOwn(s,'metrics'))fail('Missing metrics');
  return s;
}
const fonts={body:15,headline:17,caption:12,title:24};
const txt=(value,style='body')=>h(V.Text,{style:{fontSize:fonts[style],fontWeight:style==='headline'||style==='title'?'600':'400'}},value);
const icon=(name)=>h(V.Symbol,{name});
const bar=(value,color)=>h(V.LinearProgressView,{value:value/1000,maximumValue:1,...(color?{progressColor:color}:{})});
const clock=(value,now)=>value<=now?txt('00:00','headline'):h(V.Timer,{startAtMs:now*1000,endAtMs:value*1000,direction:'down'});
const row=(children,spacing=6)=>h(V.HStack,{spacing},...children);
const col=(children,spacing=6)=>h(V.VStack,{alignment:'leading',spacing},...children);
function baseline(s,now){
  const compact=s.layout==='progress'?txt(Math.round(s.progressPermille/10)+'%','caption'):s.layout==='countdown'?clock(s.timerEndsAt,now):s.layout==='metrics'?txt(s.metrics[0].value,'caption'):txt(s.subtitle||s.title,'caption');
  const mark=()=>icon(s.symbol||'sparkles');
  const detail=[];
  if(s.subtitle)detail.push(txt(s.subtitle,'caption'));
  if(s.layout==='progress') detail.push(row([bar(s.progressPermille),txt(Math.round(s.progressPermille/10)+'%','headline')]));
  if(s.layout==='countdown') detail.push(clock(s.timerEndsAt,now));
  if(s.metrics) detail.push(row(s.metrics.map(m=>col([txt(m.label,'caption'),txt(m.value,'headline')],2))));
  return {
    lockScreen:col([row([mark(),txt(s.title,'headline')]),...detail]),
    expandedCenter:txt(s.title,'headline'),expandedLeading:mark(),expandedTrailing:compact,
    expandedBottom:col(detail.length?detail:[txt(s.title,'caption')]),
    compactLeading:mark(),compactTrailing:compact,minimal:mark()
  };
}
// Candidate data-only presentation extension: typed, no eval, no callbacks,
// no remote images, deep links, arbitrary components, raw props or modifiers.
function node(n,ctx,depth=0){
  if(depth>5 || ++ctx.count>48)fail('Presentation tree limit');
  if(!n || typeof n!=='object')fail('Invalid node');
  switch(n.type){
    case 'text':{
      object(n,['type','value','style'],['type','value']);
      if(n.style!==undefined&&!STYLES.has(n.style))fail('Unknown text style');
      return txt(string(n.value,256),n.style||'body');
    }
    case 'symbol':object(n,['type','name'],['type','name']);return icon(symbol(n.name));
    case 'progress':object(n,['type','permille','color'],['type','permille']);if(n.color!==undefined&&!COLORS.has(n.color))fail('Unknown color');return bar(progress(n.permille),n.color);
    case 'timer':object(n,['type','endUnixSeconds'],['type','endUnixSeconds']);return clock(timer(n.endUnixSeconds,ctx.now),ctx.now);
    case 'row':case 'column':{
      object(n,['type','children','spacing'],['type','children']);
      if(!Array.isArray(n.children)||n.children.length<1||n.children.length>8)fail('Invalid child count');
      const spacing=n.spacing===undefined?6:int(n.spacing,0,16);
      const children=n.children.map(x=>node(x,ctx,depth+1));
      return n.type==='row'?row(children,spacing):col(children,spacing);
    }
    case 'spacer':object(n,['type'],['type']);return h(V.Spacer,null);
    default:fail('Unknown component');
  }
}
function variants(input,now){
  nowValue(now);
  object(input,['state','presentation'],['state']);
  const s=validateState(input.state,now);
  const regions=baseline(s,now);
  if(Object.hasOwn(input,'presentation')){
    object(input.presentation,REGIONS);
    const ctx={count:0,now};
    for(const region of REGIONS)if(Object.hasOwn(input.presentation,region))regions[region]=node(input.presentation[region],ctx);
  }
  return {lockScreen:regions.lockScreen,island:{expanded:{center:regions.expandedCenter,leading:regions.expandedLeading,trailing:regions.expandedTrailing,bottom:regions.expandedBottom},compact:{leading:regions.compactLeading,trailing:regions.compactTrailing},minimal:regions.minimal}};
}
function byteSize(x){return Buffer.byteLength(JSON.stringify(x),'utf8');}
function assertEnvelopeBudget(envelope){if(byteSize(envelope)>LIMIT)fail('APNs envelope exceeds 4096 bytes');}
async function render(input,now){
  const v=variants(input,now);
  const raw=renderLiveActivityToJson(v);
  const uiJsonData=await renderLiveActivityToString(v);
  const packed=Buffer.from(uiJsonData,'base64');
  const unpacked=brotliDecompressSync(packed,{maxOutputLength:32768});
  // The pinned original iOS decoder allocates 8x compressed bytes. Refuse a
  // payload which that specific implementation cannot safely decode.
  if(unpacked.length>packed.length*8)fail('Pinned native decoder buffer bound');
  if(JSON.stringify(raw)!==unpacked.toString('utf8'))fail('Renderer roundtrip mismatch');
  const contentState={uiJsonData};
  if(byteSize(contentState)>LIMIT)fail('Content state exceeds 4096 bytes');
  return {contentState,rawBytes:unpacked.length,compressedBytes:packed.length,contentStateBytes:byteSize(contentState)};
}
// Separate widget fixture; no HTTP endpoint and no scheduling.
function renderWidget(state,now){
  nowValue(now);validateState(state,now);
  return renderWidgetToString({systemSmall:baseline(state,now).lockScreen});
}
module.exports={render,renderWidget,assertEnvelopeBudget,byteSize};
