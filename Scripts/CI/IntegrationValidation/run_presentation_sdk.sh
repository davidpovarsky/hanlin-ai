#!/bin/bash
set -euo pipefail
root="$(git rev-parse --show-toplevel)"
cd "$root"
presentation_phase="${HANLIN_PRESENTATION_PHASE:-foundation-generic}"
case "$presentation_phase" in
  foundation-generic)
    evidence="$root/build/presentation-sdk-evidence"
    ;;
  package-native-build)
    evidence="${HANLIN_PRESENTATION_NATIVE_EVIDENCE:?Original finite native-build admission is required}"
    ;;
  *)
    printf '%s\n' "Unknown original presentation-validation phase" >&2
    exit 2
    ;;
esac
mkdir -p "$evidence"
git rev-parse HEAD > "$evidence/tested-source-commit.txt"
selected_xcode="$(python3 Scripts/CI/select_stable_xcode.py)"
export DEVELOPER_DIR="$selected_xcode/Contents/Developer"
xcodebuild -version > "$evidence/xcode.txt"
xcrun swift --version > "$evidence/swift.txt"
scratch="$(mktemp -d "${RUNNER_TEMP:-/tmp}/hanlin-presentation.XXXXXXXX")"
# Preserve the sibling path dependency used by HanlinChatUI and the other presentation products.
git archive HEAD Packages/HanlinPresentationSDK Packages/HanlinPlatform Packages/HanlinAgentSDK > "$evidence/tested-source.tar"
tar -xf "$evidence/tested-source.tar" -C "$scratch"
package="$scratch/Packages/HanlinPresentationSDK"
python3 - "$package" <<'PY' > "$evidence/source-sha256.json"
from pathlib import Path
import hashlib,json,sys
p=Path(sys.argv[1])
print(json.dumps({str(f.relative_to(p)):hashlib.sha256(f.read_bytes()).hexdigest() for f in sorted(p.rglob('*')) if f.is_file()},indent=2))
PY
# Optional package-native build phase of this same original entrypoint. It
# performs no Foundation test replay, generic build, simulator or test execution.
# The existing workflow or finite supervisor authenticates source, lock and fresh paths.
# Selecting this optional source phase does not by itself create an admission.
if [[ "$presentation_phase" == "package-native-build" ]]; then
  python3 - "$package" "$evidence" "$scratch" \
    "${HANLIN_PRESENTATION_NATIVE_RESOLVED_PATH:?}" \
    "${HANLIN_PRESENTATION_NATIVE_RESOLVED_SHA256:?}" <<'PY'
from pathlib import Path
import hashlib,json,os,re,stat,sys
package,evidence,scratch,retained=map(Path,sys.argv[1:5])
expected=sys.argv[5]
if not re.fullmatch(r"[0-9a-f]{64}",expected):
    raise RuntimeError("Exact original Package.resolved digest required")
st=retained.lstat()
if not stat.S_ISREG(st.st_mode) or retained.resolve(strict=True)!=retained or st.st_size>1048576:
    raise RuntimeError("Retained package lock is not a bounded canonical regular file")
raw=retained.read_bytes()
after=retained.lstat()
if (st.st_dev,st.st_ino,st.st_size,st.st_mtime_ns,st.st_ctime_ns)!=(after.st_dev,after.st_ino,after.st_size,after.st_mtime_ns,after.st_ctime_ns) or hashlib.sha256(raw).hexdigest()!=expected:
    raise RuntimeError("Retained package lock changed")
value=json.loads(raw)
if not isinstance(value,dict) or value.get("version") not in (1,2,3):
    raise RuntimeError("Unsupported actual Package.resolved schema")
if value.get("version") not in (2,3) or not isinstance(value.get("pins"),list) or len(value["pins"])!=20:
    raise RuntimeError("The actual original twenty remote pins are required")
