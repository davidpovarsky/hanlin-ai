from pathlib import Path
import json,hashlib,ast,difflib,datetime
BASE=Path("/workspace/scratch/0eb5500e7ead/review-compatibility-0804")
OBS=BASE/"simulator-0804-r3-source-observations"
PREFIX="docs/runtime/linux/simulator-0804-r3-source-20261208"
CONTROLLER="Scripts/Runtime/linux-poc/simulator/candidate-0804/dispatch.py"
SPEC="Scripts/Runtime/linux-poc/simulator/candidate-0804/dispatch-specification-r3.json"
def h(x):return hashlib.sha256(x).hexdigest()
def capture(p):
    r=json.loads(p.read_text())["toolResult"]
    assert r["ok"] is True and r["returncode"]==0
    assert not r.get("_truncation",{}).get("response_truncated",False)
    return json.loads(r["output"])
inv=capture(OBS/"frozen-source-inventory.json");meta={x["path"]:x for x in inv["files"]}
assert inv["commit"]==inv["head"]=="ea6c895fca54ada0509859e9acfc695f1d0dde79" and inv["status"]=="?? .storage-pin\n"
files={}
for p in sorted(OBS.glob("frozen-source-slice-*.json")):
    for row in capture(p)["files"]:
        b=row["text"].encode();assert h(b)==meta[row["path"]]["sha256"] and len(b)==meta[row["path"]]["bytes"]
        files[row["path"]]=row["text"]
assert len(files)==6 and all(x["matchesFrozenBlob"] for x in meta.values())
baseline=capture(OBS/"accepted-r2-source-and-unchanged-identities.json")
old=baseline["baseline"]["text"];new=files[CONTROLLER]
assert h(old.encode())=="778138eefdf7757e66d68a408fb97e807f38f754bf2ee5f910a7795e5f802284"
assert h(new.encode())=="7ff3983fc51390488b47846e11f32d4ab5b3cae2ff992328067f8ff77b3d1128"
old_ast=ast.parse(old);new_ast=ast.parse(new)
def definitions(t):
    rows={}
    for node in t.body:
        if isinstance(node,ast.FunctionDef):rows[node.name]=node
        elif isinstance(node,ast.ClassDef):
            for method in node.body:
                if isinstance(method,ast.FunctionDef):rows[node.name+"."+method.name]=method
    return rows
od=definitions(old_ast);nd=definitions(new_ast)
assert set(od)==set(nd) and len(nd)==29
changed=sorted(k for k in nd if ast.dump(od[k],include_attributes=False)!=ast.dump(nd[k],include_attributes=False))
unchanged=sorted(set(nd)-set(changed))
qual=json.loads(files[PREFIX+"/source-qualification.json"])
assert changed==qual["changedFunctionASTs"]==["Operation.__init__","Operation.stage","validate_source"]
assert unchanged==qual["unchangedFunctionASTs"] and len(unchanged)==26
assert [ast.dump(n,include_attributes=False) for n in old_ast.body if isinstance(n,(ast.Import,ast.ImportFrom))]==[ast.dump(n,include_attributes=False) for n in new_ast.body if isinstance(n,(ast.Import,ast.ImportFrom))]
def consts(t):return {n.targets[0].id:n.value for n in t.body if isinstance(n,ast.Assign) and len(n.targets)==1 and isinstance(n.targets[0],ast.Name)}
oc=consts(old_ast);nc=consts(new_ast)
assert set(oc)==set(nc)
changed_consts=sorted(k for k in nc if ast.dump(oc[k],include_attributes=False)!=ast.dump(nc[k],include_attributes=False))
assert changed_consts==["WORKSPACE"]
actual_diff="".join(difflib.unified_diff(old.splitlines(keepends=True),new.splitlines(keepends=True),fromfile="accepted-R2-c56ced0b/dispatch.py",tofile="proposed-R3/dispatch.py"))
assert actual_diff==files[PREFIX+"/dispatcher-r2-to-r3.diff"]
manifest=json.loads(files[PREFIX+"/manifest.json"])
assert len(manifest["entries"])==3
for row in manifest["entries"]:
    key=PREFIX+"/"+row["path"]
    assert row["bytes"]==meta[key]["bytes"] and row["sha256"]==meta[key]["sha256"]
