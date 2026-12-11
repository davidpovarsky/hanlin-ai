#!/usr/bin/env python3
"""Receipts for the original upstream producers; never promotes a product dependency."""

import argparse
import base64
from datetime import datetime, timezone
import gzip
import hashlib
import importlib.util
import io
import json
import os
from pathlib import Path, PurePosixPath
import platform
import re
import shutil
import stat
import subprocess
import tarfile
import zipfile

SOURCE = "05619decd1b7af167232d589cbd9081931d2ad51"
DEFAULT_PROFILE = "original-0801"
ACTIVE_PROFILE = DEFAULT_PROFILE
NATIVE_EXECUTOR = "hosted"
KERNEL = "ace7923618bfcac92416d8a06b207040d9b4451b"
GO = "go1.26.8"
E2FS_NAME = "e2fsprogs-1.47.4.tar.xz"
E2FS_URL = "https://cdn.kernel.org/pub/linux/kernel/people/tytso/e2fsprogs/v1.47.4/" + E2FS_NAME
E2FS_SHA = "fd5bf388cbdbe006a3d3b318d983b2948382440acc85a87f1e7d108653e8db0b"
E2FS_BYTES = 7337236
AARCHMRS_NAME = "AARCHMRS_OPENSOURCE_A_profile_FAT-2025-12.tar.gz"
AARCHMRS_URL = "https://developer.arm.com/-/cdn-downloads/permalink/Exploration-Tools-OS-Machine-Readable-Data/AARCHMRS_BSD/" + AARCHMRS_NAME
AARCHMRS_SHA = "4dc5da62a5c856d7b1086b895075f54807f821ea21a333049cb0f40f9479cecc"
AARCHMRS_BYTES = 5371270
AARCHMRS_MEMBERS = 374
AARCHMRS_EXPANDED = 212545729
AARCHMRS_GENERATOR = "be58d641c9c053075a08f484babc4af4542a063745e979b0a790bd9f77be4833"
AARCHMRS_SELECTED = {
    "Instructions.json": {"sizeBytes": 115312065, "sha256": "bedf5f8fc142d6232f15caaa170b9fab996a732db0b04bf4604e91fb10c3244b"},
    "Registers.json": {"sizeBytes": 93461804, "sha256": "fe5d92734031cb61af4c00f63b63d29c6934dbf0091730c03e9c43cdfc7c4baf"},
    "README.md": {"sizeBytes": 1242, "sha256": "514e17170d5f0065386051553bc46d3f246d4616aa9db7e5a63af0d2045b55d1"},
    "docs/notice.html": {"sizeBytes": 3666, "sha256": "226329bc6900d775b5fa9f1a2256354c9aab38f95f551d65a13dfb8360277291"},
}
AARCHMRS_TABLES = ("a64_decode.inc", "a64_passthrough.inc", "a64_passthrough_code.inc",
                   "a64_passthrough_offsets.inc", "a64_sysreg_gen.inc", "a64_leaves.inc")
BOOTSTRAP_MODULE = ("github.com/sagernet/gomobile", "v0.1.13")
BOOTSTRAP_REQUIREMENTS = {"golang.org/x/mod": "v0.27.0", "golang.org/x/sync": "v0.16.0", "golang.org/x/tools": "v0.36.0"}
MAX_FILE = 512 * 1024 * 1024
MAX_JSON = 4 * 1024 * 1024
OUTPUTS = {
    "guest": ("build/initramfs.cpio.gz",),
    "kernel": ("build/vmlinux", "build/asm/host.h", "build/modules.cpio"),
    "native": ("build/LibSwipterm.xcframework.zip", "build/LibSwiptermKernel.xcframework.zip"),
}
PUBLISHED = {
    "build/LibSwipterm.xcframework.zip": "91f4492dbff2e69cf904113f1faf985edcb652dd40eb5be9698a73af2d85757a",
    "build/LibSwiptermKernel.xcframework.zip": "b0006cdbbca9b12d5473579f1f18da75ba8f2befa278281cae2f352b5d0d29c9",
}
PROFILES = {
    "original-0801": {
        "release": "0.2.2026120801",
        "sourceRevision": SOURCE,
        "sourceTree": "2e8e60d143ae66a0cd255762d8d5aa9190b41cca",
        "packageRevision": "3ddefa0506f162e45c7191497f959726c9530334",
        "packageManifestSHA256": "6cbd5ed35a87326bc0005d70b8a988167b377ed3727dbbd22960589b22a3d078",
        "binaryTag": "binary.2efe5362f42b",
        "publishedArchives": dict(PUBLISHED),
    },
    "original-0804": {
        "release": "0.2.2026120804",
        "sourceRevision": "3e36254af48c34214e739f5b5a0c09ae220a49ca",
        "sourceTree": "12ca369dac7053cf02a4e3cf8c4b7869a688b09f",
        "packageRevision": "12384d711b95fce50da5ec43acba78e3be45c0b6",
        "packageManifestSHA256": "442ebf1c2d2fc5efd9f59ae919dc83bc42a55a7ecca902e125aee6d71557b3bf",
        "binaryTag": "binary.b5c4478e10b3",
        "publishedArchives": {
            "build/LibSwipterm.xcframework.zip": "696058db22d4052f45a321d1fd4cdb937f4539b414ef519f2e9b09d4167a61e8",
            "build/LibSwiptermKernel.xcframework.zip": "b257c5e38fc9f3b4650fcdaede7ef918ab527837d01e2dd4d1153e166cec104b",
        },
    },
}
LOCAL_CONTEXT = None
HANLIN_REPOSITORY = "davidpovarsky/hanlin-ai"
SOURCE_REPOSITORY = "swipt-automation/SwiptermKit"
SOURCE_WORKFLOW = ".github/workflows/check-runtime-dependency-updates.yml"
MAX_SOURCE_TAR = 64 * 1024 * 1024
MAX_SOURCE_MEMBERS = 4096


class EvidenceError(ValueError):
    pass


def select_profile(name=DEFAULT_PROFILE, native_executor="hosted"):
    global SOURCE, PUBLISHED, ACTIVE_PROFILE, NATIVE_EXECUTOR
    if name not in PROFILES or native_executor not in ("hosted", "local"):
        raise EvidenceError("Unknown immutable source profile or native executor")
    if LOCAL_CONTEXT is not None:
        raise EvidenceError("Cannot change profiles after local origin authentication")
    ACTIVE_PROFILE, NATIVE_EXECUTOR = name, native_executor
    SOURCE = PROFILES[name]["sourceRevision"]
    PUBLISHED = dict(PROFILES[name]["publishedArchives"])
    return profile_record()


def profile_record():
    # This is an audited comparison target, not proof that any native stage ran.
    return {"name": ACTIVE_PROFILE, **json.loads(json.dumps(PROFILES[ACTIVE_PROFILE])),
            "goVersion": GO, "kernelRevision": KERNEL}


def validate_profile(row):
    if not isinstance(row, dict):
        raise EvidenceError("Source profile receipt must be an object")
    observed = row.get("sourceProfile")
    if observed is None and ACTIVE_PROFILE == DEFAULT_PROFILE:
        # Original 0801 receipts predate profile selection. Their exact source,
        # execution, container and payload checks remain mandatory elsewhere.
        return
    if observed != profile_record():
        raise EvidenceError("Receipt is missing or differs from the exact immutable source profile")


def describe_profile(output):
    receipt = {"schemaVersion": 1, "sourceProfile": profile_record(), "execution": identity(),
               "requestedNativeExecutor": NATIVE_EXECUTOR, "nativeStageStatus": "NOT_RUN",
               "productAcceptance": False, "physicalDeviceAcceptance": False, "distributionAllowed": False,
               "limitation": "Profile selection does not execute or admit a producer. A local continuation needs a separate authenticated local receipt."}
    path = output / "profile-selection.json"
    if path.exists() or path.is_symlink():
        raise EvidenceError("Refusing to replace an existing source profile selection")
    write_json(path, receipt)
    if os.environ.get("GITHUB_OUTPUT"):
        with open(os.environ["GITHUB_OUTPUT"], "a") as destination:
            destination.write("source_revision=" + SOURCE + "\n")
    return receipt


def run(argv, cwd=None, timeout=120):
    return subprocess.check_output(argv, cwd=cwd, text=True, timeout=timeout).strip()


def digest(path, maximum=MAX_FILE):
    path = Path(path)
    info = path.lstat()
    if not stat.S_ISREG(info.st_mode) or info.st_size <= 0 or info.st_size > maximum:
        raise EvidenceError("Expected a nonempty bounded regular file: " + str(path))
    value = hashlib.sha256()
    size = 0
    with path.open("rb") as stream:
        while chunk := stream.read(1024 * 1024):
            size += len(chunk)
            if size > maximum or size > info.st_size:
                raise EvidenceError("File grew while hashing: " + str(path))
            value.update(chunk)
    if size != info.st_size:
        raise EvidenceError("File changed while hashing: " + str(path))
    return {"sizeBytes": size, "sha256": value.hexdigest()}


def write_json(path, value):
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(value, indent=2, sort_keys=True) + "\n")


def read_json(path):
    digest(path, MAX_JSON)
    return json.loads(path.read_text())


def safe_file(root, relative):
    root = root.resolve()
    path = root / relative
    if path.resolve() != path.absolute() or not path.resolve().is_relative_to(root):
        raise EvidenceError("Evidence path contains a symlink or escape: " + relative)
    return path