identities=set()
for pin in value["pins"]:
    if (not isinstance(pin,dict) or pin.get("kind")!="remoteSourceControl"
        or not isinstance(pin.get("identity"),str) or pin["identity"] in identities
        or not isinstance(pin.get("location"),str)
        or not re.fullmatch(r"[0-9a-f]{40}",pin.get("state",{}).get("revision",""))):
        raise RuntimeError("Malformed actual original remote pin")
    identities.add(pin["identity"])
destinations=[package/"Package.resolved",package/".swiftpm/configuration/Package.resolved"]
for destination in destinations:
    parent=package
    for part in destination.parent.relative_to(package).parts:
        parent=parent/part
        if os.path.lexists(parent):
            if not stat.S_ISDIR(parent.lstat().st_mode) or parent.resolve(strict=True)!=parent:
                raise RuntimeError("Archive lock parent is not an owned canonical directory")
        else:
            parent.mkdir()
    if os.path.lexists(destination):
        if destination.is_symlink() or not destination.is_file() or destination.read_bytes()!=raw:
            raise RuntimeError("Archived package lock differs from the reviewed original resolution")
    else:
        with destination.open("xb") as stream:
            stream.write(raw)
(evidence/"native-input-resolution.json").write_text(json.dumps({
    "source":str(retained),"sha256":expected,"bytes":len(raw),
    "archivedPackageLock":str(destinations[0]),"xcodeConfigurationLock":str(destinations[1]),
    "bothKnownStandaloneLocationsContainExactSameBytes":True,
    "actualXcodeWorkspaceStateValidation":"REQUIRED_AFTER_REAL_BUILD",
    "onlyOriginalReviewedResolution":True,"resolverUpdatesAuthorized":False
},indent=2,sort_keys=True)+"\n")
(evidence/"native-layout.json").write_text(json.dumps({
    "package":str(package),"scratch":str(scratch),
    "derived":str(scratch/"IOSNativeDerivedData"),
    "sourcePackages":str(scratch/"NativeSourcePackages"),
    "packageCache":str(scratch/"NativePackageCache"),
    "sourceArchive":str(evidence/"tested-source.tar"),
    "sourceArchiveSHA256":None
},indent=2,sort_keys=True)+"\n")
layout=json.loads((evidence/"native-layout.json").read_text())
with (evidence/"tested-source.tar").open("rb") as stream:
    layout["sourceArchiveSHA256"]=hashlib.file_digest(stream,"sha256").hexdigest()
layout["developerDirectory"]=os.environ["DEVELOPER_DIR"]
(evidence/"native-layout.json").write_text(json.dumps(layout,indent=2,sort_keys=True)+"\n")
PY
  native_selectors=(
    "HanlinChatUITests/OpenUILocalPreviewTests/originalNativeImageMappingsAcquireOnlyInLiveMode"
    "HanlinChatUITests/OpenUILocalPreviewTests/nativeGalleryPreviewReusesTheSelectedLoadedImageAndClosesLocally"
    "HanlinChatUITests/OpenUILocalPreviewTests/nativeGalleryPreviewRetiresOnOriginalSourcePolicyOrNavigationChange"
    "HanlinChatUITests/OpenUILocalPreviewTests/nativeGalleryPreviewRetiresWhenItsRealParentIsRemoved"
    "HanlinChatUITests/OpenUILocalPreviewTests/bundledLiveNativeImagesDoNotAcquireUnlistedURLs"
    "HanlinChatUITests/OpenUILocalPreviewTests/bundledReactPageLoadsRealBundledMediaAndRejectsRemoteAndForeignFilesAcrossRefresh"
    "HanlinChatUITests/OpenUILocalPreviewTests/bundledNativeAcquisitionSitesUseExactValuesWithoutLegacyResolution"
    "HanlinChatUITests/OpenUILocalPreviewTests/existingInspectorRechecksMediaPolicyBeforeItsRetainedLoadedPixels"
    "HanlinChatUITests/OpenUILocalPreviewTests/changingOnlyMediaPolicyRetiresTheActualOriginalPhotoSheet"
  )
  native_flags=()
  for selector in "${native_selectors[@]}"; do
    native_flags+=("-only-testing:$selector")
  done
  printf '%s\n' "${native_selectors[@]}" > "$evidence/native-selected-methods.txt"
  set +e
  python3 - "$root" "$package" "$scratch" "$evidence" "${native_selectors[@]}" <<'PY'