accepted_path=BASE/"closed/simulator-0804-r2-source-review.json"
assert h(accepted_path.read_bytes())=="acf300d5bf5fec899b00b22f44058e8e5e348f68a79686de51ca4e888dd8092f"
accepted=json.loads(accepted_path.read_text())
old_capture=capture(BASE/"simulator-0804-r2-source-observations/frozen-source-delta-and-full-spec.json")
old_spec=json.loads(old_capture["specification"]["text"])
assert h(old_capture["specification"]["text"].encode())=="9506b96bf8c6ff3f15b06e5fb50cdc59a4b162eb6bd147096c85f09f7902fdf6"
spec=json.loads(files[SPEC])
assert spec["schema"]==spec["attempt"]==3
assert spec["purpose"]=="root-owned-original-simulator-0804-r3-dispatch"
old_work=old_spec["workspace"];new_work=spec["workspace"]
assert new_work==ast.literal_eval(nc["WORKSPACE"])=="/Users/m1/builds/hanlin-linux-sim-0804-ff770f81-r3"
assert new_work!=old_work
assert spec["packageRevision"]==old_spec["packageRevision"]==ast.literal_eval(nc["REVISION"])
assert spec["networkScope"]==old_spec["networkScope"]
assert spec["limits"]==old_spec["limits"]==accepted["limits"]
for mode in ["resolve","test"]:
    assert spec["commands"][mode]==[arg.replace(old_work,new_work) for arg in old_spec["commands"][mode]]
assert "--disable-sandbox" not in spec["commands"]["resolve"] and "/usr/bin/sandbox-exec" not in spec["commands"]["resolve"]
assert spec["nativeDispatcher"]=="root" and spec["nativeExecutionStatus"]=="NOT_RUN"
assert spec["sourcePreparationAloneAuthorizesExecution"] is False
for key in ["preparationSpecificationSHA256","resourceReadmeSHA256","donorBareConfigurationSHA256"]:
    assert spec[key]==old_spec[key]
assert set(spec["sourceFiles"])==set(old_spec["sourceFiles"])
for path,digest in spec["sourceFiles"].items():
    assert digest==h(new.encode()) if path==CONTROLLER else digest==old_spec["sourceFiles"][path]
assert len(baseline["unchanged"])==9
for row in baseline["unchanged"]:
    assert row["oldGitBlob"]==row["newGitBlob"]==row["workingBlob"]
    if row["path"] in spec["sourceFiles"]:
        assert row["sha256"]==spec["sourceFiles"][row["path"]]
assert qual["sourceFiles"]==spec["sourceFiles"]
assert qual["newSourceSHA256"]==h(new.encode()) and qual["newSpecSHA256"]==h(files[SPEC].encode())
stage=ast.get_source_segment(new,nd["Operation.stage"])
run=ast.get_source_segment(new,nd["Operation.run"])
assert "len(relative.parts) <= 8" in stage and "len(directory_paths) <= 1024" in stage and "len(actual_directories) <= 1024" in stage
assert 'sorted(actual_directories) == expected_directories' in stage
assert 'target.mkdir(parents=True, exist_ok=False)' in stage
assert 'stat.S_ISDIR(current.lstat().st_mode)' in stage and 'not current.is_symlink()' in stage
assert 'within(current, source_repo)' in stage and 'within(target, self.work)' in stage
assert 'self.copy(path, copied_repo / path.relative_to(source_repo)' in stage
assert 'file_metadata_equivalence_claimed": False' in stage
assert 'len(files) <= 1024 and total <= 32 * 1024 ** 2' in stage
assert 'self.check_time()' in stage
newcalls=[n for n in ast.walk(nd["Operation.stage"]) if isinstance(n,ast.Call) and isinstance(n.func,ast.Attribute) and isinstance(n.func.value,ast.Name) and n.func.value.id=="self" and n.func.attr=="command"]
assert len(newcalls)==3
assert [ast.literal_eval(n.args[1]) for n in newcalls]==["copied-cache-bare","copied-cache-commit","copied-cache-manifest"]
assert all(ast.literal_eval(n.args[2])==10 for n in newcalls)
assert 'git = ["/usr/bin/git", "--git-dir=" + str(copied_repo)]' in stage
assert '[\"rev-parse\", \"--is-bare-repository\"]' in stage and '[\"rev-parse\", \"--verify\", REVISION + \"^{commit}\"]' in stage and '[\"show\", REVISION + \":Package.swift\"]' in stage
assert 'bare.strip() == b"true"' in stage and 'commit.decode().strip() == REVISION' in stage
assert 'hashlib.sha256(manifest).hexdigest() == UPSTREAM_MANIFEST' in stage
assert run.index("self.stage()")<run.index('self.phase = "original-swiftpm-resolver-local-manifest-cache"')<run.index('self.state["resolver"] = self.guarded')
assert "Operation.command" in unchanged and "Operation.copy" in unchanged and "Operation.run" in unchanged and "Operation.cleanup" in unchanged and "Operation.consumed" in unchanged
diag=capture(OBS/"frozen-prior-diagnosis-text.json");df={x["path"]:x for x in diag["files"]};dp="docs/runtime/linux/simulator-0804-r2-cache-diagnosis-20261208"
di=capture(OBS/"frozen-prior-diagnosis-inventory.json");dm={x["path"]:x for x in di["files"]}
for path,row in df.items():
    b=row["text"].encode();assert len(b)==dm[path]["bytes"] and h(b)==dm[path]["sha256"]
