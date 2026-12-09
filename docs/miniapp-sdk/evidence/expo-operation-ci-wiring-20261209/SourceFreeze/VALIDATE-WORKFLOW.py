#!/usr/bin/env python3
"""One-file CI wiring verification. The seven Node tests are never executed."""
import copy, hashlib, json, os, re, stat, subprocess, tempfile, time
from pathlib import Path
import yaml

W=Path("/mnt/development/projects/worktrees/hanlin-expo-audit-ci-wiring-3be487f3")
H=Path("/mnt/development/projects/evidence/hanlin-fullhost-response-native-3be487f3/expo-operation-audit-ci-wiring-source01")
R="41f0a8c45c9256f29550197670ad12e991b9827d"
P=".github/workflows/build-ios26-unsigned-ipa.yml"
NODE_TEST="Scripts/Audit/Tests/expo-operation-contract.test.mjs"
LOG="expo-operation-contract-tests.log"
SETUP="Set up pinned Node for Expo operation contract tests"
TEST="Test Expo operation audit contracts"
V=H/"validation"
E=dict(os.environ,GIT_OPTIONAL_LOCKS="0",GIT_NO_LAZY_FETCH="1")
def sha(b): return hashlib.sha256(b).hexdigest()
def save(p,b):
    p.parent.mkdir(parents=True,exist_ok=True)
    with p.open("xb") as f:f.write(b)
    p.chmod(0o644)
    assert p.read_bytes()==b
    return {"path":str(p),"bytes":len(b),"sha256":sha(b),"mode":"0644"}
def record(p,v):return save(p,(json.dumps(v,ensure_ascii=False,indent=2)+"\n").encode())
def git(*a):
    return subprocess.run(["git","-C",str(W),*a],env=E,capture_output=True,check=True,timeout=15).stdout
def call(a,cwd,env=None,timeout=5):
    start=time.monotonic()
    q=subprocess.run(a,cwd=cwd,env=env,capture_output=True,timeout=timeout)
    return q,{"argv":a,"cwd":str(cwd),"timeoutSeconds":timeout,"returncode":q.returncode,"elapsedSeconds":time.monotonic()-start,
              "closureScope":"subprocess.run returned synchronously; no independent PID/PGID observation"}

assert not V.exists()
V.mkdir()
old=(H/"Original"/P).read_bytes()
new=(W/P).read_bytes()
assert sha(old)=="765215314ed6b7c686d7114450ae0514d42b095ea88a3a775cc020b55c66ec56"
assert sha(new)=="e4ecf61235f78dfec8dff2a687d650d144c17b361af27597c876a47d9d032b96"
assert git("rev-parse","HEAD").decode().strip()==R
assert git("diff","--name-only").decode().splitlines()==[P]
assert not git("diff","--cached","--name-only")
before=yaml.load(old,Loader=yaml.BaseLoader)
after=yaml.load(new,Loader=yaml.BaseLoader)
J="plan-affected-validation"
job=after["jobs"][J];oldjob=before["jobs"][J]
steps=job["steps"];oldsteps=oldjob["steps"]
find=lambda rows,name:next(s for s in rows if s.get("name")==name)
python=find(oldsteps,"Test simulator acceptance runner boundaries")
setup=find(steps,SETUP);test=find(steps,TEST)
phase1=find(after["jobs"]["validate-hanlin-platform-phase1"]["steps"],"Set up pinned baseline Node")
assert job["runs-on"]==oldjob["runs-on"]=="ubuntu-latest"
assert job["timeout-minutes"]==oldjob["timeout-minutes"]=="15"
assert setup["uses"]==phase1["uses"]=="actions/setup-node@v7.1.0"
assert setup["with"]==phase1["with"]=={"node-version":"24.5.0"}
assert setup["if"]==test["if"]==python["if"]
assert setup.keys()=={"name","if","uses","with"}
assert test.keys()=={"name","if","run"}
assert steps.index(next(s for s in steps if s.get("id")=="plan"))<steps.index(setup)<steps.index(test)
assert not any(s.get("name") in {SETUP,TEST} for s in oldsteps)
artifact=find(steps,"Upload validation plan artifact")
oldartifact=find(oldsteps,"Upload validation plan artifact")
assert steps.index(test)<steps.index(artifact)
assert artifact["if"]==oldartifact["if"]=="always()"
assert artifact["with"]["path"]==oldartifact["with"]["path"]+LOG+"\n"
normalized=copy.deepcopy(after)
ns=normalized["jobs"][J]["steps"]
ns[:]=[s for s in ns if s.get("name") not in {SETUP,TEST}]
find(ns,"Upload validation plan artifact")["with"]["path"]=oldartifact["with"]["path"]
assert normalized==before,"Unrelated workflow YAML semantics changed"
reverse=json.loads((H/"REVERSE-OPERATIONS.json").read_bytes())
rev=new.decode()
for op in reversed(reverse["operations"]):
    assert rev.count(op["after"])==op["count"]
    rev=rev.replace(op["after"],op["before"])
