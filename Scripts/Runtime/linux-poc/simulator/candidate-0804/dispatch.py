#!/usr/bin/env python3
"""Root-dispatched, one-attempt continuation of the unchanged Simulator XCTest.

No action occurs on import. The exact frozen specification, controller revision
and --execute are mandatory. This is an internal fixture dispatcher, not an
engine, dependency manager, source producer or product/release workflow.
"""
import argparse
import datetime
import hashlib
import json
import math
import os
from pathlib import Path
import platform
import re
import shutil
import signal
import stat
import subprocess
import sys
import time
import uuid

GiB = 1024 ** 3
HERE = Path(__file__).resolve().parent
POC_SOURCE = HERE.parent.parent
REPO = POC_SOURCE.parent.parent.parent
REVISION = "12384d711b95fce50da5ec43acba78e3be45c0b6"
UPSTREAM = "https://github.com/swipt-automation/SwiptermKit.git"
UPSTREAM_MANIFEST = "442ebf1c2d2fc5efd9f59ae919dc83bc42a55a7ecca902e125aee6d71557b3bf"
WORKSPACE = "/Users/m1/builds/hanlin-linux-sim-0804-ff770f81-r5"
CHECKS = ["rootfs_hash", "jitless", "rootfs_install", "native_boot", "process_pty_exit", "file_roundtrip",
          "host_mount_boundary", "cancel_process", "suspend_resume", "shutdown", "simulator_poc"]
UUID_RE = re.compile(r"[0-9A-F]{8}(?:-[0-9A-F]{4}){3}-[0-9A-F]{12}")


def require(value, message):
    if not value:
        raise RuntimeError("Simulator0804 gate: " + message)


def utc():
    return datetime.datetime.now(datetime.timezone.utc).isoformat()


def digest(path):
    h = hashlib.sha256()
    with path.open("rb") as stream:
        for block in iter(lambda: stream.read(1024 * 1024), b""):
            h.update(block)
    return h.hexdigest()


def no_duplicate_keys(pairs):
    result = {}
    for key, value in pairs:
        require(key not in result, "duplicate JSON key")
        result[key] = value
    return result


def json_bytes(data):
    return json.loads(data, object_pairs_hook=no_duplicate_keys,
                      parse_constant=lambda value: (_ for _ in ()).throw(ValueError("nonfinite JSON: " + value)))


def regular(path, maximum, exact=None):
    info = path.lstat()
    require(stat.S_ISREG(info.st_mode) and 0 <= info.st_size <= maximum and
            (exact is None or info.st_size == exact), "regular bounded input required: " + str(path))
    return info


def read_json(path, maximum=1024 * 1024):
    regular(path, maximum)
    return json_bytes(path.read_bytes())


def save(path, value):
    path.parent.mkdir(parents=True, exist_ok=True)
    with path.open("x") as stream:
        stream.write(json.dumps(value, ensure_ascii=False, sort_keys=True, indent=2) + "\n")


def within(path, root):
    try:
        path.resolve().relative_to(root.resolve())
        return True
    except ValueError:
        return False


def minimal_env(work):
    # Preserve the real HOME. These are child-process settings, not Git/config
    # writes. No inherited authentication, proxy, signing or GH token variables.
    return {"HOME": os.environ["HOME"], "PATH": "/usr/bin:/bin:/usr/sbin:/sbin",
            "LANG": "en_US.UTF-8", "LC_ALL": "C", "TMPDIR": str(work / "tmp"),
            "XDG_CACHE_HOME": str(work / "xdg-cache"), "XDG_CONFIG_HOME": str(work / "xdg-config"),
            "GIT_CONFIG_NOSYSTEM": "1", "GIT_CONFIG_GLOBAL": "/dev/null", "GIT_TERMINAL_PROMPT": "0",
            "CLANG_MODULE_CACHE_PATH": str(work / "clang-cache"),
            "SWIFTPM_MODULECACHE_OVERRIDE": str(work / "swift-cache")}


def git_read(directory, args, env):
    value = subprocess.run(["/usr/bin/git", "-C", str(directory)] + args,
                           capture_output=True, timeout=10, env=env)
    require(value.returncode == 0, "local Git identity read failed: " + repr(args))
    require(len(value.stdout) <= 1024 * 1024 and len(value.stderr) <= 65536, "Git identity output too large")
    return value.stdout