diagnosis=json.loads(df[dp+"/analysis.json"]["text"])
dmanifest=json.loads(df[dp+"/manifest.json"]["text"])
for row in dmanifest["entries"]:
    path=dp+"/"+row["path"];assert row["bytes"]==dm[path]["bytes"] and row["sha256"]==dm[path]["sha256"]
assert spec["r2FailureAndDiagnosis"]["diagnosisCommit"]==diag["commit"]=="f7a1c19c66dc5d0a4c5c8087b583cf03581bff29"
assert spec["r2FailureAndDiagnosis"]["diagnosisObservationSHA256"]==dm[dp+"/observation.json"]["sha256"]==diagnosis["observation_sha256"]
assert diagnosis["outcome_frozen_first"]==spec["r2FailureAndDiagnosis"]["outcomeCommit"]=="5db108527ebca94238d49bb303a0abcd3f4b5907"
missing=["objects/info","refs","refs/heads","refs/tags"]
for comparison in diagnosis["comparisons"].values():
    assert comparison["missing_directories"]==missing
    assert comparison["all_file_paths_and_sizes_match_donor"] is True and comparison["file_count"]==22
    assert comparison["git_is_bare_exit"]==comparison["git_exact_commit_exit"]==128
    assert all(comparison["small_metadata_byte_equal"].values())
assert diagnosis["donor_git_bare_exit"]==diagnosis["donor_git_commit_exit"]==0
assert spec["r2FailureAndDiagnosis"]["observedMissingDirectories"]==missing
assert spec["r2FailureAndDiagnosis"]["correctedResolverResult"]=="NOT_RUN"
result={"schema":1,"atUTC":datetime.datetime.now(datetime.timezone.utc).isoformat(),"status":"FROZEN_R3_MINIMAL_SOURCE_BINDINGS_CONSISTENT",
"commit":inv["commit"],"fullStatus":inv["status"].splitlines(),"sourceSHA256":h(new.encode()),"specSHA256":h(files[SPEC].encode()),
"baselineSHA256":h(old.encode()),"deltaSHA256":h(actual_diff.encode()),"deltaExactlyMatchesRetainedText":True,
"changedDefinitions":changed,"unchangedDefinitions":unchanged,"unchangedCount":26,"addedRemovedDefinitions":[],
"unchangedASTSHA256":{k:h(ast.dump(nd[k],include_attributes=False).encode()) for k in unchanged},"changedModuleConstants":changed_consts,
"otherConsumedSourcesUnchanged":7,"historicalSpecsUnchanged":2,"unchangedProjectBindings":baseline["unchanged"],
"networkScopeUnchanged":True,"limitsUnchanged":True,"resolverAndTestOnlyWorkspaceRebound":True,
"limits":spec["limits"],"directoryCountLimit":1024,"directoryDepthLimit":8,"fileCountLimit":1024,"fileByteLimit":33554432,
"originalGitCommandTimeoutsSeconds":[10,10,10],"originalGitCommandStems":["copied-cache-bare","copied-cache-commit","copied-cache-manifest"],
"readOnlyCommandHelperUnchangedAndChecksExitTimeout":True,"directoryTopologyAdmissionBeforeResolver":True,"originalFileCopierUnchanged":True,
"fileMetadataEquivalenceClaimed":False,"firstFailureStopsBeforeResolver":True,"freshWorkspace":new_work,
"sourceDocumentManifestEntries":3,"diagnosisDocumentManifestEntries":4,"retainedDiagnosisCommit":diag["commit"],
"retainedMissingDirectoryObservation":missing,"diagnosisRepeated":False,"correctedOriginalGitOrResolverOrSimulatorOperation":"NOT_RUN",
"rootOnlyDispatcher":True,"reviewerActualOperations":{"collectorOrDispatcherImport":0,"tests":0,"native":0,"resolver":0,"cacheProbe":0,"jobQuery":0,"HTTP":0,"originalHelp":0,"archive":0},
"scope":"Static code/AST/spec and frozen prior text evidence only. No future generated-state, original Git admission or runtime result is presumed."}
dest=OBS/"derived-source-delta-bindings.json"
with dest.open("x") as out:json.dump(result,out,sort_keys=True,indent=2);out.write("\n")
print(json.dumps({"path":str(dest),"bytes":dest.stat().st_size,"sha256":h(dest.read_bytes()),"status":result["status"]},sort_keys=True))

