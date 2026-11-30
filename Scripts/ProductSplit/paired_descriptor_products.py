"""Read-only, same-build descriptor closure for the original 25/29/26 route.

No Xcode, simulator, Git, subprocess or test launch occurs in this module. A
descriptor is never rewritten. Unsupported dependency locations require an
explicit same-run physical profile; local format documentation is not evidence
that a hosted product or an injected simulator library has been qualified.
"""
from pathlib import Path
import base64
import copy
import datetime
import gzip
import hashlib
import json
import math
import os
import plistlib
import platform
import re
import shutil
import stat
import struct
import time
import xml.etree.ElementTree as ET


LIMITS = {"seconds": 120, "descriptorBytes": 1048576, "candidates": 32,
          "nodes": 200000, "depth": 64, "links": 40,
          "evidenceBytes": 33554432, "chunkBytes": 1048576}
SCHEMES = {"miniapps": "HanlinMiniApps", "hanlin": "AI_HLY"}
FAMILIES = {
    "miniapps": {"unit": "HanlinMiniAppsTests", "ui": "HanlinMiniAppsUITests",
                 "app": "HanlinMiniApps.app", "bundle": "com.itorah.hanlinminiapps"},
    "hanlin": {"unit": "AI_HLYTests", "ui": "AI_HLYUITests",
               "app": "AI_Hanlin.app", "bundle": "com.itorah.chavrusachat"}}
PHASES = {"runtime25": ("miniapps", 2400), "paired29": ("hanlin", 2100),
          "extra26": ("miniapps", 2400)}
SCHEME_PATHS = tuple("AI_HLY.xcodeproj/xcshareddata/xcschemes/" + name + ".xcscheme"
                     for name in SCHEMES.values())
RUNTIME_IMAGES = ("/usr/lib/libRPAC.dylib", "/usr/lib/libMainThreadChecker.dylib")
TARGET_KEYS = frozenset("""
BlueprintName BlueprintIdentifier BlueprintProviderName BlueprintProviderRelativePath
ProductModuleName TestBundlePath TestHostPath UITargetAppPath TestHostBundleIdentifier
UITargetAppBundleIdentifier TestBundleBundleIdentifier IsUITestBundle IsAppHostedTestBundle
EnvironmentVariables TestingEnvironmentVariables UITargetAppEnvironmentVariables
CommandLineArguments UITargetAppCommandLineArguments DependentProductPaths
SkipTestIdentifiers OnlyTestIdentifiers ParallelizationEnabled InProcessParallelizationEnabled
TestExecutionOrdering TestLanguage TestRegion SystemAttachmentLifetime UserAttachmentLifetime
UITargetAppMainThreadCheckerEnabled GatherLocalizableStringsData BaselinePath
TreatMissingBaselinesAsFailures UseDestinationArtifacts TestBundleDestinationRelativePath
BundleIdentifiersForCrashReportEmphasis DefaultTestExecutionTimeAllowance
MaximumTestExecutionTimeAllowance DiagnosticCollectionPolicy IsMemoryTaggingAddressSanitizerEnabled
PreferredScreenCaptureFormat ProcessNamesForCrashReportCollection RunOrder TestInteropMode
TestTimeoutsEnabled ToolchainsSettingValue DisablePerformanceMetrics TestExecutionTimeAllowance
""".split())
PATH_ENV_KEYS = frozenset(("DYLD_FRAMEWORK_PATH", "DYLD_LIBRARY_PATH", "DYLD_INSERT_LIBRARIES",
                          "__XCODE_BUILT_PRODUCTS_DIR_PATHS", "__XPC_DYLD_FRAMEWORK_PATH",
                          "__XPC_DYLD_LIBRARY_PATH"))


def require(value, message):
    if not value:
        raise RuntimeError("Original descriptor closure: " + message)


def encoded(value):
    def typed(item):
        if type(item) is bytes:
            return {"$plistType": "data", "base64": base64.b64encode(item).decode()}
        if type(item) is datetime.datetime:
            return {"$plistType": "date", "iso8601": item.isoformat()}
        raise TypeError("Unsupported property-list projection: " + type(item).__name__)
    return (json.dumps(value, sort_keys=True, separators=(",", ":"), allow_nan=False, default=typed) + "\n").encode()


def digest(value):
    return hashlib.sha256(encoded(value)).hexdigest()


def stable_identity(value):
    # Reading may change access time; every content/ownership identity stays bound.
    return [value.st_dev, value.st_ino, value.st_mode, value.st_uid, value.st_gid,
            value.st_nlink, value.st_size, str(value.st_mtime_ns), str(value.st_ctime_ns)]


class Guard:
    """A new read allowance can only consume an existing, finite deadline."""
    def __init__(self, remaining, limits=None, clock=time.monotonic):
        self.limits = dict(LIMITS if limits is None else limits)
        require(set(self.limits) == set(LIMITS) and all(type(v) is int and 0 < v <= LIMITS[k]
                for k, v in self.limits.items()), "unreviewed guard limit")
        self.remaining, self.clock = remaining, clock
        available = remaining()
        require(type(available) in (int, float) and math.isfinite(available) and available > 0,
                "the original applicable deadline is exhausted")
        self.end = clock() + min(self.limits["seconds"], available)
        self.nodes = 0

    def check(self):
        require(self.clock() < self.end and self.remaining() > 0,
                "read guard exhausted the original applicable deadline")

    def node(self):
        self.check()
        self.nodes += 1
        require(self.nodes <= self.limits["nodes"], "product node limit")


def open_directory(path):
    """Anchor every existing ancestor; no symlink is followed by open()."""
    path = Path(path)
    require(path.is_absolute() and ".." not in path.parts, "noncanonical directory")
    fd = os.open(path.anchor, os.O_RDONLY | os.O_DIRECTORY | os.O_NOFOLLOW)
    try:
        for name in path.parts[1:]:
            before = os.stat(name, dir_fd=fd, follow_symlinks=False)
            require(stat.S_ISDIR(before.st_mode), "directory ancestor is a link or special node")
            child = os.open(name, os.O_RDONLY | os.O_DIRECTORY | os.O_NOFOLLOW, dir_fd=fd)
            try:
                require(stable_identity(os.fstat(child)) == stable_identity(before), "ancestor replaced")
            except BaseException:
                os.close(child)
                raise
            os.close(fd)
            fd = child
        return fd
    except BaseException:
        os.close(fd)
        raise


def read_file(path, guard, maximum=None):
    path = Path(path)
    guard.check()
    parent = open_directory(path.parent)
    try:
        before = os.stat(path.name, dir_fd=parent, follow_symlinks=False)
        require(stat.S_ISREG(before.st_mode), "required regular input absent: " + str(path))
        require(maximum is None or before.st_size <= maximum, "input byte limit: " + str(path))
        fd = os.open(path.name, os.O_RDONLY | os.O_NOFOLLOW, dir_fd=parent)
        try:
            require(stable_identity(os.fstat(fd)) == stable_identity(before), "input replaced at open")
            content, size = [], 0
            while True:
                guard.check()
                block = os.read(fd, guard.limits["chunkBytes"])
                if not block:
                    break
                size += len(block)
                require(maximum is None or size <= maximum, "input grew beyond byte limit")
                content.append(block)
            require(stable_identity(os.fstat(fd)) == stable_identity(before), "input changed while read")
        finally:
            os.close(fd)
        require(stable_identity(os.stat(path.name, dir_fd=parent, follow_symlinks=False))
                == stable_identity(before), "input path replaced after read")
        require(stable_identity(path.lstat()) == stable_identity(before), "anchored input path replaced")
    finally:
        os.close(parent)
    guard.check()
    raw = b"".join(content)
    return raw, {"path": str(path), "bytes": len(raw), "sha256": hashlib.sha256(raw).hexdigest(),
                 "identity": stable_identity(before)}


