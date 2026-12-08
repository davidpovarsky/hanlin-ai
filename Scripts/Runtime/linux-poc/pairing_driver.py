"""Owned loopback fixtures for the existing original-source native POC.

No engine implementation, external networking, downloads or original-library build.
The shared reviewed POC watchdog is imported only when execution is requested.
"""
from contextlib import contextmanager
import hashlib
import json
import math
import os
from pathlib import Path, PurePosixPath
import platform
import re
import shutil
import signal
import socket
import stat
import subprocess
import threading
import time
import zipfile

import run_poc as poc

PURPOSE = "internal-original0804-pairing-network"
SOURCE_REVISION = "3e36254af48c34214e739f5b5a0c09ae220a49ca"
SOURCE_RECEIPT_SHA = "630e275875626bf2ed1e96b0e260419ee98acc29e1ed9b232746f3c40fbcdb09"
SOURCE_PACKAGE_SHA = "9214cf93b5e9bde0f5892f4b31dee52020ce89af06db87846a824b35751cfcbc"
CONSUMER_PACKAGE_SHA = "2a4943aadd98a088826430b4e26876e573ef6626a154900c0c9add91dc7ff9f6"
BASE = Path("/Users/m1/builds/hanlin-linux-native-0804-ff770f81")
ARCHIVES = {
    "LibSwipterm": (24432993, "9d53363bfda7854f364ee03a6d8666e3bd60ab841321a84d64ea6a01331c8757"),
    "LibSwiptermKernel": (30842556, "dca7b3abf07bc22df218976b7f4623b1af37b6cd521e7b89c0af0639dbe4369b"),
}
KINDS = ("low-forward", "high-forward", "high-reverse", "high-normal")
FORWARD = b"RPPairing"
XML = b'<?xml version="1.0" encoding="UTF-8"?>\n<!DOCTYPE plist'
SAFE_ID = re.compile(r"[a-z0-9_-]{8,80}\Z")
MAX_CAPTURE = 4096
# Only stricter overrides of the reviewed shared POC watchdog's limits.
PAIRING_CAPS = {"maximum_owned_group_rss_bytes": 2 * 1024**3,
                "maximum_owned_allocated_bytes": 1024**3,
                "minimum_host_free_disk_bytes": 6 * 1024**3}


def require(condition, message):
    if not condition:
        raise RuntimeError("Pairing fixture gate: " + message)


def sha(data):
    return hashlib.sha256(data).hexdigest()


def save(path, value):
    path.parent.mkdir(parents=True, exist_ok=True)
    with path.open("x") as output:
        output.write(json.dumps(value, indent=2, sort_keys=True) + "\n")


@contextmanager
def owned_interrupts():
    """Unwind the shared owned-child watchdog and socket context on SIGTERM."""
    previous = signal.getsignal(signal.SIGTERM)

    def interrupted(number, frame):
        raise KeyboardInterrupt("owned pairing operation terminated")

    signal.signal(signal.SIGTERM, interrupted)
    try:
        yield
    finally:
        signal.signal(signal.SIGTERM, previous)


def read_spec(path, source):
    info = path.lstat()
    require(stat.S_ISREG(info.st_mode) and 0 < info.st_size <= 65536,
            "specification must be a bounded regular file")
    spec = json.loads(path.read_text())
    require(spec.get("schema") == 1 and spec.get("purpose") == PURPOSE,
            "explicit fixture specification required")
    require(spec.get("source_revision") == SOURCE_REVISION and
            spec.get("source_receipt_sha256") == SOURCE_RECEIPT_SHA,
            "only the authenticated original local0804 profile is allowed")
    require(SAFE_ID.fullmatch(spec.get("run_id", "")) is not None, "invalid run ID")
    sequence = spec.get("option_sequence")
    require(sequence == [False, True] and all(type(value) is bool for value in sequence),
            "exactly two boolean option processes required")
    require(spec.get("fixture_bind_address") == "127.0.0.1" and
            spec.get("guest_destination") == "100.115.92.1" and
            spec.get("ports") == [49151, 49152], "owned loopback boundary only")
    require(spec.get("watchdog_limits") == PAIRING_CAPS, "resource bounds changed")
    expected_files = {"pairing_driver.py", "run_poc.py", "vmm_driver.py",
                      "candidate_identity.py", "rehearsal_driver.py",
                      "Sources/HanlinLinuxUpstreamPOC/main.swift"}
    hashes = spec.get("source_files_sha256", {})
    require(set(hashes) == expected_files, "all source/controller files must be frozen")
    for name, digest in hashes.items():
        require(re.fullmatch(r"[0-9a-f]{64}", digest) is not None and
                poc.digest(source / name) == digest, "controller source changed: " + name)
    return spec


