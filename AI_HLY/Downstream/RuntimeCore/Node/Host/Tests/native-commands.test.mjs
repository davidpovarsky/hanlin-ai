import test from 'node:test';
import assert from 'node:assert/strict';
import {promises as fs} from 'node:fs';
import path from 'node:path';
import os from 'node:os';
import {randomUUID,createHash} from 'node:crypto';
import {ExecutionJobs} from '../execution-jobs.mjs';
import {runCommand,capabilities,apple,workspace} from '../native-commands.mjs';
import {runtimeCapabilities} from '../runtime-capabilities.mjs';
import {Worker} from 'node:worker_threads';
import {once} from 'node:events';

for(const moduleKind of ['esm','commonjs']) {
  test(`explicit ${moduleKind} native command module executes a real CLI and retains complete binary streams`,async t=>{
    const root=await fs.mkdtemp(path.join(os.tmpdir(),'hanlin-native-command-api-'));
    t.after(()=>fs.rm(root,{recursive:true,force:true}));
    const jobs=new ExecutionJobs({root:path.join(root,'jobs'),workerURL:new URL('../execution-worker.mjs',import.meta.url)});
    await jobs.initialize();
    const input=Buffer.concat([Buffer.from('שלום\0🙂\n'),Buffer.alloc(12*1024*1024,0xa5)]);
    const nonce=randomUUID();
    await fs.writeFile(path.join(root,'input.bin'),input);
    await fs.writeFile(path.join(root,'real-cli.cjs'),`
      if(require.main!==module||process.argv[2]!=='עברית with spaces'||process.env.API_NONCE!==${JSON.stringify(nonce)})throw Error('Wrong real CLI contract');
      process.stdin.pipe(process.stdout);
      process.stdin.on('end',()=>{console.error('actual stderr '+process.env.API_NONCE);process.exitCode=23;});
    `);
    const body=`
      let invalidEnvironment=false;
      try{await runCommand('node',[],{env:{BAD:42}});}catch(error){invalidEnvironment=/NUL-free strings/.test(error.message);}
      if(!invalidEnvironment)throw Error('An invalid environment was executed or left an unowned port operation');
      const receipt=await runCommand('node',['real-cli.cjs','עברית with spaces'],{stdinFile:'input.bin',env:{...process.env,API_NONCE:${JSON.stringify(nonce)}}});
      const hash=createHash('sha256');let bytes=0;
      for await(const chunk of openOutput(receipt)){hash.update(chunk);bytes+=chunk.length;}
      return {receipt,bytes,sha256:hash.digest('hex'),capabilities:capabilities(),stderr:await fs.readFile(receipt.stderrPath,'utf8')};
    `;
    const source=moduleKind==='esm'
      ? `import {runCommand,openOutput,capabilities} from 'hanlin:runtime';import {createHash} from 'node:crypto';import {promises as fs} from 'node:fs';export default await (async()=>{${body}})();`
      : `const {runCommand,openOutput,capabilities}=require('hanlin:runtime');const {createHash}=require('node:crypto');const {promises:fs}=require('node:fs');module.exports=(async()=>{${body}})();`;
    const parent=await jobs.start({source,moduleKind,workspace:root});
    const deadline=performance.now()+20000;
    const owners=new Map();
    while(!jobs.snapshot(parent.executionID).completedAt) {
      assert.ok(performance.now()<deadline,'The real native-command API fixture did not finish');
      for(const command of await jobs.commandRequests(parent.executionID)) {
        if(owners.has(command.id))continue;
        owners.set(command.id,(async()=>{
          assert.equal(command.command,'node');
          const child=await jobs.start({executionID:command.id,executionMode:'cli',entryPoint:path.resolve(command.cwd,command.arguments[0]),
            workspace:command.cwd,moduleKind:'commonjs',arguments:command.arguments.slice(1),environment:command.environment,standardInputPath:command.standardInputPath});
          const ended=await jobs.wait(child.executionID);
          const response={executionID:child.executionID,exitCode:ended.result.exitCode,stdoutPath:ended.result.outputFiles.stdout.path,stderrPath:ended.result.outputFiles.stderr.path};
          const file=path.join(path.dirname(command.standardInputPath),'response.json');
          await fs.writeFile(file+'.tmp',JSON.stringify(response));await fs.rename(file+'.tmp',file);
        })());
      }
      await new Promise(resolve=>setTimeout(resolve,10));
    }
    await Promise.all(owners.values());
    const ended=await jobs.wait(parent.executionID);
    assert.equal(ended.state,'completed',JSON.stringify(ended));
    const result=ended.result.value;
    assert.equal(owners.size,1);
    assert.equal(result.receipt.exitCode,23);
    assert.equal(result.receipt.executionID,result.receipt.commandID);
    assert.equal(result.receipt.parentExecutionID,parent.executionID);
    assert.equal(result.bytes,input.length);
    assert.equal(result.sha256,createHash('sha256').update(input).digest('hex'));
    assert.equal(result.stderr,'actual stderr '+nonce+'\n');
    assert.equal(result.capabilities.finiteCommandsConnected,true);
    assert.equal(result.capabilities.pid,false);
    assert.equal(result.capabilities.ipc,false);
    assert.equal(result.capabilities.tty,false);
  });
}

