from pathlib import Path
import ast,copy,difflib,hashlib,json
DATA=json.loads("{\"baselines\":[{\"bytes\":4219,\"gitBlob\":\"68fc7d1486d8dfd628f289ce654d6161649b94c5\",\"label\":\"Node1\",\"ref\":\"05196b9e80ab58835b1232cb5db2c62870404142:docs/runtime/linux/nodejs-template-source-20261209/outer-preparation/dispatch.py\",\"sha256\":\"59380dc67a8907fbf71886c790fceac954504479db5de5bdbe5725cf3c8ae7fe\",\"source\":\"import pathlib,subprocess,hashlib,json,datetime,os,signal,time,shutil,sys\\nwork=pathlib.Path('/Users/m1/builds/hanlin-linux-nodejs-template-source-ff770f81')\\nsource=work/'docs/runtime/linux/nodejs-template-source-20261209/collect_support.py'\\nspec=source.parent/'specification.json'\\nreview=source.parent/'/Users/m1/builds/hanlin-linux-nodejs-template-source-review-ff770f81/closed/nodejs-template-source-review.json'\\nexpectedHead='50e3ad1d00186ee1352b26899f11b6e7c7ad2113'\\nexpectedSource='48946f3832a048ebe86933e37094510c611409c78c4d7f712d425f899cc6b865'\\nexpectedSpec='db4312b5835445558d86fb630e3723c2d5fb7efc2772a128192013bd69faea3e'\\nexpectedReview='d9a901d1c79d8339d729ab2966594182ad8b1240e7601a6380b18cb4321f0add'\\nout=pathlib.Path('/Users/m1/builds/hanlin-linux-nodejs-template-local-inputs-ff770f81-r1')\\nouter=pathlib.Path('/Users/m1/builds/hanlin-linux-nodejs-template-local-inputs-dispatch-ff770f81')\\nassert hashlib.sha256(source.read_bytes()).hexdigest()==expectedSource\\nassert hashlib.sha256(spec.read_bytes()).hexdigest()==expectedSpec\\nassert hashlib.sha256(review.read_bytes()).hexdigest()==expectedReview\\nassert subprocess.check_output(['git','rev-parse','HEAD'],cwd=work,text=True).strip()==expectedHead\\nassert not subprocess.check_output(['git','status','--porcelain'],cwd=work).strip()\\nassert not out.exists() and not out.is_symlink()\\nassert not outer.exists()\\nos.umask(0o077)\\nouter.mkdir(mode=0o700);(outer/'tmp').mkdir()\\n(outer/'.storage-pin').write_text('conv-ff770f81be75451e8b0afb40f1d7e7da original nodejs template local-input source custody; root owns archival\\\\n')\\n(outer/'dispatch.py').write_bytes(pathlib.Path(__file__).read_bytes())\\nshutil.copyfile(review,outer/'independent-source-review.json')\\nenv={'PATH':'/usr/bin:/bin:/usr/sbin:/sbin','LANG':'C','LC_ALL':'C','PYTHONDONTWRITEBYTECODE':'1','PYTHONNOUSERSITE':'1','GIT_CONFIG_NOSYSTEM':'1','GIT_CONFIG_GLOBAL':'/dev/null','GIT_TERMINAL_PROMPT':'0','TMPDIR':str(outer/'tmp')}\\nargv=['/usr/bin/nice','-n','19','/Applications/Xcode.app/Contents/Developer/usr/bin/python3',str(source),'--execute-authorized-once','--expected-commit',expectedHead,'--expected-spec-sha256',expectedSpec]\\nstarted=datetime.datetime.now(datetime.timezone.utc).isoformat();t0=time.monotonic()\\nrecord={'schema':1,'unit':'UNIT6_NODEJS_TEMPLATE_ORIGINAL_LOCAL_INPUTS','startedUTC':started,'argv':argv,'cwd':str(work),'environment':env,'expectedCommit':expectedHead,'collectorSHA256':expectedSource,'specSHA256':expectedSpec,'independentSourceReviewSHA256':expectedReview,'outerProcessDeadlineSeconds':600,'terminationGraceSeconds':10,'killGraceSeconds':5,'retryCount':0,'actions':[]}\\n(outer/'dispatch-start.json').write_text(json.dumps(record,indent=2,sort_keys=True)+'\\\\n')\\nwith (outer/'collector.stdout').open('xb') as stdout,(outer/'collector.stderr').open('xb') as stderr:\\n p=subprocess.Popen(argv,cwd=work,env=env,stdout=stdout,stderr=stderr,start_new_session=True)\\n record['pid']=p.pid;record['pgid']=os.getpgid(p.pid)\\n try:\\n  record['exitCode']=p.wait(timeout=600)\\n except subprocess.TimeoutExpired:\\n  record['outerTimedOut']=True\\n  for sig,grace in [(signal.SIGTERM,10),(signal.SIGKILL,5)]:\\n   if p.poll() is not None:break\\n   try:\\n    if os.getpgid(p.pid)==p.pid:\\n     os.killpg(p.pid,sig);record['actions'].append({'signal':int(sig),'ownedPGID':p.pid})\\n   except ProcessLookupError:pass\\n   try:record['exitCode']=p.wait(timeout=grace)\\n   except subprocess.TimeoutExpired:continue\\n  record['exitCode']=p.poll()\\nrecord['finishedUTC']=datetime.datetime.now(datetime.timezone.utc).isoformat();record['elapsedSeconds']=time.monotonic()-t0\\nrecord['ownedLeaderExited']=p.poll() is not None\\nfor name in ['collector.stdout','collector.stderr']:\\n b=(outer/name).read_bytes();record[name]={'bytes':len(b),'sha256':hashlib.sha256(b).hexdigest()}\\nrecord['sourceUnchangedAfter']=hashlib.sha256(source.read_bytes()).hexdigest()==expectedSource\\nrecord['specUnchangedAfter']=hashlib.sha256(spec.read_bytes()).hexdigest()==expectedSpec\\n(outer/'dispatch-result.json').write_text(json.dumps(record,indent=2,sort_keys=True)+'\\\\n')\\nprint(json.dumps(record,sort_keys=True))\\nsys.exit(0 if record.get('exitCode')==0 and record['ownedLeaderExited'] and not record.get('outerTimedOut') else 1)\\n\"},{\"bytes\":4117,\"gitBlob\":\"db16c72c063a963514c42c0f59c2f33ff7c4dac1\",\"label\":\"UNIT6\",\"ref\":\"e18bc0373c4f4316cf3165fa585e91613e584f52:docs/runtime/linux/musl-local-inputs-unit6-20261208/execution/dispatch/dispatch.py\",\"sha256\":\"bc5487757e3d80cdab85af86409acbdcda890513d362f2d711dc18505e3df87e\",\"source\":\"import pathlib,subprocess,hashlib,json,datetime,os,signal,time,shutil,sys\\nwork=pathlib.Path('/Users/m1/builds/hanlin-linux-ci-controls-ff770f81')\\nsource=work/'docs/runtime/linux/musl-local-inputs-unit6-20261208/collect_support.py'\\nspec=source.parent/'specification.json'\\nreview=source.parent/'source-review/closed/musl-unit6-source-review.json'\\nexpectedHead='8d0ae363524dfd3f16233b7bad224a4143b963a6'\\nexpectedSource='6017fd1cffa47b46995cd72091972c97df38bda3f4cc6e5e14f940075c49d9eb'\\nexpectedSpec='44ef15c95cc84c0838e826d0b79d42b9833fc5e7bf24fe92d40a50acc3442da6'\\nexpectedReview='9fea47dde542b3e277afba9cbd9bfcfe41de3712dd3e163f97feaa80a4188b5e'\\nout=pathlib.Path('/Users/m1/builds/hanlin-linux-musl-local-inputs-ff770f81-r1')\\nouter=pathlib.Path('/Users/m1/builds/hanlin-linux-musl-local-inputs-unit6-dispatch-ff770f81')\\nassert hashlib.sha256(source.read_bytes()).hexdigest()==expectedSource\\nassert hashlib.sha256(spec.read_bytes()).hexdigest()==expectedSpec\\nassert hashlib.sha256(review.read_bytes()).hexdigest()==expectedReview\\nassert subprocess.check_output(['git','rev-parse','HEAD'],cwd=work,text=True).strip()==expectedHead\\nassert not subprocess.check_output(['git','status','--porcelain'],cwd=work).strip()\\nassert not out.exists() and not out.is_symlink()\\nassert not outer.exists()\\nos.umask(0o077)\\nouter.mkdir(mode=0o700);(outer/'tmp').mkdir()\\n(outer/'.storage-pin').write_text('conv-ff770f81be75451e8b0afb40f1d7e7da UNIT6 original musl local-input source custody; root owns archival\\\\n')\\n(outer/'dispatch.py').write_bytes(pathlib.Path(__file__).read_bytes())\\nshutil.copyfile(review,outer/'independent-source-review.json')\\nenv={'PATH':'/usr/bin:/bin:/usr/sbin:/sbin','LANG':'C','LC_ALL':'C','PYTHONDONTWRITEBYTECODE':'1','PYTHONNOUSERSITE':'1','GIT_CONFIG_NOSYSTEM':'1','GIT_CONFIG_GLOBAL':'/dev/null','GIT_TERMINAL_PROMPT':'0','TMPDIR':str(outer/'tmp')}\\nargv=['/usr/bin/nice','-n','19','/Applications/Xcode.app/Contents/Developer/usr/bin/python3',str(source),'--execute-authorized-once','--expected-commit',expectedHead,'--expected-spec-sha256',expectedSpec]\\nstarted=datetime.datetime.now(datetime.timezone.utc).isoformat();t0=time.monotonic()\\nrecord={'schema':1,'unit':'UNIT6_MUSL_ORIGINAL_LOCAL_INPUTS','startedUTC':started,'argv':argv,'cwd':str(work),'environment':env,'expectedCommit':expectedHead,'collectorSHA256':expectedSource,'specSHA256':expectedSpec,'independentSourceReviewSHA256':expectedReview,'outerProcessDeadlineSeconds':600,'terminationGraceSeconds':10,'killGraceSeconds':5,'retryCount':0,'actions':[]}\\n(outer/'dispatch-start.json').write_text(json.dumps(record,indent=2,sort_keys=True)+'\\\\n')\\nwith (outer/'collector.stdout').open('xb') as stdout,(outer/'collector.stderr').open('xb') as stderr:\\n p=subprocess.Popen(argv,cwd=work,env=env,stdout=stdout,stderr=stderr,start_new_session=True)\\n record['pid']=p.pid;record['pgid']=os.getpgid(p.pid)\\n try:\\n  record['exitCode']=p.wait(timeout=600)\\n except subprocess.TimeoutExpired:\\n  record['outerTimedOut']=True\\n  for sig,grace in [(signal.SIGTERM,10),(signal.SIGKILL,5)]:\\n   if p.poll() is not None:break\\n   try:\\n    if os.getpgid(p.pid)==p.pid:\\n     os.killpg(p.pid,sig);record['actions'].append({'signal':int(sig),'ownedPGID':p.pid})\\n   except ProcessLookupError:pass\\n   try:record['exitCode']=p.wait(timeout=grace)\\n   except subprocess.TimeoutExpired:continue\\n  record['exitCode']=p.poll()\\nrecord['finishedUTC']=datetime.datetime.now(datetime.timezone.utc).isoformat();record['elapsedSeconds']=time.monotonic()-t0\\nrecord['ownedLeaderExited']=p.poll() is not None\\nfor name in ['collector.stdout','collector.stderr']:\\n b=(outer/name).read_bytes();record[name]={'bytes':len(b),'sha256':hashlib.sha256(b).hexdigest()}\\nrecord['sourceUnchangedAfter']=hashlib.sha256(source.read_bytes()).hexdigest()==expectedSource\\nrecord['specUnchangedAfter']=hashlib.sha256(spec.read_bytes()).hexdigest()==expectedSpec\\n(outer/'dispatch-result.json').write_text(json.dumps(record,indent=2,sort_keys=True)+'\\\\n')\\nprint(json.dumps(record,sort_keys=True))\\nsys.exit(0 if record.get('exitCode')==0 and record['ownedLeaderExited'] and not record.get('outerTimedOut') else 1)\\n\"}],\"peer\":{\"bytes\":10177,\"path\":\"/Users/m1/builds/hanlin-linux-alpine-key18-source-review-ff770f81/closed/alpine-key18-source-review.json\",\"sha256\":\"8e3b964e7e1845c7cbc4f50fb6ee05928aec913ff4ddaf0aab09eec1546b6144\"},\"peerManifest\":{\"bytes\":1514,\"path\":\"/Users/m1/builds/hanlin-linux-alpine-key18-source-review-ff770f81/closed/manifest.json\",\"sha256\":\"979c3091c607869b20a06436b046f52fe616b71067c4083b8c94cd3d8ddeb95d\"}}")
B=Path("/Users/m1/builds/hanlin-linux-alpine-key18-outer-preparation-ff770f81")
items={x["label"]:x for x in DATA["baselines"]}
for x in items.values():assert len(x["source"].encode())==x["bytes"] and hashlib.sha256(x["source"].encode()).hexdigest()==x["sha256"]
old=items["Node1"]["source"];unit6=items["UNIT6"]["source"]
new_head="6153e1a741a0dc55bfa33bed65071bbb2b92360c"
new_source="9b2ed70d10eca8797efad14130d59b965a4bbdbe84049ae3136b7e9177b14bc4"
new_spec="cc221cd6610e0b657ca07b5ed92fcf58f8e1bf63c08b92ef8d2278a298e0b091"
new_peer="8e3b964e7e1845c7cbc4f50fb6ee05928aec913ff4ddaf0aab09eec1546b6144"
work="/Users/m1/builds/hanlin-linux-alpine-key18-source-ff770f81"
prefix="docs/runtime/linux/alpine-key18-source-20261209"
review="/Users/m1/builds/hanlin-linux-alpine-key18-source-review-ff770f81/closed/alpine-key18-source-review.json"
output="/Users/m1/builds/hanlin-linux-alpine-key18-local-inputs-ff770f81-r1"
outer="/Users/m1/builds/hanlin-linux-alpine-key18-local-inputs-dispatch-ff770f81"
assert DATA["peer"]["path"]==review and DATA["peer"]["sha256"]==new_peer and DATA["peer"]["bytes"]==10177
pairs=[
("/Users/m1/builds/hanlin-linux-nodejs-template-source-ff770f81",work),
("docs/runtime/linux/nodejs-template-source-20261209/collect_support.py",prefix+"/collect_support.py"),
("/Users/m1/builds/hanlin-linux-nodejs-template-source-review-ff770f81/closed/nodejs-template-source-review.json",review),
("50e3ad1d00186ee1352b26899f11b6e7c7ad2113",new_head),
("48946f3832a048ebe86933e37094510c611409c78c4d7f712d425f899cc6b865",new_source),
("db4312b5835445558d86fb630e3723c2d5fb7efc2772a128192013bd69faea3e",new_spec),
("d9a901d1c79d8339d729ab2966594182ad8b1240e7601a6380b18cb4321f0add",new_peer),
("/Users/m1/builds/hanlin-linux-nodejs-template-local-inputs-ff770f81-r1",output),
("/Users/m1/builds/hanlin-linux-nodejs-template-local-inputs-dispatch-ff770f81",outer),
("conv-ff770f81be75451e8b0afb40f1d7e7da original nodejs template local-input source custody; root owns archival\n","conv-ff770f81be75451e8b0afb40f1d7e7da original Alpine key18 local-input source custody; root owns archival\n"),
("UNIT6_NODEJS_TEMPLATE_ORIGINAL_LOCAL_INPUTS","UNIT6_ALPINE_KEY18_ORIGINAL_LOCAL_INPUTS")]
new=old;changes=[]
for a,b in pairs:
 token=repr(a);replacement=repr(b)
 assert new.count(token)==1,(a,new.count(token))
 new=new.replace(token,replacement)
 changes.append({"before":a,"after":b,"literalOccurrences":1})
