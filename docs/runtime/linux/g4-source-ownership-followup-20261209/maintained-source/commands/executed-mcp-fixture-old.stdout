import test from 'node:test';
import assert from 'node:assert/strict';
import {spawn} from 'node:child_process';
import {once} from 'node:events';
import {promises as fs} from 'node:fs';
import {randomUUID} from 'node:crypto';
import {fileURLToPath} from 'node:url';
import path from 'node:path';
import os from 'node:os';
import {MCPLineFrames} from '../mcp-framing.mjs';
import '../fetch-compatibility.mjs';

// These tests establish the actual original Host ordering primitive. They do
// not execute the Swift Client/Transport and must not be reported as native proof.
const timeout = (promise, label, milliseconds=10000) => {
  let timer;
  return Promise.race([promise,new Promise((_,reject)=>{
    timer=setTimeout(()=>reject(new Error(label)),milliseconds);
  })]).finally(()=>clearTimeout(timer));
};

class Mailbox {
  messages=[];
  waiters=[];
  failure;
  fail(error) {
    this.failure=error;
    for(const waiter of this.waiters)waiter.reject(error);
    this.waiters=[];
  }
  push(message) {
    this.messages.push(message);
    for(const waiter of [...this.waiters]) {
      if(waiter.predicate(message)) {
        this.waiters.splice(this.waiters.indexOf(waiter),1);
        waiter.resolve(message);
      }
    }
  }
  async matching(predicate,label) {
    const existing=this.messages.find(predicate);
    if(existing)return existing;
    if(this.failure)throw this.failure;
    let waiter;
    const pending=new Promise((resolve,reject)=>{waiter={predicate,resolve,reject};this.waiters.push(waiter);});
    try{return await timeout(pending,label);}
    finally{const index=this.waiters.indexOf(waiter);if(index>=0)this.waiters.splice(index,1);}
  }
}

const preloadSource=String.raw`
import {promises as fs} from 'node:fs';
import path from 'node:path';
import {isMainThread} from 'node:worker_threads';
if(isMainThread&&process.send) {
  const {root,ready}=JSON.parse(await fs.readFile(new URL('./fixture-config.json',import.meta.url),'utf8'));
  const writeFile=fs.writeFile,rename=fs.rename,holds=new Map();
  const emit=message=>process.send?.(message);
  process.on('message',message=>{
    if(message?.type==='hold') {
      let release;
      const promise=new Promise(resolve=>release=resolve);
      holds.set(path.join(root,'jobs','node',message.executionID,'stdout.log'),{promise,release,id:message.executionID});
      emit({type:'armed',executionID:message.executionID});
    } else if(message?.type==='release') {
      const gate=holds.get(path.join(root,'jobs','node',message.executionID,'stdout.log'));
      gate?.release();
    } else if(message?.type==='release-all'||message?.type==='restore') {
      for(const gate of holds.values())gate.release();
      if(message.type==='restore') {
        fs.writeFile=writeFile;fs.rename=rename;
        emit({type:'restored'});
      }
    }
  });
  fs.writeFile=async function(file,...args) {
    const gate=holds.get(String(file));
    if(gate) {
      emit({type:'held-before-stdin',executionID:gate.id});
      await gate.promise;
      holds.delete(String(file));
    }
    // Never replace a filesystem result. Delay only this owned operation, then
    // call the original implementation with its original arguments.
    const result=await writeFile.call(this,file,...args);
    return result;
  };
  fs.rename=async function(source,destination,...args) {
    let header;
    if(String(destination).startsWith(path.join(root,'jobs','node')+path.sep)
       &&path.basename(String(destination))==='job.json') {
      header=JSON.parse(await fs.readFile(source,'utf8'));
    }
    const result=await rename.call(this,source,destination,...args);
    if(String(destination)===ready)emit({type:'host-ready',value:JSON.parse(await fs.readFile(ready,'utf8'))});
    // Observe the real atomic publication. No status, ACK or stream is fabricated.
    if(header&&['completed','failed','cancelled','interrupted'].includes(header.state))
      emit({type:'terminal-published',executionID:header.executionID,header});
    return result;
  };
}
`;

