"""New factual adapter of actual union-profile-02 FULL0ab273, not recovered historical executable.
Uses unchanged original f871 custody and unchanged installer1d2 receipts.
No install, build, test, cache deletion or automatic successor is performed here.
"""
from pathlib import Path, PurePosixPath
import os, sys, json, hashlib, stat, time, datetime, fcntl, importlib.util, shutil, signal

ROOT = Path("/Users/m1/builds/notebook-hanlin-app9ab-5d1c1ec6")
EV = ROOT / "union-profile-9ab-01"
SOURCE = "9ab2e541f0b1ceba0e49608c790949515b65a5d6"
INSTALLER = "1d2f12c98ef569679682b0779bec0f775bd119ebd97a39e7b59d968280fb2cf2"
PROTOCOL = "0ab273c10fc9a40a7ca16fb9922f52f2ca176b03d850952d725e914851d62082"
started = time.monotonic()
deadline = started + 40
def work_timeout(signum, frame):
    raise TimeoutError("Installer physical adapter 15-second read budget exhausted")
signal.signal(signal.SIGALRM, work_timeout)
signal.setitimer(signal.ITIMER_REAL, 15)  # Leaves25s for original f871 child cleanup.
assert os.getuid() == 501 and os.uname().nodename == "b9c3396a-d75c-4700-870e-9cb7387c97ae"
assert stat.S_ISDIR(ROOT.lstat().st_mode) and stat.S_ISDIR(EV.lstat().st_mode)
assert hashlib.sha256((EV / "CONTROLLER.py").read_bytes()).hexdigest() == INSTALLER
assert not (EV / "PHYSICAL-CLOSURE.json").exists()
control = ROOT / "original-control-f871/run_union10_native_host.py"
assert hashlib.sha256(control.read_bytes()).hexdigest() == "f8714617ac9e4a61a58756ec0be7191b254c72afbe2f6f1cac3a7ccce793eb68"
spec = importlib.util.spec_from_file_location("original_f871_install_physical", control)
module = importlib.util.module_from_spec(spec)
spec.loader.exec_module(module)
headers = json.loads((control.parent / "EXPECTED-HEADERS.json").read_text())
sdkheaders = Path("/Applications/Xcode.app/Contents/Developer/Platforms/MacOSX.platform/Developer/SDKs/MacOSX.sdk").resolve(strict=True)
assert {name: module.sha(sdkheaders / name) for name in headers} == headers
result = json.loads((EV / "RESULT.json").read_text())
assert result["sourceRevision"] == SOURCE and result["originalCustodySHA256"] == module.sha(control)
assert result["nativeTestsInvoked"] is False and result["compilerBuildInvoked"] is False
identity = json.loads((EV / "CONTROLLER-IDENTITY.json").read_text())
assert identity["pid"] == result["controllerPID"] and identity["pid"] > 1
known = {identity["pid"]}
groups = {identity["pgid"]} if identity["pgid"] == identity["pid"] else set()
phases = {
    "create-owned-canonical-worktree", "original-bootstrap-sparse-checkout",
    "install-original", "check-original", "owned-static-resource-handles",
}
process_paths = {p.name[len("PROCESS-"):-5]: p for p in EV.glob("PROCESS-*.json")}
exit_paths = {p.name[len("OWNED-PHASE-EXIT-"):-5]: p for p in EV.glob("OWNED-PHASE-EXIT-*.json")}
assert set(process_paths) <= phases and set(exit_paths) <= phases
assert set(process_paths) == set(exit_paths), "An original phase lacks its actual entry or closure"
closures = {}
for phase, path in exit_paths.items():
    close = json.loads(path.read_text())
    assert close["phase"] == phase and close["childReaped"] is True
    assert close["ownedGroupClosed"] is True and close["ownedGroupStillExists"] is False
    assert "closureError" not in close and close["leaderIdentityAfter"] is None
    pid = close["pid"]
    assert isinstance(pid, int) and not isinstance(pid, bool) and pid > 1
    known.add(pid)
    groups.add(pid)  # Original f871 Popen uses start_new_session=True.
    if phase in process_paths:
        process = json.loads(process_paths[phase].read_text())
        original = process["identity"]
        assert original == close["identity"] and original["pid"] == original["pgid"] == pid
        assert original["ppid"] == identity["pid"] and process["runnerPID"] == identity["pid"]
    closures[phase] = close
for command in result["commands"]:
    assert command["phase"] in closures and command["closure"] == closures[command["phase"]]
samples = []
for index in range(2):
    current = {str(pid): module.process_identity(pid) for pid in sorted(known)}
    active_groups = {str(pgid): module.group_exists(pgid) for pgid in sorted(groups)}
    samples.append({"at": module.utc(), "pids": current, "groups": active_groups})
    assert all(value is None for value in current.values()) and not any(active_groups.values())
    if index == 0:
        time.sleep(1.0)

