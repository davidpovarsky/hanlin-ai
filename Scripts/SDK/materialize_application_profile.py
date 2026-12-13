#!/usr/bin/env python3
"""Materialize and admit an exact, private CoreAI27 application build graph.

The public Git manifest and SDK installer retain their default graph. Only the
two canonical generated outputs differ in this independent build checkout.
"""
from __future__ import annotations

import argparse
import hashlib
import json
import os
from pathlib import Path
import re
import stat
import subprocess
import sys

ROOT = Path(__file__).resolve().parents[2]
PROFILE = "application-coreai27"
REPOSITORY = "https://github.com/davidpovarsky/hanlin-ai.git"
GENERATOR = "Scripts/SDK/generate_manifest.py"
MATERIALIZER = "Scripts/SDK/materialize_application_profile.py"
GENERATED = ("Package.swift", "docs/agent-sdk/unified-package-manifest.json")
COREAI_URL = "https://github.com/apple/coreai-models"
COREAI_REVISION = "d18e4ac0cd0f98ae086ad6d7294da8e14c7f235f"
RECIPE_INPUTS = {
    GENERATOR, MATERIALIZER, "Scripts/SDK/application_products.json",
    "Scripts/CI/IntegrationValidation/project_graph.py",
    "Scripts/ProductSplit/extension_inventory.py",
    "AI_HLY.xcodeproj/project.pbxproj",
    "AI_HLY.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved",
}


def profile_definition():
    return {"name": PROFILE, "platforms": {"iOS": "27.0", "macOS": "27.0"},
            "applicationTarget": "AI_Hanlin", "runtimeTarget": "HanlinCoreAI",
            "dependency": {"url": COREAI_URL, "revision": COREAI_REVISION,
                           "product": "CoreAILM", "module": "CoreAILanguageModels"}}


def digest(data):
    return hashlib.sha256(data).hexdigest()


def canonical_json(value):
    return json.dumps(value, sort_keys=True, separators=(",", ":")).encode()


def run(arguments, *, cwd=None):
    environment = dict(os.environ, GIT_NO_LAZY_FETCH="1", GIT_TERMINAL_PROMPT="0",
                       GIT_LFS_SKIP_SMUDGE="1")
    result = subprocess.run([str(value) for value in arguments], cwd=cwd, env=environment,
                            capture_output=True, check=False)
    if result.returncode:
        message = result.stderr.decode(errors="replace") or result.stdout.decode(errors="replace")
        raise ValueError(f"{arguments[0]} exited {result.returncode}: {message.strip()}")
    return result.stdout


def git(root, *arguments):
    return run(["git", "-C", root, *arguments])


def require_revision(value):
    if not isinstance(value, str) or not re.fullmatch(r"[a-f0-9]{40}", value):
        raise ValueError("An immutable full 40-character --source-sha is required")


def repository_identity(value):
    if value.startswith("git@github.com:"):
        value = "https://github.com/" + value.removeprefix("git@github.com:")
    return value.rstrip("/").removesuffix(".git")


def require_repository(root, revision):
    require_revision(revision)
    if Path(os.fsdecode(git(root, "rev-parse", "--show-toplevel")).strip()).resolve() != root:
        raise ValueError("The profile source must be the exact repository root")
    if git(root, "cat-file", "-t", revision).strip() != b"commit":
        raise ValueError("The selected source object is not a commit")
    if git(root, "rev-parse", "HEAD").decode().strip() != revision:
        raise ValueError("Source HEAD differs from the admitted SHA; rematerialize and prepare at the new commit")
    origin = git(root, "remote", "get-url", "origin").decode().strip()
    if repository_identity(origin) != repository_identity(REPOSITORY):
        raise ValueError("The source is not the canonical Hanlin repository")
    if git(root, "diff", "--cached", "--name-only", revision, "--"):
        raise ValueError("The source index contains unapproved edits")


def file_record(path):
    info = path.lstat()
    if stat.S_ISLNK(info.st_mode):
        data = os.fsencode(os.readlink(path))
        return "120000", len(data), hashlib.sha1(b"blob " + str(len(data)).encode() + b"\0" + data).hexdigest(), digest(data)
    if not stat.S_ISREG(info.st_mode):
        raise ValueError("A tracked source is not an original regular file or symbolic link: " + str(path))
    mode = "100755" if info.st_mode & 0o111 else "100644"
    blob = hashlib.sha1(b"blob " + str(info.st_size).encode() + b"\0")
    content = hashlib.sha256()
    count = 0
    with path.open("rb") as stream:
        for block in iter(lambda: stream.read(1024 * 1024), b""):
            count += len(block)
            blob.update(block)
            content.update(block)
    if count != info.st_size or path.lstat().st_mtime_ns != info.st_mtime_ns:
        raise ValueError("Source changed while hashing: " + str(path))
    return mode, count, blob.hexdigest(), content.hexdigest()