def copy_file(source, target, maximum=MAX_FILE):
    before = digest(source, maximum)
    target.parent.mkdir(parents=True, exist_ok=True)
    shutil.copyfile(source, target)
    if digest(target, maximum) != before:
        raise EvidenceError("Evidence copy did not preserve bytes")
    return before


def identity():
    if LOCAL_CONTEXT is not None:
        return dict(LOCAL_CONTEXT["execution"])
    keys = ("GITHUB_REPOSITORY", "GITHUB_SHA", "GITHUB_RUN_ID", "GITHUB_RUN_ATTEMPT")
    values = {key: os.environ.get(key, "") for key in keys}
    if values["GITHUB_REPOSITORY"] != "davidpovarsky/hanlin-ai":
        raise EvidenceError("Source POC requires the original Hanlin repository")
    if len(values["GITHUB_SHA"]) != 40 or any(c not in "0123456789abcdef" for c in values["GITHUB_SHA"]):
        raise EvidenceError("Missing immutable workflow source")
    if any(not values[key].isdigit() for key in keys[2:]):
        raise EvidenceError("Missing actual run identity")
    return values


def origin_identity(spec):
    origin = spec["origin"]
    return {"GITHUB_REPOSITORY": origin["repository"], "GITHUB_SHA": origin["headSHA"],
            "GITHUB_RUN_ID": str(origin["runID"]), "GITHUB_RUN_ATTEMPT": str(origin["attempt"])}


def validate_local_spec(spec, source, output):
    # Local execution is explicit and never masquerades as a GitHub Actions job.
    if any(key.startswith("GITHUB_") and value for key, value in os.environ.items()):
        raise EvidenceError("Local continuation cannot run with a GitHub execution environment")
    if (not isinstance(spec, dict) or spec.get("schemaVersion") != 1 or spec.get("sourceRevision") != SOURCE or
            not re.fullmatch(r"hanlin-local-[a-z0-9-]{8,80}", spec.get("localRunID", "")) or
            not re.fullmatch(r"host_[a-z0-9]{8,64}", spec.get("executorID", "")) or
            not re.fullmatch(r"[0-9a-f]{40}", spec.get("controllerRevision", "")) or
            not re.fullmatch(r"[0-9a-f]{64}", spec.get("controllerHelperSHA256", ""))):
        raise EvidenceError("Missing exact local executor, run, source or controller identity")
    validate_profile(spec)
    origin = spec.get("origin", {})
    if (origin.get("repository") != HANLIN_REPOSITORY or origin.get("workflowPath") != SOURCE_WORKFLOW or
            not re.fullmatch(r"[0-9a-f]{40}", origin.get("headSHA", "")) or
            any(type(origin.get(key)) is not int or origin[key] <= 0 for key in ("runID", "attempt", "workflowID"))):
        raise EvidenceError("Invalid original GitHub workflow identity")
    for key in ("source", "output", "inputRoot"):
        path = Path(spec.get(key, ""))
        if not path.is_absolute() or path.absolute() != path.resolve():
            raise EvidenceError("Local continuation paths must be absolute and contain no symlinks")
    if Path(spec["source"]) != source or Path(spec["output"]) != output:
        raise EvidenceError("Local continuation source or evidence directory differs from the frozen specification")
    if set(spec.get("artifacts", {})) != {"guest", "kernel"}:
        raise EvidenceError("Local continuation requires both original Linux artifact containers")
    for item in spec["artifacts"].values():
        if (not isinstance(item, dict) or type(item.get("id")) is not int or item["id"] <= 0 or
                type(item.get("sizeBytes")) is not int or not 0 < item["sizeBytes"] <= MAX_FILE or
                not re.fullmatch(r"[0-9a-f]{64}", item.get("sha256", ""))):
            raise EvidenceError("Invalid frozen artifact container identity")


def validate_origin_api(spec, metadata):
    origin = spec["origin"]
    attempt, jobs, producer = metadata["run"], metadata["jobs"], metadata["source"]
    if (attempt.get("id") != origin["runID"] or attempt.get("run_attempt") != origin["attempt"] or
            attempt.get("head_sha") != origin["headSHA"] or attempt.get("path") != SOURCE_WORKFLOW or
            attempt.get("workflow_id") != origin["workflowID"] or attempt.get("event") != "workflow_dispatch" or
            attempt.get("status") != "completed" or attempt.get("repository", {}).get("full_name") != HANLIN_REPOSITORY):
        raise EvidenceError("GitHub API does not authenticate the frozen workflow run and attempt")
    if (producer.get("sha") != SOURCE or not re.fullmatch(r"[0-9a-f]{40}", producer.get("tree", {}).get("sha", ""))):
        raise EvidenceError("GitHub API does not authenticate the original producer source")
    if not isinstance(jobs.get("jobs"), list) or jobs.get("total_count") != len(jobs["jobs"]) or len(jobs["jobs"]) > 100:
        raise EvidenceError("Incomplete or excessive original GitHub jobs inventory")
    for stage in ("guest", "kernel"):
        name = "Original SwiptermKit " + stage + " source producer"
        selected = [job for job in jobs["jobs"] if job.get("name") == name]
        if (len(selected) != 1 or any(selected[0].get(key) != value for key, value in {
                "status": "completed", "conclusion": "success", "run_id": origin["runID"],
                "run_attempt": origin["attempt"], "head_sha": origin["headSHA"]}.items())):
            raise EvidenceError("Original Linux stage did not succeed in the exact source run: " + stage)
        artifact, expected = metadata[stage], spec["artifacts"][stage]
        observed_run = artifact.get("workflow_run", {})
        if (artifact.get("id") != expected["id"] or artifact.get("name") !=
                f"linux-source-{stage}-{origin['runID']}-{origin['attempt']}" or
                artifact.get("size_in_bytes") != expected["sizeBytes"] or
                artifact.get("digest") != "sha256:" + expected["sha256"] or artifact.get("expired") is not False or
                observed_run.get("id") != origin["runID"] or observed_run.get("head_sha") != origin["headSHA"] or
                observed_run.get("repository_id") != attempt["repository"]["id"] or
                observed_run.get("head_repository_id") != attempt["repository"]["id"]):
            raise EvidenceError("GitHub API artifact origin or immutable container digest mismatch: " + stage)


def zip_member_digest(bundle, name, maximum=MAX_FILE):
    info = bundle.getinfo(name)
    mode = info.external_attr >> 16
    if (info.is_dir() or info.flag_bits & 1 or stat.S_ISLNK(mode) or
            not 0 < info.file_size <= maximum):
        raise EvidenceError("Invalid or oversized original artifact member: " + name)
    value, size = hashlib.sha256(), 0
    with bundle.open(info) as stream:
        while chunk := stream.read(1024 * 1024):
            size += len(chunk)
            if size > info.file_size:
                raise EvidenceError("Original artifact member exceeds its advertised size")
            value.update(chunk)
    if size != info.file_size:
        raise EvidenceError("Truncated original artifact member")
    return {"sizeBytes": size, "sha256": value.hexdigest()}


def verify_source_tar(raw, source):
    tracked = set(run(["git", "ls-files", "-z"], source).split("\0")) - {""}
    # Bound all decompressed bytes before tar parses PAX or directory headers.
    with gzip.GzipFile(fileobj=io.BytesIO(raw)) as stream:
        expanded_tar = stream.read(MAX_SOURCE_TAR + 1)
    if len(expanded_tar) > MAX_SOURCE_TAR:
        raise EvidenceError("Original producer source tar exceeds its total decompressed byte bound")
    seen, expanded, count = set(), 0, 0
    with tarfile.open(fileobj=io.BytesIO(expanded_tar), mode="r:") as archive:
        for member in archive:
            count += 1
            if count > MAX_SOURCE_MEMBERS:
                raise EvidenceError("Original producer source tar exceeds its finite member count")
            name = member.name
            if member.isdir():
                continue
            if name in seen or name not in tracked or not (member.isfile() or member.issym()):
                raise EvidenceError("Original source archive has an unknown, duplicate or unsafe member")
            seen.add(name)
            expanded += member.size
            if expanded > MAX_SOURCE_TAR:
                raise EvidenceError("Original producer source archive exceeds its bounded expansion")
            actual = source / name
            if member.issym():
                if not actual.is_symlink() or os.readlink(actual) != member.linkname:
                    raise EvidenceError("Original source archive symlink differs from the official Git checkout")
            else:
                if actual.is_symlink() or not actual.is_file():
                    raise EvidenceError("Original source archive file differs from the official Git checkout")
                with archive.extractfile(member) as stream:
                    value = hashlib.sha256(stream.read()).hexdigest()
                if actual.stat().st_size != member.size or hashlib.sha256(actual.read_bytes()).hexdigest() != value:
                    raise EvidenceError("Original source archive bytes differ from the official Git checkout")
    if seen != tracked:
        raise EvidenceError("Original source archive omits tracked producer inputs")


def verify_local_untracked(source, pristine):
    # Include ignored paths: extra .go/.c files can otherwise enter the producer.
    paths = [name for name in run(["git", "ls-files", "--others", "-z"], source).split("\0") if name]
    if pristine and paths:
        raise EvidenceError("Initial original source checkout must contain no untracked or ignored files")
    for name in paths:
        path = PurePosixPath(name)
        generated = (name.startswith(("build/", "Frameworks/")) or
                     (path.parts[:2] == ("Tools", "gen_a64") and "__pycache__" in path.parts and path.suffix == ".pyc"))
        if path.is_absolute() or ".." in path.parts or not generated:
            raise EvidenceError("Unexpected untracked producer input outside explicit generated locations: " + name)
    return paths


