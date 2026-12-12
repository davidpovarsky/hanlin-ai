"""Exclusive installation of the twelve reviewed source files; no packet execution."""
import sys
sys.dont_write_bytecode = True
import base64
import datetime
import hashlib
import json
import os
from pathlib import Path
import stat
import time

B = "/Users/m1/builds/hanlin-miniapps-release-8c41bf36"
PARENT = B + "/evidence"
NAME = "mini8403-restored-current-source01"
TARGET = PARENT + "/" + NAME
PYTHON = "/opt/homebrew/opt/python@3.12/bin/python3.12"
SOURCE = "22e44627f0cd6b8ea0bd72e5c59f3daf0bfed3e3"
TREE = "b9f96d9a621b12306c191abe453993d93960984c"
BUNDLE_BYTES = 263642
BUNDLE_SHA256 = "cf22f5dcfd560842b18ad2a32e54d8c6bf271678ee8434c8d00126463f0abbcc"
BUNDLE_BASE64 = "__BUNDLE_BASE64__"
LIMITS = {"newBytes": 2097152, "rssBytes": 134217728,
          "workSeconds": 20, "cleanupSeconds": 10, "outerSeconds": 30,
          "sourceBytes": 255151, "files": 12, "maxResultBytes": 32768}
EXPECTED = {
    "restored_current_products_boundary.py": (14380, "844f40dcecb602fac09b68978979675ebab4a4d49a7b34638767549b0f7d4e03"),
    "successor_packet.py": (10010, "e49f4c3aa3e22ee4d834be565324338c83d77b6064428a9625cd3dc3cad81b52"),
    "restore-products-current.py": (47295, "64637a550d8447af5ff07e15764e4de81995107b346483ba7f8ec53b4b247035"),
    "verify-products-restored-current.py": (39953, "f1604c1c861cf18dde8a5404a39cfcb812a65268fb24871366cc7459f6acdba9"),
    "restored_products_gate_receipts.py": (25325, "5b337f27439aba5195829d6ad7aa6cc03800c9b330c6dadfd3056657f903691d"),
    "run-original-mini8403-ui-restored-current.template.py": (27339, "71a108678f2b73731e6993581fa655ca75da6769de388ebef4a35b1925aa8a3d"),
    "admit-original-mini8403-ui-restored-current.py": (30608, "2ef8823f424ea7be900f99e1e4816e8d2f14bf078f51312c13f30128673a8d21"),
    "manage-original-mini8403-fixtures-restored-current.py": (22335, "0b247c8d7f213c21dbc252bc77c72b5d880539fb6dbab6102792a5f878735243"),
    "prepare_restored_consumer.py": (11905, "2f553761d9fb8037d44d61cf0f209bb011c34746ec7a60a2f687d8579972a1a6"),
    "MANIFEST.json": (1915, "1e29d47a7c723a4e38e07dd6a0b3bc215cb217296fc550ff2bac038563b2f06f"),
    "PLAN.json": (17703, "1bbff6949041b94bfb45ba09a936897722d3a815b0564f25353ee2d08fa3558a"),
    "REVIEW.json": (6383, "c2ad2a9481d0c70d9494bb28ddcc00ea69b3d9beaa1ebf970c53ee2f1993c64c"),
}
START = time.monotonic()
DEADLINE = START + LIMITS["workSeconds"]
opened = []
chain = []
result = {"schema": "HANLIN_MINI_SOURCE_INSTALL_RESULT_V1", "status": "PREPARING",
          "source": SOURCE, "tree": TREE, "target": TARGET,
          "directoryCreated": False, "createdFiles": [], "readback": [],
          "packetModulesExecuted": 0, "subprocessesStarted": 0,
          "payloadActions": 0, "overwrites": 0, "deletions": 0,
          "coordinationOrRestoreBindingInstalled": False,
          "pid": os.getpid(), "ppid": os.getppid(), "pgid": os.getpgrp()}


def require(value, message):
    if not value:
        raise ValueError(message)


def tick():
    require(time.monotonic() < DEADLINE, "Source-install work deadline exceeded")


def digest(raw):
    return hashlib.sha256(raw).hexdigest()


def identity(info):
    return {"device": info.st_dev, "inode": info.st_ino, "mode": info.st_mode,
            "uid": info.st_uid, "gid": info.st_gid}


def reference(raw):
    return {"bytes": len(raw), "sha256": digest(raw)}


def unique_object(pairs):
    value = {}
    for key, item in pairs:
        require(key not in value, "Duplicate JSON key")
        value[key] = item
    return value


def parse(raw):
    return json.loads(raw, object_pairs_hook=unique_object)