const serverSource=String.raw`
import {createInterface} from 'node:readline';
import {appendFileSync} from 'node:fs';
import path from 'node:path';
import {fileURLToPath} from 'node:url';
const directory=path.dirname(fileURLToPath(import.meta.url));
const output=value=>process.stdout.write(JSON.stringify(value)+'\n');
createInterface({input:process.stdin}).on('line',line=>{
  const frame=JSON.parse(line);
  appendFileSync(path.join(directory,'requests.ndjson'),JSON.stringify(frame)+'\n');
  output({jsonrpc:'2.0',method:'notifications/fixture-observed',params:{frame}});
  if(!Object.hasOwn(frame,'id'))return;
  const result=frame.method==='initialize'
    ?{protocolVersion:frame.params.protocolVersion,capabilities:{tools:{}},serverInfo:{name:'original-ordering-fixture',version:'1'}}
    :{content:[{type:'text',text:frame.params?.arguments?.label??'echo'}]};
  output({jsonrpc:'2.0',id:frame.id,result});
});
`;

async function fixture(t,label) {
  const root=await fs.mkdtemp(path.join(os.tmpdir(),'hanlin-mcp-ordering-'));
  const serverID=randomUUID(),token=randomUUID(),ready=path.join(root,'ready.json');
  const packageRoot=path.join(root,'packages','mcp',serverID),entryPoint=path.join(packageRoot,'server.mjs');
  await fs.mkdir(packageRoot,{recursive:true});
  await fs.writeFile(path.join(packageRoot,'package.json'),JSON.stringify({name:'original-ordering-fixture',version:'1.0.0',type:'module'}));
  await fs.writeFile(entryPoint,serverSource);
  const preload=path.join(root,'ordering-preload.mjs');
  await fs.writeFile(preload,preloadSource);
  await fs.writeFile(path.join(root,'fixture-config.json'),JSON.stringify({root,ready}));

  const ipc=new Mailbox(),frames=new Mailbox(),http=[],jobs=new Set();
  const child=spawn(process.execPath,['--jitless','--import',preload,
    fileURLToPath(new URL('../host.mjs',import.meta.url)),root,ready,token,path.join(root,'host.log'),'0'],
    {stdio:['ignore','ignore','pipe','ipc']});
  let diagnostics='',baseURL,generation,reading,streamAbort,closed=false;
  child.stderr.on('data',chunk=>diagnostics+=chunk);
  child.on('message',message=>ipc.push(message));
  child.on('exit',(code,signal)=>{
    if(!closed)ipc.fail(new Error('Original Host exited before fixture completion: '+JSON.stringify({code,signal})+'\n'+diagnostics));
  });
  const childExited=once(child,'exit');
  childExited.catch(()=>{});

  const request=async(route,body,signal=AbortSignal.timeout(10000))=>{
    const response=await fetch(baseURL+route,{
      method:body===undefined?'GET':'POST',
      headers:{Authorization:'Bearer '+token,'Content-Type':'application/json'},
      body:body===undefined?undefined:JSON.stringify(body),signal
    });
    return response;
  };
  const exchange=async(route,body)=>{
    const response=await request(route,body);
    const raw=await response.text();
    const value=JSON.parse(raw);
    http.push({route,method:body===undefined?'GET':'POST',body,status:response.status,value});
    return {status:response.status,value};
  };
  const post=async(route,body)=>{
    const result=await exchange(route,body);
    assert.equal(result.status,200,JSON.stringify(result));
    return result.value;
  };
  const terminal=async executionID=>{
    await ipc.matching(message=>message.type==='terminal-published'&&message.executionID===executionID,
      'Original operation did not publish its terminal journal: '+executionID);
    const receipt=await exchange('/v1/executions/'+executionID);
    assert.equal(receipt.status,200,JSON.stringify(receipt));
    assert.equal(receipt.value.executionID,executionID);
    return receipt.value;
  };
  const observed=async predicate=>(await frames.matching(
    frame=>frame.method==='notifications/fixture-observed'&&predicate(frame.params.frame),
    'The actual Worker did not observe the expected MCP frame')).params.frame;
  const submit=async(frame,executionID=randomUUID())=>{
    const data=Buffer.from(JSON.stringify(frame)+'\n');
    const header=await post('/v1/servers/'+serverID+'/stdin',
      {executionID,generation,data:data.toString('base64'),detached:true});
    jobs.add(executionID);
    assert.equal(header.executionID,executionID);
    return {executionID,header,bytes:data.length};
  };
  const send=async frame=>{
    const operation=await submit(frame);
    const receipt=await terminal(operation.executionID);
    assert.equal(receipt.state,'completed',JSON.stringify(receipt));
    assert.equal(receipt.result.executionID,operation.executionID);
    assert.equal(receipt.result.value.accepted,operation.bytes);
    await observed(value=>JSON.stringify(value)===JSON.stringify(frame));
    return {...operation,receipt};
  };
  const hold=async executionID=>{
    child.send({type:'hold',executionID});
    await ipc.matching(message=>message.type==='armed'&&message.executionID===executionID,'Fixture gate was not armed');
  };
  const held=async executionID=>ipc.matching(
    message=>message.type==='held-before-stdin'&&message.executionID===executionID,'Original stdout creation was not held');
  const release=executionID=>child.send({type:'release',executionID});

  async function close() {
    if(closed)return;
    closed=true;
    const errors=[];
    if(child.connected)child.send({type:'release-all'});
    for(const id of jobs) {
      try {await terminal(id);}
      catch(error){errors.push(error);}
    }
    if(baseURL&&generation!==undefined) {
      try {await post('/v1/servers/'+serverID+'/stop',{generation});}
      catch(error){errors.push(error);}
    }
    streamAbort?.abort();
    if(reading)await reading.catch(()=>{});
    if(child.connected) {
      child.send({type:'restore'});
      try{await ipc.matching(message=>message.type==='restored','Fixture instrumentation was not restored');}
      catch(error){errors.push(error);}
    }
    if(child.exitCode===null&&child.signalCode===null) {
      child.kill();
      try{await timeout(childExited,'Owned fixture Host did not exit',5000);}
      catch(error){errors.push(error);child.kill('SIGKILL');await childExited;}
    }
    try {
      const evidence=process.env.HANLIN_MCP_ORDERING_EVIDENCE;
      if(evidence) {
        const target=path.join(evidence,label);
        await fs.mkdir(target,{recursive:true});
        await fs.writeFile(path.join(target,'http.json'),JSON.stringify(http,null,2)+'\n');
        await fs.writeFile(path.join(target,'ipc.json'),JSON.stringify(ipc.messages,null,2)+'\n');
        await fs.writeFile(path.join(target,'frames.json'),JSON.stringify(frames.messages,null,2)+'\n');
        await fs.writeFile(path.join(target,'stderr.log'),diagnostics);
        try{await fs.copyFile(path.join(root,'host.log'),path.join(target,'host.log'));}
        catch(error){if(error.code!=='ENOENT')throw error;}
        try{await fs.cp(path.join(root,'jobs'),path.join(target,'jobs'),{recursive:true});}
        catch(error){if(error.code!=='ENOENT')throw error;}
        const requests=path.join(packageRoot,'requests.ndjson');
        try{await fs.copyFile(requests,path.join(target,'requests.ndjson'));}
        catch(error){if(error.code!=='ENOENT')throw error;}
        await fs.writeFile(path.join(target,'ownership.json'),JSON.stringify({
          serverID,generation,node:process.version,host:fileURLToPath(new URL('../host.mjs',import.meta.url)),
          jobs:[...jobs],childExit:{code:child.exitCode,signal:child.signalCode},
          cleanupErrors:errors.map(error=>String(error))
        },null,2)+'\n');
      }
    } finally {await fs.rm(root,{recursive:true,force:true});}
    if(errors.length)throw new AggregateError(errors,'Original owned fixture cleanup did not fully complete');
  }
  t.after(close);
  const readyMessage=await ipc.matching(message=>message.type==='host-ready','Original Host did not publish readiness: '+diagnostics);
  baseURL='http://127.0.0.1:'+readyMessage.value.port;
  const started=await post('/v1/servers/'+serverID+'/start',
    {serverID,packageRoot,entryPoint,arguments:[],environment:{}});
  generation=started.generation;
  streamAbort=new AbortController();
  const events=await request('/v1/servers/'+serverID+'/events?generation='+generation,undefined,streamAbort.signal);
  assert.equal(events.status,200);
  reading=(async()=>{
    const framing=new MCPLineFrames();
    for await(const chunk of events.body)for(const bytes of framing.push(Buffer.from(chunk))) {
      const event=JSON.parse(bytes);
      if(event.channel==='stdout')frames.push(JSON.parse(Buffer.from(event.data,'base64')));
    }
  })();
  reading.catch(error=>{if(!closed)frames.fail(error);});
  await send({jsonrpc:'2.0',id:randomUUID(),method:'initialize',params:{
    protocolVersion:'2025-11-25',capabilities:{},clientInfo:{name:'original-ordering-proof',version:'1'}
  }});
  return {root,serverID,generation,exchange,post,submit,send,terminal,hold,held,release,observed,frames,http,close};
}

