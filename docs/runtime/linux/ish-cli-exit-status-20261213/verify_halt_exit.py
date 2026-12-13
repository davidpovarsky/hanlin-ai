#!/usr/bin/env python3
"""Bounded regression of pinned iSH halt_system, not an iSH/native CLI build.

The shutdown body and weak/strong status functions are extracted verbatim from
verified source. Controlled cleanup dependencies replace tasks, mounts, signals,
sleep and profiler I/O. The final _exit is real; the parent observes its status.
No guest, emulator, network operation or shared host is started.
"""
import argparse
import datetime
import hashlib
import json
import os
from pathlib import Path
import resource
import shutil
import signal
import subprocess
import time

UPSTREAM = "0fd17a135e78b7a0cf08a4f5831217bbb76ed22f"
PINNED = {
    "kernel/exit.c": "fa51fc2f4c7d610fc7671cd0401bf2aa2f4167da",
    "main.c": "9ae29064744ac9d5e47ce874560239501bbbf9ec",
    "xX_main_Xx.h": "22f14352bc99f83deb98152b347c849a7e46b28f",
}
CANDIDATE = {
    "kernel/exit.c": "9d612b1984c24df0e997b996a6b00a167858dd0ad067a305cc21b62676702f86",
    "main.c": "e146df32b53208a2fd8ce6fc311de1e09ba8ea9d9bf2d13bde7cca47a58f72d9",
}

STUBS = r'''#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

#define MAX_PID 3
#define SIGTERM_ 15
#define SIGKILL_ 9
#define SIGTERM 15
#define SIGINFO_NIL NULL
#define sleep fixture_sleep
#define pthread_kill fixture_pthread_kill

struct task { long thread; };
struct mount { int id; struct mount *next; };
static struct task fixture_task = { 23 };
static struct mount second_mount = { 2, NULL };
static struct mount first_mount = { 1, &second_mount };
static struct mount *mounts = &first_mount;
static int mounts_lock;
static int tasks_present;
static void event(const char *text) {
    size_t len = strlen(text);
    if (write(STDOUT_FILENO, text, len) != (ssize_t) len)
        _exit(250);
}
static void fixture_exit_hook(struct task *task, int status) {
    (void) task;
    (void) status;
    event("UNEXPECTED_EXIT_HOOK\n");
}
void (*exit_hook)(struct task *, int) = fixture_exit_hook;
static void fixture_atexit(void) { event("UNEXPECTED_ATEXIT\n"); }
static struct task *pid_get_task(int pid) {
    if (pid != 2) _exit(250);
    return tasks_present ? &fixture_task : NULL;
}
static void deliver_signal(struct task *task, int sig, void *info) {
    if (task != &fixture_task || info != NULL) _exit(250);
    if (sig == SIGTERM_) event("guest_term\n");
    else if (sig == SIGKILL_) event("guest_kill\n");
    else _exit(250);
}
static unsigned fixture_sleep(unsigned seconds) {
    if (seconds != 1) _exit(250);
    event("sleep_1\n");
    return 0;
}
static int fixture_pthread_kill(long thread, int sig) {
    if (thread != fixture_task.thread || sig != SIGTERM) _exit(250);
    event("host_thread_term\n");
    return 0;
}
static void printk(const char *format, ...) {
    (void) format;
    event("UNEXPECTED_TIMEOUT\n");
}
static void lock(int *value) {
    if (value != &mounts_lock) _exit(250);
    event("mount_lock\n");
}
static void unlock(int *value) {
    if (value != &mounts_lock) _exit(250);
    event("mount_unlock\n");
}
#define list_for_each_entry_safe(head, current, tmp, member) \
    for ((current) = *(head); \
         (current) != NULL && (((tmp) = (current)->next), 1); \
         (current) = (tmp))
static void mount_remove(struct mount *mount) {
    if (mount->id == 1) event("unmount_1\n");
    else if (mount->id == 2) event("unmount_2\n");
    else _exit(250);
    mounts = mount->next;
}
void restore_termios(void) { event("restore_termios\n"); }
void dump_pc_hist(void) { event("dump_pc_hist\n"); }
void dump_wx_stats(void) { event("dump_wx_stats\n"); }
'''


