import pathlib,subprocess,json,hashlib,re,ast,resource
G="/mnt/development/projects/git-mirrors/hanlin-ai.git";C="7c2454c971953e31fa08090cbcec19e534f13123";H=pathlib.Path("/mnt/development/projects/evidence/hanlin-fullhost-response-native-3be487f3");E=H/"peer-miniapps-provider-product-projection-source01";E.mkdir(exist_ok=False)
paths=[
 "Scripts/CI/IntegrationValidation/miniapps_provider_sources.json",
 "Scripts/CI/IntegrationValidation/project_graph.py",
 "Scripts/CI/IntegrationValidation/test_project_graph.py",
 "Scripts/SDK/update_project.py",
 "Scripts/SDK/miniapps_shortcuts.json",
 "Package.swift",
 "AI_HLY.xcodeproj/project.pbxproj",
 "Scripts/Audit/audit-miniapp-sdk.mjs",
 "Scripts/Audit/audit_miniapp_reachability.py"]
sha=lambda b:hashlib.sha256(b).hexdigest()
def git(*a):
 r=subprocess.run(["git","--no-optional-locks","--git-dir",G,*a],capture_output=True,timeout=20);assert r.returncode==0,r.stderr.decode();return r.stdout
rows=[];bodies={}
for path in paths:
 b=git("show",C+":"+path);bodies[path]=b
 p=E/"Readset"/path;p.parent.mkdir(parents=True,exist_ok=True)
 with p.open("xb") as f:f.write(b)
 rows.append({"path":path,"bytes":len(b),"sha256":sha(b),"gitBlob":git("rev-parse",C+":"+path).decode().strip()})
out={}
node=bodies[paths[-2]].decode();out["inventoryFullSource"]=node
py=bodies[paths[-1]].decode();tree=ast.parse(py);lines=py.splitlines()
out["reachabilityImports"]=[{"line":x.lineno,"text":ast.get_source_segment(py,x)} for x in ast.walk(tree) if isinstance(x,(ast.Import,ast.ImportFrom))]
out["reachabilityFunctions"]=[{"name":x.name,"firstLine":x.lineno,"lastLine":x.end_lineno} for x in tree.body if isinstance(x,(ast.FunctionDef,ast.AsyncFunctionDef,ast.ClassDef))]
need=set()
patterns=r"read_text|read_bytes|json\.loads|json\.load|glob|rglob|git_ls|tracked_files|subprocess|miniapps_provider|read_source|source-inventory|def read|def text|def find|def snapshot"
for i,line in enumerate(lines):
 if re.search(patterns,line):
  need.update(range(max(0,i-2),min(len(lines),i+4)))
out["reachabilityReadRanges"]=[{"line":i+1,"text":lines[i]} for i in sorted(need)]
manifest=json.loads(bodies[paths[0]]);out["providerKeys"]=list(manifest);out["providerProducts"]={k:v for k,v in manifest.items() if "product" in k.lower()}
for path,names in [(paths[1],["validate_graph"]),(paths[2],["setUp","test_registered_graph","test_reject_declared_but_unlinked_product"])]:
 text=bodies[path].decode();t=ast.parse(text)
 out[path]=[{"name":n.name,"firstLine":n.lineno,"text":ast.get_source_segment(text,n)} for n in ast.walk(t) if isinstance(n,ast.FunctionDef) and n.name in names]
r={"sourceCommit":C,"files":rows,"sourceOnly":True}
b=(json.dumps(r,ensure_ascii=False,indent=2)+"\n").encode()
with (E/"FIXED-READSET.json").open("xb") as f:f.write(b)
with (E/"READSET-READ.py").open("xb") as f:f.write(pathlib.Path(__file__).read_bytes())
print(json.dumps({"root":str(E),"readset":{"bytes":len(b),"sha256":sha(b),"files":rows},"reads":out,"resourceMaxRSSBytes":{"self":resource.getrusage(resource.RUSAGE_SELF).ru_maxrss*1024,"child":resource.getrusage(resource.RUSAGE_CHILDREN).ru_maxrss*1024}},ensure_ascii=False))