test('an unattached context never fabricates an execution, PID or successful empty output',async()=>{
  assert.equal(capabilities().finiteCommandsConnected,false);
  await assert.rejects(runCommand('node',['script.cjs']),error=>error.code==='HANLIN_NATIVE_COMMAND_ADAPTER_UNAVAILABLE');
  await assert.rejects(runCommand('node',[],{signal:new AbortController().signal}),/Unsupported native-command option/);
  await assert.rejects(runCommand('node',['bad\0argument']),/NUL-free/);
  const report=runtimeCapabilities();
  assert.equal(report.targetProfile,'hanlin-ios-app');
  assert.equal(report.observed.node,process.versions.node);
  assert.equal(report.observed.platform,process.platform);
  assert.equal(report.externalExecution.configured,false);
  assert.equal(report.externalExecution.automaticTransfer,false);
  assert.equal(report.finiteCommandAdapter.persistentMCPServerConnected,false);
});

test('actual persistent MCP Worker can inspect the module but cannot inherit a chat command owner',async t=>{
  const root=await fs.mkdtemp(path.join(os.tmpdir(),'hanlin-mcp-native-command-scope-'));
  t.after(()=>fs.rm(root,{recursive:true,force:true}));
  const entry=path.join(root,'server.mjs');
  await fs.writeFile(path.join(root,'package.json'),JSON.stringify({name:'native-command-context-proof',version:'1.0.0',type:'module'}));
  await fs.writeFile(entry,`
    import {capabilities,runCommand} from 'hanlin:runtime';
    let errorCode;
    try{await runCommand('node',['must-not-run.cjs']);}catch(error){errorCode=error.code;}
    console.log('COMMAND_SCOPE '+JSON.stringify({capabilities:capabilities(),errorCode}));
  `);
  const worker=new Worker(new URL('../server-worker.mjs',import.meta.url),{
    workerData:{packageRoot:root,entryPoint:entry,arguments:[],environment:{}},stdin:true,stdout:true,stderr:true,
  });
  t.after(()=>worker.terminate());
  let output='',stderr='';
  worker.stdout.on('data',chunk=>output+=chunk);worker.stderr.on('data',chunk=>stderr+=chunk);
  const [exit]=await once(worker,'exit');
  assert.equal(exit,0,stderr);
  const line=output.split('\n').find(value=>value.startsWith('COMMAND_SCOPE '));
  assert.ok(line,output+'\n'+stderr);
  const result=JSON.parse(line.slice('COMMAND_SCOPE '.length));
  assert.equal(result.capabilities.finiteCommandsConnected,false);
  assert.equal(result.errorCode,'HANLIN_NATIVE_COMMAND_ADAPTER_UNAVAILABLE');
});


