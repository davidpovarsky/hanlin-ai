#!/usr/bin/env python3
"""Install a pinned selected-product Hanlin SDK checkout for an original host."""
from __future__ import annotations

import argparse
import hashlib
import importlib.util
import json
import os
from pathlib import Path, PurePosixPath
import platform
import re
import stat
import subprocess
import sys
import tempfile

REPOSITORY_URL = "https://github.com/davidpovarsky/hanlin-ai.git"
GENERATED = ("Package.swift", "docs/agent-sdk/unified-package-manifest.json")
RECEIPT = ".hanlin-sdk/installation.json"
APP_INTENTS_HOST_RESOURCES = "Packages/HanlinWidgetSDK/HostResources"
APP_INTENTS_PROJECTION_INPUTS = (
    "AI_HLY/Downstream/SystemIntegrations/ChavrusaSystemIntegrations.swift",
    "AI_HLY/AI_HLY.swift",
)
# Read canonical manifests and graph metadata before materializing product sources.
# Non-cone patterns deliberately exclude unrelated app resources and native blobs.
BOOTSTRAP_PATTERNS = (
    "/.gitignore", "/.gitattributes", "/Package.swift",
    "/Scripts/SDK/", "/Scripts/CI/IntegrationValidation/project_graph.py",
    "/Scripts/ProductSplit/extension_inventory.py",
    "/Packages/*/Package.swift", "/AI_HLY.xcodeproj/project.pbxproj",
    "/Packages/HanlinExpoNativeAPI/Sources/Package.swift",
    "/Packages/HanlinExpoNativeAPI/Artifacts/Package.swift",
    "/Packages/HanlinNativeScriptRuntime/Sources/HanlinNativeScriptCoreSupport/Package.swift",
    "/AI_HLY/Downstream/RuntimeCore/Node/Package.swift",
    "/Vendor/NodeMobile/Package.swift",
    "/AI_HLY.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved",
    "/docs/agent-sdk/unified-package-manifest.json", "/docs/native-artifacts.json",
)


def sha256(path: Path) -> str:
    return hashlib.sha256(path.read_bytes()).hexdigest()


def write_json(path: Path, value: object) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    temporary = path.with_suffix(".json.tmp")
    temporary.write_text(json.dumps(value, indent=2, sort_keys=True) + "\n")
    temporary.replace(path)


def run(arguments: list[str], *, cwd: Path | None = None, input_text: str | None = None) -> str:
    result = subprocess.run(arguments, cwd=cwd, text=True, stdout=subprocess.PIPE,
                            stderr=subprocess.PIPE, input=input_text, check=False)
    if result.returncode:
        raise RuntimeError(result.stderr.strip() or result.stdout.strip() or
                           f"{arguments[0]} failed with exit {result.returncode}")
    return result.stdout.rstrip("\n")


def git(root: Path, *arguments: str) -> str:
    return run(["git", "-C", str(root), *arguments])


def git_nul(root: Path, *arguments: str, input_paths: list[str] | None = None) -> str:
    """Keep NUL-delimited filesystem names byte-exact, including CR and non-UTF8."""
    data = None if input_paths is None else b"".join(os.fsencode(name) + b"\0" for name in input_paths)
    result = subprocess.run(["git", "-C", str(root), *arguments], input=data,
                            stdout=subprocess.PIPE, stderr=subprocess.PIPE, check=False)
    if result.returncode:
        raise RuntimeError(os.fsdecode(result.stderr).strip() or os.fsdecode(result.stdout).strip() or
                           f"git failed with exit {result.returncode}")
    return os.fsdecode(result.stdout)


def read_lock(path: Path) -> dict:
    value = json.loads(path.read_text())
    if not isinstance(value, dict):
        raise ValueError("HanlinSDK.lock.json must be an object")
    revision = value.get("revision", "")
    products = value.get("products")
    if not isinstance(revision, str) or not re.fullmatch(r"[a-f0-9]{40}", revision):
        raise ValueError("HanlinSDK.lock.json requires a full immutable 40-character commit revision")
    if not isinstance(products, list) or not products:
        raise ValueError("HanlinSDK.lock.json requires a nonempty products array")
    if not all(isinstance(name, str) and re.fullmatch(r"[A-Za-z][A-Za-z0-9_]*", name) for name in products):
        raise ValueError("SDK products must be exact public product names")
    if len(set(products)) != len(products):
        raise ValueError("SDK product selection contains duplicate names")
    return {"revision": revision, "products": products}