def graph_files(root):
    """Include ignored files that the original generator would still discover."""
    paths = list((root / "Packages").glob("*/Package.swift"))
    paths += list((root / "AI_HLY").rglob("*.swift"))
    paths += list((root / "AI_HLY/Resource").glob("*.json"))
    paths += list((root / "AI_HLY/Downstream/AgentSkills/Analysis/Resources").glob("*"))
    paths += list((root / "AI_HLY/Downstream/RuntimeCore/Python/Resources").rglob("*"))
    return {path.relative_to(root).as_posix() for path in paths if path.is_file() or path.is_symlink()}


def source_inventory(root, revision, generated=None):
    """Compare actual modes/bytes to Git, including files hidden by index flags."""
    root = Path(root).resolve(strict=True)
    require_repository(root, revision)
    generated = {} if generated is None else generated
    if generated and set(generated) != set(GENERATED):
        raise ValueError("Only the two original generated files can be admitted")
    entries = {}
    for record in git(root, "ls-tree", "-r", "-z", revision).split(b"\0"):
        if not record:
            continue
        metadata, path = record.split(b"\t", 1)
        mode, kind, blob = metadata.decode().split()
        if kind != "blob" or mode not in {"100644", "100755", "120000"}:
            raise ValueError("Unsupported source-tree entry: " + os.fsdecode(path))
        entries[os.fsdecode(path)] = (mode, blob)
    extra = {os.fsdecode(name) for name in git(root, "ls-files", "--others", "--exclude-standard", "-z").split(b"\0") if name}
    extra.update(graph_files(root) - entries.keys())
    if extra:
        raise ValueError("Unapproved source inputs: " + ", ".join(sorted(extra)[:12]))
    inventory = hashlib.sha256()
    inputs, original_outputs = {}, {}
    size = 0
    for name, (expected_mode, expected_blob) in sorted(entries.items()):
        path = root / name
        try:
            mode, count, blob, sha256 = file_record(path)
        except FileNotFoundError:
            raise ValueError("Tracked source is missing: " + name) from None
        if mode != expected_mode:
            raise ValueError("Tracked source mode changed: " + name)
        if name in generated:
            if mode == "120000" or sha256 != generated[name]:
                raise ValueError("Derived managed output mismatch: " + name)
            original = git(root, "show", revision + ":" + name)
            count, blob, sha256 = len(original), expected_blob, digest(original)
        elif blob != expected_blob:
            raise ValueError("Unapproved tracked source edit: " + name)
        if name in GENERATED:
            original_outputs[name] = sha256
        if name in RECIPE_INPUTS or (name.startswith("Packages/") and name.endswith("/Package.swift")):
            inputs[name] = sha256
        inventory.update(canonical_json([name, mode, blob, sha256]) + b"\n")
        size += count
    if not RECIPE_INPUTS <= inputs.keys() or set(original_outputs) != set(GENERATED):
        raise ValueError("Committed original profile recipe is incomplete")
    return {"sourceTreeSHA": git(root, "rev-parse", revision + "^{tree}").decode().strip(),
            "sourceInventorySHA256": inventory.hexdigest(), "sourceFileCount": len(entries),
            "sourceBytes": size, "recipeInputSHA256": inputs,
            "originalGeneratedSHA256": original_outputs}


