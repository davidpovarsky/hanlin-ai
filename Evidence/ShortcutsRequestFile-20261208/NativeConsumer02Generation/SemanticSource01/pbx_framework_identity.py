"""Read-only semantic identity check for an original Xcode project framework reference.

The caller obtains the project dictionary with Apple's original plutil. This module
does not generate a project, launch Xcode, edit files, or accept native build results.
"""
from pathlib import Path
import hashlib
import os
import stat


def _require(condition, message):
    if not condition:
        raise ValueError(message)


def _sha256(path):
    digest = hashlib.sha256()
    with path.open("rb") as stream:
        for block in iter(lambda: stream.read(1024 * 1024), b""):
            digest.update(block)
    return digest.hexdigest()


def validate_framework_reference(project, project_directory, expected_framework, expected_files):
    """Resolve sourceTree/group ancestry and require the exact verified framework."""
    source_root = Path(project_directory)
    expected = Path(expected_framework)
    _require(source_root.is_absolute(), "Project directory must be absolute")
    _require(expected.is_absolute(), "Expected framework must be absolute")
    _require(str(expected) == os.path.normpath(str(expected)), "Expected path must be canonical")
    objects = project.get("objects")
    _require(isinstance(objects, dict), "Missing PBX objects")
    project_object = objects.get(project.get("rootObject"), {})
    _require(project_object.get("isa") == "PBXProject", "Invalid PBX project root")
    main_group = project_object.get("mainGroup")
    _require(objects.get(main_group, {}).get("isa") == "PBXGroup", "Invalid main group")

    matches = [
        (identifier, item) for identifier, item in objects.items()
        if item.get("isa") == "PBXFileReference"
        and (item.get("name") == expected.name or Path(item.get("path", "")).name == expected.name)
    ]
    _require(len(matches) == 1, "Expected exactly one framework file reference")
    file_id, reference = matches[0]
    _require(reference.get("lastKnownFileType", reference.get("explicitFileType")) == "wrapper.framework",
             "Reference is not a framework")
    parents = {}
    for identifier, item in objects.items():
        if item.get("isa") in {"PBXGroup", "PBXVariantGroup", "XCVersionGroup"}:
            for child in item.get("children", []):
                parents.setdefault(child, []).append(identifier)
    ancestry = []

    def resolve(identifier, visiting):
        _require(identifier not in visiting, "Cyclic PBX group ancestry")
        item = objects.get(identifier)
        _require(isinstance(item, dict), "Missing PBX ancestry object")
        _require(item.get("isa") in {"PBXFileReference", "PBXGroup", "PBXVariantGroup", "XCVersionGroup"},
                 "Unsupported PBX ancestry object")
        raw = item.get("path", "")
        _require(isinstance(raw, str) and "\x00" not in raw and "$" not in raw,
                 "Unsupported dynamic or invalid PBX path")
        tree = item.get("sourceTree")
        if tree == "<group>":
            _require(not Path(raw).is_absolute(), "Absolute path mislabeled as group relative")
            if identifier == main_group:
                _require(not parents.get(identifier), "Main group has a parent")
                base = source_root
            else:
                owners = parents.get(identifier, [])
                _require(len(owners) == 1, "Missing or ambiguous PBX group parent")
                base = resolve(owners[0], visiting | {identifier})
        elif tree == "SOURCE_ROOT":
            base = source_root
        elif tree == "<absolute>":
            _require(Path(raw).is_absolute(), "Nonabsolute PBX absolute reference")
            base = Path("/")
        else:
            raise ValueError("Unsupported PBX sourceTree: " + str(tree))
        ancestry.append({"id": identifier, "isa": item["isa"], "sourceTree": tree, "path": raw})
        return Path(os.path.normpath(str(base / raw)))

    resolved = resolve(file_id, set())
    _require(resolved == expected, "Resolved framework is not the expected producer target")
    _require(resolved.resolve(strict=True) == expected, "Framework path contains a symbolic-link alias")
    _require(stat.S_ISDIR(resolved.lstat().st_mode) and not resolved.is_symlink(),
             "Framework must be a real directory")
    _require(bool(expected_files), "Missing original framework file identities")
    verified = []
    expected_paths = set()
    for row in expected_files:
        path = Path(row["path"])
        _require(path.is_relative_to(expected) and ".." not in path.parts,
                 "Expected file escapes the framework")
        _require(path not in expected_paths, "Duplicate expected framework file")
        expected_paths.add(path)
        metadata = path.lstat()
        _require(stat.S_ISREG(metadata.st_mode) and not path.is_symlink(),
                 "Framework payload must be a regular non-symlink file")
        _require(path.resolve(strict=True) == path, "Framework payload has a symbolic-link ancestor")
        _require(metadata.st_size == row["bytes"], "Framework payload size differs")
        _require(stat.S_IMODE(metadata.st_mode) == row["mode"], "Framework payload mode differs")
        _require(_sha256(path) == row["sha256"], "Framework payload hash differs")
        verified.append({key: row[key] for key in ("path", "bytes", "mode", "sha256")})
    entries = list(expected.rglob("*"))
    _require(all(not path.is_symlink() for path in entries), "Framework tree contains a symbolic link")
    _require({path for path in entries if path.is_file()} == expected_paths,
             "Framework payload set differs")
    return {
        "fileReferenceID": file_id,
        "rawPath": reference.get("path"),
        "sourceTree": reference.get("sourceTree"),
        "ancestorResolution": ancestry,
        "resolvedFramework": str(resolved),
        "verifiedFiles": verified,
        "scope": "Project reference and existing file identity only; no native acceptance",
    }