from pathlib import Path
import hashlib,json,os,re,resource,signal,subprocess,sys,time
root,package,scratch,evidence=map(Path,sys.argv[1:5])
selectors=sys.argv[5:]
sys.path.insert(0,str(root/"Scripts/CI/SimulatorAcceptance"))
import execution,run_app
# The original public capture owns this BFT and its original 1800s deadline.
# This path creates no simulator and imports no private Mac admission module.
def cancelled(number,_frame):
    raise KeyboardInterrupt("Original package BFT cancelled: "+str(number))
def observe_memory(snapshot):
    # Boundary observations only. The original BFT owns its unchanged deadline
    # and process group; these same short CI utilities are not a peak monitor.
    snapshot.update(status="OBSERVING",captures={},snapshotOnly=True)
    for name,argv,limit in (
        ("pressure",["/usr/sbin/sysctl","-n","kern.memorystatus_vm_pressure_level"],5),
        ("vm",["/usr/bin/vm_stat"],10)):
        row={"argv":argv,"deadlineSeconds":limit,"startedAtUTC":time.strftime("%Y-%m-%dT%H:%M:%SZ",time.gmtime()),
             "returnCode":None,"timedOut":False,"stdout":"","stderr":"","error":None}
        snapshot["captures"][name]=row
        began=time.monotonic()
        try:
            observed=subprocess.run(argv,stdout=subprocess.PIPE,stderr=subprocess.PIPE,
                text=True,encoding="utf-8",errors="replace",timeout=limit,check=False)
            row.update(returnCode=observed.returncode,stdout=observed.stdout,stderr=observed.stderr)
            if observed.returncode!=0:
                row["error"]="Observation utility returned a nonzero status"
        except subprocess.TimeoutExpired as error:
            row.update(timedOut=True,error=repr(error),stdout=error.stdout or "",stderr=error.stderr or "")
        except Exception as error:
            row["error"]=repr(error)
        except BaseException as error:
            row["error"]=repr(error)
            snapshot["status"]="INTERRUPTED"
            raise
        finally:
            row["elapsedSeconds"]=time.monotonic()-began
            row["finishedAtUTC"]=time.strftime("%Y-%m-%dT%H:%M:%SZ",time.gmtime())
            for channel in ("stdout","stderr"):
                value=row[channel]
                if isinstance(value,bytes):value=value.decode("utf-8","replace")
                raw=value.encode("utf-8")
                row[channel+"Bytes"]=len(raw)
                row[channel+"SHA256"]=hashlib.sha256(raw).hexdigest()
                row[channel+"Truncated"]=len(raw)>65536
                row[channel]=raw[:65536].decode("utf-8","replace")
                if len(raw)>65536 and row["error"] is None:
                    row["error"]="Observation text exceeded its 64KiB retained bound"
    snapshot["status"]="OBSERVED" if all(
        row["returnCode"]==0 and not row["timedOut"] and row["error"] is None
        for row in snapshot["captures"].values()) else "FAILED_OR_PARTIAL"
    try:
        pressure=snapshot["captures"]["pressure"]
        vm=snapshot["captures"]["vm"]
        if pressure["returnCode"]==0 and pressure["error"] is None:
            snapshot["memoryPressureLevel"]=int(pressure["stdout"].strip())
        if vm["returnCode"]==0 and vm["error"] is None:
            match=re.search(r"page size of (\d+) bytes",vm["stdout"])
            if match is None:raise ValueError("VM page-size observation is missing")
            pages={m.group(1):int(m.group(2)) for m in re.finditer(r"^([^:\n]+):\s+(\d+)\.",vm["stdout"],re.M)}
            snapshot["pageSizeBytes"]=int(match.group(1))
            snapshot["pages"]=pages
            snapshot["availableRAMSnapshotBytes"]=(pages["Pages free"]+pages["Pages inactive"]+pages["Pages speculative"])*snapshot["pageSizeBytes"]
            snapshot["availableRAMMethod"]="free+inactive+speculative pages"
    except Exception as error:
        snapshot["parseError"]=repr(error)
        snapshot["status"]="FAILED_OR_PARTIAL"

