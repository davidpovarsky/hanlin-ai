#!/usr/bin/env python3
"""Explicit local binding for the unchanged original Gauge preparation/native gate.

The request and admission are real local records. No GitHub identity is created.
The local lease records this controller, not a mac-storage-launched build.
"""
from __future__ import annotations

import argparse
import copy
import datetime
import fcntl
import hashlib
import importlib.util
import json
import math
import os
from pathlib import Path
import re
import signal
import stat
import subprocess
import sys
import time

import run_original_native as native
from original_native import gauge, local_allocated_blocks, gauge_continuation

EXECUTION_SHA256 = "ad83da07639d77cf67f1669d43a05fa6f38c86ce04093481d1b42b415d551bdf"
SAMPLER_SHA256 = "82504e43d5a46b8730875ec452120db9886353cb39084d35d47d9b98e8ce1454"
GIB = 1024 ** 3
OWN_BYTES = {"build": 5_000_000_000, "test": 1_000_000_000}
MAX_TOTAL_SECONDS = 9180  # staging300 + original preparation1200 + phases7320 + cleanup360
BUILD_TOTAL_SECONDS = 6270  # staging300 + preparation1200 + build4410 + cleanup360
SOURCE_FILES = (
    "Scripts/CI/IntegrationValidation/run_original_native_local_gauge.py",
    "Scripts/CI/IntegrationValidation/original_native/local_allocated_blocks.py",
    "Scripts/CI/SimulatorAcceptance/execution.py",
)

DARWIN_IDENTITY_SOURCE = r"""/* Typed, read-only Darwin process identity snapshot for the original Gauge monitor.
 * Built against the installed Apple SDK; no copied structure layout or RSS query.
 * The caller retains its original five-second utility and owned-group cleanup.
 */
#if !defined(__APPLE__) || !defined(__MACH__)
#error This utility requires the public Darwin SDK.
#endif
#include <sys/types.h>
#include <sys/sysctl.h>
#include <unistd.h>
#include <errno.h>
#include <inttypes.h>
#include <signal.h>
#include <stdio.h>
#include <stdlib.h>

#define MAX_TABLE_BYTES ((size_t)64 * 1024 * 1024)
#define MAX_OUTPUT_BYTES ((size_t)8 * 1024 * 1024)
#define SNAPSHOT_ATTEMPTS 3

static void timeout_exit(int signal_number) {
    (void)signal_number;
    _exit(124);
}

static int failure(const char *message) {
    fprintf(stderr, "%s\n", message);
    return 1;
}

static int compare_pid(const void *left, const void *right) {
    const struct kinfo_proc *a = left;
    const struct kinfo_proc *b = right;
    return (a->kp_proc.p_pid > b->kp_proc.p_pid) -
           (a->kp_proc.p_pid < b->kp_proc.p_pid);
}

int main(int argc, char **argv) {
    (void)argv;
    if (argc != 1)
        return failure("No arguments are accepted.");
    struct sigaction action = {0};
    action.sa_handler = timeout_exit;
    if (sigemptyset(&action.sa_mask) != 0 || sigaction(SIGALRM, &action, NULL) != 0)
        return failure("Cannot establish the finite identity-only timeout.");
    alarm(4); /* Strictly inside the unchanged external five-second utility limit. */

    int mib[4] = {CTL_KERN, KERN_PROC, KERN_PROC_ALL, 0};
    struct kinfo_proc *table = NULL;
    size_t received = 0;
    for (int attempt = 0; attempt < SNAPSHOT_ATTEMPTS; ++attempt) {
        size_t required = 0;
        if (sysctl(mib, 4, NULL, &required, NULL, 0) != 0) {
            perror("KERN_PROC_ALL size");
            return 1;
        }
        if (required == 0 || required > MAX_TABLE_BYTES)
            return failure("Process table size is absent or exceeds the explicit memory bound.");
        size_t slack = required / 4 + 64 * sizeof(struct kinfo_proc);
        size_t capacity = required + (slack < MAX_TABLE_BYTES - required ?
                                     slack : MAX_TABLE_BYTES - required);
        table = malloc(capacity);
        if (table == NULL)
            return failure("Cannot allocate the complete process table.");
        received = capacity;
        if (sysctl(mib, 4, table, &received, NULL, 0) == 0) {
            if (received == 0 || received > capacity ||
                received % sizeof(struct kinfo_proc) != 0) {
                free(table);
                return failure("Process table is empty, truncated or has an invalid typed byte count.");
            }
            break;
        }
        int saved_errno = errno;
        free(table);
        table = NULL;
        /* Only a size race can retry; no sleep, per-PID call or general error retry. */
        if (saved_errno != ENOMEM || attempt + 1 == SNAPSHOT_ATTEMPTS) {
            errno = saved_errno;
            perror("KERN_PROC_ALL snapshot");
            return 1;
        }
    }
    if (table == NULL)
        return failure("No complete process snapshot was obtained.");
    const size_t count = received / sizeof(struct kinfo_proc);
    qsort(table, count, sizeof(struct kinfo_proc), compare_pid);

    const pid_t self = getpid(), parent = getppid(), group = getpgrp();
    int found_self = 0;
    size_t output_bytes = 0;
    for (size_t index = 0; index < count; ++index) {
        const pid_t pid = table[index].kp_proc.p_pid;
        const pid_t ppid = table[index].kp_eproc.e_ppid;
        const pid_t pgid = table[index].kp_eproc.e_pgid;
        if (pid < 0 || ppid < 0 || pgid < 0 ||
            (pid == 0 && (ppid != 0 || pgid != 0)) ||
            (index > 0 && table[index - 1].kp_proc.p_pid == pid)) {
            free(table);
            return failure("Process identities are negative, duplicated or invalid.");
        }
        if (pid == self) {
            if (ppid != parent || pgid != group) {
                free(table);
                return failure("The observation process identity changed.");
            }
            found_self = 1;
        }
        const int length = snprintf(NULL, 0, "%" PRIdMAX " %" PRIdMAX " %" PRIdMAX "\n",
                                    (intmax_t)pid, (intmax_t)ppid, (intmax_t)pgid);
        if (length <= 0 || (size_t)length > MAX_OUTPUT_BYTES - output_bytes) {
            free(table);
            return failure("Complete identity output exceeds the original parser bound.");
        }
        output_bytes += (size_t)length;
    }
    if (!found_self) {
        free(table);
        return failure("The complete snapshot omitted its actual observation process.");
    }
    char *output = malloc(output_bytes + 1);
    if (output == NULL) {
        free(table);
        return failure("Cannot allocate the bounded identity output.");
    }
    size_t used = 0;
    for (size_t index = 0; index < count; ++index) {
        const int length = snprintf(output + used, output_bytes - used + 1,
                                    "%" PRIdMAX " %" PRIdMAX " %" PRIdMAX "\n",
                                    (intmax_t)table[index].kp_proc.p_pid,
                                    (intmax_t)table[index].kp_eproc.e_ppid,
                                    (intmax_t)table[index].kp_eproc.e_pgid);
        if (length <= 0 || (size_t)length > output_bytes - used) {
            free(output);
            free(table);
            return failure("Identity formatting did not preserve the full typed table.");
        }
        used += (size_t)length;
    }
    free(table);
    const int written = used == output_bytes &&
        fwrite(output, 1, output_bytes, stdout) == output_bytes && fflush(stdout) == 0;
    free(output);
    if (!written)
        return failure("The complete identity output could not be written.");
    alarm(0);
    return 0;
}
"""
DARWIN_IDENTITY_HEADERS = [
    {"path": "/Applications/Xcode_27.2.app/Contents/Developer/Platforms/MacOSX.platform/Developer/SDKs/MacOSX.sdk/usr/include/sys/sysctl.h",
     "sha256": "d6d627d3353607f4078079051e09ea0e9a3b32a6771934be1ac5d89fbe93b1c7"},
    {"path": "/Applications/Xcode_27.2.app/Contents/Developer/Platforms/MacOSX.platform/Developer/SDKs/MacOSX.sdk/usr/include/sys/proc.h",
     "sha256": "593af71b2740ba6248995691280bcb15f8900d46b1d9868f7345084aa0692949"},
]