def make_cases(run_id, blocked):
    require(SAFE_ID.fullmatch(run_id) is not None and type(blocked) is bool,
            "invalid case identity")
    result = []
    label = "true" if blocked else "false"
    for index, kind in enumerate(KINDS):
        case_id = f"{run_id}-{label}-{index}"
        marker = ("HANLIN_COMPLETE_" + case_id + "\n").encode()
        if kind.endswith("forward"):
            request = FORWARD + marker
            greeting = ("HELLO_" + case_id + "\n").encode()
            reply = greeting + marker
            response_head = b""
        elif kind == "high-reverse":
            request = ("REQUEST_" + case_id + "\n").encode()
            body = XML + marker
            response_head = len(body).to_bytes(4, "big") + XML
            reply = len(body).to_bytes(4, "big") + body
            greeting = b""
        else:
            request = ("UNRELATED_" + case_id + "\n").encode()
            reply = b"NORMAL_" + marker
            greeting = b""
            response_head = b""
        result.append({"case_id": case_id, "run_id": run_id, "kind": kind,
                       "port": 49151 if kind == "low-forward" else 49152,
                       "blocks_device_pairing": blocked,
                       "request_hex": request.hex(), "reply_hex": reply.hex(),
                       "greeting_hex": greeting.hex(), "marker_hex": marker.hex(),
                       "response_head_hex": response_head.hex()})
    return result