previous={number:signal.signal(number,cancelled) for number in (signal.SIGINT,signal.SIGTERM)}
started=time.monotonic()
result=None
scheme_return=None
build_invoked=False
memory_snapshots={"before":{"status":"NOT_OBSERVED"},"after":{"status":"NOT_OBSERVED"}}
try:
    observe_memory(memory_snapshots["before"])
    os.chdir(package)
    manifest=package/"Package.swift"
    package_names=re.findall(r'let\s+package\s*=\s*Package\s*\(\s*name:\s*"([^"]+)"',manifest.read_text())
    if package_names!=["HanlinPresentationSDK"]:
        raise RuntimeError("Original package-name declaration differs")
    selected_scheme=package_names[0]+"-Package"
    # This manifest-derived package scheme is prospective at build entry.
    # Genuine BFT must complete naturally before the original warmed listing proves it.
    argv=["xcodebuild","build-for-testing","-scheme",selected_scheme,
        "-destination","generic/platform=iOS Simulator",
        "-derivedDataPath",str(scratch/"IOSNativeDerivedData"),
        "-clonedSourcePackagesDirPath",str(scratch/"NativeSourcePackages"),
        "-packageCachePath",str(scratch/"NativePackageCache"),
        "-resultBundlePath",str(evidence/"NativeBuild.xcresult"),
        "-disableAutomaticPackageResolution","-onlyUsePackageVersionsFromResolvedFile","-skipPackageUpdates",
        "-skipPackagePluginValidation","-skipMacroValidation","-jobs","2",
        *["-only-testing:"+selector for selector in selectors],
        "ARCHS=arm64","ONLY_ACTIVE_ARCH=YES","CODE_SIGNING_ALLOWED=NO"]
    if execution.deadline(argv)!=1800:
        raise RuntimeError("Original BFT deadline changed")
    build_invoked=True
    result=execution.logged(argv,evidence/"native-build.log")
finally:
    try:
        # A returned original logged call has already drained its owned group.
        # Do not start further observations after an unresolved original exception.
        if build_invoked and result is not None:
            observe_memory(memory_snapshots["after"])
        else:
            memory_snapshots["after"]["reason"]="Original BFT did not return a recorded result"
    finally:
        for number,handler in previous.items():
            signal.signal(number,handler)
        own=resource.getrusage(resource.RUSAGE_SELF)
        children=resource.getrusage(resource.RUSAGE_CHILDREN)
        observation={
            "status":"ACTUAL_ORIGINAL_BFT_PROCESS_RESOURCE_OBSERVATION",
            "controllerPID":os.getpid(),"buildReturnCode":result,
            "originalBFTInvoked":build_invoked,"schemeListReturnCode":scheme_return,
            "observationIncludesOriginalSchemeListing":False,
            "originalSchemeListCaptureDeadlineSeconds":120,
            "elapsedSeconds":time.monotonic()-started,"originalCaptureDeadlineSeconds":1800,
            "elapsedIncludesBoundedMemorySnapshots":True,
            "xcodeBuildJobs":2,"requestedBuildArchitecture":"arm64","onlyActiveArchitectureRequested":True,
            "resourceUnits":"Darwin getrusage ru_maxrss bytes",
            "self":{"maxRSSBytes":own.ru_maxrss,"userCPUSeconds":own.ru_utime,"systemCPUSeconds":own.ru_stime},
            "reapedChildren":{"maxRSSBytes":children.ru_maxrss,"userCPUSeconds":children.ru_utime,"systemCPUSeconds":children.ru_stime},
            "rssValuesAreNotConcurrentProcessTreePeak":True,
            "rusageIncludesBoundedMemorySnapshotUtilities":True,
            "memorySnapshotsAreBoundaryObservations":True,"memorySnapshots":memory_snapshots,
            "memorySnapshotFailuresDoNotRelabelOriginalBFT":True,
            "entryRAMFitOrMeasuredPeakNotInferred":True,"nativeTestsExecuted":False}
        (evidence/"native-build-resource-observation.json").write_text(
            json.dumps(observation,indent=2,sort_keys=True)+"\n")