assert rev.encode()==old
condition="$"+"{{ steps.plan.outputs.run_ci_router == 'true' || steps.plan.outputs.run_full_validation == 'true' }}"
assert setup["if"]==condition
run=test["run"]
assert run==("set -euo pipefail\n"
             "node --test Scripts/Audit/Tests/expo-operation-contract.test.mjs \\\n"
             "  2>&1 | tee expo-operation-contract-tests.log\n")
table=[{"run_ci_router":r,"run_full_validation":f,"sourceDerivedSelected":r=="true" or f=="true"}
       for r in ("","false","true") for f in ("","false","true")]
paths=[NODE_TEST,"Scripts/Audit/miniapp-expo-operations.mjs",
 "Packages/HanlinExpoRuntime/Sources/HanlinExpoRuntime/HanlinHostServicesModule.swift",
 "Packages/HanlinExpoUI/src/host-services.ts",
 "AI_HLY/Downstream/HostServices/Adapters/ExpoHostServicesAdapter.swift",
 "AI_HLY/Downstream/ProductSplitIntegration/HanlinExternalMiniAppSession.swift",
 "HanlinMiniAppsApp/MiniAppsShortcutIntent.swift",
 "AI_HLY/Downstream/ScriptingPlatform/HanlinScriptingPlatform.swift",
 "Scripts/CI/affected-validation-map.json","Scripts/CI/Tests/test_cache_and_ci_optimization.py",
 "Scripts/CI/plan_affected_validation.py","Scripts/CI/stage_modular_headers.py",
 "Scripts/CI/stage_simulator_fixtures.py","Scripts/CI/generate_performance_report.py","Scripts/CI/xcode_cache_inputs.py"]
inputs=[]
for p in paths:
    b=(W/p).read_bytes()
    assert b==git("show",R+":"+p),p
    inputs.append({"path":p,"bytes":len(b),"sha256":sha(b),"gitRow":git("ls-files","-s","--",p).decode().strip(),
                   "physicalMode":format(stat.S_IMODE((W/p).lstat().st_mode),"04o"),"matchesExactBase":True})
names=re.findall(r"^test\('([^']+)'",(W/NODE_TEST).read_text(),re.M)
assert len(names)==7
semantic={"status":"EXECUTED_PASS_SOURCE_SEMANTICS","yamlVersion":yaml.__version__,"loader":"yaml.BaseLoader",
 "fullWorkflowByteReverseExact":True,"fullWorkflowNormalizedEqualsOriginal":True,
 "jobsCountPreserved":len(before["jobs"]),"oldStepCount":len(oldsteps),"newStepCount":len(steps),
 "existingPythonStepExact":python in steps,"condition":condition,"sourceDerivedConditionTable":table,
 "conditionScope":"Source-derived interpretation only, not a GitHub expression evaluator",
 "nodeSetupMatchesOriginalPhase1":True,"artifactAlwaysAndSettingsPreserved":True,
 "inputsUnchanged":inputs,"existingNodeTests":{"count":7,"names":names,"status":"NOT_RERUN_UNCHANGED"},
 "githubActions":"NOT_RUN"}