def verify_original_inputs():
    """Authenticate the actual package/source and archive-backed consumed tree."""
    receipt_path = BASE / "evidence/native-r2/receipt.json"
    require(poc.digest(receipt_path) == SOURCE_RECEIPT_SHA, "local producer receipt changed")
    receipt = json.loads(receipt_path.read_text())
    require(receipt["sourceRevision"] == SOURCE_REVISION and
            receipt["sourceProfile"]["name"] == "original-0804" and
            receipt["execution"]["kind"] == "local-native-continuation" and
            receipt["execution"]["localRunID"] == "hanlin-local-0804-ff770f81-20261208-02",
            "local producer receipt identity mismatch")
    upstream = BASE / "upstream-source"
    def git(*args):
        return subprocess.check_output(["git", *args], cwd=upstream, timeout=15)
    require(git("rev-parse", "HEAD").decode().strip() == SOURCE_REVISION, "producer checkout changed")
    require(poc.digest(upstream / "Package.swift") == SOURCE_PACKAGE_SHA,
            "original local framework manifest changed")
    require(poc.digest(BASE / "functional/Package.swift") == CONSUMER_PACKAGE_SHA,
            "closed local consumer manifest changed")
    require(not git("status", "--porcelain", "--untracked-files=all", "--",
                    "Package.swift", "Sources", "VMM/include/CSwiptermKit").strip(),
            "compiled original source contains modified or untracked inputs")
    source_files = {}
    entries = git("ls-tree", "-rz", "HEAD", "Sources", "VMM/include/CSwiptermKit").split(b"\0")
    for entry in entries:
        if not entry:
            continue
        metadata, name = entry.split(b"\t", 1)
        mode, kind, blob = metadata.split()
        require(kind == b"blob" and mode in (b"100644", b"100755"), "unexpected original source entry")
        relative = name.decode()
        path = upstream / relative
        require(path.is_file() and not path.is_symlink(), "original source is not a regular file")
        data = path.read_bytes()
        require(hashlib.sha1(b"blob " + str(len(data)).encode() + b"\0" + data).hexdigest() == blob.decode(),
                "original compiled source differs from pinned git blob")
        source_files[relative] = {"bytes": len(data), "sha256": sha(data)}
    require(0 < len(source_files) <= 256, "original source inventory outside bounds")
    actual_sources = set()
    for prefix in ("Sources", "VMM/include/CSwiptermKit"):
        for parent, directories, files in os.walk(upstream / prefix, followlinks=False):
            require(not any((Path(parent) / d).is_symlink() for d in directories),
                    "untracked source directory symlink")
            actual_sources.update((Path(parent) / filename).relative_to(upstream).as_posix()
                                  for filename in files)
    require(actual_sources == set(source_files), "unexpected compiled original source, including ignored files")
    artifacts = {}
    for name, (size, checksum) in ARCHIVES.items():
        archive = BASE / "evidence/native-r2/payload/build" / (name + ".xcframework.zip")
        require(archive.stat().st_size == size and poc.digest(archive) == checksum,
                "closed local framework archive changed")
        tree = upstream / "Frameworks" / (name + ".xcframework")
        members = {}
        with zipfile.ZipFile(archive) as z:
            require(len(z.infolist()) <= 128, "framework member count outside bound")
            for item in z.infolist():
                path = PurePosixPath(item.filename)
                require(not path.is_absolute() and ".." not in path.parts and
                        path.parts[0] == tree.name, "unsafe framework archive member")
                if item.is_dir():
                    continue
                relative = Path(*path.parts[1:])
                require(relative.as_posix() not in members and item.file_size <= 128 * 1024**2,
                        "duplicate or oversized framework entry")
                actual = tree / relative
                require(actual.resolve().is_relative_to(tree.resolve()), "framework symlink escapes its tree")
                mode = item.external_attr >> 16
                if stat.S_ISLNK(mode):
                    require(actual.is_symlink(), "framework symlink changed type")
                    consumed = os.readlink(actual).encode()
                else:
                    require(actual.is_file() and not actual.is_symlink(), "framework file changed type")
                    consumed = actual.read_bytes()
                archived = z.read(item)
                require(consumed == archived, "consumed framework differs from authenticated local archive")
                members[relative.as_posix()] = {"bytes": len(consumed), "sha256": sha(consumed)}
        observed = set()
        for parent, directories, files in os.walk(tree, followlinks=False):
            for filename in files + [d for d in directories if (Path(parent) / d).is_symlink()]:
                observed.add((Path(parent) / filename).relative_to(tree).as_posix())
        require(observed == set(members), "unexpected consumed framework file")
        artifacts[name] = {"archive_path": str(archive), "bytes": size, "sha256": checksum,
                           "consumed_tree": str(tree), "members": members}
    rootfs = BASE / "functional" / poc.ROOTFS_NAME
    require(rootfs.stat().st_size == poc.ROOTFS_BYTES and poc.digest(rootfs) == poc.ROOTFS_SHA256,
            "existing authenticated rootfs changed")
    return {"source_revision": SOURCE_REVISION, "source_receipt_sha256": SOURCE_RECEIPT_SHA,
            "source_package_sha256": SOURCE_PACKAGE_SHA, "consumer_manifest_sha256": CONSUMER_PACKAGE_SHA,
            "source_files": source_files, "artifacts": artifacts,
            "rootfs_sha256": poc.ROOTFS_SHA256, "network_downloads": 0}