// Real execution Workers and durable command ports; the responder below tests
// transport behavior only and does not substitute for Apple native acceptance.
for (const moduleKind of ['esm', 'commonjs']) {
  test('Apple API ' + moduleKind + ' transport keeps simultaneous owners and native error receipts distinct', async t => {
    const root = await fs.mkdtemp(path.join(os.tmpdir(), 'hanlin-apple-transport-'));
    t.after(() => fs.rm(root, {recursive: true, force: true}));
    const jobs = new ExecutionJobs({root: path.join(root, 'jobs'), workerURL: new URL('../execution-worker.mjs', import.meta.url)});
    await jobs.initialize();
    const owners = ['first-שלום', 'second-🙂', 'native-error'];
    const parents = [];
    for (const owner of owners) {
      const body = "const owner=" + JSON.stringify(owner) + ";" +
        "try {const catalog=await apple.catalog({family:'system'});" +
        "const value=await apple.invoke('system.information',{owner});return {catalog,value};}" +
        "catch(error) {return {code:error.code,message:error.message,parentExecutionID:error.parentExecutionID,exitCode:error.exitCode};}";
      const source = moduleKind === 'esm'
        ? "import {apple} from 'hanlin:runtime';export default await (async()=>{" + body + "})();"
        : "const {apple}=require('hanlin:runtime');module.exports=(async()=>{" + body + "})();";
      parents.push(await jobs.start({source, moduleKind, workspace: root}));
    }
    const served = new Set();
    const requests = [];
    const deadline = performance.now() + 20000;
    while (parents.some(parent => !jobs.snapshot(parent.executionID).completedAt)) {
      assert.ok(performance.now() < deadline, 'Apple transport workers did not finish');
      for (const parent of parents) {
        for (const command of await jobs.commandRequests(parent.executionID)) {
          if (served.has(command.id)) continue;
          served.add(command.id); requests.push({parent: parent.executionID, command});
          assert.equal(command.command, 'hanlin-apple');
          assert.equal(command.engine, 'apple-service');
          assert.equal(command.arguments.length, 2);
          const operation = command.arguments[0];
          const payload = JSON.parse(command.arguments[1]);
          const failing = operation === 'apple.invoke' && payload.parameters.owner === 'native-error';
          if (operation === 'apple.invoke') {
            assert.equal(payload.operationID, 'system.information');
            assert.equal(payload.schemaRevision, 1);
          } else {
            assert.equal(operation, 'apple.catalog'); assert.equal(payload.family, 'system');
          }
          const directory = path.dirname(command.standardInputPath);
          const stdoutPath = path.join(directory, 'apple-test-output.json');
          const stderrPath = path.join(directory, 'apple-test-error.txt');
          await fs.writeFile(stdoutPath, JSON.stringify(operation === 'apple.catalog'
            ? [{operationID: 'system.information'}] : {owner: payload.parameters.owner, parent: parent.executionID}));
          await fs.writeFile(stderrPath, failing ? 'Native permission denied for this owning context' : '');
          const response = {executionID: command.id, exitCode: failing ? 1 : 0, stdoutPath, stderrPath};
          const responsePath = path.join(directory, 'response.json');
          await fs.writeFile(responsePath + '.tmp', JSON.stringify(response));
          await fs.rename(responsePath + '.tmp', responsePath);
        }
      }
      await new Promise(resolve => setTimeout(resolve, 10));
    }
    assert.equal(requests.length, 6, 'No duplicate request or automatic retry may occur');
    for (let index = 0; index < parents.length; index++) {
      const ended = await jobs.wait(parents[index].executionID);
      assert.equal(ended.state, 'completed', JSON.stringify(ended));
      const value = ended.result.value;
      if (owners[index] === 'native-error') {
        assert.equal(value.code, 'HANLIN_APPLE_API_FAILED');
        assert.equal(value.parentExecutionID, parents[index].executionID);
        assert.equal(value.exitCode, 1);
        assert.match(value.message, /Native permission denied/);
      } else {
        assert.equal(value.value.owner, owners[index]);
        assert.equal(value.value.parent, parents[index].executionID);
        assert.deepEqual(value.catalog, [{operationID: 'system.information'}]);
      }
    }
  });
}
test('Apple transport validates payloads and never invents an unattached native result', async () => {
  await assert.rejects(apple.invoke(''), /operationID/);
  await assert.rejects(apple.invoke('system.information', []), /parameters/);
  await assert.rejects(apple.invoke('system.information', {}, {schemaRevision: 0}), /schemaRevision/);
  await assert.rejects(apple.invoke('system.information', {}, {owner: 'spoofed'}), /schemaRevision/);
  await assert.rejects(apple.catalog(null), /query/);
  await assert.rejects(apple.invoke('system.information'), error => error.code === 'HANLIN_NATIVE_COMMAND_ADAPTER_UNAVAILABLE');
});


test('Apple wire rejects nonfinite values before enqueue so invalid schedules cannot become immediate', async () => {
  for (const seconds of [NaN, Infinity, -Infinity]) {
    await assert.rejects(apple.invoke('notifications.schedule', {
      id: 'invalid', title: 'Never deliver', trigger: {kind: 'timeInterval', seconds}
    }), /finite JSON numbers/);
  }
  await assert.rejects(apple.invoke('notifications.schedule', {trigger: undefined}), /plain JSON/);
  const cycle = {}; cycle.self = cycle;
  await assert.rejects(apple.invoke('system.information', cycle), /JSON cycle/);
});

