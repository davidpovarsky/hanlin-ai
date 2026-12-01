#!/usr/bin/env python3
"""Bind validated local main/Widgets profiles before the release source freeze.

This edits only the two original Release profile specifiers. It does not query
Apple, install profiles, change a keychain, sign, archive, or establish acceptance.
The coordinator supplies its public readiness receipt; installed resources and
actual Xcode signing admission must still be checked at distribution time.
"""
from __future__ import annotations

import argparse
import copy
from datetime import datetime, timezone
import difflib
import hashlib
import json
import os
from pathlib import Path
import re
import stat
import subprocess
import sys
import tempfile
import uuid

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "Scripts/CI/IntegrationValidation"))
sys.path.insert(0, str(ROOT / "Scripts/SDK"))
from project_graph import parse_project
from update_project import edit_object

PROJECT = "AI_HLY.xcodeproj/project.pbxproj"
TEAM = "NA6HPWARQ2"
ROLES = {
    "ai": ("HanlinApp", "com.itorah.chavrusachat", "AI_HLY/AI_HLY.entitlements"),
    "widgets": ("HanlinScriptingWidgets", "com.itorah.chavrusachat.widgets",
                "HanlinScriptingWidgets/HanlinScriptingWidgets.entitlements"),
}
LEGACY = {"ai": "ChavrusaChat App Store", "widgets": "ChavrusaChat Widgets App Store"}


def require(condition, message):
    if not condition:
        raise ValueError(message)


def digest(data):
    return hashlib.sha256(data).hexdigest()


def original_release(project, role):
    objects = project["objects"]
    name, bundle, entitlements = ROLES[role]
    targets = [objects[key] for key in objects[project["rootObject"]]["targets"]
               if objects[key].get("name") == name]
    require(len(targets) == 1 and targets[0].get("isa") == "PBXNativeTarget",
            "Original target is missing or ambiguous: " + name)
    identifier = targets[0]["buildConfigurationList"]
    require(sum(value.get("buildConfigurationList") == identifier
                for value in objects.values()) == 1, "Shared target configuration list")
    configurations = objects[identifier]
    require(configurations.get("isa") == "XCConfigurationList", "Wrong configuration list")
    releases = [key for key in configurations["buildConfigurations"]
                if objects[key].get("name") == "Release"]
    require(len(releases) == 1, "Original Release configuration is missing or ambiguous")
    key = releases[0]
    require(sum(key in value.get("buildConfigurations", []) for value in objects.values()) == 1,
            "Shared Release configuration would alter another target")
    configuration = objects[key]
    require(configuration.get("isa") == "XCBuildConfiguration", "Wrong Release object")
    settings = configuration["buildSettings"]
    require(settings.get("PRODUCT_BUNDLE_IDENTIFIER") == bundle
            and settings.get("CODE_SIGN_ENTITLEMENTS") == entitlements
            and settings.get("DEVELOPMENT_TEAM") == TEAM
            and settings.get("CODE_SIGN_STYLE") == "Manual", "Original signing identity changed: " + name)
    require(not settings.get("PROVISIONING_PROFILE"), "Conflicting explicit profile UUID")
    require([name for name in settings if name.startswith("PROVISIONING_PROFILE_SPECIFIER")]
            == ["PROVISIONING_PROFILE_SPECIFIER"], "Missing or conditional profile selection")
    return key, settings


def bind_project(text, profiles, expected=LEGACY):
    require(set(profiles) == set(expected) == set(ROLES), "Exactly main and Widgets must be bound")
    for value in (*profiles.values(), *expected.values()):
        require(isinstance(value, str) and re.fullmatch(r"[A-Za-z0-9][A-Za-z0-9 ._()\-]{0,127}", value),
                "Profile names must be literal nonempty local identifiers")
    before = parse_project(text)
    expected_project = copy.deepcopy(before)
    result, changes = text, []
    for role, name in profiles.items():
        key, settings = original_release(before, role)
        current = settings["PROVISIONING_PROFILE_SPECIFIER"]
        require(current in {expected[role], name}, "Preserving an unexpected existing profile: " + role)
        expected_project["objects"][key]["buildSettings"]["PROVISIONING_PROFILE_SPECIFIER"] = name
        if current == name:
            continue

        def replace(block):
            pattern = r'(?m)^([ \t]*PROVISIONING_PROFILE_SPECIFIER[ \t]*=[ \t]*)(?:"(?:\\.|[^"\\])*"|[^;\n]+)(;[ \t]*)$'
            edited, count = re.subn(pattern, lambda match: match[1] + json.dumps(name) + match[2], block)
            require(count == 1, "Expected one original profile field in Release object " + key)
            return edited

        result = edit_object(result, key, replace)
        changes.append({"role": role, "target": ROLES[role][0], "configuration": "Release",
                        "configuration_id": key, "before": current, "after": name})
    require(parse_project(result) == expected_project,
            "Binding changed something beyond the two selected Release profile fields")
    return result, changes