def destination_path(host: Path, relative: str) -> Path:
    path = PurePosixPath(relative)
    if path.is_absolute() or "\\" in relative or any(part in ("", ".", "..") for part in relative.split("/")):
        raise ValueError("The SDK destination must be a directory inside the host")
    destination = host / path
    if not destination.resolve().is_relative_to(host.resolve()):
        raise ValueError("The SDK destination escapes the host")
    return destination


def default_cache() -> Path:
    if platform.system() == "Darwin":
        return Path.home() / "Library/Caches/HanlinSDK/native"
    return Path(os.environ.get("XDG_CACHE_HOME", str(Path.home() / ".cache"))) / "hanlin-sdk/native"


def generated_hashes(root: Path) -> dict[str, str]:
    return {name: sha256(root / name) for name in GENERATED if (root / name).is_file()}


def native_artifact_tools():
    spec = importlib.util.spec_from_file_location("hanlin_native_ownership", Path(__file__).with_name("native_artifacts.py"))
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def reject_external_filters(root: Path) -> None:
    """Do not execute a consumer's clean/process driver while checking source ownership."""
    materialized = []
    for name in git_nul(root, "ls-files", "-z").split("\0"):
        if not name:
            continue
        try:
            info = (root / name).lstat()
        except FileNotFoundError:
            continue
        if stat.S_ISREG(info.st_mode):
            materialized.append(name)
    if not materialized:
        return
    records = git_nul(root, "check-attr", "--all", "-z", "--stdin",
                      input_paths=materialized).split("\0")
    if records.pop() != "" or len(records) % 3:
        raise ValueError("Cannot verify SDK Git attributes; preserve the checkout before installing")
    for name, attribute, _ in zip(records[::3], records[1::3], records[2::3]):
        # --all separates an absent attribute from a driver literally named
        # 'unspecified'. Conservatively refuse every reported filter value.
        if attribute == "filter":
            raise ValueError(f"SDK checkout declares an external Git filter; preserve it before installing: {name}")


def flagged_source_changes(root: Path) -> list[str]:
    """Inspect materialized index entries that Git status deliberately omits.

    Do not clear index flags: absent skip-worktree entries are the installer's
    normal sparse checkout, and the host owns any assume-unchanged settings.
    After rejecting external filters, use Git's built-in EOL normalization.
    Symbolic links are compared by their target, never followed.
    """
    changes = []
    filemode = git(root, "config", "--bool", "--default", "true", "--get", "core.filemode") == "true"
    symlinks = git(root, "config", "--bool", "--default", "true", "--get", "core.symlinks") == "true"
    for record in git_nul(root, "ls-files", "--stage", "-v", "-z").split("\0"):
        if not record:
            continue
        metadata, name = record.split("\t", 1)
        flag, mode, expected, stage = metadata.split()
        if flag != "S" and not flag.islower():
            continue
        path = root / name
        try:
            info = path.lstat()
        except FileNotFoundError:
            if flag.upper() != "S":
                changes.append(name)
            continue
        actual = None
        actual_mode = None
        if stat.S_ISLNK(info.st_mode):
            actual_mode = "120000"
            actual = run(["git", "-C", str(root), "hash-object", "--stdin"],
                         input_text=os.readlink(path))
        elif stat.S_ISREG(info.st_mode):
            actual_mode = "100755" if info.st_mode & stat.S_IXUSR else "100644"
            if not filemode and mode in {"100644", "100755"}:
                actual_mode = mode
            if mode == "120000" and not symlinks:
                # Git represents a symlink as its raw target text on hosts
                # configured without filesystem symlink support.
                actual_mode = mode
                actual = git(root, "hash-object", "--no-filters", "--", name)
            else:
                actual = git(root, "hash-object", "--path=" + name, "--", name)
        if stage != "0" or actual_mode != mode or actual != expected:
            changes.append(name)
    return changes


