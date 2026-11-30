"""Preserve and reconcile only exact audit provenance in owned migration checkouts.

The original audit producers run unchanged. This helper never resets Git or
accepts a general generated-file exception. All output bytes must be retained
and qualified before the first restoration. A partial stop is not replayable.
"""
import hashlib
import json
import os
from pathlib import Path
import re
import stat
import time


DOCUMENTS = (
    "docs/miniapp-sdk/MANIFEST_REFERENCE.md",
    "docs/miniapp-sdk/extension-reachability.json",
    "docs/miniapp-sdk/extension-reachability.md",
    "docs/miniapp-sdk/source-inventory.json",
)
JSON_DOCUMENTS = (DOCUMENTS[1], DOCUMENTS[3])
AUDIT_BOUNDS = {
    "eachGuardPhaseSeconds": 30,
    "eachDocumentBytes": 1048576,
    "eachDocumentSetBytes": 1048576,
    "trackedDiffObservationBytes": 262144,
    "sourceFlagsObservationBytes": 33554432,
    "documentGitObservationBytes": 1048576,
    "headGitObservationBytes": 128,
    "eachCheckoutEvidenceBytes": 4194304,
    "twoCheckoutEvidenceBytes": 8388608,
    "journalBytes": 65536,
    "continuousFreeBytes": 1073741824,
    "producerArgvAndCaps": "UNCHANGED",
    "restoration": "EXACT_QUALIFIED_DOCUMENT_BYTES_ONLY_NO_GIT_RESET_NO_RETRY",
}
PROFILES = {
    "f45d6edcf20ab18f31fb7b25e33358754e3602d0": {
        "label": "old",
        "revision": "f45d6edcf20ab18f31fb7b25e33358754e3602d0",
        "recordedCommits": {
            DOCUMENTS[1]: "445e2cb514012110cd865bdd33a3dbb8e6b8143d",
            DOCUMENTS[3]: "445e2cb514012110cd865bdd33a3dbb8e6b8143d",
        },
        "jsonBindings": {
            DOCUMENTS[1]: {"bytes": 213462, "sha256": "f63d91e5186ced7e570e8d0b25821644950d913b24cf36bd9458403b62b833a3"},
            DOCUMENTS[3]: {"bytes": 569738, "sha256": "5b7b2c4598c82a2d430c8961ebbbb43ab41432fd936dc347c00e38413dab0a73"},
        },
    },
    "c118fe44b112b1dcaeca0457b86902fab1200a6e": {
        "label": "current",
        "revision": "c118fe44b112b1dcaeca0457b86902fab1200a6e",
        "recordedCommits": {
            DOCUMENTS[1]: "b75b8d68a7d218c1ebb1117f64a0c474abc1d161",
            DOCUMENTS[3]: "6b5a334522e4229919667ad505edf2f537334fdf",
        },
        "jsonBindings": {
            DOCUMENTS[1]: {"bytes": 213499, "sha256": "68654f566d8aa74ca20da400ffa7d58253353eb540973bd07341b001ae35ddbd"},
            DOCUMENTS[3]: {"bytes": 569739, "sha256": "4774bece7cf3b64a8668b64058a7d577bde8c12e110dbbab8d66e53440cf808f"},
        },
    },
}


def require(value, message):
    if not value:
        raise RuntimeError(message)


def binding(raw):
    return {"bytes": len(raw), "sha256": hashlib.sha256(raw).hexdigest()}


def native(value):
    return (value.st_dev, value.st_ino, value.st_mode, value.st_uid,
            value.st_gid, value.st_nlink, value.st_size,
            value.st_mtime_ns, value.st_ctime_ns)


def unique_json(raw):
    def pairs(items):
        result = {}
        for key, value in items:
            require(key not in result, "Duplicate audit JSON key")
            result[key] = value
        return result

    def invalid_constant(value):
        raise RuntimeError("Non-finite audit JSON constant: " + value)

    value = json.loads(raw.decode("utf-8"), object_pairs_hook=pairs,
                       parse_constant=invalid_constant)
    require(type(value) is dict, "Audit JSON is not an object")
    return value


