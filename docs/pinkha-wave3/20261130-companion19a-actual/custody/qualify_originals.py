"""Qualify already-retained originals; no archive/network/child/test invocation."""
from pathlib import Path
import hashlib
import json
import re

ROOT = Path(__file__).resolve().parent
ORIGINALS = ROOT / "originals"


def ident(raw):
    return {"bytes": len(raw), "sha256": hashlib.sha256(raw).hexdigest(),
            "gitBlob": hashlib.sha1(b"blob " + str(len(raw)).encode() + b"\0" + raw).hexdigest()}


def dump(name, value):
    raw = (json.dumps(value, ensure_ascii=False, indent=2) + "\n").encode()
    (ROOT / name).write_bytes(raw)
    return {"path": name, **ident(raw)}


stream_raw = (ROOT / "stream-verification.receipt.json").read_bytes()
assert ident(stream_raw)["sha256"] == "bb01e4b313321be5d81b90f54dfd11be17808fc46d4a2f9ef0a91a4fc6c0dbb2"
stream = json.loads(stream_raw)
assert stream["status"] == "PASS_COMPLETE_ZIP_STREAM_VERIFICATION_AND_RETAINED_ORIGINAL_JOIN"
members = {row["path"]: row for row in stream["members"]}
assert len(members) == len(stream["members"]) == 633
assert all(row["wholeCRCAndSHARead"] is True for row in members.values())
assert stream["expandedBytes"] == 326536876 and stream["retainedBytes"] == 67105998
selected = {}


def original(name):
    raw = (ORIGINALS / name).read_bytes()
    pin = members[name]
    assert len(raw) == pin["bytes"] and hashlib.sha256(raw).hexdigest() == pin["sha256"], name
    selected[name] = {"member": name, **ident(raw), "crc32": pin["crc32"],
                      "role": "WHOLE_ORIGINAL_MEMBER_OF_DURABLE_AUTHENTICATED_ZIP"}
    return raw


def read_json(name):
    return json.loads(original(name))


prefix = "app-split-evidence/"
restore = read_json(prefix + "composition-restore.receipt.json")
lifetime = read_json(prefix + "composition-lifetime.receipt.json")
paired = read_json(prefix + "composition-paired.receipt.json")
acceptance = read_json(prefix + "paired-product/acceptance.json")
before = read_json(prefix + "composition-before-paired-whole-source.json")
after = read_json(prefix + "composition-after-paired-whole-source.json")
host = read_json(prefix + "host-sdk-producer.json")
log = original(prefix + "paired-product/mini-build.log").decode("utf-8")
assert restore["status"] == "PASS_CURRENT_PREPARATION_REUSE" and restore["failure"] is None
assert lifetime["status"] == "REUSED_VERIFIED_UNMODIFIED_FIVE_PASS" and lifetime["failure"] is None
assert lifetime["lifetime"]["testsExecutedHere"] == 0
assert lifetime["lifetime"]["focusedResolverExecutedHere"] is False
assert paired["status"] == "FAIL"
assert acceptance["status"] == "BUILD_FAILED" and acceptance["mini_build"] == "EXECUTED_FAIL"
assert acceptance["ai_build"] == acceptance["ui"] == "NOT_RUN"
assert restore["prepared"]["source"]["commit"] == acceptance["sha"] == before["head"] == after["head"] == \
    "19a2914573ae281f2cb41510abd78e4543d63734"
assert restore["prepared"]["source"]["tree"] == "3b9d810aa94619e679911d0cf54eee212a8d1ec5"
assert restore["prepared"]["source"]["parent"] == "4f1be30b4ee52e1d7836eea87464cf082382a4bf"
phases = []
for label, value in (("restore", restore), ("lifetime-reuse", lifetime), ("paired", paired)):
    commands = value["commands"]
    assert value["allKnownGroupsClosed"] is True and value["witnessedDescendantsClosed"] is True
    assert all(row["closed"] is True and row["signals"] == [] for row in commands)
    witnesses = []
    for row in commands:
        if "descendantClosure" not in row:
            continue
        closure = row["descendantClosure"]
        assert closure["closed"] is True and closure["failures"] == []
        assert all(p["closed"] is True and p["signals"] == [] for p in closure["processes"])
        assert all(p["positiveAbsence"] is True and p["signalAuthority"] is False
                   for p in closure["unadmittedObservations"])
        assert all(g["positiveAbsence"] is True and g["signalsSentToThisGroupByObserver"] == []
                   for g in closure["observedGroups"])
        witnesses.append({"argv": row["argv"], "seconds": row["finishedUnix"]-row["startedUnix"],
            "exitCode": row["exitCode"], "ownedHistories": len(closure["processes"]),
            "provisionalHistories": len(closure["unadmittedObservations"]),
            "groups": len(closure["observedGroups"]), "accounting": closure["processRecordAccounting"],
            "events": closure["events"], "traceBytes": closure["traceBytes"],
            "allObservedClosed": True, "signals": [], "unobservedProcessClaim": False})
    phases.append({"phase": label, "status": value["status"], "failure": value["failure"],
        "directOwnerCalls": len(commands), "knownGroupsClosed": True, "witnessedDescendants": witnesses,
        "successfulDirectCommands": sum(row["exitCode"] == 0 for row in commands),
        "failedDirectCommands": sum(row["exitCode"] != 0 for row in commands)})
assert [x["directOwnerCalls"] for x in phases] == [55, 7, 4]
errors = re.findall(r"^(.+\.swift:[0-9]+:[0-9]+: error: .+)$", log, flags=re.MULTILINE)
assert len(errors) == 1 and errors[0].endswith(
    "HanlinScriptingPlatform.swift:2855:33: error: cannot find 'HanlinMiniAppAssistantToolRuntime' in scope")