class Snapshot:
    """Finite physical census with explicit, contained link edges."""
    def __init__(self, roots, guard):
        self.roots = tuple(Path(p) for p in roots)
        require(self.roots and len(set(self.roots)) == len(self.roots), "duplicate/missing allowed root")
        self.guard, self.rows, self.link_edges, self.root_identities = guard, {}, {}, {}
        for root in self.roots:
            fd = open_directory(root)
            try:
                self.root_identities[str(root)] = stable_identity(os.fstat(fd))
            finally:
                os.close(fd)

    def allowed(self, path):
        return any(path == root or path.is_relative_to(root) for root in self.roots)

    def canonical(self, path):
        path = Path(path)
        require(path.is_absolute() and self.allowed(path), "dependency outside admitted roots: " + str(path))
        seen = set()
        for _ in range(self.guard.limits["links"] + 1):
            self.guard.check()
            require(str(path) not in seen, "dependency link cycle")
            seen.add(str(path))
            current, found = Path(path.anchor), False
            for index, part in enumerate(path.parts[1:], 1):
                current /= part
                st = current.lstat()
                if stat.S_ISLNK(st.st_mode):
                    parent = open_directory(current.parent)
                    try:
                        link = os.readlink(current.name, dir_fd=parent)
                        require(stable_identity(os.stat(current.name, dir_fd=parent, follow_symlinks=False))
                                == stable_identity(st), "link changed while read")
                    finally:
                        os.close(parent)
                    target = Path(link) if os.path.isabs(link) else current.parent / link
                    edge = {"path": str(current), "identity": stable_identity(st), "link": link,
                            "target": os.path.normpath(target)}
                    if str(current) in self.link_edges:
                        require(self.link_edges[str(current)] == edge, "dependency link identity changed")
                    else:
                        self.guard.node()
                        self.link_edges[str(current)] = edge
                    target = Path(os.path.normpath(target.joinpath(*path.parts[index + 1:])))
                    require(self.allowed(target), "dependency link escapes admitted roots")
                    path, found = target, True
                    break
            if not found:
                require(self.allowed(path), "canonical path escaped")
                return path
        raise RuntimeError("Original descriptor closure: link-depth limit")

    def add(self, path, ancestors=(), depth=0):
        path = Path(path)
        self.guard.check()
        require(depth <= self.guard.limits["depth"] and self.allowed(path), "tree boundary/depth limit")
        # Canonicalize only parent aliases. A leaf symlink is itself retained.
        parent_path = self.canonical(path.parent) if path not in self.roots else path.parent
        physical = parent_path / path.name
        if str(physical) in self.rows:
            require(self.rows[str(physical)]["kind"] != "directory" or physical not in ancestors,
                    "directory cycle")
            return
        parent = open_directory(parent_path)
        try:
            before = os.stat(path.name, dir_fd=parent, follow_symlinks=False)
            self.guard.node()
            row = {"path": str(physical), "identity": stable_identity(before)}
            if stat.S_ISLNK(before.st_mode):
                link = os.readlink(path.name, dir_fd=parent)
                resolved = self.canonical(physical)
                require(resolved not in ancestors, "cycle through directory link")
                row.update(kind="symlink", link=link, resolved=str(resolved))
                self.rows[str(physical)] = row
                self.add(resolved, ancestors, depth + 1)
            elif stat.S_ISDIR(before.st_mode):
                fd = os.open(path.name, os.O_RDONLY | os.O_DIRECTORY | os.O_NOFOLLOW, dir_fd=parent)
                try:
                    require(stable_identity(os.fstat(fd)) == stable_identity(before), "directory replaced at open")
                    children = sorted(os.listdir(fd))
                    row.update(kind="directory", children=children)
                    self.rows[str(physical)] = row
                    for child in children:
                        require(child not in (".", "..") and "/" not in child, "invalid child name")
                        self.add(physical / child, (*ancestors, physical), depth + 1)
                    require(sorted(os.listdir(fd)) == children, "directory membership changed")
                    require(stable_identity(os.fstat(fd)) == stable_identity(before), "directory changed")
                finally:
                    os.close(fd)
            elif stat.S_ISREG(before.st_mode):
                fd = os.open(path.name, os.O_RDONLY | os.O_NOFOLLOW, dir_fd=parent)
                try:
                    require(stable_identity(os.fstat(fd)) == stable_identity(before), "file replaced at open")
                    sha, size = hashlib.sha256(), 0
                    while True:
                        self.guard.check()
                        block = os.read(fd, self.guard.limits["chunkBytes"])
                        if not block:
                            break
                        sha.update(block)
                        size += len(block)
                    require(stable_identity(os.fstat(fd)) == stable_identity(before), "file changed while read")
                finally:
                    os.close(fd)
                row.update(kind="file", bytes=size, sha256=sha.hexdigest())
                self.rows[str(physical)] = row
            else:
                raise RuntimeError("Original descriptor closure: unsupported product node type")
            require(stable_identity(os.stat(path.name, dir_fd=parent, follow_symlinks=False))
                    == stable_identity(before), "node path changed after read")
            require(stable_identity(physical.lstat()) == stable_identity(before), "anchored node path replaced")
        finally:
            os.close(parent)


def parse_descriptor(raw):
    document = plistlib.loads(raw)
    require(type(document) is dict, "descriptor is not a property-list dictionary")
    metadata = document.get("__xctestrun_metadata__")
    require(metadata is None or type(metadata) is dict, "invalid descriptor metadata")
    version = 1 if metadata is None else metadata.get("FormatVersion")
    require(type(version) is int and version in (1, 2), "unsupported descriptor format")
    if version == 1:
        require("TestConfigurations" not in document, "v2 configurations in a v1 descriptor")
        configurations = [{"Name": "v1", "TestTargets": [value for key, value in document.items()
                           if not key.startswith("__") and key != "CodeCoverageBuildableInfos"]}]
    else:
        require(set(document) <= {"TestPlan", "TestConfigurations", "CodeCoverageBuildableInfos",
                                  "__xctestrun_metadata__"}, "unknown top-level v2 field")
        configurations = document.get("TestConfigurations")
        require(type(configurations) is list and configurations, "missing v2 configurations")
    require(all(type(c) is dict and set(c) <= {"Name", "IsEnabled", "TestTargets"}
                and isinstance(c.get("Name"), str) and c["Name"]
                and type(c.get("IsEnabled", True)) is bool for c in configurations),
            "unknown/ill-typed configuration")
    require(len({c["Name"] for c in configurations}) == len(configurations), "duplicate configuration")
    active = [c for c in configurations if c.get("IsEnabled", True)]
    require(len(active) == 1, "original once-per-case route needs one enabled configuration")
    targets = active[0].get("TestTargets")
    require(type(targets) is list and targets and all(type(t) is dict for t in targets), "missing test targets")
    require(all(isinstance(t.get("BlueprintName"), str) and t["BlueprintName"] for t in targets)
            and len({t["BlueprintName"] for t in targets}) == len(targets), "ambiguous target identity")
    return {"format": version, "raw": document, "configuration": active[0]["Name"], "targets": targets}