class Fixtures:
    """Only test sockets bound by this driver; no traffic to existing services."""
    def __init__(self, cases, receipts):
        self.cases = cases
        self.receipts = receipts
        self.listeners = {}
        self.records = {}
        self.lock = threading.Lock()
        self.stop = threading.Event()
        self.threads = []

    def __enter__(self):
        try:
            for port in (49151, 49152):
                listener = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
                self.listeners[port] = listener
                # No reuse-port, address wildcard or fallback to a live service.
                listener.bind(("127.0.0.1", port))
                listener.listen(1)
                listener.settimeout(0.2)
            save(self.receipts / "owned-listeners.json", {
                "at": poc.utc_now(), "pid": os.getpid(), "bind_address": "127.0.0.1",
                "ports": sorted(self.listeners), "all_binds_succeeded": True})
            for port in self.listeners:
                thread = threading.Thread(target=self.serve, args=(port,), daemon=True)
                thread.start()
                self.threads.append(thread)
            return self
        except BaseException:
            self.__exit__(None, None, None)
            raise

    def __exit__(self, *_):
        self.stop.set()
        for listener in self.listeners.values():
            listener.close()
        for thread in self.threads:
            thread.join(timeout=5)
        require(not any(thread.is_alive() for thread in self.threads), "owned fixture thread did not stop")

    def serve(self, port):
        for case in [item for item in self.cases if item["port"] == port]:
            if self.stop.is_set():
                return
            record = {"case_id": case["case_id"], "run_id": case["run_id"], "port": port,
                      "blocks_device_pairing": case["blocks_device_pairing"], "kind": case["kind"],
                      "accepted": False, "received_hex": "", "sent_hex": "",
                      "read_end": None, "request_complete": False, "reply_complete": False,
                      "transport_error": None, "started_at": poc.utc_now()}
            begin = time.monotonic()
            conn = None
            received = b""
            sent = b""
            try:
                while not self.stop.is_set() and time.monotonic() - begin < 130:
                    try:
                        conn, peer = self.listeners[port].accept()
                        break
                    except socket.timeout:
                        continue
                if conn is None:
                    raise RuntimeError("owned fixture accept deadline or stop")
                require(peer[0] == "127.0.0.1", "non-loopback fixture peer")
                record.update(accepted=True, peer=list(peer), accepted_at=poc.utc_now())
                conn.settimeout(3)
                wanted = bytes.fromhex(case["request_hex"])
                greeting = bytes.fromhex(case["greeting_hex"])
                if greeting:
                    conn.sendall(greeting)
                    sent += greeting
                deadline = time.monotonic() + 4
                while time.monotonic() < deadline and len(received) <= MAX_CAPTURE:
                    try:
                        part = conn.recv(min(1024, MAX_CAPTURE + 1 - len(received)))
                    except ConnectionResetError as error:
                        record.update(read_end="reset", transport_error=str(error))
                        break
                    except socket.timeout as error:
                        record.update(read_end="timeout", transport_error=str(error))
                        break
                    if not part:
                        record["read_end"] = "eof"
                        break
                    received += part
                    if len(received) >= len(wanted):
                        record["read_end"] = "request-length-reached"
                        break
                record["request_complete"] = received == wanted
                if received == wanted:
                    reply = bytes.fromhex(case["reply_hex"])
                    remaining = reply[len(greeting):]
                    conn.sendall(remaining)
                    sent += remaining
                    record["reply_complete"] = sent == reply
            except BaseException as error:
                record["fixture_error"] = type(error).__name__ + ": " + str(error)
            finally:
                if conn is not None:
                    conn.close()
                record.update(received_hex=received.hex(), received_sha256=sha(received),
                              sent_hex=sent.hex(), sent_sha256=sha(sent))
                record.update(finished_at=poc.utc_now(), elapsed_seconds=time.monotonic() - begin)
                self.publish(record)

    def publish(self, record):
        # The acceptance reader must never observe data that failed to persist.
        save(self.receipts / "host" / (record["case_id"] + ".json"), record)
        with self.lock:
            self.records[record["case_id"]] = record

    def record_for(self, case_id):
        # Guest EOF may race the host thread's final receipt by a few milliseconds.
        deadline = time.monotonic() + 4
        while time.monotonic() < deadline:
            with self.lock:
                if case_id in self.records:
                    return self.records[case_id]
            time.sleep(0.02)
        raise RuntimeError("Pairing fixture host receipt missing: " + case_id)


def validate_netcat(case, guest, captured, errors):
    """Classify only exact retained BusyBox nc_110 -n -vv EOF/reset output.

    In this original source, an inactivity timeout ALSO returns zero. Its verbose
    'net timeout' line is therefore forbidden, as are absent verbose diagnostics,
    signals, failed connections, incomplete writes and every unknown error.
    """
    expected_open = f"100.115.92.1 (100.115.92.1:{case['port']}) open\n".encode()
    expected_counts = f"sent {len(bytes.fromhex(case['request_hex']))}, rcvd {len(captured)}\n".encode()
    eof = expected_open + expected_counts
    reset = expected_open + b"nc: net read: Connection reset by peer\n" + expected_counts
    require(guest.get("netcat_exit") == 0 and type(guest.get("netcat_exit")) is int and
            errors in (eof, reset),
            "netcat lacks exact verbose EOF/reset evidence; timeout or transport failure is not a block")
    return "eof" if errors == eof else "reset"