def authenticate_containers(spec, source):
    root, expected_execution = Path(spec["inputRoot"]), origin_identity(spec)
    result = {}
    for stage in ("guest", "kernel"):
        item = spec["artifacts"][stage]
        container = safe_file(root, stage + "-artifact.zip")
        expected = {key: item[key] for key in ("sizeBytes", "sha256")}
        if digest(container) != expected:
            raise EvidenceError("Original GitHub artifact container digest mismatch: " + stage)
        with zipfile.ZipFile(container) as bundle:
            names = bundle.namelist()
            if (len(names) != len(set(names)) or len(names) > 1024 or
                    sum(member.file_size for member in bundle.infolist()) > MAX_FILE * 2 or
                    any(PurePosixPath(name).is_absolute() or ".." in PurePosixPath(name).parts or
                        str(PurePosixPath(name)) != name.rstrip("/") for name in names)):
                raise EvidenceError("Unsafe or excessive original artifact container inventory")
            for name in ("receipt.json", "preflight.json", "toolchain.log"):
                if zip_member_digest(bundle, name, MAX_JSON) != digest(safe_file(root, stage + "/" + name), MAX_JSON):
                    raise EvidenceError("Extracted original stage evidence differs from authenticated container: " + name)
            receipt = read_json(root / stage / "receipt.json")
            preflight = read_json(root / stage / "preflight.json")
            for row in (receipt, preflight):
                validate_profile(row)
                if (row.get("stage") != stage or row.get("sourceRevision") != SOURCE or
                        row.get("execution") != expected_execution or row.get("goVersion") != GO or
                        row.get("distributionAllowed") is not False):
                    raise EvidenceError("Original Linux receipt has a different source, origin or execution")
            if (receipt.get("status") != "BUILT" or receipt.get("producerOutcome") != "success" or
                    set(receipt.get("outputs", {})) != set(OUTPUTS[stage])):
                raise EvidenceError("Original Linux artifact contains failed or partial producer outputs")
            selected = {}
            for name, expected_output in receipt["outputs"].items():
                actual = zip_member_digest(bundle, "payload/" + name)
                if actual != expected_output or digest(safe_file(root, stage + "/payload/" + name)) != actual:
                    raise EvidenceError("Original Linux output bytes differ from authenticated receipt/container")
                selected[name] = actual
            archive_name = "source/SwiptermKit-" + SOURCE + ".tar.gz"
            archive_hash = zip_member_digest(bundle, archive_name, 16 * 1024 * 1024)
            if archive_hash != receipt.get("sourceArchive") or archive_hash != preflight.get("sourceArchive"):
                raise EvidenceError("Original producer source archive receipt mismatch")
            verify_source_tar(bundle.read(archive_name), source)
            for filename, field in (("go.mod", "goMod"), ("go.sum", "goSum")):
                if digest(source / filename) != receipt.get(field) or receipt.get(field) != preflight.get(field):
                    raise EvidenceError("Original source dependency pins differ from the successful Linux stages")
            result[stage] = {"container": expected, "outputs": selected,
                             "sourceArchive": archive_hash, "receipt": digest(root / stage / "receipt.json", MAX_JSON)}
    return result


def fetch_origin_metadata(spec, destination):
    origin = spec["origin"]
    prefix = f"repos/{HANLIN_REPOSITORY}/actions/runs/{origin['runID']}/attempts/{origin['attempt']}"
    endpoints = {"run": prefix, "jobs": prefix + "/jobs?per_page=100",
                 "source": f"repos/{SOURCE_REPOSITORY}/git/commits/{SOURCE}"}
    endpoints.update({stage: f"repos/{HANLIN_REPOSITORY}/actions/artifacts/{item['id']}"
                      for stage, item in spec["artifacts"].items()})
    metadata = {}
    destination.mkdir(parents=True, exist_ok=False)
    for name, endpoint in endpoints.items():
        target = destination / (name + ".json")
        with target.open("xb") as stdout, (destination / (name + ".stderr")).open("xb") as stderr:
            subprocess.run(["gh", "api", "--hostname", "github.com", endpoint],
                           stdout=stdout, stderr=stderr, timeout=45, check=True)
        metadata[name] = read_json(target)
    return metadata


def configure_local(spec_path, source, output, authenticate=False):
    global LOCAL_CONTEXT
    LOCAL_CONTEXT = None
    spec = read_json(spec_path)
    validate_local_spec(spec, source, output)
    controller = Path(__file__).resolve().parents[2]
    if (run(["git", "rev-parse", "HEAD"], controller) != spec["controllerRevision"] or
            run(["git", "status", "--porcelain", "--untracked-files=no"], controller) or
            digest(Path(__file__), MAX_JSON)["sha256"] != spec["controllerHelperSHA256"]):
        raise EvidenceError("Local evidence controller differs from its frozen clean source")
    if (run(["git", "rev-parse", "HEAD"], source) != SOURCE or
            run(["git", "status", "--porcelain", "--untracked-files=no"], source) or
            run(["git", "remote", "get-url", "origin"], source).removesuffix(".git") !=
            "https://github.com/" + SOURCE_REPOSITORY):
        raise EvidenceError("Local source is not the exact clean official producer checkout")
    generated_paths = verify_local_untracked(source, pristine=authenticate)
    execution = {"kind": "local-native-continuation", "executor": "sentinelx-host",
                 "executorID": spec["executorID"], "localRunID": spec["localRunID"],
                 "controllerRevision": spec["controllerRevision"],
                 "controllerHelperSHA256": spec["controllerHelperSHA256"]}
    destination = output / "local-origin"
    receipt_path = destination / "authentication.json"
    if authenticate:
        metadata = fetch_origin_metadata(spec, destination / "github")
    else:
        metadata = {name: read_json(destination / "github" / (name + ".json"))
                    for name in ("run", "jobs", "source", "guest", "kernel")}
    validate_origin_api(spec, metadata)
    tree = run(["git", "rev-parse", "HEAD^{tree}"], source)
    if tree != metadata["source"]["tree"]["sha"]:
        raise EvidenceError("Local producer Git tree differs from the official API source")
    containers = authenticate_containers(spec, source)
    bound = {"execution": execution, "origin": spec["origin"], "sourceRevision": SOURCE, "sourceTree": tree,
             "sourceProfile": profile_record(),
             "specification": digest(spec_path, MAX_JSON), "containers": containers,
             "apiEvidence": {name: digest(destination / "github" / (name + ".json"), MAX_JSON) for name in metadata}}
    if authenticate:
        if receipt_path.exists():
            raise EvidenceError("Refusing to replace an earlier local authentication receipt")
        write_json(receipt_path, {**bound, "status": "AUTHENTICATED", "authenticatedAt": datetime.now(timezone.utc).isoformat(),
                   "originalWorkflowConclusion": metadata["run"].get("conclusion"),
                   "originalGitHubWorkflowPassed": False, "distributionAllowed": False,
                   "trust": "GitHub HTTPS API digests and exact Git source; no independent signed provenance attestation is claimed"})
    else:
        previous = read_json(receipt_path)
        if previous.get("status") != "AUTHENTICATED" or any(previous.get(key) != value for key, value in bound.items()):
            raise EvidenceError("Frozen local authentication receipt or original inputs changed")
    LOCAL_CONTEXT = {"execution": execution, "originExecution": origin_identity(spec),
                     "inputRoot": Path(spec["inputRoot"]), "authentication": digest(receipt_path, MAX_JSON),
                     "permittedGeneratedPaths": generated_paths}
    return LOCAL_CONTEXT


def source_archive(source, output):
    archive = output / "source" / ("SwiptermKit-" + SOURCE + ".tar.gz")
    archive.parent.mkdir(parents=True, exist_ok=True)
    subprocess.run(["git", "archive", "--format=tar.gz", "--output=" + str(archive), SOURCE],
                   cwd=source, check=True, timeout=120)
    return digest(archive)


def aarchmrs_directory():
    expected = Path(os.environ["XDG_CACHE_HOME"]).resolve().parent / "aarchmrs"
    actual = Path(os.environ.get("AARCHMRS_DIR", ""))
    # Darwin /var is an OS alias of /private/var. Canonicalize the owned job
    # parent while still rejecting a redirected input directory itself.
    if not actual.is_absolute() or actual.is_symlink() or actual.resolve() != expected:
        raise EvidenceError("AARCHMRS_DIR must name the isolated job input directory, without symlinks")
    return expected