const work=id=>({jsonrpc:'2.0',id,method:'tools/call',params:{name:'fixture_echo',arguments:{label:id}}});
const cancellation=id=>({jsonrpc:'2.0',method:'notifications/cancelled',params:{requestId:id,reason:'Owned fixture cancellation'}});
const seen=f=>f.frames.messages.filter(message=>message.method==='notifications/fixture-observed').map(message=>message.params.frame);

test('a real Host POST header alone does not order an unentered stdin job before a later cancellation', {timeout:30000}, async t=>{
  const f=await fixture(t,'header-is-not-submission'),operationID=randomUUID(),requestID=randomUUID();
  await f.hold(operationID);
  const pending=await f.submit(work(requestID),operationID);
  await f.held(operationID);
  assert.equal(pending.header.state,'queued');
  assert.equal(seen(f).some(frame=>frame.id===requestID),false);

  // Witness the original defect without pretending to run the Swift wrapper:
  // a cancellation sent before the exact-operation barrier can arrive first.
  await f.send(cancellation(requestID));
  f.release(operationID);
  const original=await f.terminal(operationID);
  assert.equal(original.state,'completed');
  await f.observed(frame=>frame.id===requestID);
  const affected=seen(f).filter(frame=>frame.id===requestID||frame.params?.requestId===requestID);
  assert.equal(affected.length,2);
  assert.equal(affected[0].method,'notifications/cancelled');
  assert.equal(affected[1].method,'tools/call');
});