def validate_case(case, host, guest):
    for key in ("case_id", "run_id", "kind", "port", "blocks_device_pairing"):
        require(host.get(key) == case[key] and guest.get(key) == case[key], "case endpoint identity mismatch: " + key)
    require(host.get("accepted") is True and host.get("peer", [None])[0] == "127.0.0.1" and
            not host.get("fixture_error"), "fixture connection was not qualified")
    require(isinstance(host.get("elapsed_seconds"), (int, float)) and
            math.isfinite(host["elapsed_seconds"]) and 0 <= host["elapsed_seconds"] <= 135,
            "invalid fixture elapsed time")
    require(guest.get("check") == "pairing_case" and guest.get("status") == "observed" and
            guest.get("writer_exit") == 0 and type(guest.get("netcat_exit")) is int and
            0 <= guest["netcat_exit"] <= 255, "guest did not record a complete feeder write")
    require(guest.get("request_hex") == case["request_hex"] and
            guest.get("request_sha256") == sha(bytes.fromhex(case["request_hex"])), "guest input bytes changed")
    received = bytes.fromhex(host["received_hex"])
    sent = bytes.fromhex(host["sent_hex"])
    captured = bytes.fromhex(guest["received_hex"])
    errors = bytes.fromhex(guest["stderr_hex"])
    require(max(map(len, (received, sent, captured, errors))) <= MAX_CAPTURE,
            "endpoint byte capture exceeds fixture bound")
    require(host.get("received_sha256") == sha(received) and host.get("sent_sha256") == sha(sent) and
            guest.get("received_sha256") == sha(captured) and guest.get("stderr_sha256") == sha(errors),
            "endpoint byte capture digest mismatch")
    network_end = validate_netcat(case, guest, captured, errors)
    greeting = bytes.fromhex(case["greeting_hex"])
    require(guest.get("greeting_ready") is bool(greeting) and
            guest.get("greeting_sha256") == sha(greeting), "guest greeting barrier identity mismatch")
    marker = bytes.fromhex(case["marker_hex"])
    blocked = case["blocks_device_pairing"] and case["kind"] in ("high-forward", "high-reverse")
    if not blocked:
        require(received == bytes.fromhex(case["request_hex"]) and
                sent == captured == bytes.fromhex(case["reply_hex"]) and
                host["request_complete"] is True and host["reply_complete"] is True and
                marker in captured and network_end == "eof",
                "positive control did not transfer exact complete bytes")
    elif case["kind"] == "high-forward":
        require(len(received) < len(FORWARD) and FORWARD.startswith(received) and
                marker not in received and marker not in captured and
                host["request_complete"] is False and host["reply_complete"] is False and
                host["read_end"] in ("eof", "reset") and sent == captured == greeting and greeting,
                "forward block lacks qualified prefix/disconnection evidence")
    else:
        head = bytes.fromhex(case["response_head_hex"])
        require(received == bytes.fromhex(case["request_hex"]) and
                sent == bytes.fromhex(case["reply_hex"]) and host["request_complete"] is True and
                host["reply_complete"] is True and len(captured) < len(head) and head.startswith(captured) and
                marker not in captured, "reverse block lacks exact request/reply and prefix evidence")
    return {"case_id": case["case_id"], "kind": case["kind"], "port": case["port"],
            "blocks_device_pairing": case["blocks_device_pairing"], "expected_block": blocked,
            "observed_host_bytes": len(received), "observed_guest_bytes": len(captured),
            "partial_prefix_allowed": blocked, "guest_connection_end": network_end,
            "guest_complete_write_bytes": len(bytes.fromhex(case["request_hex"])), "status": "passed"}