raise SystemExit(result)
PY
  native_status=$?
  native_resolution_status=1
  if [[ "$native_status" == 0 ]]; then
    python3 - "$package" "$evidence" "$scratch" \
      "$HANLIN_PRESENTATION_NATIVE_RESOLVED_PATH" \
      "$HANLIN_PRESENTATION_NATIVE_RESOLVED_SHA256" <<'PY' > "$evidence/native-resolution-validation.log" 2>&1
from pathlib import Path
import hashlib,json,os,re,stat,sys
package,evidence,scratch,retained=map(Path,sys.argv[1:5])
expected=sys.argv[5]
raw=retained.read_bytes()
if hashlib.sha256(raw).hexdigest()!=expected:
    raise RuntimeError("Original retained package lock changed during BFT")
resolved=json.loads(raw)
pins={p["identity"]:{"location":p["location"],"state":p["state"]} for p in resolved["pins"]}
if len(pins)!=20:
    raise RuntimeError("Original twenty-pin lock differs")
observations={}
known=[package/"Package.resolved",package/".swiftpm/configuration/Package.resolved",
       package/".swiftpm/xcode/package.xcworkspace/xcshareddata/swiftpm/Package.resolved"]
for index,path in enumerate(known):
    exists=os.path.lexists(path)
    row={"path":str(path),"exists":exists}
    if index<2 and not exists:
        raise RuntimeError("A seeded original lock disappeared")
    if exists:
        before=path.lstat()
        if not stat.S_ISREG(before.st_mode) or path.resolve(strict=True)!=path or before.st_size>1048576:
            raise RuntimeError("Native lock is not bounded canonical regular data")
        current=path.read_bytes()
        after=path.lstat()
        if (before.st_dev,before.st_ino,before.st_size,before.st_mtime_ns,before.st_ctime_ns)!=(after.st_dev,after.st_ino,after.st_size,after.st_mtime_ns,after.st_ctime_ns):
            raise RuntimeError("Xcode lock changed during its observation")
        (evidence/("native-lock-observation-"+str(index)+".json")).write_bytes(current)
        row.update(sha256=hashlib.sha256(current).hexdigest(),bytes=len(current))
        if current!=raw:
            raise RuntimeError("Xcode used or produced a different Package.resolved; no resolver fallback")
    observations[str(index)]=row
workspace=scratch/"NativeSourcePackages/workspace-state.json"
before=workspace.lstat()
if not stat.S_ISREG(before.st_mode) or workspace.resolve(strict=True)!=workspace or before.st_size>8388608:
    raise RuntimeError("Actual Xcode dependency state is required within its original clone directory")
workspace_raw=workspace.read_bytes()
after=workspace.lstat()
if (before.st_dev,before.st_ino,before.st_size,before.st_mtime_ns,before.st_ctime_ns)!=(after.st_dev,after.st_ino,after.st_size,after.st_mtime_ns,after.st_ctime_ns):
    raise RuntimeError("Actual Xcode dependency state changed during observation")
workspace_copy=evidence/"native-xcode-workspace-state.json"
workspace_copy.write_bytes(workspace_raw)
workspace_state=json.loads(workspace_raw)
if not isinstance(workspace_state,dict) or workspace_state.get("version")!=7:
    raise RuntimeError("Unreviewed actual Xcode workspace-state schema; raw data retained")