for(const kind of ['cancel','interrupt'])test(
  `joined original ${kind} ACK prevents a post-header/pre-stdin request from arriving after its cancellation`,
  {timeout:30000},async t=>{
    const f=await fixture(t,'joined-'+kind),operationID=randomUUID(),requestID=randomUUID();
    await f.hold(operationID);
    await f.submit(work(requestID),operationID);
    await f.held(operationID);
    const body=kind==='interrupt'?{reason:'Original operation owner interrupted'}:{};
    const ack=await f.post('/v1/executions/'+operationID+'/'+kind,body);
    assert.equal(kind==='interrupt'?ack.interruptionRequested:ack.cancelled,true);
    const stillPending=await f.exchange('/v1/executions/'+operationID);
    assert.equal(stillPending.status,200);
    assert.ok(['queued','running'].includes(stillPending.value.state));
    assert.equal(stillPending.value.result,null,'A positive ACK is not full job/output drain');

    await f.send(cancellation(requestID));
    await f.send(work('sibling-'+randomUUID()));
    assert.equal(seen(f).some(frame=>frame.id===requestID),false);
    f.release(operationID);
    const terminal=await f.terminal(operationID);
    assert.equal(terminal.state,kind==='interrupt'?'interrupted':'cancelled');
    assert.equal(terminal.result.executionID,operationID);
    assert.equal(terminal.result.wasCancelled,true);
    if(kind==='interrupt')assert.equal(terminal.interruptionReason,body.reason);
    await f.send(work('next-'+randomUUID()));
    assert.equal(seen(f).some(frame=>frame.id===requestID),false);
    assert.equal(seen(f).filter(frame=>frame.params?.requestId===requestID).length,1);
  });

test('false original cancellation ACK is resolved by the exact already-completed terminal journal', {timeout:30000},async t=>{
  const f=await fixture(t,'false-ack-terminal'),original=await f.send(work(randomUUID()));
  const ack=await f.post('/v1/executions/'+original.executionID+'/cancel',{});
  assert.equal(ack.cancelled,false);
  const receipt=await f.exchange('/v1/executions/'+original.executionID);
  assert.equal(receipt.status,200);
  assert.equal(receipt.value.executionID,original.executionID);
  assert.equal(receipt.value.state,'completed');
  assert.ok(Number.isFinite(receipt.value.completedAt));
  assert.equal(receipt.value.result.executionID,original.executionID);
  await f.send(work('next-'+randomUUID()));
});

test('an unknown status and failed original cancellation persistence do not create a usable terminal receipt', {timeout:30000},async t=>{
  const f=await fixture(t,'missing-and-failed-ack'),operationID=randomUUID();
  const missing=await f.exchange('/v1/executions/'+operationID);
  assert.equal(missing.status,404);
  const directory=path.join(f.root,'jobs','node',operationID);
  await fs.mkdir(directory);
  const witness=path.join(directory,'preexisting-owned-witness');
  await fs.writeFile(witness,'preserve the unknown history',{flag:'wx'});
  const failed=await f.exchange('/v1/executions/'+operationID+'/cancel',{});
  assert.equal(failed.status,400);
  assert.notEqual(failed.value.cancelled,true);
  const unresolved=await f.exchange('/v1/executions/'+operationID);
  assert.equal(unresolved.status,200);
  assert.equal(unresolved.value.executionID,operationID);
  assert.equal(unresolved.value.memoryOnlyFailure,true);
  assert.equal(unresolved.value.neverStarted,false);
  assert.equal(unresolved.value.result,null);
  assert.equal(await fs.readFile(witness,'utf8'),'preserve the unknown history');
  await f.send(work('unaffected-'+randomUUID()));
});
