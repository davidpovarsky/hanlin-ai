from pathlib import Path
import hashlib,json,os,re,stat,subprocess
H=Path("/mnt/development/projects/evidence/hanlin-fullhost-response-native-3be487f3")
D=H/"combined-radial-share-integration01/auditor-linkage-repair01"
W=Path("/mnt/development/projects/worktrees/hanlin-shortcuts-sdk-ingress-3be487f3")
sha=lambda b:hashlib.sha256(b).hexdigest()
mfraw=(D/"MANIFEST.json").read_bytes();assert sha(mfraw)=="c958f26e920dbd382fda945edc4d284d8c6df12ef6a0393995640b410c84b8c4"
mf=json.loads(mfraw);rows=[]
for r in mf["rows"]:
 p=D/r["path"];s=p.lstat();b=p.read_bytes()
 assert stat.S_ISREG(s.st_mode) and not p.is_symlink()
 actual={"path":r["path"],"bytes":len(b),"sha256":sha(b),"mode":stat.S_IMODE(s.st_mode)}
 assert actual==r,(actual,r)
 rows.append(actual)
assert len(rows)==mf["count"]==16 and sum(x["bytes"] for x in rows)==mf["bytes"]==82856
old=(D/"ORIGINAL-auditor.mjs").read_bytes();new=(D/"CANDIDATE-auditor.mjs").read_bytes()
oldline=json.loads((D/"SOURCE-EDIT.json").read_bytes())["oldLine"].encode()
block=(D/"AUDITOR-REPLACEMENT.txt").read_bytes()
assert old.count(oldline)==1 and new.count(block)==1
assert old.replace(oldline,block)==new and new.replace(block,oldline)==old
oldtest=(D/"ORIGINAL-tests.mjs").read_bytes();newtest=(D/"FROZEN-tests.mjs").read_bytes();addition=(D/"TEST-ADDITION.txt").read_bytes()
assert newtest==oldtest+addition
oldnames=re.findall(r"^test\('([^']+)'",oldtest.decode(),re.M);newnames=re.findall(r"^test\('([^']+)'",newtest.decode(),re.M)
assert len(oldnames)==5 and len(newnames)==7 and newnames[:5]==oldnames
plan=json.loads((D/"PLAN.json").read_bytes())
env=dict(os.environ,GIT_OPTIONAL_LOCKS="0",GIT_NO_LAZY_FETCH="1")
def git(args):
 r=subprocess.run(["git","-C",str(W),*args],env=env,stdout=subprocess.PIPE,stderr=subprocess.PIPE,timeout=10)
 assert r.returncode==0,r.stderr.decode()
 return r.stdout
sourcepaths=plan["productPaths"]
baselineGit=[]
for rel,oldb,newb in [(sourcepaths[0],old,new),(sourcepaths[1],oldtest,newtest)]:
 bb=git(["show",plan["integrationBase"]+":"+rel]);assert bb==oldb
 p=W/rel;s=p.lstat();b=p.read_bytes();assert b==newb and stat.S_ISREG(s.st_mode)
 baselineGit.append({"path":rel,"base":plan["integrationBase"],"baseSHA256":sha(bb),"baseGitBlob":git(["rev-parse",plan["integrationBase"]+":"+rel]).decode().strip(),"currentSHA256":sha(b),"bytes":len(b),"physicalMode":f"{stat.S_IMODE(s.st_mode):04o}"})
sessionpath="AI_HLY/Downstream/ProductSplitIntegration/HanlinExternalMiniAppSession.swift"
sp=W/sessionpath; sb=sp.read_bytes()
assert sha(sb)==plan["productionSessionSHA256"]=="28e760cb64a67f024c9e4c721e373a1ad2d88be61be4e5f702550160e79d3213"
approved=git(["show","7c7c9dfd67f838625e998c13dbc74ece23ccdbda:"+sessionpath]);assert approved==sb
text=sb.decode();lines=text.splitlines()
ranges=[]
for needle in ["private typealias LoadOrigin","func load() async","func makeLoadCallbacks(for generation","private func perform(_ operation","private func requireCurrentLoad"]:
 starts=[i for i,l in enumerate(lines) if needle in l]
 assert len(starts)==1,(needle,starts)
 i=starts[0]
 if "typealias" in needle: end=i+1
 else:
  end=next(j+1 for j in range(i+1,len(lines)) if lines[j]=="    }")
 ranges.append({"needle":needle,"from":i+1,"to":end,"text":"\n".join(f"{j+1}: {lines[j]}" for j in range(i,end))})
runs=[]
for label in ["BASELINE","CANDIDATE"]:
 j=json.loads((D/(label+".json")).read_bytes())
 prefix=label.lower();o=(D/(prefix+".stdout")).read_bytes();e=(D/(prefix+".stderr")).read_bytes()
 assert sha(o)==j["stdoutSHA256"] and sha(e)==j["stderrSHA256"]
 assert o.decode()==j["stdout"] and e.decode()==j["stderr"] and j["testSHA256"]==sha(newtest)
 assert j["auditorSHA256"]==sha(old if label=="BASELINE" else new)
 summary={k:j[k] for k in j if k not in ["stdout","stderr"]}
 summary["nodeSummary"]={m.group(1):float(m.group(2)) if m.group(1)=="duration_ms" else int(m.group(2)) for m in re.finditer(r"^ℹ (tests|suites|pass|fail|cancelled|skipped|todo|duration_ms) ([0-9.]+)$",o.decode(),re.M)}
 runs.append(summary)
p=D.parent/"audit-01.RESULT.json";b=p.read_bytes();j=json.loads(b)
print(json.dumps({"manifest":{"path":str(D/"MANIFEST.json"),"sha256":sha(mfraw),"count":len(rows),"payloadBytes":sum(r["bytes"] for r in rows)},"rows":rows,"reversals":{"auditorOneBlockByteExact":True,"testsWholeOriginalPrefixExact":True,"oldAuditorSHA256":sha(old),"newAuditorSHA256":sha(new),"oldTestSHA256":sha(oldtest),"newTestSHA256":sha(newtest),"oldTestNames":oldnames,"newTestNames":newnames[5:],"unchangedAuditorPrefixBytes":old.index(oldline),"unchangedAuditorSuffixBytes":len(old)-old.index(oldline)-len(oldline)},"git":baselineGit,"actualSession":{"path":str(sp),"bytes":len(sb),"sha256":sha(sb),"equalApproved7c7cGitBlob":True,"ranges":ranges},"runs":runs,"initialActualAuditFailure":{"path":str(p),"bytes":len(b),"sha256":sha(b),"value":j},"actions":{"nodeCalls":0,"swiftCalls":0,"candidateImports":0,"testsReplayed":0,"macActions":0,"worktreeWrites":0}},ensure_ascii=False))