# These are the three reviewed dynamic boundaries and their complete native leaves.
# Source inventory still binds every manifest byte to the selected immutable tree.
RETAINED_NATIVE_PACKAGES = {
    "Packages/HanlinExpoNativeAPI/Sources": {
        "name": "HanlinExpoNativeCore", "identity": "sources",
        "product": "HanlinExpoNativeCore", "linkage": "dynamic",
        "productTargets": ["HanlinExpoNativeAPICore", "HanlinExpoWorklets"],
        "dependencies": ["Packages/HanlinExpoNativeAPI/Artifacts"],
        "targets": {
            "HanlinExpoWorklets": ("regular", "HanlinExpoWorklets", []),
            "HanlinExpoNativeAPICore": ("regular", "HanlinExpoNativeAPICore",
                [("target", "HanlinExpoWorklets"), ("product", "HanlinExpoLibffi", "HanlinExpoLibffi")])}},
    "Packages/HanlinExpoNativeAPI/Artifacts": {
        "name": "HanlinExpoLibffi", "identity": "artifacts",
        "product": "HanlinExpoLibffi", "linkage": "automatic", "productTargets": ["Libffi"],
        "dependencies": [], "targets": {"Libffi": ("binary", "Libffi.xcframework", [])}},
    "AI_HLY/Downstream/RuntimeCore/Node": {
        "name": "HanlinNodeBridge", "identity": "node",
        "product": "HanlinNodeBridge", "linkage": "dynamic", "productTargets": ["HanlinNodeBridge"],
        "dependencies": ["Vendor/NodeMobile"],
        "targets": {"HanlinNodeBridge": ("regular", "Native",
            [("product", "NodeMobile", "HanlinNodeMobileBinary")])}},
    "Vendor/NodeMobile": {
        "name": "HanlinNodeMobileBinary", "identity": "nodemobile",
        "product": "NodeMobile", "linkage": "automatic", "productTargets": ["NodeMobile"],
        "dependencies": [], "targets": {"NodeMobile": ("binary", "NodeMobile.xcframework", [])}},
    "Packages/HanlinNativeScriptRuntime/Sources/HanlinNativeScriptCoreSupport": {
        "name": "HanlinNativeScriptCoreSupport", "identity": "hanlinnativescriptcoresupport",
        "product": "HanlinNativeScriptCoreSupport", "linkage": "dynamic",
        "productTargets": ["HanlinNativeScriptCoreSupport"], "dependencies": [],
        "sourceControl": [{"identity": "ios-spm",
            "location": {"remote": [{"urlString": "https://github.com/NativeScript/ios-spm.git"}]},
            "requirement": {"exact": ["9.1.1"]}}],
        "binaryDestinations": {
            "TNSWidgets": "Packages/HanlinNativeScriptRuntime/Artifacts/TNSWidgets.xcframework",
            "NSCWinterTC": "Packages/HanlinNativeScriptRuntime/Artifacts/NSCWinterTC.xcframework"},
        "targets": {
            "HanlinNativeScriptCoreSupport": ("regular", ".",
                [("product", "NativeScript", "ios-spm"), ("target", "TNSWidgets"), ("target", "NSCWinterTC")]),
            "TNSWidgets": ("binary", "../../Artifacts/TNSWidgets.xcframework", []),
            "NSCWinterTC": ("binary", "../../Artifacts/NSCWinterTC.xcframework", [])}},
}
ROOT_NATIVE_PACKAGES = (
    "Packages/HanlinExpoNativeAPI/Sources",
    "AI_HLY/Downstream/RuntimeCore/Node",
    "Packages/HanlinNativeScriptRuntime/Sources/HanlinNativeScriptCoreSupport",
)