def scheme_source(root, scheme, guard):
    path = root / ("AI_HLY.xcodeproj/xcshareddata/xcschemes/" + scheme + ".xcscheme")
    raw, record = read_file(path, guard, 1048576)
    tree = ET.fromstring(raw)
    action = tree.find("TestAction")
    require(action is not None and action.get("buildConfiguration") == "Debug", "original Debug TestAction missing")
    require(not list(action.findall(".//ExecutionAction")), "unprofiled test execution action")
    refs = action.findall("./Testables/TestableReference")
    targets = {}
    for item in refs:
        ref = item.find("BuildableReference")
        require(ref is not None and ref.get("ReferencedContainer") == "container:AI_HLY.xcodeproj",
                "foreign scheme test product")
        name = ref.get("BlueprintName")
        require(name and name not in targets, "duplicate scheme test target")
        targets[name] = {"attributes": dict(item.attrib), "reference": dict(ref.attrib)}
    # Test plans need their actual source/profile, not metadata guessed from a filename.
    plans = action.findall("./TestPlans/TestPlanReference")
    plan_records = []
    for plan in plans:
        reference = plan.get("reference", "")
        require(reference.startswith("container:") and ".." not in Path(reference[10:]).parts,
                "unsupported test-plan location")
        plan_raw, plan_record = read_file(root / reference[10:], guard, 1048576)
        plan_document = json.loads(plan_raw)
        require(type(plan_document) is dict, "invalid test-plan source")
        plan_records.append({"reference": dict(plan.attrib), "record": plan_record, "value": plan_document})
    require(targets and not plan_records, "test-plan target association requires a reviewed actual profile")
    return {"record": record, "targets": targets, "testAction": dict(action.attrib), "plans": plan_records}


def expand_path(value, descriptor, host=None, bundle=None, platforms=None, shared=None):
    require(isinstance(value, str) and value and "\x00" not in value, "missing/invalid descriptor path")
    substitutions = {"__TESTROOT__": str(descriptor.parent)}
    substitutions.update({key: str(path) for key, path in (("__TESTHOST__", host), ("__TESTBUNDLE__", bundle),
                          ("__PLATFORMS__", platforms), ("__SHAREDFRAMEWORKS__", shared)) if path is not None})
    for key, replacement in substitutions.items():
        value = value.replace(key, replacement)
    require(not re.search(r"__[A-Z_]+__", value) and ".." not in Path(value).parts,
            "unresolved placeholder or path traversal")
    path = Path(value)
    return path if path.is_absolute() else descriptor.parent / path


def environment_identity(environment):
    require(type(environment) is dict and all(type(k) is str and type(v) is str
            for k, v in environment.items()), "invalid inherited environment")
    # No credentials/environment values are emitted. Empty and absent remain different.
    return {"keys": len(environment), "sha256": digest(environment)}


def authority_path(path, guard):
    """Resolve only an explicit tool/runtime authority, retaining each link."""
    path = Path(path)
    require(path.is_absolute() and ".." not in path.parts, "invalid authority path")
    edges, seen = [], set()
    for _ in range(guard.limits["links"] + 1):
        require(str(path) not in seen, "authority path cycle")
        seen.add(str(path))
        current, found = Path(path.anchor), False
        for index, name in enumerate(path.parts[1:], 1):
            guard.check()
            current /= name
            parent = open_directory(current.parent)
            try:
                before = os.stat(name, dir_fd=parent, follow_symlinks=False)
                if stat.S_ISLNK(before.st_mode):
                    link = os.readlink(name, dir_fd=parent)
                    require(stable_identity(os.stat(name, dir_fd=parent, follow_symlinks=False))
                            == stable_identity(before), "authority alias changed")
                    edges.append({"path": str(current), "identity": stable_identity(before), "link": link})
                    target = Path(link) if os.path.isabs(link) else current.parent / link
                    path = Path(os.path.normpath(target.joinpath(*path.parts[index + 1:])))
                    found = True
                    break
            finally:
                os.close(parent)
        if not found:
            return path, edges
    raise RuntimeError("Original descriptor closure: authority link-depth limit")


def macho_identity(path, guard, architecture, install_name=None):
    """Read bounded load commands; the full file digest is in the snapshot."""
    path = Path(path)
    parent = open_directory(path.parent)
    try:
        before = os.stat(path.name, dir_fd=parent, follow_symlinks=False)
        require(stat.S_ISREG(before.st_mode), "Mach-O input is not regular")
        fd = os.open(path.name, os.O_RDONLY | os.O_NOFOLLOW, dir_fd=parent)
        try:
            require(stable_identity(os.fstat(fd)) == stable_identity(before), "Mach-O replaced")
            def part(offset, size):
                guard.check()
                require(0 <= offset and 0 < size <= 1048576 and offset + size <= before.st_size,
                        "Mach-O load-command bounds")
                value = os.pread(fd, size, offset)
                require(len(value) == size, "Mach-O short read")
                return value
            prefix = part(0, 8)
            magic = struct.unpack_from(">I", prefix)[0]
            if magic in (0xcafebabe, 0xcafebabf):
                count = struct.unpack_from(">I", prefix, 4)[0]
                require(0 < count <= 8, "unsupported Mach-O architecture count")
                stride = 32 if magic == 0xcafebabf else 20
                table = part(8, count * stride)
                slices = []
                for index in range(count):
                    fields = struct.unpack_from(">iiQQII" if stride == 32 else ">iiIII", table, index * stride)
                    slices.append((fields[2], fields[3]))
            else:
                slices = [(0, before.st_size)]
            cpu = {"arm64": 0x100000c, "x86_64": 0x1000007}.get(architecture)
            require(cpu is not None, "unprofiled simulator architecture")
            selected = []
            for offset, size in slices:
                require(size >= 32 and offset + size <= before.st_size, "invalid Mach-O slice")
                header = part(offset, 32)
                fields = struct.unpack("<IiiIIIII", header)
                require(fields[0] == 0xfeedfacf, "unprofiled Mach-O header")
                if fields[1] != cpu:
                    continue
                ncmds, command_bytes = fields[4:6]
                require(ncmds <= 512 and command_bytes <= size - 32, "invalid Mach-O commands")
                raw = part(offset + 32, command_bytes)
                position, names, versions, uuids = 0, [], [], []
                for _ in range(ncmds):
                    require(position + 8 <= len(raw), "truncated Mach-O command")
                    command, length = struct.unpack_from("<II", raw, position)
                    require(length >= 8 and position + length <= len(raw), "invalid Mach-O command size")
                    if command == 0xd:
                        require(length >= 24, "truncated install name")
                        name_offset = struct.unpack_from("<I", raw, position + 8)[0]
                        require(24 <= name_offset < length, "invalid install-name offset")
                        end = raw.find(b"\0", position + name_offset, position + length)
                        require(end >= 0, "unterminated install name")
                        names.append(raw[position + name_offset:end].decode("utf-8"))
                    elif command == 0x32:
                        require(length >= 24, "truncated platform command")
                        values = struct.unpack_from("<IIII", raw, position + 8)
                        require(length == 24 + values[3] * 8, "invalid platform tools")
                        versions.append({"platform": values[0], "minOS": values[1], "sdk": values[2]})
                    elif command == 0x1b:
                        require(length == 24, "invalid image UUID")
                        uuids.append(raw[position + 8:position + 24].hex())
                    position += length
                require(position == len(raw) and len(versions) == 1 and versions[0]["platform"] == 7,
                        "selected image is not an unambiguous iOS Simulator product")
                require(install_name is None or names == [install_name], "runtime image install name differs")
                selected.append({"architecture": architecture, "cpuType": cpu, "cpuSubtype": fields[2],
                                 "fileType": fields[3], "flags": fields[6], "installNames": names,
                                 "versions": versions, "UUIDs": uuids,
                                 "loadCommandsSHA256": hashlib.sha256(header + raw).hexdigest()})
            require(len(selected) == 1, "selected Mach-O architecture missing or ambiguous")
            require(stable_identity(os.fstat(fd)) == stable_identity(before), "Mach-O changed while read")
        finally:
            os.close(fd)
        require(stable_identity(path.lstat()) == stable_identity(before), "Mach-O path replaced")
    finally:
        os.close(parent)
    return selected[0]


