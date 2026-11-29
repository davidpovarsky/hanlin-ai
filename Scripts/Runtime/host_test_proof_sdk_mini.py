#!/usr/bin/env python3
"""Fresh composed-source Host191, lifecycle7 and relocated CLI1 proof.

This separate caller retains the original proof readers and never admits a
historical Host179 reuse marker. The original host_test_proof.py stays unchanged.
"""
from pathlib import Path
import argparse
import hashlib
import io
import json
import os
import re
import shlex
import shutil
import subprocess
import sys
import tempfile
import zipfile

from runtime_host_archive import canonical_name

ROOT = Path(__file__).resolve().parents[2]
HOST = "AI_HLY/Downstream/RuntimeCore/Node/Host"
DIRECTORIES = (HOST, "AI_HLYTests/Fixtures/RuntimeNetworkFixtures.bundle")
FILES = (
    "Scripts/MiniApps/miniapp.mjs", "Scripts/MiniApps/native-presentations.d.ts",
    "Scripts/MiniApps/system-surfaces/package.json", "docs/miniapp-sdk/SYSTEM_SURFACE_ACTIONS.md",
    "Scripts/MiniApps/assistant-tools.d.ts", "Scripts/MiniApps/assistant-tools.schema.json",
    "Scripts/Runtime/HostGrammarTools/package.json", "Scripts/Runtime/HostGrammarTools/package-lock.json",
    "Scripts/Runtime/generate-yarn-unicode-patch.mjs", "Scripts/Runtime/generate-yarn-multiline-patch.mjs",
    "Scripts/Runtime/runtime_host_archive.py",
)
ORIGINAL_PREPARER_SHA = "af0fda26d53a6b72b495a73e104835af176dccfc39cda2d5bcfffa3f7a04cbd6"
ORIGINAL_WORKFLOW_SHA = "d64bebc3670cebe69642881e4c3d20bf2aaedd1bfa7de83a5afd28faa3132f56"
DOCUMENTATION_DRIFT = {
    "docs/miniapp-sdk/README.md", "docs/miniapp-sdk/source-inventory.json",
    "docs/miniapp-sdk/extension-reachability.json", "docs/miniapp-sdk/extension-reachability.md",
}
CONTRACT = "docs/ci/HOST_TEST_PROOF_SDK_MINI_191.md"
CLI_CASE = "the real CLI archives and revalidates retained source, diagnostics and output identity"


def digest(data):
    return hashlib.sha256(data).hexdigest()


def identity(value):
    return digest(json.dumps(value, sort_keys=True, separators=(",", ":")).encode())


def evidence():
    return Path(os.environ["SPLIT_EVIDENCE"]).resolve()


def output(*argv, root=None):
    return subprocess.check_output(argv, cwd=root or ROOT, text=True).strip()


def inside(name, root=None):
    root = root or ROOT
    relative = Path(name)
    if relative.is_absolute() or ".." in relative.parts:
        raise ValueError("Proof path leaves its repository")
    path = root / relative
    if not path.resolve().is_relative_to(root.resolve()):
        raise ValueError("Proof path resolves outside its repository")
    return path


def record(path):
    path = Path(path)
    return {"path": path.relative_to(ROOT).as_posix(), "bytes": path.stat().st_size,
            "sha256": digest(path.read_bytes())}


def checked(item):
    path = inside(item["path"])
    if path.is_symlink() or not path.is_file():
        raise ValueError("Missing regular proof file: " + item["path"])
    data = path.read_bytes()
    if len(data) != item["bytes"] or digest(data) != item["sha256"]:
        raise ValueError("Proof file changed: " + item["path"])
    return data


def write(path, value):
    path.parent.mkdir(parents=True, exist_ok=True)
    temporary = path.with_name(path.name + ".tmp")
    temporary.write_text(json.dumps(value, indent=2) + "\n")
    temporary.replace(path)


def validators():
    return [record(Path(__file__)), record(ROOT / CONTRACT)]


def unit_path(name):
    return name in FILES or any(name.startswith(directory + "/") for directory in DIRECTORIES)