def verify_owned_changes(root: Path, receipt: dict | None) -> None:
    """Only unchanged installer-generated output may be reset during an upgrade."""
    # Even status may execute an external clean/process filter. Refuse first,
    # without altering attributes, configuration, file contents or index flags.
    reject_external_filters(root)
    records = git_nul(root, "status", "--porcelain=v1", "-z", "--untracked-files=normal").split("\0")
    records += [" M " + path for path in flagged_source_changes(root)]
    native_owned = None
    for record in records:
        if not record:
            continue
        status, path = record[:2], record[3:]
        if "R" in status or "C" in status:
            raise ValueError(f"SDK checkout has an actual source edit; preserve it before installing: {path}")
        if path not in GENERATED:
            if native_owned is None:
                native_owned = native_artifact_tools().managed_source_outputs(root)
            if path in native_owned:
                continue
            raise ValueError(f"SDK checkout has an actual source edit; preserve it before installing: {path}")
        expected = (receipt or {}).get("generatedSHA256", {}).get(path)
        if (not expected or (root / path).is_symlink() or not (root / path).is_file()
                or sha256(root / path) != expected):
            raise ValueError(f"Generated SDK file was edited outside the installer: {path}")


def reset_generated(root: Path) -> None:
    native = native_artifact_tools()
    owned = native.managed_source_outputs(root)
    for name in (*GENERATED, *owned):
        tracked = subprocess.run(["git", "-C", str(root), "ls-files", "--error-unmatch", "--", name],
                                 stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL).returncode == 0
        if tracked:
            git(root, "restore", "--source=HEAD", "--staged", "--worktree",
                "--ignore-skip-worktree-bits", "--", name)
        elif (root / name).is_file():
            (root / name).unlink()
    if owned:
        path = root / ".hanlin-sdk/native-artifacts-installed.json"
        receipt = json.loads(path.read_text())
        receipt["paths"].pop(native.WIDGET_RUNTIME_ROOT, None)
        receipt.pop("preparedSourceSHA256", None)
        write_json(path, receipt)


def ignore_checkout(host: Path, destination: Path) -> None:
    relative = destination.relative_to(host).as_posix()
    ignored = subprocess.run(["git", "-C", str(host), "check-ignore", "--quiet", "--", relative + "/"],
                             stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL).returncode == 0
    if not ignored:
        ignore = host / ".gitignore"
        text = ignore.read_text() if ignore.exists() else ""
        line = f"/{relative}/"
        if line not in text.splitlines():
            ignore.write_text(text + ("" if not text or text.endswith("\n") else "\n") + line + "\n")
    # Receipts describe generated installation state, never a fork of SDK sources.
    exclude = Path(git(destination, "rev-parse", "--git-path", "info/exclude"))
    if not exclude.is_absolute():
        exclude = destination / exclude
    exclude.parent.mkdir(parents=True, exist_ok=True)
    text = exclude.read_text() if exclude.exists() else ""
    if "/.hanlin-sdk/" not in text.splitlines():
        exclude.write_text(text + ("" if not text or text.endswith("\n") else "\n") + "/.hanlin-sdk/\n")


def repository_identity(value: str) -> str:
    if value.startswith("git@github.com:"):
        value = "https://github.com/" + value.removeprefix("git@github.com:")
    return value.rstrip("/").removesuffix(".git")


def has_commit(root: Path, revision: str) -> bool:
    return subprocess.run(["git", "-C", str(root), "cat-file", "-e", revision + "^{commit}"],
                          stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL).returncode == 0


def sparse_checkout(root: Path, patterns: list[str] | tuple[str, ...], *, materialize: bool) -> None:
    if materialize:
        run(["git", "-C", str(root), "sparse-checkout", "set", "--no-cone", "--stdin"],
            input_text="\n".join(patterns) + "\n")
    else:
        # Configure before the first checkout, so a blob-filtered clone never
        # downloads or writes unrelated native/app files even temporarily.
        git(root, "config", "core.sparseCheckout", "true")
        git(root, "config", "core.sparseCheckoutCone", "false")
        path = Path(git(root, "rev-parse", "--git-path", "info/sparse-checkout"))
        if not path.is_absolute():
            path = root / path
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text("\n".join(patterns) + "\n")


def package_description(root: Path) -> dict:
    return json.loads(run(["swift", "package", "--package-path", str(root), "dump-package"]))


def canonical_source_path(root: Path, path: Path) -> Path:
    resolved = path.resolve()
    if (resolved != Path(os.path.abspath(path)) or not resolved.is_relative_to(root)
            or resolved == root):
        raise ValueError(f"Path escapes canonical SDK source ownership: {path}")
    return resolved