def runtime_profile(evidence, state, inputs, guard):
    """Use the original simctl record and actual selected runtime, no new CLI."""
    raw, listing = read_file(evidence / "runtimes.json", guard, 1048576)
    rows = [row for row in json.loads(raw)["runtimes"] if row.get("identifier") == state["runtime"]]
    require(len(rows) == 1, "selected runtime absent/ambiguous in original observation")
    runtime = rows[0]
    require(runtime.get("isAvailable") is True and runtime.get("platform", "iOS") == "iOS"
            and runtime.get("version") == state["simulator_runtime_selection"]["runtime_version"]
            and runtime.get("buildversion"), "original selected runtime profile differs")
    bundle, bundle_aliases = authority_path(runtime["bundlePath"], guard)
    root, root_aliases = authority_path(runtime["runtimeRoot"], guard)
    require(root == bundle / "Contents/Resources/RuntimeRoot", "runtime root is outside its actual bundle")
    records, values = {}, {}
    for name, path in (("bundle", bundle / "Contents/Info.plist"),
                       ("system", root / "System/Library/CoreServices/SystemVersion.plist"),
                       ("profile", bundle / "Contents/Resources/profile.plist")):
        data, records[name] = read_file(path, guard, 1048576)
        values[name] = plistlib.loads(data)
    require(values["bundle"].get("CFBundleIdentifier") == runtime["identifier"]
            and values["system"].get("ProductBuildVersion") == runtime["buildversion"]
            and values["system"].get("ProductVersion") == runtime["version"]
            and values["profile"].get("defaultVersionString") == runtime["version"]
            and values["profile"].get("platformIdentifier") == "com.apple.platform.iphonesimulator",
            "physical runtime metadata disagrees with selected runtime")
    architecture = platform.machine()
    require(architecture in runtime.get("supportedArchitectures", [])
            and architecture in values["profile"].get("supportedArchs", []), "runtime/host architecture differs")
    sdk, sdk_aliases = authority_path(inputs["toolchain"]["sdk"].strip(), guard)
    require("Platforms" in sdk.parts, "original SDK has no platform authority")
    platforms = Path(*sdk.parts[:sdk.parts.index("Platforms") + 1])
    require(sdk.is_relative_to(platforms / "iPhoneSimulator.platform/Developer/SDKs"), "wrong platform SDK")
    platform_info, platform_record = read_file(platforms / "iPhoneSimulator.platform/Info.plist", guard, 1048576)
    require(plistlib.loads(platform_info).get("CFBundleIdentifier") == "com.apple.platform.iphonesimulator",
            "installed platform identity differs")
    return {"listing": listing, "runtime": {key: runtime[key] for key in
             ("identifier", "version", "buildversion", "runtimeRoot", "bundlePath", "supportedArchitectures")},
            "root": str(root), "bundle": str(bundle), "architecture": architecture,
            "metadata": records, "values": values, "aliases": bundle_aliases + root_aliases + sdk_aliases,
            "platforms": str(platforms), "platformInfo": platform_record,
            "shared": str(platforms.parent.parent / "SharedFrameworks")}


def external_dependency(path, literal, snapshot, profile, inserted):
    """Only the observed platform search roots or two named runtime images."""
    path, root = Path(path), Path(profile["root"])
    platforms, shared = Path(profile["platforms"]), Path(profile["shared"])
    search_roots = (platforms / "iPhoneSimulator.platform/Developer/Library/Frameworks",
                    platforms / "iPhoneSimulator.platform/Developer/usr/lib", shared)
    if not inserted and path in search_roots:
        snapshot.add(path)
        return {"literal": literal, "physical": str(path), "kind": "bound-platform-search-directory"}
    matched = None
    aliases = []
    for name in RUNTIME_IMAGES:
        expected = root / name.lstrip("/")
        if str(path) == name:
            matched = (name, expected)
            break
        if str(path).endswith(name):
            # Bind only the supplied runtime-root alias. Never resolve a host
            # /usr/lib image or search another runtime after a missing image.
            supplied_root = Path(str(path)[:-len(name)])
            canonical, aliases = authority_path(supplied_root, snapshot.guard)
            if canonical == root:
                matched = (name, expected)
                break
    require(inserted and matched is not None, "unprofiled external descriptor dependency: " + str(path))
    name, physical = matched
    snapshot.add(physical)
    row = snapshot.rows[str(physical)]
    require(row["kind"] == "file", "runtime image is absent or not a regular loose image; no host/cache fallback")
    macho = macho_identity(physical, snapshot.guard, profile["architecture"], name)
    require(macho["fileType"] == 6 and not macho["flags"] & 0x80000000,
            "runtime image requires a separate shared-cache profile")
    return {"literal": literal, "physical": str(physical), "installName": name,
            "kind": "selected-runtime-loose-image", "aliases": aliases, "macho": macho}