def paths_from_nul(raw):
    require(len(raw) <= AUDIT_BOUNDS["trackedDiffObservationBytes"],
            "Tracked-path observation exceeds its fixed bound")
    require(not raw or raw.endswith(b"\0"), "Incomplete NUL tracked-path observation")
    values = [] if not raw else raw[:-1].split(b"\0")
    require(all(values) and len(set(values)) == len(values) if values else True,
            "Empty or duplicate tracked path")
    return [value.decode("utf-8", errors="strict") for value in values]


def qualify_documents(before, generated, profile, tracked_raw, staged_raw):
    """Pure qualification; returns only the finite list of exact restores."""
    require(set(before) == set(generated) == set(DOCUMENTS), "Audit document membership changed")
    revision = profile["revision"]
    require(re.fullmatch(r"[0-9a-f]{40}", revision), "Admitted revision is not an exact commit")
    require(staged_raw == b"", "Staged source changed during original preparation")
    require(all(sum(len(row["raw"]) for row in snapshot.values())
                <= AUDIT_BOUNDS["eachDocumentSetBytes"] for snapshot in (before, generated)),
            "Audit document set exceeds bound")
    changed = paths_from_nul(tracked_raw)
    expected_changed = []
    for name in DOCUMENTS:
        old, new = before[name], generated[name]
        for row in (old, new):
            require(type(row["raw"]) is bytes and len(row["native"]) == 9,
                    "Invalid audit snapshot")
            require(len(row["raw"]) <= AUDIT_BOUNDS["eachDocumentBytes"], "Audit document exceeds bound")
            identity = row["native"]
            require(stat.S_ISREG(identity[2]) and identity[5] == 1
                    and identity[6] == len(row["raw"]), "Audit document type/link/size changed")
        require(tuple(old["native"][:6]) == tuple(new["native"][:6]),
                "Audit document inode/owner/mode/link identity changed")
        expected = old["raw"]
        if name in JSON_DOCUMENTS:
            require(binding(old["raw"]) == profile["jsonBindings"][name],
                    "Audit baseline differs from its exact admitted source binding")
            prior, actual = unique_json(old["raw"]), unique_json(new["raw"])
            recorded = profile["recordedCommits"][name]
            require(prior.get("sourceCommit") == recorded and actual.get("sourceCommit") == revision,
                    "Audit provenance is stale or not the admitted HEAD")
            require(prior.get("uncommittedSourcePaths") == []
                    and actual.get("uncommittedSourcePaths") == [],
                    "Audit reports uncommitted consumed source")
            token = ('"sourceCommit": "' + recorded + '"').encode()
            replacement = ('"sourceCommit": "' + revision + '"').encode()
            require(old["raw"].count(token) == 1, "Audit sourceCommit token is not unique")
            expected = old["raw"].replace(token, replacement, 1)
        elif name == DOCUMENTS[2]:
            recorded = profile["recordedCommits"][DOCUMENTS[1]]
            tail = "`. Exact current file hashes and line anchors are in [the JSON matrix](extension-reachability.json).\n"
            token = ("\nBase commit: `" + recorded + tail).encode()
            replacement = ("\nBase commit: `" + revision + tail).encode()
            require(old["raw"].count(token) == 1, "Reachability Base commit line is not unique")
            expected = old["raw"].replace(token, replacement, 1)
        require(new["raw"] == expected, "Unqualified generated audit bytes: " + name)
        if old["raw"] != new["raw"]:
            expected_changed.append(name)
    require(set(changed) == set(expected_changed) and len(changed) == len(expected_changed),
            "Tracked diff is not exactly the qualified provenance substitutions")
    return expected_changed