def validate_retained_native_boundaries(description, root):
    """Read actual source manifests; a declared receipt cannot grant a boundary."""
    root = Path(root).resolve(strict=True)

    def package_edges(dependencies, parent, expected, expected_remote=()):
        if len(dependencies) != len(expected) + len(expected_remote):
            raise ValueError("Unexpected retained package dependency closure")
        seen = set()
        seen_remote = []
        for dependency in dependencies:
            if set(dependency) == {"sourceControl"} and len(dependency["sourceControl"]) == 1:
                item = dependency["sourceControl"][0]
                original = {key: item.get(key) for key in ("identity", "location", "requirement")}
                if (item.get("nameForTargetDependencyResolutionOnly") is not None
                        or original not in expected_remote or original in seen_remote):
                    raise ValueError("Unexpected retained remote package identity, URL or exact version")
                seen_remote.append(original)
                continue
            if set(dependency) != {"fileSystem"} or len(dependency["fileSystem"]) != 1:
                raise ValueError("Unexpected retained package dependency kind")
            item = dependency["fileSystem"][0]
            raw = Path(item["path"])
            path = raw if raw.is_absolute() else root / parent / raw
            lexical, resolved = Path(os.path.abspath(path)), path.resolve()
            if resolved != lexical or not resolved.is_relative_to(root) or resolved == root:
                raise ValueError("Retained package path escapes canonical source ownership")
            folder = resolved.relative_to(root).as_posix()
            if folder not in expected or folder in seen:
                raise ValueError("Unexpected or duplicate retained package path")
            spec = RETAINED_NATIVE_PACKAGES[folder]
            if (item.get("nameForTargetDependencyResolutionOnly") != spec["name"]
                    or item.get("identity") != spec["identity"]):
                raise ValueError("Retained package alias or identity differs from its original boundary")
            manifest = resolved / "Package.swift"
            if manifest.is_symlink() or not manifest.is_file():
                raise ValueError("Retained package manifest is missing or is a symbolic link")
            seen.add(folder)
        if seen != set(expected) or len(seen_remote) != len(expected_remote):
            raise ValueError("Missing original retained package boundary")

    def target_edge(value):
        if set(value) == {"product"}:
            parts = value["product"]
            if len(parts) == 4 and parts[2:] == [None, None]:
                return ("product", parts[0], parts[1])
        elif len(value) == 1:
            kind, parts = next(iter(value.items()))
            if kind in {"target", "byName"} and len(parts) == 2 and parts[1] is None:
                return ("target", parts[0])
        raise ValueError("Unexpected retained target dependency")

    package_edges([value for value in description["dependencies"] if "fileSystem" in value],
                  ".", ROOT_NATIVE_PACKAGES)
    nested_names = {name for spec in RETAINED_NATIVE_PACKAGES.values() for name in spec["targets"]}
    root_names = {value["name"] for value in description["targets"]}
    if root_names & nested_names:
        raise ValueError("A retained native module has a duplicate static root owner")
    expected_consumers = {
        ("AI_Hanlin", "HanlinNodeBridge", "HanlinNodeBridge"),
        ("HanlinExpoNativeAPI", "HanlinExpoNativeCore", "HanlinExpoNativeCore"),
        ("HanlinNativeScriptRuntime", "HanlinNativeScriptCoreSupport", "HanlinNativeScriptCoreSupport"),
    }
    native_aliases = {spec["name"] for spec in RETAINED_NATIVE_PACKAGES.values()}
    native_products = {spec["product"] for spec in RETAINED_NATIVE_PACKAGES.values()}
    consumers = []
    for target in description["targets"]:
        for dependency in target.get("dependencies", []):
            if "product" in dependency:
                product, owner = dependency["product"][:2]
                if product in native_products or owner in native_aliases:
                    edge = target_edge(dependency)
                    consumers.append((target["name"], edge[1], edge[2]))
            else:
                for kind, parts in dependency.items():
                    if kind in {"target", "byName"} and parts[0] in nested_names:
                        raise ValueError("A static root dependency bypasses its native product boundary")
    if len(consumers) != len(expected_consumers) or set(consumers) != expected_consumers:
        raise ValueError("The original application native product edges changed")

    for folder, spec in RETAINED_NATIVE_PACKAGES.items():
        manifest = json.loads(run(["swift", "package", "--package-path", str(root / folder), "dump-package"]))
        if manifest["name"] != spec["name"]:
            raise ValueError("Retained manifest package name differs from its source boundary")
        products = [(value["name"], value["targets"], value["type"]) for value in manifest["products"]]
        if products != [(spec["product"], spec["productTargets"], {"library": [spec["linkage"]]})]:
            raise ValueError("Retained package product or dynamic linkage changed")
        package_edges(manifest["dependencies"], folder, spec["dependencies"], spec.get("sourceControl", ()))
        targets = {value["name"]: value for value in manifest["targets"]}
        if len(targets) != len(manifest["targets"]) or set(targets) != set(spec["targets"]):
            raise ValueError("Retained package target ownership changed")
        for name, (kind, relative, edges) in spec["targets"].items():
            value = targets[name]
            if value["type"] != kind or value.get("path") != relative or value.get("url"):
                raise ValueError("Retained target source path or binary origin changed")
            path = root / folder / relative
            resolved = path.resolve()
            destination = spec.get("binaryDestinations", {}).get(name)
            original_binary = (root / destination) if destination else None
            if (resolved != Path(os.path.abspath(path))
                    or not resolved.is_relative_to(root)
                    or (original_binary is not None and (kind != "binary" or resolved != original_binary))
                    or (original_binary is None and not resolved.is_relative_to(root / folder))):
                raise ValueError("Retained target source escapes its original package or binary boundary")
            if [target_edge(edge) for edge in value.get("dependencies", [])] != edges:
                raise ValueError("Retained target dependency closure changed")