PEV = EV / "physical-install9ab-01"
PEV.mkdir(exist_ok=False)
(PEV / "CONTROLLER.py").write_bytes(Path(__file__).read_bytes())
module.EV = PEV
module.PHASE = "original-install-physical"
module.WHOLE_DEADLINE = deadline
physical_commands = []

def read_git(arguments, phase):
    remaining = min(8, deadline - time.monotonic() - 25)
    assert remaining > 0, "Physical adapter has no remaining original child-cleanup budget"
    code, closure = module.run_owned(["/usr/bin/git", "-C", str(ROOT / "Vendor/HanlinSDK"), *arguments],
        ROOT, dict(module.ENV, GIT_OPTIONAL_LOCKS="0"), timeout=remaining, phase=phase)
    physical_commands.append({"phase": phase, "exitCode": code, "closure": closure})
    assert code == 0
    return (PEV / (phase + ".log")).read_text()

def verify_selected_sources(sdk, meta):
    inventory=[]
    for item in meta["records"]:
        if not item["selectedSource"]:continue
        path=sdk/item["path"];s=path.lstat();assert stat.S_ISREG(s.st_mode) and not path.is_symlink()
        data=path.read_bytes()
        assert hashlib.sha1(b"blob "+str(len(data)).encode()+b"\0"+data).hexdigest()==item["oid"],item["path"]
        assert stat.S_IMODE(s.st_mode)==int(item["mode"][-3:],8),item["path"]
        inventory.append(dict(path=item["path"],bytes=len(data),mode=stat.S_IMODE(s.st_mode),sha256=hashlib.sha256(data).hexdigest(),gitBlob=item["oid"]))
    assert len(inventory)==736
    return inventory

lock_path = ROOT / "operation.lock"
assert stat.S_ISREG(lock_path.lstat().st_mode)
with lock_path.open("r+") as lock:
    fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
    manifest_path = ROOT / "INTAKE-MEMBERS.json"
    assert module.sha(manifest_path) == "4b91d7a18e2964581a0a4e4b670db7f12364926a964be48c3e7e34442d16bb10"
    inputs = json.loads(manifest_path.read_text())
    assert inputs["sourceRevision"] == SOURCE
    assert module.sha(ROOT / "ORIGINAL-SDK9AB-SOURCE.tar.gz") == inputs["packetSHA256"] == "c4d6c80e6c6dfafdc8cd58c4bea56a990e15d0fdd8c694349cac49fe0155acd2"
    immutable_inputs = []
    for name, expected in inputs["files"].items():
        # Git worktree administration is legitimately changed by the original installer.
        # The original packet remains exact; do not claim mutable bare config is unchanged.
        if name.startswith("canonical-9ab.git/"):
            continue
        relative = PurePosixPath(name)
        assert not relative.is_absolute() and ".." not in relative.parts
        path = ROOT / name
        details = path.lstat()
        assert stat.S_ISREG(details.st_mode) and stat.S_IMODE(details.st_mode) == expected["mode"]
        assert details.st_size == expected["bytes"] and module.sha(path) == expected["sha256"], name
        immutable_inputs.append(name)
    owner = json.loads((ROOT / "STAGING-OWNER.json").read_text())
    assert owner["agentID"] == "agent-12ad56289a0a4cf98defcf62e1a38c4e" and owner["source"] == SOURCE
    cache = ROOT / "canonical-9ab.git"
    assert stat.S_ISDIR(cache.lstat().st_mode) and not (cache / "objects/info/alternates").exists()
    sdk = ROOT / "Vendor/HanlinSDK"
    profile = {"completeSelectedSourceReverified": False, "sdkExists": sdk.exists()}
    if result["state"] == "PASS_ORIGINAL_UNION10_INSTALL_CHECK":
        assert set(closures) == phases and "admission" in result
        assert json.loads((EV / "RESOURCE-ADMISSION.json").read_text()) == result["admission"]
        assert stat.S_ISDIR(sdk.lstat().st_mode)
        head = read_git(["rev-parse", "HEAD"], "physical-sdk-revision").strip()
        assert head == SOURCE
        status = read_git(["status", "--porcelain=v1", "--untracked-files=normal"], "physical-sdk-status").splitlines()
        assert sorted(status) == [" M Package.swift", " M docs/agent-sdk/unified-package-manifest.json"]
        install = json.loads((EV / "install-original.log").read_text())
        check = json.loads((EV / "check-original.log").read_text())
        current = json.loads((sdk / ".hanlin-sdk/installation.json").read_text())
        assert install == check == current and check["state"] == "installed" and check["revision"] == SOURCE
        assert check["binaryTargets"] == [] and check["managedNativeTargets"] == [] and check["filesystemPackages"] == []
        meta = json.loads((ROOT / "CANONICAL-SELECTED-OBJECTS.json").read_text())
        assert check["products"] == meta["products"] and check["sourcePaths"] == meta["sourcePaths"] and len(check["targetOwners"]) == 15
        metadata = {
            "HanlinSDK.lock.json": module.sha(ROOT / "HanlinSDK.lock.json"),
            "Vendor/HanlinSDK/Package.swift": module.sha(sdk / "Package.swift"),
            "Vendor/HanlinSDK/docs/agent-sdk/unified-package-manifest.json": module.sha(sdk / "docs/agent-sdk/unified-package-manifest.json"),
            "Vendor/HanlinSDK/.hanlin-sdk/installation.json": module.sha(sdk / ".hanlin-sdk/installation.json"),
        }
        assert metadata["HanlinSDK.lock.json"] == result["lockSHA256"]
        assert metadata["Vendor/HanlinSDK/Package.swift"] == result["manifestSHA256"] == "8e7b2c94dd8d4a32baaba1148bc570f028fffe23a2c866d6eba7fa97b3d6bc52"
        assert metadata["Vendor/HanlinSDK/docs/agent-sdk/unified-package-manifest.json"] == result["generatedManifestSHA256"] == "927bedfe188e7b74e41c5ac348dbde584f477c77b58f103d32fc7d33bf7bc64f"
        assert metadata["Vendor/HanlinSDK/.hanlin-sdk/installation.json"] == result["receiptSHA256"]
        inventory = verify_selected_sources(sdk, meta)
        assert module.sha(EV / "SELECTED-SOURCE-736.json") == result["selectedSourceSHA256"]
        issued = json.loads((EV / "SELECTED-SOURCE-736.json").read_text())
        assert issued == {"revision": SOURCE, "sourcePaths": check["sourcePaths"], "records": inventory}
        protection_path = EV / "SOURCE-PROTECTION.json"
        assert module.sha(protection_path) == result["protectionSHA256"]
        protection = json.loads(protection_path.read_text())
        expected_dirs = {
            str(sdk / "Packages/HanlinPresentationSDK/Sources/HanlinChatUI/CodeFences/Resources"),
            str(sdk / "Packages/HanlinPresentationSDK/Sources/HanlinRichUI/Resources/OpenUI"),
        }
        assert len(protection["directories"]) == 2 and {r["path"] for r in protection["directories"]} == expected_dirs
        for record in protection["directories"]:
            details = Path(record["path"]).lstat()
            assert stat.S_ISDIR(details.st_mode) and details.st_ino == record["inode"]
            assert details.st_uid == record["uid"] == 501 and stat.S_IMODE(details.st_mode) == record["mode"]
            assert record["initialFlags"] == 0 and record["addedFlags"] == stat.UF_IMMUTABLE
            assert details.st_flags == record["initialFlags"] | record["addedFlags"]
        profile = {"completeSelectedSourceReverified": True, "SDKRevision": head,
            "selectedSourceFiles": len(inventory), "metadata": metadata,
            "onlyReceiptBoundGeneratedModifications": status,
            "protectedOriginalStaticDirs": protection["directories"],
            "protectionSHA256": module.sha(protection_path),
            "protectionReviewByUTC": protection["reviewByUTC"]}
    fcntl.flock(lock, fcntl.LOCK_UN)
