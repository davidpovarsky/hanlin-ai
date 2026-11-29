"""Export the exact successfully built producer for original consumer UI tests."""
from pathlib import Path
import hashlib
import json
import os
import plistlib
import stat
import subprocess
import importlib.util
import struct
import shutil

ROOT = Path(__file__).resolve().parents[2]
out = Path(os.environ["SPLIT_EVIDENCE"])


def digest(path):
    result = hashlib.sha256()
    with path.open("rb") as source:
        for data in iter(lambda: source.read(1024 * 1024), b""):
            result.update(data)
    return result.hexdigest()


def inventory(root):
    entries = {}
    for directory, children, files in os.walk(root, followlinks=False):
        for name in sorted(children + files):
            path = Path(directory) / name
            relative = path.relative_to(root).as_posix()
            info = path.lstat()
            if stat.S_ISLNK(info.st_mode):
                target = os.readlink(path)
                resolved = (path.parent / target).resolve()
                if resolved != root.resolve() and root.resolve() not in resolved.parents:
                    raise RuntimeError("The built app contains a link outside its bundle: " + relative)
                entries[relative] = {"kind": "symlink", "target": target}
            elif stat.S_ISDIR(info.st_mode):
                entries[relative] = {"kind": "directory", "mode": stat.S_IMODE(info.st_mode)}
            elif stat.S_ISREG(info.st_mode):
                entries[relative] = {"kind": "file", "sha256": digest(path),
                                     "bytes": info.st_size, "mode": stat.S_IMODE(info.st_mode)}
            else:
                raise RuntimeError("The built app contains an unsupported filesystem entry: " + relative)
    return entries


input_receipt_path = out / "acceptance.json"
if not input_receipt_path.exists():
    raise SystemExit("No native build receipt; producer export not available.")
# The coordinator appends the export outcome to acceptance.json after this
# script returns. Keep the exact build evidence immutable for consumers.
receipt_bytes = input_receipt_path.read_bytes()
receipt = json.loads(receipt_bytes)
receipt_path = out / "producer-build-receipt.json"
try:
    with receipt_path.open("xb") as frozen:
        frozen.write(receipt_bytes)
    receipt_path.chmod(0o444)
except FileExistsError:
    if receipt_path.read_bytes() != receipt_bytes:
        raise SystemExit("The frozen producer build receipt differs from the input receipt.")
paired_origin = None
if os.environ.get("SPLIT_PAIRED_EXPORT_BINDING"):
    # This is an explicit reader for the original paired receipt. Its bytes
    # remain the producer build receipt; no standalone result is synthesized.
    helper_path = ROOT / "Scripts/Runtime/current_preparation_reuse.py"
    module_spec = importlib.util.spec_from_file_location("current_preparation_reuse", helper_path)
    helper = importlib.util.module_from_spec(module_spec)
    module_spec.loader.exec_module(helper)
    paired = helper.paired_export_origin(os.environ["SPLIT_PAIRED_EXPORT_BINDING"])
    commit = paired["sourceCommit"]
    build_log = Path(paired["buildLog"]["path"])
    identity = paired["identity"]
    identity_path = out / "producer-source-identity.json"
    with identity_path.open("x") as stream:
        json.dump(identity, stream, indent=2)
        stream.write("\n")
    paired_origin = paired["origin"]
    build_status = receipt["mini_build"]
    architecture = None  # Qualified from the actual executable below.
    sdk = paired["sdk"]
else:
    if receipt.get("build") != "EXECUTED_PASS":
        raise SystemExit("Producer did not finish its actual app build.")
    commit = subprocess.check_output(["git", "rev-parse", "HEAD"], cwd=ROOT, text=True).strip()
    if receipt.get("sha") != commit:
        raise SystemExit("The current source commit differs from the actual build receipt.")
    build_log = out / "build.log"
    build_events = [json.loads(line) for line in (out / "commands.jsonl").read_text().splitlines()]
    build_event = next((event for event in build_events
                        if event.get("argv") == receipt.get("build_command") and event.get("log") == build_log.name), None)
    if not build_event or build_event.get("exit") != 0 or build_event.get("sha256") != digest(build_log):
        raise SystemExit("The successful original xcodebuild command or original log hash is missing.")
    identity_path = out / "source-identity.json"
    identity = json.loads(identity_path.read_text())
    if identity.get("commit") != commit or digest(identity_path) != receipt.get("source_identity_sha256"):
        raise SystemExit("The recorded pre-build source identity is missing or changed.")
    for relative, expected in identity["tracked_file_sha256"].items():
        source = ROOT / relative
        if not source.is_file() or digest(source) != expected:
            raise SystemExit("A recorded source input changed after the original build: " + relative)
    
    build_status = receipt["build"]
    architecture = receipt["architecture"]
    sdk = receipt.get("runtime", {}).get("version")

app = Path(os.environ["SPLIT_DERIVED_DATA"]) / "Build/Products/Debug-iphonesimulator/HanlinMiniApps.app"
info = plistlib.loads((app / "Info.plist").read_bytes())
if info.get("CFBundleIdentifier") != "com.itorah.hanlinminiapps":
    raise SystemExit("Unexpected producer identity.")