value=workspace_state.get("object",{})
dependencies=value.get("dependencies")
if not isinstance(dependencies,list):
    raise RuntimeError("Actual Xcode dependencies are missing")
remote={}
local=[]
for dependency in dependencies:
    ref=dependency["packageRef"]
    state=dependency["state"]
    if dependency.get("basedOn") is not None:
        raise RuntimeError("An edited or based-on dependency is not the original graph")
    if ref["kind"]=="remoteSourceControl":
        identity=ref["identity"]
        if identity in remote or state.get("name")!="sourceControlCheckout":
            raise RuntimeError("Repeated or non-checkout original package dependency")
        remote[identity]={"location":ref["location"],"state":state["checkoutState"]}
    elif ref["kind"]=="fileSystem":
        path=Path(state.get("path",""))
        if state.get("name")!="fileSystem" or path.resolve(strict=True)!=path or ref["location"]!=str(path):
            raise RuntimeError("Actual local original sibling identity differs")
        local.append(str(path))
    else:
        raise RuntimeError("Unexpected dependency kind in the actual original package graph")
expected_local=sorted(str(scratch/"Packages"/name) for name in ("HanlinAgentSDK","HanlinPlatform"))
if remote!=pins or sorted(local)!=expected_local or len(local)!=2:
    raise RuntimeError("Actual Xcode twenty remote revisions/two local siblings differ from the original lock")
proof={
    "status":"ACTUAL_XCODE_DEPENDENCIES_EQUAL_ORIGINAL_RESOLVED_PINS",
    "rootLockSHA256":expected,"lockObservations":observations,
    "actualWorkspaceState":{"path":str(workspace_copy),"sha256":hashlib.sha256(workspace_raw).hexdigest(),"bytes":len(workspace_raw)},
    "remotePinCount":20,"actualRemoteDependencies":remote,"actualLocalSiblingPaths":sorted(local),
    "localFoundationArchivePathsReused":False,"resolverUpdatesAllowed":False,
    "workspaceArtifacts":value.get("artifacts"),"workspacePrebuilts":value.get("prebuilts")}
(evidence/"native-resolution-proof.json").write_text(json.dumps(proof,indent=2,sort_keys=True)+"\n")
PY
    native_resolution_status=$?
  fi
  native_scheme_status=null
  if [[ "$native_status" == 0 && "$native_resolution_status" == 0 ]]; then
    python3 - "$root" "$package" "$scratch" "$evidence" <<'PY'
from pathlib import Path
import hashlib,json,os,re,signal,sys
root,package,scratch,evidence=map(Path,sys.argv[1:5])
sys.path.insert(0,str(root/"Scripts/CI/SimulatorAcceptance"))
import execution,run_app
# This is the unchanged original 120s utility, after genuine original BFT and
# actual locked-resolution validation have warmed this same package graph.
def cancelled(number,_frame):
    raise KeyboardInterrupt("Original post-build scheme listing cancelled: "+str(number))