def source_inputs(revision=None, *, materialized=False):
    revision = revision or output("git", "rev-parse", "HEAD")
    raw = subprocess.check_output(["git", "ls-tree", "-rz", revision, "--", *DIRECTORIES, *FILES], cwd=ROOT)
    entries = []
    for entry in raw.split(b"\0"):
        if not entry:
            continue
        metadata, name = entry.split(b"\t", 1)
        mode, kind, oid = metadata.split()
        name = name.decode()
        inside(name)
        if kind != b"blob" or mode not in (b"100644", b"100755") or not unit_path(name):
            raise ValueError("Unexpected Host test input: " + name)
        entries.append((name, oid))
    if not set(FILES).issubset(name for name, _ in entries) or any(
            not any(name.startswith(prefix + "/") for name, _ in entries) for prefix in DIRECTORIES):
        raise ValueError("Host test input closure is incomplete")
    data = subprocess.check_output(["git", "cat-file", "--batch"], cwd=ROOT,
                                   input=b"".join(oid + b"\n" for _, oid in entries))
    stream = io.BytesIO(data)
    result = {}
    for name, oid in entries:
        header = stream.readline().split()
        if len(header) != 3 or header[:2] != [oid, b"blob"]:
            raise ValueError("Invalid Host input blob")
        blob = stream.read(int(header[2]))
        if stream.read(1) != b"\n":
            raise ValueError("Truncated Host input blob")
        if materialized:
            path = inside(name)
            if path.is_symlink() or not path.is_file() or path.read_bytes() != blob:
                raise ValueError("Current Host test input differs from Git: " + name)
        result[name] = {"bytes": len(blob), "sha256": digest(blob)}
    if stream.read():
        raise ValueError("Unexpected Host input bytes")
    if materialized and output("git", "ls-files", "--others", "--exclude-standard", "--", HOST):
        raise ValueError("Untracked Host inputs require fresh tests")
    return result


def current_binding():
    inputs = source_inputs(materialized=True)
    return {"sourceCommit": output("git", "rev-parse", "HEAD"),
            "sourceTree": output("git", "rev-parse", "HEAD^{tree}"),
            "runID": os.environ["GITHUB_RUN_ID"], "runAttempt": os.environ["GITHUB_RUN_ATTEMPT"],
            "sourceInputs": inputs, "inputSHA256": identity(inputs)}


def runtime():
    if os.environ.get("HANLIN_RUN_LONG_JOBS") != "1" or os.environ.get("HANLIN_AUTHORING_TYPESCRIPT"):
        raise ValueError("Original long-job/default-TypeScript execution environment is required")
    return {"platform": " ".join((output("sw_vers") + "\n" + output("uname", "-m") + "\n"
                                  + output("xcodebuild", "-version")).split()),
            "node": json.loads(output("node", "-p", "JSON.stringify({versions:process.versions,platform:process.platform,arch:process.arch})")),
            "pythonPath": shutil.which("python3"), "pythonVersion": output("python3", "--version"),
            "longJobs": True}


def summary(raw, expected=None):
    keys = ("tests", "suites", "pass", "fail", "cancelled", "skipped", "todo")
    pairs = re.findall(r"(?m)^ℹ (tests|suites|pass|fail|cancelled|skipped|todo) (\d+)\s*$", raw)
    if len(pairs) != len(keys) or len({key for key, _ in pairs}) != len(keys):
        raise ValueError("Missing or ambiguous actual test summary")
    value = {key: int(number) for key, number in pairs}
    names = re.findall(r"(?m)^✔ (.*?) \([0-9.]+ms\)\s*$", raw)
    if (value["tests"] < 1 or value["tests"] != value["pass"] or value["suites"] != 0
            or any(value[key] for key in ("fail", "cancelled", "skipped", "todo"))
            or len(names) != value["tests"] or len(set(names)) != len(names)
            or (expected is not None and value["tests"] != expected)):
        raise ValueError("Actual Host test cases did not all pass with the required count")
    return {"counts": value, "cases": names}


def host_summary(raw):
    marker = "> node --test Tests/*.test.mjs\n"
    if raw.count(marker) != 1:
        raise ValueError("Missing unique original npm-test invocation")
    return summary(raw.split(marker, 1)[1], 191)