def extract_aarchmrs(archive, destination):
    if digest(archive, AARCHMRS_BYTES) != {"sizeBytes": AARCHMRS_BYTES, "sha256": AARCHMRS_SHA}:
        raise EvidenceError("AARCHMRS archive differs from the official producer pin")
    # Never trust the generator's persistent Darwin cache or extract arbitrary tar paths.
    destination.mkdir(parents=True, exist_ok=False)
    seen, selected, total = set(), {}, 0
    with tarfile.open(archive, "r|gz") as bundle:
        for member in bundle:
            name = member.name
            path = PurePosixPath(name)
            if (name in seen or len(seen) >= AARCHMRS_MEMBERS or path.is_absolute() or
                    ".." in path.parts or str(path) != name.rstrip("/") or
                    not (member.isfile() or member.isdir())):
                raise EvidenceError("Invalid, duplicate or excessive AARCHMRS archive member")
            seen.add(name)
            total += member.size if member.isfile() else 0
            if total > AARCHMRS_EXPANDED:
                raise EvidenceError("AARCHMRS expanded input exceeds its audited bound")
            if name not in AARCHMRS_SELECTED:
                continue
            expected = AARCHMRS_SELECTED[name]
            if not member.isfile() or member.size != expected["sizeBytes"]:
                raise EvidenceError("AARCHMRS selected member type or size mismatch: " + name)
            target = safe_file(destination, name)
            target.parent.mkdir(parents=True, exist_ok=True)
            with bundle.extractfile(member) as incoming, target.open("xb") as outgoing:
                remaining = member.size
                while remaining:
                    chunk = incoming.read(min(1024 * 1024, remaining))
                    if not chunk:
                        raise EvidenceError("Truncated AARCHMRS member: " + name)
                    outgoing.write(chunk)
                    remaining -= len(chunk)
            selected[name] = digest(target, expected["sizeBytes"])
            if selected[name] != expected:
                raise EvidenceError("AARCHMRS selected member hash mismatch: " + name)
    if len(seen) != AARCHMRS_MEMBERS or total != AARCHMRS_EXPANDED or set(selected) != set(AARCHMRS_SELECTED):
        raise EvidenceError("AARCHMRS member inventory is incomplete")
    return selected


def prepare_aarchmrs(source, output):
    destination = aarchmrs_directory()
    retained = output / "source/aarchmrs"
    retained.mkdir(parents=True, exist_ok=True)
    generator = digest(source / "Tools/gen_a64/generate.py", MAX_JSON)
    if generator["sha256"] != AARCHMRS_GENERATOR:
        raise EvidenceError("Original AARCHMRS generator identity mismatch")
    archive = retained / AARCHMRS_NAME
    subprocess.run(["curl", "--fail", "--location", "--proto", "=https", "--proto-redir", "=https",
                    "--tlsv1.2", "--max-time", "120", "--max-filesize", str(AARCHMRS_BYTES),
                    "--output", str(archive), AARCHMRS_URL], check=True, timeout=130)
    selected = extract_aarchmrs(archive, destination)
    for name in ("README.md", "docs/notice.html"):
        copy_file(safe_file(destination, name), retained / name, MAX_JSON)
    receipt = {"status": "PREPARED", "url": AARCHMRS_URL, "archive": digest(archive, AARCHMRS_BYTES),
               "generator": generator, "selected": selected, "memberCount": AARCHMRS_MEMBERS,
               "expandedBytes": AARCHMRS_EXPANDED, "override": str(destination),
               "licenseNotice": "docs/notice.html (Arm BSD 3-clause); no file named LICENSE",
               "distributionAllowed": False, "execution": identity()}
    write_json(retained / "preseed.json", receipt)
    return receipt


def retain_aarchmrs_tables(source, output, expected):
    """Retain observed table bytes; this function does not execute the generator."""
    maximum = 64 * 1024 * 1024
    if not isinstance(expected, dict) or not set(expected).issubset(AARCHMRS_TABLES):
        raise EvidenceError("Unexpected generated AARCHMRS table inventory")
    planned = []
    for name, observed in expected.items():
        if (not isinstance(observed, dict) or set(observed) != {"sizeBytes", "sha256"} or
                type(observed["sizeBytes"]) is not int or not 0 < observed["sizeBytes"] <= maximum or
                not isinstance(observed["sha256"], str) or not re.fullmatch(r"[0-9a-f]{64}", observed["sha256"])):
            raise EvidenceError("Invalid generated AARCHMRS table fingerprint")
        original = safe_file(source, "build/generated/" + name)
        relative = "source/aarchmrs/generated/" + name
        target = safe_file(output, relative)
        if digest(original, maximum) != observed:
            raise EvidenceError("Generated AARCHMRS table changed before retention: " + name)
        if target.exists() or target.is_symlink():
            raise EvidenceError("Refusing to replace retained generated table: " + name)
        planned.append((name, original, target, relative, observed))
    retained = {}
    for name, original, target, relative, observed in planned:
        # All observed inputs are checked before copying any; reserve our own
        # destination exclusively, then bind the copy to that original observation.
        target = safe_file(output, relative)
        target.parent.mkdir(parents=True, exist_ok=True)
        with target.open("xb"):
            pass
        if copy_file(original, target, maximum) != observed or digest(target, maximum) != observed:
            raise EvidenceError("Generated AARCHMRS table changed between observation and retention: " + name)
        retained[name] = {"path": relative, **observed}
    return retained


def record_aarchmrs(source, output, require_generated):
    retained = output / "source/aarchmrs"
    prepared = read_json(retained / "preseed.json")
    if prepared.get("execution") != identity() or prepared.get("status") != "PREPARED":
        raise EvidenceError("AARCHMRS preseed identity mismatch")
    if digest(retained / AARCHMRS_NAME, AARCHMRS_BYTES) != {"sizeBytes": AARCHMRS_BYTES, "sha256": AARCHMRS_SHA}:
        raise EvidenceError("Retained AARCHMRS source archive changed")
    for name, expected in AARCHMRS_SELECTED.items():
        if digest(safe_file(aarchmrs_directory(), name), expected["sizeBytes"]) != expected:
            raise EvidenceError("AARCHMRS producer input changed: " + name)
    if digest(source / "Tools/gen_a64/generate.py", MAX_JSON) != prepared["generator"]:
        raise EvidenceError("AARCHMRS producer generator changed")
    receipt = {"status": "NOT_RUN", "generated": {}, "retainedArtifacts": {},
               "preseed": digest(retained / "preseed.json", MAX_JSON),
               "sourceRevision": SOURCE, "execution": identity(), "distributionAllowed": False}
    try:
        for name in AARCHMRS_TABLES:
            path = safe_file(source, "build/generated/" + name)
            if path.exists():
                receipt["generated"][name] = digest(path, 64 * 1024 * 1024)
        if receipt["generated"]:
            receipt["status"] = "PARTIAL"
        receipt["retainedArtifacts"] = retain_aarchmrs_tables(source, output, receipt["generated"])
        if len(receipt["generated"]) == len(AARCHMRS_TABLES):
            receipt["status"] = "RECORDED"
        if require_generated and receipt["status"] != "RECORDED":
            raise EvidenceError("Original generator did not produce all six AARCHMRS tables")
    finally:
        write_json(retained / "generated.json", receipt)
    return receipt


def prepare(stage, source, output):
    output.mkdir(parents=True, exist_ok=True)
    execution = identity()
    actual = run(["git", "rev-parse", "HEAD"], source)
    if actual != SOURCE or run(["git", "status", "--porcelain", "--untracked-files=no"], source):
        raise EvidenceError("Producer source must be the exact clean official binary provenance commit")
    origin = run(["git", "remote", "get-url", "origin"], source)
    if origin.removesuffix(".git") != "https://github.com/swipt-automation/SwiptermKit":
        raise EvidenceError("Unexpected producer origin")
    if run(["go", "env", "GOVERSION"], source) != GO:
        raise EvidenceError("The original producer requires Go 1.26.8 exactly")
    if platform.machine().lower() not in ("arm64", "aarch64"):
        raise EvidenceError("Producer jobs must use native ARM64 runners")
    if platform.system() != ("Darwin" if stage == "native" else "Linux"):
        raise EvidenceError("Wrong platform for the original producer stage")
    receipt = {
        "schemaVersion": 1, "stage": stage, "sourceRevision": SOURCE,
        "sourceProfile": profile_record(),
        "execution": execution, "goVersion": GO, "platform": platform.platform(),
        "sourceArchive": source_archive(source, output),
        "goMod": digest(source / "go.mod"), "goSum": digest(source / "go.sum"),
        "distributionAllowed": False, "productAcceptance": False,
        "physicalDeviceAcceptance": False, "rootfsAdmission": "NOT_RUN",
        "byteReproducibility": "NOT_ESTABLISHED",
        "hostedImage": {key: os.environ.get(key) for key in ("ImageOS", "ImageVersion", "RUNNER_ARCH", "RUNNER_OS")},
        "toolchainReceipt": digest(output / "toolchain.log", MAX_JSON),
        "toolchainLimitation": "Hosted image, apt repositories, compiler and SDK selection are mutable. Actual versions are retained; no hermetic or byte-reproducible build is claimed.",
    }
    selection = output / "profile-selection.json"
    if selection.exists():
        selected = read_json(selection)
        validate_profile(selected)
        if (selected.get("execution") != execution or selected.get("requestedNativeExecutor") != NATIVE_EXECUTOR or
                selected.get("nativeStageStatus") != "NOT_RUN"):
            raise EvidenceError("Workflow source selection or requested executor changed before preparation")
        receipt["profileSelection"] = digest(selection, MAX_JSON)
    elif ACTIVE_PROFILE != DEFAULT_PROFILE and LOCAL_CONTEXT is None:
        raise EvidenceError("Explicit source profile requires its same-run selection before checkout/build")
    if stage != "native":
        receipt["nativeHandoff"] = {"requestedExecutor": NATIVE_EXECUTOR, "status": "NOT_RUN",
                                    "sameRunInputsRequired": True, "localReceiptRequiredForLocalExecution": True}
    if LOCAL_CONTEXT is not None:
        receipt.update(executorKind="local-native-continuation", originExecution=LOCAL_CONTEXT["originExecution"],
                       originAuthentication=LOCAL_CONTEXT["authentication"], hostedImage=None,
                       toolchainLimitation="Local Apple compiler and SDK selection are mutable. Exact observed versions are retained; this is not a hosted GitHub job, hermetic build or byte-reproducibility claim.")
    for name in ("LICENSE", "VMM/deps/zstd/LICENSE", "VMM/deps/xz/COPYING"):
        copy_file(source / name, output / "source" / "notices" / name)
    if stage == "guest":
        archive = Path(os.environ["XDG_CACHE_HOME"]) / "swipterm-guest" / E2FS_NAME
        archive.parent.mkdir(parents=True, exist_ok=True)
        temporary = archive.with_suffix(".download")
        subprocess.run(["curl", "--fail", "--location", "--proto", "=https", "--tlsv1.2",
                        "--max-time", "120", "--max-filesize", str(E2FS_BYTES),
                        "--output", str(temporary), E2FS_URL], check=True, timeout=130)
        if digest(temporary, E2FS_BYTES) != {"sizeBytes": E2FS_BYTES, "sha256": E2FS_SHA}:
            raise EvidenceError("e2fsprogs archive differs from the independently signature-verified pin")
        temporary.replace(archive)
        receipt["e2fsprogs"] = {
            "url": E2FS_URL, **copy_file(archive, output / "source" / E2FS_NAME),
            "verification": "SHA256 matched independently signature-verified archive pin; CI does not claim a new GPG verification",
            "signerPrimaryFingerprint": "3AB057B7E78D945C8C5591FBD36F769BC11804F0",
        }
    elif stage == "native":
        receipt["aarchmrs"] = prepare_aarchmrs(source, output)
    write_json(output / "preflight.json", receipt)
    return receipt


