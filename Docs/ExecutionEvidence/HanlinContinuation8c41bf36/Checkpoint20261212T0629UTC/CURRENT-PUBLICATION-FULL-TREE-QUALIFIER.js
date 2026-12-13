return function qualifyTrees(h,files,currentPrefix,proposedPrefix,modifications,expectedBase,expectedNext) {
 function canonical(row){return {path:row.path,mode:row.mode,type:row.type,sha:row.sha};}
 function bytesCompare(a,b){for(let i=0;i<Math.min(a.length,b.length);i++)if(a[i]!==b[i])return a[i]-b[i];return a.length-b.length;}
 function treeHash(rows){
  const sorted=rows.slice().sort((a,b)=>bytesCompare(h.utf8(a.path+(a.type==="tree"?"/":"")),h.utf8(b.path+(b.type==="tree"?"/":""))));
  let body=[];const seen=new Set();
  for(const r of sorted){if(seen.has(r.path)||/[\0/]/.test(r.path)||!(/^[0-9a-f]{40}$/.test(r.sha))||!["040000","40000","100644","100755","120000","160000"].includes(r.mode))throw Error("Invalid tree row");seen.add(r.path);const mode=r.type==="tree"?"40000":r.mode;body.push(...h.utf8(mode+" "+r.path+"\0"),...r.sha.match(/../g).map(x=>parseInt(x,16)));}
  return h.sha1(new Uint8Array([...h.utf8("tree "+body.length+"\0"),...body]));
 }
 if(treeHash([])!=="4b825dc642cb6eb9a060e54bf8d69288fbee4904")throw Error("Tree hash vector");
 const paths=Object.keys(files).filter(x=>x.startsWith(currentPrefix)&&x.endsWith(".json")).map(x=>x.slice(currentPrefix.length,-5)).map(x=>x==="ROOT"?"":x).sort((a,b)=>b.split("/").filter(Boolean).length-a.split("/").filter(Boolean).length);
 const computed={},inverse={},proof=[],mods=new Map(modifications.map(x=>[x.path,x]));const matched=new Set();
 for(const path of paths){
  const name=path||"ROOT",old=JSON.parse(files[currentPrefix+name+".json"]),decl=JSON.parse(files[proposedPrefix+name+".json"]);
  if(old.truncated!==false||decl.truncated!==false||treeHash(old.tree)!==old.sha)throw Error("Base full tree mismatch "+path);
  const rows=old.tree.map(r=>{const full=(path?path+"/":"")+r.path;const mod=mods.get(full);if(mod){if(r.type!=="blob"||r.mode!=="100644"||r.sha!==mod.before.gitBlob)throw Error("Preimage leaf "+full);matched.add(full);return {...canonical(r),sha:mod.after.gitBlob};}if(r.type==="tree"&&computed[full])return {...canonical(r),sha:computed[full]};return canonical(r);});
  const next=treeHash(rows);if(next!==decl.sha||JSON.stringify(rows)!==JSON.stringify(decl.tree.map(canonical)))throw Error("Proposed tree mismatch "+path);computed[path]=next;
  const inverseRows=rows.map(r=>{const full=(path?path+"/":"")+r.path,mod=mods.get(full);if(mod)return {...r,sha:mod.before.gitBlob};if(r.type==="tree"&&inverse[full])return {...r,sha:inverse[full]};return r;});
  const returned=treeHash(inverseRows);if(returned!==old.sha||JSON.stringify(inverseRows)!==JSON.stringify(old.tree.map(canonical)))throw Error("Inverse mismatch "+path);inverse[path]=returned;
  proof.push({path:name,before:old.sha,after:next,rows:rows.length,changedRows:rows.filter((r,i)=>r.sha!==old.tree[i].sha).map(r=>r.path),wholeInverse:true});
 }
 if(computed[""]!==expectedNext||inverse[""]!==expectedBase||matched.size!==modifications.length)throw Error("Final root/mapping mismatch");
 return {expectedBase,expectedNext,treeCount:paths.length,modifiedFiles:matched.size,trees:proof,wholeRootForward:true,wholeRootInverse:true};
}