assert time.monotonic() < deadline
signal.setitimer(signal.ITIMER_REAL, 0)
full = {"at": module.utc(), "status": "PHYSICALLY_CLOSED_AND_SOURCE_REVERIFIED" if profile["completeSelectedSourceReverified"] else "PHYSICALLY_CLOSED_INSTALLATION_FAILED",
    "adapter": "new source-bound adapter of actual0ab273 protocol; not recovered original executable",
    "protocolReceiptSHA256": PROTOCOL, "adapterSHA256": module.sha(Path(__file__)),
    "resultSHA256": module.sha(EV / "RESULT.json"), "originalResult": result["state"],
    "controllerSHA256": INSTALLER, "knownPIDs": sorted(known), "knownPrivateGroups": sorted(groups),
    "controllerPrivateGroupQualified": identity["pgid"] == identity["pid"],
    "samples": samples, "normalOwnLockFree": True, "allOriginalRecordedChildrenClosed": True,
    "immutableStagedInputsPreserved": immutable_inputs, "mutableGitAdministrationNotClaimedUnchanged": True,
    "sourceProfile": profile, "physicalCommands": physical_commands,
    "allOwnRAMGiBReturned": .75, "allOwnNewDiskGiBReturned": .25,
    "activeNativeOrBuildClaim": False, "nativeAcceptance": False, "automaticSuccessor": False,
    "freeBytes": shutil.disk_usage("/System/Volumes/Data").free,
    "adapterWholeSeconds": 40, "seconds": time.monotonic() - started}
with (EV / "PHYSICAL-CLOSURE.json").open("x") as stream:
    stream.write(json.dumps(full, indent=2) + "\n")
print(json.dumps({"full": full, "path": str(EV / "PHYSICAL-CLOSURE.json"),
    "sha256": module.sha(EV / "PHYSICAL-CLOSURE.json")}), flush=True)