def verify_inputs(source, incoming, output):
    execution = identity()
    expected_origin = LOCAL_CONTEXT["originExecution"] if LOCAL_CONTEXT is not None else execution
    if LOCAL_CONTEXT is not None and incoming != LOCAL_CONTEXT["inputRoot"]:
        raise EvidenceError("Local staging must use the authenticated original artifact directory")
    verified = {}
    pending = []
    # Exactly four same-run inputs; no missing-path upstream release fallback is allowed.
    for stage in ("guest", "kernel"):
        artifact = incoming / stage
        receipt = read_json(safe_file(artifact, "receipt.json"))
        validate_profile(receipt)
        if (not isinstance(receipt, dict) or receipt.get("stage") != stage or
                receipt.get("sourceRevision") != SOURCE or receipt.get("execution") != expected_origin or
                receipt.get("status") != "BUILT" or receipt.get("distributionAllowed") is not False):
            raise EvidenceError("Input artifact is not the expected same-run original source build: " + stage)
        files = receipt.get("outputs")
        if not isinstance(files, dict) or set(files) != set(OUTPUTS[stage]):
            raise EvidenceError("Input artifact does not contain the exact expected output inventory")
        for name in OUTPUTS[stage]:
            original = safe_file(artifact, "payload/" + name)
            expected = files[name]
            if not isinstance(expected, dict) or digest(original) != expected:
                raise EvidenceError("Input artifact hash or size mismatch: " + name)
            target = source / name
            if target.exists() or target.is_symlink():
                raise EvidenceError("Refusing to replace an existing native input: " + name)
            pending.append((name, original, target, expected))
    for name, original, target, expected in pending:
        copied = copy_file(original, target)
        if copied != expected:
            raise EvidenceError("Input artifact changed between authentication and staging: " + name)
        verified[name] = copied
    write_json(output / "verified-inputs.json", {
        "sourceRevision": SOURCE, "execution": execution, "inputs": verified,
        "sourceProfile": profile_record(),
        "publishedReleaseFallbackAllowed": False,
        **({"originExecution": expected_origin, "originAuthentication": LOCAL_CONTEXT["authentication"]}
           if LOCAL_CONTEXT is not None else {}),
    })
    return verified


def sum_pins(text):
    pins = {}
    for line in text.splitlines():
        fields = line.split()
        if len(fields) != 3 or not re.fullmatch(r"h1:[A-Za-z0-9+/]{43}=", fields[2]):
            raise EvidenceError("Malformed original Go checksum entry")
        key = tuple(fields[:2])
        if key in pins and pins[key] != fields[2]:
            raise EvidenceError("Conflicting original Go checksums")
        pins[key] = fields[2]
    return pins


def module_requirements(text):
    if re.search(r"^\s*(replace|exclude)\b", text, re.MULTILINE):
        raise EvidenceError("Unexpected replacement or exclusion in original module graph")
    entries = re.findall(r"^\s*(?:require\s+)?([^\s()]+)\s+(v[^\s]+)(?:\s*//[^\n]*)?$", text, re.MULTILINE)
    if not entries or len(dict(entries)) != len(entries):
        raise EvidenceError("Missing or duplicate original module requirements")
    return dict(entries)


def h1_line(name, content):
    return hashlib.sha256(content).hexdigest().encode() + b"  " + name.encode() + b"\n"


def module_zip_h1(path, module, version):
    # Go 1.26.8 cmd/vendor/golang.org/x/mod/sumdb/dirhash.HashZip/Hash1.
    # Recompute from actual retained bytes, not a possibly stale .ziphash cache.
    result, seen, expanded = hashlib.sha256(), set(), 0
    with zipfile.ZipFile(path) as archive:
        entries = archive.infolist()
        if not entries or len(entries) > 50000:
            raise EvidenceError("Go module archive has an invalid member count")
        for entry in sorted(entries, key=lambda item: item.filename):
            name = entry.filename
            if (name in seen or "\n" in name or "\\" in name or
                    not name.startswith(module + "@" + version + "/") or
                    ".." in PurePosixPath(name).parts or entry.flag_bits & 1 or
                    stat.S_ISLNK(entry.external_attr >> 16)):
                raise EvidenceError("Unsafe or duplicate Go source archive member")
            seen.add(name)
            expanded += entry.file_size
            if expanded > MAX_FILE:
                raise EvidenceError("Go source archive expanded bytes exceed the bounded budget")
            value, size = hashlib.sha256(), 0
            with archive.open(entry) as stream:
                while chunk := stream.read(1024 * 1024):
                    size += len(chunk)
                    if size > entry.file_size:
                        raise EvidenceError("Go source member exceeded its declared size")
                    value.update(chunk)
            if size != entry.file_size:
                raise EvidenceError("Truncated Go source member")
            result.update(value.hexdigest().encode() + b"  " + name.encode() + b"\n")
    return "h1:" + base64.b64encode(result.digest()).decode()


def module_cache_path(module, version):
    if (not re.fullmatch(r"[A-Za-z0-9][A-Za-z0-9._~/-]{0,255}", module) or
            any(part in ("", ".", "..") for part in module.split("/")) or
            not re.fullmatch(r"v[0-9][A-Za-z0-9.+-]{0,127}", version)):
        raise EvidenceError("Invalid pinned Go module identity")
    escape = lambda value: "".join("!" + c.lower() if c.isupper() else c for c in value)
    return "cache/download/" + escape(module) + "/@v/" + escape(version)


def retain_cached_module(module, version, pins, output, directory, index):
    expected, expected_mod = pins[(module, version)], pins[(module, version + "/go.mod")]
    cache = Path(os.environ["GOMODCACHE"])
    prefix = module_cache_path(module, version)
    archive, manifest = safe_file(cache, prefix + ".zip"), safe_file(cache, prefix + ".mod")
    observed, mod_digest = digest(archive), digest(manifest, MAX_JSON)
    if module_zip_h1(archive, module, version) != expected:
        raise EvidenceError("Go source ZIP h1 does not match the authenticated original checksum: " + module)
    mod_sum = "h1:" + base64.b64encode(hashlib.sha256(h1_line("go.mod", manifest.read_bytes())).digest()).decode()
    if mod_sum != expected_mod:
        raise EvidenceError("Go source manifest h1 mismatch: " + module)
    target = output / "source" / directory / (str(index) + "-" + observed["sha256"] + ".zip")
    copy_file(archive, target)
    copy_file(manifest, target.with_suffix(".mod"), MAX_JSON)
    return {"path": module, "version": version, "goSum": expected, "goModSum": expected_mod,
            "archive": str(target.relative_to(output)), "manifest": str(target.with_suffix(".mod").relative_to(output)),
            "manifestDigest": mod_digest, "contentH1Verified": True, **observed}


def assert_module_pins_unchanged(source, output):
    prepared = read_json(output / "preflight.json")
    validate_profile(prepared)
    if (prepared.get("sourceRevision") != SOURCE or prepared.get("execution") != identity() or digest(source / "go.mod") != prepared.get("goMod") or
            digest(source / "go.sum") != prepared.get("goSum") or
            run(["git", "diff", "--", "go.mod", "go.sum"], source)):
        raise EvidenceError("Original Go dependency pins changed during execution")