def target_products(target, family, parsed, scheme, products, descriptor, snapshot,
                    platforms=None, shared=None, external=None):
    profile = FAMILIES[family]
    name = target["BlueprintName"]
    require(set(target) <= TARGET_KEYS, "unknown target settings: " + ",".join(sorted(set(target) - TARGET_KEYS)))
    require(name in (profile["unit"], profile["ui"]) and name in scheme["targets"], "unselected/missing target")
    ref = scheme["targets"][name]
    scheme_parallel = ref["attributes"].get("parallelizable", "NO")
    require(ref["attributes"].get("skipped", "NO") == "NO"
            and scheme_parallel in ("YES", "NO"), "scheme skips target or has an unknown parallel setting")
    require(target.get("ProductModuleName", name) == name
            and target.get("BlueprintProviderRelativePath", "AI_HLY.xcodeproj") == "AI_HLY.xcodeproj",
            "target/project association differs")
    ui = name == profile["ui"]
    require(type(target.get("IsUITestBundle", False)) is bool
            and target.get("IsUITestBundle", False) == ui and not target.get("UseDestinationArtifacts"),
            "UI/unit/local-product kind differs")
    require(not target.get("SkipTestIdentifiers") and not target.get("OnlyTestIdentifiers"),
            "descriptor adds a selection filter")
    # The actual AI unit scheme says YES. The original build and test argv
    # explicitly say -parallel-testing-enabled NO, whose documented precedence
    # is retained and separately checked. Keep the generated value unmodified.
    parallel = target.get("ParallelizationEnabled", False)
    require(type(parallel) is bool and (not parallel or scheme_parallel == "YES")
            and target.get("InProcessParallelizationEnabled", False) is False
            and target.get("TestExecutionOrdering", "alphabetical") == "alphabetical",
            "descriptor changes the original execution policy")
    for key in ("EnvironmentVariables", "TestingEnvironmentVariables", "UITargetAppEnvironmentVariables"):
        value = target.get(key, {})
        require(type(value) is dict and all(type(k) is str and type(v) is str for k, v in value.items()),
                "invalid descriptor environment")
    require("TestingEnvironmentVariables" in target
            and target["TestingEnvironmentVariables"].get("XCODE_SCHEME_NAME") == SCHEMES[family],
            "descriptor lacks its actual build scheme association")
    for key in ("CommandLineArguments", "UITargetAppCommandLineArguments", "DependentProductPaths"):
        value = target.get(key, [])
        require(type(value) is list and all(type(v) is str for v in value), "invalid target string list")
    host = expand_path(target["TestHostPath"], descriptor, platforms=platforms)
    expected_host = products / "Debug-iphonesimulator" / (name + "-Runner.app" if ui else profile["app"])
    require(host == expected_host, "unexpected original test host")
    bundle = expand_path(target["TestBundlePath"], descriptor, host=host)
    allowed = {host / "PlugIns" / (name + ".xctest")}
    if not ui:
        allowed.add(products / "Debug-iphonesimulator" / (name + ".xctest"))
    require(bundle in allowed, "test bundle is not the original embedded/unit product")
    app = expand_path(target["UITargetAppPath"], descriptor) if ui else host
    require(app == products / "Debug-iphonesimulator" / profile["app"], "UI target app is not the shipping product")
    for path in (host, bundle, app):
        require(snapshot.canonical(path) == path, "selected bundle root is an alias")
        snapshot.add(path)
    identities = {}
    for role, path in (("host", host), ("test", bundle), ("app", app)):
        raw, info_record = read_file(path / "Info.plist", snapshot.guard, 1048576)
        info = plistlib.loads(raw)
        executable = info.get("CFBundleExecutable")
        require(isinstance(executable, str) and Path(executable).name == executable and executable not in ("", ".", ".."),
                "invalid bundle executable")
        physical = snapshot.canonical(path / executable)
        node = snapshot.rows.get(str(physical))
        require(node and node["kind"] == "file" and node["identity"][2] & 0o111,
                "bundle executable absent/nonexecutable")
        if role == "test":
            require(executable == name, "wrong selected test executable")
        if role == "app":
            require(info.get("CFBundleIdentifier") == profile["bundle"], "wrong shipping bundle identity")
        require(isinstance(info.get("CFBundleIdentifier"), str) and info["CFBundleIdentifier"], "missing bundle identifier")
        identities[role] = {"path": str(path), "info": info_record,
                            "bundleIdentifier": info["CFBundleIdentifier"], "executable": executable,
                            "macho": macho_identity(physical, snapshot.guard, external["architecture"])}
        require(identities[role]["macho"]["fileType"] == (8 if role == "test" else 2),
                "selected bundle Mach-O type differs")
    for key, role in (("TestHostBundleIdentifier", "host"), ("TestBundleBundleIdentifier", "test"),
                      ("UITargetAppBundleIdentifier", "app")):
        if key in target:
            require(target[key] == identities[role]["bundleIdentifier"], "descriptor bundle identifier mismatch")
    dependencies = []
    for value in target.get("DependentProductPaths", []):
        path = expand_path(value, descriptor, host, bundle, platforms, shared)
        require(path.is_relative_to(products), "unprofiled external DependentProductPaths")
        snapshot.add(path)
        dependencies.append(str(path))
    require({str(host), str(bundle), str(app)} <= set(dependencies), "incomplete product dependency list")
    environment_paths = []
    require(type(external) is dict, "actual runtime/platform profile is missing")
    for key in ("EnvironmentVariables", "TestingEnvironmentVariables", "UITargetAppEnvironmentVariables"):
        for name_key, value in target.get(key, {}).items():
            if name_key not in PATH_ENV_KEYS:
                require(not re.search(r"__[A-Z_]+__", value), "unprofiled environment placeholder")
                require(not name_key.startswith(("DYLD_", "__XPC_DYLD_")), "unprofiled loader override")
                continue
            for part in value.split(":"):
                require(part, "empty dependency search-path component")
                path = expand_path(part, descriptor, host, bundle, platforms, shared)
                if path.is_relative_to(products):
                    snapshot.add(path)
                    environment_paths.append({"literal": part, "physical": str(path)})
                else:
                    environment_paths.append(external_dependency(path, part, snapshot, external,
                                                                name_key == "DYLD_INSERT_LIBRARIES"))
    if target.get("BaselinePath"):
        path = expand_path(target["BaselinePath"], descriptor, host, bundle, platforms, shared)
        require(path.is_relative_to(bundle), "external performance baseline")
        snapshot.add(path)
    return {"name": name, "raw": target, "identity": identities,
            "parallelPolicy": {"scheme": scheme_parallel, "descriptorPresent": "ParallelizationEnabled" in target,
                               "descriptor": parallel, "originalCommandOverride": "NO"},
            "dependencies": dependencies, "environmentPaths": environment_paths}


def descriptor_observation(products, guard):
    if not products.exists():
        return {"productsAbsent": True, "descriptors": []}
    fd = open_directory(products)
    try:
        names = sorted(name for name in os.listdir(fd) if name.endswith(".xctestrun"))
        require(len(names) <= guard.limits["candidates"], "descriptor candidate limit")
        before = stable_identity(os.fstat(fd))
        rows = []
        for name in names:
            raw, row = read_file(products / name, guard, guard.limits["descriptorBytes"])
            row.update(rawBase64=base64.b64encode(raw).decode(), parsed=parse_descriptor(raw))
            rows.append(row)
        require(sorted(name for name in os.listdir(fd) if name.endswith(".xctestrun")) == names
                and stable_identity(os.fstat(fd)) == before, "descriptor directory changed during observation")
    finally:
        os.close(fd)
    return {"productsAbsent": False, "descriptors": rows}


def legacy_unit_projection(full, unit_binding):
    """Exactly the existing product_snapshot schema, from already-read bytes."""
    result = copy.deepcopy(unit_binding)
    rows, files = full["nodes"], {}
    def walk(logical, physical, ancestors):
        row = rows[str(physical)]
        link = row["link"] if row["kind"] == "symlink" else None
        resolved = Path(row["resolved"]) if link is not None else physical
        target = rows[str(resolved)]
        require(resolved not in ancestors, "cycle in legacy projection")
        if target["kind"] == "directory":
            if link is not None:
                files[str(logical)] = {"link": link, "resolved": str(resolved)}
            for name in target["children"]:
                walk(logical / name, resolved / name, (*ancestors, resolved))
        else:
            require(target["kind"] == "file", "unresolved legacy link")
            files[str(logical)] = {"path": str(logical), "bytes": target["bytes"], "sha256": target["sha256"]}
            if link is not None:
                files[str(logical)]["link"] = link
    for root in (Path(result["testHost"]), Path(result["testBundle"])):
        walk(root, root, ())
    result["files"] = files
    return result