def open_directory_chain():
    flags = os.O_RDONLY | os.O_DIRECTORY | os.O_NOFOLLOW | os.O_CLOEXEC
    fd = os.open("/", flags)
    opened.append(fd)
    current = ""
    for name in PARENT.strip("/").split("/"):
        tick()
        current += "/" + name
        before = os.stat(name, dir_fd=fd, follow_symlinks=False)
        require(stat.S_ISDIR(before.st_mode), "Non-directory or symbolic-link ancestor")
        child = os.open(name, flags, dir_fd=fd)
        opened.append(child)
        info = os.fstat(child)
        after = os.stat(name, dir_fd=fd, follow_symlinks=False)
        require(identity(before) == identity(info) == identity(after), "Ancestor changed during open")
        if current in (B, PARENT):
            require(info.st_uid == 501, "Build/evidence owner mismatch")
        chain.append((fd, name, child, identity(info)))
        fd = child
    return fd


def unchanged_chain():
    for parent, name, child, expected in chain:
        require(identity(os.fstat(child)) == expected
                and identity(os.stat(name, dir_fd=parent, follow_symlinks=False)) == expected,
                "Ancestor or private directory was replaced")


def bounded_readback(fd, size):
    tick()
    before = os.fstat(fd)
    require(stat.S_ISREG(before.st_mode) and before.st_uid == 501
            and stat.S_IMODE(before.st_mode) == 0o600 and before.st_nlink == 1
            and before.st_size == size, "Unexpected installed source file")
    chunks = []
    remaining = size
    while remaining:
        tick()
        piece = os.read(fd, min(65536, remaining))
        require(piece, "Short installed source readback")
        chunks.append(piece)
        remaining -= len(piece)
    require(os.read(fd, 1) == b"", "Installed source grew")
    after = os.fstat(fd)
    require(identity(before) == identity(after)
            and (before.st_size, before.st_mtime_ns, before.st_ctime_ns)
                == (after.st_size, after.st_mtime_ns, after.st_ctime_ns),
            "Installed source changed during readback")
    return b"".join(chunks), identity(after)