previous={number:signal.signal(number,cancelled) for number in (signal.SIGINT,signal.SIGTERM)}
try:
    os.chdir(package)
    manifest=package/"Package.swift"
    package_names=re.findall(r'let\s+package\s*=\s*Package\s*\(\s*name:\s*"([^"]+)"',manifest.read_text())
    if package_names!=["HanlinPresentationSDK"]:
        raise RuntimeError("Original package-name declaration differs")
    selected_scheme=package_names[0]+"-Package"
    build_process_path=evidence/"native-build.log.process.json"
    build_process=json.loads(build_process_path.read_text())
    run_app.require_closed_native_process(build_process,successful=True)
    build_argv=build_process["argv"]
    if (build_process["deadline_seconds"]!=1800 or build_argv[:2]!=["xcodebuild","build-for-testing"]
            or build_argv.count("-scheme")!=1 or build_argv[build_argv.index("-scheme")+1]!=selected_scheme
            or build_argv.count("-clonedSourcePackagesDirPath")!=1
            or build_argv[build_argv.index("-clonedSourcePackagesDirPath")+1]!=str(scratch/"NativeSourcePackages")
            or build_argv.count("-packageCachePath")!=1
            or build_argv[build_argv.index("-packageCachePath")+1]!=str(scratch/"NativePackageCache")):
        raise RuntimeError("The actual original BFT must have warmed this exact package graph")
    scheme_argv=["xcodebuild","-list","-json",
        "-clonedSourcePackagesDirPath",str(scratch/"NativeSourcePackages"),
        "-packageCachePath",str(scratch/"NativePackageCache"),
        "-disableAutomaticPackageResolution","-onlyUsePackageVersionsFromResolvedFile","-skipPackageUpdates",
        "-skipPackagePluginValidation","-skipMacroValidation"]
    scheme_proof=None
    try:
        listed,scheme_proof=execution.captured(scheme_argv,timeout_seconds=120)
    except BaseException as error:
        # Preserve the one original captured frame; do not create a replacement
        # process owner or infer closure when construction/cancellation failed.
        trace=error.__traceback__
        while trace is not None:
            if trace.tb_frame.f_code is execution.captured.__code__:
                candidate=trace.tb_frame.f_locals.get("record")
                if isinstance(candidate,dict):scheme_proof=candidate
            trace=trace.tb_next
        (evidence/"native-scheme-list.failure.json").write_text(json.dumps({
            "error":repr(error),"actualOriginalCaptureRecovered":scheme_proof is not None,
            "buildInvoked":True},indent=2,sort_keys=True)+"\n")
        raise
    finally:
        if scheme_proof is not None:
            (evidence/"native-scheme-list.process.json").write_text(
                json.dumps(scheme_proof,indent=2,sort_keys=True)+"\n")
    (evidence/"native-scheme-list.stdout.json").write_text(listed.stdout)
    (evidence/"native-scheme-list.stderr.txt").write_text(listed.stderr)
    scheme_return=listed.returncode
    if len(listed.stdout.encode())>1048576 or len(listed.stderr.encode())>1048576:
        raise RuntimeError("Original scheme-list output exceeds the finite metadata bound")
    run_app.require_closed_native_process(scheme_proof,successful=True)
    if listed.returncode!=0:
        raise RuntimeError("Original bounded Xcode scheme listing failed")
    catalog=json.loads(listed.stdout)
    if not isinstance(catalog,dict):
        raise RuntimeError("Actual Xcode scheme listing must be a dictionary")
    containers=[(key,catalog[key]) for key in ("workspace","project") if key in catalog]
    if len(containers)!=1 or not isinstance(containers[0][1],dict):
        raise RuntimeError("Exactly one actual Xcode package container is required")
    kind,container=containers[0]
    schemes=container.get("schemes")
    if container.get("name")!=package_names[0] or not isinstance(schemes,list) or not all(isinstance(x,str) for x in schemes):
        raise RuntimeError("Actual original package scheme-list schema differs")
    def ref(path):
        with path.open("rb") as stream:digest=hashlib.file_digest(stream,"sha256").hexdigest()
        return {"path":str(path),"sha256":digest,"bytes":path.stat().st_size}
    selected=schemes.count(selected_scheme)==1
    (evidence/"native-scheme-selection.json").write_text(json.dumps({
        "status":"ACTUAL_PACKAGE_SCHEME_OBSERVED" if selected else "REQUIRED_PACKAGE_SCHEME_NOT_OBSERVED",
        "packageName":package_names[0],"scheme":selected_scheme,"schemeObserved":selected,
        "containerKind":kind,"observedSchemes":schemes,"packageManifest":ref(manifest),
        "listing":ref(evidence/"native-scheme-list.stdout.json"),
        "stderr":ref(evidence/"native-scheme-list.stderr.txt"),
        "process":ref(evidence/"native-scheme-list.process.json"),
        "preBuildObservationOnly":False,"postBuildObservationOnly":True,
        "priorGenuineBFTProcess":ref(build_process_path),
        "priorResolvedPins":ref(evidence/"native-resolution-proof.json"),
        "packageGraphWarmedByOriginalBFT":True,"nativeTestsExecuted":False},indent=2,sort_keys=True)+"\n")
    if not selected:
        raise RuntimeError("The manifest-derived package scheme was not observed after BFT; no native product is eligible")