class Routes:
    def __init__(self, root, derived, evidence, state, scope, inputs, clock, limits=None):
        self.root, self.derived, self.evidence = Path(root), Path(derived), Path(evidence)
        self.products = self.derived / "Build/Products"
        self.state, self.scope, self.inputs, self.clock = state, copy.deepcopy(scope), copy.deepcopy(inputs), clock
        self.limits, self.records, self.builds, self.phases = dict(LIMITS if limits is None else limits), {}, {}, {}
        self.written, self.blocked, self.snapshot = 0, False, None
        self.phase_deadline = None
        self.context = {"source": state["sha"], "runID": os.environ["GITHUB_RUN_ID"],
                        "attempt": os.environ["GITHUB_RUN_ATTEMPT"], "runner": os.environ["RUNNER_NAME"],
                        "simulator": state["simulator"], "runtime": state["runtime"]}
        require(state.get("requested_test_scope") == "miniapp_complete_with_extra26"
                and state.get("test_scope") == "miniapp_complete"
                and inputs["source"]["head"] == state["sha"] == os.environ["GITHUB_SHA"], "wrong original composite scope/source")
        self.environment = environment_identity(dict(os.environ))
        self.output = self.evidence / "original54-descriptor-closure"
        self.output.mkdir(mode=0o750, exist_ok=False)
        self.output_identity = stable_identity(self.output.lstat())
        self.output_children = {}
        guard = self.guard()
        self.sources = self.check_sources(guard)
        self.schemes = {family: scheme_source(self.root, scheme, guard) for family, scheme in SCHEMES.items()}
        self.external = runtime_profile(self.evidence, self.state, self.inputs, guard)
        self.external_roots = [self.external[key] for key in ("root", "platforms", "shared")]
        self.before = descriptor_observation(self.products, guard)
        self.write("before-build.json.gz", {"context": self.context, "sources": self.sources, "schemes": self.schemes,
                   "before": self.before, "environment": self.environment, "runtimeProfile": self.external,
                   "limits": self.limits, "inputs": self.inputs})

    def remaining(self):
        value = self.clock.remaining()
        if self.phase_deadline is not None:
            value = min(value, self.phase_deadline - time.monotonic())
        return value

    def guard(self):
        return Guard(self.remaining, self.limits)

    def output_state(self, parent, children, own_transition=False):
        """Bind every namespace change to one exclusive, verified owned write."""
        guard = self.guard()
        before = stable_identity(os.fstat(parent))
        expected = self.output_identity
        # The directory's native fields remain exact between writes. During an
        # owned create, its immutable identity stays exact and only the complete
        # expected child namespace can authorize recording its new native fields.
        require((before[:5] == expected[:5] if own_transition else before == expected),
                "owned evidence directory changed: " + encoded({
                    "expected": expected, "observed": before,
                    "duringOwnedTransition": own_transition}).decode().strip())
        names = []
        with os.scandir(parent) as entries:
            for entry in entries:
                guard.check()
                names.append(entry.name)
                require(len(names) <= len(children), "foreign evidence child")
        require(set(names) == set(children), "owned evidence child set changed")
        for name in sorted(children):
            guard.check()
            row = os.stat(name, dir_fd=parent, follow_symlinks=False)
            require(stat.S_ISREG(row.st_mode) and row.st_nlink == 1
                    and stable_identity(row) == children[name], "owned evidence child changed: " + name)
        require(stable_identity(os.fstat(parent)) == before
                and stable_identity(self.output.lstat()) == before,
                "owned evidence directory changed during observation")
        guard.check()
        return before

    def write(self, name, value):
        transition_name = name + ".directory-transition.json"
        require(Path(name).name == name and name not in self.records
                and name not in self.output_children and transition_name not in self.output_children,
                "evidence path already consumed")
        self.guard().check()
        raw = encoded(value)
        require(len(raw) <= self.limits["evidenceBytes"], "encoded evidence limit")
        data = gzip.compress(raw, mtime=0) if name.endswith(".gz") else raw
        # Transition evidence consumes the same original total evidence allowance.
        require(self.written + len(data) + 8192 <= self.limits["evidenceBytes"], "total evidence limit")
        require(shutil.disk_usage(self.output).free >= self.limits["evidenceBytes"] - self.written,
                "insufficient incremental evidence capacity")
        parent = open_directory(self.output)
        try:
            before = self.output_state(parent, self.output_children)
            children = dict(self.output_children)
            fd = os.open(name, os.O_WRONLY | os.O_CREAT | os.O_EXCL | os.O_NOFOLLOW, 0o644, dir_fd=parent)
            try:
                with os.fdopen(fd, "wb", closefd=False) as stream:
                    stream.write(data)
                    stream.flush()
                    os.fsync(stream.fileno())
                children[name] = stable_identity(os.fstat(fd))
            finally:
                os.close(fd)
                self.written += len(data)
            check, child = read_file(self.output / name, self.guard(), self.limits["evidenceBytes"])
            require(check == data and child["identity"] == children[name], "evidence readback differs")
            self.output_state(parent, children, own_transition=True)

            # Reserve the second, fixed-name owned child before recording the
            # directory state. Writing its contents then changes no child names.
            fd = os.open(transition_name, os.O_WRONLY | os.O_CREAT | os.O_EXCL | os.O_NOFOLLOW,
                         0o644, dir_fd=parent)
            transition = b""
            try:
                children[transition_name] = stable_identity(os.fstat(fd))
                after = self.output_state(parent, children, own_transition=True)
                transition = encoded({"schema": 1, "directory": str(self.output),
                    "beforeIdentity": before, "afterIdentity": after,
                    "immutableFields": ["dev", "inode", "fullMode", "uid", "gid"],
                    "previousChildren": sorted(self.output_children),
                    "addedChildren": [name, transition_name], "expectedChildren": sorted(children),
                    "output": child, "observedLinkCountDelta": after[5] - before[5],
                    "qualification": "Exact owned child additions and native observations; no fixed filesystem link-count rule or historical cause is inferred."})
                require(len(transition) <= 8192
                        and self.written + len(transition) <= self.limits["evidenceBytes"],
                        "directory transition evidence limit")
                with os.fdopen(fd, "wb", closefd=False) as stream:
                    stream.write(transition)
                    stream.flush()
                    os.fsync(stream.fileno())
                children[transition_name] = stable_identity(os.fstat(fd))
            finally:
                os.close(fd)
                self.written += len(transition)
            os.fsync(parent)
            check, transition_row = read_file(self.output / transition_name, self.guard(), 8192)
            require(check == transition and transition_row["identity"] == children[transition_name],
                    "directory transition readback differs")
            require(self.output_state(parent, children, own_transition=True) == after,
                    "owned evidence directory changed after exclusive creates")
            # Only the fully verified transition can become the next exact baseline.
            self.output_identity, self.output_children = after, children
        except BaseException:
            self.blocked = True
            raise
        finally:
            os.close(parent)
        row = {"path": str(self.output / name), "bytes": len(data), "sha256": hashlib.sha256(data).hexdigest(),
               "rawBytes": len(raw), "rawSHA256": hashlib.sha256(raw).hexdigest(),
               "directoryTransition": {key: transition_row[key] for key in ("path", "bytes", "sha256")}}
        self.records[name] = row
        return row

    def check_sources(self, guard):
        require(environment_identity(dict(os.environ)) == self.environment, "inherited environment changed")
        rows = {}
        for name, sha in self.inputs["source"]["selectedInputs"].items():
            _, row = read_file(self.root / name, guard)
            require(row["sha256"] == sha, "selected source changed: " + name)
            rows[name] = row
        return rows

    def record_build(self, family, completed):
        require(family in SCHEMES and family not in self.builds, "build binding repeated/unknown")
        guard = self.guard()
        require(self.check_sources(guard) == self.sources, "source identity changed during build")
        scheme, budget = SCHEMES[family], 3600 if family == "miniapps" else 1800
        argv = completed.get("argv", [])
        require(completed.get("status") == "completed" and completed.get("completion_recorded") is True
                and completed.get("exit") == completed.get("observed_returncode") == 0
                and not completed.get("stopReason") and completed.get("retainedOutput")
                and completed.get("runner_pid") == os.getpid()
                and 0 < completed.get("timeout", 0) <= budget, "original build did not complete")
        require(argv.count("-scheme") == argv.count("-project") == argv.count("-derivedDataPath") == 1
                and argv.count("-parallel-testing-enabled") == 1
                and argv[argv.index("-parallel-testing-enabled") + 1] == "NO"
                and argv[argv.index("-scheme") + 1] == scheme
                and argv[argv.index("-project") + 1] == "AI_HLY.xcodeproj"
                and argv[argv.index("-derivedDataPath") + 1] == str(self.derived)
                and "build-for-testing" in argv
                and argv[argv.index("-destination") + 1] == "platform=iOS Simulator,id=" + self.context["simulator"],
                "actual build does not own the scheme/output/device")
        observation = descriptor_observation(self.products, guard)
        matches = []
        expected = {FAMILIES[family]["unit"], FAMILIES[family]["ui"]}
        for row in observation["descriptors"]:
            targets = row["parsed"]["targets"]
            names = {target["BlueprintName"] for target in targets}
            if expected <= names and all(t.get("TestingEnvironmentVariables", {}).get("XCODE_SCHEME_NAME") == scheme
                                          for t in targets if t["BlueprintName"] in expected):
                require(names <= set(self.schemes[family]["targets"]), "descriptor contains foreign scheme targets")
                matches.append(row)
        require(len(matches) == 1, "same-build descriptor missing or ambiguous")
        self.builds[family] = {"context": copy.deepcopy(self.context), "command": copy.deepcopy(completed),
                               "descriptor": matches[0], "scheme": copy.deepcopy(self.schemes[family])}
        self.write("after-" + family + "-build.json.gz", self.builds[family])

    def take_snapshot(self):
        guard = self.guard()
        require(self.check_sources(guard) == self.sources, "source identity changed before product observation")
        require(runtime_profile(self.evidence, self.state, self.inputs, guard) == self.external,
                "selected runtime/platform identity changed")
        scan = Snapshot([self.products, *map(Path, self.external_roots)], guard)
        result = {"context": self.context, "environment": self.environment, "descriptors": {}, "targets": {}, "nodes": {}}
        platforms, shared = Path(self.external["platforms"]), Path(self.external["shared"])
        for family in SCHEMES:
            build = self.builds[family]
            before = build["descriptor"]
            raw, row = read_file(Path(before["path"]), guard, guard.limits["descriptorBytes"])
            require(all(row[key] == before[key] for key in row), "built descriptor changed after its own build")
            parsed = parse_descriptor(raw)
            result["descriptors"][family] = row
            require(parsed == before["parsed"], "descriptor settings changed")
            result["targets"][family] = {}
            for target in parsed["targets"]:
                if target["BlueprintName"] in (FAMILIES[family]["unit"], FAMILIES[family]["ui"]):
                    result["targets"][family][target["BlueprintName"]] = target_products(
                        target, family, parsed, self.schemes[family], self.products, Path(before["path"]),
                        scan, platforms, shared, self.external)
        result["nodes"] = scan.rows
        result["linkEdges"] = scan.link_edges
        result["rootIdentities"] = scan.root_identities
        require(len(encoded(result)) <= self.limits["evidenceBytes"], "snapshot encoding limit")
        return result

    def seal(self, unit_binding):
        require(set(self.builds) == set(SCHEMES) and self.snapshot is None, "two original builds not uniquely bound")
        self.snapshot = self.take_snapshot()
        descriptor = self.snapshot["descriptors"]["miniapps"]
        require(unit_binding["descriptor"] == {k: descriptor[k] for k in ("path", "bytes", "sha256")}
                and unit_binding["target"] == self.snapshot["targets"]["miniapps"]["HanlinMiniAppsTests"]["raw"],
                "unchanged unit resolver disagrees with full closure")
        self.unit_binding = copy.deepcopy(unit_binding)
        self.before_products = legacy_unit_projection(self.snapshot, self.unit_binding)
        self.state["original54_descriptor_binding"] = self.write("before-tests-products.json.gz", self.snapshot)
        return self.before_products

    def current_projection(self):
        current = self.take_snapshot()
        require(current == self.snapshot, "descriptor/product/environment closure changed")
        return legacy_unit_projection(current, self.unit_binding)

    def expected_selectors(self, phase):
        if phase == "runtime25":
            return self.scope["originalPaired"]["miniapps"]["selectors"]
        if phase == "paired29":
            return self.scope["originalPaired"]["hanlin"]["selectors"]
        return self.scope["selectors"]

    def admit(self, phase, original_argv, state):
        require(phase in PHASES and not self.blocked and phase not in self.phases and self.snapshot is not None,
                "phase is unknown/repeated/blocked/unsealed")
        prior = {"runtime25": None, "paired29": "runtime25", "extra26": "paired29"}[phase]
        if prior is not None:
            self.require_closed(prior)
        require(all(state.get(k) == self.context[v] for k, v in
                    (("sha", "source"), ("simulator", "simulator"), ("runtime", "runtime"))), "phase source/device changed")
        if phase == "extra26":
            require(state.get("original54_job_budget", {}).get("status") == "ORIGINAL54_COMPLETED_WITHIN_ORIGINAL_JOB_BUDGET",
                    "original54 has not completed")
        # Pre-launch observation is charged to the original job/admission clock.
        self.current_projection()
        family = PHASES[phase][0]
        descriptor = self.snapshot["descriptors"][family]["path"]
        argv = descriptor_argv(original_argv, descriptor, SCHEMES[family],
                               self.expected_selectors(phase), phase == "extra26")
        row = {"phase": phase, "originalArgv": list(original_argv), "argv": argv,
               "requestedTimeout": PHASES[phase][1], "descriptor": self.snapshot["descriptors"][family],
               "admittedAt": time.time(), "status": "ADMITTED", "context": self.context}
        self.phases[phase] = row
        self.phase_deadline = time.monotonic() + PHASES[phase][1]
        if phase == "extra26":
            # Only the already-admitted extra26 run owns its original 2400s.
            self.clock = _MonotonicDeadline(self.phase_deadline)
        self.write(phase + "-before.json", row)
        return argv

    def finish(self, phase, command_result=None, primary_error=None, observation_error=None):
        row = self.phases[phase]
        require(row["status"] == "ADMITTED", "phase closure repeated")
        row["commandResult"] = copy.deepcopy(command_result)
        row["primaryError"] = None if primary_error is None else {"type": type(primary_error).__name__, "message": str(primary_error)}
        if observation_error is not None:
            row["commandObservationError"] = observation_error
            self.blocked = True
        try:
            self.current_projection()
            row["closure"] = {"status": "EXACT", "snapshotSHA256": digest(self.snapshot)}
        except BaseException as error:
            row["closure"] = {"status": "FAILED", "errorType": type(error).__name__, "error": str(error)}
            self.blocked = True
        row["status"] = "CLOSED"
        row["nativePassed"] = primary_error is None and command_result is not None and (
            command_result.get("exit") == 0 and command_result.get("status") == "completed"
            and command_result.get("completion_recorded") is True and not command_result.get("stopReason"))
        try:
            self.write(phase + "-after.json", row)
        except BaseException as error:
            row["evidenceError"] = {"type": type(error).__name__, "message": str(error)}
            self.blocked = True
        self.phase_deadline = None
        # Deliberately do not raise here. Original native/result errors remain
        # primary; the success path calls require_closed only after its oracle.
        return copy.deepcopy(row)

    def require_closed(self, phase):
        row = self.phases.get(phase, {})
        require(not self.blocked and row.get("status") == "CLOSED" and row.get("nativePassed") is True
                and row.get("closure", {}).get("status") == "EXACT" and not row.get("evidenceError"),
                "phase closure cannot authorize a successor: " + phase)