def retain_modules(source, output):
    modules, errors, seen, total = [], [], set(), 0
    receipt = {"status": "UNAVAILABLE", "execution": identity(), "sourceRevision": SOURCE,
               "sourceProfile": profile_record(),
               "distributionAllowed": False, "errors": errors}
    try:
        assert_module_pins_unchanged(source, output)
        digest(source / "go.sum", MAX_JSON)
        pins = sum_pins((source / "go.sum").read_text())
        expected_modules = set(module_requirements((source / "go.mod").read_text()).items())
        path = output / "go-modules.json"
        digest(path, MAX_JSON)
        raw, decoder = path.read_text(), json.JSONDecoder()
        while raw.strip():
            item, end = decoder.raw_decode(raw.lstrip())
            raw = raw.lstrip()[end:]
            if not isinstance(item, dict) or len(seen) >= 128:
                raise EvidenceError("Incomplete or excessive Go module source inventory")
            key = (item.get("Path"), item.get("Version"))
            if not all(isinstance(value, str) for value in key) or not isinstance(item.get("Zip", ""), str):
                raise EvidenceError("Malformed Go module source identity or archive path")
            if key in seen:
                raise EvidenceError("Duplicate Go module source inventory")
            seen.add(key)
            try:
                if item.get("Error") or item.get("Sum") != pins[key] or item.get("GoModSum") != pins[(key[0], key[1] + "/go.mod")]:
                    raise EvidenceError("Download did not authenticate the original Go checksum: " + str(key))
                expected_path = safe_file(Path(os.environ["GOMODCACHE"]), module_cache_path(*key) + ".zip")
                if Path(item["Zip"]).resolve() != expected_path:
                    raise EvidenceError("Go source ZIP is not the exact isolated cached module")
                total += digest(expected_path)["sizeBytes"]
                if total > 1024 * 1024 * 1024:
                    raise EvidenceError("Go source archives exceed the bounded evidence budget")
                modules.append(retain_cached_module(*key, pins, output, "go-modules", len(modules)))
            except (OSError, KeyError, ValueError, zipfile.BadZipFile) as error:
                errors.append(str(error))
        if not modules:
            errors.append("No authenticated original Go source module was retained")
        if seen != expected_modules:
            errors.append("Go source inventory does not cover the exact original declared module graph")
    except (OSError, KeyError, ValueError, subprocess.SubprocessError) as error:
        errors.append(str(error))
    write_json(output / "source/go-modules.json", modules)
    receipt.update(status="COMPLETE" if modules and not errors else ("PARTIAL" if modules else "UNAVAILABLE"),
                   retainedCount=len(modules), inventory=digest(output / "source/go-modules.json", MAX_JSON))
    write_json(output / "source/go-modules-retention.json", receipt)
    if receipt["status"] != "COMPLETE":
        raise EvidenceError("Go source retention incomplete: " + "; ".join(errors))
    return len(modules)


def parse_tool_build_info(text, tool, pins):
    lines, selected, command, main_seen = text.splitlines(), {}, None, False
    if not lines or not lines[0].endswith(": " + GO):
        raise EvidenceError("Bootstrap tool was not built with the exact original Go toolchain")
    for line in lines[1:]:
        fields = line.split()
        if not fields:
            continue
        if fields[0] == "path" and len(fields) == 2:
            if command is not None:
                raise EvidenceError("Duplicate bootstrap command identity")
            command = fields[1]
        elif fields[0] in ("mod", "dep") and len(fields) == 4:
            key = tuple(fields[1:3])
            if key in selected or pins.get(key) != fields[3]:
                raise EvidenceError("Bootstrap binary dependency identity or checksum mismatch")
            if fields[0] == "mod" and key != BOOTSTRAP_MODULE:
                raise EvidenceError("Unexpected bootstrap tool main module")
            if fields[0] == "mod":
                main_seen = True
            selected[key] = fields[3]
        elif fields[0] != "build":
            raise EvidenceError("Unversioned, replaced or unknown bootstrap build metadata")
    allowed = {BOOTSTRAP_MODULE, *BOOTSTRAP_REQUIREMENTS.items()}
    if command != BOOTSTRAP_MODULE[0] + "/cmd/" + tool or not main_seen or not set(selected) <= allowed:
        raise EvidenceError("Bootstrap tool package or selected dependency graph mismatch")
    return [{"path": key[0], "version": key[1], "goSum": value} for key, value in sorted(selected.items())]


def retain_bootstrap_tools(source, output):
    receipt = {"status": "UNAVAILABLE", "execution": identity(), "sourceRevision": SOURCE,
               "sourceProfile": profile_record(),
               "tools": {}, "modules": [], "errors": [], "distributionAllowed": False,
               "scope": "Actual installed tool build metadata and its original declared module graph; not a target linked-package or license-clearance claim"}
    pins = {}
    try:
        assert_module_pins_unchanged(source, output)
        pins = sum_pins((source / "go.sum").read_text())
        original = retain_cached_module(*BOOTSTRAP_MODULE, pins, output, "go-bootstrap-modules", 0)
        receipt["modules"].append(original)
        prefix = BOOTSTRAP_MODULE[0] + "@" + BOOTSTRAP_MODULE[1] + "/"
        with zipfile.ZipFile(output / original["archive"]) as archive:
            info = archive.getinfo(prefix + "go.sum")
            if info.file_size > MAX_JSON:
                raise EvidenceError("Bootstrap source checksum manifest exceeds the bounded budget")
            bootstrap_pins = sum_pins(archive.read(info).decode())
        # The module ZIP has already matched the original source's go.sum.
        # Its own go.sum, not the engine's newer selected graph, anchors these pins.
        manifest = (output / original["manifest"]).read_text()
        requirements = module_requirements(manifest)
        if requirements != BOOTSTRAP_REQUIREMENTS:
            raise EvidenceError("Pinned bootstrap module requirements drifted")
        pins = {key: value for key, value in pins.items() if key[0] == BOOTSTRAP_MODULE[0]}
        pins.update(bootstrap_pins)
        for module, version in BOOTSTRAP_REQUIREMENTS.items():
            try:
                receipt["modules"].append(retain_cached_module(module, version, pins, output, "go-bootstrap-modules", len(receipt["modules"])))
            except (OSError, KeyError, ValueError, zipfile.BadZipFile) as error:
                receipt["errors"].append(str(error))
    except (OSError, KeyError, ValueError, subprocess.SubprocessError, zipfile.BadZipFile) as error:
        receipt["errors"].append(str(error))
    for tool in ("gomobile", "gobind"):
        try:
            binary = safe_file(Path(os.environ["GOPATH"].split(os.pathsep)[0]), "bin/" + tool)
            observed = digest(binary)
            log = output / "source" / (tool + "-build-info.log")
            log.parent.mkdir(parents=True, exist_ok=True)
            with log.open("wb") as stream:
                subprocess.run(["go", "version", "-m", str(binary)], stdout=stream, stderr=subprocess.STDOUT, check=True, timeout=30)
            raw = digest(log, MAX_JSON)
            item = {"binary": observed, "buildInfo": str(log.relative_to(output)), "buildInfoDigest": raw, "status": "UNVERIFIED"}
            receipt["tools"][tool] = item
            item["selectedModules"] = parse_tool_build_info(log.read_text(), tool, pins)
            if digest(binary) != observed:
                raise EvidenceError("Bootstrap tool changed while reading its build metadata")
            item["status"] = "VERIFIED"
        except (OSError, KeyError, ValueError, subprocess.SubprocessError) as error:
            receipt["errors"].append(tool + ": " + str(error))
    if not receipt["errors"] and len(receipt["tools"]) == 2 and len(receipt["modules"]) == 4:
        receipt["status"] = "COMPLETE"
    elif receipt["tools"] or receipt["modules"]:
        receipt["status"] = "PARTIAL"
    write_json(output / "source/go-bootstrap-tools.json", receipt)
    return receipt


