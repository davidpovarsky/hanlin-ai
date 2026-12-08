from pathlib import Path
from datetime import datetime,timezone
import subprocess,json,hashlib,sys
root=Path("/Users/m1/builds/hanlin-linux-admission-ff770f81");out=Path("/Users/m1/builds/hanlin-linux-freshness-publication-ff770f81")
assert not (out/"source-comparison.json").exists()
def git(*a):return subprocess.run(["git","--no-optional-locks",*a],cwd=root,capture_output=True,check=True,timeout=15).stdout
def sha(b):return hashlib.sha256(b).hexdigest()
def objects(commit,paths):return dict(zip(paths,git("rev-parse",*[commit+":"+p for p in paths]).decode().splitlines()))
head=git("rev-parse","HEAD").decode().strip()
checkpoint_path="docs/runtime/linux/freshness-before-r6-20261208/source-ref-comparison.json"
checkpoint_bytes=git("show","e1368ed81afc1c22e1cb77e63ce46648ce7e6d6c:"+checkpoint_path);checkpoint=json.loads(checkpoint_bytes)
previous_root=checkpoint["rootHead"]
prior_observed=checkpoint["heads"]
observed_refs={}
for line in (out/"source-refs.stdout").read_text().splitlines():
 value,ref=line.split("\t");observed_refs[ref]=value
refs={"app160":"codex/hanlin-app160-original-host-20261208","miniapps":"hanlin/miniapp-response-contract-20261208-3be487f3","apple_leaf":"hanlin/apple-data-snapshot-failure-20261208-8c41bf36","reviewed_integration":"hanlin/main-reviewed-integration-20261208-8c41bf36"}
heads={k:observed_refs["refs/heads/"+v] for k,v in refs.items()}
assert heads["miniapps"]=="289b78e94283d254d5403b5d3ed9c2db8f4f4010"
assert heads["app160"]==prior_observed["app160"]=="b597867b63772a6bf8e691348466bafaf7fbe5b6"
assert heads["apple_leaf"]==prior_observed["apple_leaf"]
assert heads["reviewed_integration"]==prior_observed["reviewed_integration"]
contracts=list(checkpoint["objects"]["app160"])
assert len(contracts)==8
baseline=objects(heads["app160"],contracts)
by_ref={}
for label,commit in heads.items():
 actual=objects(commit,contracts)
 by_ref[label]={"head":commit,"objects":actual,"allEightEqualApp160":actual==baseline}
 assert actual==baseline
root_objects=objects(head,contracts)
root_equal=[p for p in contracts if root_objects[p]==baseline[p]]
root_intentional=[p for p in contracts if root_objects[p]!=baseline[p]]
assert set(root_intentional)=={"Scripts/Runtime","Scripts/CI/analyze_performance_results.py","Scripts/CI/Tests/test_analyze_performance_results.py"}
protected=["AI_HLY/Downstream/RuntimeCore","AI_HLY/Downstream/HostServices/Runtime","RuntimeDependencies.lock.json","Package.swift","AI_HLY.xcodeproj"]
base_protected=objects(heads["app160"],protected);root_protected=objects(head,protected);assert base_protected==root_protected
updater=".github/workflows/check-runtime-dependency-updates.yml"
updater_objects={label:objects(commit,[updater])[updater] for label,commit in heads.items()}
root_updater=objects(head,[updater])[updater]
incremental=git("diff","--name-only",prior_observed["miniapps"],heads["miniapps"]).decode().splitlines()
assert len(incremental)==19 and all(p.startswith("Evidence/PortableCI-Current3da0-20261208/") for p in incremental)
mini_overlap=git("diff","--name-only",heads["app160"],head,"--",*incremental).decode().splitlines();assert not mini_overlap
release_paths=checkpoint["otherOwnerChangedPaths"]
release_overlap=git("diff","--name-only",heads["app160"],head,"--",*release_paths).decode().splitlines();assert not release_overlap
release_incremental=git("diff","--name-only",prior_observed["reviewed_integration"],heads["reviewed_integration"]).decode().splitlines();assert not release_incremental
own_delta=git("diff","--name-only",previous_root,head)
own_paths=own_delta.decode().splitlines()
own_source=[p for p in own_paths if not p.startswith(("docs/","Docs/","Evidence/"))]
own_source_bindings=[]
for p in own_source:
 oid=objects(head,[p])[p];b=git("show",head+":"+p)
 own_source_bindings.append({"path":p,"gitBlobID":oid,"bytes":len(b),"sha256":sha(b)})