assert acceptance["build_commands"]["mini_build"]["exit"] == 65
assert set(before["rows"]) == set(after["rows"]) and len(before["rows"]) == before["count"] == after["count"] == 1882
keys = ("bytes", "sha256", "gitBlob", "mode")
assert all({key: row[key] for key in keys} == {key: after["rows"][name][key] for key in keys}
           for name, row in before["rows"].items())
assert before["generatedOverrides"] == after["generatedOverrides"]
assert before["generatedInputIdentities"] == after["generatedInputIdentities"]
assert before["resolvedXcodeLock"] == after["resolvedXcodeLock"]
exports = [name for name in members if name.endswith(("HanlinMiniApps-simulator.zip", "producer-manifest.json"))]
assert exports == []
qualification = {
    "schema": "hanlin-companion-19a-original-outcome-qualification-v1",
    "status": "QUALIFIED_ORIGINAL_FAIL_NO_COMPANION_PRODUCT",
    "source": restore["prepared"]["source"],
    "run": {"runID": 46417764890, "jobID": 141844736902, "workflowID": 419196373,
            "artifactID": 15379873820, "aggregate": "FAIL"},
    "archive": {"bytes": 243800365,
        "sha256": "5dd789ce145541622e758b3a39259b161952f8fa597686d81e663ee434c55fa0",
        "libraryFileID": "libfile_fde3_f-eb1461aa0d3481918e1e7587cec6bb19_d52b211aea588191a4774fdc87e8f421",
        "fileID": "file_00000000d2988212b096bfba4095ca7e", "version": 0,
        "completeCRCAndSHAReadMembers": 633, "expandedBytes": 326536876},
    "intakeHistory": {"initial": stream["priorIntake"], "streamContinuation": {
        "readerGitBlob": "bd8ee148077237f9e0611a3a5a370ad8821ac307",
        "status": stream["status"], "elapsedSeconds": stream["elapsedSeconds"],
        "retainedBytes": 67105998, "retainedOriginalFiles": 479, "capBytes": 67108864,
        "newExtractedOriginalBytes": 0, "tests": 0, "children": 0, "networkReads": 0}},
    "phases": phases,
    "firstCompilerFailure": {"originalLine": errors[0], "uniqueSwiftCompilerDiagnostics": 1,
        "miniBuildExit": 65, "originalBuildCommand": acceptance["build_commands"]["mini_build"],
        "originalPairedDurationSeconds": acceptance["duration_seconds"]},
    "sourceBeforeAfter": {"rows": 1882, "allWholeIdentitiesEqual": True,
        "generatedOverrides": len(before["generatedOverrides"]),
        "generatedInputIdentitiesEqual": True, "actualResolvedLock": before["resolvedXcodeLock"]},
    "acceptedScope": {"currentPhysicalPreparation": "PASS_CURRENT_PREPARATION_REUSE",
        "Host191AndForeground53": "ORIGINAL_EVIDENCE_REUSE_WITH_CURRENT_ADMISSION_ONLY",
        "unmodifiedFive": lifetime["lifetime"]["origin"], "fiveExecutedHere": 0,
        "MiniBuild": "EXECUTED_FAIL", "AI_BUILD": "NOT_RUN", "PAIRED_UI3": "NOT_RUN",
        "HANLIN_NATIVE_SCRIPT_HANDLER_METHOD": "NOT_RUN", "CURRENT_COMPANION_EXPORT": "ABSENT"},
    "noExport": {"namedCompanionZipOrProducerManifestMembers": exports,
                 "partialBuildOutputAcceptance": False},
    "sourceCorrection": {"handoffGitBlob": "c9668b5c2efd6ed03c2abc3066b0c20d0940c9e0",
        "independentPeerGitBlob": "3bb2a5fcbe527b41d2d728761325f08a99fcd31e",
        "sourceOnly": True, "compileOrRuntime": "NOT_RUN"},
    "originals": list(selected.values()),
}
qualification_ref = dump("qualification.json", qualification)
index = {"schema": "hanlin-companion-19a-original-custody-index-v1",
         "archive": qualification["archive"], "completeMemberInventory": {
             "path": "stream-verification.receipt.json", **ident(stream_raw)},
         "qualifiedOriginalRoles": list(selected.values()), "qualification": qualification_ref,
         "controls": [{"path": name, **ident((ROOT/name).read_bytes())} for name in
             ("read_originals.py", "reader-inverse.json", "verify_remaining_originals.py",
              "stream-reader-inverse.json", "stream-verification.original.stdout", "stream-verification.original.stderr",
              "intake.original.stderr", "qualify_originals.py")],
         "allRawMembersRemainInDurableWholeZip": True,
         "nativeTestsOrBuildsDuringCustody": 0, "additionalArtifactDownloads": 0}
index_ref = dump("SOURCE-INDEX.json", index)
handoff = {"schema": "hanlin-companion-19a-original-outcome-handoff-v1", "status": qualification["status"],
    "index": index_ref, "qualification": qualification_ref, "archive": qualification["archive"],
    "firstFailure": qualification["firstCompilerFailure"], "scope": qualification["acceptedScope"],
    "resourceHistory": qualification["intakeHistory"],
    "nextWork": "Exact source-only shared validator extraction plus direct19a admission. Root owns review, publication and any single future dispatch.",
    "noAutomaticRetry": True}
handoff_ref = dump("HANDOFF.json", handoff)
print(json.dumps({"handoff": handoff_ref, "index": index_ref, "qualification": qualification_ref,
                  "phaseCounts": [x["directOwnerCalls"] for x in phases], "sourceRows": 1882}))