def same_runtime(preflight, producer, actual):
    if (not " ".join(preflight.split()).startswith(actual["platform"] + " ")
            or producer["node"] != actual["node"] or producer["longJobs"] is not True
            or actual["node"]["platform"] != "darwin" or actual["node"]["arch"] != "arm64"
            or actual["node"]["versions"]["node"] != "24.5.0"
            or actual["pythonPath"] + "\n" + actual["pythonVersion"] + "\n" not in preflight):
        raise ValueError("Original Mac/Node/Python toolchain or environment changed")


def zip_payload(packed):
    result = {}
    seen = set()
    for entry in packed.infolist():
        if entry.is_dir():
            continue
        name = canonical_name(entry.filename)
        if name in seen:
            raise ValueError("Duplicate Host archive member")
        seen.add(name)
        if name.startswith("MiniAppSDK/"):
            continue
        with packed.open(entry) as stream:
            result[name] = {"bytes": entry.file_size, "sha256": hashlib.file_digest(stream, "sha256").hexdigest()}
    return result


def disk_payload(root):
    result = {}
    for directory, directories, names in os.walk(root):
        if Path(directory) == root:
            directories[:] = [name for name in directories if name not in ("Tests", "MiniAppSDK")]
        for name in names:
            path = Path(directory) / name
            # Match the original packager's find -type f, including hidden files.
            if path.is_file() and not path.is_symlink():
                result[path.relative_to(root).as_posix()] = {"bytes": path.stat().st_size,
                                                          "sha256": digest(path.read_bytes())}
    return result


def same_sdk(original, current):
    for key in set(original) | set(current):
        if key not in ("sourceInputs", "inputSHA256", "files") and original.get(key) != current.get(key):
            raise ValueError("SDK upstream/compiler/engine contract changed: " + key)
    def files(value):
        result = {row["path"]: {"bytes": row["bytes"], "sha256": row["sha256"]} for row in value["files"]}
        if len(result) != len(value["files"]):
            raise ValueError("Duplicate SDK payload record")
        return result
    old, new = files(original), files(current)
    if old.keys() != new.keys() or any(old[name] != new[name] for name in old if name not in DOCUMENTATION_DRIFT):
        raise ValueError("SDK original upstream/type/JavaScript payload changed")