def record(stage, source, output, outcome):
    receipt = read_json(output / "preflight.json")
    receipt.update({"producerCommand": "go run ./internal/cmd/build_" + ("libswipterm" if stage == "native" else stage),
                    "producerOutcome": outcome, "status": "FAILED", "outputs": {}})
    try:
        validate_profile(receipt)
        if (receipt.get("execution") != identity() or receipt.get("sourceRevision") != SOURCE or
                receipt.get("stage") != stage):
            raise EvidenceError("Preflight source identity drift")
        # Retain actual outputs even when later source/notice admission fails.
        # A FAILED receipt remains ineligible for verify_inputs regardless of payloads.
        output_errors = []
        if outcome == "success":
            for name in OUTPUTS[stage]:
                try:
                    receipt["outputs"][name] = copy_file(source / name, output / "payload" / name)
                except (OSError, ValueError) as error:
                    output_errors.append(str(error))
        # Source input retention must survive a later producer failure. The root
        # graph was retained before execution; bootstrap inputs may be partial.
        input_errors = []
        if stage == "native":
            for label, retain in (
                    ("aarchmrsGenerated", lambda: record_aarchmrs(source, output, outcome == "success")),
                    ("bootstrapTools", lambda: retain_bootstrap_tools(source, output))):
                try:
                    receipt[label] = retain()
                    if label == "bootstrapTools" and receipt[label]["status"] != "COMPLETE":
                        input_errors.append("Bootstrap tool sources or build metadata are incomplete")
                except (OSError, KeyError, ValueError, subprocess.SubprocessError) as error:
                    input_errors.append(label + ": " + str(error))
            try:
                assert_module_pins_unchanged(source, output)
                modules = read_json(output / "source/go-modules-retention.json")
                validate_profile(modules)
                if modules.get("status") != "COMPLETE" or modules.get("sourceRevision") != SOURCE or modules.get("execution") != identity():
                    raise EvidenceError("Root module input retention was not completed before producer execution")
                if digest(output / "source/go-modules.json", MAX_JSON) != modules.get("inventory"):
                    raise EvidenceError("Root module source inventory changed after retention")
                receipt["goModuleSourceCount"] = modules["retainedCount"]
                receipt["goModuleRetention"] = digest(output / "source/go-modules-retention.json", MAX_JSON)
            except (OSError, KeyError, ValueError, subprocess.SubprocessError) as error:
                input_errors.append(str(error))
        if output_errors or input_errors:
            receipt.update(outputRetentionErrors=output_errors, inputRetentionErrors=input_errors)
        if outcome != "success":
            raise EvidenceError("Original producer did not succeed: " + outcome)
        if output_errors or input_errors:
            raise EvidenceError("Source build evidence incomplete: " + "; ".join(output_errors + input_errors))
        if stage == "kernel":
            cache = Path(os.environ["XDG_CACHE_HOME"]) / "swipterm-kernel"
            if run(["git", "rev-parse", KERNEL], cache / "linux.git") != KERNEL:
                raise EvidenceError("Kernel source commit mismatch")
            archive = output / "source" / ("swipterm-kernel-" + KERNEL + ".tar.gz")
            subprocess.run(["git", "archive", "--format=tar.gz", "--output=" + str(archive), KERNEL],
                           cwd=cache / "linux.git", check=True, timeout=180)
            receipt["kernelSource"] = {"revision": KERNEL, **digest(archive)}
            for name in ("COPYING", "LICENSES/preferred/GPL-2.0", "LICENSES/exceptions/Linux-syscall-note"):
                copy_file(cache / ("linux-" + KERNEL) / name, output / "source/kernel-notices" / name)
        elif stage == "guest":
            cache = Path(os.environ["XDG_CACHE_HOME"]) / "swipterm-guest"
            if digest(cache / E2FS_NAME, E2FS_BYTES)["sha256"] != E2FS_SHA:
                raise EvidenceError("e2fsprogs source changed during build")
            # The authenticated 1.47.4 tarball has NOTICE and lib/uuid/COPYING,
            # not a top-level COPYING file. Preserve both original notice files.
            receipt["e2fsprogsNotices"] = {
                name: copy_file(cache / "e2fsprogs-1.47.4" / name,
                                output / "source/e2fsprogs-notices" / name)
                for name in ("NOTICE", "lib/uuid/COPYING")
            }
        else:
            inputs = read_json(output / "verified-inputs.json")
            validate_profile(inputs)
            if (inputs.get("sourceRevision") != SOURCE or inputs.get("execution") != identity() or
                    set(inputs.get("inputs", {})) != set(OUTPUTS["guest"] + OUTPUTS["kernel"])):
                raise EvidenceError("Native producer did not receive all four authenticated stage outputs")
            if LOCAL_CONTEXT is not None and (inputs.get("originExecution") != LOCAL_CONTEXT["originExecution"] or
                    inputs.get("originAuthentication") != LOCAL_CONTEXT["authentication"]):
                raise EvidenceError("Local producer origin authentication changed after staging")
            for name, expected in inputs["inputs"].items():
                if digest(source / name) != expected:
                    raise EvidenceError("Native producer input changed: " + name)
        if stage == "native":
            receipt["publishedArchiveEquality"] = {
                name: {"publishedSHA256": expected, "identical": receipt["outputs"][name]["sha256"] == expected}
                for name, expected in PUBLISHED.items()
            }
        receipt["status"] = "BUILT"
        receipt["limitation"] = "Source producer execution only. A hash match is not license, guest, physical-device, or consumer acceptance. Rootfs admission remains NOT_RUN."
    except (OSError, KeyError, ValueError, subprocess.SubprocessError) as error:
        receipt["error"] = str(error)
    write_json(output / "receipt.json", receipt)
    if receipt["status"] != "BUILT":
        raise EvidenceError(receipt.get("error", "Source producer evidence is incomplete"))
    return receipt


def local_consumer_manifest(template, source):
    replacement = '.package(name: "SwiptermKit", path: ' + json.dumps(str(source), ensure_ascii=False) + ')'
    pattern = r'\.package\(\s*url:\s*"https://github\.com/swipt-automation/SwiptermKit\.git",\s*revision:\s*"[a-f0-9]{40}"\s*\)'
    manifest, count = re.subn(pattern, lambda _: replacement, template)
    if count != 1 or 'url:' in manifest or '.package(name: "SwiptermKit", path:' not in manifest:
        raise EvidenceError("Canonical consumer manifest no longer has one auditable upstream dependency")
    return manifest


def rebuilt_frameworks(source, receipt):
    validate_profile(receipt)
    if (receipt.get("stage") != "native" or receipt.get("status") != "BUILT" or
            receipt.get("sourceRevision") != SOURCE or receipt.get("execution") != identity()):
        raise EvidenceError("Functional execution requires this run's successful original source producer")
    if set(receipt.get("outputs", {})) != set(OUTPUTS["native"]):
        raise EvidenceError("Native archive inventory is incomplete")
    result = {}
    for name in ("LibSwipterm", "LibSwiptermKernel"):
        archive_path = "build/" + name + ".xcframework.zip"
        if digest(source / archive_path) != receipt["outputs"][archive_path]:
            raise EvidenceError("Native archive changed before functional execution")
        with zipfile.ZipFile(source / archive_path) as archive:
            for slice_name in ("macos-arm64", "ios-arm64", "ios-arm64-simulator"):
                version = "Versions/A/" if slice_name == "macos-arm64" else ""
                member = name + ".xcframework/" + slice_name + "/" + name + ".framework/" + version + name
                info = archive.getinfo(member)
                if info.file_size <= 0 or info.file_size > MAX_FILE:
                    raise EvidenceError("Unbounded rebuilt framework member")
                value, total = hashlib.sha256(), 0
                with archive.open(info) as stream:
                    while chunk := stream.read(1024 * 1024):
                        total += len(chunk)
                        if total > info.file_size:
                            raise EvidenceError("Rebuilt framework member exceeds its recorded size")
                        value.update(chunk)
                expected = {"sizeBytes": info.file_size, "sha256": value.hexdigest()}
                actual = digest(safe_file(source, "Frameworks/" + member))
                if total != info.file_size or actual != expected:
                    raise EvidenceError("Local framework does not match the newly produced archive: " + member)
                public_binary = source / "Frameworks" / (name + ".xcframework") / slice_name / (name + ".framework") / name
                if public_binary.resolve() != (source / "Frameworks" / member).resolve():
                    raise EvidenceError("Framework linker path does not select the verified binary")
                result[member] = actual
    return result


def validate_functional_checks(rows):
    required = {"jitless", "rootfs", "native_boot", "concurrent_process_barrier", "process_pty_exit",
                "file_roundtrip", "host_mount_boundary", "guest_loopback", "cancel_process",
                "suspend_resume", "shutdown", "poc"}
    if not isinstance(rows, list) or not rows or len(rows) > 100:
        raise EvidenceError("Functional execution produced no complete bounded phase-all checks")
    checks = {}
    for row in rows:
        if not isinstance(row, dict) or not isinstance(row.get("check"), str):
            raise EvidenceError("Malformed functional check")
        name = row["check"]
        if name in checks or row.get("status") != "passed":
            raise EvidenceError("Duplicate or failed functional check: " + name)
        checks[name] = row
    if not required.issubset(checks) or rows[-1]["check"] != "poc":
        raise EvidenceError("Canonical phase-all execution did not finish every required check")
    if checks["jitless"].get("enabled") is not False or checks["jitless"].get("prepared") is not False:
        raise EvidenceError("Rebuilt runtime did not confirm JIT disabled and unprepared")
    if checks["native_boot"].get("kernel_mode") != "native" or checks["native_boot"].get("device_kind") != "macOS_host_not_iOS":
        raise EvidenceError("Functional execution is not the required native macOS POC")
    if checks["concurrent_process_barrier"].get("count") != 8 or checks["concurrent_process_barrier"].get("all_ready_before_release") is not True:
        raise EvidenceError("All eight guest processes did not meet the readiness barrier")
    return checks


def load_canonical_runner(canonical):
    spec = importlib.util.spec_from_file_location("hanlin_canonical_poc", canonical / "run_poc.py")
    runner = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(runner)
    return runner


def retain_executed_binary(binary, retained, expected):
    target = retained / "HanlinLinuxUpstreamPOC"
    observed = copy_file(binary, target, maximum=128 * 1024 * 1024)
    if observed != expected:
        raise EvidenceError("Functional executable changed since its pre-execution fingerprint")
    return {"path": target.name, **observed}