def regular(path):
    path = Path(path)
    native.require(path.is_absolute() and path.resolve() == path and path.is_file()
                   and not path.is_symlink() and stat.S_ISREG(path.lstat().st_mode),
                   "Missing or aliased regular input: " + str(path))
    return path


def directory(path):
    path = Path(path)
    native.require(path.is_absolute() and path.resolve() == path and path.is_dir()
                   and not path.is_symlink(), "Missing or aliased directory: " + str(path))
    return path


def document(reference):
    native.require(set(reference) == {"path", "sha256"}
                   and re.fullmatch(r"[0-9a-f]{64}", reference["sha256"]), "Invalid evidence reference")
    path = regular(reference["path"])
    native.require(native.sha_file(path) == reference["sha256"], "Evidence hash changed: " + str(path))
    return json.loads(path.read_bytes())


def integer(value, name, *, minimum=0):
    native.require(type(value) is int and value >= minimum, "Invalid finite integer: " + name)
    return value


def timestamp(value):
    result = datetime.datetime.fromisoformat(value.replace("Z", "+00:00"))
    native.require(result.tzinfo is not None, "Timestamp must include timezone")
    return result.timestamp()


def validate_request(request, admission, baseline, identity, environment, *, phase="preparation"):
    """Pure joins; a request is not itself a resource observation or test result."""
    native.require(request["schemaVersion"] == admission["schemaVersion"] == baseline["schemaVersion"] == 1
                   and request["executionKind"] == "local" and request["mode"] == gauge.MODE,
                   "Require the explicit local Gauge request")
    native.require(environment.get("GITHUB_ACTIONS") != "true", "Local entrypoint cannot claim a hosted run")
    native.require(re.fullmatch(r"[0-9a-f]{40}", request["sourceSHA"])
                   and re.fullmatch(r"local-gauge-[A-Za-z0-9_.-]{1,100}", request["runID"]),
                   "Missing exact local source/run identity")
    integer(request["runAttempt"], "runAttempt", minimum=1)
    expected = request["host"]
    native.require(all(expected[key] == identity[key] for key in ("nodeName", "uid", "system", "architecture"))
                   and identity["system"] == "Darwin" and identity["architecture"] == "arm64"
                   and identity["uid"] != 0 and expected["sentinelHostID"], "Actual local host differs")
    native.require(admission["status"] == "LOCAL_GAUGE_RESOURCE_ADMISSION"
                   and admission["sourceSHA"] == baseline["sourceSHA"] == request["sourceSHA"]
                   and admission["ownerConversation"] == baseline["ownerConversation"] == request["ownerConversation"]
                   and admission["workspace"] == baseline["workspace"] == request["workspace"]
                   and admission["sessionRoot"] == baseline["sessionRoot"] == request["sessionRoot"]
                   and admission["host"] == expected
                   and admission["reservationReference"] == request["reservationReference"]
                   and admission["runID"] == request["runID"]
                   and admission["runAttempt"] == request["runAttempt"], "Local custody/admission join differs")
    native.require(baseline["status"] == "LOCAL_GAUGE_STAGING_BASELINE"
                   and baseline["sourceInventorySHA256"] == request["sourceInventorySHA256"],
                   "Missing genuine staging-start allocation observation")
    native.require(admission["admittedPhase"] == phase, "This record does not admit the next local phase")
    for stage, own in {"preparation": OWN_BYTES["build"], **OWN_BYTES}.items():
        row = admission["resources"][stage]
        integer(row["ownNewBytes"], "ownNewBytes", minimum=1)
        native.require(row["ownNewBytes"] == own, "Original incremental allowance changed")
        integer(row["peerGrowthBytes"], "peerGrowthBytes")
        integer(row["osMarginBytes"], "osMarginBytes", minimum=GIB)
        integer(row["maxRSSBytes"], "maxRSSBytes", minimum=1)
        native.require(row["maxRSSBytes"] == request["maxRSSBytes"][stage], "RSS estimate differs from the reviewed request")
    native.require(timestamp(admission["expiresAt"]) > timestamp(admission["observedAt"])
                   and timestamp(admission["expiresAt"]) <= timestamp(baseline["observedAt"]) + MAX_TOTAL_SECONDS,
                   "Admission exceeds finite original phase envelope")
    return True

def identity_inventory_compile_argv(source, executable):
    developer = "/Applications/Xcode_27.2.app/Contents/Developer"
    return [developer + "/Toolchains/XcodeDefault.xctoolchain/usr/bin/clang",
            "-std=c11", "-O2", "-Wall", "-Wextra", "-Werror", "-arch", "arm64",
            "-isysroot", developer + "/Platforms/MacOSX.platform/Developer/SDKs/MacOSX27.2.sdk",
            str(source), "-o", str(executable)]


