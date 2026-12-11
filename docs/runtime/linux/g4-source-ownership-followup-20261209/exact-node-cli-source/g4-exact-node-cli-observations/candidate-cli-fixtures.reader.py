import subprocess,json,hashlib
ref="7b71827eaf285d8550cf5459d013105256fe314c"
out={"revision":ref,"files":{}}
for path in ["AI_HLY/Downstream/RuntimeCore/Node/Host/Tests/cli-entry-resolution.test.mjs","AI_HLY/Downstream/RuntimeCore/Node/Host/Tests/native-commands.test.mjs","AI_HLY/Downstream/RuntimeCore/Node/Host/Tests/workspace-io.test.mjs"]:
 p=subprocess.run(["git","show",ref+":"+path],stdout=subprocess.PIPE,stderr=subprocess.PIPE,timeout=12,check=True)
 if len(p.stdout)>150000:raise RuntimeError("bounded source")
 s=p.stdout.decode();ls=s.splitlines()
 if path.endswith("prepare-node-source.sh") or path.endswith("build-node-slice.sh"):
  ids=set(range(min(45,len(ls))))
  for i,l in enumerate(ls):
   if any(x in l.lower() for x in ("node_version","nodejs.org","24.5","sha256","shasum","url=","checksum","darwin-arm64","host_bin")):ids.update(range(max(0,i-1),min(len(ls),i+3)))
  s="\n".join(f"{i+1}: {ls[i]}" for i in sorted(ids))
 out["files"][path]={"bytes":len(p.stdout),"sha256":hashlib.sha256(p.stdout).hexdigest(),"text":s}
print(json.dumps(out))