def restore(run_id):
    repository = os.environ["GITHUB_REPOSITORY"]
    if not re.fullmatch(r"[1-9][0-9]*", run_id):
        raise ValueError("Invalid origin run")
    def api(path):
        return json.loads(output("gh", "api", "repos/" + repository + path))
    run = api("/actions/runs/" + run_id)
    if (run["status"] != "completed" or run["head_repository"]["full_name"] != repository
            or run["path"] != ".github/workflows/validate-app-split.yml"):
        raise ValueError("Origin must be the completed original same-repository workflow")
    jobs = [job for job in api("/actions/runs/" + run_id + "/jobs?per_page=100")["jobs"]
            if job["name"] == "miniapps" or job["name"].endswith("/ miniapps")]
    if len(jobs) != 1:
        raise ValueError("Missing unique original Host job")
    job = jobs[0]
    steps = {step["name"]: step["conclusion"] for step in job["steps"]}
    for name in ["Verify actual Mac toolchain, disk and installed simulator tooling",
                 "Reproduce and verify affected package lifecycle on the actual Mac first",
                 "Prepare existing native dependencies and Runtime host"]:
        if steps.get(name) != "success":
            raise ValueError("Original Host phase did not pass: " + name)
    artifacts = [item for item in api("/actions/runs/" + run_id + "/artifacts")["artifacts"]
                 if item["name"] == "app-split-" + run_id and not item["expired"]]
    if len(artifacts) != 1:
        raise ValueError("Missing unique original proof artifact")
    artifact = artifacts[0]
    revision = run["head_sha"]
    if subprocess.run(["git", "cat-file", "-e", revision + "^{commit}"], cwd=ROOT,
                      stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL).returncode:
        subprocess.run(["git", "fetch", "--no-tags", "--depth=1", "origin", revision], cwd=ROOT,
                       stdout=subprocess.PIPE, stderr=subprocess.PIPE, check=True, timeout=120)
    for name, expected in [("Scripts/Runtime/prepare-runtime-host.sh", ORIGINAL_PREPARER_SHA),
                           (".github/workflows/validate-app-split.yml", ORIGINAL_WORKFLOW_SHA)]:
        if digest(subprocess.check_output(["git", "show", revision + ":" + name], cwd=ROOT)) != expected:
            raise ValueError("Original execution contract is not the authenticated 179-case producer")
    binding = current_binding()
    if source_inputs(revision) != binding["sourceInputs"]:
        raise ValueError("Host implementation/tests/fixtures/locks/CLI/type/guide closure changed")
    actual_runtime = runtime()
    raw = {}
    with tempfile.TemporaryDirectory(prefix="hanlin-host179-", dir=os.environ["RUNNER_TEMP"]) as temporary:
        archive = Path(temporary) / "origin.zip"
        with archive.open("wb") as stream:
            subprocess.run(["gh", "api", f"repos/{repository}/actions/artifacts/{artifact['id']}/zip"],
                           cwd=ROOT, stdout=stream, check=True)
        with archive.open("rb") as stream:
            artifact_sha = hashlib.file_digest(stream, "sha256").hexdigest()
        if artifact["size_in_bytes"] != archive.stat().st_size or artifact.get("digest") != "sha256:" + artifact_sha:
            raise ValueError("Original artifact size or checksum mismatch")
        with zipfile.ZipFile(archive) as packed:
            def member(name, limit=20_000_000):
                entries = [entry for entry in packed.infolist() if entry.filename == name]
                if len(entries) != 1 or entries[0].file_size > limit:
                    raise ValueError("Missing, ambiguous or oversized original member: " + name)
                return packed.read(entries[0])
            for name in ["preflight.log", "package-lifecycle.log", "miniapp-cli-relocation.log",
                         "native-dependencies.log", "host-sdk-producer.json", "producer-source.patch", "miniapp-sdk.json"]:
                raw[name] = member("app-split-evidence/" + name)
            raw["host-metadata.json"] = member("runtime-host/host-metadata.json")
            host_bytes = member("runtime-host/RuntimeHostResources.zip", 200_000_000)
            checksum = member("runtime-host/runtime-host.sha256").decode().split()
        producer = json.loads(raw["host-sdk-producer.json"])
        metadata = json.loads(raw["host-metadata.json"])
        if (producer["schemaVersion"] != 1 or producer["status"] != "VERIFIED_HOST_SDK"
                or producer["sourceCommit"] != revision or producer["repository"] != repository
                or str(producer["runID"]) != run_id or str(producer["runAttempt"]) != str(run["run_attempt"])
                or producer["sourceTree"] != output("git", "rev-parse", revision + "^{tree}")):
            raise ValueError("Original producer identity mismatch")
        for key, name in [("hostMetadata", "host-metadata.json"), ("sourcePatch", "producer-source.patch"),
                          ("log", "native-dependencies.log"), ("sdkManifest", "miniapp-sdk.json")]:
            if (producer[key]["bytes"], producer[key]["sha256"]) != (len(raw[name]), digest(raw[name])):
                raise ValueError("Original producer receipt does not bind " + name)
        host_identity = {"bytes": len(host_bytes), "sha256": digest(host_bytes)}
        if (any({key: producer[name][key] for key in host_identity} != host_identity
                for name in ("hostArchive", "shippingHostArchive"))
                or checksum != [host_identity["sha256"], "RuntimeHostResources.zip"]
                or metadata["archiveSha256"] != host_identity["sha256"]
                or metadata["sourceInputsHash"] != producer["hostMetadata"]["sourceInputsHash"]
                or metadata["tests"] != "passed" or metadata["jitlessArchiveSmoke"] != "passed"):
            raise ValueError("Original tested Host archive identity is inconsistent")
        same_runtime(raw["preflight.log"].decode(), producer, actual_runtime)
        results = {"host": host_summary(raw["native-dependencies.log"].decode()),
                   "lifecycle": summary(raw["package-lifecycle.log"].decode(), 7),
                   "relocatedCLI": summary(raw["miniapp-cli-relocation.log"].decode(), 1)}
        if results["relocatedCLI"]["cases"] != [CLI_CASE]:
            raise ValueError("Original relocated CLI case identity changed")
        for line in raw["producer-source.patch"].decode().splitlines():
            if line.startswith("diff --git ") and any(unit_path(name[2:]) or name[2:] in
                    ("Scripts/Runtime/prepare-runtime-host.sh", ".github/workflows/validate-app-split.yml")
                    for name in shlex.split(line)[2:]):
                raise ValueError("Original execution had modified Host test inputs")
        with zipfile.ZipFile(io.BytesIO(host_bytes)) as host:
            if host.read("MiniAppSDK/miniapp-sdk.json") != raw["miniapp-sdk.json"]:
                raise ValueError("Original SDK manifest does not match the actual archive")
            payload = zip_payload(host)
    for name, value in [("origin-run.json", run), ("origin-job.json", job), ("origin-artifact.json", artifact)]:
        raw[name] = (json.dumps(value, indent=2) + "\n").encode()
    destination = evidence() / "host179-origin" / run_id / str(run["run_attempt"])
    if destination.exists():
        raise ValueError("Original Host179 evidence already exists; refusing to replace it")
    destination.mkdir(parents=True)
    for name, data in raw.items():
        (destination / name).write_bytes(data)
    write(destination / "host-payload.json", payload)
    proof = {"schemaVersion": 2, "status": "ELIGIBLE_PENDING_DEPENDENCY_CHECK", "validatorSources": validators(),
             "currentSourceBinding": binding, "runtime": actual_runtime, "results": results,
             "origin": {"repository": repository, "runID": run_id, "runAttempt": str(run["run_attempt"]),
                        "sourceCommit": revision, "sourceTree": producer["sourceTree"], "jobID": job["id"],
                        "workflowConclusion": run["conclusion"], "hostPhaseConclusion": "success",
                        "artifactID": artifact["id"], "artifactBytes": artifact["size_in_bytes"],
                        "artifactSHA256": artifact_sha, "hostArchive": host_identity},
             "raw": {name: record(destination / name) for name in raw},
             "hostPayload": record(destination / "host-payload.json"),
             "boundary": "Only actual original 179+7+1 passes are eligible. Current dependency/SDK comparison is still required. Native acceptance remains separate."}
    path = evidence() / "host179-source-proof.json"
    write(path, proof)
    return {"status": proof["status"], "origin": proof["origin"], "proof": record(path),
            "prerequisitesDeferred": True, "scope": "Host179, lifecycle7 and relocatedCLI1; no foreground/native reuse"}