for (const moduleKind of ['esm', 'commonjs']) {
  test(`workspace ${moduleKind} uses owned command ports and preserves an acknowledged result after receipt failure`, async t => {
    // This exercises real worker/port/file lifecycle. The responder is a wire
    // fixture; native workspace authorization has its separate hosted tests.
    const root = await fs.mkdtemp(path.join(os.tmpdir(), 'hanlin-workspace-transport-'));
    t.after(() => fs.rm(root, {recursive: true, force: true}));
    const jobs = new ExecutionJobs({root: path.join(root, 'jobs'), workerURL: new URL('../execution-worker.mjs', import.meta.url)});
    await jobs.initialize();
    const parents = [];
    for (const title of ['שלום', 'retained-ack']) {
      const body = `try { return {value: await workspace.invoke({operation:'create',title:${JSON.stringify(title)},text:'תוכן 🙂'})}; }
        catch(error) { return {code:error.code,reconcile:error.requiresReconciliation,result:error.nativeResult,
          parent:error.parentExecutionID,stdoutPath:error.stdoutPath,message:error.message}; }`;
      const source = moduleKind === 'esm'
        ? `import {workspace} from 'hanlin:runtime'; export default await (async()=>{${body}})();`
        : `const {workspace}=require('hanlin:runtime'); module.exports=(async()=>{${body}})();`;
      parents.push(await jobs.start({source, moduleKind, workspace: root}));
    }
    const served = new Set();
    const deadline = performance.now() + 20000;
    while (parents.some(parent => !jobs.snapshot(parent.executionID).completedAt)) {
      assert.ok(performance.now() < deadline, 'Workspace transport did not finish');
      for (const parent of parents) for (const command of await jobs.commandRequests(parent.executionID)) {
        if (served.has(command.id)) continue;
        served.add(command.id);
        assert.equal(command.command, 'hanlin-host');
        assert.equal(command.engine, 'host-service');
        assert.equal(command.arguments[0], 'agent.workspace');
        const payload = JSON.parse(command.arguments[1]);
        assert.equal(payload.operation, 'create');
        assert.equal(payload.text, 'תוכן 🙂');
        assert.equal(payload.owner, undefined);
        const acknowledged = {fixture: true, parent: parent.executionID, title: payload.title, effectState: 'confirmedCommitted'};
        const directory = path.dirname(command.standardInputPath);
        const stdoutPath = path.join(directory, 'workspace-result.json');
        const stderrPath = path.join(directory, 'workspace-error.log');
        const failed = payload.title === 'retained-ack';
        await fs.writeFile(stdoutPath, JSON.stringify(acknowledged));
        await fs.writeFile(stderrPath, failed ? 'Native operation acknowledged; original durable receipt failed. Do not replay.' : '');
        const response = {executionID: command.id, exitCode: failed ? 127 : 0, stdoutPath, stderrPath,
          ...(failed ? {requiresReconciliation: true} : {})};
        const file = path.join(directory, 'response.json');
        await fs.writeFile(file + '.tmp', JSON.stringify(response)); await fs.rename(file + '.tmp', file);
      }
      await new Promise(resolve => setTimeout(resolve, 10));
    }
    assert.equal(served.size, 2, 'Expected one owned publication per worker: ' + JSON.stringify(parents.map(parent => jobs.snapshot(parent.executionID))));
    for (let index = 0; index < parents.length; index++) {
      const ended = await jobs.wait(parents[index].executionID);
      assert.equal(ended.state, 'completed', JSON.stringify(ended));
      const result = ended.result.value;
      if (index === 0) {
        assert.equal(result.value.title, 'שלום'); assert.equal(result.value.parent, parents[index].executionID);
      } else {
        assert.equal(result.code, 'HANLIN_HOST_API_FAILED'); assert.equal(result.reconcile, true);
        assert.equal(result.result.parent, parents[index].executionID); assert.equal(result.parent, parents[index].executionID);
        assert.equal(result.result.effectState, 'confirmedCommitted'); assert.ok(path.isAbsolute(result.stdoutPath));
      }
    }
  });
}
test('workspace rejects lossy JSON and has no ambient owner outside an original execution', async () => {
  await assert.rejects(workspace.invoke(null), /JSON object/);
  await assert.rejects(workspace.invoke({operation: 'read', offset: Infinity}), /finite JSON/);
  await assert.rejects(workspace.invoke({operation: 'list'}), error => error.code === 'HANLIN_NATIVE_COMMAND_ADAPTER_UNAVAILABLE');
});