def validate_graph(description, *, root=None):
    names = [target["name"] for target in description["targets"]]
    if len(names) != len(set(names)):
        raise ValueError("The optional graph has duplicate target ownership")
    targets = {target["name"]: target for target in description["targets"]}
    for name in ("AI_Hanlin", "HanlinCoreAI", "HanlinAgentCore", "HanlinChatCore"):
        if name not in targets:
            raise ValueError("Missing original profile target: " + name)
    def local_edges(target):
        return {value[0] for dependency in target.get("dependencies", [])
                for kind, value in dependency.items() if kind in {"target", "byName"}}
    if "HanlinCoreAI" not in local_edges(targets["AI_Hanlin"]):
        raise ValueError("AI_Hanlin does not directly own its CoreAI runtime dependency")
    if not {"HanlinAgentCore", "HanlinChatCore"} <= local_edges(targets["HanlinCoreAI"]):
        raise ValueError("CoreAI does not use the original flattened shared modules")
    platforms = {item["platformName"]: item["version"] for item in description["platforms"]}
    if platforms.get("ios") != "27.0" or platforms.get("macos") != "27.0":
        raise ValueError("The optional application graph requires iOS27/macOS27")
    matches = []
    local_packages = []
    for dependency in description["dependencies"]:
        if "fileSystem" in dependency:
            local_packages.append(dependency)
        for source in dependency.get("sourceControl", []):
            if source["identity"] == "coreai-models":
                matches.append((source["location"]["remote"][0]["urlString"], source["requirement"]))
    if matches != [(COREAI_URL, {"revision": [COREAI_REVISION]})]:
        raise ValueError("The optional graph does not retain the exact official CoreAILM dependency")
    if local_packages:
        validate_retained_native_boundaries(description, ROOT if root is None else root)


def generated_hashes(root):
    result = {}
    for name in GENERATED:
        path = root / name
        if path.is_symlink() or not path.is_file():
            raise ValueError("Generated output must be an original regular file: " + name)
        result[name] = digest(path.read_bytes())
    return result


def strict_check(root):
    command = [sys.executable, str(root / GENERATOR), "--profile", PROFILE, "--check"]
    output = run(command, cwd=root)
    return {"command": command, "stdoutSHA256": digest(output), "exitCode": 0}


def validate_materialization(root, receipt_path, revision, *, profile=PROFILE):
    """Read-only admission, including canonical regeneration, before runner writes."""
    if profile != PROFILE:
        raise ValueError("Unsupported application profile receipt")
    require_revision(revision)
    root = Path(root).resolve(strict=True)
    receipt_path = Path(receipt_path)
    if receipt_path.is_symlink():
        raise ValueError("The external profile receipt cannot be a symbolic link")
    receipt_path = receipt_path.resolve(strict=True)
    if receipt_path.is_relative_to(root):
        raise ValueError("The profile receipt must be outside the source checkout")
    data = receipt_path.read_bytes()
    receipt = json.loads(data)
    if (receipt.get("schemaVersion") != 1 or receipt.get("profile") != profile
            or receipt.get("sourceSHA") != revision or receipt.get("repository") != REPOSITORY
            or receipt.get("materializedRoot") != str(root)
            or receipt.get("profileDefinition") != profile_definition()):
        raise ValueError("Profile receipt/source/profile identity mismatch")
    outputs = generated_hashes(root)
    if outputs != receipt.get("generatedSHA256"):
        raise ValueError("Profile receipt generated-output hash mismatch")
    inventory = source_inventory(root, revision, outputs)
    if inventory != receipt.get("committedSource"):
        raise ValueError("Profile receipt committed-source identity mismatch")
    if digest(Path(__file__).read_bytes()) != inventory["recipeInputSHA256"][MATERIALIZER]:
        raise ValueError("Executing materializer does not match the committed source")
    generated_receipt = json.loads((root / GENERATED[1]).read_bytes())
    if generated_receipt.get("buildProfile") != profile_definition() or generated_receipt.get("selectedProducts") is not None:
        raise ValueError("Derived provenance does not describe the complete original application profile")
    proof = strict_check(root)
    if receipt_path.read_bytes() != data or generated_hashes(root) != outputs:
        raise ValueError("Profile inputs changed during admission")
    identity = {"profile": profile, "sourceSHA": revision,
                "sourceInventorySHA256": inventory["sourceInventorySHA256"],
                "generatedSHA256": outputs, "receiptSHA256": digest(data)}
    identity["cacheInputSHA256"] = digest(canonical_json(identity))
    return {"identity": identity, "strictCheck": proof, "receiptPath": str(receipt_path)}


