#!/usr/bin/env python3
"""Delegate the explicit application profile to Hanlin's unchanged original installer.

This mode uses one canonical root package. It neither installs a second copy of
the four historical packages nor turns an application installation into their
old .pinkha-source.json receipt. An outer build owner must admit and retain the
original installer's real generator, resolver and native-artifact commands.
"""
from __future__ import annotations

import hashlib
import json
import os
from pathlib import Path, PurePosixPath
import re
import stat
import subprocess
import sys
import tempfile

REPOSITORY = "https://github.com/davidpovarsky/hanlin-ai.git"
SCHEMA = "pinkha-hanlin-original-application-source-v1"
MARKER = ".hanlin-sdk/pinkha-application-source.json"
INSTALLATION = ".hanlin-sdk/installation.json"
BOOTSTRAP = ("Scripts/SDK/install.py", "Scripts/SDK/native_artifacts.py")
GENERATED = ("Package.swift", "docs/agent-sdk/unified-package-manifest.json")
CACHE_NAMES = frozenset((".build", ".swiftpm"))


def require(condition: bool, message: str) -> None:
    if not condition:
        raise ValueError(message)


def digest(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def git_blob(data: bytes) -> str:
    return hashlib.sha1(b"blob " + str(len(data)).encode("ascii") + b"\0" + data).hexdigest()


def git(root: Path, *arguments: str) -> bytes:
    return subprocess.run(
        ["git", "--no-replace-objects", "-C", str(root), *arguments],
        check=True, stdout=subprocess.PIPE, stderr=subprocess.PIPE,
    ).stdout


def safe_relative(value: str) -> PurePosixPath:
    require(isinstance(value, str) and value and "\\" not in value,
            "An application source path must be a nonempty POSIX path")
    path = PurePosixPath(value)
    require(not path.is_absolute() and all(p not in ("", ".", "..") for p in value.split("/")),
            "An application source path escapes its root")
    return path


def identity(path: Path) -> tuple:
    value = path.lstat()
    return (value.st_dev, value.st_ino, value.st_mode, value.st_nlink,
            value.st_uid, value.st_gid, value.st_size, value.st_mtime_ns, value.st_ctime_ns)


def regular_bytes(path: Path) -> bytes:
    before = identity(path)
    require(stat.S_ISREG(before[2]), "Expected a regular original source file: " + str(path))
    with path.open("rb") as stream:
        opened = os.fstat(stream.fileno())
        require((opened.st_dev, opened.st_ino) == before[:2], "Original source changed while opening")
        data = stream.read()
    require(identity(path) == before and len(data) == before[6], "Original source changed while reading")
    return data


def file_ref(path: Path) -> dict:
    data = regular_bytes(path)
    return {"path": str(path), "bytes": len(data), "sha256": digest(data)}


def verify_blob(data: bytes, row: dict, path: str) -> None:
    require(set(row) == {"gitBlob", "bytes", "sha256"},
            "Unsupported original source identity: " + path)
    require(len(data) == row["bytes"] and digest(data) == row["sha256"]
            and git_blob(data) == row["gitBlob"], "Original source identity mismatch: " + path)


def read_contract(path: Path) -> tuple[dict, bytes]:
    raw = regular_bytes(path)
    value = json.loads(raw)
    require(value.get("schema") == SCHEMA and value.get("ready") is True,
            "The original application profile is not activated")
    require(value.get("repository") == REPOSITORY
            and re.fullmatch(r"[0-9a-f]{40}", value.get("revision", "")) is not None,
            "The application profile requires its exact canonical source commit")
    require(value.get("packageName") == "HanlinSDK"
            and value.get("destination") == "Dependencies/Hanlin",
            "The application profile must use the single canonical root package")
    products = value.get("products")
    require(isinstance(products, list) and products == sorted(set(products))
            and "HanlinApplication" in products
            and all(isinstance(p, str) and re.fullmatch(r"[A-Za-z][A-Za-z0-9_]*", p) for p in products),
            "The application profile requires exact public product names")
    require(set(value.get("bootstrap", {})) == set(BOOTSTRAP),
            "Only the original installer and its unchanged native helper may bootstrap")
    require(isinstance(value.get("manifestInputs"), dict)
            and len(value["manifestInputs"]) == 20
            and "Scripts/SDK/application_products.json" in value["manifestInputs"]
            and sum(p.startswith("Packages/") and p.endswith("/Package.swift")
                    for p in value["manifestInputs"]) == 19,
            "The profile must retain all nineteen original package manifests")
    for name, sha in value["manifestInputs"].items():
        safe_relative(name)
        require(isinstance(sha, str) and re.fullmatch(r"[0-9a-f]{64}", sha) is not None,
                "Invalid original manifest identity")
    required = value.get("requiredOriginalSource")
    require(isinstance(required, dict) and required,
            "The application profile requires its reviewed original SDK API source")
    for name, row in required.items():
        safe_relative(name)
        require(isinstance(row, dict) and set(row) == {"gitBlob", "bytes", "sha256"},
                "Invalid original SDK API source identity")
    return value, raw


def verify_bootstrap(checkout: Path, contract: dict) -> None:
    for name in BOOTSTRAP:
        verify_blob(regular_bytes(checkout / name), contract["bootstrap"][name], name)


def verify_manifest_inputs(checkout: Path, contract: dict) -> None:
    for name, expected in contract["manifestInputs"].items():
        require(digest(regular_bytes(checkout / name)) == expected,
                "An original package or application dependency manifest changed: " + name)


def verify_repository(checkout: Path, contract: dict) -> None:
    require(checkout.is_dir() and not checkout.is_symlink()
            and (checkout / ".git").is_dir() and not (checkout / ".git").is_symlink(),
            "An application profile cannot overwrite an unmanaged historical package snapshot")
    require(git(checkout, "rev-parse", "HEAD^{commit}").decode().strip() == contract["revision"],
            "The original application checkout has a different source commit")
    remote = git(checkout, "remote", "get-url", "origin").decode().strip()
    require(remote.removesuffix(".git").rstrip("/") == REPOSITORY.removesuffix(".git"),
            "The application checkout is not the canonical Hanlin repository")
    verify_bootstrap(checkout, contract)


def installed_inventory(checkout: Path) -> dict[str, dict]:
    """Retain the actual profile, source/resources and installed native members.

    Git internals, installer receipts and genuine SwiftPM caches are separate
    provenance. A tracked source may not hide behind one of those exclusions.
    Files are streamed and symlinks are recorded without following them.
    """
    tracked = {}
    for raw in git(checkout, "ls-files", "--stage", "-z").split(b"\0"):
        if not raw:
            continue
        head, name = raw.split(b"\t", 1)
        mode, blob, stage = head.decode("ascii").split(" ")
        name = name.decode("utf-8")
        relative = safe_relative(name)
        require(stage == "0", "The application checkout has unresolved source stages")
        require(relative.parts[0] not in (".git", ".hanlin-sdk")
                and not any(p in CACHE_NAMES for p in relative.parts),
                "Tracked source cannot be excluded as installation metadata")
        tracked[name] = {"mode": mode, "gitBlob": blob}

    rows = {}
    def walk(directory: Path) -> None:
        before_directory = identity(directory)
        require(stat.S_ISDIR(before_directory[2]), "An inventory directory changed type")
        for path in sorted(directory.iterdir()):
            relative = path.relative_to(checkout).as_posix()
            if path.name in CACHE_NAMES or (directory == checkout and path.name in (".git", ".hanlin-sdk")):
                continue
            before = identity(path)
            mode = stat.S_IMODE(before[2])
            if stat.S_ISLNK(before[2]):
                target = os.readlink(path)
                require(not os.path.isabs(target) and (path.parent / target).resolve().is_relative_to(checkout.resolve()),
                        "An installed symlink escapes the canonical application root")
                raw = os.fsencode(target)
                row = {"kind": "symlink", "mode": mode, "bytes": len(raw),
                       "sha256": digest(raw), "target": target}
            elif stat.S_ISDIR(before[2]):
                row = {"kind": "directory", "mode": mode}
                rows[relative] = row
                walk(path)
                require(identity(path) == before, "An installed directory changed during inventory")
                continue
            else:
                require(stat.S_ISREG(before[2]), "Unsupported installed native or source file type")
                checksum = hashlib.sha256()
                size = 0
                with path.open("rb") as stream:
                    opened = os.fstat(stream.fileno())
                    require((opened.st_dev, opened.st_ino) == before[:2], "Installed file changed while opening")
                    while chunk := stream.read(1024 * 1024):
                        checksum.update(chunk)
                        size += len(chunk)
                require(size == before[6], "Installed file size changed during inventory")
                row = {"kind": "file", "mode": mode, "bytes": size, "sha256": checksum.hexdigest()}
            require(identity(path) == before, "Installed file changed during inventory")
            if relative in tracked:
                row["originalSource"] = tracked[relative]
            rows[relative] = row
        require(identity(directory) == before_directory, "Installation membership changed during inventory")
    walk(checkout)
    return dict(sorted(rows.items()))


def invoke_original(installer: Path, root: Path, lock_path: Path,
                    cache: Path | None, *, check: bool) -> dict:
    argv = [sys.executable, str(installer), "--host-root", str(root),
            "--lock", str(lock_path), "--destination", "Dependencies/Hanlin"]
    if check:
        argv.append("--check")
    else:
        require(cache is not None and cache.is_absolute(), "The original installer requires an explicit owned cache")
        argv.extend(("--cache", str(cache)))
    environment = dict(os.environ)
    environment["PYTHONDONTWRITEBYTECODE"] = "1"
    result = subprocess.run(argv, check=True, stdout=subprocess.PIPE, env=environment)
    value = json.loads(result.stdout)
    require(value.get("state") == "installed" and value.get("packageName") == "HanlinSDK",
            "The unchanged original installer did not establish the application profile")
    return value


def inspect_application(root: Path, contract: dict, contract_raw: bytes,
                        installer: Path, lock_path: Path) -> dict:
    checkout = root / "Dependencies/Hanlin"
    verify_repository(checkout, contract)
    result = invoke_original(installer, root, lock_path, None, check=True)
    require(result.get("revision") == contract["revision"]
            and result.get("products") == contract["products"],
            "The original installation receipt has a different source/product scope")
    verify_manifest_inputs(checkout, contract)
    for name, row in contract["requiredOriginalSource"].items():
        verify_blob(regular_bytes(checkout / name), row, name)
        require(git(checkout, "rev-parse", "HEAD:" + name).decode().strip() == row["gitBlob"],
                "The reviewed original SDK API is not committed in the selected source")
    metadata = json.loads(regular_bytes(checkout / GENERATED[1]))
    require(metadata.get("applicationModule") == "AI_Hanlin"
            and metadata.get("selectedProducts") == contract["products"]
            and metadata.get("localPackageEdgesRemaining") == 0,
            "The genuine generated profile is not the single original application graph")
    require(metadata.get("inputs") == contract["manifestInputs"],
            "Genuine generation did not consume the exact nineteen original manifests")
    require(isinstance(metadata.get("applicationSourceCount"), int)
            and metadata["applicationSourceCount"] > 0
            and (checkout / "AI_HLY/Downstream/SDK/HanlinApplicationContext.swift").is_file(),
            "The original application source/resources are absent")
    native_receipt = checkout / ".hanlin-sdk/native-artifacts-installed.json"
    return {
        "schema": SCHEMA, "mode": "application-v1",
        "repository": contract["repository"], "revision": contract["revision"],
        "packageName": "HanlinSDK", "products": contract["products"],
        "contractSHA256": digest(contract_raw),
        "originalInstallation": file_ref(checkout / INSTALLATION),
        "originalNativeInstallation": file_ref(native_receipt) if result.get("managedNativeTargets") else None,
        "generated": {name: file_ref(checkout / name) for name in GENERATED},
        "applicationSourceCount": metadata["applicationSourceCount"],
        "inventory": installed_inventory(checkout),
        "excludedInstallationMetadata": [".git", ".hanlin-sdk", "**/.build", "**/.swiftpm"],
        "acceptance": "ORIGINAL_INSTALLATION_AND_PHYSICAL_SOURCE_INVENTORY_ONLY",
    }


def materialize_application(root: Path, source: Path | None, contract_path: Path,
                            cache: Path | None, *, check: bool) -> dict:
    root = root.resolve(strict=True)
    contract, raw = read_contract(contract_path)
    checkout = root / "Dependencies/Hanlin"
    # The original installer must not make a previously unreviewed host-source
    # .gitignore edit merely to install its dependency.
    git(root, "check-ignore", "--quiet", "--", "Dependencies/Hanlin/")
    if checkout.exists():
        verify_repository(checkout, contract)
    require(check or source is not None, "Application preparation requires an immutable canonical source repository")
    if not check:
        source = source.resolve(strict=True)
        require(git(source, "rev-parse", contract["revision"] + "^{commit}").decode().strip()
                == contract["revision"], "The supplied source lacks the selected application commit")
        bootstrap = {name: git(source, "show", contract["revision"] + ":" + name) for name in BOOTSTRAP}
        for name, body in bootstrap.items():
            verify_blob(body, contract["bootstrap"][name], name)
    else:
        bootstrap = {name: regular_bytes(checkout / name) for name in BOOTSTRAP}
        for name, body in bootstrap.items():
            verify_blob(body, contract["bootstrap"][name], name)

    # No --source-cache: the original installer owns its independent canonical
    # checkout, without alternates borrowing this temporary bootstrap or source.
    with tempfile.TemporaryDirectory(prefix="pinkha-original-hanlin-installer-") as temporary:
        stage = Path(temporary)
        for name, body in bootstrap.items():
            path = stage / name
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_bytes(body)
        lock_path = stage / "HanlinSDK.lock.json"
        lock_path.write_text(json.dumps({"revision": contract["revision"], "products": contract["products"]},
                                        indent=2) + "\n", encoding="utf-8")
        installer = stage / BOOTSTRAP[0]
        marker = checkout / MARKER
        if marker.exists():
            previous = json.loads(regular_bytes(marker))
            observed = inspect_application(root, contract, raw, installer, lock_path)
            require(previous == observed, "The preserved application installation differs from its full inventory")
            return observed
        require(not check, "No actual original application installation marker exists")
        invoke_original(installer, root, lock_path, cache, check=False)
        observed = inspect_application(root, contract, raw, installer, lock_path)
        # Create only after both unchanged original validators and the complete
        # physical inventory succeed; interrupted installer receipts remain literal.
        with marker.open("x", encoding="utf-8") as stream:
            json.dump(observed, stream, indent=2, sort_keys=True)
            stream.write("\n")
        require(json.loads(regular_bytes(marker)) == observed, "Application inventory readback differs")
        return observed