def qualified_identity_inventory(request):
    """Bind the compiled operational utility; this does not compile or run it."""
    proof_reference = request["identityInventoryQualification"]
    proof = document(proof_reference)
    executable_reference = request["identityInventoryExecutable"]
    native.require(set(executable_reference) == {"path", "sha256"}
                   and re.fullmatch(r"[0-9a-f]{64}", executable_reference["sha256"]),
                   "Invalid identity executable reference")
    executable = regular(executable_reference["path"])
    source_reference = proof["source"]
    native.require(set(source_reference) == {"path", "sha256"}, "Invalid identity source reference")
    source = regular(source_reference["path"])
    source_sha = native.sha_bytes(DARWIN_IDENTITY_SOURCE.encode())
    native.require(proof["schemaVersion"] == 1
                   and proof["status"] == "DARWIN_KERN_PROC_ALL_IDENTITY_QUALIFIED"
                   and proof["host"] == request["host"]
                   and proof["executable"] == executable_reference
                   and source_reference["sha256"] == source_sha == native.sha_file(source)
                   and source.read_bytes() == DARWIN_IDENTITY_SOURCE.encode()
                   and native.sha_file(executable) == executable_reference["sha256"]
                   and os.access(executable, os.X_OK)
                   and source.stat().st_uid == executable.stat().st_uid == os.getuid()
                   and not (source.stat().st_mode & 0o022 or executable.stat().st_mode & 0o022),
                   "Identity utility source/binary/custody qualification differs")
    native.require(not source.is_relative_to(Path(request["workspace"]))
                   and not executable.is_relative_to(Path(request["workspace"]))
                   and source != executable and proof["installedHeaders"] == DARWIN_IDENTITY_HEADERS,
                   "Identity utility must use the exact SDK outside the product workspace")
    sdk_parent = Path("/Applications/Xcode_27.2.app/Contents/Developer/Platforms/MacOSX.platform/Developer/SDKs")
    native.require((sdk_parent / "MacOSX27.2.sdk").resolve(strict=True) == sdk_parent / "MacOSX.sdk",
                   "Compiler SDK alias no longer resolves to the authenticated canonical SDK")
    for reference in DARWIN_IDENTITY_HEADERS:
        native.require(native.sha_file(regular(reference["path"])) == reference["sha256"],
                       "Installed typed Darwin header changed")
    controller = proof["controllerPID"]
    controller_group = proof["controllerPGID"]
    native.require(type(controller) is int and controller > 1
                   and type(controller_group) is int and controller_group > 1,
                   "Identity qualification controller custody is absent")
    for row, command in ((proof["compile"], identity_inventory_compile_argv(source, executable)),
                         (proof["sample"], [str(executable)])):
        monitor_probe_record(row, command, controller)
        for label in ("stdout", "stderr"):
            output = regular(row[label])
            native.require(native.sha_file(output) == row[label + "SHA256"],
                           "Identity qualification output changed")
        native.require(regular(row["stderr"]).stat().st_size == 0,
                       "Identity qualification emitted diagnostics")
    sample = regular(proof["sample"]["stdout"]).read_text(encoding="ascii")
    owned_pid_snapshot(sample, controller, controller_group, proof["sample"]["pid"])
    return [str(executable)]


def build_context(request, admission, baseline, request_reference):
    workspace, session = directory(request["workspace"]), directory(request["sessionRoot"])
    identity_inventory_argv = qualified_identity_inventory(request)
    native.require(workspace == Path(__file__).resolve().parents[3]
                   and not workspace.is_relative_to(session) and not session.is_relative_to(workspace),
                   "Use this exact checkout and a distinct owned session")
    native.require(session.stat().st_uid == workspace.stat().st_uid == os.getuid(), "Local root ownership differs")
    proof, temporary = Path(request["proofRoot"]), Path(request["temporaryRoot"])
    native.require(proof.is_relative_to(session) and temporary.is_relative_to(session)
                   and proof != temporary and not proof.is_relative_to(temporary) and not temporary.is_relative_to(proof)
                   and proof.resolve() == proof and temporary.resolve() == temporary
                   and not proof.exists() and not temporary.exists(), "Fresh local output roots required")
    node = regular(request["nodeExecutable"])
    native.require(native.sha_file(node) == request["nodeSHA256"] and os.access(node, os.X_OK),
                   "Explicit Node bytes differ")
    if not node.is_relative_to(session):
        reuse = document(request["nodeReuseProof"])
        native.require(reuse["existingNodePath"] == str(node) and reuse["nodeSHA256"] == request["nodeSHA256"]
                       == "336b5b3ebc5deb86df842102b20b6e4761605b7a667823e68dda7761b91a161b"
                       and reuse["nodeVersion"] == "v24.5.0" and reuse["npmVersion"] == "11.5.1"
                       and reuse["readOnlyReuse"] is True and reuse["newBinaryDownload"] is False
                       and reuse["originalArchiveSHA256"] == "2a4172474565ecb8f0c87a1520590e00d6b28a78594c220d38eef991763dc276"
                       and reuse["sourceReceiptSHA256"] == "17951a5b7ed5a4c23772e7b98c4be2ce7cfb47ed1e25de1e0a0be02a0c10174b",
                       "Existing Node must join its actual original qualification")
        original_node = document({"path": reuse["sourceReceipt"], "sha256": reuse["sourceReceiptSHA256"]})
        native.require(original_node["status"] == "ORIGINAL_NODE245_TOOLCHAIN_VERIFIED", "Original Node was not qualified")
    developer = directory(request["developerDirectory"])
    native.require(developer == Path("/Applications/Xcode_27.2.app/Contents/Developer"),
                   "Explicit per-process DeveloperDir differs")
    python = regular(request["pythonExecutable"])
    python_bin = directory(request["pythonBinDirectory"])
    native.require(python == Path(sys.executable).resolve() and (python_bin / "python3").resolve() == python,
                   "Use the admitted actual Python executable and command directory")
    additional = [Path(path) for path in request["additionalObservedRoots"]]
    allowed_shared = {Path.home() / "Library/Caches/org.swift.swiftpm",
                      Path.home() / "Library/org.swift.swiftpm"}
    native.require(len(additional) <= 2 and set(additional) <= allowed_shared,
                   "Only explicitly named SwiftPM shared roots may be observed")
    for path in additional:
        native.require(path.is_absolute() and path.resolve() == path and not path.is_symlink(),
                       "Shared observation path is aliased")
        if path.exists():
            directory(path)
    continuation = None
    roots = [workspace, session, *additional]
    if "testOnlyContinuation" in request:
        continuation = gauge_continuation.load_context(request, gauge.load_contract())
        retained = directory(continuation["priorSession"])
        device = directory(Path.home() / "Library/Developer/CoreSimulator/Devices"
                           / continuation["ready"]["owner"]["udid"])
        native.require(retained.stat().st_uid == device.stat().st_uid == os.getuid(),
                       "Continuation products/device ownership differs")
        roots.extend((retained, device))
    native.require(len(roots) == len(set(roots)) and not any(x != y and x.is_relative_to(y) for x in roots for y in roots),
                   "Allocation roots overlap")
    rows = baseline["allocatedRoots"]
    native.require(len(rows) == len(roots) and {row["path"] for row in rows} == set(map(str, roots)),
                   "Staging allocation roots differ")
    for row in rows:
        integer(row["allocatedBytes"], "baseline allocation")
        native.require(type(row["present"]) is bool and (row["present"] or row["allocatedBytes"] == 0),
                       "Absent staging root cannot have invented bytes")
    native.require(not (session / "local-execution-lease.json").exists(), "Local execution lease already exists")
    temporary.mkdir(parents=True, exist_ok=False)
    for name in ("npm-cache", "tmp"):
        (temporary / name).mkdir()
    environment = {"DEVELOPER_DIR": str(developer), "PATH": str(node.parent) + os.pathsep + str(python_bin)
                   + os.pathsep + os.environ.get("PATH", "/usr/bin:/bin:/usr/sbin:/sbin"),
                   "npm_config_cache": str(temporary / "npm-cache"), "TMPDIR": str(temporary / "tmp")}
    return {**request, "workspace": workspace, "sessionRoot": session, "proofRoot": proof,
            "temporaryRoot": temporary, "environment": environment, "allocationRoots": roots,
            "baseline": baseline, "admission": admission, "requestReference": request_reference,
            "continuationData": continuation, "identityInventoryArgv": identity_inventory_argv}