def selected_package_graph(root: Path, description: dict) -> dict:
    """Follow selected product edges into pinned filesystem packages only.

    Remote dependencies are resolved by SwiftPM. A retained local package is
    materialized from this same immutable checkout, never copied into a module.
    Its unselected products and binary payloads are not sparse source paths.
    """
    root = root.resolve()
    descriptions = {".": description}
    packages, identities, owners, paths, binaries = {}, {}, {}, set(), {}
    visited, active = set(), set()

    def dependencies(folder):
        result = {}
        for value in descriptions[folder].get("dependencies", []):
            if "fileSystem" in value:
                item = value["fileSystem"][0]
                raw = Path(item["path"])
                path = canonical_source_path(root, raw if raw.is_absolute() else root / folder / raw)
                record = {"path": path.relative_to(root).as_posix(),
                          "identity": item["identity"].lower(),
                          "name": item.get("nameForTargetDependencyResolutionOnly") or item["identity"]}
            elif "sourceControl" in value:
                item = value["sourceControl"][0]
                record = {"identity": item["identity"].lower(),
                          "name": item.get("nameForTargetDependencyResolutionOnly") or item["identity"]}
            else:
                raise ValueError("Unsupported package dependency in selected SDK graph")
            key = record["name"].lower()
            if key in result and result[key] != record:
                raise ValueError(f"Ambiguous package dependency: {record['name']}")
            result[key] = record
        return result

    def targets(folder):
        items = descriptions[folder]["targets"]
        result = {item["name"]: item for item in items}
        if len(result) != len(items):
            raise ValueError(f"Duplicate target in package: {folder}")
        return result

    def include_product(parent, name, owner):
        dep = dependencies(parent).get(owner.lower()) if owner else None
        if dep is None:
            raise ValueError(f"Undeclared package dependency for product {name}: {owner}")
        if "path" not in dep:
            return
        folder = dep["path"]
        prior = identities.get(dep["identity"])
        if prior and prior != folder:
            raise ValueError(f"Ambiguous filesystem package identity: {dep['identity']}")
        identities[dep["identity"]] = folder
        if folder not in descriptions:
            manifest = root / folder / "Package.swift"
            canonical_source_path(root, manifest)
            if not manifest.is_file():
                raise ValueError(f"Missing selected package manifest: {manifest}")
            descriptions[folder] = package_description(manifest.parent)
            packages[folder] = {**dep, "packageName": descriptions[folder]["name"],
                                "manifestSHA256": sha256(manifest), "products": set(), "targets": set()}
            paths.add(manifest.relative_to(root).as_posix())
        elif folder == "." or packages[folder]["identity"] != dep["identity"]:
            raise ValueError(f"Conflicting filesystem package identity: {folder}")
        matches = [item for item in descriptions[folder]["products"] if item["name"] == name]
        if len(matches) != 1:
            raise ValueError(f"Missing or ambiguous product {name} in {folder}")
        packages[folder]["products"].add(name)
        for child in matches[0]["targets"]:
            include_target(folder, child)

    def include_target(folder, name):
        key = (folder, name)
        if key in active:
            raise ValueError(f"Cyclic target/product dependency: {folder}:{name}")
        if key in visited:
            return
        value = targets(folder).get(name)
        if value is None:
            raise ValueError(f"Missing canonical target: {folder}:{name}")
        prior = owners.get(name)
        if prior and prior["packagePath"] != folder:
            raise ValueError(f"Duplicate module across package boundary: {name}")
        active.add(key)
        if folder != ".":
            packages[folder]["targets"].add(name)
        default = ("Tests/" if value["type"] == "test" else "Sources/") + name
        path = value.get("path") or default
        resolved = (None if value["type"] == "binary" and value.get("url") else
                    canonical_source_path(root, root / folder / path))
        owners[name] = {"packagePath": folder,
                        "targetPath": resolved.relative_to(root).as_posix() if resolved else None}
        if value["type"] == "binary":
            binaries[name] = value
        else:
            paths.add(resolved.relative_to(root).as_posix())
            # Preserve the original complete source/resource tree and relative
            # header roots, including headers outside an individual target.
            for setting in value.get("settings", []):
                relative = setting.get("kind", {}).get("headerSearchPath", {}).get("_0")
                if relative:
                    header = canonical_source_path(root, resolved / relative)
                    paths.add(header.relative_to(root).as_posix())
        for dependency in value.get("dependencies", []):
            if "product" in dependency:
                product, owner = dependency["product"][:2]
                include_product(folder, product, owner)
            else:
                child = next(iter(dependency.values()))[0]
                if child in targets(folder):
                    include_target(folder, child)
                elif child.lower() in dependencies(folder):
                    include_product(folder, child, child)
                else:
                    raise ValueError(f"Missing canonical target dependency: {folder}:{child}")
        active.remove(key)
        visited.add(key)

    # generate_profile already reduced the root graph to the locked products.
    # Nested packages can declare additional products; follow only used edges.
    for value in description["targets"]:
        include_target(".", value["name"])
    if {"TNSWidgets", "NSCWinterTC"} & owners.keys():
        # The original packaged metadata launcher imports these canonical helpers.
        paths.update(("Scripts/NativeScript/metadata_public_headers.py",
                      "Scripts/NativeScript/build-metadata-tool.py"))
    if "HanlinScriptingWidgets" in owners:
        # AppIntents indexes this canonical table in the host main bundle.
        paths.add(APP_INTENTS_HOST_RESOURCES)
        paths.update(APP_INTENTS_PROJECTION_INPUTS)
    records = [{**item, "products": sorted(item["products"]), "targets": sorted(item["targets"])}
               for _, item in sorted(packages.items())]
    return {"sourcePaths": sorted(paths), "filesystemPackages": records,
            "targetOwners": dict(sorted(owners.items())), "binaryTargets": list(binaries.values())}