def functional_smoke(source, output, canonical, workspace):
    retained = output / "functional"
    retained.mkdir(parents=True, exist_ok=True)
    summary = {"schemaVersion": 1, "status": "FAILED", "sourceRevision": SOURCE,
               "sourceProfile": profile_record(),
               "execution": identity(), "phase": "all", "requestedJitEnabled": False,
               "distributionAllowed": False, "productAcceptance": False,
               "physicalDeviceAcceptance": False, "performanceAcceptance": False,
               "scope": "source-built macOS host native-kernel POC; no iOS or consumer acceptance"}
    try:
        if platform.system() != "Darwin" or platform.machine() != "arm64":
            raise EvidenceError("Functional execution requires the Apple Silicon source producer")
        producer = read_json(output / "receipt.json")
        summary["sourceBuildStatus"] = producer.get("status")
        summary["linkedFrameworks"] = rebuilt_frameworks(source, producer)
        original_manifest = run(["git", "show", SOURCE + ":Package.swift"], source)
        if (source / "Package.swift").read_text().strip() != original_manifest:
            raise EvidenceError("Original local binary-target manifest changed")
        if 'url:' in original_manifest or any('path: "Frameworks/' + name + '.xcframework"' not in original_manifest for name in ("LibSwipterm", "LibSwiptermKernel")):
            raise EvidenceError("Source package may download a published binary instead of using rebuilt frameworks")
        summary["originalProducerManifest"] = digest(source / "Package.swift")
        if workspace.exists() or workspace.is_symlink():
            raise EvidenceError("Functional workspace must be new; prior evidence is never overwritten")
        workspace = workspace.resolve()
        workspace.mkdir(mode=0o700)
        (workspace / "receipts").mkdir()
        main_relative = Path("Sources/HanlinLinuxUpstreamPOC/main.swift")
        main = canonical / main_relative
        summary["canonicalHarness"] = digest(main, 256 * 1024)
        summary["canonicalRunner"] = digest(canonical / "run_poc.py", 256 * 1024)
        template = (canonical / "Package.swift").read_text()
        (workspace / "Package.swift").write_text(local_consumer_manifest(template, source))
        summary["consumerManifest"] = digest(workspace / "Package.swift")
        copy_file(main, workspace / main_relative, 256 * 1024)
        copy_file(workspace / "Package.swift", retained / "Package.swift")
        copy_file(main, retained / main_relative, 256 * 1024)
        runner = load_canonical_runner(canonical)
        rootfs = workspace / runner.ROOTFS_NAME
        subprocess.run(["curl", "--fail", "--location", "--proto", "=https", "--tlsv1.2",
                        "--max-time", "60", "--max-filesize", str(runner.ROOTFS_BYTES),
                        "--output", str(rootfs), runner.ROOTFS_URL], check=True, timeout=70)
        actual = digest(rootfs, runner.ROOTFS_BYTES)
        expected = {"sha256": runner.ROOTFS_SHA256, "sizeBytes": runner.ROOTFS_BYTES}
        write_json(workspace / "receipts/rootfs.json", {"url": runner.ROOTFS_URL, "expected": expected,
                   "actual": actual, "matches": actual == expected,
                   "signatureCheckOnThisRun": "not_run; independently audited detached-signature receipt is in canonical source evidence"})
        if actual != expected:
            raise EvidenceError("Functional rootfs is not the independently verified canonical Alpine fixture")
        copy_file(rootfs, retained / runner.ROOTFS_NAME, runner.ROOTFS_BYTES)
        fixture = workspace / "host-fixture"
        fixture.mkdir()
        (fixture / "allowed.txt").write_text("HANLIN_ALLOWED_FIXTURE\n")
        (workspace / "outside-fixture.txt").write_text("HANLIN_OUTSIDE_FIXTURE\n")
        (fixture / "escape-link").symlink_to(workspace / "outside-fixture.txt")
        fixture_receipt = {
            "allowed": copy_file(fixture / "allowed.txt", retained / "fixtures/allowed.txt"),
            "outside": copy_file(workspace / "outside-fixture.txt", retained / "fixtures/outside-fixture.txt"),
            "escapeLinkTarget": str(workspace / "outside-fixture.txt"),
            "scope": "only this new private functional workspace",
        }
        write_json(workspace / "receipts/fixtures.json", fixture_receipt)
        environment = dict(os.environ)
        environment.update(CLANG_MODULE_CACHE_PATH=str(workspace / "clang-module-cache"),
                           SWIFTPM_MODULECACHE_OVERRIDE=str(workspace / "swift-module-cache"))
        build = ["xcrun", "swift", "build", "--package-path", str(workspace),
                 "--scratch-path", str(workspace / "build"), "--cache-path", str(workspace / "spm-cache"),
                 "--config-path", str(workspace / "spm-config"), "--security-path", str(workspace / "spm-security"),
                 "-c", "release", "-j", "2" if LOCAL_CONTEXT is not None else "4"]
        summary["swiftBuild"] = runner.invoke(build, workspace, environment, 180, "swift-build")
        discovery = subprocess.run(build + ["--show-bin-path"], cwd=workspace, env=environment,
                                   capture_output=True, text=True, timeout=30, check=True)
        binary = Path(discovery.stdout.strip().splitlines()[-1]) / "HanlinLinuxUpstreamPOC"
        if not binary.resolve().is_relative_to(workspace):
            raise EvidenceError("SwiftPM reported a binary outside the isolated functional workspace")
        summary["linkedBinary"] = digest(binary)
        time_log = workspace / "receipts/runtime-time.log"
        command = ["/usr/bin/time", "-l", "-o", str(time_log), str(binary), str(rootfs),
                   str(workspace / "guest-root"), str(fixture), "all"]
        summary["runtime"] = runner.invoke(command, workspace, environment, 60, "runtime")
        summary["runtimeTimeLog"] = digest(time_log, MAX_JSON)
        log = workspace / "receipts/runtime.stdout.log"
        digest(log, MAX_JSON)
        rows = [json.loads(line) for line in log.read_text().splitlines() if line.strip()]
        checks = validate_functional_checks(rows)
        summary["executedBinary"] = retain_executed_binary(binary, retained, summary["linkedBinary"])
        summary.update(status="PASS", observedJitEnabled=False, checks=rows,
                       canonicalG0=checks["poc"].get("g0"), canonicalG1=checks["poc"].get("g1"),
                       limitation="The canonical generic G1 wording is retained raw. Source build and functional execution are separate receipts; licensing, physical-device and both-consumer acceptance remain incomplete.")
    except (OSError, ValueError, RuntimeError, KeyError, IndexError, subprocess.SubprocessError, zipfile.BadZipFile) as error:
        summary["error"] = str(error)
    finally:
        if (workspace / "receipts").is_dir():
            for path in sorted((workspace / "receipts").iterdir()):
                if path.is_file() and not path.is_symlink():
                    # Empty stderr is valid raw evidence, unlike an empty acceptance receipt.
                    if path.stat().st_size > MAX_JSON:
                        summary.update(status="FAILED", error="Functional raw log exceeds the bounded retention budget")
                        continue
                    shutil.copyfile(path, retained / path.name)
        write_json(retained / "summary.json", summary)
    if summary["status"] != "PASS":
        raise EvidenceError(summary.get("error", "Rebuilt runtime functional checks did not pass"))
    return summary


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("operation", choices=("profile", "authenticate-local", "prepare", "retain-modules", "verify-inputs", "record", "smoke"))
    parser.add_argument("--profile", choices=tuple(PROFILES), default=DEFAULT_PROFILE)
    parser.add_argument("--native-executor", choices=("hosted", "local"), default="hosted",
                        help="Requested workflow route; a local run still requires its explicit authenticated --local-spec")
    parser.add_argument("--stage", choices=tuple(OUTPUTS), required=True)
    parser.add_argument("--source", type=Path, required=True)
    parser.add_argument("--output", type=Path, required=True)
    parser.add_argument("--incoming", type=Path)
    parser.add_argument("--outcome", default="not-run")
    parser.add_argument("--canonical", type=Path, default=Path(__file__).resolve().parent / "linux-poc")
    parser.add_argument("--workspace", type=Path)
    parser.add_argument("--local-spec", type=Path,
                        help="Explicit frozen local continuation specification; never supplies GITHUB_* execution variables")
    args = parser.parse_args()
    source, output = args.source.resolve(), args.output.resolve()
    try:
        select_profile(args.profile, args.native_executor)
        if args.local_spec is not None:
            if args.stage != "native":
                raise EvidenceError("Local continuation supports only the missing Apple native stage")
            configure_local(args.local_spec.absolute(), source, output, args.operation == "authenticate-local")
        if args.operation == "profile":
            if args.local_spec is not None:
                raise EvidenceError("Workflow profile selection cannot reuse a local executor identity")
            describe_profile(output)
        elif args.operation == "authenticate-local":
            if args.local_spec is None:
                raise EvidenceError("Local authentication requires an explicit frozen local specification")
        elif args.operation == "prepare":
            prepare(args.stage, source, output)
        elif args.operation == "retain-modules":
            retain_modules(source, output)
        elif args.operation == "verify-inputs":
            if args.stage != "native" or args.incoming is None:
                raise EvidenceError("Input staging requires the native stage and explicit incoming directory")
            verify_inputs(source, args.incoming.resolve(), output)
        elif args.operation == "smoke":
            if args.stage != "native" or args.workspace is None:
                raise EvidenceError("Functional source smoke requires the native stage and a new explicit workspace")
            functional_smoke(source, output, args.canonical.resolve(), args.workspace.absolute())
        else:
            record(args.stage, source, output, args.outcome)
    except (OSError, ValueError, subprocess.SubprocessError) as error:
        parser.exit(1, str(error) + "\n")


if __name__ == "__main__":
    main()