def monitor_probe_record(row, argv, controller_pid):
    """Exclude only this completed observation process, never historical PID numbers."""
    ending = row.get("termination", {})
    native.require(row.get("argv") == argv and type(row.get("pid")) is int
            and row["pid"] > 1 and row.get("pgid") == row["pid"]
            and row["pid"] != controller_pid and row.get("exitCode") == 0
            and row.get("processExitCode") == 0 and row.get("timedOut") is False
            and ending.get("exit_code") == 0 and ending.get("signal_sent") is False
            and ending.get("forced_kill") is False
            and ending.get("owned_process_group") == row["pid"]
            and ending.get("owned_process_group_empty") is True
            and ending.get("owned_group_status") == "CONFIRMED_EMPTY",
            "Observation utility lacks natural-zero owned closure")
    return {"pid": row["pid"], "pgid": row["pgid"], "argv": argv,
            "stdout": row["stdout"], "stdoutSHA256": row["stdoutSHA256"],
            "stderr": row["stderr"], "stderrSHA256": row["stderrSHA256"],
            "termination": copy.deepcopy(ending)}

def owned_pid_snapshot(text, controller_pid, controller_pgid, probe_pid,
                       native_pgid=None, native_running=False):
    """Select controller, current native group and their observed PPID descendants."""
    native.require(isinstance(text, str) and len(text.encode()) <= 8 * 1024 ** 2,
            "PID/PPID/PGID inventory is absent or oversized")
    native.require(type(controller_pid) is int and controller_pid > 0
            and type(controller_pgid) is int and controller_pgid > 0
            and type(probe_pid) is int and probe_pid > 0 and probe_pid != controller_pid,
            "Actual controller/observation identity is required")
    native.require(native_pgid is None or type(native_pgid) is int and native_pgid > 0,
            "Malformed actual native group")
    native.require(type(native_running) is bool and (not native_running or native_pgid is not None),
            "Live native state requires its actual owned group")
    table = {}
    for line in text.splitlines():
        if not line.strip():
            continue
        fields = line.split()
        native.require(len(fields) == 3 and all(re.fullmatch(r"[0-9]+", value) for value in fields),
                "Malformed PID/PPID/PGID inventory row")
        pid, parent, group = map(int, fields)
        native.require(pid not in table and (pid > 0 or pid == parent == group == 0),
                "Duplicate or invalid PID identity")
        table[pid] = (parent, group)
    native.require(controller_pid in table and table[controller_pid][1] == controller_pgid,
            "Actual controller is missing or changed in PID inventory")
    native.require(table.get(probe_pid) == (controller_pid, probe_pid)
            and sum(group == probe_pid for _, group in table.values()) == 1,
            "Identity utility scope is not its exact childless observation process")
    # The exact ps row is removed only after monitor_probe_record proved its closure.
    # A later sample receives its own record; PID reuse is never globally excluded.
    del table[probe_pid]
    if native_running:
        native.require(native_pgid in table and table[native_pgid][1] == native_pgid,
                "Live original native leader is missing or changed")
    selected = {controller_pid}
    if native_pgid is not None:
        selected.update(pid for pid, (_, group) in table.items() if group == native_pgid)
    while True:
        added = {pid for pid, (parent, _) in table.items() if parent in selected}
        if added <= selected:
            break
        selected |= added
    native.require(all(pid > 0 for pid in selected), "Invalid owned descendant identity")
    return {pid: table[pid] for pid in sorted(selected)}

def parse_owned_rss(text, expected, controller_pid):
    native.require(isinstance(text, str) and len(text.encode()) <= 8 * 1024 ** 2
            and isinstance(expected, dict) and controller_pid in expected,
            "Owned RSS output or authenticated snapshot is absent")
    observed = {}
    for line in text.splitlines():
        if not line.strip():
            continue
        fields = line.split()
        native.require(len(fields) == 4 and all(re.fullmatch(r"[0-9]+", value) for value in fields),
                "Malformed targeted PID/PPID/PGID/RSS row")
        pid, parent, group, rss_kib = map(int, fields)
        native.require(pid in expected and pid not in observed and (parent, group) == expected[pid],
                "Targeted RSS identity is extra, duplicated or changed")
        observed[pid] = {"pid": pid, "ppid": parent, "pgid": group, "rssBytes": rss_kib * 1024}
    native.require(controller_pid in observed and observed[controller_pid]["rssBytes"] > 0,
            "Live controller RSS is missing or unproved")
    return sum(row["rssBytes"] for row in observed.values()), [observed[pid] for pid in sorted(observed)]

def confirm_owned_membership(before, after, rss_rows, controller_pid):
    native.require(controller_pid in before and controller_pid in after
            and after[controller_pid] == before[controller_pid],
            "Actual controller membership is missing or changed")
    native.require(set(after).issubset(before) and all(after[pid] == before[pid] for pid in after),
            "Owned descendant membership grew or changed during RSS observation")
    measured = {row["pid"] for row in rss_rows}
    native.require(controller_pid in measured and measured.issubset(before),
            "RSS membership is missing the controller or is extra")
    absent = []
    for pid in sorted((set(before) - set(after)) | (set(before) - measured)):
        native.require(pid != controller_pid, "Controller absence cannot qualify an RSS observation")
        try:
            os.kill(pid, 0)
        except ProcessLookupError:
            absent.append({"pid": pid, "signal": 0, "observation": "ProcessLookupError",
                           "positivelyAbsent": True})
        except OSError as error:
            raise RuntimeError("Missing owned PID absence is unknown: " + str(pid)) from error
        else:
            raise RuntimeError("Missing or regrouped owned PID still exists: " + str(pid))
    return absent

def owned_rss_observation(capture, controller_pid, controller_pgid, native_process, deadline=None, *, identity_argv):
    """Use <=20s total work for identities, owned RSS and a final membership join."""
    began = time.monotonic()
    until = min(began + 20, deadline) if deadline is not None else began + 20
    native.require(until - began > 10, "RSS observation lacks its finite identity/recheck reserve")
    native.require(isinstance(identity_argv, list) and len(identity_argv) == 1
                   and isinstance(identity_argv[0], str) and Path(identity_argv[0]).is_absolute(),
                   "Actual qualified identity utility argv is required")
    text, probe = capture(identity_argv, min(5, until - time.monotonic() - 5))
    native_pgid = native_process.pid if native_process is not None else None
    native_running = native_process is not None and native_process.poll() is None
    expected = owned_pid_snapshot(text, controller_pid, controller_pgid, probe["pid"],
                                  native_pgid, native_running)
    remaining = until - time.monotonic()
    native.require(remaining > 5, "RSS observation cannot retain its final membership check")
    pids = ",".join(str(pid) for pid in expected)
    native.require(len(pids) <= 32768, "Targeted PID argument exceeds finite command scope")
    rss_limit = min(15, remaining - 5)
    text, rss_probe = capture(["/bin/ps", "-p", pids, "-o", "pid=,ppid=,pgid=,rss="], rss_limit)
    total, rows = parse_owned_rss(text, expected, controller_pid)
    remaining = until - time.monotonic()
    native.require(remaining > 0, "RSS observation expired before membership recheck")
    membership_limit = min(5, remaining)
    text, final_probe = capture(identity_argv, membership_limit)
    still_running = native_process is not None and native_process.poll() is None
    after = owned_pid_snapshot(text, controller_pid, controller_pgid, final_probe["pid"],
                               native_pgid, still_running)
    absent = confirm_owned_membership(expected, after, rows, controller_pid)
    elapsed = time.monotonic() - began
    native.require(time.monotonic() <= until and elapsed <= 20, "RSS observation exceeded its finite work budget")
    identities = lambda value: [{"pid": pid, "ppid": pair[0], "pgid": pair[1]}
                                for pid, pair in value.items()]
    return total, {"method": "PID_PPID_PGID_ONLY_THEN_OWNED_RSS_AND_MEMBERSHIP_RECHECK",
        "budgetSeconds": 20, "elapsedSeconds": elapsed, "targetedRSSLimitSeconds": rss_limit,
        "membershipRecheckLimitSeconds": membership_limit, "controllerPID": controller_pid,
        "controllerPGID": controller_pgid, "nativePGID": native_pgid,
        "selectedIdentities": identities(expected), "finalIdentities": identities(after),
        "actualRSSRows": rows, "confirmedExitedPIDs": absent,
        "completedObservationUtilities": [probe, rss_probe, final_probe],
        "unknownRSSAccepted": False, "historicalPIDExclusions": False,
        "scope": "controller/current native group and PPID descendants; only each completed observation utility is excluded"}