record(V/"SOURCE-SEMANTICS.json",semantic)
save(V/"workflow-run-block.sh",run.encode())
syntax,syn=call(["/usr/bin/bash","-n",str(V/"workflow-run-block.sh")],V)
save(V/"bash-syntax.stdout",syntax.stdout);save(V/"bash-syntax.stderr",syntax.stderr)
assert syntax.returncode==0
stub="""#!/usr/bin/bash
printf '%s\\0' "$@" > "$FIXTURE_ARGV_PATH"
printf 'controlled stdout\\n'
printf 'controlled stderr\\n' >&2
exit "$FIXTURE_EXIT"
"""
save(V/"node-stub.fixture",stub.encode())
pipeline=[]
with tempfile.TemporaryDirectory(prefix="expo-audit-wiring-",dir=V) as temp:
    temp_root=Path(temp);bin_dir=temp_root/"bin";bin_dir.mkdir()
    node=bin_dir/"node";node.write_text(stub);node.chmod(0o755)
    for name,code,badlog in [("command-success",0,False),("command-failure",23,False),("log-write-failure",0,True)]:
        cwd=temp_root/name;cwd.mkdir();argv_path=cwd/"argv.bin"
        if badlog:(cwd/LOG).mkdir()
        env=dict(os.environ,PATH=str(bin_dir)+os.pathsep+os.environ["PATH"],FIXTURE_ARGV_PATH=str(argv_path),FIXTURE_EXIT=str(code))
        q,row=call(["/usr/bin/bash","--noprofile","--norc","-e","-o","pipefail",str(V/"workflow-run-block.sh")],cwd,env,5)
        actual=argv_path.read_bytes()
        assert actual==b"--test\0"+NODE_TEST.encode()+b"\0"
        out=V/"pipeline"/name
        row.update({"case":name,"recordingStubOnly":True,"realNodeInvoked":False,"controlledCommandExit":code,
                    "logWriteBlockedByDirectory":badlog,"exactCommandArgv":["--test",NODE_TEST],
                    "stdout":save(out/"stdout.raw",q.stdout),"stderr":save(out/"stderr.raw",q.stderr),"argv":save(out/"argv.raw",actual)})
        if badlog:
            assert q.returncode!=0
            assert b"Is a directory" in q.stderr
            row["log"]={"status":"EXPECTED_WRITE_FAILURE","pathWasDirectory":True}
        else:
            expected=b"controlled stdout\ncontrolled stderr\n"
            assert q.stdout==expected and q.stderr==b""
            assert q.returncode==code
            assert (cwd/LOG).read_bytes()==expected
            row["log"]=save(out/LOG,(cwd/LOG).read_bytes())
        pipeline.append(row)
record(V/"PIPELINE-RESULT.json",{"status":"EXECUTED_PASS_CONTROLLED_SHELL_FIXTURE",
 "scope":"Exact candidate Bash run block, recording node stub and real tee only. No Node tests or GitHub runner.",
 "cases":pipeline,"temporaryFixtureRemovedNormally":not temp_root.exists()})
selector="Scripts.CI.Tests.test_cache_and_ci_optimization.CICacheAndOptimizationTests.test_scenario_v_workflow_yaml_syntax_and_structure_intact"
with tempfile.TemporaryDirectory(prefix="workflow-yaml-test-",dir=V) as tmp:
    env=dict(os.environ,PYTHONDONTWRITEBYTECODE="1",TMPDIR=tmp);env.pop("PYTHONPATH",None)
    q,unit=call(["/usr/bin/python3","-m","unittest","-v",selector],W,env,20)
    unit.update({"selector":selector,"stdout":save(V/"original-yaml-method.stdout",q.stdout),
                 "stderr":save(V/"original-yaml-method.stderr",q.stderr),
                 "environmentDelta":{"PYTHONDONTWRITEBYTECODE":"1","PYTHONPATH":"unset","TMPDIR":tmp},
                 "temporaryContentsAtReturn":sorted(str(x.relative_to(tmp)) for x in Path(tmp).rglob("*")),
                 "nodeTestsExecuted":False})
record(V/"ORIGINAL-YAML-METHOD.json",unit)
assert q.returncode==0 and b"Ran 1 test" in q.stderr and q.stderr.rstrip().endswith(b"OK")
assert (W/P).read_bytes()==new
assert git("diff","--name-only").decode().splitlines()==[P]
assert not git("diff","--cached","--name-only")
assert git("status","--porcelain=v1","--untracked-files=all").decode()==" M "+P+"\n"
check=subprocess.run(["git","-C",str(W),"diff","--check"],capture_output=True,env=E,timeout=10)
assert check.returncode==0
result={"status":"PASS_CHANGED_WORKFLOW_SCOPE","baseCommit":R,"workflowSHA256":sha(new),
 "sourceSemantics":semantic["status"],"bashSyntax":syn,
 "pipelineFixtureCases":3,"pipelineFixtureExitCodes":[r["returncode"] for r in pipeline],
 "originalYAMLMethod":{"status":"EXECUTED_PASS","count":1,"selector":selector,"elapsedSeconds":unit["elapsedSeconds"]},
 "unchangedNodeSeven":"NOT_RERUN","broadPythonCI":"NOT_RUN","githubActions":"NOT_RUN","appleNative":"NOT_RUN",
 "worktreeStatus":"One intended workflow modification, unstaged",
 "diffCheck":{"returncode":check.returncode,"stdout":check.stdout.decode(),"stderr":check.stderr.decode()},
 "closureScope":"Synchronous bounded subprocess returns and normal own fixture cleanup; no independent PID/PGID proof",
 "committed":False,"pushed":False}
receipt=record(V/"RESULT.json",result)
print(json.dumps({"receipt":receipt,"summary":result}))