def selected_source_paths(root: Path, description: dict) -> list[str]:
    return selected_package_graph(root, description)["sourcePaths"]


def verify_package_closure(root: Path, receipt: dict) -> None:
    """Check materialization/provenance without evaluating manifests or downloading."""
    root = root.resolve()
    for relative in receipt.get("sourcePaths", []):
        path = canonical_source_path(root, root / relative)
        if not path.exists():
            raise ValueError(f"Selected SDK source path is missing: {relative}")
    for package in receipt.get("filesystemPackages", []):
        manifest = canonical_source_path(root, root / package["path"] / "Package.swift")
        if not manifest.is_file() or sha256(manifest) != package["manifestSHA256"]:
            raise ValueError(f"Retained package manifest differs from installed closure: {package['path']}")


def source_patterns(paths: list[str]) -> list[str]:
    # An anchored directory pattern also includes its entire original resource tree.
    patterns = list(BOOTSTRAP_PATTERNS)
    for path in paths:
        escaped = "".join(chr(92) + character if character in "\\*?[]" else character for character in path)
        patterns.append("/" + escaped + ("" if path in APP_INTENTS_PROJECTION_INPUTS or path.endswith((".py", "/Package.swift")) else "/"))
    return list(dict.fromkeys(patterns))


def prepare_checkout(host: Path, lock: dict, relative: str, repository: str = REPOSITORY_URL,
                     source_cache: Path | None = None) -> tuple[Path, dict | None]:
    destination = destination_path(host, relative)
    if source_cache:
        source_cache = source_cache.resolve(strict=True)
        if repository_identity(git(source_cache, "remote", "get-url", "origin")) != repository_identity(repository):
            raise ValueError("The shared Git cache must belong to the canonical Hanlin repository")
    receipt = None
    if destination.exists():
        if not (destination / ".git").exists():
            raise ValueError(f"SDK destination contains unmanaged files: {destination}")
        if repository_identity(git(destination, "remote", "get-url", "origin")) != repository_identity(repository):
            raise ValueError("SDK destination is not the canonical Hanlin repository")
        receipt_path = destination / RECEIPT
        receipt = json.loads(receipt_path.read_text()) if receipt_path.exists() else None
        verify_owned_changes(destination, receipt)
        current_revision = git(destination, "rev-parse", "HEAD")
        # Fetch the requested revision before resetting the installed profile or
        # removing its selected sources. An unavailable revision must leave the
        # existing installation usable, including its receipt and sparse paths.
        if current_revision != lock["revision"] and not has_commit(destination, lock["revision"]):
            git(destination, "fetch", "--no-tags", "--depth=1", "origin", lock["revision"])
        reset_generated(destination)
        sparse_checkout(destination, BOOTSTRAP_PATTERNS, materialize=True)
        if current_revision != lock["revision"]:
            git(destination, "checkout", "--detach", lock["revision"])
    else:
        destination.parent.mkdir(parents=True, exist_ok=True)
        with tempfile.TemporaryDirectory(prefix=".hanlin-sdk-clone-", dir=destination.parent) as temporary:
            checkout = Path(temporary) / "checkout"
            if source_cache:
                run(["git", "clone", "--shared", "--no-checkout", str(source_cache), str(checkout)])
                git(checkout, "remote", "set-url", "origin", repository)
            else:
                run(["git", "clone", "--filter=blob:none", "--no-checkout", repository, str(checkout)])
            if not has_commit(checkout, lock["revision"]):
                git(checkout, "fetch", "--no-tags", "--depth=1", "origin", lock["revision"])
            sparse_checkout(checkout, BOOTSTRAP_PATTERNS, materialize=False)
            git(checkout, "checkout", "--detach", lock["revision"])
            if git(checkout, "rev-parse", "HEAD") != lock["revision"]:
                raise ValueError("Fetched SDK revision does not match the host lock")
            checkout.rename(destination)
    if git(destination, "rev-parse", "HEAD") != lock["revision"]:
        raise ValueError("Installed SDK revision does not match the host lock")
    ignore_checkout(host, destination)
    return destination, receipt


