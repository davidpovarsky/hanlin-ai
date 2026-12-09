import pathlib,json,hashlib,stat,subprocess,os,re
D=pathlib.Path("/mnt/development/projects/evidence/hanlin-shortcuts-request-file-3be487f3/external-miniapp-generation-fence-source01/immutable01")
W=pathlib.Path("/mnt/development/projects/worktrees/hanlin-external-miniapp-generation-3be487f3")
A=pathlib.Path("/mnt/development/projects/evidence/hanlin-shortcuts-request-file-3be487f3/share-interface-result-audit03")
repo="/mnt/development/projects/git-mirrors/hanlin-ai.git";base="bf19614c6929aab47ded99d29e50d984379b45d6"
env=dict(os.environ,GIT_OPTIONAL_LOCKS="0")
def sha(b):return hashlib.sha256(b).hexdigest()
def git(args,raw=False,work=False):
 cmd=["git","-C",str(W)] if work else ["git","--git-dir",repo]
 r=subprocess.run(cmd+args,capture_output=True,text=not raw,timeout=10,env=env)
 assert r.returncode==0,{"args":args,"stderr":r.stderr}
 return r.stdout
mb=(D/"MANIFEST.json").read_bytes();assert sha(mb)=="227186fb1c0240c749cc6ea8861d6a6c85c683d923c55a2d278fa7437e349064"
m=json.loads(mb);rows=[]
for row in m["files"]:
 p=D/row["path"];b=p.read_bytes();mode=stat.S_IMODE(p.stat().st_mode)
 assert len(b)==row["bytes"] and sha(b)==row["sha256"] and mode==row["mode"],row["path"]
 rows.append({"path":row["path"],"bytes":len(b),"sha256":sha(b),"mode":mode})
assert len(rows)==23 and sum(x["bytes"] for x in rows)==203040
prod="AI_HLY/Downstream/ProductSplitIntegration/HanlinExternalMiniAppSession.swift";test="HanlinMiniAppsTests/CrossAppInvocationTests.swift"
old=(D/"Original"/prod).read_text();new=(D/"Source"/prod).read_text()
oldt=(D/"Original"/test).read_text();newt=(D/"Source"/test).read_text()
ops=json.loads((D/"AUTHORING-OPERATIONS.json").read_text())
forward=old
forwardProof=[]
for op in ops["operations"]:
 n=forward.count(op["before"]);assert n==1,(op["id"],n)
 forward=forward.replace(op["before"],op["after"],1)
 forwardProof.append({"id":op["id"],"beforeOccurrences":n})
assert forward==new
reverse=new;reverseProof=[]
for op in reversed(ops["operations"]):
 n=reverse.count(op["after"]);assert n==1,(op["id"],n)
 reverse=reverse.replace(op["after"],op["before"],1)
 reverseProof.append({"id":op["id"],"afterOccurrences":n})
assert reverse==old and len(reverseProof)==13
insertion=ops["testInsertion"];assert isinstance(insertion,str) and newt.count(insertion)==1
assert newt.replace(insertion,"",1)==oldt
assert oldt.endswith("}\n") and newt.startswith(oldt[:-2])
oldMethods=re.findall(r"^    func (test\w+)\(",oldt,re.M)
newMethods=re.findall(r"^    func (test\w+)\(",newt,re.M)
ledger=json.loads((D/"TEST-LEDGER.json").read_text())
assert len(oldMethods)==12 and len(newMethods)==19 and newMethods[:12]==oldMethods
assert oldMethods==ledger["originalMethods"] and newMethods[12:]==[x["method"] for x in ledger["newMethods"]]
pres=json.loads((D/"SOURCE-PRESERVATION.json").read_text())
functions=[]
def block(text,sig):
 assert text.count(sig)==1,sig
 start=text.index(sig);end=text.index("\n    }",start)+6
 return text[start:end]
for row in pres["unchangedOriginalFunctions"]:
 a=block(old,row["signature"]);b=block(new,row["signature"]);assert a==b,row["signature"]
 functions.append({"signature":row["signature"],"bytes":len(b.encode()),"sha256":sha(b.encode()),"byteExact":True})