def digest(data):
    return hashlib.sha256(data).hexdigest()


def git_blob(data):
    return hashlib.sha1(b"blob " + str(len(data)).encode() + b"\0" + data).hexdigest()


def function(source, signature):
    start = signature + " {\n"
    assert source.count(start) == 1, signature
    begin = source.index(start)
    end = source.index("\n}\n", begin) + 3
    return source[begin:end]


def child_limits():
    resource.setrlimit(resource.RLIMIT_CORE, (0, 0))
    resource.setrlimit(resource.RLIMIT_AS, (128 * 1024**2, 128 * 1024**2))
    resource.setrlimit(resource.RLIMIT_FSIZE, (4 * 1024**2, 4 * 1024**2))
    resource.setrlimit(resource.RLIMIT_CPU, (5, 5))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--original", type=Path, required=True)
    parser.add_argument("--candidate", type=Path, required=True)
    parser.add_argument("--output", type=Path, required=True)
    args = parser.parse_args()
    original = args.original.resolve()
    candidate = args.candidate.resolve()
    output = args.output.resolve()
    assert not output.exists(), "Result root must be new; do not overwrite evidence."
    assert original != candidate and output not in (original, candidate)
    free = shutil.disk_usage(output.parent).free
    memory = dict(line.split(":", 1) for line in Path("/proc/meminfo").read_text().splitlines())
    available = int(memory["MemAvailable"].split()[0]) * 1024
    assert free >= 32 * 1024**2 and available >= 128 * 1024**2
    compiler = shutil.which("cc")
    assert compiler, "A local C compiler is required; installation is not permitted."
    sources = {}
    hashes = []
    for scope, base, pins in (("original", original, PINNED), ("candidate", candidate, CANDIDATE)):
        for name, expected in pins.items():
            data = (base / name).read_bytes()
            actual = git_blob(data) if scope == "original" else digest(data)
            assert actual == expected, (scope, name, actual, expected)
            sources[scope, name] = data.decode("utf-8")
            hashes.append({"scope": scope, "path": name, "bytes": len(data),
                           "sha256": digest(data), "gitBlob": git_blob(data)})
    old = sources["original", "kernel/exit.c"]
    new = sources["candidate", "kernel/exit.c"]
    before = function(old, "static void halt_system(void)")
    after = function(new, "static void halt_system(int status)")
    inverse = after.replace("halt_system(int status)", "halt_system(void)", 1).replace(
        "_exit(halt_system_exit_status(status));", "_exit(0);", 1)
    assert inverse == before, "Shutdown cleanup changed."
    old_do_exit = function(old, "noreturn void do_exit(int status)")
    new_do_exit = function(new, "noreturn void do_exit(int status)")
    assert new_do_exit.replace("halt_system(status);", "halt_system();", 1) == old_do_exit
    assert new.count("halt_system(status);") == 1
    weak = function(new, "__attribute__((weak)) int halt_system_exit_status(int status)")
    strong = function(sources["candidate", "main.c"], "int halt_system_exit_status(int status)")
    original_handler = function(sources["original", "xX_main_Xx.h"],
                                "static void exit_handler(struct task *task, int code)")
    assert "_exit(128 + (code & 0xff));" in original_handler and "exit(code >> 8);" in original_handler
    assert "return 128 + (status & 0xff);" in strong and "return status >> 8;" in strong
    output.mkdir(mode=0o700)
    start = time.monotonic()
    deadline = start + 40
    result = {
        "schema": "hanlin.ish-halt-function-regression.v1",
        "startedUTC": datetime.datetime.now(datetime.timezone.utc).isoformat(),
        "upstreamCommit": UPSTREAM,
        "scope": "Exact shutdown function with controlled dependencies and real _exit; no guest or iSH binary.",
        "limits": {"overallSeconds": 40, "compilerSeconds": 10, "caseSeconds": 2,
                   "childAddressSpaceBytes": 128 * 1024**2, "childCpuSeconds": 5,
                   "childFileBytes": 4 * 1024**2, "outputBudgetBytes": 32 * 1024**2},
        "admission": {"freeDiskBytes": free, "availableMemoryBytes": available},
        "sourceHashes": hashes,
        "preservation": {"shutdownBodyInverseByteExact": True,
                         "doExitInverseByteExact": True,
                         "singleHaltCallerReceivesRawStatus": True,
                         "existingCliMappingExpressionsPreserved": True},
        "commands": [], "cases": [], "status": "RUNNING",
        "nativeBuild": "NOT_RUN", "nativeCliAcceptance": "NOT_RUN",
        "iOSBuildAndRuntime": "NOT_RUN", "physical": "NOT_RUN", "TestFlight": "NOT_RUN",
    }

    def run(argv, timeout):
        remaining = deadline - time.monotonic()
        assert remaining > 0, "Overall deadline exhausted."
        began = time.monotonic()
        proc = subprocess.Popen(argv, cwd=output, env={"PATH": "/usr/bin:/bin", "LANG": "C"},
                                stdout=subprocess.PIPE, stderr=subprocess.PIPE,
                                start_new_session=True, preexec_fn=child_limits)
        timed_out = False
        try:
            stdout, stderr = proc.communicate(timeout=min(timeout, remaining))
        except subprocess.TimeoutExpired:
            timed_out = True
            os.killpg(proc.pid, signal.SIGTERM)
            try:
                stdout, stderr = proc.communicate(timeout=1)
            except subprocess.TimeoutExpired:
                os.killpg(proc.pid, signal.SIGKILL)
                stdout, stderr = proc.communicate(timeout=1)
        row = {"argv": [str(item) for item in argv], "pid": proc.pid,
               "returncode": proc.returncode, "timedOut": timed_out,
               "durationSeconds": round(time.monotonic() - began, 6),
               "stdout": stdout.decode("utf-8", errors="replace"),
               "stderr": stderr.decode("utf-8", errors="replace")}
        result["commands"].append(row)
        assert len(stdout) + len(stderr) <= 65536, "Unexpected output volume."
        assert not timed_out, "Bounded command timed out; no retry."
        return row

    try:
        compiler_version = run([compiler, "--version"], 2)
        assert compiler_version["returncode"] == 0
        extracted = {"original_halt.c": before, "candidate_halt.c": after,
                     "candidate_weak_status.c": weak, "candidate_cli_status.c": strong}
        for filename, content in extracted.items():
            (output / filename).write_text(content)
        result["extractedFunctions"] = [
            {"path": filename, "bytes": len(content.encode()), "sha256": digest(content.encode())}
            for filename, content in extracted.items()]
        for mode, body, helper, call in (
                ("original", before, "", "(void) raw; halt_system();"),
                ("candidate-default", after, weak, "halt_system(raw);"),
                ("candidate-cli", after, weak, "halt_system(raw);")):
            harness = STUBS + "\n" + helper + "\n" + body + r'''
int main(int argc, char **argv) {
    if (argc != 3) return 250;
    int raw = atoi(argv[1]);
    tasks_present = atoi(argv[2]);
    if (atexit(fixture_atexit) != 0) return 250;
    ''' + call + r'''
    return 250;
}
'''
            source = output / (mode + ".c")
            source.write_text(harness)
            argv = [compiler, "-std=gnu11", "-O2", "-Wall", "-Wextra", "-Werror", str(source)]
            if mode == "candidate-cli":
                argv.append(str(output / "candidate_cli_status.c"))
            argv += ["-o", str(output / mode)]
            build = run(argv, 10)
            assert build["returncode"] == 0 and build["stderr"] == "", mode

        cleanup = "mount_lock\nunmount_1\nunmount_2\nmount_unlock\nrestore_termios\ndump_pc_hist\ndump_wx_stats\n"
        signals = "guest_term\nsleep_1\nguest_kill\nsleep_1\nhost_thread_term\n"
        specifications = [
            ("original", "normal-zero", 0, 0, False),
            ("original", "normal-seven-defect", 7 << 8, 0, True),
            *[("candidate-cli", "normal-" + str(code), code << 8, code, False)
              for code in (0, 1, 7, 42, 255)],
            ("candidate-cli", "signal-nine", 9, 137, False),
            ("candidate-cli", "signal-fifteen", 15, 143, False),
            ("candidate-default", "normal-zero", 0, 0, False),
            ("candidate-default", "normal-seven", 7 << 8, 0, False),
            ("candidate-default", "signal-fifteen", 15, 0, False),
        ]
        for mode, label, raw, expected, defect in specifications:
            for tasks in (0, 1):
                row = run([str(output / mode), str(raw), str(tasks)], 2)
                wanted_trace = (signals if tasks else "") + cleanup
                checks = {"hostStatus": row["returncode"] == expected,
                          "cleanupOrder": row["stdout"] == wanted_trace,
                          "stderrEmpty": row["stderr"] == "",
                          "noAtexitOrGenericHook": "UNEXPECTED" not in row["stdout"]}
                result["cases"].append({"mode": mode, "case": label, "rawWaitStatus": raw,
                                        "persistentTaskFixture": bool(tasks), "expectedHostStatus": expected,
                                        "observedHostStatus": row["returncode"],
                                        "historicalDefectControl": defect,
                                        "requiredGuestStatus": 7 if defect else None,
                                        "checks": checks, "commandIndex": len(result["commands"]) - 1})
                assert all(checks.values()), (mode, label, tasks, checks)
        nm = shutil.which("nm")
        assert nm, "Local nm is required; installation is not permitted."
        result["linkSymbols"] = {}
        for mode, expected_kind in (("candidate-default", "W"), ("candidate-cli", "T")):
            row = run([nm, "-g", str(output / mode)], 2)
            assert row["returncode"] == 0 and row["stderr"] == ""
            match = [line.split() for line in row["stdout"].splitlines()
                     if line.endswith(" halt_system_exit_status")]
            assert len(match) == 1 and match[0][-2] == expected_kind
            result["linkSymbols"][mode] = " ".join(match[0])
        result["status"] = "PASS"
        result["baselineDefectReproduced"] = True
        result["candidateCliCasesPassed"] = 14
        result["candidateDefaultCasesPassed"] = 6
        result["baselineControlsPassed"] = 4
    except BaseException as error:
        result["status"] = "FAIL"
        result["error"] = repr(error)
        raise
    finally:
        result["finishedUTC"] = datetime.datetime.now(datetime.timezone.utc).isoformat()
        result["elapsedSeconds"] = round(time.monotonic() - start, 6)
        result["outputBytesBeforeReceipt"] = sum(p.stat().st_size for p in output.rglob("*") if p.is_file())
        if result["outputBytesBeforeReceipt"] > 32 * 1024**2:
            result["status"] = "FAIL"
            result["error"] = "Output budget exceeded."
        (output / "result.json").write_text(json.dumps(result, indent=2, ensure_ascii=False) + "\n")
        print(json.dumps({"status": result["status"], "cases": len(result["cases"]),
                          "elapsedSeconds": result["elapsedSeconds"], "receipt": str(output / "result.json"),
                          "nativeCliAcceptance": "NOT_RUN"}))
    return 0 if result["status"] == "PASS" else 1


if __name__ == "__main__":
    raise SystemExit(main())
