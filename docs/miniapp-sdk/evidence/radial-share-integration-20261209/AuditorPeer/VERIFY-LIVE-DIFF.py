from pathlib import Path
import hashlib,json,os,subprocess
W=Path("/mnt/development/projects/worktrees/hanlin-shortcuts-sdk-ingress-3be487f3")
D=Path("/mnt/development/projects/evidence/hanlin-fullhost-response-native-3be487f3/combined-radial-share-integration01/auditor-linkage-repair01")
env=dict(os.environ,GIT_OPTIONAL_LOCKS="0",GIT_NO_LAZY_FETCH="1")
def g(args):
 r=subprocess.run(["git","-C",str(W),*args],env=env,stdout=subprocess.PIPE,stderr=subprocess.PIPE,timeout=10)
 assert r.returncode==0,r.stderr.decode()
 return r.stdout
plan=json.loads((D/"PLAN.json").read_bytes())
raw=g(["diff","--no-ext-diff","--no-color",plan["integrationBase"],"--",*plan["productPaths"]])
patch=(D/"PRODUCT.patch").read_bytes()
assert raw==patch
audit=json.loads((D.parent/"audit-01.RESULT.json").read_bytes())
assert hashlib.sha256(audit["stdout"].encode()).hexdigest()==audit["stdoutSHA256"]
assert hashlib.sha256(audit["stderr"].encode()).hexdigest()==audit["stderrSHA256"]
print(json.dumps({"gitHead":g(["rev-parse","HEAD"]).decode().strip(),"base":plan["integrationBase"],"paths":plan["productPaths"],"fullBaseGitDiffByteExactToFrozenPatch":True,"patchSHA256":hashlib.sha256(raw).hexdigest(),"patchBytes":len(raw),"selectedStatus":g(["status","--porcelain=v1","--",*plan["productPaths"]]).decode(),"initialAuditEmbeddedStdoutStderrHashesExact":True,"noWorktreeOrIndexWrites":True}))

