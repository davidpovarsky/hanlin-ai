'use strict';
const {spawnSync}=require('node:child_process');
const {readFileSync,realpathSync}=require('node:fs');
const {createHash}=require('node:crypto');
const {join}=require('node:path');
const lock=require('./canonical-validator.lock.json');

function jsonValue(key,value){
  if(value===undefined || ['function','symbol','bigint'].includes(typeof value) ||
      (typeof value==='number' && !Number.isFinite(value))) {
    throw new TypeError('Expected finite JSON data');
  }
  return value;
}

function createCanonicalValidator(sourceRoot,{python='python3'}={}){
  if(typeof sourceRoot!=='string' || !sourceRoot.length) {
    throw new TypeError('Canonical iTorahPush source root is required');
  }
  let root;
  function verifySource(){
    try {
      const currentRoot=realpathSync(sourceRoot);
      if(root!==undefined && currentRoot!==root)throw new Error('source root changed');
      root=currentRoot;
      for(const [name,expected] of Object.entries(lock.sources)){
        const actual=createHash('sha256').update(readFileSync(join(root,name))).digest('hex');
        if(actual!==expected)throw new Error('source hash mismatch');
      }
    } catch {
      throw new TypeError('Canonical iTorahPush source is unavailable or differs from the pinned revision');
    }
  }
  verifySource();
  return (state,now)=>{
    verifySource();
    const input=JSON.stringify({state,now},jsonValue);
    if(Buffer.byteLength(input,'utf8')>32768)throw new TypeError('Validation request exceeds transport bound');
    const result=spawnSync(python,['-I',join(__dirname,'canonical-state.py'),root],{
      input,encoding:'utf8',timeout:5000,maxBuffer:32768,
      env:{PATH:process.env.PATH || '/usr/bin:/bin',LANG:'C.UTF-8'}
    });
    if(result.error)throw new TypeError('Canonical state validation could not run');
    let reply;
    try { reply=JSON.parse(result.stdout); }
    catch { throw new TypeError('Canonical state validation returned no result'); }
    if(result.status!==0 || reply.ok!==true) {
      throw new TypeError(reply.message || 'Canonical state validation rejected the request');
    }
    return reply.state;
  };
}

module.exports={createCanonicalValidator};