def validate_source(spec_path, controller, work):
    require(re.fullmatch(r"[0-9a-f]{40}", controller), "full frozen controller commit required")
    spec = read_json(spec_path, 128 * 1024)
    require(spec.get("schema") == 5 and spec.get("purpose") == "root-owned-original-simulator-0804-r5-dispatch" and
            spec.get("workspace") == WORKSPACE and str(work) == WORKSPACE and
            spec.get("packageRevision") == REVISION and spec.get("attempt") == 5,
            "explicit frozen source/workspace/pin/attempt required")
    require(spec.get("limits") == {"campaign_seconds": 650, "active_seconds": 600, "cleanup_seconds": 45,
            "resolver_seconds": 120, "readiness_seconds": 240, "test_seconds": 300,
            "device_probe_seconds": 5,
            "xctest_seconds": 90, "jobs": 2, "workspace_allocated_bytes": 2 * GiB,
            "simulator_allocated_bytes": 2 * GiB, "owned_group_rss_bytes": 4 * GiB,
            "host_free_disk_bytes": 6 * GiB}, "fixed operation limits changed")
    env = minimal_env(work)
    status_lines = git_read(REPO, ["status", "--porcelain", "--untracked-files=all"], env).decode().splitlines()
    require(status_lines in ([], ["?? .storage-pin"]),
            "source is dirty or contains an unexpected untracked module/input")
    inputs = spec.get("sourceFiles")
    require(isinstance(inputs, dict) and len(inputs) == 8 and
            "Scripts/Runtime/linux-poc/simulator/candidate-0804/dispatch.py" in inputs,
            "complete frozen dispatcher/import/fixture source closure required")
    observed = {}
    for name, expected in inputs.items():
        path = REPO / name
        require(not name.startswith("/") and ".." not in Path(name).parts and within(path, REPO), "source path escaped")
        regular(path, 256 * 1024)
        actual = digest(path)
        blob = git_read(REPO, ["show", controller + ":" + name], env)
        require(actual == expected and hashlib.sha256(blob).hexdigest() == expected, "frozen source/Git bytes differ: " + name)
        observed[name] = {"bytes": path.stat().st_size, "sha256": actual}
    spec_rel = str(spec_path.relative_to(REPO))
    require(git_read(REPO, ["show", controller + ":" + spec_rel], env) == spec_path.read_bytes(), "specification is not the frozen Git blob")
    base_path = HERE / "specification.json"
    require(digest(base_path) == spec["preparationSpecificationSHA256"], "historical preparation plan changed")
    base = read_json(base_path)
    require(base["candidate"]["packageRevision"] == REVISION and base["expectedChecks"] == CHECKS and
            base["candidate"]["originalManifestSHA256"] == UPSTREAM_MANIFEST, "original preparation identity changed")
    require(digest(HERE.parent / "Package.swift") == base["baselinePackageManifestSHA256"] and
            digest(HERE.parent / "Package.resolved") == base["baselineResolvedSHA256"], "historical0801 manifest/lock changed")
    # The original preparation and prior receipts stay historical. Both R5 argv
    # lists are explicit and bound to the new workspace, never inherited with
    # prior output paths. No alternate resolver or fallback is selected.
    resolver = ["/usr/bin/xcrun", "swift", "package", "--package-path", WORKSPACE,
                "--scratch-path", str(work / "SourcePackages"),
                "--cache-path", str(work / "PackageCache"),
                "--config-path", str(work / "PackageConfig"),
                "--security-path", str(work / "PackageSecurity"),
                "--manifest-cache", "local", "--skip-update", "--disable-prefetching",
                "--disable-netrc", "--disable-keychain", "--disable-scm-to-registry-transformation",
                "--resolver-fingerprint-checking", "strict", "--enable-signature-validation",
                "--verbose", "-j", "2", "resolve"]
    test = [value.replace(base["workspace"], WORKSPACE) for value in base["commandsNotExecuted"]["test"]]
    require(spec.get("commands") == {"resolve": resolver, "test": test}, "exact R5 resolver/test argv differs")
    require("--disable-sandbox" not in resolver and "/usr/bin/sandbox-exec" not in resolver,
            "original SwiftPM sandbox must remain enabled without an extra outer profile")
    network = spec.get("networkScope", {})
    expected_urls = ["https://github.com/swipt-automation/SwiptermKit/releases/download/binary.b5c4478e10b3/" +
                     item["name"] + ".xcframework.zip" for item in base["artifacts"]]
    require(network.get("sourceRepository") == UPSTREAM and network.get("exactCommit") == REVISION and
            network.get("artifactURLs") == expected_urls and network.get("osEnforcedEndpointAllowlist") is False and
            network.get("skipUpdateIsOfflineEnforcement") is False,
            "declared original-resource network scope differs")
    return spec, base, {"controller_revision": controller,
                        "observed_head": git_read(REPO, ["rev-parse", "HEAD"], env).decode().strip(),
                        "full_status_lines": status_lines, "allowed_untracked_ownership_marker": ".storage-pin",
                        "specification_sha256": digest(spec_path), "source_files": observed}