assert len(functions)==11
oldFinish=block(old,"private func finish(_ receipt: MiniAppResult, returnsToSource: Bool = true) async throws {")
newFinish=block(new,"private func finish(_ receipt: MiniAppResult, returnsToSource: Bool = true,")
marker="        let mailbox = try mailbox()"
transaction=oldFinish[oldFinish.index(marker):]
assert transaction==newFinish[newFinish.index(marker):]
oldReturn=block(old,"func returnToSource() async -> SourceReturnOutcome {")
newReturn=block(new,"private func returnToSource(validating validate: () throws -> Void) async rethrows -> SourceReturnOutcome {")
returnMarker="        guard !returning else { return .inProgress }"
retBody=oldReturn[oldReturn.index(returnMarker):];assert retBody==newReturn[newReturn.index(returnMarker):]
suffix="    static func inputValue(_ request: MiniAppInvocation) -> HanlinValue {"
assert old[old.index(suffix):]==new[new.index(suffix):]
assert re.findall(r"^.*public .*",old,re.M)==re.findall(r"^.*public .*",new,re.M)
assert old.count("try Task.checkCancellation()")==new.count("try Task.checkCancellation()")==2
assert "DeferredSourceOpen" not in new
baseRows=json.loads((D/"BASE-COMPARISON.json").read_text())["records"];assert len(baseRows)==24
gitRows=[]
for row in baseRows:
 b=git(["show",base+":"+row["path"]],raw=True)
 retained=(A/"readset"/row["path"]).read_bytes()
 assert b==retained and len(b)==row["bytes"] and sha(b)==row["sha256"],row["path"]
 gitRows.append({"path":row["path"],"bytes":len(b),"sha256":sha(b),"baseAndAuditedSourceExact":True})
assert git(["rev-parse","HEAD"],work=True).strip()==base
live=[]
for rel in [prod,test]:
 b=(W/rel).read_bytes();assert b==(D/"Source"/rel).read_bytes()
 original=git(["show",base+":"+rel],raw=True);assert original==(D/"Original"/rel).read_bytes()
 live.append({"path":rel,"sha256":sha(b),"bytes":len(b),"physicalMode":format(stat.S_IMODE((W/rel).stat().st_mode),"04o")})
patch=git(["diff","--binary",base,"--",prod,test],raw=True,work=True)
assert patch==(D/"PRODUCT.patch").read_bytes()
extra=json.loads((D/"READSET-EXTRA.json").read_text());extraReads=[]
for row in extra["reads"]:
 b=git(["show",base+":"+row["path"]],raw=True);assert len(b)==row["bytes"] and sha(b)==row["sha256"]
 lines=b.decode().splitlines();ranges=[]
 for start,end in row["ranges"]:
  ranges.append({"from":start,"to":end,"lines":[{"line":i+1,"text":lines[i]} for i in range(start-1,min(end,len(lines)))]})
 extraReads.append({"path":row["path"],"bytes":len(b),"sha256":sha(b),"ranges":ranges})
H=pathlib.Path("/mnt/development/projects/evidence/hanlin-fullhost-response-native-3be487f3")
a2ui={}
for name,rel,expected in [
 ("packet","presentation-a2ui-original-generator-source03/SOURCE-MANIFEST.json","db1a7ef04e5ef264f3fe3b19f8ff54c127c87cd4e497115ceacbfdded56b4338"),
 ("authored","presentation-a2ui-original-extraction-source03/MANIFEST.json","4aa3bd0db1d9879dd7691641149734e7e3e3b8538367a032eafbff2b1de6b7d2")]:
 p=H/rel;b=p.read_bytes();assert sha(b)==expected;j=json.loads(b)
 a2ui[name]={"path":str(p),"sha256":sha(b),"keys":list(j),"arrayFields":[{"field":k,"count":len(v)} for k,v in j.items() if isinstance(v,list)]}
 if name=="packet":
  candidates=[v for v in j.values() if isinstance(v,list) and len(v)==837]
  assert len(candidates)==1
  hits=[r for r in candidates[0] if r.get("path") in [prod,test]]
  assert len(hits)==1 and hits[0]["path"]==prod and hits[0]["sha256"]==sha(old.encode())
  a2ui[name]["intersection"]=hits
 else:
  a2ui[name]["sourceFileIndexRows"]=[r for v in j.values() if isinstance(v,list) for r in v if isinstance(r,dict) and "SOURCE-FILES" in str(r.get("path",""))]
out={"status":"PASS_STATIC_IDENTITY_ONLY","manifestSHA256":sha(mb),"all23Rows":rows,"forwardOperations":forwardProof,"reverseOperations":reverseProof,"testInsertionBytes":len(insertion.encode()),"oldTestPrefixBytes":len(oldt[:-2].encode()),"oldMethods":oldMethods,"newMethods":newMethods[12:],"totalAuthoredMethods":len(newMethods),"allSwiftNotRun":True,"unchanged11Routines":functions,"transactionAndPostcommitSuffixSHA256":sha(transaction.encode()),"returnBodySHA256":sha(retBody.encode()),"remainingFileSuffixByteExact":True,"all24BaseReadsetRows":gitRows,"liveSources":live,"liveGitPatchExact":True,"workingHead":base,"workingStatus":git(["status","--porcelain=v1"],work=True),"extraSourceRanges":extraReads,"a2ui":a2ui,"testsExecuted":0,"macCalls":0}
print(json.dumps(out,ensure_ascii=False))