def materialize(source, revision, destination, receipt_path, *, profile=PROFILE):
    if profile != PROFILE:
        raise ValueError("Only the explicit application-coreai27 materializer is supported")
    require_revision(revision)
    source = Path(source).resolve(strict=True)
    destination, receipt_path = Path(destination), Path(receipt_path)
    if os.path.lexists(destination) or os.path.lexists(receipt_path):
        raise ValueError("Destination and external receipt must both be new; nothing will be overwritten")
    destination = destination.resolve()
    receipt_path = receipt_path.resolve()
    if (destination.is_relative_to(source) or source.is_relative_to(destination)
            or receipt_path.is_relative_to(source) or receipt_path.is_relative_to(destination)):
        raise ValueError("Source, private destination and external receipt must not overlap")
    if not destination.parent.is_dir() or not receipt_path.parent.is_dir():
        raise ValueError("Create the dedicated destination/evidence parents before materialization")
    inventory = source_inventory(source, revision)
    if digest(Path(__file__).read_bytes()) != inventory["recipeInputSHA256"][MATERIALIZER]:
        raise ValueError("Executing materializer does not match the committed source")
    # Admission above is read-only. Every mutation below belongs to a new,
    # private checkout; a failed attempt is retained, never recursively cleaned.
    destination.mkdir()
    run(["git", "init", "--quiet", destination])
    git(destination, "config", "core.autocrlf", "false")
    git(destination, "config", "core.hooksPath", os.devnull)
    git(destination, "fetch", "--quiet", "--no-tags", "--depth=1", str(source), revision)
    git(destination, "checkout", "--quiet", "--detach", revision)
    git(destination, "remote", "add", "origin", REPOSITORY)
    if source_inventory(destination, revision) != inventory:
        raise ValueError("Private materialization differs from the admitted committed source")
    command = [sys.executable, str(destination / GENERATOR), "--profile", profile]
    output = run(command, cwd=destination)
    description = json.loads(run(["swift", "package", "--package-path", destination, "dump-package"]))
    validate_graph(description, root=destination)
    outputs = generated_hashes(destination)
    if source_inventory(destination, revision, outputs) != inventory:
        raise ValueError("Profile generation changed an original source input")
    receipt = {"schemaVersion": 1, "repository": REPOSITORY, "profile": profile,
               "profileDefinition": profile_definition(), "sourceSHA": revision,
               "canonicalSourceRoot": str(source), "materializedRoot": str(destination),
               "committedSource": inventory, "generatedSHA256": outputs,
               "generation": {"command": command, "stdoutSHA256": digest(output)},
               "manifestDescriptionSHA256": digest(canonical_json(description))}
    with receipt_path.open("xb") as stream:
        stream.write(json.dumps(receipt, sort_keys=True, indent=2).encode() + b"\n")
        stream.flush()
        os.fsync(stream.fileno())
    return receipt


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    commands = parser.add_subparsers(dest="command", required=True)
    create = commands.add_parser("materialize", help="Create one new full private application checkout")
    create.add_argument("--source-sha", required=True)
    create.add_argument("--profile", choices=(PROFILE,), default=PROFILE)
    create.add_argument("--destination", type=Path, required=True)
    create.add_argument("--receipt", type=Path, required=True)
    check = commands.add_parser("check", help="Read-only exact source/profile/receipt admission")
    check.add_argument("--source-sha", required=True)
    check.add_argument("--profile", choices=(PROFILE,), default=PROFILE)
    check.add_argument("--root", type=Path, required=True)
    check.add_argument("--receipt", type=Path, required=True)
    args = parser.parse_args()
    try:
        result = (materialize(ROOT, args.source_sha, args.destination, args.receipt, profile=args.profile)
                  if args.command == "materialize" else
                  validate_materialization(args.root, args.receipt, args.source_sha, profile=args.profile))
    except (OSError, ValueError, KeyError) as error:
        parser.exit(1, "Application profile: " + str(error) + "\n")
    print(json.dumps(result, sort_keys=True, indent=2))


if __name__ == "__main__":
    main()
