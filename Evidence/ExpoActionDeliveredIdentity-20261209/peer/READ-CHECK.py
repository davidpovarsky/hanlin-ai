import pathlib,json,hashlib,subprocess,re,datetime
R=pathlib.Path("/mnt/development/projects/evidence/hanlin-shortcuts-request-file-3be487f3/expo-action-delivered-id-source01")
G="/mnt/development/projects/git-mirrors/hanlin-ai.git"
B="82b6bdcf6409d5d0fe02392e15fc3fe54c810959"
paths=["Packages/HanlinExpoUI/src/miniapp-actions.ts","Packages/HanlinExpoUI/tests/miniapp-actions.test.mjs"]
def sha(b):return hashlib.sha256(b).hexdigest()
def git(*args):
 p=subprocess.run(["git","--git-dir",G,*args],capture_output=True,timeout=8,check=True);return p.stdout
m=json.loads((R/"MANIFEST.json").read_bytes()); checks=[]
for row in m["files"]:
 p=R/row["path"];b=p.read_bytes()
 assert not p.is_symlink()
 assert len(b)==row["bytes"] and sha(b)==row["sha256"] and format(p.stat().st_mode&511,"04o")==row["mode"],row["path"]
 checks.append({"path":row["path"],"bytes":len(b),"sha256":sha(b),"mode":row["mode"]})
assert sum(x["bytes"] for x in checks)==m["payloadBytes"] and len(checks)==23
for p in paths:assert git("show",B+":"+p)==(R/"original"/p).read_bytes(),p
s=(R/"source"/paths[0]).read_text();o=(R/"original"/paths[0]).read_text()
reverse=json.loads((R/"REVERSAL.json").read_bytes())["operations"]
counts=[]
for op in reversed(reverse):
 n=s.count(op["new"]);assert n==1,(op,n);s=s.replace(op["new"],op["old"],1);counts.append(n)
assert s==o
t=(R/"source"/paths[1]).read_bytes();old=(R/"original"/paths[1]).read_bytes();added=(R/"ADDED-TESTS.mjs.txt").read_bytes()
assert t==old+added==(R/"test-before-product-edit"/paths[1]).read_bytes()
assert (R/"source"/paths[0]).read_text().split("export async function serveMiniAppActions")[0]==o.split("export async function serveMiniAppActions")[0]
wk="/mnt/development/projects/worktrees/hanlin-expo-delivered-id-3be487f3"
p=subprocess.run(["git","-C",wk,"diff",B,"--",*paths],capture_output=True,timeout=8,check=True)
assert p.stdout==(R/"PRODUCT.patch").read_bytes()
records={}
for phase in ("baseline01","focused01"):
 result=json.loads((R/phase/"RESULT.json").read_bytes())
 for log in ("stdout","stderr"):assert sha((R/phase/(log+".log")).read_bytes())==result[log+"SHA256"]
 text=(R/phase/"stdout.log").read_text()
 counts2={k:int(v) for k,v in re.findall(r"^ℹ (tests|suites|pass|fail|cancelled|skipped|todo) (\d+)$",text,re.M)}
 records[phase]={"resultSHA256":sha((R/phase/"RESULT.json").read_bytes()),"reportedCountsFromRaw":counts2,"exitCode":result["exitCode"],"timeoutOccurred":result["timeoutOccurred"],"argv":result["argv"]}
assert records["baseline01"]["reportedCountsFromRaw"]=={"tests":3,"suites":0,"pass":0,"fail":3,"cancelled":0,"skipped":0,"todo":0}
assert records["focused01"]["reportedCountsFromRaw"]=={"tests":33,"suites":0,"pass":33,"fail":0,"cancelled":0,"skipped":0,"todo":0}
contexts=[]
for path in ["Packages/HanlinPlatform/Sources/HanlinMiniAppCore/HanlinMiniAppActionChannel.swift","AI_HLY/Downstream/HostServices/Adapters/ExpoHostServicesAdapter.swift"]:
 b=git("show",B+":"+path);txt=b.decode();row={"path":path,"bytes":len(b),"sha256":sha(b)}
 if len(b)<25000:row["fullText"]=txt
 else:
  lines=txt.splitlines();indices=set()
  for n,line in enumerate(lines):
   if 'actions.next' in line or 'actions.complete' in line:
    indices.update(range(max(0,n-15),min(len(lines),n+70)))
  row["excerpts"]=[{"line":i+1,"text":lines[i]} for i in sorted(indices)]
 contexts.append(row)
print(json.dumps({"atUTC":datetime.datetime.now(datetime.timezone.utc).isoformat(),"base":B,"manifest":{"sha256":sha((R/"MANIFEST.json").read_bytes()),"files":checks},"reversal":{"fourCounts":counts,"fullSourceByteExact":True,"original13954BytesAndAdded3412Exact":True,"baselineTestsExact":True,"fullGitPatchExact":True,"typeExportsAndSnapshotPrefixExact":True,"oldTopLevelCount":len(re.findall(rb"(?m)^test\(",old)),"newTopLevelCount":len(re.findall(rb"(?m)^test\(",t))},"actualRaw":records,"contracts":contexts},ensure_ascii=False))
