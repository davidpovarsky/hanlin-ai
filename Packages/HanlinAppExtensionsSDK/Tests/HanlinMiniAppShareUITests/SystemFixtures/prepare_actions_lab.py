#!/usr/bin/env python3
"""Prepare the optional Hanlin Share fixture beside the unchanged SDK ActionsLab.

The default operation writes only data in a new owned output. The explicit
--generate option delegates to the original installers and XcodeGen.
Compilation, signing and system/UI execution are separate operations.
"""
from __future__ import annotations

import argparse
import hashlib
import json
import os
from pathlib import Path
import plistlib
import re
import stat
import subprocess
import sys

FIXTURE = Path("Packages/HanlinAppExtensionsSDK/Tests/HanlinMiniAppShareUITests/SystemFixtures")
PRODUCTS = (
    "HanlinExtensionContracts", "HanlinPlatformContracts", "HanlinScriptContracts",
    "HanlinScriptExtensions", "HanlinScriptStore", "HanlinTranslationUI",
    "HanlinMiniAppShareUI",
)
SDK_SELECTORS = ("Package.swift", "Sources", "HostIntegration", "Examples/ActionsLab")
# Original preparation entrypoints and app/spec compatibility, not a package
# inventory: Git supplies the complete selected source set.
SDK_INPUTS = {
    "Package.swift": "4ec9bd793dcf3fca0e1a79dff942cb578f5b6a81c19418cfb34cd8a42cd5375e",
    "HostIntegration/install.py": "948c5bdf21c78ec057040411617487a0bfddeafbc805e873bc4f060287c7d45e",
    "Examples/ActionsLab/generate.py": "d093200aafa579bde9ef909eec96bd13e1dc33a27de01b9e1d98487fe3bfb704",
    "Examples/ActionsLab/project.yml": "ae9a07730d2af59ff43f27cba01d3d1bf484851e55d4b3f33fd5e9d4e711fabe",
    "Examples/ActionsLab/Sources/ActionsLabApp.swift": "413773b8d29eb45db9935dde92cc26584142c7c7dbaaa60f71c8856d7f8b889b",
    "Examples/ActionsLab/Info.plist": "29fa63d5d8051c34afd5716c20383a73c69230ab7671d8d3bbe1efb8648666d7",
    "Examples/ActionsLab/Group.entitlements": "fafc2ed1ace17c13faa3bc7938a00ac3e6579093918c95143087b8a41f3011ad",
}
# Exact SDK66117 preparation inputs and QA values from its authenticated project.
SDK12_INPUTS = {
    **SDK_INPUTS,
    "Examples/ActionsLab/generate.py": "0d38ae9e7dfebfe1a4dae5c5485b3eedca0c292a14ce88682ab2bc3a940ae4b1",
    "Examples/ActionsLab/project.yml": "d94ac57394d00629fe38430c08f2d5b18866220cba3053400939952aee8a9f1b",
}
# Exact product18980 preparation inputs; the Spotlight QA project variants are excluded.
SDK16_INPUTS = {
    **SDK12_INPUTS,
    "Examples/ActionsLab/Sources/ActionsLabApp.swift": "2a28c5bfb1014d90992b4cad67e9c5c313c340b7bd7ce39cef33cbe61dafe4f8",
}
# Exact product4cf preparation profile; its app and QA binding remain SDK16.
SDK4CF_INPUTS = {
    **SDK16_INPUTS,
    "HostIntegration/install.py": "216574cc16d5be613a5c68bb843fcd29a297a9315d3b28aba43bfc592e4b536d",
}
# Both genuine duplicate-ID QA arms retain this one complete original project profile.
SDK_QA44_INPUTS = {
    **SDK4CF_INPUTS,
    "Examples/ActionsLab/project.yml": "797081e74e234cd8f4e350ac094c21eddf61024905f6c6a27ddfb2ca36acf499",
}
SDK12_QA_BINDING = {
    "appBundleIdentifier": "il.itorah.shortcuts.qa.sdkpr5.s3be487f3",
    "appGroupIdentifier": "group.il.itorah.shortcuts.qa.sdkpr5.s3be487f3",
}
SDK_QA44_BINDING = {
    **SDK12_QA_BINDING,
    "appBundleIdentifier": "il.itorah.shortcuts.qa.spotlightcancel.s3be487f3.candidate",
}
# Match one complete original input profile; never combine hashes across releases.
# The second profile is canonical SDK580beb56669020ad9771ee669d3dd78df8c791a9.
SDK_INPUT_PROFILES = (
    SDK_INPUTS,
    {
        **SDK_INPUTS,
        "Examples/ActionsLab/generate.py": "94835eac6651603893b4b25064da655a0d30924914129b73ba87eadca6afd25b",
        "Examples/ActionsLab/project.yml": "a3ca5277087c1625d4fa9147aedf611fab1aad33c61605113e1d5fc841342185",
    },
    SDK12_INPUTS,
    SDK16_INPUTS,
    SDK4CF_INPUTS,
    SDK_QA44_INPUTS,
)
FIXTURE_INPUTS = {
    "HanlinSystemShareLab.swift": "49b3eefad98e2a08c5a5eec90e88884ec322a3dba0532a7c96c4058486d11ff5",
    "HanlinMiniAppsQA/HanlinSystemShareViewController.swift": "6d586d003330e0fb3101596765e0c52011916126f33e679038d31add0813106b",
    "HanlinMiniAppsQA/Info.plist": "93c710f586418b1ac0b08fa53a9efa4b7fa71b7e340231b1642b2ae6f209625c",
    "HanlinShareSystemTests/HanlinShareSystemTests.swift": "0cb68d313705c8d4adb2889553576abddd61a950537d02b3e478e1644438a633",
}
HANLIN_SELECTORS = (
    "Scripts/SDK/install.py", "Scripts/SDK/generate_manifest.py",
    "Scripts/SDK/native_artifacts.py",
    *(str(FIXTURE / name) for name in FIXTURE_INPUTS),
)
# Authenticated historical insertions, applied only to an exact original app copy.
APP_INSERTIONS = (
    (158, b"@ViewBuilder private var systemShareFixtureView: some View {\n"
          b"#if canImport(HanlinScriptExtensions)\n"
          b"        HanlinSystemShareLabView()\n#else\n"
          b"        EmptyView()\n#endif\n    }\n    "),
    (199, b' {\n            if ProcessInfo.processInfo.arguments.contains("--share-system-lab") {\n'
          b"                systemShareFixtureView\n            } else"),
    (2041, b"    }\n        "),
)
# The product18980 launch branch shifts only the original closing insertion.
SDK16_APP_INSERTIONS = (*APP_INSERTIONS[:2], (2227, APP_INSERTIONS[2][1]))


