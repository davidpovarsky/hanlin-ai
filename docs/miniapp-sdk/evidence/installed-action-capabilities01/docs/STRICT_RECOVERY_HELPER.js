(function(){
 function invariant(ok,msg){if(!ok)throw Error(msg);}
 function fileLines(raw){return raw.match(/[^\n]*(?:\n|$)/g).filter(x=>x.length>0);}
 function parse(raw){
  invariant(raw.endsWith("\n"),"patch trailing newline");
  const lines=raw.slice(0,-1).split("\n"),files=[];let i=0;
  while(i<lines.length){
   const match=/^diff --git a\/(\S+) b\/(\S+)$/.exec(lines[i++]);
   invariant(match&&match[1]===match[2],"modified same path header");
   const path=match[1];invariant(!files.some(f=>f.path===path),"duplicate file");
   const idx=/^index ([0-9a-f]{7,40})\.\.([0-9a-f]{7,40}) (100644)$/.exec(lines[i++]);
   invariant(idx,"index/mode");
   invariant(lines[i++]==="--- a/"+path&&lines[i++]==="+++ b/"+path,"old/new path");
   const f={path,oldPrefix:idx[1],newPrefix:idx[2],mode:idx[3],hunks:[]};
   while(i<lines.length&&!lines[i].startsWith("diff --git ")){
    const hm=/^@@ -(\d+)(?:,(\d+))? \+(\d+)(?:,(\d+))? @@(?:.*)$/.exec(lines[i++]);
    invariant(hm,"hunk header");
    const h={oldStart:Number(hm[1]),oldCount:hm[2]===undefined?1:Number(hm[2]),newStart:Number(hm[3]),newCount:hm[4]===undefined?1:Number(hm[4]),lines:[]};
    while(i<lines.length&&!lines[i].startsWith("@@ ")&&!lines[i].startsWith("diff --git ")){
     const line=lines[i++];invariant([" ","-","+"].includes(line[0]),"hunk line prefix");
     let body=line.slice(1)+"\n";
     if(lines[i]==="\\ No newline at end of file"){body=body.slice(0,-1);i++;}
     h.lines.push({kind:line[0],body});
    }
    invariant(h.lines.filter(x=>x.kind!=="+").length===h.oldCount,"old hunk count");
    invariant(h.lines.filter(x=>x.kind!=="-").length===h.newCount,"new hunk count");
    f.hunks.push(h);
   }
   invariant(f.hunks.length>0,"no hunks");files.push(f);
  }
  return files;
 }
 function apply(original,f,inverse=false){
  const src=fileLines(original),out=[];let cursor=0;
  for(const h of f.hunks){
   const oldStart=inverse?h.newStart:h.oldStart,oldCount=inverse?h.newCount:h.oldCount;
   const newStart=inverse?h.oldStart:h.newStart,newCount=inverse?h.oldCount:h.newCount;
   const oldIndex=oldCount===0?oldStart:oldStart-1,newIndex=newCount===0?newStart:newStart-1;
   invariant(oldIndex>=cursor&&oldIndex<=src.length,"old position");
   out.push(...src.slice(cursor,oldIndex));cursor=oldIndex;
   invariant(out.length===newIndex,"new position");
   let usedOld=0,usedNew=0;
   for(const l of h.lines){
    const k=inverse?(l.kind==="+"?"-":l.kind==="-"?"+":" "):l.kind;
    if(k!=="+" ){invariant(src[cursor]===l.body,"exact context/removal at "+f.path+":"+(cursor+1));cursor++;usedOld++;}
    if(k!=="-"){out.push(l.body);usedNew++;}
   }
   invariant(usedOld===oldCount&&usedNew===newCount,"applied counts");
  }
  out.push(...src.slice(cursor));return out.join("");
 }
 return {parse,apply};
})()