def generate_profile(root: Path, products: list[str]) -> dict:
    generator = root / "Scripts/SDK/generate_manifest.py"
    if not generator.is_file():
        raise ValueError("Pinned source does not contain the shared SDK manifest generator")
    try:
        run([sys.executable, str(generator), "--products", *products], cwd=root)
        description = json.loads(run(["swift", "package", "--package-path", str(root), "dump-package"]))
        declared = {item["name"] for item in description["products"]}
        if declared != set(products):
            raise ValueError(f"Generated product closure differs from the host lock: {sorted(declared)}")
        return description
    except Exception:
        # These two files were verified as installer-owned before generation.
        reset_generated(root)
        raise


def install(host: Path, lock_path: Path, destination: str, cache: Path,
            *, repository: str = REPOSITORY_URL, source_cache: Path | None = None) -> dict:
    host = host.resolve(strict=True)
    lock = read_lock(lock_path)
    root, _ = prepare_checkout(host, lock, destination, repository, source_cache)
    receipt = {"schemaVersion": 1, "repository": repository, "revision": lock["revision"],
               "products": lock["products"], "state": "source-ready",
               "generatedSHA256": generated_hashes(root)}
    write_json(root / RECEIPT, receipt)
    description = generate_profile(root, lock["products"])
    # Generation already changed the two managed outputs. Persist their exact
    # ownership before path validation or sparse source fetching can fail, so an
    # interrupted installation remains retryable without admitting manual edits.
    receipt["generatedSHA256"] = generated_hashes(root)
    receipt["state"] = "profile-generated"
    write_json(root / RECEIPT, receipt)
    graph = selected_package_graph(root, description)
    paths = graph["sourcePaths"]
    patterns = source_patterns(paths)
    sparse_checkout(root, patterns, materialize=True)
    if any(target["name"] == "AI_Hanlin" for target in description["targets"]):
        # The full application manifest inventories its original Swift/resource
        # files. Regenerate only after this selected source tree is materialized.
        description = generate_profile(root, lock["products"])
        # This second generation can change the owned manifest after sources
        # arrive. Preserve its hashes before validation can interrupt install.
        receipt["generatedSHA256"] = generated_hashes(root)
        write_json(root / RECEIPT, receipt)
        regenerated_graph = selected_package_graph(root, description)
        if regenerated_graph != graph:
            raise ValueError("Selected package closure changed after source materialization")
    if APP_INTENTS_HOST_RESOURCES in paths:
        run([sys.executable, str(root / "Scripts/SDK/generate_app_intents_resources.py"), "--check"], cwd=root)
    receipt["checkoutMode"] = "sparse"
    receipt["sourcePaths"] = paths
    receipt["filesystemPackages"] = graph["filesystemPackages"]
    receipt["targetOwners"] = graph["targetOwners"]
    receipt["sparsePatterns"] = patterns
    receipt["generatedSHA256"] = generated_hashes(root)
    receipt["state"] = "profile-ready"
    binary_targets = graph["binaryTargets"]
    receipt["binaryTargets"] = [item["name"] for item in binary_targets]
    write_json(root / RECEIPT, receipt)
    managed_targets = []
    if binary_targets:
        catalog_path = root / "docs/native-artifacts.json"
        catalog = json.loads(catalog_path.read_text())
        managed = set(catalog["requiredTargets"])
        managed_targets = [item["name"] for item in binary_targets if item["name"] in managed]
        for item in binary_targets:
            if item["name"] not in managed and not item.get("url"):
                raise ValueError(f"Selected native target has no published artifact handler: {item['name']}")
        if managed_targets:
            run([sys.executable, str(root / "Scripts/SDK/native_artifacts.py"), "install",
                 "--catalog", str(catalog_path), "--root", str(root), "--cache", str(cache),
                 "--targets", *managed_targets], cwd=root)
    receipt["managedNativeTargets"] = managed_targets
    receipt["state"] = "installed"
    receipt["packageName"] = description["name"]
    receipt["hostRelativePath"] = destination
    write_json(root / RECEIPT, receipt)
    return receipt