def git(root: Path, *arguments: str) -> bytes:
    return subprocess.run(
        ["git", "-C", str(root), *arguments], check=True,
        stdout=subprocess.PIPE, stderr=subprocess.PIPE,
    ).stdout


def checkout_inputs(root: Path, revision: str, selectors: tuple[str, ...]) -> dict:
    if not re.fullmatch(r"[a-f0-9]{40}", revision):
        raise ValueError("Use an explicit full immutable Git revision")
    if Path(git(root, "rev-parse", "--show-toplevel").decode().strip()).resolve() != root:
        raise ValueError("The source path must be the checkout root")
    if git(root, "rev-parse", "HEAD").decode().strip() != revision:
        raise ValueError("The checkout HEAD differs from the requested revision")
    rows = {}
    for entry in git(root, "ls-tree", "-rz", revision, "--", *selectors).split(b"\0"):
        if not entry:
            continue
        header, raw_path = entry.split(b"\t", 1)
        mode, kind, blob = header.decode().split()
        relative = raw_path.decode()
        path = root / relative
        if kind != "blob" or mode not in ("100644", "100755"):
            raise ValueError("Expected a tracked regular source: " + relative)
        if path.is_symlink() or not stat.S_ISREG(path.lstat().st_mode):
            raise ValueError("Expected a regular source: " + str(path))
        path.resolve(strict=True).relative_to(root)
        data = path.read_bytes()
        if data != git(root, "cat-file", "blob", blob):
            raise ValueError("Source differs from the requested revision: " + relative)
        rows[relative] = {
            "gitBlob": blob, "gitMode": mode, "bytes": len(data),
            "sha256": hashlib.sha256(data).hexdigest(),
        }
    return rows