try:
    require(sys.platform == "darwin" and os.getuid() == os.geteuid() == 501,
            "Expected the original unprivileged Mac owner")
    require(sys.version_info >= (3, 12)
            and Path(sys.executable).resolve() == Path(PYTHON).resolve(),
            "Wrong source-install interpreter")
    require(os.getcwd() == B, "Wrong source-install working directory")
    require(len(sys.argv) == 3, "Expected actual install-grant base64 and digest")
    require(len(sys.argv[1]) <= 43692, "Install grant exceeds32KiB")
    grant_raw = base64.b64decode(sys.argv[1], validate=True)
    require(0 < len(grant_raw) <= 32768 and digest(grant_raw) == sys.argv[2],
            "Install grant digest mismatch")
    grant = parse(grant_raw)
    require(grant["schema"] == "HANLIN_MINI_SOURCE_INSTALL_BINDING_V1"
            and grant["status"] == "GRANTED_ONCE" and grant["issuer"] == "/root"
            and grant["phase"] == "restored-current-source-install",
            "A separate actual source-install grant is required")
    require(grant["source"] == SOURCE and grant["tree"] == TREE
            and grant["target"] == TARGET and grant["bundle"] == {
                "bytes": BUNDLE_BYTES, "sha256": BUNDLE_SHA256}
            and grant["limits"] == LIMITS
            and type(grant["callsAlreadyInvoked"]) is int and grant["callsAlreadyInvoked"] == 0,
            "Source-install scope differs from this reviewed request")
    require(isinstance(grant["executorOwner"], str) and grant["executorOwner"].strip()
            and "$ACTUAL_" not in grant["executorOwner"],
            "Original owner not joined")
    require(grant["admission"]["originalOwnerJoined"] is True
            and grant["admission"]["freshTinyMetadataPhase"] is True
            and grant["admission"]["borrowedFromRestore"] is False
            and grant["admission"]["coordinationEvidence"],
            "Missing independent tiny metadata admission")
    now = datetime.datetime.now(datetime.timezone.utc)
    issued = datetime.datetime.fromisoformat(grant["issuedAtUTC"])
    expires = datetime.datetime.fromisoformat(grant["entryDeadlineUTC"])
    require(issued.tzinfo is not None and expires.tzinfo is not None
            and issued <= now <= expires
            and 0 < (expires - issued).total_seconds() <= 900,
            "Source-install entry interval is not current")
    result.update(grant=reference(grant_raw), executorOwner=grant["executorOwner"],
                  enteredAtUTC=now.isoformat(), limits=LIMITS)
    raw = base64.b64decode(BUNDLE_BASE64, validate=True)
    require(len(raw) == BUNDLE_BYTES and digest(raw) == BUNDLE_SHA256,
            "Frozen bundle changed")
    bundle = parse(raw)
    require(bundle["schema"] == "HANLIN_MINI_RESTORED_CURRENT_INSTALL_BUNDLE_V1"
            and bundle["source"] == SOURCE and bundle["tree"] == TREE
            and bundle["totalSourceBytes"] == 255151, "Bundle identity mismatch")
    files = {}
    for row in bundle["files"]:
        tick()
        name = row["file"]
        require(name in EXPECTED and name not in files, "Unexpected source member")
        body = row["content"].encode("utf-8")
        require((len(body), digest(body)) == EXPECTED[name]
                and row["bytes"] == len(body) and row["sha256"] == digest(body),
                "Frozen source member changed")
        files[name] = body
    require(set(files) == set(EXPECTED) and len(files) == 12
            and sum(map(len, files.values())) == 255151, "Incomplete source bundle")
    parent = open_directory_chain()
    try:
        os.stat(NAME, dir_fd=parent, follow_symlinks=False)
    except FileNotFoundError:
        pass
    else:
        raise ValueError("Refuse an existing source-install namespace")
    tick()
    unchanged_chain()
    os.mkdir(NAME, mode=0o700, dir_fd=parent)
    result["directoryCreated"] = True
    target_fd = os.open(NAME, os.O_RDONLY | os.O_DIRECTORY | os.O_NOFOLLOW | os.O_CLOEXEC, dir_fd=parent)
    opened.append(target_fd)
    target_info = os.fstat(target_fd)
    require(stat.S_ISDIR(target_info.st_mode) and target_info.st_uid == 501
            and stat.S_IMODE(target_info.st_mode) == 0o700
            and identity(target_info) == identity(os.stat(NAME, dir_fd=parent, follow_symlinks=False)),
            "Private source-install directory changed")
    chain.append((parent, NAME, target_fd, identity(target_info)))
    result["directoryIdentity"] = identity(target_info)
    for name in EXPECTED:
        tick()
        unchanged_chain()
        fd = os.open(name, os.O_WRONLY | os.O_CREAT | os.O_EXCL | os.O_NOFOLLOW | os.O_CLOEXEC,
                     0o600, dir_fd=target_fd)
        result["createdFiles"].append(name)
        try:
            body = files[name]
            offset = 0
            while offset < len(body):
                tick()
                count = os.write(fd, body[offset:offset + 65536])
                require(count > 0, "Short source write")
                offset += count
            os.fsync(fd)
        finally:
            os.close(fd)
        reader = os.open(name, os.O_RDONLY | os.O_NOFOLLOW | os.O_CLOEXEC, dir_fd=target_fd)
        try:
            readback, info = bounded_readback(reader, len(body))
            require(readback == body, "Actual source readback differs")
            require(info == identity(os.stat(name, dir_fd=target_fd, follow_symlinks=False)),
                    "Source path replaced after readback")
        finally:
            os.close(reader)
        result["readback"].append({"file": name, "path": TARGET + "/" + name,
                                   **reference(readback), "identity": info})
    os.fsync(target_fd)
    os.fsync(parent)
    unchanged_chain()
    require(set(os.listdir(target_fd)) == set(EXPECTED), "Unexpected installed member")
    require(len(result["readback"]) == 12, "Incomplete actual readback")
    tick()
    result.update(status="EXCLUSIVE_SOURCE_PACKET_INSTALLED", sourceBytesReadBack=255151,
                  allMemberReadbacksExact=True)
except BaseException as error:
    result.update(status="FAILED_PRESERVED", error=repr(error)[:2048],
                  partialSourceDirectoryRetained=result["directoryCreated"])
finally:
    close_errors = []
    for fd in reversed(opened):
        try:
            os.close(fd)
        except OSError as error:
            close_errors.append({"fd": fd, "error": repr(error)[:256]})
    result["directoryDescriptorCloseErrors"] = close_errors
    if close_errors:
        result["status"] = "FAILED_PRESERVED"
        result["descriptorClosureUncertain"] = True
    result["endedAtUTC"] = datetime.datetime.now(datetime.timezone.utc).isoformat()
    result["elapsedSeconds"] = time.monotonic() - START
    rendered = json.dumps(result, indent=2, sort_keys=True).encode("utf-8") + b"\n"
    require(len(rendered) <= LIMITS["maxResultBytes"], "Result exceeds explicit cap")
    sys.stdout.buffer.write(rendered)
    sys.stdout.buffer.flush()
sys.exit(0 if result["status"] == "EXCLUSIVE_SOURCE_PACKET_INSTALLED" else 1)