class _MonotonicDeadline:
    def __init__(self, deadline):
        self.deadline = deadline

    def remaining(self):
        return self.deadline - time.monotonic()


def descriptor_argv(original, descriptor, scheme, selectors, already_descriptor=False):
    argv = list(original)
    require([part[len("-only-testing:"):] for part in argv if part.startswith("-only-testing:")] == selectors,
            "original selector membership/order changed")
    require(argv.count("test-without-building") == 1 and argv.count("-parallel-testing-enabled") == 1
            and argv[argv.index("-parallel-testing-enabled") + 1] == "NO", "original command policy changed")
    if already_descriptor:
        require(argv.count("-xctestrun") == 1 and argv[argv.index("-xctestrun") + 1] == descriptor
                and "-scheme" not in argv and "-project" not in argv, "extra26 descriptor command changed")
        return argv
    require(argv.count("-project") == argv.count("-scheme") == 1 and "-xctestrun" not in argv,
            "original project/scheme command missing")
    project = argv.index("-project")
    scheme_index = argv.index("-scheme")
    require(argv[project + 1] == "AI_HLY.xcodeproj" and argv[scheme_index + 1] == scheme, "wrong original project/scheme")
    result = []
    index = 0
    while index < len(argv):
        if index == project:
            result.extend(("-xctestrun", descriptor))
            index += 2
        elif index == scheme_index:
            index += 2
        else:
            result.append(argv[index])
            index += 1
    inverse = list(result)
    inverse[project:project + 2] = ("-project", "AI_HLY.xcodeproj")
    inverse[scheme_index:scheme_index] = ("-scheme", scheme)
    require(inverse == argv, "whole argv inverse failed")
    return result


