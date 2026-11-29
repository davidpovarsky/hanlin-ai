from pathlib import Path
import subprocess,json,hashlib,re,difflib,gzip,datetime,os
H=Path("/mnt/development/projects/evidence/hanlin-two-wave-native-20261126/handoff")
D=H/"widget-components-query-c6d3d3ab-r1"
G="/mnt/development/projects/git-mirrors/hanlin-ai.git"
WT=Path("/mnt/development/projects/worktrees/hanlin-widget-components-query-c6d3d3ab-20261128")
BRANCH="codex/hanlin-widget-components-query-c6d3d3ab-20261128"
BASE="c6d3d3ab2747b7b4b1323a4e2e03d81117ee8d71"
UI="AI_HLYUITests/HanlinEntrypointSystemSurfaceUITests.swift"
def run(args,cwd=None):
 r=subprocess.run(args,cwd=cwd,stdout=subprocess.PIPE,stderr=subprocess.PIPE)
 if r.returncode:raise RuntimeError(json.dumps({"argv":args,"exit":r.returncode,"stdout":r.stdout.decode(),"stderr":r.stderr.decode()}))
 return r.stdout
def git(*a):return run(["git","--git-dir",G,*a])
def wg(*a):return run(["git","-C",str(WT),*a])
def sha(x):return hashlib.sha256(x).hexdigest()
def write(p,b):p.parent.mkdir(parents=True,exist_ok=True);p.write_bytes(b)
inputs=json.loads((D/"helper-inputs.json").read_text())
original=inputs["originalHelper"].encode();replacement=inputs["candidateHelper"].encode()
assert sha(original)=="6f81ca1c07d07608d47cbbecd39e85982a44398965b5b3abafe1cffc1f9c397b"
assert sha(replacement)=="3a25eb635e14d8d93551f839d2ce7e120191354dc76210c23c127cd12244d04a"
before=git("show",BASE+":"+UI)
assert sha(before)=="56249308b733b0d01b055acd90fa3e74cc8f79f665bb70b725ee4fe92b71126b" and len(before)==365253
assert before.count(original)==1
after=before.replace(original,replacement,1)
assert after.count(replacement)==1 and after.replace(replacement,original,1)==before
assert not WT.exists()
assert subprocess.run(["git","--git-dir",G,"show-ref","--verify","--quiet","refs/heads/"+BRANCH]).returncode==1
add=run(["git","--git-dir",G,"worktree","add","--no-checkout","-b",BRANCH,str(WT),BASE])
assert wg("config","--get","extensions.worktreeConfig").decode().strip()=="true"
wg("config","--worktree","core.sparseCheckout","true")
wg("config","--worktree","core.sparseCheckoutCone","false")
gitdir=Path(wg("rev-parse","--absolute-git-dir").decode().strip()).resolve()
sparse=Path(wg("rev-parse","--path-format=absolute","--git-path","info/sparse-checkout").decode().strip()).resolve()
assert sparse==gitdir/"info/sparse-checkout" and sparse!=Path(G)/"info/sparse-checkout"
sparse.parent.mkdir(parents=True,exist_ok=True)
sparse.write_text("/AGENTS.md\n/PROJECT_AGENT_GUIDANCE.md\n/"+UI+"\n")
wg("read-tree","-mu","HEAD")
assert (WT/UI).read_bytes()==before
assert wg("status","--porcelain")==b""
write(WT/UI,after)
changed=wg("diff","--name-only").decode().splitlines();assert changed==[UI]
assert wg("ls-files","--others","--exclude-standard")==b""
patch=wg("diff","--binary","--",UI)
assert b"@@ " in patch
wg("diff","--check")
def member_functions(raw):
 text=raw.decode();result=[]
 for m in re.finditer(r"^    (?:(?:private|fileprivate|public|internal|static|class|override|final|nonisolated)\s+)*func\s+([A-Za-z0-9_]+)\s*\(",text,re.M):
  e=re.search(r"^    }\n",text[m.end():],re.M);assert e
  end=m.end()+e.end();result.append((m.group(1),text[m.start():end]))
 return result