oldtree=ast.parse(old);newtree=ast.parse(new);unit6tree=ast.parse(unit6)
class Normal(ast.NodeTransformer):
 def visit_Constant(self,n):
  return ast.copy_location(ast.Constant(value="<string>"),n) if isinstance(n.value,str) else n
def norm(t):return ast.dump(Normal().visit(copy.deepcopy(t)),include_attributes=False)
assert norm(oldtree)==norm(newtree)==norm(unit6tree)
def imports(t):return [ast.dump(n,include_attributes=False) for n in t.body if isinstance(n,(ast.Import,ast.ImportFrom))]
assert imports(oldtree)==imports(newtree)==imports(unit6tree)
oldstr=[n.value for n in ast.walk(oldtree) if isinstance(n,ast.Constant) and isinstance(n.value,str)]
newstr=[n.value for n in ast.walk(newtree) if isinstance(n,ast.Constant) and isinstance(n.value,str)]
assert len(oldstr)==len(newstr)
actual_pairs=[(a,b) for a,b in zip(oldstr,newstr) if a!=b]
assert len(actual_pairs)==11 and set(actual_pairs)==set(pairs)
assert not [n for n in ast.walk(newtree) if isinstance(n,(ast.FunctionDef,ast.AsyncFunctionDef,ast.ClassDef))]
assert "'--expected-spec-sha256'" in new and "'--expected-plan-sha256'" not in new
assert "p.wait(timeout=600)" in new and "[(signal.SIGTERM,10),(signal.SIGKILL,5)]" in new
assert "start_new_session=True" in new
delta="".join(difflib.unified_diff(old.splitlines(True),new.splitlines(True),fromfile="original-node1/dispatch.py",tofile="alpine-key18/dispatch.py"))
B.mkdir(exist_ok=False)
def h(raw):return hashlib.sha256(raw).hexdigest()
def enc(v):return (json.dumps(v,sort_keys=True,indent=2)+"\n").encode()
def save(name,raw):
 p=B/name
 with p.open("xb") as f:f.write(raw)
 return {"path":name,"bytes":len(raw),"sha256":h(raw)}
