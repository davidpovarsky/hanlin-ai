from pathlib import Path
import json,hashlib,os,errno,datetime,subprocess,sys,ast,types,re,uuid
root=Path("/Users/m1/builds/hanlin-rich-state-7e906-3be487f3/native-reuse-attempt01")
phase=root/"execution-runtime-packaging02";controller=root/"controller-runtime-packaging02-build";fixture=root/"fixture-runtime-packaging02"
dest=root/"PACKAGING02-BUILD-POSTFLIGHT.json";assert not dest.exists()
def sha(p):return hashlib.sha256(p.read_bytes()).hexdigest()
result_path=phase/"RESULT.json";r=json.loads(result_path.read_text())
cfg=json.loads((controller/"RUN_CONFIG.json").read_text())
assert sha(controller/"RUN_CONFIG.json")=="ef2ca625c06878b0aa1afb1a339b56c9e2e6266d7488220eb33072ab8a4fbf80"
assert sha(controller/"run_phase.py")=="fac9c0360de86273fa1f1e3fc27dfad389fbe20b29d8db3f7dc22ee76f69656b"
for row in cfg["controllerFiles"]:assert sha(controller/row["path"])==row["sha256"]
pids={7718,8869};groups={7718,8869}
def collect(node):
 if isinstance(node,dict):
  for key,value in node.items():
   if isinstance(value,int) and not isinstance(value,bool) and value>1:
    if key.lower() in {"pid","childpid","guardianpid"}:pids.add(value)
    if key.lower() in {"pgid","childpgid","guardianpgid"}:groups.add(value)
   elif key in {"ownGroupPIDs","observedOwnCompilerPIDs"} and isinstance(value,list):
    for v in value:
     if isinstance(v,int) and v>1:pids.add(v)
   collect(value)
 elif isinstance(node,list):
  for value in node:collect(value)
collect(r)
closures=[]
for kind,ids,op in [("pid",pids,os.kill),("pgid",groups,os.killpg)]:
 for ident in sorted(ids):
  try:op(ident,0);state="PRESENT"
  except OSError as exc:state="ABSENT_ESRCH" if exc.errno==errno.ESRCH else "INDETERMINATE_"+str(exc.errno)
  closures.append({"kind":kind,"id":ident,"state":state})
tree=ast.parse((controller/"run_phase.py").read_text())
names={"verify_lookup_inputs","verify_cached_inputs","verify_original_products","read_generated_project","verify_build_inputs"}
nodes=[n for n in tree.body if isinstance(n,ast.FunctionDef) and n.name in names];assert len(nodes)==5
ns={"root":root,"controller":controller,"fixture":fixture,"cfg":cfg,"Path":Path,"json":json,"hashlib":hashlib,"sha":sha,"re":re,"uuid":uuid,"args":types.SimpleNamespace(phase="build",generation_result_sha256="46c1590c45b75ad57dc8451c900253f8ec161f49ebd9672c56dde279a334505d"),"generation_project":fixture/"host/HanlinRichStateLab.xcodeproj","generation_result_path":root/"execution-runtime-packaging02-generate/RESULT.json"}
exec(compile(ast.Module(body=nodes,type_ignores=[]),"<reviewed-readonly-fences>","exec"),ns)
rows=json.loads((fixture/"FIXTURE_COMPLETE_MANIFEST.json").read_text())["files"]
source_ok=all((fixture/row["path"]).is_file() and not (fixture/row["path"]).is_symlink() and (fixture/row["path"]).stat().st_size==row["bytes"] and sha(fixture/row["path"])==row["sha256"] for row in rows)
cached_ok=ns["verify_cached_inputs"]()
unsigned_ok=ns["verify_original_products"]()
generation_ok=ns["verify_build_inputs"]()
guard=r["guardianResult"]
probe=subprocess.run([sys.executable,str(controller/"resource_probe.py"),str(root)],capture_output=True,text=True,timeout=4)
current=json.loads(probe.stdout) if probe.returncode==0 else None
log=phase/"native.log";lines=log.read_text(errors="replace").splitlines()
highlights=[{"line":i+1,"text":line} for i,line in enumerate(lines) if any(token in line for token in ["error:","warning:","CodeSign ","libXCTestBundleInject","BUILD SUCCEEDED","BUILD FAILED","TEST BUILD"])]
report={"utc":datetime.datetime.now(datetime.timezone.utc).isoformat(),"owner":"/root/presentation_sdk","sourceCommit":cfg["sourceCommit"],"resultSHA256":sha(result_path),"nativeLogSHA256":sha(log),"resultStatus":r["status"],"guardianExit":r["guardianExit"],"nativeExit":guard["childReturnCode"],"guardianGroupState":r["guardianGroupObserved"],"childGroupState":r["ownGroupObserved"],"resultErrors":r["errors"],"guardianSignals":guard.get("signals",[]),"guardianTerminationReason":guard.get("terminationReason"),"guardianError":guard.get("error"),"knownProcessIDs":len(pids),"knownProcessGroups":len(groups),"closures":closures,"allReportedProducerIdentitiesAbsent":all(x["state"]=="ABSENT_ESRCH" for x in closures),"sourceFixtureFiles":len(rows),"sourceFixtureUnchanged":source_ok,"cached57AndLookup80Unchanged":cached_ok,"unsigned40Unchanged":unsigned_ok,"generation46cAndExact3FilesUnchanged":generation_ok,"privateSpecAbsent":not(phase/"private-phase-spec.json").exists(),"freshReadOnlyResource":{"code":probe.returncode,"sample":current,"stderr":probe.stderr},"nativeLogHighlights":highlights,"testsExecuted":0,"deviceActions":0,"reviewerPID":os.getpid(),"reviewerPGID":os.getpgrp(),"productSignatureAndRuntimeAcceptance":"PENDING_SEPARATE_REVIEW"}
dest.write_text(json.dumps(report,indent=2)+"\n")
print(json.dumps({"path":str(dest),"sha256":sha(dest),"resultPath":str(result_path),"resultSHA256":sha(result_path),"nativeExit":guard["childReturnCode"],"guardianExit":r["guardianExit"],"status":r["status"],"nativeSeconds":guard.get("elapsedSeconds"),"controllerSeconds":r.get("elapsedSeconds"),"PIDs":len(pids),"PGIDs":len(groups),"allAbsent":report["allReportedProducerIdentitiesAbsent"],"fences":{"source":source_ok,"cache":cached_ok,"unsigned":unsigned_ok,"generation":generation_ok},"privateSpecAbsent":report["privateSpecAbsent"],"errors":r["errors"],"signals":guard.get("signals"),"guardTermination":guard.get("terminationReason"),"guardError":guard.get("error"),"resource":{k:current.get(k) for k in ["utc","pressure","freeBytes","availablePagesEstimateBytes","ownAllocatedBytes","observedOwnCompilerPIDs","swapouts"]} if current else None,"highlights":highlights,"resultKeys":list(r),"guardianKeys":list(guard)},ensure_ascii=False))