def validate_source_proof(proof):
    if (proof["schemaVersion"] != 2 or proof["status"] != "ELIGIBLE_PENDING_DEPENDENCY_CHECK"
            or proof["validatorSources"] != validators() or proof["currentSourceBinding"] != current_binding()
            or proof["runtime"] != runtime()):
        raise ValueError("Pending Host179 proof no longer matches the current contract/source/toolchain")
    for item in proof["raw"].values():
        checked(item)
    checked(proof["hostPayload"])
    producer = json.loads(checked(proof["raw"]["host-sdk-producer.json"]))
    metadata = json.loads(checked(proof["raw"]["host-metadata.json"]))
    run = json.loads(checked(proof["raw"]["origin-run.json"]))
    job = json.loads(checked(proof["raw"]["origin-job.json"]))
    artifact = json.loads(checked(proof["raw"]["origin-artifact.json"]))
    origin = proof["origin"]
    if (origin["repository"] != producer["repository"] or origin["repository"] != run["head_repository"]["full_name"]
            or origin["runID"] != str(producer["runID"]) or origin["runID"] != str(run["id"])
            or origin["runAttempt"] != str(producer["runAttempt"]) or origin["runAttempt"] != str(run["run_attempt"])
            or origin["sourceCommit"] != producer["sourceCommit"] or origin["sourceCommit"] != run["head_sha"]
            or origin["sourceTree"] != producer["sourceTree"] or origin["jobID"] != job["id"]
            or origin["workflowConclusion"] != run["conclusion"] or origin["hostPhaseConclusion"] != "success"
            or origin["artifactID"] != artifact["id"] or origin["artifactBytes"] != artifact["size_in_bytes"]
            or "sha256:" + origin["artifactSHA256"] != artifact["digest"]
            or origin["hostArchive"] != {key: producer["hostArchive"][key] for key in ("bytes", "sha256")}
            or origin["hostArchive"]["sha256"] != metadata["archiveSha256"]):
        raise ValueError("Original source/run/attempt/archive identity changed")
    for key, count in [("host", 179), ("lifecycle", 7), ("relocatedCLI", 1)]:
        name = {"host": "native-dependencies.log", "lifecycle": "package-lifecycle.log", "relocatedCLI": "miniapp-cli-relocation.log"}[key]
        raw = checked(proof["raw"][name]).decode()
        parsed = host_summary(raw) if key == "host" else summary(raw, count)
        if proof["results"][key] != parsed:
            raise ValueError("Original actual case result changed")


