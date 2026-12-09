import pathlib,json,hashlib,ast,datetime,resource
H=pathlib.Path("/mnt/development/projects/evidence/hanlin-fullhost-response-native-3be487f3");D=H/"legacy-wait-cancellation-root-integration01";E=H/"peer-root-docs-wait-reach-integration01"
oldp=H/"openui-expo-root-integration02/audits02/RUN.py";newp=D/"ORIGINAL-REACHABILITY-BOUND.py";bp=D/"REACHABILITY-BINDING.json"
sha=lambda b:hashlib.sha256(b).hexdigest()
old=oldp.read_bytes();new=newp.read_bytes();binding=bp.read_bytes()
assert sha(old)=="d204160bc63d30928434e3c04ae04f98bcd690bf4b55a894cfcfe01bb3a52c9a";assert sha(new)=="9ab94c9d0d4b0df28454b22458260dacab106b07eb1d57cd8361854e307c6d39";assert sha(binding)=="f2ca1e655725637176a0ac28f365a94d14224ac9614ee0c537b22d98290bd030"
reversals=[
 ("namespace",str(D/"reachability01"),str(H/"openui-expo-root-integration02/audits02")),
 ("head","7c2454c971953e31fa08090cbcec19e534f13123","be486ad2968add681ac046271069589c5d3cc447"),
 ("forecast","msg-89235bf0bf294d67a14a493cb61ff33d","msg-8c522e26690e4336ad062c6e6181375c"),
 ("select-only-original-pair","commands=[commands[1],commands[3]]\n",""),
 ("tightened-output-scope","assert set(changed)<=set(files[2:])","assert set(changed)<=set(files)"),
 ("inventory-equality-assertion","assert all(after[p]==before[p] for p in files[:2])\n",""),
 ("summary-command-count",'"originalCommands":2','"originalCommands":4'),
 ("summary-inventory-reuse",'"sourceInventoryReusedUnchanged":True,',"")]
restored=new.decode();ops=[]
for label,after,before in reversals:
 assert restored.count(after)==1,(label,restored.count(after))
 restored=restored.replace(after,before)
 ops.append({"label":label,"after":after,"before":before,"occurrences":1})
assert restored.encode()==old
ot=ast.parse(old);nt=ast.parse(new)
def fns(t,src):
 lines=src.decode().splitlines(True);return {n.name:{"ast":ast.dump(n,include_attributes=False),"body":"".join(lines[n.lineno-1:n.end_lineno])} for n in t.body if isinstance(n,ast.FunctionDef)}
of=fns(ot,old);nf=fns(nt,new);assert of==nf
def worker(t,src):
 n=next(n for n in t.body if isinstance(n,ast.For) and isinstance(n.target,ast.Tuple) and ast.dump(n.target,include_attributes=False)==ast.dump(ast.parse("for name,argv in commands:\n pass").body[0].target,include_attributes=False))
 return {"ast":ast.dump(n,include_attributes=False),"body":"".join(src.decode().splitlines(True)[n.lineno-1:n.end_lineno])}
assert worker(ot,old)==worker(nt,new)
def initial_commands(t):
 return next(n for n in t.body if isinstance(n,ast.Assign) and any(isinstance(x,ast.Name) and x.id=="commands" for x in n.targets) and isinstance(n.value,ast.List) and len(n.value.elts)==4)
assert ast.dump(initial_commands(ot),include_attributes=False)==ast.dump(initial_commands(nt),include_attributes=False)
copies=[]
for label,p,b in [("Original-AUDIT-d204.py",oldp,old),("Root-REACHABILITY-BOUND.py",newp,new),("Root-REACHABILITY-BINDING.json",bp,binding)]:
 with (E/label).open("xb") as f:f.write(b)
 copies.append({"copy":label,"origin":str(p),"bytes":len(b),"sha256":sha(b)})
result={"atUTC":datetime.datetime.now(datetime.timezone.utc).isoformat(),"reviewer":"/root/shortcuts_source","verdict":"NO_BLOCKING_SOURCE_BINDING_FINDING","scope":"Read-only original-caller subset review; no producer, test, native or Mac execution by reviewer.","currentSourceCommit":"7c2454c971953e31fa08090cbcec19e534f13123","boundSHA256":sha(new),"bindingSHA256":sha(binding),"originalSHA256":sha(old),"sourceIntegrationSHA256":"41364b77a47a5c27dd7cc196b6a699df66a0512e37587c3d6f7060a0574c29f2","wholeInverseExact":True,"inverseGroups":len(ops),"reversals":ops,"twoOriginalFunctionsByteAndASTExact":list(of),"wholeOriginalChildLoopByteAndASTExact":True,"allFourOriginalCommandLiteralsUnchanged":True,"executionSelection":"Only commands[1] (python3 Scripts/Audit/audit_miniapp_reachability.py) followed by commands[3] (same plus --check). Source-inventory writer/check remain unselected.","resourceAndFailureControls":{"minimumFreeBytes":5368709120,"minimumMemAvailableBytes":1073741824,"childSeconds":60,"termDrainSeconds":5,"killWaitSeconds":2,"privateEvidenceNamespaceAbsentOnly":True,"knownLeaderAndGroupESRCHRequired":True,"naturalReturnCodeRequired":True,"originalFailureEvidencePreserved":True},"outputScope":"Only the two reachability docs may be dirty after commands; both inventory document hashes must remain unchanged. All104 source input hashes and current HEAD are checked before/after as in the original.","limits":["This source review does not establish actual fresh resource admission, command completion or output correctness.","Original child closure records one post-wait check per PID and PGID; paired later observation must remain separate if performed.","All Wait10methods/19cases remain NOT_RUN; no native or E2E acceptance is inferred."],"copies":copies,"resources":{"selfMaxRSSBytes":resource.getrusage(resource.RUSAGE_SELF).ru_maxrss*1024}}
b=(json.dumps(result,ensure_ascii=False,indent=2)+"\n").encode()
with (E/"REACHABILITY-BINDING-PEER.json").open("xb") as f:f.write(b)
with (E/"REACHABILITY-BINDING-READ.py").open("xb") as f:f.write(pathlib.Path(__file__).read_bytes())
print(json.dumps({"path":str(E/"REACHABILITY-BINDING-PEER.json"),"bytes":len(b),"sha256":sha(b),"verdict":result["verdict"],"inverseGroups":len(ops),"functionsExact":list(of),"wholeOriginalChildLoopExact":True,"resources":result["resources"]}))