oldf,newf=member_functions(before),member_functions(after)
assert [x[0] for x in oldf]==[x[0] for x in newf]
changedf=[(i,a[0]) for i,(a,b) in enumerate(zip(oldf,newf)) if a[1]!=b[1]]
assert [x[1] for x in changedf]==["widgetComponentPlacement"]
testsBefore=[(n,b) for n,b in oldf if n.startswith("test")]
testsAfter=[(n,b) for n,b in newf if n.startswith("test")]
assert len(testsBefore)==52 and testsBefore==testsAfter
timepat=r"(?:wait\(\s*\d+(?:\.\d+)?|executionTimeAllowance\s*=\s*\d+(?:\.\d+)?|Task\.sleep\([^\n]*|press\(forDuration:\s*\d+(?:\.\d+)?)"
oldtimes=re.findall(timepat,before.decode());newtimes=re.findall(timepat,after.decode());assert oldtimes==newtimes
# All existing require diagnostic messages in the helper remain literal and ordered.
messagepat=r'"(?:[^"\\]|\\.)*"'
oldmessages=re.findall(messagepat,original.decode());newmessages=re.findall(messagepat,replacement.decode());assert oldmessages==newmessages
for name,raw in [("before.swift",before),("candidate.swift",after),("original-helper.swift",original),("candidate-helper.swift",replacement),("source.patch",patch)]:
 write(D/"candidate-r1"/name,raw)
write(D/"candidate-r1/source.patch.gz",gzip.compress(patch,mtime=0))
assert gzip.decompress((D/"candidate-r1/source.patch.gz").read_bytes())==patch
write(D/"candidate-r1/inverse.json",(json.dumps({"sourcePath":UI,"originalHelper":original.decode(),"candidateHelper":replacement.decode(),"rule":"Replace the sole candidate helper occurrence with the exact original helper; equality to the whole base Git blob is required."},indent=2)+"\n").encode())
validation={"recordedAt":datetime.datetime.now(datetime.timezone.utc).isoformat(),"owner":"/root/w2_source_resume","status":"SOURCE_ONLY_FROZEN_CANDIDATE","base":BASE,"baseTree":git("rev-parse",BASE+"^{tree}").decode().strip(),"worktree":str(WT),"branch":BRANCH,"sparsePath":str(sparse),"sourcePath":UI,"baseBlob":git("rev-parse",BASE+":"+UI).decode().strip(),"before":{"bytes":len(before),"sha256":sha(before)},"candidate":{"bytes":len(after),"sha256":sha(after)},"patch":{"bytes":len(patch),"sha256":sha(patch)},"originalHelperSHA256":sha(original),"candidateHelperSHA256":sha(replacement),"wholeFileInverseExact":True,"changedPaths":changed,"suiteMemberFunctionCount":len(oldf),"suiteMemberFunctionParserScope":"four-space UI class member function declarations; complete inverse independently preserves all other bytes","changedOriginalFunctions":["widgetComponentPlacement"],"originalTestBodies":52,"originalTestBodiesByteExact":True,"otherMemberFunctionBodiesByteExact":len(oldf)-1,"allExistingHelperStringLiteralsExact":True,"originalWaitAllowanceSleepPressTokenSequenceExact":True,"timeTokenCount":len(oldtimes),"candidateOrderAndAllCandidatesEvaluated":"The same original query and <=32 limit feed compactMap in the original order; no early return across candidates or early break was introduced.","geometryBoundary":"Cache CGRect values only within one helper invocation. Original live XCUIElements are returned; no cross-call/action/rotation cache or atomic AX snapshot claim.","nativeTests":0,"compilerInvocations":0,"mainCIInvocations":0,"sourceCommit":"NOT_YET_SEALED"}
write(D/"candidate-r1/validation.json",(json.dumps(validation,indent=2)+"\n").encode())
print(json.dumps(validation))