def validate_rows(rows, plan):
    expected_checks = ["pairing_start"] + [name for _ in KINDS for name in
                                          ("pairing_guest_command", "pairing_case")] + ["pairing_finish"]
    require([r.get("check") for r in rows] == expected_checks, "unexpected or incomplete native receipt sequence")
    require(all(r.get("run_id") == plan["run_id"] and
                r.get("blocks_device_pairing") is plan["blocks_device_pairing"] for r in rows),
            "native process run/option binding differs")
    start, finish = rows[0], rows[-1]
    require(start.get("status") == "observed" and start.get("source_revision") == SOURCE_REVISION and
            start.get("source_receipt_sha256") == SOURCE_RECEIPT_SHA and start.get("fresh_root") is True and
            start.get("kernel_mode") == "native" and start.get("jit_enabled") is False and
            start.get("jit_prepared") is False and finish.get("status") == "completed" and
            finish.get("case_count") == 4 and finish.get("host_acceptance_pending") is True,
            "native source/runtime/finish scope incomplete")
    for index, case in enumerate(plan["cases"]):
        command, outcome = rows[1 + index * 2:3 + index * 2]
        require(command.get("case_id") == outcome.get("case_id") == case["case_id"] and
                command.get("termination") == "exited(0)" and command.get("status") == "observed",
                "guest command missing or not normally terminated")
        seconds = command.get("command_and_drain_seconds")
        require(isinstance(seconds, (int, float)) and math.isfinite(seconds) and 0 <= seconds <= 60,
                "invalid guest command interval")
    return [r for r in rows if r["check"] == "pairing_case"]


def minimal_environment(work):
    temporary = work / "tmp"
    temporary.mkdir()
    return {"HOME": os.environ["HOME"], "PATH": "/usr/bin:/bin:/usr/sbin:/sbin:/opt/homebrew/bin",
            "LANG": "en_US.UTF-8", "LC_ALL": "en_US.UTF-8", "TMPDIR": str(temporary),
            "GIT_CONFIG_NOSYSTEM": "1", "GIT_CONFIG_GLOBAL": "/dev/null", "GIT_TERMINAL_PROMPT": "0",
            "CLANG_MODULE_CACHE_PATH": str(work / "clang-cache"),
            "SWIFTPM_MODULECACHE_OVERRIDE": str(work / "swift-cache")}


def run(args, source):
    with owned_interrupts():
        return run_owned(args, source)