saved=[]
saved.append(save("original-node1-outer.py.txt",old.encode()))
saved.append(save("original-unit6-outer.py.txt",unit6.encode()))
dispatch_id=save("dispatch.py",new.encode());saved.append(dispatch_id)
delta_id=save("source-delta.patch",delta.encode());saved.append(delta_id)
saved.append(save("literal-changes.json",enc({"schema":1,"changes":changes,"distinctStringChanges":11,"occurrences":11,"otherByteChanges":False})))
reuse={
"schema":1,"status":"SOURCE_ONLY_PREPARED_NOT_EXECUTED",
"baselineNode1":{k:v for k,v in items["Node1"].items() if k!="source"},
"originalUNIT6":{k:v for k,v in items["UNIT6"].items() if k!="source"},
"newDispatcher":dispatch_id,"literalChanges":11,
"importsEqual":True,"completeNonStringASTEqualToNode1":True,"completeNonStringASTEqualToOriginalUNIT6":True,
"functionOrClassDefinitions":0,"newControllerOrSchedulerOrHelperAdded":False,
"commandControlAndProcessGroupCleanupUnchanged":True,
"reviewPathOperand":"Preserved source.parent / absolute-string operand. Path semantics select the fixed absolute reviewed peer path; no peer-body copy is made by preparation.",
"atFutureExecutionOriginalBehavior":"Original outer copies the exact peer into its own execution directory, retaining the original independent-source-review.json filename.",
"reviewDigestIsNewKEY18PeerNotPriorNodeApproval":True,
"specCLI":"--expected-spec-sha256",
"bounds":{"collectorWorkSeconds":570,"collectorCloseoutReserveSeconds":30,"outerSeconds":600,"SentinelSeconds":660,"TERMGraceSeconds":10,"KILLGraceSeconds":5},
"minimalEnvironmentAndNice19Unchanged":True,"retryCount":0,
"collectorImportedOrExecuted":False,"actualPathsCreatedOrProbed":False,"capacityOrProcessProbe":False,
"rootGitOrSourceWorktreeMutated":False,"dispatchAuthorizedByThisPreparation":False}
saved.append(save("reuse-analysis.json",enc(reuse)))
plan={
"schema":1,"profile":"alpine-key18","unit":"UNIT6_ALPINE_KEY18_ORIGINAL_LOCAL_INPUTS",
"status":"SOURCE_PREPARED_ACTUAL_NOT_RUN","rootSoleDispatcher":True,
"sourceWorktree":work,"sourcePrefix":prefix,"expectedControllerCommit":new_head,
"collector":{"path":work+"/"+prefix+"/collect_support.py","bytes":41247,"sha256":new_source},
"specification":{"path":work+"/"+prefix+"/specification.json","bytes":16457,"sha256":new_spec},
"sourcePeer":DATA["peer"],"sourcePeerManifest":DATA["peerManifest"],
"preparedDispatcher":dict(dispatch_id,absolutePath=str(B/"dispatch.py")),
"plannedOutputRoot":output,"plannedOuterRoot":outer,
"plannedOriginalArgv":["/usr/bin/nice","-n","19","/Applications/Xcode.app/Contents/Developer/usr/bin/python3",work+"/"+prefix+"/collect_support.py","--execute-authorized-once","--expected-commit",new_head,"--expected-spec-sha256",new_spec],
"fixedSequentialRequests":18,"requestSeconds":20,"workSeconds":570,"closeoutReserveSeconds":30,
"outerSeconds":600,"SentinelSeconds":660,"TERMGraceSeconds":10,"KILLGraceSeconds":5,
"proposedEnvelope":{"ownedBytes":67108864,"marginBytes":67108864,"totalBytes":134217728,"actualCapacityObserved":False},
"freshOutputAbsenceAndCleanSource":"Checked only by the original outer/collector during a separately root-authorized future operation; not probed by this preparation.",
"noRetriesOrAlternateOrRedirect":True,
"actualAuthorization":"NOT_PROVIDED",
"actualOutputOrOuterCreatedOrProbed":False,"originalGuardInvoked":False,"tests":0,"networkRequests":0,
"keyBodyReadOrParsingImportSignatureTrustChange":False,
"rootMustReconcileActualAcceptedCustodyBeforeResultIntake":True,
"acceptance":{"G0Approved":False,"G1Approved":False,"productAcceptance":False,"securityClearance":False,"licenseClearance":False,"distributionAllowed":False}}
saved.append(save("plan.json",enc(plan)))
readme="""# Original KEY18 outer, source preparation only

This private preparation adapts the exact closed Node1 outer (SHA256 59380dc67a8907fbf71886c790fceac954504479db5de5bdbe5725cf3c8ae7fe), whose original UNIT6 lineage is bc5487757e3d80cdab85af86409acbdcda890513d362f2d711dc18505e3df87e. Eleven string literals change. Imports and the complete non-string AST remain equal to both baselines; no helper, scheduler or execution branch is introduced.

The future operation is fixed to source6153e1a7, collector9b2ed70d, spec cc221cd6 and the newly closed KEY18 source peer8e3b964e. The exact paths and full identities are in plan.json. The absolute peer operand preserves the existing Path expression semantics; preparation does not duplicate the peer body.

Original command and cleanup limits remain: 570seconds collector work plus30seconds closure,600seconds outer wait, TERM10seconds/KILL5seconds and660seconds proposed Sentinel timeout. The minimal environment, nice19, new owned process session and no retry behavior are unchanged.

Only this preparation directory was created. No collector/helper import, request, test, key-body operation, capacity/process observation, actual output-path probe or Git/source mutation occurred. The planned source repository must remain at the frozen clean HEAD and both output directories must be fresh at actual dispatch. Root alone performs fresh input/capacity checks, authorization and execution. No key trust, signature, licensing, security, product or distribution acceptance follows from this preparation.
"""
saved.append(save("README.md",readme.encode()))
saved.append(save("prepare_outer.py",Path(__file__).read_bytes()))
manifest={"schema":1,"scope":"Private source-only outer preparation; all payloads except this manifest.","fileCount":len(saved),"totalBytes":sum(x["bytes"] for x in saved),"files":saved,"actualExecution":"NOT_RUN","sourceOrRootMutation":False}
manifest_id=save("manifest.json",enc(manifest))
for p in B.iterdir():
 if p.is_file():p.chmod(0o444)
B.chmod(0o555)
print(json.dumps({"status":"SOURCE_ONLY_FROZEN","preparationRoot":str(B),"dispatch":dispatch_id,"delta":delta_id,"manifest":manifest_id,"fileCountIncludingManifest":len(saved)+1,"totalBytesIncludingManifest":manifest["totalBytes"]+manifest_id["bytes"],"literalChanges":11,"nonStringASTEqual":True,"unit":plan["unit"],"actualAuthorization":"NOT_PROVIDED","actualPathsCreatedOrProbed":False},sort_keys=True))