class Operation:
    def __init__(self, spec, base, source_proof, work, started, started_at):
        self.spec, self.base, self.work = spec, base, work
        self.env = minimal_env(work)
        self.started = started
        self.deadline = self.started + spec["limits"]["active_seconds"]
        self.cancel = None
        self.udid = None
        self.device_path = None
        self.device_name = base["newSimulator"]["namePrefix"] + "-" + uuid.uuid4().hex[:12]
        self.devices_before = set()
        self.device_observation_at = 0.0
        self.state = {"schema": 1, "status": "FAILED", "purpose": spec["purpose"], "started_at": started_at,
                      "source": source_proof, "workspace": str(work), "controller_pid": os.getpid(),
                      "package_revision": REVISION, "attempt": 5, "automatic_retry": False,
                      "physical_device_acceptance": False, "product_acceptance": False,
                      "G0_accepted": False, "G1_accepted": False, "security_clearance": False,
                      "distribution_allowed": False, "network_scope": spec["networkScope"]}
        self.input_copies = []
        self.phase = "preflight"

    def check_time(self):
        require(self.cancel is None, "received " + str(self.cancel))
        require(time.monotonic() < self.deadline, "campaign deadline reached")

    def copy(self, source, destination, expected, maximum, exact=None):
        self.check_time()
        before = regular(source, maximum, exact)
        destination.parent.mkdir(parents=True, exist_ok=True)
        h = hashlib.sha256()
        with source.open("rb") as incoming, destination.open("xb") as outgoing:
            for block in iter(lambda: incoming.read(1024 * 1024), b""):
                self.check_time(); h.update(block); outgoing.write(block)
        after = source.lstat()
        require((before.st_ino, before.st_size, before.st_mtime_ns, before.st_ctime_ns) ==
                (after.st_ino, after.st_size, after.st_mtime_ns, after.st_ctime_ns) and
                h.hexdigest() == expected and digest(destination) == expected, "copied input changed: " + str(source))
        self.input_copies.append({"source": str(source), "target": str(destination), "bytes": before.st_size,
                                  "sha256": expected})

    def command(self, command, stem, seconds=10, cleanup=False, allow_failure=False):
        if not cleanup:
            self.check_time()
            seconds = min(seconds, max(0.1, self.deadline - time.monotonic()))
        else:
            seconds = min(seconds, max(0.1, self.cleanup_deadline - time.monotonic()))
            require(time.monotonic() < self.cleanup_deadline, "bounded cleanup deadline reached")
        require(not (self.work / "receipts" / (stem + ".json")).exists(), "command stem reused")
        started = utc(); clock = time.monotonic(); timed_out = False
        out = self.work / "receipts" / (stem + ".stdout.log")
        err = self.work / "receipts" / (stem + ".stderr.log")
        with out.open("xb") as stdout, err.open("xb") as stderr:
            child = subprocess.Popen(command, cwd=self.work, env=self.env, stdout=stdout, stderr=stderr,
                                     start_new_session=True, close_fds=True)
            try:
                child.wait(timeout=seconds)
            except subprocess.TimeoutExpired:
                timed_out = True
                try: os.killpg(child.pid, signal.SIGKILL)
                except ProcessLookupError: pass
                child.wait(timeout=3)
            except BaseException:
                try: os.killpg(child.pid, signal.SIGKILL)
                except ProcessLookupError: pass
                child.wait(timeout=3)
                raise
        result = {"command": command, "owned_pid": child.pid, "started_at": started, "finished_at": utc(),
                  "seconds": time.monotonic() - clock, "exit": child.returncode, "timed_out": timed_out,
                  "stdout_sha256": digest(out), "stderr_sha256": digest(err)}
        save(self.work / "receipts" / (stem + ".json"), result)
        require(out.stat().st_size <= 8 * 1024 ** 2 and err.stat().st_size <= 8 * 1024 ** 2, "metadata command output bound exceeded")
        if not allow_failure:
            require(child.returncode == 0 and not timed_out, "command failed: " + stem)
        return result, out.read_bytes(), err.read_bytes()

    def cancellation(self):
        if self.cancel: return self.cancel
        if time.monotonic() >= self.deadline: return "campaign_deadline"
        if self.device_path is not None and time.monotonic() >= self.device_observation_at:
            remaining = self.deadline - time.monotonic()
            if remaining <= 0: return "campaign_deadline"
            result = subprocess.run(["/usr/bin/du", "-sk", str(self.device_path)], capture_output=True,
                                    text=True, timeout=min(self.spec["limits"]["device_probe_seconds"], remaining), env=self.env)
            require(result.returncode == 0 and re.match(r"^\d+\s", result.stdout), "owned Simulator allocation unavailable")
            allocated = int(result.stdout.split()[0]) * 1024
            with (self.work / "receipts/owned-device-resources.jsonl").open("a") as stream:
                stream.write(json.dumps({"at": utc(), "udid": self.udid, "allocated_bytes": allocated}) + "\n")
            self.device_observation_at = time.monotonic() + 5
            if allocated > self.spec["limits"]["simulator_allocated_bytes"]:
                self.state["supplemental_stop_reason"] = "owned_simulator_storage_limit"
                return True
            # Do not clear a cancellation or deadline reached during the probe.
            if self.cancel: return self.cancel
            if time.monotonic() >= self.deadline: return "campaign_deadline"
        return None

    def guarded(self, command, stem, seconds):
        self.check_time()
        return self.guard.guarded_invoke(["/usr/bin/nice", "-n", "19"] + command, self.work, self.env,
                    min(seconds, max(0.1, self.deadline - time.monotonic())), stem,
                    limits={"maximum_owned_allocated_bytes": 2 * GiB, "maximum_owned_group_rss_bytes": 4 * GiB,
                            "minimum_host_free_disk_bytes": 6 * GiB}, cancellation_requested=self.cancellation)

    def snapshot_inputs(self, label):
        values = []
        for item in self.input_copies:
            p = Path(item["source"]); regular(p, item["bytes"], item["bytes"])
            sha = digest(p)
            require(sha == item["sha256"], "original donor/source changed: " + str(p))
            values.append(dict(item, actual_source_sha256=sha))
        result = {"at": utc(), "inputs": values, "donor_mutation_requested": False}
        save(self.work / "receipts" / (label + ".json"), result)
        return result

    def verify_fixed_staged(self):
        # The resolver owns its newly copied writable Git cache/state. The
        # consumer, original test and rootfs are fixed workload inputs.
        fixed = [item for item in self.input_copies if not within(Path(item["target"]), self.work / "PackageCache") and
                 not within(Path(item["target"]), self.work / "receipts")]
        for item in fixed:
            path = Path(item["target"])
            regular(path, item["bytes"], item["bytes"])
            require(digest(path) == item["sha256"], "fixed staged input changed: " + str(path))
        for name, expected in self.spec["sourceFiles"].items():
            require(digest(REPO / name) == expected, "frozen controller source changed during operation")
        require(digest(HERE.parent / "Package.swift") == self.base["baselinePackageManifestSHA256"] and
                digest(HERE.parent / "Package.resolved") == self.base["baselineResolvedSHA256"], "historical0801 source changed")
        save(self.work / "receipts/fixed-staged-after.json", {"at": utc(), "verified_fixed_inputs": fixed,
             "controller_source_hashes_unchanged": True, "private_resolver_cache_is_not_declared_immutable": True})

    def stage(self):
        self.phase = "input-staging"
        donor = Path(self.base["originalDonor"]["consumerRoot"])
        for path, expected in [(Path(self.base["originalDonor"]["consumedIdentityReceiptPath"]),
                                self.base["originalDonor"]["consumedIdentityReceiptSHA256"]),
                               (Path(self.base["artifacts"][0]["archivePath"]).parent.parent / "closed-assets.json",
                                self.base["candidate"]["publishedAssetClosureSHA256"])]:
            regular(path, 128 * 1024)
            require(digest(path) == expected, "closed donor/asset receipt changed")
            self.copy(path, self.work / "receipts" / ("inherited-" + path.name), expected, 128 * 1024)
        for relative, expected in [("Package.swift", self.base["candidateManifestSHA256"]),
                ("Tests/SwiptermSimulatorTests/NativeRuntimeSimulatorTests.swift", self.base["baseFixtureSourceSHA256"]),
                ("Tests/SwiptermSimulatorTests/Resources/README.md", self.spec["resourceReadmeSHA256"])]:
            source = HERE / relative if relative == "Package.swift" else HERE.parent / relative
            self.copy(source, self.work / relative, expected, 128 * 1024)
        rootfs = self.base["rootfs"]
        self.copy(Path(rootfs["path"]), self.work / rootfs["futureTargetRelativePath"], rootfs["sha256Inherited"],
                  rootfs["bytesInherited"], rootfs["bytesInherited"])
        for artifact in self.base["artifacts"]:
            url = "https://github.com/swipt-automation/SwiptermKit/releases/download/binary.b5c4478e10b3/" + artifact["name"] + ".xcframework.zip"
            cache_name = re.sub(r"[^A-Za-z0-9]", "_", url)
            self.copy(Path(self.base["originalDonor"]["cacheArtifactsPath"]) / cache_name,
                      self.work / "PackageCache/artifacts" / cache_name, artifact["archiveSHA256Inherited"],
                      artifact["archiveBytesInherited"], artifact["archiveBytesInherited"])
        source_repo = Path(self.base["originalDonor"]["cacheRepositoriesPath"]) / "SwiptermKit-6a01125a"
        require(source_repo.is_dir() and not source_repo.is_symlink(), "original bare cache missing")
        require(digest(source_repo / "config") == self.spec["donorBareConfigurationSHA256"],
                "original bare cache configuration differs")
        require(git_read(source_repo, ["rev-parse", "--is-bare-repository"], self.env).strip() == b"true" and
                git_read(source_repo, ["rev-parse", "--verify", REVISION + "^{commit}"], self.env).decode().strip() == REVISION and
                hashlib.sha256(git_read(source_repo, ["show", REVISION + ":Package.swift"], self.env)).hexdigest() == UPSTREAM_MANIFEST and
                git_read(source_repo, ["config", "--get", "remote.origin.url"], self.env).decode().strip() == UPSTREAM,
                "original bare cache identity differs")
        require(not (source_repo / "objects/info/alternates").exists(), "bare cache has external object alternates")
        files = []; directory_paths = []; total = 0
        for directory, directories, names in os.walk(source_repo, followlinks=False):
            self.check_time()
            current = Path(directory)
            relative = current.relative_to(source_repo)
            require(stat.S_ISDIR(current.lstat().st_mode) and not current.is_symlink() and
                    within(current, source_repo) and len(relative.parts) <= 8,
                    "bare cache directory topology escaped or exceeded its depth bound")
            directory_paths.append(current)
            require(len(directory_paths) <= 1024, "bare cache directory count exceeded")
            for name in directories + names:
                path = Path(directory) / name
                require(not path.is_symlink(), "bare cache symlink is not admitted")
            for name in names:
                path = Path(directory) / name; info = regular(path, 32 * 1024 ** 2)
                require(not name.endswith(".lock"), "bare donor cache has a live lock")
                files.append(path); total += info.st_size
                require(len(files) <= 1024 and total <= 32 * 1024 ** 2, "bare cache copy budget exceeded")
        copied_repo = self.work / "PackageCache/repositories/SwiptermKit-6a01125a"
        require(not copied_repo.exists(), "owned bare cache destination already exists")
        # Preserve validated directories even when they contain no files.
        # Packed bare repositories still carry an empty refs hierarchy.
        for path in sorted(directory_paths, key=lambda value: (len(value.relative_to(source_repo).parts), str(value))):
            self.check_time()
            require(stat.S_ISDIR(path.lstat().st_mode) and not path.is_symlink() and within(path, source_repo),
                    "original bare-cache directory changed before copying")
            target = copied_repo / path.relative_to(source_repo)
            require(within(target, self.work) and not target.exists(), "private directory target escaped or exists")
            target.mkdir(parents=True, exist_ok=False)
        for path in sorted(files):
            self.copy(path, copied_repo / path.relative_to(source_repo),
                      digest(path), 32 * 1024 ** 2)
        expected_directories = sorted(str(path.relative_to(source_repo)) for path in directory_paths)
        actual_directories = []
        for directory, directories, names in os.walk(copied_repo, followlinks=False):
            self.check_time()
            require(all(not (Path(directory) / name).is_symlink() for name in directories + names),
                    "private bare cache unexpectedly contains a symlink")
            actual_directories.append(str(Path(directory).relative_to(copied_repo)))
            require(len(actual_directories) <= 1024, "copied bare cache directory count exceeded")
        require(sorted(actual_directories) == expected_directories, "copied bare-cache directory topology differs")
        save(self.work / "receipts/copied-cache-layout.json", {
            "at": utc(), "source": str(source_repo), "target": str(copied_repo),
            "validated_source_directories": expected_directories,
            "actual_copied_directories": sorted(actual_directories),
            "regular_files_copied": len(files), "regular_file_bytes": total,
            "empty_directories_preserved": True, "file_metadata_equivalence_claimed": False})
        self.snapshot_inputs("inputs-before")
        self.phase = "copied-cache-original-git-admission"
        git = ["/usr/bin/git", "--git-dir=" + str(copied_repo)]
        _, bare, _ = self.command(git + ["rev-parse", "--is-bare-repository"], "copied-cache-bare", 10)
        require(bare.strip() == b"true", "original Git did not accept the copied bare repository")
        _, commit, _ = self.command(git + ["rev-parse", "--verify", REVISION + "^{commit}"], "copied-cache-commit", 10)
        require(commit.decode().strip() == REVISION, "copied repository does not contain the exact original commit")
        _, manifest, _ = self.command(git + ["show", REVISION + ":Package.swift"], "copied-cache-manifest", 10)
        require(hashlib.sha256(manifest).hexdigest() == UPSTREAM_MANIFEST, "copied original package manifest differs")
        save(self.work / "receipts/copied-cache-admission.json", {
            "at": utc(), "repository": str(copied_repo), "bare": True, "commit": REVISION,
            "original_manifest_sha256": UPSTREAM_MANIFEST,
            "original_git_admission_completed_before_resolver": True,
            "source_repository_or_prior_failed_workspaces_modified": False})

    def consumed(self, label):
        lock = self.work / "Package.resolved"
        resolved = read_json(lock, 128 * 1024)
        pins = resolved.get("pins")
        require(resolved.get("version") == 3 and isinstance(pins, list) and len(pins) == 1 and
                pins[0].get("identity") == "swiptermkit" and pins[0].get("kind") == "remoteSourceControl" and
                pins[0].get("location") == UPSTREAM and pins[0].get("state") == {"revision": REVISION} and
                re.fullmatch(r"[0-9a-f]{64}", resolved.get("originHash", "")), "original generated lock identity differs")
        checkout = self.work / "SourcePackages/checkouts/SwiptermKit"
        require(checkout.is_dir() and within(checkout, self.work), "owned exact checkout missing")
        require(git_read(checkout, ["rev-parse", "HEAD"], self.env).decode().strip() == REVISION and
                not git_read(checkout, ["status", "--porcelain"], self.env).strip() and
                digest(checkout / "Package.swift") == UPSTREAM_MANIFEST, "consumed original checkout changed")
        common = Path(git_read(checkout, ["rev-parse", "--git-common-dir"], self.env).decode().strip())
        if not common.is_absolute(): common = checkout / common
        require(within(common, self.work), "consumed checkout uses an external Git common directory")
        origin = git_read(checkout, ["config", "--get", "remote.origin.url"], self.env).decode().strip()
        require(origin == UPSTREAM or (origin.startswith("/") and within(Path(origin), self.work)), "consumed checkout origin aliases another workspace")
        alternates_file = common / "objects/info/alternates"
        alternates = alternates_file.read_text().splitlines() if alternates_file.exists() else []
        for value in alternates:
            path = Path(value)
            if not path.is_absolute(): path = common / "objects" / path
            require(within(path, self.work), "consumed checkout object alternate escaped the private cache")
        state_path = self.work / "SourcePackages/workspace-state.json"
        state = read_json(state_path)
        require(self.base["originalDonor"]["consumerRoot"] not in state_path.read_text(), "workspace-state aliases the donor")
        dependencies = state.get("object", {}).get("dependencies", [])
        require(len(dependencies) == 1 and dependencies[0].get("packageRef", {}).get("identity") == "swiptermkit" and
                dependencies[0].get("state", {}).get("checkoutState", {}) == {"revision": REVISION},
                "workspace dependency identity differs")
        artifacts = state.get("object", {}).get("artifacts", [])
        require(len(artifacts) == 2 and {a.get("targetName") for a in artifacts} == {a["name"] for a in self.base["artifacts"]},
                "actual consumed artifact set differs")
        observed = []
        for expected in self.base["artifacts"]:
            artifact = next(a for a in artifacts if a["targetName"] == expected["name"])
            source = artifact.get("source", {})
            url = "https://github.com/swipt-automation/SwiptermKit/releases/download/binary.b5c4478e10b3/" + expected["name"] + ".xcframework.zip"
            require(source == {"checksum": expected["archiveSHA256Inherited"], "type": "remote", "url": url} and
                    artifact.get("packageRef", {}).get("identity") == "swiptermkit", "artifact provenance differs")
            folder = Path(artifact["path"])
            require(within(folder, self.work / "SourcePackages/artifacts") and folder.name == expected["name"] + ".xcframework",
                    "artifact path escaped owned SourcePackages")
            binary = folder / Path(expected["simulatorMember"]).relative_to(folder.name)
            regular(binary, expected["simulatorMemberBytesInherited"], expected["simulatorMemberBytesInherited"])
            actual = digest(binary)
            require(actual == expected["simulatorMemberSHA256Inherited"], "actual Simulator slice differs")
            observed.append({"target": expected["name"], "path": str(binary), "bytes": binary.stat().st_size, "sha256": actual})
        proof = {"at": utc(), "resolved": resolved, "generated_lock_path": str(lock), "lock_sha256": digest(lock),
                 "workspace_state_sha256": digest(state_path), "package_revision": REVISION,
                 "checkout_origin": origin, "checkout_object_alternates": alternates,
                 "upstream_manifest_sha256": UPSTREAM_MANIFEST, "actual_simulator_slices": observed,
                 "lock_authored_by_dispatcher": False, "source_of_binary_expectations": "closed prior published/donor receipts"}
        save(self.work / "receipts" / (label + ".json"), proof)
        return proof

    def list_devices(self, stem, cleanup=False):
        _, out, _ = self.command(["/usr/bin/xcrun", "simctl", "list", "-j"], stem, 10, cleanup=cleanup)
        return json_bytes(out)

    def select_own(self, inventory):
        runtime = self.base["newSimulator"]["runtimeIdentifierExpectedFromPriorFixture"]
        candidates = [d for d in inventory.get("devices", {}).get(runtime, []) if d.get("name") == self.device_name]
        require(len(candidates) == 1, "new owned Simulator name is missing/ambiguous")
        device = candidates[0]
        require(UUID_RE.fullmatch(device.get("udid", "")) and device["udid"] not in self.devices_before and
                device.get("deviceTypeIdentifier") == self.base["newSimulator"]["deviceTypeExpectedFromPriorFixture"],
                "new Simulator identity is not owned")
        if self.udid is not None: require(device["udid"] == self.udid, "owned Simulator UDID changed")
        return device

    def create_and_boot(self):
        self.phase = "owned-simulator-create"
        before = self.list_devices("simulator-availability")
        model = self.base["newSimulator"]["deviceTypeExpectedFromPriorFixture"]
        runtime = self.base["newSimulator"]["runtimeIdentifierExpectedFromPriorFixture"]
        require(any(r.get("identifier") == runtime and r.get("isAvailable") is True for r in before.get("runtimes", [])) and
                any(d.get("identifier") == model for d in before.get("devicetypes", [])), "exact installed runtime/device type unavailable")
        all_devices = [d for devices in before.get("devices", {}).values() for d in devices]
        require(all(d.get("name") != self.device_name for d in all_devices), "owned new device name already exists")
        self.devices_before = {d["udid"] for d in all_devices}
        save(self.work / "receipts/owned-device-intent.json", {"name": self.device_name, "runtime": runtime,
             "device_type": model, "preexisting_udids": sorted(self.devices_before), "creation_requested_at": utc()})
        self.state["device_creation_requested"] = True
        _, out, _ = self.command(["/usr/bin/xcrun", "simctl", "create", self.device_name, model, runtime], "simulator-create", 20)
        udid = out.decode().strip()
        require(UUID_RE.fullmatch(udid) and udid not in self.devices_before, "create did not return a unique owned UDID")
        self.udid = udid
        device = self.select_own(self.list_devices("simulator-created-identity"))
        require(device.get("state") == "Shutdown" and device.get("isAvailable") is True, "new Simulator not initially available and shut down")
        self.device_path = Path(os.environ["HOME"]) / "Library/Developer/CoreSimulator/Devices" / udid
        require(self.device_path.is_dir() and not self.device_path.is_symlink(), "owned device data path unavailable")
        self.state["owned_device"] = {"udid": udid, "name": self.device_name, "runtime": runtime, "path": str(self.device_path)}
        save(self.work / "receipts/owned-device.json", self.state["owned_device"])
        self.phase = "single-owned-simulator-boot"
        # The original documented -b operation boots once if required and waits
        # for that device only. Never -c, reboot, erase, delete or another target.
        self.guarded(["/usr/bin/xcrun", "simctl", "bootstatus", udid, "-b"], "simulator-readiness", 240)
        require(self.select_own(self.list_devices("simulator-ready-identity")).get("state") == "Booted", "owned Simulator did not reach Booted")

    def validate_results(self):
        self.phase = "xcresult-and-current-input-verification"
        result_path = self.work / "Simulator0804.xcresult"
        _, out, _ = self.command(["/usr/bin/xcrun", "xcresulttool", "get", "test-results", "summary", "--path", str(result_path), "--compact"],
                                 "xcresult-summary", 20)
        summary = json_bytes(out)
        require(summary.get("result") == "Passed" and summary.get("totalTestCount") == summary.get("passedTests") == 1 and
                all(summary.get(k) == 0 for k in ("failedTests", "skippedTests", "expectedFailures")), "one unchanged XCTest did not pass")
        configs = summary.get("devicesAndConfigurations", [])
        require(len(configs) == 1 and configs[0].get("device", {}).get("deviceId") == self.udid and
                configs[0]["device"].get("platform") == "iOS Simulator" and configs[0]["device"].get("architecture") == "arm64", "xcresult does not belong to owned Simulator")
        attachments = self.work / "receipts/attachments"
        require(not attachments.exists(), "attachment export destination already exists")
        self.command(["/usr/bin/xcrun", "xcresulttool", "export", "attachments", "--path", str(result_path), "--output-path", str(attachments)],
                     "xcresult-attachments", 20)
        manifest = read_json(attachments / "manifest.json")
        require(isinstance(manifest, list) and len(manifest) == 1 and
                manifest[0].get("testIdentifier") == "NativeRuntimeSimulatorTests/testOriginalJITlessNativeRuntime()" and
                len(manifest[0].get("attachments", [])) == 1, "original current test attachment is missing/ambiguous")
        attachment = manifest[0]["attachments"][0]
        require(attachment.get("deviceId") == self.udid and attachment.get("isAssociatedWithFailure") is False and
                attachment.get("suggestedHumanReadableName", "").startswith("hanlin-linux-simulator-functional-receipt_"), "attachment device/name/failure differs")
        filename = attachment.get("exportedFileName", "")
        require(re.fullmatch(UUID_RE.pattern + r"\.json", filename), "attachment file is not a bounded basename")
        rows = read_json(attachments / filename)
        require(isinstance(rows, list) and [r.get("check") for r in rows] == CHECKS and
                all(r.get("status") == "passed" and r.get("platform") == "iOS_Simulator_not_physical" for r in rows), "11 current functional rows are incomplete")
        require(rows[0].get("sha256") == self.base["rootfs"]["sha256Inherited"] and rows[1].get("enabled") is False and
                rows[1].get("prepared") is False and rows[3].get("kernel_mode") == "native", "rootfs/JIT/kernel mode changed")
        require(rows[4].get("termination") == "exited(7)" and rows[4].get("output", "").replace("\r\n", "\n") ==
                "SIM_STDOUT\nSIM_STDERR\n6.12.120-swipterm\n" and rows[5].get("bytes") == 29 and
                "SIM_BOUNDARY_OK\n" in rows[6].get("output", "").replace("\r\n", "\n") and
                rows[7].get("termination") == "signaled(SwiptermKit.LinuxSignal(rawValue: 9))", "functional output/exit/file/cancel evidence differs")
        require(all(rows[-1].get(k) is False for k in ("g0_accepted", "g1_accepted", "physical_device_acceptance", "production_integration")), "fixture acceptance scope expanded")
        start, finish = summary.get("startTime"), summary.get("finishTime")
        require(all(type(v) in (int, float) and math.isfinite(v) for v in (start, finish)) and finish >= start,
                "xcresult time interval missing")
        for row in rows:
            at = datetime.datetime.fromisoformat(row["at"].replace("Z", "+00:00")).timestamp()
            require(start - 2 <= at <= finish + 2, "attachment row is outside the current test interval")
            if "seconds" in row:
                require(type(row["seconds"]) in (int, float) and math.isfinite(row["seconds"]) and row["seconds"] >= 0, "invalid functional timing")
        products = self.work / "DerivedData/Build/Products/Debug-iphonesimulator"
        bundle = products / "SwiptermSimulatorTests.xctest"
        binary = bundle / "SwiptermSimulatorTests"
        regular(binary, 128 * 1024 ** 2)
        self.command(["/usr/bin/codesign", "--display", "--verbose=4", str(bundle)], "test-signature-display", 10)
        self.command(["/usr/bin/codesign", "--verify", "--strict", "--verbose=4", str(bundle)], "test-signature-verify", 10)
        _, build, _ = self.command(["/usr/bin/xcrun", "vtool", "-show-build", str(binary)], "test-platform", 10)
        require("platform IOSSIMULATOR" in build.decode(), "built test platform is not IOSSIMULATOR")
        self.state["executed_test"] = {"xcresult": str(result_path), "summary": summary,
                "attachment_sha256": digest(attachments / filename), "rows": rows,
                "binary": str(binary), "binary_bytes": binary.stat().st_size, "binary_sha256": digest(binary),
                "signing_scope": "Simulator test bundle only; actual display/verify retained; no distribution/device signing"}
        self.state["consumed_after_test"] = self.consumed("consumed-after-test")
        require(self.state["consumed_before_test"]["lock_sha256"] == self.state["consumed_after_test"]["lock_sha256"], "generated lock changed during test")
        self.verify_fixed_staged()
        self.snapshot_inputs("inputs-after")

    def cleanup(self):
        self.cleanup_deadline = min(self.started + 649, time.monotonic() + self.spec["limits"]["cleanup_seconds"])
        report = {"started_at": utc(), "errors": [], "owned_udid": self.udid, "other_devices_targeted": False,
                  "delete_erase_or_restart_requested": False, "complete": False}
        try:
            if self.state.get("device_creation_requested"):
                # Even if create timed out after creating its unique name, recover
                # only that absent-before identity for cleanup, never a test retry.
                inventory = self.list_devices("cleanup-owned-device-before", cleanup=True)
                matches = [d for devices in inventory.get("devices", {}).values() for d in devices if d.get("name") == self.device_name]
                if not matches and self.udid is None:
                    report["create_did_not_leave_owned_device"] = True
                else:
                    device = self.select_own(inventory)
                    self.udid = device["udid"]; report["owned_udid"] = self.udid
                    if device.get("state") != "Shutdown":
                        self.command(["/usr/bin/xcrun", "simctl", "shutdown", self.udid], "cleanup-owned-device-shutdown", 20, cleanup=True)
                    after = self.select_own(self.list_devices("cleanup-owned-device-after", cleanup=True))
                    require(after.get("state") == "Shutdown", "owned Simulator shutdown not verified")
                    report["final_owned_device_state"] = "Shutdown"
                    own_path = Path(os.environ["HOME"]) / "Library/Developer/CoreSimulator/Devices" / self.udid
                    require(own_path.is_dir() and not own_path.is_symlink(), "final owned device path unavailable")
                    _, allocation, _ = self.command(["/usr/bin/du", "-sk", str(own_path)],
                                                  "cleanup-owned-device-storage", 3, cleanup=True)
                    require(re.match(rb"^\d+\s", allocation), "final owned Simulator allocation unavailable")
                    allocated = int(allocation.split()[0]) * 1024
                    report["final_owned_device_allocated_bytes"] = allocated
                    require(allocated <= self.spec["limits"]["simulator_allocated_bytes"],
                            "final owned Simulator storage limit exceeded")
            else:
                report["device_creation_attempted"] = False
            table = self.guard.processes(timeout=3)
            observed = {}
            for path in (self.work / "receipts").glob("*-resource-summary.json"):
                value = read_json(path, 2 * 1024 ** 2)
                for identity in ([value.get("owned_identity")] + list(value.get("known_descendants", {}).values())):
                    if identity: observed[(identity["pid"], identity["started"])] = identity
            remaining = [item for item in observed.values() if item["pid"] in table and table[item["pid"]]["started"] == item["started"]]
            report["observed_owned_identities"] = list(observed.values()); report["remaining_matching_identities"] = remaining
            require(not remaining, "owned process identities remain after shared guard cleanup")
            report["complete"] = True
        except BaseException as error:
            report["errors"].append(type(error).__name__ + ": " + str(error))
        report["finished_at"] = utc()
        save(self.work / "receipts/cleanup.json", report)
        if not report["complete"]:
            self.state["status"] = "FAILED"; self.state["cleanup_failed"] = True
        self.state["cleanup"] = report

    def run(self):
        require(platform.system() == "Darwin" and platform.machine() == "arm64", "Apple Silicon macOS required")
        require(not self.work.exists() and self.work.resolve() == self.work, "fresh exact owned workspace required")
        require(shutil.disk_usage(self.work.parent).free >= 10 * GiB, "2 GiB workspace + 2 GiB device + 6 GiB reserve unavailable")
        sys.dont_write_bytecode = True
        sys.path.insert(0, str(POC_SOURCE))
        import vmm_driver
        self.guard = vmm_driver
        pressure = self.guard.memory_pressure()
        require(pressure["free_percent"] >= 40, "measured memory reserve does not fit this operation")
        self.work.mkdir()
        for name in ("receipts", "tmp", "xdg-cache", "xdg-config", "PackageCache", "PackageConfig", "PackageSecurity", "DerivedData"):
            (self.work / name).mkdir()
        save(self.work / ".storage-pin", {"owner": "/root", "purpose": self.spec["purpose"], "conversation_id": "conv-ff770f81be75451e8b0afb40f1d7e7da"})
        save(self.work / "receipts/source-identity.json", self.state["source"])
        save(self.work / "receipts/dispatch-plan.json", self.spec)
        save(self.work / "receipts/preflight-memory.json", pressure)
        save(self.work / "receipts/minimal-environment.json", self.env)
        previous = {number: signal.getsignal(number) for number in (signal.SIGTERM, signal.SIGINT)}
        for number in previous:
            signal.signal(number, lambda number, frame: setattr(self, "cancel", "SIGTERM"))
        try:
            self.command(["/usr/sbin/sysctl", "vm.swapusage"], "preflight-swap", 5)
            self.command(["/usr/bin/vm_stat"], "preflight-vm-stat", 5)
            self.command(["/usr/bin/uptime"], "preflight-load-observation", 5)
            self.command(["/usr/bin/xcodebuild", "-version"], "preflight-xcode-version", 10)
            self.command(["/usr/bin/xcrun", "swift", "--version"], "preflight-swift-version", 10)
            _, sdk, _ = self.command(["/usr/bin/xcrun", "--sdk", "iphonesimulator", "--show-sdk-version"], "preflight-simulator-sdk", 10)
            require(sdk.decode().strip() == "27.0", "the frozen fixture expects the installed iOS Simulator27.0 SDK")
            self.stage()
            self.phase = "original-swiftpm-resolver-local-manifest-cache"
            resolver = self.spec["commands"]["resolve"]
            require(not (self.work / "Package.resolved").exists() and not (self.work / "SourcePackages").exists(), "resolver output was preseeded")
            require(all(not any((self.work / name).iterdir()) for name in ("PackageConfig", "PackageSecurity")),
                    "private resolver configuration/security directory was preseeded")
            save(self.work / "receipts/resolver-policy.json", {
                "at": utc(), "original_swiftpm_sandbox_disabled": False, "extra_outer_seatbelt_applied": False,
                "manifest_cache_mode": "local", "package_config_and_security_initially_empty": True,
                "netrc_enabled": False, "keychain_enabled_for_swiftpm_resolver": False,
                "package_resolved_preseeded": False, "network_scope": self.spec["networkScope"],
                "later_xcode_incidental_manifest_diagnostics_claimed_private": False})
            self.state["resolver"] = self.guarded(resolver, "original-resolver", 120)
            self.state["consumed_before_test"] = self.consumed("consumed-before-test")
            self.create_and_boot()
            self.phase = "single-unchanged-xctest"
            test = [value.replace("{OWNED_NEW_UDID}", self.udid) for value in self.spec["commands"]["test"]]
            self.state["test"] = self.guarded(test, "original-xctest", 300)
            self.validate_results()
            self.state["status"] = "EXECUTED_PASS"
        except BaseException as error:
            self.state.update(failed_phase=self.phase, error=type(error).__name__ + ": " + str(error))
            # Retain a later independent input observation after failure, without
            # filling or rewriting the historical success-path inputs-after.
            try:
                if self.input_copies and time.monotonic() < self.deadline:
                    self.snapshot_inputs("inputs-after-failure")
            except BaseException as input_error:
                self.state["input_closeout_error"] = type(input_error).__name__ + ": " + str(input_error)
        finally:
            try:
                try:
                    self.cleanup()
                except BaseException as error:
                    self.state.update(status="FAILED", cleanup_failed=True,
                                      cleanup_closeout_error=type(error).__name__ + ": " + str(error))
                self.guard.record_final_storage(self.work, self.state, allocation_key="workspace_allocated_bytes")
                allocated, free = self.state["workspace_allocated_bytes"], self.state["free_disk_bytes"]
                if (allocated is not None and allocated > 2 * GiB) or (free is not None and free < 6 * GiB):
                    self.state.update(status="FAILED", final_storage_reserve_exceeded=True)
                # A cancellation received during final hashing or device/process
                # cleanup cannot be turned into a successful operation. Do not
                # raise here: the cleanup and its retained outcome must survive.
                if self.cancel is not None:
                    self.state.update(status="FAILED", final_cancellation_received=self.cancel)
                self.state.update(finished_at=utc(), duration_seconds=time.monotonic() - self.started)
                save(self.work / "receipts/summary.json", self.state)
            finally:
                for number, handler in previous.items(): signal.signal(number, handler)
        print(json.dumps({key: self.state[key] for key in ("status", "started_at", "finished_at", "duration_seconds")}, indent=2))
        return 0 if self.state["status"] == "EXECUTED_PASS" else 1


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--spec", required=True, type=Path)
    parser.add_argument("--controller-revision", required=True)
    parser.add_argument("--workspace", required=True, type=Path)
    parser.add_argument("--execute", action="store_true", required=True)
    args = parser.parse_args()
    started, started_at = time.monotonic(), utc()
    work = args.workspace.absolute()
    spec, base, proof = validate_source(args.spec.absolute(), args.controller_revision, work)
    return Operation(spec, base, proof, work, started, started_at).run()


if __name__ == "__main__":
    raise SystemExit(main())