def check(host: Path, lock_path: Path, relative: str) -> dict:
    lock = read_lock(lock_path)
    root = destination_path(host.resolve(strict=True), relative)
    receipt = json.loads((root / RECEIPT).read_text())
    verify_owned_changes(root, receipt)
    if (receipt["state"] != "installed" or receipt["revision"] != lock["revision"]
            or receipt["products"] != lock["products"] or git(root, "rev-parse", "HEAD") != lock["revision"]
            or generated_hashes(root) != receipt["generatedSHA256"]):
        raise ValueError("SDK installation does not match the host lock and generated profile")
    verify_package_closure(root, receipt)
    if APP_INTENTS_HOST_RESOURCES in receipt.get("sourcePaths", []):
        run([sys.executable, str(root / "Scripts/SDK/generate_app_intents_resources.py"), "--check"], cwd=root)
    # Check that managed native installation paths still exist without a download.
    if receipt.get("managedNativeTargets"):
        validation = json.loads(run([sys.executable, str(root / "Scripts/SDK/native_artifacts.py"), "verify-source",
             "--catalog", str(root / "docs/native-artifacts.json"), "--root", str(root),
             "--targets", *receipt["managedNativeTargets"]], cwd=root))
        catalog = json.loads((root / "docs/native-artifacts.json").read_text())
        native_receipt = json.loads((root / ".hanlin-sdk/native-artifacts-installed.json").read_text())
        # Use the same canonical dependency closure as installation, including
        # newly declared support dependencies in older full catalogs.
        selected = set(validation["selectedRecords"])
        records = [item for item in [*catalog["artifacts"], *catalog["supportArtifacts"]]
                   if item["target"] in selected]
        for item in records:
            paths = [item["installPath"]] if item["kind"] == "xcframework" else item["installPaths"]
            if any(native_receipt["paths"].get(path) != item["checksum"] or not (root / path).exists() for path in paths):
                raise ValueError("Managed native installation is incomplete; run the installer again")
    return receipt


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--host-root", type=Path, required=True)
    parser.add_argument("--lock", type=Path, help="Default: HOST/HanlinSDK.lock.json")
    parser.add_argument("--destination", default="Vendor/HanlinSDK")
    parser.add_argument("--cache", type=Path, default=default_cache())
    parser.add_argument("--source-cache", type=Path, help="Borrow objects from an existing canonical Git checkout/mirror; keep it available")
    parser.add_argument("--check", action="store_true", help="Read-only installation/lock/profile check; no builds or downloads")
    args = parser.parse_args()
    lock_path = args.lock or args.host_root / "HanlinSDK.lock.json"
    result = (check(args.host_root, lock_path, args.destination) if args.check else
              install(args.host_root, lock_path, args.destination, args.cache, source_cache=args.source_cache))
    print(json.dumps(result, indent=2, sort_keys=True))


if __name__ == "__main__":
    try:
        main()
    except (ValueError, KeyError, OSError, RuntimeError) as error:
        raise SystemExit(f"Hanlin SDK installation: {error}") from error