def run_logged(argv, cwd, path, environment=None):
    with path.open("w") as stream:
        process = subprocess.Popen(argv, cwd=cwd, env=environment, text=True,
                                   stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
        for line in process.stdout:
            stream.write(line)
            print(line, end="", flush=True)
        code = process.wait()
    if code:
        raise subprocess.CalledProcessError(code, argv)
    return path.read_text()


def fresh_prerequisites(work):
    run_logged(["node", "--test", str(work / "Tests/package-lifecycle.test.mjs")], work,
               evidence() / "package-lifecycle.log")
    with tempfile.TemporaryDirectory(prefix="hanlin-cli-preflight.", dir=os.environ["RUNNER_TEMP"]) as temporary:
        root = Path(temporary)
        (root / "Tests").mkdir()
        for name in ("miniapp-authoring.mjs", "miniapp-assistant-tools.mjs"):
            shutil.copy2(work / name, root / name)
        shutil.copy2(work / "Tests/miniapp-authoring.test.mjs", root / "Tests/miniapp-authoring.test.mjs")
        (root / "node_modules").symlink_to(work / "node_modules", target_is_directory=True)
        environment = os.environ.copy()
        environment.pop("HANLIN_AUTHORING_TYPESCRIPT", None)
        environment["HANLIN_MINIAPP_REPOSITORY_ROOT"] = str(ROOT)
        run_logged(["node", "--test", "--test-name-pattern=" + CLI_CASE, "Tests/miniapp-authoring.test.mjs"],
                   root, evidence() / "miniapp-cli-relocation.log", environment)


def run_tests(work):
    if (os.environ.get("HOST_PROOF_MODE") != "host191-composition-v1"
            or os.environ.get("HOST_PREREQUISITES_DEFERRED") == "true"
            or os.environ.get("HOST_PROOF_RUN_ID")):
        raise ValueError("The composed Host requires fresh current tests; historical proof reuse is forbidden")
    path = evidence() / "host179-source-proof.json"
    result = None
    # This signal comes from the completed lookup step, independently of whether
    # its pending JSON or marker is still readable. Never lose deferred commands.
    if os.environ.get("HOST_PREREQUISITES_DEFERRED") == "true":
        try:
            marker = json.loads((evidence() / "host179-prerequisites-deferred.json").read_text())
            if marker["proof"] != record(path):
                raise ValueError("Pending proof no longer matches the lookup receipt")
            proof = json.loads(path.read_text())
            validate_source_proof(proof)
            if disk_payload(work) != json.loads(checked(proof["hostPayload"])):
                raise ValueError("Actual prepared non-SDK dependency/module bytes changed")
            same_sdk(json.loads(checked(proof["raw"]["miniapp-sdk.json"])),
                     json.loads((work / "MiniAppSDK/miniapp-sdk.json").read_text()))
            result = {"status": "REUSED_VERIFIED_PASS", "origin": proof["origin"],
                      "sourceProof": record(path), "results": proof["results"],
                      "executedCurrentHostTests": False}
        except Exception as error:
            write(evidence() / "host179-eligibility.json", {"status": "INVALIDATED", "reason": str(error),
                  "sourceProof": record(path) if path.is_file() else None,
                  "next": "Execute original lifecycle7, relocatedCLI1 and npm tests"})
            # The earlier workflow deferred these two prerequisites. npm test alone
            # does not replace the original explicitly relocated CLI command.
            fresh_prerequisites(work)
    if result is None:
        raw = run_logged(["npm", "test"], work, evidence() / "host-tests-current.log")
        result = {"status": "EXECUTED_PASS", "executedCurrentHostTests": True,
                  "results": {"host": summary(raw, 191),
                              "lifecycle": summary((evidence() / "package-lifecycle.log").read_text(), 7),
                              "relocatedCLI": summary((evidence() / "miniapp-cli-relocation.log").read_text(), 1)},
                  "currentLogs": {name: record(evidence() / name) for name in
                                  ("host-tests-current.log", "package-lifecycle.log", "miniapp-cli-relocation.log")}}
    result.update(schemaVersion=2, cohort="sdk-mini-191-v1", validatorSources=validators(),
                  currentSourceBinding=current_binding(), runtime=runtime())
    write(evidence() / "host-test-evidence.json", result)
    print(json.dumps({"hostTests": result["status"], "count": result["results"]["host"]["counts"]["tests"]}), flush=True)


def verify_metadata(metadata_path):
    metadata = json.loads(metadata_path.read_text())
    item = metadata["hostTestEvidence"]
    result = json.loads(checked(item))
    if (result["schemaVersion"] != 2 or result["validatorSources"] != validators()
            or result["currentSourceBinding"] != current_binding() or result["runtime"] != runtime()
            or result.get("cohort") != "sdk-mini-191-v1"
            or result["status"] != "EXECUTED_PASS"
            or metadata["hostTests"] != result["status"] or metadata["tests"] != "passed"
            or metadata["jitlessArchiveSmoke"] != "passed"):
        raise ValueError("Current Host test provenance is incomplete or stale")
    archive = metadata_path.parent / "RuntimeHostResources.zip"
    with archive.open("rb") as stream:
        if hashlib.file_digest(stream, "sha256").hexdigest() != metadata["archiveSha256"]:
            raise ValueError("Current packed Host archive changed")
    if result["status"] == "REUSED_VERIFIED_PASS":
        proof = json.loads(checked(result["sourceProof"]))
        marker = json.loads((evidence() / "host179-prerequisites-deferred.json").read_text())
        if marker["proof"] != result["sourceProof"]:
            raise ValueError("Final proof is not the authenticated lookup receipt")
        validate_source_proof(proof)
        if result["executedCurrentHostTests"] is not False or result["origin"] != proof["origin"] or result["results"] != proof["results"]:
            raise ValueError("Reused tests lost their original execution identity")
        with zipfile.ZipFile(archive) as packed:
            if zip_payload(packed) != json.loads(checked(proof["hostPayload"])):
                raise ValueError("Current packed non-SDK dependency/module bytes differ")
            same_sdk(json.loads(checked(proof["raw"]["miniapp-sdk.json"])),
                     json.loads(packed.read("MiniAppSDK/miniapp-sdk.json")))
    else:
        if result["executedCurrentHostTests"] is not True:
            raise ValueError("Fresh Host test execution is missing")
        for key, name, count in [("host", "host-tests-current.log", 191),
                                 ("lifecycle", "package-lifecycle.log", 7),
                                 ("relocatedCLI", "miniapp-cli-relocation.log", 1)]:
            if result["results"][key] != summary(checked(result["currentLogs"][name]).decode(), count):
                raise ValueError("Fresh actual test result changed")
    return {"status": result["status"], "evidence": item,
            "currentSourceCommit": result["currentSourceBinding"]["sourceCommit"],
            "currentRunID": result["currentSourceBinding"]["runID"],
            "currentRunAttempt": result["currentSourceBinding"]["runAttempt"],
            "sourceInputSHA256": result["currentSourceBinding"]["inputSHA256"],
            "origin": result.get("origin"), "counts": {key: row["counts"] for key, row in result["results"].items()},
            "packedArchiveValidation": "EXECUTED_PASS", "packedJitless": "EXECUTED_PASS"}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("command", choices=("run-tests", "bind-metadata", "verify-metadata"))
    parser.add_argument("path")
    args = parser.parse_args()
    if args.command == "restore":
        print(json.dumps(restore(args.path)))
    elif args.command == "run-tests":
        run_tests(Path(args.path).resolve())
    elif args.command == "bind-metadata":
        path = Path(args.path)
        metadata = json.loads(path.read_text())
        result = json.loads((evidence() / "host-test-evidence.json").read_text())
        metadata.update(hostTests=result["status"], hostTestEvidence=record(evidence() / "host-test-evidence.json"))
        write(path, metadata)
        verify_metadata(path)
    else:
        print(json.dumps(verify_metadata(Path(args.path))))


if __name__ == "__main__":
    main()
