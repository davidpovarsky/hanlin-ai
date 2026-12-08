"""Source-only mechanical bindings from saved R2 and accepted R1 records."""
from pathlib import Path
import json, ast, hashlib, datetime

BASE=Path(__file__).resolve().parent
ROOT=BASE.parent
def load(path):
    envelope=json.loads(path.read_text())
    assert envelope["toolResult"]["returncode"]==0
    return json.loads(envelope["toolResult"]["output"])
def sha(b):return hashlib.sha256(b).hexdigest()
a=load(BASE/"frozen-source-delta-and-full-spec.json")
b=load(BASE/"frozen-documentation-and-unchanged-git-identities.json")
old=load(ROOT/"simulator-0804-dispatch-observations/frozen-successor-delta-and-source-binding.json")
p="Scripts/Runtime/linux-poc/simulator/candidate-0804/dispatch.py"
oldsource=next(x for x in old["files"] if x["path"]==p)
assert sha(oldsource["text"].encode())==a["baselineSource"]["sha256"]=="2ceeae831875cba217a9eff9559520ed1ea104d6cdc1bec738f8e551e1806f07"
spec=json.loads(a["specification"]["text"])
assert sha(a["specification"]["text"].encode())=="9506b96bf8c6ff3f15b06e5fb50cdc59a4b162eb6bd147096c85f09f7902fdf6"
assert a["source"]["sha256"]=="778138eefdf7757e66d68a408fb97e807f38f754bf2ee5f910a7795e5f802284"
assert a["newCommit"]==b["commit"]=="c56ced0b0025004157fbd6394fa7912a56e8d3c2"
assert a["fullStatus"]=="?? .storage-pin\n"
docs={x["relative"]:x for x in b["documents"]}
assert len(docs)==13
for x in docs.values():
    raw=x["text"].encode()
    assert len(raw)==x["bytes"] and sha(raw)==x["sha256"]
meta={x["relative"]:x for x in a["documentFiles"]}
assert set(meta)==set(docs)
assert all(all(x[k]==meta[n][k] for k in ("bytes","sha256","gitBlob")) for n,x in docs.items())
manifest=json.loads(docs["manifest.json"]["text"])
assert len(manifest["entries"])==12
assert {x["path"] for x in manifest["entries"]}==set(docs)-{"manifest.json"}
assert all(all(x[k]==docs[x["path"]][k] for k in ("bytes","sha256")) for x in manifest["entries"])
qual=json.loads(docs["source-qualification.json"]["text"])
assert qual["sourceFiles"]==spec["sourceFiles"] and len(spec["sourceFiles"])==8
trees=b["sourceGitBlobMaps"]
before=trees["24d4708717a3a6f716d652be77e4e032f4b646ca"]
after=trees[a["newCommit"]]
assert set(before)==set(after)==set(spec["sourceFiles"])
unchangedpaths=sorted(path for path in before if before[path]==after[path])
assert len(unchangedpaths)==7 and p not in unchangedpaths
r1review=json.loads((ROOT/"closed/simulator-0804-r1-result-review.json").read_text())
oldmap=r1review["frozenIdentity"]["exactSourceMap"]
assert all(spec["sourceFiles"][path]==oldmap[path]["sha256"] for path in unchangedpaths)

def flat(raw):
    found={}
    for node in ast.parse(raw).body:
        if isinstance(node,ast.FunctionDef):found[node.name]=node
        elif isinstance(node,ast.ClassDef):
            for method in node.body:
                if isinstance(method,ast.FunctionDef):found[node.name+"."+method.name]=method
    return found
original=flat(oldsource["text"])
current=dict(original)
changed_class=flat(a["modifiedDefinitionText"]["Operation"])
for name in [n for n in current if n.startswith("Operation.")]:del current[name]
current.update(changed_class)
current.update(flat(a["modifiedDefinitionText"]["validate_source"]))
same=sorted(k for k in original.keys()&current.keys() if ast.dump(original[k],include_attributes=False)==ast.dump(current[k],include_attributes=False))
changed=sorted(k for k in original.keys()&current.keys() if k not in same)
assert set(original)==set(current) and len(same)==25 and len(changed)==4
assert same==sorted(qual["unchangedFunctionASTs"])
assert changed==sorted(qual["changedFunctionASTs"])
assert sorted(a["unchangedDefinitions"])==sorted(n for n in same if "." not in n)
assert a["changedDefinitions"]==["Operation","validate_source"]
assert a["delta"].splitlines()[2:]==docs["dispatcher-r1-to-r2.diff"]["text"].splitlines()[2:]