finally:
    for number,handler in previous.items():
        signal.signal(number,handler)
PY
    native_scheme_status=$?
  fi
  set -e
  printf '{"phase":"package-native-build","native_build_exit":%s,"native_resolution_exit":%s,"native_scheme_list_exit":%s,"foundation_tests_executed":false,"generic_build_executed":false,"simulator_created":false,"native_tests_executed":false}\n' "$native_status" "$native_resolution_status" "$native_scheme_status" > "$evidence/process-status.json"
  cat "$evidence/process-status.json"
  if [[ "$native_status" != 0 ]]; then tail -120 "$evidence/native-build.log"; exit "$native_status"; fi
  if [[ "$native_resolution_status" != 0 ]]; then tail -120 "$evidence/native-resolution-validation.log"; exit "$native_resolution_status"; fi
  if [[ "$native_scheme_status" != 0 ]]; then
    if [[ -f "$evidence/native-scheme-list.stderr.txt" ]]; then tail -120 "$evidence/native-scheme-list.stderr.txt"; fi
    exit "$native_scheme_status"
  fi
  exit 0
fi

test_filter="${HANLIN_PRESENTATION_TEST_FILTER:-}"
swift_test_args=(--package-path "$package")
if [[ -n "$test_filter" ]]; then
  swift_test_args+=(--filter "$test_filter")
fi
printf '%s\n' "$test_filter" > "$evidence/test-filter.txt"
set +e
xcrun swift test "${swift_test_args[@]}" > "$evidence/foundation-tests.log" 2>&1
foundation_status=$?
python3 - "$package" "$evidence" <<'PY'
from pathlib import Path
import hashlib,json,sys
package,evidence=map(Path,sys.argv[1:])
observations={}
for name,path in [
    ("Package.resolved",package/"Package.resolved"),
    ("workspace-state.json",package/".build"/"workspace-state.json"),
]:
    row={"source":str(path),"exists":path.is_file()}
    if row["exists"]:
        data=path.read_bytes()
        destination=evidence/("foundation-"+name)
        destination.write_bytes(data)
        row.update(bytes=len(data),sha256=hashlib.sha256(data).hexdigest(),
                   retained=destination.name)
    observations[name]=row
(evidence/"foundation-resolution.json").write_text(json.dumps(observations,indent=2)+"\n")
PY
resolution_status=$?
(cd "$package" && xcodebuild build -scheme HanlinChatUI -destination 'generic/platform=iOS Simulator' \
  -derivedDataPath "$scratch/IOSDerivedData" -resultBundlePath "$evidence/IOSBuild.xcresult" \
  -skipPackagePluginValidation -skipMacroValidation CODE_SIGNING_ALLOWED=NO) > "$evidence/ios-build.log" 2>&1
ios_status=$?
set -e
printf '{"foundation_test_exit":%s,"ios_build_exit":%s}\n' "$foundation_status" "$ios_status" > "$evidence/process-status.json"
printf '{"capture_exit":%s}\n' "$resolution_status" > "$evidence/foundation-resolution-status.json"
cat "$evidence/process-status.json"
if [[ "$foundation_status" != 0 ]]; then tail -100 "$evidence/foundation-tests.log"; fi
if [[ "$ios_status" != 0 ]]; then tail -120 "$evidence/ios-build.log"; fi
test "$foundation_status" = 0
test "$ios_status" = 0
test "$resolution_status" = 0