def refuse_symlinks(path: Path) -> None:
    # Follow the original HostIntegration installer's supplied-path convention.
    for component in reversed((path, *path.parents)):
        if component.is_symlink():
            raise ValueError("Use the real directory path, not a symlink: " + str(component))


def prepare_actions_lab(*, sdk_root: Path, sdk_revision: str,
                        hanlin_root: Path, hanlin_revision: str,
                        output: Path, native_cache: Path) -> dict:
    sdk_root = sdk_root.resolve(strict=True)
    hanlin_root = hanlin_root.resolve(strict=True)
    if (sdk_root == hanlin_root or sdk_root in hanlin_root.parents
            or hanlin_root in sdk_root.parents):
        raise ValueError("The SDK and Hanlin source checkouts must be separate")
    lab = sdk_root / "Examples/ActionsLab"
    output = output.absolute()
    native_cache = native_cache.absolute()
    refuse_symlinks(output)
    refuse_symlinks(native_cache)
    if output != lab / "Generated/HanlinShareSystemLab":
        raise ValueError("The optional output must be the separate Generated/HanlinShareSystemLab directory")
    if os.path.lexists(output):
        raise ValueError("Refusing an occupied optional output: " + str(output))
    if native_cache != output / "NativeArtifacts":
        raise ValueError("Use the new optional output NativeArtifacts cache")
    if ".." in output.parts or ".." in native_cache.parts:
        raise ValueError("Use normalized explicit output and cache paths")

    sdk_inputs = checkout_inputs(sdk_root, sdk_revision, SDK_SELECTORS)
    hanlin_inputs = checkout_inputs(hanlin_root, hanlin_revision, HANLIN_SELECTORS)
    if not any(
        all(sdk_inputs.get(relative, {}).get("sha256") == expected
            for relative, expected in profile.items())
        for profile in SDK_INPUT_PROFILES
    ):
        raise ValueError("Unsupported or incomplete original SDK input profile")
    for relative in HANLIN_SELECTORS:
        if relative not in hanlin_inputs:
            raise ValueError("Missing original Hanlin input: " + relative)
    for relative, expected in FIXTURE_INPUTS.items():
        if hanlin_inputs[str(FIXTURE / relative)]["sha256"] != expected:
            raise ValueError("Unsupported or missing canonical fixture: " + relative)

    fixture = hanlin_root / FIXTURE
    sdk_qa44 = all(
        sdk_inputs.get(relative, {}).get("sha256") == expected
        for relative, expected in SDK_QA44_INPUTS.items()
    )
    sdk16 = sdk_qa44 or any(
        all(sdk_inputs.get(relative, {}).get("sha256") == expected
            for relative, expected in profile.items())
        for profile in (SDK16_INPUTS, SDK4CF_INPUTS)
    )
    app = (lab / "Sources/ActionsLabApp.swift").read_bytes()
    for offset, insertion in reversed(SDK16_APP_INSERTIONS if sdk16 else APP_INSERTIONS):
        app = app[:offset] + insertion + app[offset:]
    qa_info = plistlib.loads((fixture / "HanlinMiniAppsQA/Info.plist").read_bytes())
    host_info = plistlib.loads((lab / "Info.plist").read_bytes())
    configuration = qa_info["HanlinExtensionHost"]
    if configuration != {
        "AppGroupIdentifier": "group.com.itorah.shortcuts.kit.actions.qa",
        "StorageNamespace": "SystemShareQA/3be487f3",
    } or "HanlinExtensionHost" in host_info:
        raise ValueError("The original host/extension storage binding differs")
    sdk12_qa = sdk16 or all(
        sdk_inputs.get(relative, {}).get("sha256") == expected
        for relative, expected in SDK12_INPUTS.items()
    )
    qa_binding = SDK_QA44_BINDING if sdk_qa44 else SDK12_QA_BINDING
    if sdk12_qa:
        configuration = dict(configuration,
                             AppGroupIdentifier=qa_binding["appGroupIdentifier"])
        qa_info["HanlinExtensionHost"] = configuration
    host_info["HanlinExtensionHost"] = configuration

    def dependencies(names: tuple[str, ...]) -> list[dict]:
        return [{"package": "HanlinSDK", "product": name} for name in names]

    overlay = {
        "include": [{"path": str(lab / "project.yml"), "relativePaths": True}],
        "packages": {"HanlinSDK": {"path": str(output / "Vendor/HanlinSDK")}},
        "targets": {
            "ActionsLab": {
                "sources:REPLACE": [
                    {"path": str(lab / "Sources"), "excludes": ["ActionsLabApp.swift"]},
                    str(lab / "Generated/Host"), str(output / "ActionsLabApp.swift"),
                    str(fixture / "HanlinSystemShareLab.swift"),
                ],
                "dependencies:REPLACE": [
                    {"package": "iTorahShortcutsKit", "product": "iTorahShortcutsKit"},
                    {"package": "iTorahShortcutsKit", "product": "iTorahShortcutsActions"},
                    *dependencies(("HanlinExtensionContracts", "HanlinPlatformContracts",
                                   "HanlinScriptContracts", "HanlinScriptExtensions",
                                   "HanlinTranslationUI")),
                    {"target": "HanlinMiniAppsQA"}, {"target": "ComposeAction"},
                    {"target": "SpotlightPreview"},
                ],
                "settings": {"base": {"INFOPLIST_FILE": str(output / "Info.plist")}},
            },
            "HanlinMiniAppsQA": {
                "type": "app-extension", "platform": "iOS",
                "sources": [str(fixture / "HanlinMiniAppsQA")],
                "dependencies": dependencies((
                    "HanlinExtensionContracts", "HanlinMiniAppShareUI",
                    "HanlinPlatformContracts", "HanlinScriptExtensions", "HanlinScriptStore",
                )),
                "settings": {"base": {
                    "PRODUCT_BUNDLE_IDENTIFIER": "com.itorah.shortcuts.kit.actionslab.hanlinshare",
                    "INFOPLIST_FILE": str(fixture / "HanlinMiniAppsQA/Info.plist"),
                    "CODE_SIGN_ENTITLEMENTS": str(lab / "Group.entitlements"),
                    "ITORAH_APP_GROUP": configuration["AppGroupIdentifier"],
                    "APPLICATION_EXTENSION_API_ONLY": "YES", "SKIP_INSTALL": "YES",
                }},
            },
            "HanlinShareSystemTests": {
                "type": "bundle.ui-testing", "platform": "iOS",
                "sources": [str(fixture / "HanlinShareSystemTests")],
                "dependencies": [{"target": "ActionsLab"}],
                "settings": {"base": {
                    "PRODUCT_BUNDLE_IDENTIFIER": "com.itorah.shortcuts.kit.actionslab.shareuitests",
                    "GENERATE_INFOPLIST_FILE": "YES", "TEST_TARGET_NAME": "ActionsLab",
                    "OTHER_LDFLAGS": "$(inherited) -framework AppIntentsTesting",
                    "FRAMEWORK_SEARCH_PATHS": "$(inherited) $(PLATFORM_DIR)/Developer/Library/Frameworks",
                }},
            },
        },
        "schemes": {"HanlinShareSystemLab": {
            "build": {"targets": {"ActionsLab": "all", "HanlinShareSystemTests": ["test"]}},
            "test": {"gatherCoverageData": False, "targets": ["HanlinShareSystemTests"]},
        }},
    }
    installer = str(hanlin_root / "Scripts/SDK/install.py")
    install = [sys.executable, installer, "--host-root", str(output),
               "--lock", str(output / "HanlinSDK.lock.json"),
               "--destination", "Vendor/HanlinSDK"]
    commands = [
        {"argv": [*install, "--cache", str(native_cache),
                  "--source-cache", str(hanlin_root)], "cwd": str(hanlin_root)},
        {"argv": [*install, "--check"], "cwd": str(hanlin_root)},
        {"argv": [sys.executable, str(lab / "generate.py")], "cwd": str(lab)},
        {"argv": ["xcodegen", "generate", "--spec", str(output / "project.json"),
                  "--project", str(lab)], "cwd": str(lab)},
    ]
    receipt = {
        "schemaVersion": 1, "status": "prepared-only",
        "sdkRoot": str(sdk_root), "sdkRevision": sdk_revision,
        "hanlinRoot": str(hanlin_root), "hanlinRevision": hanlin_revision,
        "sdkInputs": sdk_inputs, "hanlinInputs": hanlin_inputs,
        "output": str(output), "nativeCache": str(native_cache),
        "products": list(PRODUCTS), "commands": commands,
        "producerExecuted": False, "buildExecuted": False, "systemTestsExecuted": False,
    }
    # Bind only owned derived metadata/source; every canonical fixture stays exact.
    qa_files = {}
    if sdk12_qa:
        bundle = qa_binding["appBundleIdentifier"]
        original_tests = (fixture / "HanlinShareSystemTests/HanlinShareSystemTests.swift").read_bytes()
        old_bundle = b'"com.itorah.shortcuts.kit.actionslab"'
        new_bundle = ('"' + bundle + '"').encode("utf-8")
        if original_tests.count(old_bundle) != 3:
            raise ValueError("The canonical system test app identity binding differs")
        qa_files = {
            "HanlinMiniAppsQA-Info.plist": plistlib.dumps(qa_info, sort_keys=False),
            "HanlinShareSystemTests.swift": original_tests.replace(old_bundle, new_bundle),
        }
        qa_settings = overlay["targets"]["HanlinMiniAppsQA"]["settings"]["base"]
        qa_settings["PRODUCT_BUNDLE_IDENTIFIER"] = bundle + ".hanlinshare"
        qa_settings["INFOPLIST_FILE"] = str(output / "HanlinMiniAppsQA-Info.plist")
        ui = overlay["targets"]["HanlinShareSystemTests"]
        ui["sources"] = [str(output / "HanlinShareSystemTests.swift")]
        ui["settings"]["base"]["PRODUCT_BUNDLE_IDENTIFIER"] = bundle + ".shareuitests"
    encoded_json = lambda value: (json.dumps(value, indent=2, sort_keys=True) + "\n").encode()
    files = {
        "HanlinSDK.lock.json": encoded_json({"revision": hanlin_revision, "products": list(PRODUCTS)}),
        "ActionsLabApp.swift": app,
        "Info.plist": plistlib.dumps(host_info, sort_keys=False),
        "project.json": encoded_json(overlay),
    }
    files.update(qa_files)
    receipt["outputs"] = {
        name: {"bytes": len(data), "sha256": hashlib.sha256(data).hexdigest()}
        for name, data in files.items()
    }
    files["PREPARATION.json"] = encoded_json(receipt)
    # Every input/output condition is checked before the first mutation. A
    # failed later original producer leaves this owned preparation for review.
    output.mkdir(parents=True, exist_ok=False)
    for name, data in files.items():
        with (output / name).open("xb") as handle:
            handle.write(data)
    return receipt


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--sdk-root", type=Path, required=True)
    parser.add_argument("--sdk-revision", required=True)
    parser.add_argument("--hanlin-root", type=Path, required=True)
    parser.add_argument("--hanlin-revision", required=True)
    parser.add_argument("--output", type=Path, required=True)
    parser.add_argument("--native-cache", type=Path, required=True)
    parser.add_argument("--generate", action="store_true",
                        help="Run original installers/generators after preparation; never build or run tests")
    args = parser.parse_args()
    receipt = prepare_actions_lab(
        sdk_root=args.sdk_root, sdk_revision=args.sdk_revision,
        hanlin_root=args.hanlin_root, hanlin_revision=args.hanlin_revision,
        output=args.output, native_cache=args.native_cache,
    )
    print(json.dumps(receipt, indent=2, sort_keys=True), flush=True)
    if args.generate:
        for command in receipt["commands"]:
            subprocess.run(command["argv"], cwd=command["cwd"], check=True)
        if (checkout_inputs(Path(receipt["sdkRoot"]), args.sdk_revision, SDK_SELECTORS) != receipt["sdkInputs"]
                or checkout_inputs(Path(receipt["hanlinRoot"]), args.hanlin_revision, HANLIN_SELECTORS) != receipt["hanlinInputs"]):
            raise ValueError("An original tracked input changed during generation")
        with (Path(receipt["output"]) / "GENERATION.json").open("x") as handle:
            json.dump({"status": "generated", "commands": receipt["commands"],
                       "trackedInputsUnchanged": True, "producerExecuted": True,
                       "buildExecuted": False, "systemTestsExecuted": False}, handle, indent=2)
            handle.write("\n")


if __name__ == "__main__":
    main()