(out/"owned-incremental-paths.txt").write_bytes(own_delta)
node_paths=["AI_HLY/Downstream/RuntimeCore/Node/Host/"+p for p in ["Tests/miniapp-visual-native-values.test.mjs","miniapp-authoring.mjs","miniapp-visual-native-values.mjs","miniapp-visual-structured-values.mjs"]]
node_old=objects(prior_observed["miniapps"],node_paths);node_new=objects(heads["miniapps"],node_paths);assert node_old==node_new
node_host="AI_HLY/Downstream/RuntimeCore/Node/Host"
assert objects(prior_observed["miniapps"],[node_host])==objects(heads["miniapps"],[node_host])
owner_documents=[]
for name in ["ACCEPTANCE.json","PUBLICATION.json"]:
 p="Evidence/PortableCI-Current3da0-20261208/"+name
 b=git("show",heads["miniapps"]+":"+p);assert len(b)<64*1024
 (out/("other-owner-"+name)).write_bytes(b)
 owner_documents.append({"path":p,"bytes":len(b),"sha256":sha(b),"scope":"Owner's retained publication/acceptance statement read only; no test or result revalidation and no transfer to Linux gates"})
data=json.loads(sys.argv[1])
assert data["mac1"]["hostname"]=="109bcd84-6a7a-475f-9c53-0cf427912d04"
assert data["mac2"]["hostname"]=="b9c3396a-d75c-4700-870e-9cb7387c97ae"
for host in ["mac1","mac2"]:(out/(host+"-process-observation.json")).write_text(json.dumps(data[host],indent=2,sort_keys=True)+"\n")
(out/"read_process_observation.py").write_text(data["reader"])
# Correct only the derived file label: this is the separate Swipterm application repository.
for suffix in ["stdout","stderr","command.json"]:
 old=out/("official-producer-ref."+suffix);new=out/("official-application-ref."+suffix)
 assert old.exists() and not new.exists();old.rename(new)
observations=json.loads((out/"observations.json").read_text())
observations["official-application-ref"]=observations.pop("official-producer-ref")
(out/"observations.json").write_text(json.dumps(observations,indent=2,sort_keys=True)+"\n")
result={"schemaVersion":1,"reviewer":"/root/mac2_inventory","conversation":"conv-ff770f81be75451e8b0afb40f1d7e7da","observedUTC":datetime.now(timezone.utc).isoformat(),"checkpoint":{"path":checkpoint_path,"commit":"e1368ed81afc1c22e1cb77e63ce46648ce7e6d6c","sha256":sha(checkpoint_bytes),"observedUTC":checkpoint["atUTC"]},"observedHeads":heads,"previousObservedHeads":prior_observed,"rootHead":head,"previousRootHead":previous_root,"publishedOwnHead":observed_refs["refs/heads/hanlin/linux-admission-20261208-ff770f81"],"rootMergeBaseWithApp160":git("merge-base",heads["app160"],head).decode().strip(),"maintainedContractObjects":by_ref,"rootContractObjects":root_objects,"rootContractsEqualApp160":root_equal,"rootIntentionallyChangedToolingContracts":root_intentional,"protectedProductObjects":{"paths":protected,"base":base_protected,"root":root_protected,"allEqual":True},"originalUpdaterWorkflowObjects":{"maintainedHeads":updater_objects,"root":root_updater,"rootDifferenceIsOwnedCIUpdate":True},"miniAppsIncrementalChangedPaths":incremental,"miniAppsIncrementalOnlyEvidence":True,"miniAppsExactOverlapWithAllOurChanges":[],"otherReleaseIncrementalChangedPaths":[],"otherReleasePreviouslyReviewedPaths":release_paths,"otherReleaseExactOverlapWithAllOurChanges":[],"ownIncrementalPathCount":len(own_paths),"ownIncrementalPathSetSHA256":sha(own_delta),"ownIncrementalSourceChanges":own_source_bindings,"knownFourNodeHostPaths":node_paths,"knownNodeHostObjectsAtPriorCheckpoint":node_old,"knownNodeHostObjectsNow":node_new,"knownNodeHostDeltaSinceCheckpoint":False,"wholeHostEquivalenceToApp160Claimed":False,"otherOwnerDocuments":owner_documents,"limitations":["Observed published refs and explicit scoped contracts only; unpublished owner work is not certified or integrated.","Owner Heartbeat reports and delivery messages remain attributed self-reports; no acceptance or resource allowance is transferred.","No build, test, CI183 replay, inventory/loader, device probe, signing, checkout, push, service or owner branch change."],"newBlockingSourceOverlapObserved":False,"runtimeAcceptance":False,"physicalDeviceAcceptance":False,"distributionAllowed":False}
assert result["rootMergeBaseWithApp160"]==heads["app160"]
(out/"source-comparison.json").write_text(json.dumps(result,indent=2,sort_keys=True)+"\n")
(out/"compare_incremental_sources.py").write_bytes(Path(__file__).read_bytes())
print(json.dumps({"rootHead":head,"miniappsHead":heads["miniapps"],"miniappsChangedPathCount":len(incremental),"maintainedEightContractsEqual":True,"rootProtectedProductsEqual":True,"ownIncrementalPathCount":len(own_paths),"ownIncrementalSourceChanges":own_source,"overlap":[],"sourceComparisonSHA256":sha((out/"source-comparison.json").read_bytes()),"otherOwnerDocuments":owner_documents},sort_keys=True))