executable_name = info["CFBundleExecutable"]
if Path(executable_name).name != executable_name:
    raise SystemExit("The executable path escapes the app bundle.")
executable = app / executable_name
if paired_origin is not None:
    with executable.open("rb") as binary:
        header = binary.read(32)
    if len(header) != 32 or struct.unpack("<II", header[:8]) != (0xFEEDFACF, 0x0100000C):
        raise SystemExit("The paired producer is not an actual thin ARM64 Mach-O executable.")
    architecture = "arm64"
    paired_origin["executableArchitecture"] = {"kind": "thin-arm64-macho64",
        "headerSHA256": hashlib.sha256(header).hexdigest(), "cpuType": 0x0100000C}
    # Recheck every recorded pre-build input immediately before packaging.
    for relative, expected in identity["tracked_file_sha256"].items():
        source = ROOT / relative
        if not source.is_file() or digest(source) != expected:
            raise SystemExit("A recorded paired compiler input changed: " + relative)
signature = subprocess.run(["codesign", "--verify", "--deep", "--strict", str(app)],
                           stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
(out / "export-codesign.log").write_bytes(signature.stdout)
signature.check_returncode()
app_files = inventory(app)
paired_archive_allowance = None
if paired_origin is not None:
    # A new archive is admitted against the actually built bundle. Keep the
    # original live floor and allow uncompressed data plus ZIP/metadata growth.
    app_bytes = sum(row["bytes"] for row in app_files.values() if row["kind"] == "file")
    paired_archive_allowance = 2 * app_bytes + 64 * 1024**2
    free = shutil.disk_usage(out).free
    if free < 1024**3 + paired_archive_allowance:
        raise SystemExit("The companion archive does not fit the original live floor and owned allowance.")
    paired_origin["archiveAdmission"] = {
        "observedFreeBytes": free, "liveFloorBytes": 1024**3,
        "builtBundleRegularBytes": app_bytes, "maximumArchiveBytes": paired_archive_allowance}
archive = out / "HanlinMiniApps-simulator.zip"
subprocess.run(["ditto", "-c", "-k", "--keepParent", str(app), str(archive)], check=True)
if paired_origin is not None:
    if archive.stat().st_size > paired_archive_allowance or shutil.disk_usage(out).free < 1024**3:
        raise SystemExit("The companion archive exceeded its owned allowance or original live floor.")
    if inventory(app) != app_files:
        raise SystemExit("The actual built companion changed during archive export.")

origin = os.environ.get("SPLIT_EXECUTION_ORIGIN", "github-actions" if os.environ.get("GITHUB_ACTIONS") == "true" else "local-mac")
if origin not in {"local-mac", "github-actions"}:
    raise SystemExit("Unknown producer execution origin.")
run_id = None
if origin == "github-actions":
    run_id = os.environ["GITHUB_RUN_ID"]
    if not run_id.isdecimal() or os.environ["GITHUB_SHA"] != commit:
        raise SystemExit("The GitHub run identity differs from the source that actually built.")
elif os.environ.get("GITHUB_ACTIONS") == "true":
    raise SystemExit("A GitHub Actions execution cannot be labeled local.")
manifest = {
    "schema_version": 1,
    "execution_origin": origin,
    "producer_sha": commit,
    "run_id": run_id,
    "bundle_id": info["CFBundleIdentifier"],
    "app_relative_path": "HanlinMiniApps.app",
    "executable_name": executable.name,
    "executable_sha256": digest(executable),
    "archive_name": archive.name,
    "archive_sha256": digest(archive),
    "build_status": build_status,
    "native_acceptance_status": receipt["status"],
    "architecture": architecture,
    "sdk": sdk,
    "physical_signing_status": "NOT_VALIDATED_BY_SIMULATOR",
    "build_receipt_name": receipt_path.name,
    "build_receipt_sha256": digest(receipt_path),
    "build_log_name": build_log.name,
    "build_log_sha256": digest(build_log),
    "source_identity": identity,
    "app_files": app_files,
    "codesign_verification": {"status": "EXECUTED_PASS", "log_name": "export-codesign.log",
                              "log_sha256": digest(out / "export-codesign.log")},
}
if paired_origin is not None:
    manifest["producer_origin"] = "paired-product"
    manifest["paired_origin"] = paired_origin
    manifest["complete_sdk_inputs"] = identity["completeSDK"]
    manifest["source_identity_record"] = {
        "path": str(identity_path), "bytes": identity_path.stat().st_size,
        "sha256": digest(identity_path)}
    manifest["standalone_native_acceptance"] = "NOT_RUN_BY_THIS_PAIRED_EXPORT"
else:
    manifest["producer_origin"] = "standalone-native"
(out / "producer-manifest.json").write_text(json.dumps(manifest, indent=2) + "\n")
print(json.dumps({key: value for key, value in manifest.items() if key not in {"app_files", "source_identity", "complete_sdk_inputs", "paired_origin"}}))