class LocalGaugeRunner(gauge.GaugeRunner):
    """Only local custody, resource and owned-process supervision differ."""

    def __init__(self, context, contract, execution):
        self.execution = execution
        self.closed = True
        self.active_groups = set()
        self.test_only = context.get("continuationData") is not None
        self.phase_admission = "test" if self.test_only else "preparation"
        self.current_budget = context["admission"]["resources"][self.phase_admission]
        self.utility_index = 0
        self.stage = "test" if self.test_only else "build"
        self.stage_baseline = {row["path"]: row["allocatedBytes"] for row in context["baseline"]["allocatedRoots"]}
        self.original_baseline = dict(self.stage_baseline)
        remaining = timestamp(context["admission"]["expiresAt"]) - time.time()
        native.require(remaining > 360, "Actual admission is expired or lacks cleanup reserve")
        self.overall_deadline = time.monotonic() + remaining
        self.active_phase_deadline = self.overall_deadline
        self.build_deadline = time.monotonic() + max(0, timestamp(context["baseline"]["observedAt"]) + BUILD_TOTAL_SECONDS - time.time())
        self.cleanup_deadline = None
        self.current_process = None
        self.identity_inventory_argv = context["identityInventoryArgv"]
        self.known_groups = set()
        super().__init__("ios-gauge", contract, execution_context=context)
        self.data.update(executionKind="local", githubIdentityClaimed=False,
                         localRequest=context["requestReference"], actualHost=context["host"],
                         localAdmission=context["admission"], stagingBaseline=context["baseline"],
                         sharedCacheGrowthIsConservativelyCharged=True, sharedCacheOwnershipClaimed=False,
                         RSSObservationScope="controller/native process group and observed descendants; detached simulator services are not included",
                         processSupervision="original Popen argv/limits + original execution.finish_owned",
                         resourceSamples=[], localUtilities=[],
                         identityInventoryQualification=context["identityInventoryQualification"],
                         identityInventoryExecutable=context["identityInventoryExecutable"])
        self.lease_path = context["sessionRoot"] / "local-execution-lease.json"
        self.lease = {"schemaVersion": 1, "kind": "LOCAL_ORIGINAL_GAUGE_CONTROLLER", "status": "STARTING",
                      "ownerConversation": context["ownerConversation"], "sourceSHA": context["sourceSHA"],
                      "workspace": str(self.root), "controllerPID": os.getpid(), "observedAt": native.now(),
                      "reservationReference": context["reservationReference"], "request": context["requestReference"],
                      "macStorageBuildLeaseClaimed": False}
        with self.lease_path.open("x") as stream:
            json.dump(self.lease, stream, indent=2)
        self.save()

    def execution_source_paths(self):
        return SOURCE_FILES + ((gauge_continuation.SELF,) if self.test_only else ())

    def source_snapshot(self):
        if self.test_only and not self.prepared:
            gauge_continuation.adopt_prepared_source(self)
        snapshot = super().source_snapshot()
        if self.test_only:
            gauge_continuation.verify_compiled_snapshot(self, snapshot)
        return snapshot

    def run_ios(self):
        if self.test_only:
            return gauge_continuation.run_test_only(self)
        return super().run_ios()

    def require_phase_admission(self, phase):
        """A fresh, immutable root/A join must arrive before compiler or boot."""
        native.require(self.closed and not self.active_groups, "Phase handoff requires physical process closure")
        path = Path(self.execution_binding["phaseAdmissionReferences"][phase])
        native.require(path.is_relative_to(self.execution_binding["sessionRoot"])
                       and path.resolve() == path, "Phase reference must be in this owned session")
        # Resource coordination can cross several remote calls. Keep that wait
        # finite inside the original execution envelope and cleanup reserve;
        # the admission must still be fresh when the next native phase starts.
        until = time.monotonic() + min(self.limit(600), self.remaining() - 20)
        self.data["status"] = "AWAITING_LOCAL_PHASE_ADMISSION"
        self.data["awaitingPhase"] = phase
        self.save()
        while not path.exists() and time.monotonic() < until:
            budget = self.current_budget
            native.require(self.free() >= budget["peerGrowthBytes"] + budget["osMarginBytes"],
                           "Capacity deteriorated during finite phase handoff")
            time.sleep(min(1, max(0, until - time.monotonic())))
        native.require(path.exists(), "Fresh " + phase + " admission did not arrive within600s")
        native.require(regular(path).stat().st_uid == os.getuid(), "Phase reference has another owner")
        reference = json.loads(path.read_bytes())
        admitted = document(reference)
        identity = {"nodeName": os.uname().nodename, "uid": os.getuid(), "system": os.uname().sysname,
                    "architecture": os.uname().machine}
        request = dict(self.execution_binding)
        request.update(workspace=str(self.root), sessionRoot=str(self.execution_binding["sessionRoot"]))
        # A later phase may have its own actual canonical reservation reference.
        request["reservationReference"] = admitted["reservationReference"]
        validate_request(request, admitted, self.execution_binding["baseline"], identity, os.environ, phase=phase)
        observed, expires = timestamp(admitted["observedAt"]), timestamp(admitted["expiresAt"])
        native.require(0 <= time.time() - observed <= 300 and time.time() < expires,
                       "The local phase resource join is not fresh")
        active_until = min(self.overall_deadline, time.monotonic() + expires - time.time())
        native.require(active_until - time.monotonic() > 360, "Phase admission lacks original cleanup reserve")
        self.active_phase_deadline = active_until
        self.current_budget = admitted["resources"][phase]
        self.phase_admission = phase
        self.data.setdefault("localPhaseAdmissions", {})[phase] = {"reference": reference, "record": admitted}
        self.lease["reservationReference"] = admitted["reservationReference"]
        self.data.update(status="RUNNING", awaitingPhase=None)
        self.save()

    def save(self):
        super().save()
        if hasattr(self, "lease"):
            self.lease.update(stage=self.stage, status=self.data["status"], heartbeatAt=native.now(),
                              ownedGroups=sorted(self.known_groups), allKnownGroupsClosed=self.closed and not self.active_groups,
                              receipt=str(self.receipt))
            native.write_json(self.lease_path, self.lease)

    def remaining(self, *, cleanup=False):
        envelope = min(self.overall_deadline, self.active_phase_deadline)
        deadline = min(self.cleanup_deadline, envelope) if cleanup and self.cleanup_deadline else envelope - 360
        if self.stage == "build" and not cleanup:
            deadline = min(deadline, self.build_deadline - 360)
        return deadline - time.monotonic()

    def finish(self, process, row):
        if "termination" in row:
            native.require(row["termination"].get("owned_process_group_empty") is True, "Earlier owned closure unresolved")
            return
        try:
            row["termination"] = self.execution.finish_owned(process)
            self.active_groups.discard(process.pid)
        except BaseException as error:
            row["termination"] = getattr(error, "termination", {"owned_process_group_empty": False, "error": repr(error)})
            self.closed = False
            raise
        finally:
            row["processExitCode"] = process.poll()
            self.save()

    def utility(self, args, *, cwd=None, seconds=20, cleanup=False):
        native.require(self.closed, "No utility after unresolved owned process group")
        remaining = self.remaining(cleanup=cleanup)
        native.require(remaining > 41, "No utility without actual closure reserve")
        seconds = min(seconds, remaining - 40)
        self.utility_index += 1
        name = "local-utility-" + str(self.utility_index).zfill(5)
        out, err = self.proof / (name + ".stdout"), self.proof / (name + ".stderr")
        row = {"argv": list(map(str, args)), "limitSeconds": seconds, "startedAt": native.now(),
               "stdout": str(out), "stderr": str(err), "timedOut": False}
        self.data["localUtilities"].append(row)
        process = None
        try:
            with out.open("xb") as stdout, err.open("xb") as stderr:
                process = subprocess.Popen(args, cwd=cwd or self.root, env=self.env, stdout=stdout, stderr=stderr,
                                           start_new_session=True)
                self.known_groups.add(process.pid)
                self.active_groups.add(process.pid)
                row.update(pid=process.pid, pgid=os.getpgid(process.pid))
                until = time.monotonic() + seconds
                try:
                    while process.poll() is None:
                        if time.monotonic() >= until:
                            row["timedOut"] = True
                            raise subprocess.TimeoutExpired(args, seconds)
                        if not cleanup:
                            budget = self.current_budget
                            native.require(self.free() >= budget["peerGrowthBytes"] + budget["osMarginBytes"],
                                           "Protected peer/OS floor crossed during local observation")
                        try:
                            process.wait(timeout=min(1, max(0.001, until - time.monotonic())))
                        except subprocess.TimeoutExpired:
                            pass
                    row["exitCode"] = process.returncode
                except BaseException:
                    if self.current_process is not None and not cleanup:
                        row["nativeStopOnObservationFailure"] = self.execution.signal_owned_group(self.current_process, signal.SIGTERM)
                    raise
                finally:
                    self.finish(process, row)
        finally:
            row.update(finishedAt=native.now(), stdoutSHA256=native.sha_file(out) if out.exists() else None,
                       stderrSHA256=native.sha_file(err) if err.exists() else None)
            self.save()
        native.require(row.get("exitCode") == 0 and not row["timedOut"], {"localUtilityFailed": row})
        return out.read_bytes()

    def read(self, args, cwd=None, timeout=20):
        return self.utility(args, cwd=cwd, seconds=self.limit(timeout))

    def roots(self):
        roots = [directory(path) for path in self.execution_binding["allocationRoots"] if path.exists()]
        if self.owner:
            device = Path.home() / "Library/Developer/CoreSimulator/Devices" / self.owner["udid"]
            if device.exists() and device not in roots:
                roots.append(directory(device))
        return roots

    def allocation(self, *, closed=False, deadline=None):
        in_cleanup = self.cleanup_deadline is not None
        seconds = min(20, self.remaining(cleanup=in_cleanup) - 40,
                      deadline - time.monotonic() if deadline else 20)
        native.require(seconds > 0, "No finite allocation observation budget")
        # This exact FD scanner is shared with the already-qualified UIKit route.
        # Enumerated disappearance is allowed only inside this run's temp/proof.
        volatile = [] if closed else [self.temporary_root(), self.proof]
        code = ("import json,runpy,sys;from pathlib import Path;"
                "m=runpy.run_path(sys.argv[1]);"
                "print(json.dumps(m['sample']([Path(x) for x in json.loads(sys.argv[2])],"
                "[Path(x) for x in json.loads(sys.argv[3])],float(sys.argv[4])),sort_keys=True))")
        output = self.utility([self.execution_binding["pythonExecutable"], "-c", code,
                               local_allocated_blocks.__file__, json.dumps(list(map(str, self.roots()))),
                               json.dumps(list(map(str, volatile))), str(seconds)], seconds=seconds, cleanup=in_cleanup)
        value = json.loads(output)
        current = {row["path"]: row["allocatedBytes"] for row in value["roots"]}
        value["chargedNewBytes"] = sum(max(0, size - self.stage_baseline.get(path, 0)) for path, size in current.items())
        value["stage"] = self.stage
        return value

    def observe(self, process=None, *, deadline=None, allocation=False, cleanup=False):
        budget = self.current_budget
        free = self.free()
        floor = budget["peerGrowthBytes"] + budget["osMarginBytes"]
        native.require(free >= floor, "Actual local free space crossed the protected peer/OS floor")
        remaining = min(self.remaining(cleanup=cleanup),
                        deadline - time.monotonic() if deadline else 30)
        native.require(remaining > 25, "Observation would consume native deadline")
        pressure = int(self.utility(["/usr/sbin/sysctl", "-n", "kern.memorystatus_vm_pressure_level"],
            seconds=min(5, remaining - 20), cleanup=cleanup))
        observation_started = time.monotonic()
        observation_until = min(observation_started + 20,
                                observation_started + self.remaining(cleanup=cleanup),
                                deadline if deadline is not None else float("inf"))
        observation_batch = {"at": native.now(), "budgetSeconds": 20,
                             "deadlineMonotonic": observation_until, "status": "RUNNING", "attempts": []}
        self.data.setdefault("ownedRSSObservationAttempts", []).append(observation_batch)
        def capture(argv, seconds):
            raw = self.utility(argv, seconds=seconds, cleanup=cleanup)
            row = self.data["localUtilities"][-1]
            probe = monitor_probe_record(row, argv, os.getpid())
            attempt["completedObservationUtilities"].append(probe)
            native.require(Path(row["stderr"]).stat().st_size == 0, "RSS observation emitted diagnostics")
            output = raw.decode()
            if argv == self.identity_inventory_argv:
                selected = owned_pid_snapshot(output, os.getpid(), os.getpgrp(), probe["pid"],
                    process.pid if process is not None else None,
                    process is not None and process.poll() is None)
                identities = [{"pid": pid, "ppid": pair[0], "pgid": pair[1]}
                              for pid, pair in selected.items()]
                attempt["ownedIdentitySnapshots"].append({"probe": probe, "identities": identities})
                # Retain original closure liability even when this sample's membership changes.
                self.known_groups.update(pair[1] for pid, pair in selected.items()
                                         if pid != os.getpid() and pair[1] != os.getpgrp())
            elif argv[:2] == ["/bin/ps", "-p"]:
                native.require(len(attempt["ownedIdentitySnapshots"]) == 1,
                               "Targeted RSS lacks its one authenticated initial snapshot")
                expected = {row["pid"]: (row["ppid"], row["pgid"])
                            for row in attempt["ownedIdentitySnapshots"][0]["identities"]}
                _, attempt["actualRSSRows"] = parse_owned_rss(output, expected, os.getpid())
            self.save()
            return output, probe
        while True:
            attempt = {"attempt": len(observation_batch["attempts"]) + 1, "startedAt": native.now(),
                       "status": "RUNNING", "ownedIdentitySnapshots": [], "completedObservationUtilities": []}
            observation_batch["attempts"].append(attempt)
            try:
                rss, evidence = owned_rss_observation(capture, os.getpid(), os.getpgrp(), process,
                                                     deadline=observation_until,
                                                     identity_argv=self.identity_inventory_argv)
                native.require(time.monotonic() <= observation_until, "Owned RSS shared observation deadline expired")
            except BaseException as error:
                retry = (type(error) is RuntimeError
                         and str(error) == "Owned descendant membership grew or changed during RSS observation"
                         and observation_until - time.monotonic() > 10)
                if retry:
                    try:
                        native.require(len(attempt["ownedIdentitySnapshots"]) == 2
                                       and "actualRSSRows" in attempt,
                                       "Retry lacks authenticated membership/RSS evidence")
                        before, after = ({row["pid"]: (row["ppid"], row["pgid"])
                                          for row in snapshot["identities"]}
                                         for snapshot in attempt["ownedIdentitySnapshots"])
                        # This subset checks old-PID absence only; it never qualifies the changed sample.
                        unchanged_old_after = {pid: pair for pid, pair in after.items()
                                               if pid in before and pair == before[pid]}
                        attempt["retryConfirmedExitedPIDs"] = confirm_owned_membership(
                            before, unchanged_old_after, attempt["actualRSSRows"], os.getpid())
                        retry = observation_until - time.monotonic() > 10
                    except BaseException as refusal:
                        attempt.update(status="REJECTED", finishedAt=native.now(), error=repr(error),
                                       retryWithinSameDeadline=False, retryRefusal=repr(refusal))
                        observation_batch["status"] = "FAILED"
                        self.save()
                        raise
                attempt.update(status="REJECTED", finishedAt=native.now(), error=repr(error),
                               retryWithinSameDeadline=retry)
                if not retry:
                    observation_batch["status"] = "FAILED"
                self.save()
                if retry:
                    continue
                raise
            attempt.update(status="STABLE", finishedAt=native.now())
            observation_batch.update(status="STABLE", elapsedSeconds=time.monotonic() - observation_started)
            evidence["attemptCount"] = len(observation_batch["attempts"])
            evidence["sharedDeadlineMonotonic"] = observation_until
            self.save()
            break
        cap = budget["maxRSSBytes"]
        row = {"at": native.now(), "stage": self.stage, "freeBytes": free,
               "protectedFloorBytes": floor, "pressure": pressure,
               "aggregateRSSBytes": rss, "maxRSSBytes": cap,
               "observedOwnedPIDs": [value["pid"] for value in evidence["selectedIdentities"]],
               "ownedRSSObservation": evidence}
        self.data["resourceSamples"].append(row)
        self.save()
        native.require(pressure < 4 and rss <= cap, "Actual aggregate RSS/pressure exceeds local admission")
        if allocation:
            row["allocation"] = self.allocation(deadline=deadline)
            self.save()
            native.require(row["allocation"]["chargedNewBytes"] <= budget["ownNewBytes"],
                    "Local incremental allocation exceeded")
        return row

    def disk_admission(self, stage, label):
        native.require(stage == self.stage, "Local phase budget transition was not established")
        observed = self.allocation()
        row = self.current_budget
        remaining = max(0, row["ownNewBytes"] - observed["chargedNewBytes"])
        required = remaining + row["peerGrowthBytes"] + row["osMarginBytes"]
        free = self.free()
        self.data.setdefault("localDiskAdmissions", []).append({"at": native.now(), "stage": stage, "label": label,
            "allocation": observed, "remainingOwnBytes": remaining, "peerGrowthBytes": row["peerGrowthBytes"],
            "sharedOSMarginBytes": row["osMarginBytes"], "requiredBytes": required, "freeBytes": free})
        self.save()
        native.require(observed["chargedNewBytes"] <= row["ownNewBytes"] and free >= required,
                       "Fresh local combined phase allowance unavailable")

    def original_phase(self, spec, *, interval, allow_failure=False):
        if spec["name"] == "original-package-scheme-discovery":
            self.require_phase_admission("build")
        if spec["name"] == "owned-device-readback" and self.stage == "build":
            completed = self.allocation(closed=True)
            native.require(completed["chargedNewBytes"] <= OWN_BYTES["build"], "Final build/preparation allocation exceeded")
            self.data["completedBuildAllocation"] = completed
            self.require_phase_admission("test")
            self.stage_baseline = {row["path"]: row["allocatedBytes"] for row in completed["roots"]}
            self.stage = "test"
            self.disk_admission("test", "before-owned-boot")
        return super().original_phase(spec, interval=interval, allow_failure=allow_failure)

    def phase(self, name, args, seconds=None, *, cwd=None, interval=10, allow_failure=False,
              separate=False, preparation=False, cleanup=False):
        native.require(self.closed, "No later phase after unproved owned-group closure")
        if preparation:
            seconds = self.limit(seconds)
        native.require(seconds is not None and math.isfinite(seconds) and seconds > 0, "A finite original phase is required")
        remaining = self.remaining(cleanup=cleanup)
        native.require(remaining > 40, "No phase without native and observer cleanup reserve")
        limit = min(seconds, remaining - 40)
        log, error_log = self.proof / (name + ".log"), self.proof / (name + ".stderr.log")
        row = {"name": name, "command": args, "cwd": str(cwd or self.package), "limitSeconds": limit,
               "originalLimitSeconds": seconds, "startedAt": native.now(), "log": str(log), "freeBefore": self.free()}
        self.data["phases"].append(row)
        self.data["activePhase"] = name
        self.save()
        process, start = None, time.monotonic()
        deadline = start + limit
        native.require(signal.getitimer(signal.ITIMER_REAL)[0] == 0, "Unexpected outer process alarm")
        def expired(signum, frame):
            row["originalDeadlineExpired"] = True
            if self.current_process is not None:
                row["signalAtDeadline"] = self.execution.signal_owned_group(self.current_process, signal.SIGTERM)
            raise TimeoutError("Original phase deadline reached")
        previous_alarm = signal.signal(signal.SIGALRM, expired)
        signal.setitimer(signal.ITIMER_REAL, limit)
        try:
            if not cleanup and name in ("gauge-original-upstream-resolution", "original-package-scheme-discovery",
                                        "original-package-build-for-testing", "owned-simulator-boot",
                                        "original-native-test-without-building"):
                self.observe(allocation=True)
            with log.open("xb") as stdout, (error_log.open("xb") if separate else open(os.devnull, "wb")) as stderr:
                native.require(time.monotonic() < deadline, "Original phase deadline expired before dispatch")
                process = subprocess.Popen(args, cwd=cwd or self.package, env=self.env, stdout=stdout,
                                           stderr=stderr if separate else subprocess.STDOUT, start_new_session=True)
                self.current_process = process
                self.known_groups.add(process.pid)
                self.active_groups.add(process.pid)
                row.update(pid=process.pid, pgid=os.getpgid(process.pid), status="RUNNING")
                if not cleanup:
                    self.data["status"] = "RUNNING"
                self.data["commandsStarted"] += 1
                self.data["buildCommandsStarted"] += int(name == "original-package-build-for-testing")
                self.data["testCommandsStarted"] += int(name == "original-native-test-without-building")
                self.save()
                next_observation = time.monotonic() + min(interval, 15)
                next_allocation = time.monotonic() + 30
                while process.poll() is None:
                    native.require(time.monotonic() < deadline, "BOUNDED_CONTROLLER_TIMEOUT")
                    budget = self.current_budget
                    native.require(cleanup or self.free() >= budget["peerGrowthBytes"] + budget["osMarginBytes"],
                                   "ACTUAL_LOCAL_PEER_OS_FLOOR")
                    try:
                        process.wait(timeout=min(1, max(0.001, deadline - time.monotonic())))
                    except subprocess.TimeoutExpired:
                        pass
                    if process.poll() is None and not cleanup and time.monotonic() >= next_observation:
                        self.observe(process, deadline=deadline, allocation=time.monotonic() >= next_allocation)
                        if time.monotonic() >= next_allocation:
                            next_allocation = time.monotonic() + 30
                        next_observation = time.monotonic() + min(interval, 15)
                row["exitCode"] = process.returncode
        except BaseException as error:
            row.update(status="FAILED", stopReason=repr(error), exitCode=process.poll() if process else None)
            raise
        finally:
            signal.setitimer(signal.ITIMER_REAL, 0)
            signal.signal(signal.SIGALRM, previous_alarm)
            try:
                if process is not None:
                    self.finish(process, row)
            finally:
                self.current_process = None
                row.update(finishedAt=native.now(), elapsedSeconds=time.monotonic() - start,
                           logSHA256=native.sha_file(log) if log.exists() else None, freeAfter=self.free())
                if separate and error_log.exists():
                    row.update(stderrLog=str(error_log), stderrSHA256=native.sha_file(error_log))
                if cleanup:
                    self.cleanup_seconds += time.monotonic() - start
                row["status"] = "PASSED" if (row.get("exitCode") == 0 and not row.get("stopReason")
                    and not row.get("termination", {}).get("forced_kill") and self.closed) else "FAILED"
                self.save()
        native.require(allow_failure or row["status"] == "PASSED", {"phase": name, "exit": row.get("exitCode"), "stopReason": row.get("stopReason")})
        return row

    def cleanup_device(self):
        if not self.closed:
            self.data.update(status="FAILED", ownedCleanup={"status": "BLOCKED_UNPROVED_PROCESS_CLOSURE"})
            self.save()
            return
        self.cleanup_deadline = min(time.monotonic() + 360, self.overall_deadline)
        super().cleanup_device()
        if self.owner and self.data.get("ownedCleanup", {}).get("status") == "PASSED":
            try:
                observed = self.device_json("cleanup-owned-delete-readback", cleanup=True)
                native.require(not any(item.get("udid", "").upper() == self.owner["udid"]
                                       for devices in observed["devices"].values() for item in devices),
                               "Owned device still present after original deletion")
                self.data["ownedCleanup"]["absentAfterDelete"] = True
            except BaseException as error:
                self.data.update(status="FAILED")
                self.data["ownedCleanup"].update(status="FAILED", error=repr(error))
            self.save()

    def run(self):
        lock_root = directory(Path.home() / ".local/state/mac-storage/locks")
        key = hashlib.sha256(str(self.root).encode()).hexdigest()[:24] + ".workspace.lock"
        path = lock_root / key
        native.require(not path.is_symlink(), "Canonical workspace lock is an alias")
        lock = path.open("a+")
        try:
            fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
            self.data["canonicalWorkspaceLock"] = str(path)
            self.disk_admission(self.stage, "before-original-continuation" if self.test_only else "before-original-preparation")
            self.observe(allocation=True)
            self.lease["status"] = "RUNNING"
            self.save()
            code = super().run()
            if self.closed:
                final = self.allocation(closed=True)
                self.data["finalLocalAllocation"] = final
                native.require(final["chargedNewBytes"] <= OWN_BYTES[self.stage], "Final actual incremental allocation exceeded")
                groups = []
                for group in sorted(self.known_groups):
                    native.require(self.remaining(cleanup=True) > 0, "Final closure exceeded original cleanup envelope")
                    groups.append(self.execution.observe_owned_group(group, fallback_timeout=min(2, self.remaining(cleanup=True))))
                self.data["finalOwnedGroups"] = groups
                self.closed = all(row["state"] == "EMPTY" for row in groups) and not self.active_groups
                native.require(self.closed, "Final owned-group closure unresolved")
                native.require(native.sha_file(self.execution_binding["nodeExecutable"]) == self.execution_binding["nodeSHA256"],
                               "Admitted Node bytes changed during execution")
            else:
                code = 1
            return code
        except BaseException as error:
            self.data.update(status="FAILED", localError=repr(error))
            return 1
        finally:
            lock.close()
            self.data.update(canonicalWorkspaceLockReleased=True, allKnownOwnedGroupsClosed=self.closed and not self.active_groups,
                             localFinishedAt=native.now())
            self.lease.update(finishedAt=native.now(), canonicalWorkspaceLockReleased=True)
            self.save()
            print(json.dumps({"executionKind": "local", "status": self.data["status"],
                              "receipt": str(self.receipt), "allKnownOwnedGroupsClosed": self.closed and not self.active_groups,
                              "controllerPhysicalExitRequiresExternalObservation": True}), flush=True)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--request", required=True)
    parser.add_argument("--request-sha256", required=True)
    args = parser.parse_args()
    reference = {"path": str(Path(args.request)), "sha256": args.request_sha256}
    request = document(reference)
    admission, baseline = document(request["admission"]), document(request["stagingBaseline"])
    identity = {"nodeName": os.uname().nodename, "uid": os.getuid(), "system": os.uname().sysname,
                "architecture": os.uname().machine}
    validate_request(request, admission, baseline, identity, os.environ,
                     phase="test" if "testOnlyContinuation" in request else "preparation")
    native.require(0 <= time.time() - timestamp(admission["observedAt"]) <= 300
                   and time.time() < timestamp(admission["expiresAt"]),
                   "Actual local reservation is not current")
    root = directory(request["workspace"])
    execution_path = regular(root / SOURCE_FILES[2])
    native.require(native.sha_file(execution_path) == EXECUTION_SHA256
                   and native.sha_file(Path(local_allocated_blocks.__file__)) == SAMPLER_SHA256,
                   "Original process or qualified allocation helper changed")
    spec = importlib.util.spec_from_file_location("local_original_execution", execution_path)
    execution = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(execution)
    context = build_context(request, admission, baseline, reference)
    def interrupted(signum, frame):
        raise InterruptedError("Local controller received signal " + str(signum))
    signal.signal(signal.SIGTERM, interrupted)
    signal.signal(signal.SIGINT, interrupted)
    return LocalGaugeRunner(context, gauge.load_contract(), execution).run()


if __name__ == "__main__":
    raise SystemExit(main())