def run_owned(args, source):
    spec = read_spec(args.pairing_spec, source)
    work = args.workspace.expanduser().absolute()
    plan = {"purpose": PURPOSE, "workspace": str(work), "specification": spec,
            "builds": 1, "fresh_native_processes": 2, "runtime_mode": "original native JITless",
            "integration_cases": 8, "canonical_suite_replays": 0, "downloads": 0,
            "original_library_builds": 0, "fixture_only": True}
    if args.dry_run:
        print(json.dumps(plan, indent=2))
        return 0
    require(platform.system() == "Darwin" and platform.machine() == "arm64", "Apple Silicon host required")
    require(not work.exists() and not work.is_symlink() and work.parent.is_dir(), "workspace must be new")
    require(shutil.disk_usage(work.parent).free >= 8 * 1024**3, "insufficient measured disk margin")
    require(args.rootfs_archive is None or args.rootfs_archive.resolve() ==
            BASE / "functional" / poc.ROOTFS_NAME, "no alternate rootfs input")
    # This import uses the single reviewed shared POC watchdog; it executes no VMM.
    from vmm_driver import guarded_invoke
    inputs = verify_original_inputs()
    work.mkdir(mode=0o700)
    receipts = work / "receipts"
    receipts.mkdir()
    save(work / ".storage-pin", {"owner": "upstream_gate", "purpose": PURPOSE,
                                 "conversation_id": "conv-ff770f81be75451e8b0afb40f1d7e7da"})
    save(receipts / "plan.json", plan)
    save(receipts / "inputs-before.json", inputs)
    rootfs = BASE / "functional" / poc.ROOTFS_NAME
    target = work / "Sources/HanlinLinuxUpstreamPOC/main.swift"
    target.parent.mkdir(parents=True)
    target.write_bytes((source / "Sources/HanlinLinuxUpstreamPOC/main.swift").read_bytes())
    shutil.copyfile(BASE / "functional/Package.swift", work / "Package.swift")
    require(poc.digest(work / "Package.swift") == CONSUMER_PACKAGE_SHA, "consumer manifest copy changed")
    env = minimal_environment(work)
    save(receipts / "allowed-environment.json", env)
    result = {"status": "RUNNING", "started_at": poc.utc_now(), "purpose": PURPOSE,
              "source_revision": SOURCE_REVISION, "source_receipt_sha256": SOURCE_RECEIPT_SHA,
              "specification_sha256": poc.digest(args.pairing_spec), "case_results": [],
              "product_acceptance": False, "physical_device_acceptance": False,
              "security_clearance": False, "distribution_allowed": False}
    try:
        build = ["/usr/bin/nice", "-n", "19", "xcrun", "swift", "build", "--package-path", str(work),
                 "--scratch-path", str(work / "build"), "--cache-path", str(work / "spm-cache"),
                 "--config-path", str(work / "spm-config"), "--security-path", str(work / "spm-security"),
                 "-c", "release", "-j", "2"]
        result["build"] = guarded_invoke(build, work, env, 180, "pairing-build", limits=PAIRING_CAPS)
        discovery = subprocess.run(build + ["--show-bin-path"], cwd=work, env=env,
                                   capture_output=True, text=True, check=True, timeout=15)
        binary = Path(discovery.stdout.strip().splitlines()[-1]) / "HanlinLinuxUpstreamPOC"
        require(binary.is_file() and binary.resolve().is_relative_to(work), "consumer binary is outside owned workspace")
        result["binary_sha256"] = poc.digest(binary)
        cases = make_cases(spec["run_id"], False) + make_cases(spec["run_id"], True)
        with Fixtures(cases, receipts) as fixtures:
            for blocked in (False, True):
                phase_cases = [c for c in cases if c["blocks_device_pairing"] is blocked]
                label = "true" if blocked else "false"
                phase = {"schema": 1, "purpose": PURPOSE, "run_id": spec["run_id"],
                         "source_revision": SOURCE_REVISION, "source_receipt_sha256": SOURCE_RECEIPT_SHA,
                         "blocks_device_pairing": blocked, "rootfs": str(rootfs),
                         "rootfs_sha256": poc.ROOTFS_SHA256, "root": str(work / ("guest-root-" + label)),
                         "cases": [{k: c[k] for k in ("case_id", "kind", "port", "request_hex", "greeting_hex")} for c in phase_cases]}
                phase_path = work / ("pairing-" + label + ".json")
                save(phase_path, phase)
                stem = "pairing-" + label
                result[stem] = guarded_invoke(["/usr/bin/nice", "-n", "19", str(binary), "pairing-network", str(phase_path)],
                                             work, env, 60, stem, limits=PAIRING_CAPS)
                rows = [json.loads(line) for line in (receipts / (stem + ".stdout.log")).read_text().splitlines() if line.strip()]
                outcomes = validate_rows(rows, phase)
                require(rows[0].get("phase_spec_sha256") == poc.digest(phase_path), "native phase specification digest differs")
                for case, outcome in zip(phase_cases, outcomes):
                    result["case_results"].append(validate_case(case, fixtures.record_for(case["case_id"]), outcome))
        require(len(result["case_results"]) == 8 and poc.digest(binary) == result["binary_sha256"],
                "incomplete paired matrix or changed binary")
        after = verify_original_inputs()
        save(receipts / "inputs-after.json", after)
        require(after == inputs, "original source/framework/rootfs changed during execution")
        for name, checksum in spec["source_files_sha256"].items():
            require(poc.digest(source / name) == checksum, "controller source changed during execution")
        require(poc.digest(target) == spec["source_files_sha256"]["Sources/HanlinLinuxUpstreamPOC/main.swift"],
                "compiled consumer source changed")
        result["status"] = "EIGHT_SYNTHETIC_LOOPBACK_TCP_CASES_PASSED"
        return 0
    except BaseException as error:
        result.update(status="FAILED", error=type(error).__name__ + ": " + str(error))
        raise
    finally:
        result["finished_at"] = poc.utc_now()
        save(receipts / "pairing-summary.json", result)
        print(json.dumps({"status": result["status"], "receipts": str(receipts),
                          "cases_completed": len(result["case_results"]), "security_clearance": False}, indent=2))