global_help=docs["help/new-global/swift-package-help.stdout"]
global_obs=json.loads(docs["help/new-global/observation.json"]["text"])
resolve_help=docs["help/retained-resolve/swift-package-resolve-help.stdout"]
resolve_obs=json.loads(docs["help/retained-resolve/retention.json"]["text"])
custody=json.loads(docs["help/custody-history.json"]["text"])
control=json.loads(docs["help/control-qualification.json"]["text"])
assert global_help["sha256"]==global_obs["stdout_sha256"]==custody["earlier_global_help"]["observed_stdout_sha256"]=="d9d81ead9f6f3e24f54ed4000393a69d75f101199d36d966dc5612f5e0ef3c3e"
assert global_help["bytes"]==global_obs["stdout_bytes"]==11572
assert global_obs["exit"]==0 and global_obs["timed_out"] is False
assert global_obs["stderr_bytes"]==0
assert global_obs["argv"]==["/usr/bin/xcrun","swift","package","--help"]
assert global_obs["resolver_build_boot_or_test_invoked"] is False
assert resolve_help["sha256"]==resolve_obs["stdout_sha256"]=="7a9bbfa325eb2c1d91c5a93a38e2ad6d54458995839315a296cbacbb26d19e9b"
assert resolve_help["bytes"]==488==resolve_obs["stdout_bytes"]
assert resolve_obs["new_invocation_performed"] is False
assert all(t in global_help["text"] for t in control["all_proposed_controls_found_in_documented_help"])
argv=spec["commands"]["resolve"]
assert argv[:3]==["/usr/bin/xcrun","swift","package"] and argv[-1]=="resolve"
assert "--disable-sandbox" not in argv and "/usr/bin/sandbox-exec" not in argv
assert argv[argv.index("--manifest-cache")+1]=="local"
work="/Users/m1/builds/hanlin-linux-sim-0804-ff770f81-r2"
assert spec["workspace"]==work and spec["attempt"]==2
for option,suffix in (("--package-path",""),("--scratch-path","/SourcePackages"),("--cache-path","/PackageCache"),("--config-path","/PackageConfig"),("--security-path","/PackageSecurity")):
    assert argv[argv.index(option)+1]==work+suffix
for option in ("--disable-netrc","--disable-keychain","--disable-prefetching","--skip-update","--disable-scm-to-registry-transformation"):
    assert option in argv and option in global_help["text"]
assert argv[argv.index("-j")+1]=="2"
for token in spec["commands"]["test"]:
    if token.startswith("/Users/m1/builds/"):assert token.startswith(work+"/")
assert spec["sourcePreparationAloneAuthorizesExecution"] is False
network=spec["networkScope"]
assert network["osEnforcedEndpointAllowlist"] is False
assert network["originalSwiftPMManifestSandboxDisabled"] is False
assert network["extraOuterSeatbeltApplied"] is False
assert network["skipUpdateIsOfflineEnforcement"] is False
assert network["exactCommit"]==spec["packageRevision"]=="12384d711b95fce50da5ec43acba78e3be45c0b6"
assert network["sourceRepository"]=="https://github.com/swipt-automation/SwiptermKit.git"
assert network["artifactURLs"]==[
"https://github.com/swipt-automation/SwiptermKit/releases/download/binary.b5c4478e10b3/LibSwipterm.xcframework.zip",
"https://github.com/swipt-automation/SwiptermKit/releases/download/binary.b5c4478e10b3/LibSwiptermKernel.xcframework.zip"]
result={
"schema":1,"atUTC":datetime.datetime.now(datetime.timezone.utc).isoformat(),
"status":"EXACT_FROZEN_R2_DELTA_HELP_AND_SPEC_BINDINGS_CONSISTENT",
"sourceCommit":a["newCommit"],"baselineCommit":a["baselineCommit"],
"sourceSHA256":a["source"]["sha256"],"specSHA256":a["specification"]["sha256"],
"docFiles":13,"docBytes":b["documentBytes"],"manifestPayloads":12,
"unchangedConsumedFiles":unchangedpaths,"unchangedFunctionASTs":same,"changedFunctionASTs":changed,
"unchangedASTSHA256":{k:sha(ast.dump(original[k],include_attributes=False).encode()) for k in same},
"globalHelp":{k:global_obs[k] for k in ("argv","started_at","finished_at","seconds","exit","timed_out","stdout_bytes","stdout_sha256","stderr_bytes","stderr_sha256")},
"resolveHelp":{"bytes":488,"sha256":resolve_help["sha256"],"newInvocation":False},
"resolverArgv":argv,"testArgv":spec["commands"]["test"],"bounds":spec["limits"],
"generatedStateInterface":"UNPROVED; unchanged strict lock/state/two-artifact checks run before device creation and fail without fabrication or fallback.",
"networkScope":"Declared exact original repository/artifacts; no OS-enforced offline or allowlist claim.",
"runtimeOrPackageExecutionByReviewer":False,"newHelpOrSourceQueryByReviewer":False,
"docsWordingNote":"README phrase unlicensed-on-its-face overstates header-only observation; owner will narrow to retained header shows no redistribution grant in a docs-only retention successor, preserving code/spec/manual bytes.",
"reviewerInterruptedRead":"A source-document read was interrupted before response retention. Missing frozen documentation was then read; no help or runtime operation was repeated."
}
target=BASE/"derived-delta-help-and-spec-bindings.json"
if target.exists():raise FileExistsError("preserve review")
target.write_text(json.dumps(result,indent=2,sort_keys=True)+"\n")
print(json.dumps({"path":str(target),"bytes":target.stat().st_size,"sha256":sha(target.read_bytes()),"status":result["status"]},sort_keys=True))

