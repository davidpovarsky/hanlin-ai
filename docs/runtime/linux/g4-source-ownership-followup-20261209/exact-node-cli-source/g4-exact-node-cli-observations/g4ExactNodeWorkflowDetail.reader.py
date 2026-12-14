import subprocess,json,hashlib,re
ref="7b71827eaf285d8550cf5459d013105256fe314c"
out={"revision":ref,"workflows":[]}
for path in [".github/workflows/check-runtime-dependency-updates.yml",".github/workflows/build-ios26-unsigned-ipa.yml",".github/workflows/build-runtime-bundle.yml"]:
 b=subprocess.run(["git","show",ref+":"+path],stdout=subprocess.PIPE,stderr=subprocess.PIPE,timeout=12,check=True).stdout
 if len(b)>250000:raise RuntimeError("bounded YAML")
 lines=b.decode().splitlines();matches=[];job=None;runs=None
 for i,line in enumerate(lines):
  if re.match(r"^  [A-Za-z0-9_-]+:$",line):job=line.strip().rstrip(":");runs=None
  if re.match(r"^    runs-on:",line):runs=line.strip()
  if "node-version:" in line and ("24.5.0" in line or "node_version" in line):
   a=max(0,i-5);z=min(len(lines),i+7)
   matches.append({"line":i+1,"job":job,"runsOn":runs,"source":"\n".join(f"{j+1}: {lines[j]}" for j in range(a,z))})
 for i,line in enumerate(lines):
  if "Verify MCP host on pinned Node" in line or ('test "$(node --version)"' in line and "24.5.0" in line):
   a=max(0,i-2);z=min(len(lines),i+10)
   matches.append({"line":i+1,"source":"\n".join(f"{j+1}: {lines[j]}" for j in range(a,z))})
 out["workflows"].append({"path":path,"bytes":len(b),"sha256":hashlib.sha256(b).hexdigest(),"matches":matches})
# No source evaluation: read exact original selected CLI test bodies only.
path="AI_HLY/Downstream/RuntimeCore/Node/Host/Tests/execution-jobs.test.mjs"
b=subprocess.run(["git","show",ref+":"+path],stdout=subprocess.PIPE,stderr=subprocess.PIPE,timeout=12,check=True).stdout
lines=b.decode().splitlines()
out["selectedCliCases"]={"path":path,"sha256":hashlib.sha256(b).hexdigest(),"source":"\n".join(f"{i+1}: {lines[i]}" for i in range(287,358))}
print(json.dumps(out))