class GeneratedAuditRoundTrip:
    """One owned before/producer/qualification/restoration lifecycle."""

    def __init__(self, root, evidence, label, revision, read_command, checkpoint):
        self.root, self.evidence = Path(root), Path(evidence)
        require(revision in PROFILES and PROFILES[revision]["label"] == label,
                "Unknown migration audit source/label")
        self.profile = PROFILES[revision]
        self.read_command, self.checkpoint = read_command, checkpoint
        self.deadline = time.monotonic() + AUDIT_BOUNDS["eachGuardPhaseSeconds"]
        self.anchors, self.proof_fds, self.files = [], {}, {}
        self.parent_fd = self.proof_fd = self.journal_fd = None
        self.journal_bytes = 0
        self.before, self.generated, self.restored = {}, {}, []
        self.closed = False

    def _check(self):
        self.checkpoint(self.deadline, self.evidence.parent)
        if self.proof_fd is not None:
            require(native(os.fstat(self.proof_fd))[:5] == native(self.evidence.lstat())[:5],
                    "Audit evidence path identity changed")

    def _git(self, *args, maximum_bytes):
        self._check()
        remaining = self.deadline - time.monotonic()
        require(remaining > 0, "Audit guard deadline exhausted")
        raw = self.read_command(["git", "--no-optional-locks", "-C", str(self.root), *args],
                                self.root, min(AUDIT_BOUNDS["eachGuardPhaseSeconds"], remaining))
        self._check()
        require(len(raw) <= maximum_bytes, "Audit Git observation exceeds its declared bound")
        return raw

    def _changes(self, staged=False):
        args = ["-c", "core.filemode=true", "diff", "--no-ext-diff", "--no-textconv",
                "--no-renames", "--ignore-submodules=none", "--name-only", "-z"]
        if staged:
            args.append("--cached")
        raw = self._git(*args, "HEAD", maximum_bytes=AUDIT_BOUNDS["trackedDiffObservationBytes"])
        paths_from_nul(raw)
        return raw

    def _flags(self):
        raw = self._git("ls-files", "-v", "-z", maximum_bytes=AUDIT_BOUNDS["sourceFlagsObservationBytes"])
        require(raw.endswith(b"\0") and all(item.startswith(b"H ") for item in raw[:-1].split(b"\0")),
                "Sparse/assume-unchanged source is not admitted around the audit")
        return {**binding(raw), "rows": len(raw[:-1].split(b"\0")), "allFlags": "H"}

    def _open_anchors(self):
        require(self.root.is_absolute() and ".." not in self.root.parts, "Noncanonical audit root")
        fd = os.open("/", os.O_RDONLY | os.O_DIRECTORY | os.O_NOFOLLOW)
        path = Path("/")
        self.anchors.append((path, fd, native(os.fstat(fd))[:5]))
        for part in (*self.root.parts[1:], "docs", "miniapp-sdk"):
            next_fd = os.open(part, os.O_RDONLY | os.O_DIRECTORY | os.O_NOFOLLOW, dir_fd=fd)
            path = path / part
            value = os.fstat(next_fd)
            require(stat.S_ISDIR(value.st_mode), "Audit ancestor is not a directory")
            self.anchors.append((path, next_fd, native(value)[:5]))
            fd = next_fd
        require(all(os.fstat(item[1]).st_uid == os.getuid() for item in self.anchors[-3:]),
                "Audit root/document directories are foreign")
        self.parent_fd = fd
        self._anchors_unchanged()

    def _anchors_unchanged(self):
        for path, fd, identity in self.anchors:
            require(native(os.fstat(fd))[:5] == identity
                    and native(path.lstat())[:5] == identity,
                    "Audit ancestor identity changed")

    def _read(self, name):
        self._check()
        require(name in DOCUMENTS, "Undeclared audit file")
        self._anchors_unchanged()
        leaf = Path(name).name
        before = os.stat(leaf, dir_fd=self.parent_fd, follow_symlinks=False)
        require(stat.S_ISREG(before.st_mode) and before.st_nlink == 1
                and before.st_uid == os.getuid()
                and before.st_size <= AUDIT_BOUNDS["eachDocumentBytes"],
                "Audit file is not a bounded owned singleton regular file")
        fd = os.open(leaf, os.O_RDONLY | os.O_NOFOLLOW, dir_fd=self.parent_fd)
        try:
            require(native(os.fstat(fd)) == native(before), "Audit file changed before open")
            with os.fdopen(fd, "rb", closefd=False) as stream:
                raw = stream.read(AUDIT_BOUNDS["eachDocumentBytes"] + 1)
            after = os.stat(leaf, dir_fd=self.parent_fd, follow_symlinks=False)
            require(native(os.fstat(fd)) == native(before) == native(after)
                    and len(raw) == before.st_size, "Audit file changed while read")
        finally:
            os.close(fd)
        self._check()
        return {"raw": raw, "native": native(before), **binding(raw)}

    def _proof_allocated(self):
        values = [os.fstat(fd) for fd in self.proof_fds.values()]
        if self.proof_fd is not None:
            values.append(os.fstat(self.proof_fd))
        for (folder, name) in self.files:
            fd = self.proof_fd if not folder else self.proof_fds[folder]
            value = os.stat(name, dir_fd=fd, follow_symlinks=False)
            require(stat.S_ISREG(value.st_mode) and value.st_nlink == 1, "Unexpected proof file type")
            values.append(value)
        return sum(value.st_blocks * 512 for value in values)

    def _write(self, name, raw):
        self._check()
        parts = Path(name).parts
        require(len(parts) in (1, 2) and all(p not in ("", ".", "..") for p in parts),
                "Invalid audit evidence path")
        folder, leaf = ("", parts[0]) if len(parts) == 1 else parts
        fd = self.proof_fd if not folder else self.proof_fds[folder]
        require(self._proof_allocated() + ((len(raw) + 4095) // 4096) * 4096
                <= AUDIT_BOUNDS["eachCheckoutEvidenceBytes"], "Audit evidence budget exhausted")
        out = os.open(leaf, os.O_RDWR | os.O_CREAT | os.O_EXCL | os.O_NOFOLLOW, 0o600, dir_fd=fd)
        self.files[(folder, leaf)] = len(raw)
        try:
            with os.fdopen(out, "w+b", closefd=False) as stream:
                for pos in range(0, len(raw), 65536):
                    self._check()
                    stream.write(raw[pos:pos + 65536])
                stream.flush()
                os.fsync(out)
                stream.seek(0)
                require(stream.read() == raw, "Audit evidence readback differs")
            os.fsync(fd)
        finally:
            os.close(out)
        require(self._proof_allocated() <= AUDIT_BOUNDS["eachCheckoutEvidenceBytes"],
                "Actual audit proof allocation exceeds bound")
        self._check()

    def _json(self, name, value):
        raw = (json.dumps(value, sort_keys=True, indent=2, allow_nan=False) + "\n").encode()
        require(len(raw) <= 65536, "Audit metadata exceeds fixed bound")
        self._write(name, raw)

    def _snapshot(self, stage, verify_git=False):
        rows = {}
        for name in DOCUMENTS:
            row = self._read(name)
            if verify_git:
                raw = self._git("show", self.profile["revision"] + ":" + name, maximum_bytes=AUDIT_BOUNDS["documentGitObservationBytes"])
                require(row["raw"] == raw, "Before audit bytes differ from admitted Git blob")
            rows[name] = row
            require(sum(len(value["raw"]) for value in rows.values())
                    <= AUDIT_BOUNDS["eachDocumentSetBytes"], "Audit document set exceeds bound")
            self._write(stage + "/" + Path(name).name, row["raw"])
        self._json(stage + "/snapshot.json",
                   {name: {key: value for key, value in row.items() if key != "raw"}
                    for name, row in rows.items()})
        return rows

    def _journal(self, kind, name, row):
        self._check()
        raw = (json.dumps({"kind": kind, "path": name, **row}, sort_keys=True) + "\n").encode()
        require(self.journal_bytes + len(raw) <= AUDIT_BOUNDS["journalBytes"], "Audit journal bound")
        offset = 0
        while offset < len(raw):
            count = os.write(self.journal_fd, raw[offset:])
            require(count > 0, "Audit journal write made no progress")
            offset += count
        os.fsync(self.journal_fd)
        self.journal_bytes += len(raw)
        require(self._proof_allocated() <= AUDIT_BOUNDS["eachCheckoutEvidenceBytes"],
                "Audit evidence budget exhausted by journal")

    def begin(self):
        try:
            self._check()
            free = os.statvfs(self.evidence.parent)
            require(free.f_bavail * free.f_frsize >= AUDIT_BOUNDS["continuousFreeBytes"]
                    + AUDIT_BOUNDS["eachCheckoutEvidenceBytes"], "Audit evidence reserve does not fit")
            self._open_anchors()
            require(self._git("rev-parse", "HEAD", maximum_bytes=AUDIT_BOUNDS["headGitObservationBytes"]).decode().strip() == self.profile["revision"],
                    "Audit checkout HEAD differs from admitted revision")
            flags = self._flags()
            require(self._changes() == self._changes(staged=True) == b"",
                    "Preparation was already dirty before the original Host audit")
            self.evidence.mkdir(mode=0o700)
            self.proof_fd = os.open(self.evidence, os.O_RDONLY | os.O_DIRECTORY | os.O_NOFOLLOW)
            require(os.fstat(self.proof_fd).st_uid == os.getuid(), "Foreign audit evidence directory")
            parent = os.open(self.evidence.parent, os.O_RDONLY | os.O_DIRECTORY | os.O_NOFOLLOW)
            try:
                os.fsync(parent)
            finally:
                os.close(parent)
            for folder in ("before", "generated"):
                os.mkdir(folder, mode=0o700, dir_fd=self.proof_fd)
                self.proof_fds[folder] = os.open(folder, os.O_RDONLY | os.O_DIRECTORY | os.O_NOFOLLOW,
                                               dir_fd=self.proof_fd)
            self.journal_fd = os.open("restoration.jsonl", os.O_WRONLY | os.O_CREAT | os.O_EXCL
                                      | os.O_NOFOLLOW, 0o600, dir_fd=self.proof_fd)
            self.files[("", "restoration.jsonl")] = 0
            os.fsync(self.proof_fd)
            self.before = self._snapshot("before", verify_git=True)
            for name in JSON_DOCUMENTS:
                require(binding(self.before[name]["raw"]) == self.profile["jsonBindings"][name],
                        "Audit baseline JSON does not match exact admitted input")
                value = unique_json(self.before[name]["raw"])
                require(value.get("sourceCommit") == self.profile["recordedCommits"][name]
                        and value.get("uncommittedSourcePaths") == [], "Unexpected before audit provenance")
            self._json("before-qualified.json", {"revision": self.profile["revision"],
                       "gitBytesEqual": True, "trackedDiff": "EMPTY", "stagedDiff": "EMPTY",
                       "sourceFlags": flags, "producer": "UNCHANGED_PREPARE_RUNTIME_HOST", "bounds": AUDIT_BOUNDS})
            return self
        except BaseException:
            self._close()
            raise

    def _restore(self, name):
        self._check()
        current = self._read(name)
        expected = self.generated[name]
        require(current == expected, "Qualified audit file changed before restoration")
        original = self.before[name]
        require(len(original["raw"]) == len(expected["raw"]), "Provenance replacement changed byte count")
        self._journal("INTENT", name, {"generated": binding(expected["raw"]),
                      "original": binding(original["raw"]), "native": current["native"]})
        fd = os.open(Path(name).name, os.O_RDWR | os.O_NOFOLLOW, dir_fd=self.parent_fd)
        try:
            require(native(os.fstat(fd)) == tuple(expected["native"]), "Restore FD identity changed")
            self._anchors_unchanged()
            require(native(os.stat(Path(name).name, dir_fd=self.parent_fd, follow_symlinks=False))
                    == tuple(expected["native"]), "Restore path identity changed")
            with os.fdopen(fd, "r+b", closefd=False) as stream:
                require(stream.read(AUDIT_BOUNDS["eachDocumentBytes"] + 1) == expected["raw"],
                        "Restore FD bytes differ from preserved producer bytes")
                require(native(os.fstat(fd)) == tuple(expected["native"]), "Restore FD changed during read")
                self._check()
                stream.seek(0)
                stream.write(original["raw"])
                stream.flush()
                os.fsync(fd)
        finally:
            os.close(fd)
        actual = self._read(name)
        require(actual["raw"] == original["raw"]
                and tuple(actual["native"][:6]) == tuple(original["native"][:6]),
                "Exact audit source bytes/identity were not restored")
        self.restored.append(name)
        self._journal("COMPLETED", name, {"original": binding(actual["raw"]), "native": actual["native"]})

    def complete(self):
        self.deadline = time.monotonic() + AUDIT_BOUNDS["eachGuardPhaseSeconds"]
        try:
            require(self._git("rev-parse", "HEAD", maximum_bytes=AUDIT_BOUNDS["headGitObservationBytes"]).decode().strip() == self.profile["revision"],
                    "Audit producer changed HEAD")
            flags = self._flags()
            tracked, staged = self._changes(), self._changes(staged=True)
            self._write("tracked-after.z", tracked)
            self._write("staged-after.z", staged)
            self.generated = self._snapshot("generated")
            restores = qualify_documents(self.before, self.generated, self.profile, tracked, staged)
            self._json("qualified-before-restoration.json", {"revision": self.profile["revision"],
                       "restorationPaths": restores, "generatedOutputsDurablyRetained": True,
                       "sourceFlags": flags, "qualification": "EXACT_RAW_COMMIT_SUBSTITUTIONS_ONLY"})
            for name in restores:
                self._restore(name)
            for name in DOCUMENTS:
                actual = self._read(name)
                require(actual["raw"] == self.before[name]["raw"]
                        and tuple(actual["native"][:6]) == tuple(self.before[name]["native"][:6]),
                        "Final audit source bytes/identity differ")
            require(self._git("rev-parse", "HEAD", maximum_bytes=AUDIT_BOUNDS["headGitObservationBytes"]).decode().strip() == self.profile["revision"]
                    and self._changes() == self._changes(staged=True) == b"",
                    "Full tracked source did not return to the admitted state")
            result = {"status": "EXACT_AUDIT_PROVENANCE_RECONCILED", "revision": self.profile["revision"],
                      "restored": self.restored, "unchanged": [p for p in DOCUMENTS if p not in self.restored],
                      "evidence": str(self.evidence), "allocatedBytes": self._proof_allocated(),
                      "sourceGuard": "UNCHANGED_SOURCE_FUNCTION_STILL_REQUIRED_BEFORE_NATIVE",
                      "timestamps": "ACTUAL_AFTER_TIMES_RETAINED_NOT_RESTORED_OR_FABRICATED"}
            self._json("receipt.json", result)
            return result
        except BaseException as error:
            self._record_failure(error, collect_generated=False)
            raise
        finally:
            self._close()

    def _record_failure(self, original_error, collect_generated):
        errors = []
        if collect_generated:
            try:
                self.generated = self._snapshot("generated")
                self._write("tracked-failure.z", self._changes())
                self._write("staged-failure.z", self._changes(staged=True))
            except BaseException as error:
                errors.append(type(error).__name__ + ": " + str(error)[:2000])
        try:
            self._json("failure.json", {"status": "STOP_NO_AUTOMATIC_REPLAY",
                       "primary": type(original_error).__name__ + ": " + str(original_error)[:2000],
                       "restored": self.restored, "captureErrors": errors,
                       "producerBytes": "Only successfully retained original files are evidence",
                       "originalFailureRemainsPrimary": True})
        except BaseException:
            # The surrounding owned route retains its original primary failure.
            pass

    def failed(self, original_error):
        """Best-effort evidence only after a failed producer; never restore."""
        try:
            self.deadline = time.monotonic() + AUDIT_BOUNDS["eachGuardPhaseSeconds"]
            self._record_failure(original_error, collect_generated=True)
        except BaseException:
            pass
        finally:
            self._close()

    def _close(self):
        if self.closed:
            return
        self.closed = True
        descriptors = [self.journal_fd, self.proof_fd, *self.proof_fds.values(),
                       *(item[1] for item in self.anchors)]
        for fd in descriptors:
            if fd is not None:
                try:
                    os.close(fd)
                except OSError:
                    pass