def validate_completed_descriptor_phase(payload, prefix, argv):
    bindings = payload.get("descriptorRoutes")
    require(type(bindings) is dict and bindings.get("schema") == 1
            and bindings.get("context", {}).get("source") == payload["original54"]["sha"], "missing descriptor route authority")
    phase = "runtime25" if prefix == "original-runtimes" else "paired29"
    row = bindings["phases"][phase]
    state = payload["original54"]
    selectors = state["original_runtime_selectors" if phase == "runtime25" else "selected_tests"]
    family, timeout = PHASES[phase]
    require(row["status"] == "CLOSED" and row["nativePassed"] is True and row["closure"]["status"] == "EXACT"
            and row["requestedTimeout"] == timeout and row["context"] == bindings["context"], "descriptor phase not closed")
    require(descriptor_argv(row["originalArgv"], row["descriptor"]["path"], SCHEMES[family], selectors) == argv == row["argv"],
            "actual descriptor command inverse changed")
    require(row["commandResult"]["argv"] == argv
            and row["commandResult"]["command_id"] == payload["commands"]["original-runtimes.log" if phase == "runtime25" else "paired-tests.log"]["command_id"],
            "descriptor closure refers to another actual command")


def begin_build_binding(root, derived, evidence, state, scope, inputs, clock, limits=None):
    return Routes(root, derived, evidence, state, scope, inputs, clock, limits)


def record_original_build(routes, family, completed):
    routes.record_build(family, completed)


def seal_original_routes(routes, unit_binding):
    return routes.seal(unit_binding)


def admit_original_phase(routes, phase, argv, state):
    return routes.admit(phase, argv, state)


def finish_original_phase(routes, phase, command_result=None, primary_error=None):
    # Completion-record errors are secondary, just like a product read error.
    observation_error = None
    if isinstance(command_result, str):
        try:
            command_result = completed_original_command(routes, command_result)
        except BaseException as error:
            observation_error = {"type": type(error).__name__, "message": str(error)}
            command_result = None
            routes.blocked = True
    try:
        return routes.finish(phase, command_result, primary_error, observation_error)
    except BaseException as error:
        routes.blocked = True
        return {"phase": phase, "status": "CLOSURE_OBSERVATION_FAILED",
                "errorType": type(error).__name__, "error": str(error),
                "primaryError": None if primary_error is None else
                    {"type": type(primary_error).__name__, "message": str(primary_error)}}


def extra26_completion(phase, argv):
    """An explicit projection of the unchanged run_native return schema."""
    return {"argv": list(argv), "status": "completed" if phase.get("status") == "COMPLETED" else "stopped",
            "completion_recorded": phase.get("status") == "COMPLETED",
            "exit": phase.get("exitCode"), "stopReason": phase.get("stopReason"),
            "originalExtra26Phase": copy.deepcopy(phase)}


def completed_original_command(routes, name):
    guard = routes.guard()
    raw, _ = read_file(routes.evidence / "active-command.json", guard, 1048576)
    row = json.loads(raw)
    require(row.get("log") == name and row.get("runner_pid") == os.getpid()
            and row.get("completion_recorded") is True, "actual original command is not closed")
    raw, _ = read_file(routes.evidence / "commands.jsonl", guard, 4194304)
    matches = [json.loads(line) for line in raw.splitlines() if json.loads(line).get("log") == name]
    require(len(matches) == 1, "original completion is missing or repeated")
    completion = matches[0]
    scan = Snapshot([routes.evidence], guard)
    scan.add(routes.evidence / name)
    output = scan.rows[str(routes.evidence / name)]
    require(row["argv"] == completion["argv"] and row.get("exit") == completion["exit"]
            and output["sha256"] == completion["sha256"], "actual original command journals/output disagree")
    row["retainedOutput"] = {"path": output["path"], "bytes": output["bytes"], "sha256": output["sha256"]}
    return row


def additional_source_paths(root, scope):
    paths = {"Scripts/ProductSplit/paired_descriptor_products.py", *SCHEME_PATHS}
    for family in ("miniapps", "hanlin"):
        paths.update(row["sourceFile"] for row in scope["originalPaired"][family]["exactMethods"])
    for path in SCHEME_PATHS:
        tree = ET.fromstring((root / path).read_bytes())
        for ref in tree.findall(".//TestPlanReference"):
            value = ref.get("reference", "")
            require(value.startswith("container:") and ".." not in Path(value[10:]).parts,
                    "unprofiled test-plan source location")
            paths.add(value[10:])
    return paths


def route_receipt(routes):
    return {"schema": 1, "context": copy.deepcopy(routes.context), "phases": copy.deepcopy(routes.phases),
            "snapshot": routes.state["original54_descriptor_binding"], "records": copy.deepcopy(routes.records)}