def validate_readiness(receipt, repository, profiles, now=None):
    """Validate the coordinator's exact public facts, without claiming a new Apple check."""
    now = now or datetime.now(timezone.utc)
    require(receipt.get("status") == "HASH_BOUND_SIGNING_READINESS_RECHECK"
            and receipt.get("expectedDistributionIdentityPresent") is True,
            "A verified local signing-resource receipt is required")
    selected = []
    for role, (_, bundle, entitlement_path) in ROLES.items():
        rows = [row for row in receipt["profiles"] if row.get("product") == "ai" and row.get("role") == role]
        require(len(rows) == 1, "Ambiguous readiness role: " + role)
        row = rows[0]
        require(row["bundleID"] == bundle and row["entitlementsPath"] == entitlement_path
                and row["currentEntitlementsSHA256"] == digest((repository / entitlement_path).read_bytes()),
                "Readiness does not match the exact source entitlements: " + role)
        candidates = [p for p in row["compatiblePriorProfilesRechecked"]
                      if p.get("name") == profiles[role] and p.get("sameInstalledBytes") is True
                      and p.get("notExpiredNow") is True]
        require(len(candidates) == 1, "Selected profile was not uniquely verified: " + role)
        candidate = candidates[0]
        require(datetime.fromisoformat(candidate["expiration"]) > now, "Selected profile has expired")
        require(re.fullmatch(r"[a-f0-9]{64}", candidate["sha256"]), "Invalid profile hash")
        uuid.UUID(candidate["uuid"])
        selected.append({"role": role, "name": candidate["name"], "uuid": candidate["uuid"],
                         "profile_sha256": candidate["sha256"],
                         "entitlements_sha256": row["currentEntitlementsSHA256"]})
    return selected


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--repository", type=Path, default=ROOT)
    parser.add_argument("--expected-source-sha", required=True)
    parser.add_argument("--readiness", type=Path, required=True)
    parser.add_argument("--main-profile", required=True)
    parser.add_argument("--widgets-profile", required=True)
    parser.add_argument("--evidence", type=Path, required=True)
    parser.add_argument("--apply", action="store_true", help="Apply the reviewed two-field binding")
    args = parser.parse_args(argv)
    repository = args.repository.resolve(strict=True)
    require(re.fullmatch(r"[a-f0-9]{40}", args.expected_source_sha), "Full source SHA is required")

    def git(*values):
        return subprocess.check_output(["git", "-C", str(repository), *values], timeout=30)

    require(git("rev-parse", "HEAD").decode().strip() == args.expected_source_sha, "Unexpected source HEAD")
    changed = set(git("diff", "--name-only", "HEAD", "--", ".").decode().splitlines())
    require(changed <= {PROJECT}, "Preserve unrelated dirty source before binding")
    path = repository / PROJECT
    require(path.is_file() and not path.is_symlink(), "Project must be a regular owned file")
    current = path.read_bytes()
    baseline = git("show", "HEAD:" + PROJECT)
    profiles = {"ai": args.main_profile, "widgets": args.widgets_profile}
    readiness_bytes = args.readiness.read_bytes()
    readiness = json.loads(readiness_bytes)
    selected = validate_readiness(readiness, repository, profiles)
    desired, changes = bind_project(baseline.decode(), profiles)
    desired_bytes = desired.encode()
    require(current in (baseline, desired_bytes), "Preserving preexisting unrelated project changes")
    args.evidence.mkdir(parents=True, exist_ok=False)
    (args.evidence / "before.pbxproj").write_bytes(current)
    (args.evidence / "proposed.pbxproj").write_bytes(desired_bytes)
    (args.evidence / "binding.patch").write_text("".join(difflib.unified_diff(
        current.decode().splitlines(keepends=True), desired.splitlines(keepends=True),
        fromfile="a/" + PROJECT, tofile="b/" + PROJECT)))
    applied = args.apply and current != desired_bytes
    if applied:
        temporary = None
        try:
            with tempfile.NamedTemporaryFile(dir=path.parent, prefix=".profile-binding-", delete=False) as stream:
                temporary = Path(stream.name)
                stream.write(desired_bytes)
            temporary.chmod(stat.S_IMODE(path.stat().st_mode))
            require(path.read_bytes() == current, "Project changed before atomic publication")
            require(git("rev-parse", "HEAD").decode().strip() == args.expected_source_sha, "Source moved before binding")
            os.replace(temporary, path)
        finally:
            if temporary is not None:
                temporary.unlink(missing_ok=True)
    require(path.read_bytes() == (desired_bytes if args.apply else current), "Project binding readback differs")
    receipt = {"status": "BOUND_SOURCE_ONLY" if applied else "ALREADY_BOUND" if current == desired_bytes else "PREVIEW_ONLY",
               "source_sha": args.expected_source_sha, "project": PROJECT,
               "before_sha256": digest(current), "proposed_sha256": digest(desired_bytes),
               "actual_sha256": digest(path.read_bytes()), "proposed_fields": changes,
               "applied_fields": changes if applied else [],
               "readiness_sha256": digest(readiness_bytes), "readiness_source_sha": readiness.get("sourceSHA"),
               "profiles": selected, "apple_operations": "NONE", "signing_acceptance": "NOT_RUN"}
    (args.evidence / "receipt.json").write_text(json.dumps(receipt, indent=2) + "\n")
    print(json.dumps(receipt))
    return 0


if __name__ == "__main__":
    try:
        raise SystemExit(main())
    except (OSError, ValueError, KeyError, subprocess.SubprocessError) as error:
        print("Profile source binding failed: " + str(error), file=sys.stderr)
        raise SystemExit(1)
