"""Regression checks for optional MiniApp Share ownership and generation."""
from copy import deepcopy
from pathlib import Path
import sys
import unittest

ROOT = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(ROOT / "Scripts/SDK"))
sys.path.insert(0, str(ROOT / "Scripts/ProductSplit"))
import update_project
from miniapps_extensions import wire_miniapps_extensions
from project_graph import (parse_project, validate_miniapps_extension_targets,
                           validate_shipping_extension_inventory)


class MiniAppShareAdapterTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.text = update_project.FILE.read_text()
        cls.project = parse_project(cls.text)

    def target(self, project, name):
        return next(value for value in project["objects"].values()
                    if value.get("isa") == "PBXNativeTarget" and value.get("name") == name)

    def test_optional_adapter_has_one_shipping_owner(self):
        self.assertEqual(validate_shipping_extension_inventory(self.project),
                         {"applications": 2, "extensions": 11, "shippingTargets": 13})
        validate_miniapps_extension_targets(self.project)
        objects = self.project["objects"]
        legacy = self.target(self.project, "ChavrusaChatShare")
        mini = self.target(self.project, "HanlinMiniAppsShare")
        names = lambda target: [objects[key]["productName"]
                                for key in target["packageProductDependencies"]]
        self.assertIn("HanlinShareExtensionUI", names(legacy))
        self.assertNotIn("HanlinMiniAppShareUI", names(legacy))
        self.assertEqual(names(mini).count("HanlinMiniAppShareUI"), 1)
        self.assertNotIn("HanlinShareExtensionUI", names(mini))

    def test_original_extension_generator_is_idempotent(self):
        rendered = wire_miniapps_extensions(
            self.text, update_project.edit_object, update_project.replace_list,
            update_project.insert_object, sdk_products=update_project.PRODUCTS)
        # The complete project pipeline formats widget Swift flags afterward.
        # This helper must preserve every parsed object and be byte-idempotent
        # on its own output, independently of that later formatter.
        self.assertEqual(parse_project(rendered), self.project)
        repeated = wire_miniapps_extensions(
            rendered, update_project.edit_object, update_project.replace_list,
            update_project.insert_object, sdk_products=update_project.PRODUCTS)
        self.assertEqual(repeated, rendered)
        validate_miniapps_extension_targets(parse_project(rendered))

    def test_stale_plain_share_dependency_is_rejected(self):
        project = deepcopy(self.project)
        target = self.target(project, "HanlinMiniAppsShare")
        target["packageProductDependencies"] = [
            update_project.PRODUCTS["HanlinShareExtensionUI"]
            if key == update_project.PRODUCTS["HanlinMiniAppShareUI"] else key
            for key in target["packageProductDependencies"]]
        with self.assertRaises(AssertionError):
            validate_miniapps_extension_targets(project)

    def test_adding_adapter_to_legacy_share_or_main_app_is_rejected(self):
        for name in ("ChavrusaChatShare", "HanlinApp", "HanlinMiniApps"):
            with self.subTest(target=name):
                project = deepcopy(self.project)
                self.target(project, name)["packageProductDependencies"].append(
                    update_project.PRODUCTS["HanlinMiniAppShareUI"])
                with self.assertRaisesRegex(AssertionError, "Optional MiniApps adapter"):
                    validate_shipping_extension_inventory(project)

    def test_duplicate_adapter_declaration_is_rejected(self):
        project = deepcopy(self.project)
        self.target(project, "HanlinMiniAppsShare")["packageProductDependencies"].append(
            update_project.PRODUCTS["HanlinMiniAppShareUI"])
        with self.assertRaisesRegex(AssertionError, "Optional MiniApps adapter"):
            validate_shipping_extension_inventory(project)


# Exact SDK1f1 preparation inputs; these are data fixtures, never executed.
# The production adapter inventories the selected Git checkout itself.
import hashlib
import importlib.util
import json
import plistlib
import subprocess
import tempfile

SDK_PREPARATION_FIXTURE = {
    'Package.swift': r'''// swift-tools-version: 6.0
import PackageDescription
let package = Package(
    name: "iTorahShortcutsKit",
    defaultLocalization: "en",
    platforms: [.iOS("27.0")],
    products: [.library(name: "iTorahShortcutsKit", targets: ["iTorahShortcutsKit"]), .library(name: "iTorahShortcutsActions", targets: ["iTorahShortcutsActions"])],
    targets: [.target(name:"iTorahShortcutsKit", resources:[.process("Resources")], linkerSettings:[.linkedLibrary("sqlite3")]), .target(name:"iTorahShortcutsActions")],
    swiftLanguageModes: [.v5]
)
''',
    'HostIntegration/install.py': r'''#!/usr/bin/env python3
"""Install host-local App Intents metadata; original Bridge-only behavior is the default."""
import argparse
from pathlib import Path
ROOT=Path(__file__).resolve().parent
MODULES={"bridge":"HostBindings.swift","pickers":"Pickers.swift","data":"NativeData.swift",
         "devices":"Devices.swift","snippets":"Snippets.swift","compose":"Compose.swift",
         "spotlight":"Spotlight.swift","diagnostics":"Diagnostics.swift"}
def refuse_symlinks(path):
    # Inspect the path as supplied, before mkdir or any binding write. Resolving
    # it first would conceal an alias, including one followed by "..".
    absolute = path.absolute()
    for component in reversed((absolute, *absolute.parents)):
        if component.is_symlink():
            raise SystemExit("Refusing a symlink in the host destination: "
                             + str(component) + ". Use the real directory path.")

p=argparse.ArgumentParser()
p.add_argument("destination",type=Path)
p.add_argument("--modules",nargs="+",choices=[*MODULES,"all"],default=["bridge"])
a=p.parse_args()
selected=list(MODULES) if "all" in a.modules else list(dict.fromkeys(a.modules))
refuse_symlinks(a.destination)
# Preflight all paths before writing anything. No silent overwrites of host code.
pairs=[]
for module in selected:
    filename=MODULES[module]
    source=ROOT/(filename+".template")
    out=a.destination/filename
    refuse_symlinks(out)
    if out.exists() and not out.is_file():
        raise SystemExit("Refusing a non-regular host binding: "+str(out))
    if out.exists() and not out.read_text().startswith("// GENERATED from iTorahShortcutsKit/"):
        raise SystemExit("Refusing to overwrite a non-generated host binding: "+str(out))
    if not source.is_file():
        raise SystemExit("Missing source template: "+str(source))
    pairs.append((source,out))
a.destination.mkdir(parents=True,exist_ok=True)
for source,out in pairs:
    out.write_bytes(source.read_bytes())
    print(out)
''',
    'Examples/ActionsLab/generate.py': r'''#!/usr/bin/env python3
from pathlib import Path
import shutil, subprocess, sys
import json, re

def read_catalog(path):
    # The canonical catalogs use this finite quoted-row grammar, also covered
    # by the original host-install resource tests.
    translations = {}
    for number, line in enumerate(path.read_text(encoding="utf-8").splitlines(), 1):
        if not line.strip():
            continue
        row = re.fullmatch(r'^("(?:[^"\\]|\\.)*")\s*=\s*("(?:[^"\\]|\\.)*");$', line)
        if row is None:
            raise ValueError(f"{path}:{number}: malformed localization row")
        key, value = (json.loads(token) for token in row.groups())
        if key in translations:
            raise ValueError(f"{path}:{number}: duplicate localization key {key!r}")
        translations[key] = value
    return translations

here=Path(__file__).resolve().parent
integration=here.parent.parent/'HostIntegration'
# Validate and encode the complete host catalog before any Generated mutation.
translations = read_catalog(
    here.parent.parent / "Sources/iTorahShortcutsKit/Resources/he.lproj/Localizable.strings"
)
for key, value in read_catalog(integration / "Localization/he.lproj/Localizable.strings").items():
    if key in translations and translations[key] != value:
        raise ValueError(f"conflicting localization key {key!r}")
    translations[key] = value
localization = "".join(
    json.dumps(key, ensure_ascii=False) + " = " + json.dumps(value, ensure_ascii=False) + ";\n"
    for key, value in translations.items()
).encode("utf-8")
g=here/'Generated'
subprocess.run([sys.executable,str(integration/'install.py'),str(g/'Host'),'--modules','all'],check=True)
for module,template,info in [
 ('ComposeShare','AIComposeShareViewController.swift','ComposeShare-Info.plist'),
 ('ComposeAction','AIComposeActionViewController.swift','ComposeAction-Info.plist'),
 ('SpotlightPreview','SpotlightPreviewViewController.swift','SpotlightPreview-Info.plist')]:
 out=g/module
 out.mkdir(parents=True,exist_ok=True)
 shutil.copyfile(integration/'Extensions'/(template+'.template'),out/template)
 shutil.copyfile(integration/'Extensions'/info,out/'Info.plist')
loc=g/'Host'/'he.lproj'
loc.mkdir(parents=True,exist_ok=True)
(loc/'Localizable.strings').write_bytes(localization)
subprocess.run(['xcodegen','generate','--spec',str(here/'project.yml')],cwd=here,check=True)
''',
    'Examples/ActionsLab/project.yml': r'''name: iTorahActionsLab
options:
  bundleIdPrefix: com.itorah
  deploymentTarget:
    iOS: "27.0"
packages:
  iTorahShortcutsKit:
    path: ../..
settings:
  base:
    SWIFT_VERSION: "5.0"
    TARGETED_DEVICE_FAMILY: "1,2"
    MARKETING_VERSION: "0.2.0"
    CURRENT_PROJECT_VERSION: "1"
    ITORAH_APP_GROUP: group.com.itorah.shortcuts.kit.actions.qa
    ITORAH_HOST_NAMESPACE: com.itorah.shortcuts.kit.actionslab
targets:
  ActionsLab:
    type: application
    platform: iOS
    sources: [Sources, Generated/Host]
    dependencies:
      - package: iTorahShortcutsKit
        product: iTorahShortcutsKit
      - package: iTorahShortcutsKit
        product: iTorahShortcutsActions
      - target: ComposeShare
      - target: ComposeAction
      - target: SpotlightPreview
    scheme:
      testTargets: [ActionsSystemTests]
    settings:
      base:
        PRODUCT_BUNDLE_IDENTIFIER: com.itorah.shortcuts.kit.actionslab
        PRODUCT_NAME: ActionsLab
        INFOPLIST_FILE: Info.plist
        GENERATE_INFOPLIST_FILE: YES
        INFOPLIST_KEY_UILaunchScreen_Generation: YES
        CODE_SIGN_ENTITLEMENTS: Group.entitlements
  ActionsSecondHost:
    type: application
    platform: iOS
    sources: [Sources, Generated/Host]
    dependencies:
      - package: iTorahShortcutsKit
        product: iTorahShortcutsKit
      - package: iTorahShortcutsKit
        product: iTorahShortcutsActions
    settings:
      base:
        PRODUCT_BUNDLE_IDENTIFIER: com.itorah.shortcuts.kit.actionssecondhost
        PRODUCT_NAME: ActionsSecondHost
        ITORAH_HOST_NAMESPACE: com.itorah.shortcuts.kit.actionssecondhost
        INFOPLIST_FILE: Info.plist
        GENERATE_INFOPLIST_FILE: YES
        INFOPLIST_KEY_UILaunchScreen_Generation: YES
        CODE_SIGN_ENTITLEMENTS: Group.entitlements
  ComposeShare:
    type: app-extension
    platform: iOS
    sources: [Generated/ComposeShare]
    dependencies:
      - package: iTorahShortcutsKit
        product: iTorahShortcutsActions
    settings:
      base:
        PRODUCT_BUNDLE_IDENTIFIER: com.itorah.shortcuts.kit.actionslab.ComposeShare
        INFOPLIST_FILE: Generated/ComposeShare/Info.plist
        CODE_SIGN_ENTITLEMENTS: Group.entitlements
        APPLICATION_EXTENSION_API_ONLY: YES
  ComposeAction:
    type: app-extension
    platform: iOS
    sources: [Generated/ComposeAction]
    dependencies:
      - package: iTorahShortcutsKit
        product: iTorahShortcutsActions
    settings:
      base:
        PRODUCT_BUNDLE_IDENTIFIER: com.itorah.shortcuts.kit.actionslab.ComposeAction
        INFOPLIST_FILE: Generated/ComposeAction/Info.plist
        CODE_SIGN_ENTITLEMENTS: Group.entitlements
        APPLICATION_EXTENSION_API_ONLY: YES
  SpotlightPreview:
    type: app-extension
    platform: iOS
    sources: [Generated/SpotlightPreview]
    dependencies:
      - package: iTorahShortcutsKit
        product: iTorahShortcutsActions
    settings:
      base:
        PRODUCT_BUNDLE_IDENTIFIER: com.itorah.shortcuts.kit.actionslab.SpotlightPreview
        INFOPLIST_FILE: Generated/SpotlightPreview/Info.plist
        CODE_SIGN_ENTITLEMENTS: Group.entitlements
        APPLICATION_EXTENSION_API_ONLY: YES
  ActionsSystemTests:
    type: bundle.ui-testing
    platform: iOS
    sources: [SystemTests]
    dependencies:
      - target: ActionsLab
    settings:
      base:
        PRODUCT_BUNDLE_IDENTIFIER: com.itorah.shortcuts.kit.actionslab.tests
        GENERATE_INFOPLIST_FILE: YES
        TEST_TARGET_NAME: ActionsLab
        FRAMEWORK_SEARCH_PATHS: "$(inherited) $(PLATFORM_DIR)/Developer/Library/Frameworks"
        OTHER_LDFLAGS: "$(inherited) -framework AppIntentsTesting"
''',
    'Examples/ActionsLab/Sources/ActionsLabApp.swift': r'''import SwiftUI
import iTorahShortcutsActions

@main struct ActionsLabApp:App {
    @State private var status="Ready"
    @State private var started=false
    var body:some Scene {
        WindowGroup {
            NavigationStack {
                List {
                    Section("Shared native actions"){
                        ForEach(["Mixed Menu","Unified native items","Searchable catalog","Native data and rich links","Interactive snippets","Share / Compose","Spotlight / Quick Look","Device snapshots","Diagnostics"],id:\.self){Text($0)}
                    }
                    Section("Verification"){
                        Text(status)
                        Button("Seed sample searchable catalog"){
                            do{try NativePickerCatalog.replace(json:ActionsChecks.catalogJSON);status="Catalog ready"}
                            catch{status=error.localizedDescription}
                        }
                        Button("Run SDK checks"){
                            Task{@MainActor in status="Running";await ActionsChecks.run();status="Report saved"}
                        }
                    }
                }.navigationTitle("iTorah Actions Lab")
                .task {
                    guard !started else{return}
                    started=true
                    let args=ProcessInfo.processInfo.arguments
                    if let i=args.firstIndex(of:"--actions-isolation"),args.indices.contains(i+1){
                        await ActionsChecks.isolation(foreign:args[i+1]);status="Isolation report saved"
                    }else if args.contains("--actions-checks"){
                        await ActionsChecks.run();status="Report saved"
                    }else if ProcessInfo.processInfo.arguments.contains("--seed-catalog"){
                        do{try NativePickerCatalog.replace(json:ActionsChecks.catalogJSON);status="Catalog ready"}
                        catch{status=error.localizedDescription}
                    }
                }
            }
        }
    }
}
''',
    'Examples/ActionsLab/Info.plist': r'''<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>NSBluetoothAlwaysUsageDescription</key>
	<string>Read battery and details of supported connected accessories when you run Get Connected Devices.</string>
	<key>NSUserActivityTypes</key>
	<array>
		<string>INSendMessageIntent</string>
		<string>com.apple.corespotlightitem</string>
	</array>
	<key>UISupportedInterfaceOrientations</key>
	<array>
		<string>UIInterfaceOrientationPortrait</string>
		<string>UIInterfaceOrientationLandscapeLeft</string>
		<string>UIInterfaceOrientationLandscapeRight</string>
	</array>
	<key>UISupportedInterfaceOrientations~ipad</key>
	<array>
		<string>UIInterfaceOrientationPortrait</string>
		<string>UIInterfaceOrientationLandscapeLeft</string>
		<string>UIInterfaceOrientationLandscapeRight</string>
		<string>UIInterfaceOrientationPortraitUpsideDown</string>
	</array>
	<key>iTorahShortcutsActionsNamespace</key>
	<string>$(ITORAH_HOST_NAMESPACE)</string>
	<key>iTorahShortcutsAppGroup</key>
	<string>$(ITORAH_APP_GROUP)</string>
</dict>
</plist>
''',
    'Examples/ActionsLab/Group.entitlements': r'''<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>com.apple.security.application-groups</key>
	<array>
		<string>$(ITORAH_APP_GROUP)</string>
	</array>
</dict>
</plist>
''',
}



# Exact changed inputs from canonical SDK580; the other five match SDK1f1.
# These are inert source data, used only in the existing temporary Git fixtures.
SDK580_PREPARATION_FIXTURE = {
    **SDK_PREPARATION_FIXTURE,
    'Examples/ActionsLab/generate.py': r'''#!/usr/bin/env python3
from pathlib import Path
import shutil, subprocess, sys
import json, re

def read_catalog(path):
    # The canonical catalogs use this finite quoted-row grammar, also covered
    # by the original host-install resource tests.
    translations = {}
    for number, line in enumerate(path.read_text(encoding="utf-8").splitlines(), 1):
        if not line.strip():
            continue
        row = re.fullmatch(r'^("(?:[^"\\]|\\.)*")\s*=\s*("(?:[^"\\]|\\.)*");$', line)
        if row is None:
            raise ValueError(f"{path}:{number}: malformed localization row")
        key, value = (json.loads(token) for token in row.groups())
        if key in translations:
            raise ValueError(f"{path}:{number}: duplicate localization key {key!r}")
        translations[key] = value
    return translations

here=Path(__file__).resolve().parent
integration=here.parent.parent/'HostIntegration'
# Validate and encode the complete host catalog before any Generated mutation.
translations = read_catalog(
    here.parent.parent / "Sources/iTorahShortcutsKit/Resources/he.lproj/Localizable.strings"
)
for key, value in read_catalog(integration / "Localization/he.lproj/Localizable.strings").items():
    if key in translations and translations[key] != value:
        raise ValueError(f"conflicting localization key {key!r}")
    translations[key] = value
localization = "".join(
    json.dumps(key, ensure_ascii=False) + " = " + json.dumps(value, ensure_ascii=False) + ";\n"
    for key, value in translations.items()
).encode("utf-8")
g=here/'Generated'
extensions = [
 ('ComposeShare','AIComposeShareViewController.swift','ComposeShare-Info.plist'),
 ('ComposeAction','AIComposeActionViewController.swift','ComposeAction-Info.plist'),
 ('SpotlightPreview','SpotlightPreviewViewController.swift','SpotlightPreview-Info.plist')]
# Preflight every additional generated destination before the host installer
# writes any bindings. Keep the original installer's path-alias refusal.
directories = [g, g/'Host', *(g/module for module,_,_ in extensions), g/'Host'/'he.lproj']
files = [
 path for module,template,_ in extensions
 for path in (g/module/template, g/module/'Info.plist')
] + [g/'Host'/'he.lproj'/'Localizable.strings']
for path in directories + files:
 absolute = path.absolute()
 for component in reversed((absolute, *absolute.parents)):
  if component.is_symlink():
   raise SystemExit("Refusing a symlink in an ActionsLab generated destination: " + str(component))
 if path.exists():
  if path in directories and not path.is_dir():
   raise SystemExit("Refusing a non-directory ActionsLab generated destination: " + str(path))
  if path in files and not path.is_file():
   raise SystemExit("Refusing a non-regular ActionsLab generated output: " + str(path))
subprocess.run([sys.executable,str(integration/'install.py'),str(g/'Host'),'--modules','all'],check=True)
for module,template,info in extensions:
 out=g/module
 out.mkdir(parents=True,exist_ok=True)
 shutil.copyfile(integration/'Extensions'/(template+'.template'),out/template)
 shutil.copyfile(integration/'Extensions'/info,out/'Info.plist')
loc=g/'Host'/'he.lproj'
loc.mkdir(parents=True,exist_ok=True)
(loc/'Localizable.strings').write_bytes(localization)
subprocess.run(['xcodegen','generate','--spec',str(here/'project.yml')],cwd=here,check=True)
''',
    'Examples/ActionsLab/project.yml': r'''name: iTorahActionsLab
options:
  bundleIdPrefix: com.itorah
  deploymentTarget:
    iOS: "27.0"
packages:
  iTorahShortcutsKit:
    path: ../..
settings:
  base:
    SWIFT_VERSION: "5.0"
    TARGETED_DEVICE_FAMILY: "1,2"
    MARKETING_VERSION: "0.2.0"
    CURRENT_PROJECT_VERSION: "1"
    ITORAH_APP_GROUP: group.com.itorah.shortcuts.kit.actions.qa
    ITORAH_HOST_NAMESPACE: com.itorah.shortcuts.kit.actionslab
targets:
  ActionsLab:
    type: application
    platform: iOS
    sources: [Sources, Generated/Host]
    dependencies:
      - package: iTorahShortcutsKit
        product: iTorahShortcutsKit
      - package: iTorahShortcutsKit
        product: iTorahShortcutsActions
      - target: ComposeShare
      - target: ComposeAction
      - target: SpotlightPreview
    scheme:
      testTargets: [ActionsSystemTests]
      environmentVariables:
        ITORAH_ACTIONS_TEST_BUNDLE_IDENTIFIER: "$(PRODUCT_BUNDLE_IDENTIFIER)"
    settings:
      base:
        PRODUCT_BUNDLE_IDENTIFIER: com.itorah.shortcuts.kit.actionslab
        PRODUCT_NAME: ActionsLab
        INFOPLIST_FILE: Info.plist
        GENERATE_INFOPLIST_FILE: YES
        INFOPLIST_KEY_UILaunchScreen_Generation: YES
        CODE_SIGN_ENTITLEMENTS: Group.entitlements
  ActionsSecondHost:
    type: application
    platform: iOS
    sources: [Sources, Generated/Host]
    dependencies:
      - package: iTorahShortcutsKit
        product: iTorahShortcutsKit
      - package: iTorahShortcutsKit
        product: iTorahShortcutsActions
    settings:
      base:
        PRODUCT_BUNDLE_IDENTIFIER: com.itorah.shortcuts.kit.actionssecondhost
        PRODUCT_NAME: ActionsSecondHost
        ITORAH_HOST_NAMESPACE: com.itorah.shortcuts.kit.actionssecondhost
        INFOPLIST_FILE: Info.plist
        GENERATE_INFOPLIST_FILE: YES
        INFOPLIST_KEY_UILaunchScreen_Generation: YES
        CODE_SIGN_ENTITLEMENTS: Group.entitlements
  ComposeShare:
    type: app-extension
    platform: iOS
    sources: [Generated/ComposeShare]
    dependencies:
      - package: iTorahShortcutsKit
        product: iTorahShortcutsActions
    settings:
      base:
        PRODUCT_BUNDLE_IDENTIFIER: com.itorah.shortcuts.kit.actionslab.ComposeShare
        INFOPLIST_FILE: Generated/ComposeShare/Info.plist
        CODE_SIGN_ENTITLEMENTS: Group.entitlements
        APPLICATION_EXTENSION_API_ONLY: YES
  ComposeAction:
    type: app-extension
    platform: iOS
    sources: [Generated/ComposeAction]
    dependencies:
      - package: iTorahShortcutsKit
        product: iTorahShortcutsActions
    settings:
      base:
        PRODUCT_BUNDLE_IDENTIFIER: com.itorah.shortcuts.kit.actionslab.ComposeAction
        INFOPLIST_FILE: Generated/ComposeAction/Info.plist
        CODE_SIGN_ENTITLEMENTS: Group.entitlements
        APPLICATION_EXTENSION_API_ONLY: YES
  SpotlightPreview:
    type: app-extension
    platform: iOS
    sources: [Generated/SpotlightPreview]
    dependencies:
      - package: iTorahShortcutsKit
        product: iTorahShortcutsActions
    settings:
      base:
        PRODUCT_BUNDLE_IDENTIFIER: com.itorah.shortcuts.kit.actionslab.SpotlightPreview
        INFOPLIST_FILE: Generated/SpotlightPreview/Info.plist
        CODE_SIGN_ENTITLEMENTS: Group.entitlements
        APPLICATION_EXTENSION_API_ONLY: YES
  ActionsSystemTests:
    type: bundle.ui-testing
    platform: iOS
    sources: [SystemTests]
    dependencies:
      - target: ActionsLab
    settings:
      base:
        PRODUCT_BUNDLE_IDENTIFIER: com.itorah.shortcuts.kit.actionslab.tests
        GENERATE_INFOPLIST_FILE: YES
        TEST_TARGET_NAME: ActionsLab
        FRAMEWORK_SEARCH_PATHS: "$(inherited) $(PLATFORM_DIR)/Developer/Library/Frameworks"
        OTHER_LDFLAGS: "$(inherited) -framework AppIntentsTesting"
''',
}


# Exact SDK66117 overrides; the other five inputs are shared unchanged.
SDK12_PREPARATION_FIXTURE = {
    **SDK_PREPARATION_FIXTURE,
    'Examples/ActionsLab/generate.py': r'''#!/usr/bin/env python3
from pathlib import Path
import subprocess, sys
import json, re

def read_catalog(path):
    # The canonical catalogs use this finite quoted-row grammar, also covered
    # by the original host-install resource tests.
    translations = {}
    for number, line in enumerate(path.read_text(encoding="utf-8").splitlines(), 1):
        if not line.strip():
            continue
        row = re.fullmatch(r'^("(?:[^"\\]|\\.)*")\s*=\s*("(?:[^"\\]|\\.)*");$', line)
        if row is None:
            raise ValueError(f"{path}:{number}: malformed localization row")
        key, value = (json.loads(token) for token in row.groups())
        if key in translations:
            raise ValueError(f"{path}:{number}: duplicate localization key {key!r}")
        translations[key] = value
    return translations

here=Path(__file__).resolve().parent
integration=here.parent.parent/'HostIntegration'
# Validate and encode the complete host catalog before any Generated mutation.
translations = read_catalog(
    here.parent.parent / "Sources/iTorahShortcutsKit/Resources/he.lproj/Localizable.strings"
)
for key, value in read_catalog(integration / "Localization/he.lproj/Localizable.strings").items():
    if key in translations and translations[key] != value:
        raise ValueError(f"conflicting localization key {key!r}")
    translations[key] = value
localization = "".join(
    json.dumps(key, ensure_ascii=False) + " = " + json.dumps(value, ensure_ascii=False) + ";\n"
    for key, value in translations.items()
).encode("utf-8")
g=here/'Generated'
extensions = [
 ('ComposeShare','AIComposeShareViewController.swift','ComposeShare-Info.plist'),
 ('ComposeAction','AIComposeActionViewController.swift','ComposeAction-Info.plist'),
 ('SpotlightPreview','SpotlightPreviewViewController.swift','SpotlightPreview-Info.plist')]
# Preflight every additional generated destination before the host installer
# writes any bindings. Keep the original installer's path-alias refusal.
directories = [g, g/'Host', *(g/module for module,_,_ in extensions), g/'Host'/'he.lproj']
files = [
 path for module,template,_ in extensions
 for path in (g/module/template, g/module/'Info.plist')
] + [g/'Host'/'he.lproj'/'Localizable.strings']
for path in directories + files:
 absolute = path.absolute()
 for component in reversed((absolute, *absolute.parents)):
  if component.is_symlink():
   raise SystemExit("Refusing a symlink in an ActionsLab generated destination: " + str(component))
 if path.exists():
  if path in directories and not path.is_dir():
   raise SystemExit("Refusing a non-directory ActionsLab generated destination: " + str(path))
  if path in files and not path.is_file():
   raise SystemExit("Refusing a non-regular ActionsLab generated output: " + str(path))
# Read every extension input before the installer publishes any host bindings.
# Publish these same bytes so a later source read cannot leave partial output.
extension_contents = []
for module,template,info in extensions:
 sources = (integration/'Extensions'/(template+'.template'), integration/'Extensions'/info)
 for source in sources:
  if not source.is_file():
   raise SystemExit("Refusing a missing or non-regular ActionsLab extension source: " + str(source))
 extension_contents.append((module,template,sources[0].read_bytes(),sources[1].read_bytes()))
subprocess.run([sys.executable,str(integration/'install.py'),str(g/'Host'),'--modules','all'],check=True)
for module,template,template_bytes,info_bytes in extension_contents:
 out=g/module
 out.mkdir(parents=True,exist_ok=True)
 (out/template).write_bytes(template_bytes)
 (out/'Info.plist').write_bytes(info_bytes)
loc=g/'Host'/'he.lproj'
loc.mkdir(parents=True,exist_ok=True)
(loc/'Localizable.strings').write_bytes(localization)
subprocess.run(['xcodegen','generate','--spec',str(here/'project.yml')],cwd=here,check=True)
''',
    'Examples/ActionsLab/project.yml': r'''name: iTorahActionsLab
options:
  bundleIdPrefix: com.itorah
  deploymentTarget:
    iOS: "27.0"
packages:
  iTorahShortcutsKit:
    path: ../..
settings:
  base:
    SWIFT_VERSION: "5.0"
    TARGETED_DEVICE_FAMILY: "1,2"
    MARKETING_VERSION: "0.2.0"
    CURRENT_PROJECT_VERSION: "1"
    ITORAH_APP_GROUP: group.il.itorah.shortcuts.qa.sdkpr5.s3be487f3
    ITORAH_HOST_NAMESPACE: sdkpr5-s3be487f3-main
targets:
  ActionsLab:
    type: application
    platform: iOS
    sources: [Sources, Generated/Host]
    dependencies:
      - package: iTorahShortcutsKit
        product: iTorahShortcutsKit
      - package: iTorahShortcutsKit
        product: iTorahShortcutsActions
      - target: ComposeShare
      - target: ComposeAction
      - target: SpotlightPreview
    scheme:
      testTargets: [ActionsSystemTests]
      environmentVariables:
        ITORAH_ACTIONS_TEST_BUNDLE_IDENTIFIER: "$(PRODUCT_BUNDLE_IDENTIFIER)"
    settings:
      base:
        PRODUCT_BUNDLE_IDENTIFIER: il.itorah.shortcuts.qa.sdkpr5.s3be487f3
        PRODUCT_NAME: ActionsLab
        INFOPLIST_FILE: Info.plist
        GENERATE_INFOPLIST_FILE: YES
        INFOPLIST_KEY_UILaunchScreen_Generation: YES
        CODE_SIGN_ENTITLEMENTS: Group.entitlements
  ActionsSecondHost:
    type: application
    platform: iOS
    sources: [Sources, Generated/Host]
    dependencies:
      - package: iTorahShortcutsKit
        product: iTorahShortcutsKit
      - package: iTorahShortcutsKit
        product: iTorahShortcutsActions
    settings:
      base:
        PRODUCT_BUNDLE_IDENTIFIER: il.itorah.shortcuts.qa.sdkpr5.s3be487f3.second
        PRODUCT_NAME: ActionsSecondHost
        ITORAH_HOST_NAMESPACE: sdkpr5-s3be487f3-second
        INFOPLIST_FILE: Info.plist
        GENERATE_INFOPLIST_FILE: YES
        INFOPLIST_KEY_UILaunchScreen_Generation: YES
        CODE_SIGN_ENTITLEMENTS: Group.entitlements
  ComposeShare:
    type: app-extension
    platform: iOS
    sources: [Generated/ComposeShare]
    dependencies:
      - package: iTorahShortcutsKit
        product: iTorahShortcutsActions
    settings:
      base:
        PRODUCT_BUNDLE_IDENTIFIER: il.itorah.shortcuts.qa.sdkpr5.s3be487f3.ComposeShare
        INFOPLIST_FILE: Generated/ComposeShare/Info.plist
        CODE_SIGN_ENTITLEMENTS: Group.entitlements
        APPLICATION_EXTENSION_API_ONLY: YES
  ComposeAction:
    type: app-extension
    platform: iOS
    sources: [Generated/ComposeAction]
    dependencies:
      - package: iTorahShortcutsKit
        product: iTorahShortcutsActions
    settings:
      base:
        PRODUCT_BUNDLE_IDENTIFIER: il.itorah.shortcuts.qa.sdkpr5.s3be487f3.ComposeAction
        INFOPLIST_FILE: Generated/ComposeAction/Info.plist
        CODE_SIGN_ENTITLEMENTS: Group.entitlements
        APPLICATION_EXTENSION_API_ONLY: YES
  SpotlightPreview:
    type: app-extension
    platform: iOS
    sources: [Generated/SpotlightPreview]
    dependencies:
      - package: iTorahShortcutsKit
        product: iTorahShortcutsActions
    settings:
      base:
        PRODUCT_BUNDLE_IDENTIFIER: il.itorah.shortcuts.qa.sdkpr5.s3be487f3.SpotlightPreview
        INFOPLIST_FILE: Generated/SpotlightPreview/Info.plist
        CODE_SIGN_ENTITLEMENTS: Group.entitlements
        APPLICATION_EXTENSION_API_ONLY: YES
  ActionsSystemTests:
    type: bundle.ui-testing
    platform: iOS
    sources: [SystemTests]
    dependencies:
      - target: ActionsLab
    settings:
      base:
        PRODUCT_BUNDLE_IDENTIFIER: il.itorah.shortcuts.qa.sdkpr5.s3be487f3.tests
        GENERATE_INFOPLIST_FILE: YES
        TEST_TARGET_NAME: ActionsLab
        FRAMEWORK_SEARCH_PATHS: "$(inherited) $(PLATFORM_DIR)/Developer/Library/Frameworks"
        OTHER_LDFLAGS: "$(inherited) -framework AppIntentsTesting"
''',
}


# Exact SDK4cf input bodies. Five are unchanged SDK12 fixtures; the original
# installer and app below are copied complete from product4cf, never executed here.
SDK4CF_PREPARATION_FIXTURE = {
    **SDK12_PREPARATION_FIXTURE,
    "HostIntegration/install.py": r'''#!/usr/bin/env python3
"""Install host-local App Intents metadata; original Bridge-only behavior is the default."""
import argparse
from pathlib import Path
ROOT=Path(__file__).resolve().parent
MODULES={"bridge":"HostBindings.swift","pickers":"Pickers.swift","data":"NativeData.swift",
         "devices":"Devices.swift","snippets":"Snippets.swift","compose":"Compose.swift",
         "spotlight":"Spotlight.swift","diagnostics":"Diagnostics.swift"}
def refuse_symlinks(path):
    # Inspect the path as supplied, before mkdir or any binding write. Resolving
    # it first would conceal an alias, including one followed by "..".
    absolute = path.absolute()
    for component in reversed((absolute, *absolute.parents)):
        if component.is_symlink():
            raise SystemExit("Refusing a symlink in the host destination: "
                             + str(component) + ". Use the real directory path.")

p=argparse.ArgumentParser()
p.add_argument("destination",type=Path)
p.add_argument("--modules",nargs="+",choices=[*MODULES,"all"],default=["bridge"])
a=p.parse_args()
selected=list(MODULES) if "all" in a.modules else list(dict.fromkeys(a.modules))
refuse_symlinks(a.destination)
# Preflight all paths before writing anything. No silent overwrites of host code.
pairs=[]
for module in selected:
    filename=MODULES[module]
    source=ROOT/(filename+".template")
    out=a.destination/filename
    refuse_symlinks(out)
    if out.exists() and not out.is_file():
        raise SystemExit("Refusing a non-regular host binding: "+str(out))
    if out.exists() and not out.read_text().startswith("// GENERATED from iTorahShortcutsKit/"):
        raise SystemExit("Refusing to overwrite a non-generated host binding: "+str(out))
    if not source.is_file():
        raise SystemExit("Missing source template: "+str(source))
    pairs.append((source,out))
# Read all selected template bytes before creating or changing host output.
pairs=[(source.read_bytes(),out) for source,out in pairs]
a.destination.mkdir(parents=True,exist_ok=True)
for contents,out in pairs:
    out.write_bytes(contents)
    print(out)
''',
    "Examples/ActionsLab/Sources/ActionsLabApp.swift": r'''import SwiftUI
import iTorahShortcutsActions

@main struct ActionsLabApp:App {
    @State private var status="Ready"
    @State private var started=false
    var body:some Scene {
        WindowGroup {
            NavigationStack {
                List {
                    Section("Shared native actions"){
                        ForEach(["Mixed Menu","Unified native items","Searchable catalog","Native data and rich links","Interactive snippets","Share / Compose","Spotlight / Quick Look","Device snapshots","Diagnostics"],id:\.self){Text($0)}
                    }
                    Section("Verification"){
                        Text(status)
                        Button("Seed sample searchable catalog"){
                            do{try NativePickerCatalog.replace(json:ActionsChecks.catalogJSON);status="Catalog ready"}
                            catch{status=error.localizedDescription}
                        }
                        Button("Run SDK checks"){
                            Task{@MainActor in status="Running";await ActionsChecks.run();status="Report saved"}
                        }
                    }
                }.navigationTitle("iTorah Actions Lab")
                .task {
                    guard !started else{return}
                    started=true
                    let args=ProcessInfo.processInfo.arguments
                    if args.contains("--actions-spotlight-pre-cancel"){
                        await ActionsChecks.run(includeSpotlightPreCancellation:true);status="Report saved"
                    }else if let i=args.firstIndex(of:"--actions-isolation"),args.indices.contains(i+1){
                        await ActionsChecks.isolation(foreign:args[i+1]);status="Isolation report saved"
                    }else if args.contains("--actions-checks"){
                        await ActionsChecks.run();status="Report saved"
                    }else if ProcessInfo.processInfo.arguments.contains("--seed-catalog"){
                        do{try NativePickerCatalog.replace(json:ActionsChecks.catalogJSON);status="Catalog ready"}
                        catch{status=error.localizedDescription}
                    }
                }
            }
        }
    }
}
''',
}

# Exact shared QA4ede preparation project used by both genuine QA44 arms.
SDK_QA44_PREPARATION_FIXTURE = {
    **SDK4CF_PREPARATION_FIXTURE,
    "Examples/ActionsLab/project.yml": r'''name: iTorahActionsLab
options:
  bundleIdPrefix: com.itorah
  deploymentTarget:
    iOS: "27.0"
packages:
  iTorahShortcutsKit:
    path: ../..
settings:
  base:
    SWIFT_VERSION: "5.0"
    TARGETED_DEVICE_FAMILY: "1,2"
    MARKETING_VERSION: "0.2.0"
    CURRENT_PROJECT_VERSION: "1"
    ITORAH_APP_GROUP: group.il.itorah.shortcuts.qa.sdkpr5.s3be487f3
    ITORAH_HOST_NAMESPACE: spotlightcancel-s3be487f3-candidate-main
targets:
  ActionsLab:
    type: application
    platform: iOS
    sources: [Sources, Generated/Host]
    dependencies:
      - package: iTorahShortcutsKit
        product: iTorahShortcutsKit
      - package: iTorahShortcutsKit
        product: iTorahShortcutsActions
      - target: ComposeShare
      - target: ComposeAction
      - target: SpotlightPreview
    scheme:
      testTargets: [ActionsSystemTests]
      environmentVariables:
        ITORAH_ACTIONS_TEST_BUNDLE_IDENTIFIER: "$(PRODUCT_BUNDLE_IDENTIFIER)"
    settings:
      base:
        PRODUCT_BUNDLE_IDENTIFIER: il.itorah.shortcuts.qa.spotlightcancel.s3be487f3.candidate
        PRODUCT_NAME: ActionsLab
        INFOPLIST_FILE: Info.plist
        GENERATE_INFOPLIST_FILE: YES
        INFOPLIST_KEY_UILaunchScreen_Generation: YES
        CODE_SIGN_ENTITLEMENTS: Group.entitlements
  ActionsSecondHost:
    type: application
    platform: iOS
    sources: [Sources, Generated/Host]
    dependencies:
      - package: iTorahShortcutsKit
        product: iTorahShortcutsKit
      - package: iTorahShortcutsKit
        product: iTorahShortcutsActions
    settings:
      base:
        PRODUCT_BUNDLE_IDENTIFIER: il.itorah.shortcuts.qa.spotlightcancel.s3be487f3.candidate.second
        PRODUCT_NAME: ActionsSecondHost
        ITORAH_HOST_NAMESPACE: spotlightcancel-s3be487f3-candidate-second
        INFOPLIST_FILE: Info.plist
        GENERATE_INFOPLIST_FILE: YES
        INFOPLIST_KEY_UILaunchScreen_Generation: YES
        CODE_SIGN_ENTITLEMENTS: Group.entitlements
  ComposeShare:
    type: app-extension
    platform: iOS
    sources: [Generated/ComposeShare]
    dependencies:
      - package: iTorahShortcutsKit
        product: iTorahShortcutsActions
    settings:
      base:
        PRODUCT_BUNDLE_IDENTIFIER: il.itorah.shortcuts.qa.spotlightcancel.s3be487f3.candidate.ComposeShare
        INFOPLIST_FILE: Generated/ComposeShare/Info.plist
        CODE_SIGN_ENTITLEMENTS: Group.entitlements
        APPLICATION_EXTENSION_API_ONLY: YES
  ComposeAction:
    type: app-extension
    platform: iOS
    sources: [Generated/ComposeAction]
    dependencies:
      - package: iTorahShortcutsKit
        product: iTorahShortcutsActions
    settings:
      base:
        PRODUCT_BUNDLE_IDENTIFIER: il.itorah.shortcuts.qa.spotlightcancel.s3be487f3.candidate.ComposeAction
        INFOPLIST_FILE: Generated/ComposeAction/Info.plist
        CODE_SIGN_ENTITLEMENTS: Group.entitlements
        APPLICATION_EXTENSION_API_ONLY: YES
  SpotlightPreview:
    type: app-extension
    platform: iOS
    sources: [Generated/SpotlightPreview]
    dependencies:
      - package: iTorahShortcutsKit
        product: iTorahShortcutsActions
    settings:
      base:
        PRODUCT_BUNDLE_IDENTIFIER: il.itorah.shortcuts.qa.spotlightcancel.s3be487f3.candidate.SpotlightPreview
        INFOPLIST_FILE: Generated/SpotlightPreview/Info.plist
        CODE_SIGN_ENTITLEMENTS: Group.entitlements
        APPLICATION_EXTENSION_API_ONLY: YES
  ActionsSystemTests:
    type: bundle.ui-testing
    platform: iOS
    sources: [SystemTests]
    dependencies:
      - target: ActionsLab
    settings:
      base:
        PRODUCT_BUNDLE_IDENTIFIER: il.itorah.shortcuts.qa.spotlightcancel.s3be487f3.candidate.tests
        GENERATE_INFOPLIST_FILE: YES
        TEST_TARGET_NAME: ActionsLab
        FRAMEWORK_SEARCH_PATHS: "$(inherited) $(PLATFORM_DIR)/Developer/Library/Frameworks"
        OTHER_LDFLAGS: "$(inherited) -framework AppIntentsTesting"
''',
}


class OptionalSystemSharePreparationTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        path = ROOT / (
            "Packages/HanlinAppExtensionsSDK/Tests/"
            "HanlinMiniAppShareUITests/SystemFixtures/prepare_actions_lab.py")
        spec = importlib.util.spec_from_file_location("optional_share_preparation", path)
        cls.adapter = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(cls.adapter)

    def make_fixture(self):
        temporary = tempfile.TemporaryDirectory(prefix="hanlin-share-preparation-")
        self.addCleanup(temporary.cleanup)
        root = Path(temporary.name).resolve()
        sdk = root / "sdk"
        hanlin = root / "hanlin"
        for checkout, files in (
            (sdk, {name: text.encode() for name, text in SDK_PREPARATION_FIXTURE.items()}),
            (hanlin, {name: (ROOT / name).read_bytes()
                      for name in self.adapter.HANLIN_SELECTORS}),
        ):
            checkout.mkdir()
            for name, data in files.items():
                path = checkout / name
                path.parent.mkdir(parents=True, exist_ok=True)
                path.write_bytes(data)
            subprocess.run(["git", "-c", "init.defaultBranch=fixture", "init", "-q", str(checkout)],
                           check=True, stdout=subprocess.PIPE, stderr=subprocess.PIPE)
            subprocess.run(["git", "-C", str(checkout), "add", "."], check=True)
            subprocess.run([
                "git", "-C", str(checkout), "-c", "user.name=Fixture",
                "-c", "user.email=fixture@example.invalid", "-c", "commit.gpgsign=false",
                "commit", "-qm", "Exact preparation inputs",
            ], check=True, stdout=subprocess.PIPE, stderr=subprocess.PIPE)
        output = sdk / "Examples/ActionsLab/Generated/HanlinShareSystemLab"
        return {
            "sdk_root": sdk, "sdk_revision": self.adapter.git(sdk, "rev-parse", "HEAD").decode().strip(),
            "hanlin_root": hanlin, "hanlin_revision": self.adapter.git(hanlin, "rev-parse", "HEAD").decode().strip(),
            "output": output, "native_cache": output / "NativeArtifacts",
        }

    def tracked_bytes(self, root):
        return {
            name.decode(): (root / name.decode()).read_bytes()
            for name in self.adapter.git(root, "ls-files", "-z").split(b"\0") if name
        }

    def test_optional_preparation_preserves_sources_and_exact_original_app_switch(self):
        arguments = self.make_fixture()
        sdk = arguments["sdk_root"]
        hanlin = arguments["hanlin_root"]
        before = (self.tracked_bytes(sdk), self.tracked_bytes(hanlin))
        receipt = self.adapter.prepare_actions_lab(**arguments)
        output = arguments["output"]
        app = (output / "ActionsLabApp.swift").read_bytes()
        self.assertEqual(hashlib.sha256(app).hexdigest(),
                         "edc6ea451102d358b8c23f0559a075185a1a1ac8b07b82fc81bbfadc57157557")
        # Independent original augmented offsets, not the producer's offsets.
        restored = app
        for start, end in ((2360, 2374), (376, 518), (158, 335)):
            restored = restored[:start] + restored[end:]
        self.assertEqual(restored, before[0]["Examples/ActionsLab/Sources/ActionsLabApp.swift"])
        self.assertEqual((self.tracked_bytes(sdk), self.tracked_bytes(hanlin)), before)
        self.assertEqual(set(receipt["sdkInputs"]), set(before[0]))
        self.assertEqual(set(receipt["hanlinInputs"]), set(before[1]))
        self.assertEqual(receipt, json.loads((output / "PREPARATION.json").read_text()))
        self.assertFalse(receipt["producerExecuted"])
        self.assertFalse(receipt["buildExecuted"])
        self.assertFalse(receipt["systemTestsExecuted"])
        self.assertEqual({path.name for path in output.iterdir()}, {
            "ActionsLabApp.swift", "Info.plist", "project.json",
            "HanlinSDK.lock.json", "PREPARATION.json",
        })
        self.assertFalse((output / "Vendor").exists())
        self.assertFalse(arguments["native_cache"].exists())
        self.assertFalse((sdk / "Examples/ActionsLab/Generated/Host").exists())

    def test_optional_preparation_binds_original_targets_storage_and_producers(self):
        arguments = self.make_fixture()
        receipt = self.adapter.prepare_actions_lab(**arguments)
        output = arguments["output"]
        lab = arguments["sdk_root"] / "Examples/ActionsLab"
        fixture = arguments["hanlin_root"] / self.adapter.FIXTURE
        overlay = json.loads((output / "project.json").read_text())
        self.assertEqual(overlay["include"], [{"path": str(lab / "project.yml"), "relativePaths": True}])
        self.assertEqual(set(overlay["targets"]), {
            "ActionsLab", "HanlinMiniAppsQA", "HanlinShareSystemTests",
        })
        self.assertNotIn("ActionsSecondHost", overlay["targets"])
        self.assertNotIn("ComposeShare", overlay["targets"])
        host = overlay["targets"]["ActionsLab"]
        self.assertEqual(host["sources:REPLACE"], [
            {"path": str(lab / "Sources"), "excludes": ["ActionsLabApp.swift"]},
            str(lab / "Generated/Host"), str(output / "ActionsLabApp.swift"),
            str(fixture / "HanlinSystemShareLab.swift"),
        ])
        self.assertEqual(host["dependencies:REPLACE"], [
            {"package": "iTorahShortcutsKit", "product": "iTorahShortcutsKit"},
            {"package": "iTorahShortcutsKit", "product": "iTorahShortcutsActions"},
            *({"package": "HanlinSDK", "product": name} for name in (
                "HanlinExtensionContracts", "HanlinPlatformContracts", "HanlinScriptContracts",
                "HanlinScriptExtensions", "HanlinTranslationUI")),
            {"target": "HanlinMiniAppsQA"}, {"target": "ComposeAction"}, {"target": "SpotlightPreview"},
        ])
        self.assertEqual(host["settings"]["base"]["INFOPLIST_FILE"], str(output / "Info.plist"))
        self.assertEqual(overlay["packages"], {"HanlinSDK": {"path": str(output / "Vendor/HanlinSDK")}})
        configuration = {
            "AppGroupIdentifier": "group.com.itorah.shortcuts.kit.actions.qa",
            "StorageNamespace": "SystemShareQA/3be487f3",
        }
        host_info = plistlib.loads((output / "Info.plist").read_bytes())
        self.assertEqual(host_info.pop("HanlinExtensionHost"), configuration)
        self.assertEqual(host_info, plistlib.loads((lab / "Info.plist").read_bytes()))
        qa_info = plistlib.loads((fixture / "HanlinMiniAppsQA/Info.plist").read_bytes())
        self.assertEqual(qa_info["HanlinExtensionHost"], configuration)
        qa = overlay["targets"]["HanlinMiniAppsQA"]
        self.assertEqual(qa["settings"]["base"]["CODE_SIGN_ENTITLEMENTS"], str(lab / "Group.entitlements"))
        self.assertEqual(qa["settings"]["base"]["PRODUCT_BUNDLE_IDENTIFIER"],
                         "com.itorah.shortcuts.kit.actionslab.hanlinshare")
        self.assertEqual(qa["dependencies"], [
            {"package": "HanlinSDK", "product": name} for name in (
                "HanlinExtensionContracts", "HanlinMiniAppShareUI", "HanlinPlatformContracts",
                "HanlinScriptExtensions", "HanlinScriptStore")
        ])
        self.assertEqual(overlay["schemes"]["HanlinShareSystemLab"], {
            "build": {"targets": {"ActionsLab": "all", "HanlinShareSystemTests": ["test"]}},
            "test": {"gatherCoverageData": False, "targets": ["HanlinShareSystemTests"]},
        })
        ui = overlay["targets"]["HanlinShareSystemTests"]
        self.assertEqual(ui["sources"], [str(fixture / "HanlinShareSystemTests")])
        self.assertEqual(ui["dependencies"], [{"target": "ActionsLab"}])
        self.assertEqual(ui["settings"]["base"]["TEST_TARGET_NAME"], "ActionsLab")
        self.assertIn("-framework AppIntentsTesting", ui["settings"]["base"]["OTHER_LDFLAGS"])
        lock = json.loads((output / "HanlinSDK.lock.json").read_text())
        self.assertEqual(lock, {"revision": arguments["hanlin_revision"], "products": [
            "HanlinExtensionContracts", "HanlinPlatformContracts", "HanlinScriptContracts",
            "HanlinScriptExtensions", "HanlinScriptStore", "HanlinTranslationUI", "HanlinMiniAppShareUI",
        ]})
        installer = str(arguments["hanlin_root"] / "Scripts/SDK/install.py")
        common = [sys.executable, installer, "--host-root", str(output),
                  "--lock", str(output / "HanlinSDK.lock.json"), "--destination", "Vendor/HanlinSDK"]
        self.assertEqual(receipt["commands"], [
            {"argv": [*common, "--cache", str(arguments["native_cache"]),
                      "--source-cache", str(arguments["hanlin_root"])], "cwd": str(arguments["hanlin_root"])},
            {"argv": [*common, "--check"], "cwd": str(arguments["hanlin_root"])},
            {"argv": [sys.executable, str(lab / "generate.py")], "cwd": str(lab)},
            {"argv": ["xcodegen", "generate", "--spec", str(output / "project.json"),
                      "--project", str(lab)], "cwd": str(lab)},
        ])

    def test_optional_preparation_rejects_stale_missing_or_ambiguous_sources(self):
        for variant in ("short_revision", "wrong_revision", "dirty_app",
                        "missing_controller", "changed_committed_app"):
            with self.subTest(variant=variant):
                arguments = self.make_fixture()
                sdk = arguments["sdk_root"]
                app = sdk / "Examples/ActionsLab/Sources/ActionsLabApp.swift"
                if variant == "short_revision":
                    arguments["hanlin_revision"] = arguments["hanlin_revision"][:8]
                elif variant == "wrong_revision":
                    arguments["sdk_revision"] = "0" * 40
                elif variant == "dirty_app":
                    app.write_bytes(app.read_bytes() + b"\n// stale uncommitted input\n")
                elif variant == "missing_controller":
                    (arguments["hanlin_root"] / self.adapter.FIXTURE
                     / "HanlinMiniAppsQA/HanlinSystemShareViewController.swift").unlink()
                else:
                    app.write_bytes(app.read_bytes() + b"\n// unsupported committed input\n")
                    subprocess.run(["git", "-C", str(sdk), "add", "."], check=True)
                    subprocess.run([
                        "git", "-C", str(sdk), "-c", "user.name=Fixture",
                        "-c", "user.email=fixture@example.invalid", "-c", "commit.gpgsign=false",
                        "commit", "-qm", "Unsupported app",
                    ], check=True, stdout=subprocess.PIPE, stderr=subprocess.PIPE)
                    arguments["sdk_revision"] = self.adapter.git(sdk, "rev-parse", "HEAD").decode().strip()
                with self.assertRaises((ValueError, FileNotFoundError)):
                    self.adapter.prepare_actions_lab(**arguments)
                self.assertFalse(arguments["output"].exists())
                self.assertFalse((sdk / "Examples/ActionsLab/Generated").exists())

    def test_optional_preparation_refuses_occupied_or_overlapping_outputs(self):
        for variant in ("occupied_directory", "occupied_file", "symlink",
                        "source_overlap", "outside_cache", "same_checkout",
                        "cache_collides_with_installation", "cache_collides_with_output"):
            with self.subTest(variant=variant):
                arguments = self.make_fixture()
                sdk = arguments["sdk_root"]
                original_output = arguments["output"]
                marker = b"original occupied data\n"
                if variant.startswith("occupied") or variant == "symlink":
                    original_output.parent.mkdir()
                    if variant == "occupied_directory":
                        original_output.mkdir()
                        (original_output / "marker").write_bytes(marker)
                    elif variant == "occupied_file":
                        original_output.write_bytes(marker)
                    else:
                        original_output.symlink_to(arguments["hanlin_root"], target_is_directory=True)
                elif variant == "source_overlap":
                    arguments["output"] = sdk / "Examples/ActionsLab/Sources"
                elif variant == "outside_cache":
                    arguments["native_cache"] = arguments["hanlin_root"] / "cache"
                elif variant == "cache_collides_with_installation":
                    arguments["native_cache"] = original_output / "Vendor/HanlinSDK"
                elif variant == "cache_collides_with_output":
                    arguments["native_cache"] = original_output / "ActionsLabApp.swift"
                else:
                    arguments["hanlin_root"] = sdk
                before = self.tracked_bytes(sdk)
                with self.assertRaises(ValueError):
                    self.adapter.prepare_actions_lab(**arguments)
                self.assertEqual(self.tracked_bytes(sdk), before)
                if variant == "occupied_directory":
                    self.assertEqual((original_output / "marker").read_bytes(), marker)
                    self.assertEqual({path.name for path in original_output.iterdir()}, {"marker"})
                elif variant == "occupied_file":
                    self.assertEqual(original_output.read_bytes(), marker)
                elif variant == "symlink":
                    self.assertTrue(original_output.is_symlink())
                else:
                    self.assertFalse(original_output.exists())


    def commit_sdk_inputs(self, arguments, replacements):
        sdk = arguments["sdk_root"]
        for name, text in replacements.items():
            path = sdk / name
            if text is None:
                path.unlink()
            else:
                path.write_bytes(text.encode())
        subprocess.run(["git", "-C", str(sdk), "add", "--all"], check=True)
        subprocess.run([
            "git", "-C", str(sdk), "-c", "user.name=Fixture",
            "-c", "user.email=fixture@example.invalid", "-c", "commit.gpgsign=false",
            "commit", "-qm", "Exact SDK preparation profile",
        ], check=True, stdout=subprocess.PIPE, stderr=subprocess.PIPE)
        arguments["sdk_revision"] = self.adapter.git(sdk, "rev-parse", "HEAD").decode().strip()

    def test_optional_preparation_accepts_complete_sdk580_profile(self):
        arguments = self.make_fixture()
        self.commit_sdk_inputs(arguments, SDK580_PREPARATION_FIXTURE)
        sdk = arguments["sdk_root"]
        hanlin = arguments["hanlin_root"]
        before = (self.tracked_bytes(sdk), self.tracked_bytes(hanlin))
        receipt = self.adapter.prepare_actions_lab(**arguments)
        output = arguments["output"]
        self.assertEqual(receipt["sdkRevision"], arguments["sdk_revision"])
        self.assertEqual(
            {name: row["sha256"] for name, row in receipt["sdkInputs"].items()},
            {name: hashlib.sha256(text.encode()).hexdigest()
             for name, text in SDK580_PREPARATION_FIXTURE.items()},
        )
        self.assertEqual((self.tracked_bytes(sdk), self.tracked_bytes(hanlin)), before)
        self.assertEqual(receipt, json.loads((output / "PREPARATION.json").read_text()))
        self.assertFalse(receipt["producerExecuted"])
        self.assertFalse(receipt["buildExecuted"])
        self.assertFalse(receipt["systemTestsExecuted"])
        self.assertEqual(hashlib.sha256((output / "ActionsLabApp.swift").read_bytes()).hexdigest(),
                         "edc6ea451102d358b8c23f0559a075185a1a1ac8b07b82fc81bbfadc57157557")
        overlay = json.loads((output / "project.json").read_text())
        lab = sdk / "Examples/ActionsLab"
        self.assertEqual(overlay["include"],
                         [{"path": str(lab / "project.yml"), "relativePaths": True}])
        self.assertEqual(receipt["commands"][2:],
                         [{"argv": [sys.executable, str(lab / "generate.py")], "cwd": str(lab)},
                          {"argv": ["xcodegen", "generate", "--spec", str(output / "project.json"),
                                    "--project", str(lab)], "cwd": str(lab)}])
        self.assertFalse((output / "Vendor").exists())
        self.assertFalse(arguments["native_cache"].exists())
        self.assertFalse((lab / "Generated/Host").exists())

    def test_optional_preparation_rejects_mixed_sdk_profiles_before_writes(self):
        for changed in ("Examples/ActionsLab/generate.py", "Examples/ActionsLab/project.yml"):
            with self.subTest(changed=changed):
                arguments = self.make_fixture()
                self.commit_sdk_inputs(arguments, {changed: SDK580_PREPARATION_FIXTURE[changed]})
                before = (self.tracked_bytes(arguments["sdk_root"]),
                          self.tracked_bytes(arguments["hanlin_root"]))
                with self.assertRaises(ValueError):
                    self.adapter.prepare_actions_lab(**arguments)
                self.assertEqual((self.tracked_bytes(arguments["sdk_root"]),
                                  self.tracked_bytes(arguments["hanlin_root"])), before)
                self.assertFalse(arguments["output"].exists())
                self.assertFalse((arguments["sdk_root"] / "Examples/ActionsLab/Generated").exists())

    def test_optional_preparation_rejects_incomplete_or_dirty_sdk_profiles(self):
        for profile_name, profile in (("SDK1f1", SDK_PREPARATION_FIXTURE),
                                      ("SDK580", SDK580_PREPARATION_FIXTURE)):
            for missing in profile:
                with self.subTest(profile=profile_name, missing=missing):
                    arguments = self.make_fixture()
                    self.commit_sdk_inputs(arguments, {**profile, missing: None})
                    before = (self.tracked_bytes(arguments["sdk_root"]),
                              self.tracked_bytes(arguments["hanlin_root"]))
                    with self.assertRaises(ValueError):
                        self.adapter.prepare_actions_lab(**arguments)
                    self.assertEqual((self.tracked_bytes(arguments["sdk_root"]),
                                      self.tracked_bytes(arguments["hanlin_root"])), before)
                    self.assertFalse(arguments["output"].exists())
                    self.assertFalse((arguments["sdk_root"] / "Examples/ActionsLab/Generated").exists())
        for dirty in ("Examples/ActionsLab/generate.py", "Examples/ActionsLab/project.yml"):
            with self.subTest(profile="SDK580", dirty=dirty):
                arguments = self.make_fixture()
                self.commit_sdk_inputs(arguments, SDK580_PREPARATION_FIXTURE)
                path = arguments["sdk_root"] / dirty
                path.write_bytes(path.read_bytes() + b"\n# uncommitted profile change\n")
                before = (self.tracked_bytes(arguments["sdk_root"]),
                          self.tracked_bytes(arguments["hanlin_root"]))
                with self.assertRaisesRegex(ValueError, "Source differs from the requested revision"):
                    self.adapter.prepare_actions_lab(**arguments)
                self.assertEqual((self.tracked_bytes(arguments["sdk_root"]),
                                  self.tracked_bytes(arguments["hanlin_root"])), before)
                self.assertFalse(arguments["output"].exists())
                self.assertFalse((arguments["sdk_root"] / "Examples/ActionsLab/Generated").exists())


    def test_optional_preparation_binds_complete_sdk12_qa_profile(self):
        arguments = self.make_fixture()
        self.commit_sdk_inputs(arguments, SDK12_PREPARATION_FIXTURE)
        sdk, hanlin, output = (arguments[name] for name in ("sdk_root", "hanlin_root", "output"))
        before = (self.tracked_bytes(sdk), self.tracked_bytes(hanlin))
        receipt = self.adapter.prepare_actions_lab(**arguments)
        lab = sdk / "Examples/ActionsLab"
        fixture = hanlin / self.adapter.FIXTURE
        bundle = "il.itorah.shortcuts.qa.sdkpr5.s3be487f3"
        group = "group.il.itorah.shortcuts.qa.sdkpr5.s3be487f3"
        self.assertEqual(
            {name: row["sha256"] for name, row in receipt["sdkInputs"].items()},
            {name: hashlib.sha256(text.encode()).hexdigest()
             for name, text in SDK12_PREPARATION_FIXTURE.items()},
        )
        self.assertEqual((self.tracked_bytes(sdk), self.tracked_bytes(hanlin)), before)
        self.assertEqual(receipt, json.loads((output / "PREPARATION.json").read_text()))
        self.assertFalse(receipt["producerExecuted"])
        self.assertFalse(receipt["buildExecuted"])
        self.assertFalse(receipt["systemTestsExecuted"])
        self.assertEqual({path.name for path in output.iterdir()}, {
            "ActionsLabApp.swift", "Info.plist", "project.json", "HanlinSDK.lock.json",
            "HanlinMiniAppsQA-Info.plist", "HanlinShareSystemTests.swift", "PREPARATION.json",
        })
        configuration = {"AppGroupIdentifier": group, "StorageNamespace": "SystemShareQA/3be487f3"}
        host_info = plistlib.loads((output / "Info.plist").read_bytes())
        self.assertEqual(host_info.pop("HanlinExtensionHost"), configuration)
        self.assertEqual(host_info, plistlib.loads((lab / "Info.plist").read_bytes()))
        qa_info = plistlib.loads((output / "HanlinMiniAppsQA-Info.plist").read_bytes())
        expected_info = plistlib.loads((fixture / "HanlinMiniAppsQA/Info.plist").read_bytes())
        expected_info["HanlinExtensionHost"] = configuration
        self.assertEqual(qa_info, expected_info)
        overlay = json.loads((output / "project.json").read_text())
        self.assertEqual(overlay["include"], [{"path": str(lab / "project.yml"), "relativePaths": True}])
        self.assertEqual(set(overlay["targets"]), {"ActionsLab", "HanlinMiniAppsQA", "HanlinShareSystemTests"})
        self.assertEqual(overlay["targets"]["ActionsLab"]["settings"]["base"],
                         {"INFOPLIST_FILE": str(output / "Info.plist")})
        qa = overlay["targets"]["HanlinMiniAppsQA"]
        self.assertEqual(qa["sources"], [str(fixture / "HanlinMiniAppsQA")])
        self.assertEqual(qa["settings"]["base"]["PRODUCT_BUNDLE_IDENTIFIER"], bundle + ".hanlinshare")
        self.assertEqual(qa["settings"]["base"]["ITORAH_APP_GROUP"], group)
        self.assertEqual(qa["settings"]["base"]["CODE_SIGN_ENTITLEMENTS"], str(lab / "Group.entitlements"))
        self.assertEqual(qa["settings"]["base"]["INFOPLIST_FILE"], str(output / "HanlinMiniAppsQA-Info.plist"))
        ui = overlay["targets"]["HanlinShareSystemTests"]
        self.assertEqual(ui["sources"], [str(output / "HanlinShareSystemTests.swift")])
        self.assertEqual(ui["settings"]["base"]["PRODUCT_BUNDLE_IDENTIFIER"], bundle + ".shareuitests")
        self.assertEqual(ui["settings"]["base"]["TEST_TARGET_NAME"], "ActionsLab")
        original_ui = (fixture / "HanlinShareSystemTests/HanlinShareSystemTests.swift").read_bytes()
        bound_ui = (output / "HanlinShareSystemTests.swift").read_bytes()
        old_literal, new_literal = b'"com.itorah.shortcuts.kit.actionslab"', ('"' + bundle + '"').encode()
        self.assertEqual(original_ui.count(old_literal), 3)
        self.assertEqual(bound_ui.count(new_literal), 3)
        self.assertNotIn(old_literal, bound_ui)
        self.assertEqual(bound_ui.replace(new_literal, old_literal), original_ui)
        self.assertEqual(hashlib.sha256((output / "ActionsLabApp.swift").read_bytes()).hexdigest(),
                         "edc6ea451102d358b8c23f0559a075185a1a1ac8b07b82fc81bbfadc57157557")
        self.assertEqual(overlay["schemes"]["HanlinShareSystemLab"], {
            "build": {"targets": {"ActionsLab": "all", "HanlinShareSystemTests": ["test"]}},
            "test": {"gatherCoverageData": False, "targets": ["HanlinShareSystemTests"]},
        })
        installer = str(hanlin / "Scripts/SDK/install.py")
        common = [sys.executable, installer, "--host-root", str(output),
                  "--lock", str(output / "HanlinSDK.lock.json"), "--destination", "Vendor/HanlinSDK"]
        self.assertEqual(receipt["commands"], [
            {"argv": [*common, "--cache", str(arguments["native_cache"]),
                      "--source-cache", str(hanlin)], "cwd": str(hanlin)},
            {"argv": [*common, "--check"], "cwd": str(hanlin)},
            {"argv": [sys.executable, str(lab / "generate.py")], "cwd": str(lab)},
            {"argv": ["xcodegen", "generate", "--spec", str(output / "project.json"),
                      "--project", str(lab)], "cwd": str(lab)},
        ])
        for name, row in receipt["outputs"].items():
            data = (output / name).read_bytes()
            self.assertEqual(row, {"bytes": len(data), "sha256": hashlib.sha256(data).hexdigest()})
        self.assertFalse((output / "Vendor").exists())
        self.assertFalse(arguments["native_cache"].exists())
        self.assertFalse((lab / "Generated/Host").exists())

    def test_optional_preparation_rejects_mixed_incomplete_or_dirty_sdk12_profile(self):
        variants = [
            (legacy_name + ":" + changed, {**SDK12_PREPARATION_FIXTURE, changed: legacy[changed]}, None)
            for legacy_name, legacy in (("SDK1f1", SDK_PREPARATION_FIXTURE),
                                        ("SDK580", SDK580_PREPARATION_FIXTURE))
            for changed in ("Examples/ActionsLab/generate.py", "Examples/ActionsLab/project.yml")
        ]
        variants += [("missing:" + missing, {**SDK12_PREPARATION_FIXTURE, missing: None}, None)
                     for missing in SDK12_PREPARATION_FIXTURE]
        variants += [("dirty:" + dirty, SDK12_PREPARATION_FIXTURE, dirty)
                     for dirty in ("Examples/ActionsLab/generate.py", "Examples/ActionsLab/project.yml")]
        for name, profile, dirty in variants:
            with self.subTest(variant=name):
                arguments = self.make_fixture()
                self.commit_sdk_inputs(arguments, profile)
                if dirty:
                    path = arguments["sdk_root"] / dirty
                    path.write_bytes(path.read_bytes() + b"\n# uncommitted SDK12 input\n")
                before = (self.tracked_bytes(arguments["sdk_root"]),
                          self.tracked_bytes(arguments["hanlin_root"]))
                with self.assertRaises(ValueError):
                    self.adapter.prepare_actions_lab(**arguments)
                self.assertEqual((self.tracked_bytes(arguments["sdk_root"]),
                                  self.tracked_bytes(arguments["hanlin_root"])), before)
                self.assertFalse(arguments["output"].exists())
                self.assertFalse((arguments["sdk_root"] / "Examples/ActionsLab/Generated").exists())

    def test_optional_preparation_binds_sdk16_product_and_rejects_qa_projects(self):
        # Exact product18980 app; the other six inputs are unchanged SDK12 bytes.
        app_path = "Examples/ActionsLab/Sources/ActionsLabApp.swift"
        project_path = "Examples/ActionsLab/project.yml"
        profile = {
            **SDK12_PREPARATION_FIXTURE,
            app_path: r'''import SwiftUI
import iTorahShortcutsActions

@main struct ActionsLabApp:App {
    @State private var status="Ready"
    @State private var started=false
    var body:some Scene {
        WindowGroup {
            NavigationStack {
                List {
                    Section("Shared native actions"){
                        ForEach(["Mixed Menu","Unified native items","Searchable catalog","Native data and rich links","Interactive snippets","Share / Compose","Spotlight / Quick Look","Device snapshots","Diagnostics"],id:\.self){Text($0)}
                    }
                    Section("Verification"){
                        Text(status)
                        Button("Seed sample searchable catalog"){
                            do{try NativePickerCatalog.replace(json:ActionsChecks.catalogJSON);status="Catalog ready"}
                            catch{status=error.localizedDescription}
                        }
                        Button("Run SDK checks"){
                            Task{@MainActor in status="Running";await ActionsChecks.run();status="Report saved"}
                        }
                    }
                }.navigationTitle("iTorah Actions Lab")
                .task {
                    guard !started else{return}
                    started=true
                    let args=ProcessInfo.processInfo.arguments
                    if args.contains("--actions-spotlight-pre-cancel"){
                        await ActionsChecks.run(includeSpotlightPreCancellation:true);status="Report saved"
                    }else if let i=args.firstIndex(of:"--actions-isolation"),args.indices.contains(i+1){
                        await ActionsChecks.isolation(foreign:args[i+1]);status="Isolation report saved"
                    }else if args.contains("--actions-checks"){
                        await ActionsChecks.run();status="Report saved"
                    }else if ProcessInfo.processInfo.arguments.contains("--seed-catalog"){
                        do{try NativePickerCatalog.replace(json:ActionsChecks.catalogJSON);status="Catalog ready"}
                        catch{status=error.localizedDescription}
                    }
                }
            }
        }
    }
}
''',
        }
        original_app = profile[app_path].encode()
        self.assertEqual(hashlib.sha256(original_app).hexdigest(),
                         "2a28c5bfb1014d90992b4cad67e9c5c313c340b7bd7ce39cef33cbe61dafe4f8")
        self.assertEqual(original_app[158:178], b"var body:some Scene ")
        self.assertEqual(original_app[199:202], b" {\n")
        self.assertEqual(original_app[2227:], b"}\n    }\n}\n")
        arguments = self.make_fixture()
        self.commit_sdk_inputs(arguments, profile)
        sdk, hanlin, output = (arguments[name] for name in ("sdk_root", "hanlin_root", "output"))
        before = (self.tracked_bytes(sdk), self.tracked_bytes(hanlin))
        receipt = self.adapter.prepare_actions_lab(**arguments)
        self.assertEqual(
            {name: row["sha256"] for name, row in receipt["sdkInputs"].items()},
            {name: hashlib.sha256(text.encode()).hexdigest() for name, text in profile.items()},
        )
        app = (output / "ActionsLabApp.swift").read_bytes()
        self.assertEqual(hashlib.sha256(app).hexdigest(),
                         "8d9f79f083f6c6cb1242e2b15221cd7564ef2addd746575274c01d1cec5db011")
        # Independently pinned augmented ranges restore every original app byte,
        # including the Spotlight flag, isolation, normal checks and catalog path.
        restored = app
        for start, end in ((2546, 2560), (376, 518), (158, 335)):
            restored = restored[:start] + restored[end:]
        self.assertEqual(restored, original_app)
        configuration = {
            "AppGroupIdentifier": "group.il.itorah.shortcuts.qa.sdkpr5.s3be487f3",
            "StorageNamespace": "SystemShareQA/3be487f3",
        }
        for name in ("Info.plist", "HanlinMiniAppsQA-Info.plist"):
            self.assertEqual(plistlib.loads((output / name).read_bytes())["HanlinExtensionHost"],
                             configuration)
        bundle = "il.itorah.shortcuts.qa.sdkpr5.s3be487f3"
        overlay = json.loads((output / "project.json").read_text())
        qa = overlay["targets"]["HanlinMiniAppsQA"]["settings"]["base"]
        ui = overlay["targets"]["HanlinShareSystemTests"]
        self.assertEqual(qa["PRODUCT_BUNDLE_IDENTIFIER"], bundle + ".hanlinshare")
        self.assertEqual(qa["ITORAH_APP_GROUP"], configuration["AppGroupIdentifier"])
        self.assertEqual(qa["INFOPLIST_FILE"], str(output / "HanlinMiniAppsQA-Info.plist"))
        self.assertEqual(ui["settings"]["base"]["PRODUCT_BUNDLE_IDENTIFIER"], bundle + ".shareuitests")
        self.assertEqual(ui["sources"], [str(output / "HanlinShareSystemTests.swift")])
        original_ui = (hanlin / self.adapter.FIXTURE
                       / "HanlinShareSystemTests/HanlinShareSystemTests.swift").read_bytes()
        bound_ui = (output / "HanlinShareSystemTests.swift").read_bytes()
        old_literal, new_literal = b'"com.itorah.shortcuts.kit.actionslab"', ('"' + bundle + '"').encode()
        self.assertEqual(bound_ui.count(new_literal), 3)
        self.assertEqual(bound_ui.replace(new_literal, old_literal), original_ui)
        lab = sdk / "Examples/ActionsLab"
        installer = str(hanlin / "Scripts/SDK/install.py")
        common = [sys.executable, installer, "--host-root", str(output),
                  "--lock", str(output / "HanlinSDK.lock.json"), "--destination", "Vendor/HanlinSDK"]
        self.assertEqual(receipt["commands"], [
            {"argv": [*common, "--cache", str(arguments["native_cache"]),
                      "--source-cache", str(hanlin)], "cwd": str(hanlin)},
            {"argv": [*common, "--check"], "cwd": str(hanlin)},
            {"argv": [sys.executable, str(lab / "generate.py")], "cwd": str(lab)},
            {"argv": ["xcodegen", "generate", "--spec", str(output / "project.json"),
                      "--project", str(lab)], "cwd": str(lab)},
        ])
        self.assertEqual((self.tracked_bytes(sdk), self.tracked_bytes(hanlin)), before)
        self.assertEqual(receipt, json.loads((output / "PREPARATION.json").read_text()))
        for name in ("producerExecuted", "buildExecuted", "systemTestsExecuted"):
            self.assertFalse(receipt[name])
        self.assertEqual({path.name for path in output.iterdir()}, {
            "ActionsLabApp.swift", "Info.plist", "project.json", "HanlinSDK.lock.json",
            "HanlinMiniAppsQA-Info.plist", "HanlinShareSystemTests.swift", "PREPARATION.json",
        })
        self.assertFalse((output / "Vendor").exists())
        self.assertFalse(arguments["native_cache"].exists())
        self.assertFalse((lab / "Generated/Host").exists())

        # Reconstruct both authentic QA project bodies, then bind their full hashes.
        # Neither the 9f7e candidate nor e37d baseline is the product18980 profile.
        variants = [("mixed-SDK580-generator", {
            **profile, "Examples/ActionsLab/generate.py":
                SDK580_PREPARATION_FIXTURE["Examples/ActionsLab/generate.py"],
        })]
        for variant, expected_sha in (
            ("candidate", "797081e74e234cd8f4e350ac094c21eddf61024905f6c6a27ddfb2ca36acf499"),
            ("baseline", "9373ed8cab54cd4938fd4473b01ef2c70e17d32af35f8a43d9f18927cb4c1d4f"),
        ):
            project = profile[project_path].replace(
                "ITORAH_HOST_NAMESPACE: sdkpr5-s3be487f3-",
                "ITORAH_HOST_NAMESPACE: spotlightcancel-s3be487f3-" + variant + "-",
            ).replace(
                "PRODUCT_BUNDLE_IDENTIFIER: il.itorah.shortcuts.qa.sdkpr5.s3be487f3",
                "PRODUCT_BUNDLE_IDENTIFIER: il.itorah.shortcuts.qa.spotlightcancel.s3be487f3." + variant,
            )
            self.assertEqual(hashlib.sha256(project.encode()).hexdigest(), expected_sha)
            variants.append(("QA-" + variant, {**profile, project_path: project}))
        for name, rejected in variants:
            with self.subTest(profile=name):
                arguments = self.make_fixture()
                self.commit_sdk_inputs(arguments, rejected)
                before = (self.tracked_bytes(arguments["sdk_root"]),
                          self.tracked_bytes(arguments["hanlin_root"]))
                with self.assertRaisesRegex(ValueError, "Unsupported or incomplete original SDK input profile"):
                    self.adapter.prepare_actions_lab(**arguments)
                self.assertEqual((self.tracked_bytes(arguments["sdk_root"]),
                                  self.tracked_bytes(arguments["hanlin_root"])), before)
                self.assertFalse(arguments["output"].exists())
                self.assertFalse((arguments["sdk_root"] / "Examples/ActionsLab/Generated").exists())

    def test_optional_preparation_binds_complete_sdk4cf_profile(self):
        expected = {
            "Package.swift": "4ec9bd793dcf3fca0e1a79dff942cb578f5b6a81c19418cfb34cd8a42cd5375e",
            "HostIntegration/install.py": "216574cc16d5be613a5c68bb843fcd29a297a9315d3b28aba43bfc592e4b536d",
            "Examples/ActionsLab/generate.py": "0d38ae9e7dfebfe1a4dae5c5485b3eedca0c292a14ce88682ab2bc3a940ae4b1",
            "Examples/ActionsLab/project.yml": "d94ac57394d00629fe38430c08f2d5b18866220cba3053400939952aee8a9f1b",
            "Examples/ActionsLab/Sources/ActionsLabApp.swift": "2a28c5bfb1014d90992b4cad67e9c5c313c340b7bd7ce39cef33cbe61dafe4f8",
            "Examples/ActionsLab/Info.plist": "29fa63d5d8051c34afd5716c20383a73c69230ab7671d8d3bbe1efb8648666d7",
            "Examples/ActionsLab/Group.entitlements": "fafc2ed1ace17c13faa3bc7938a00ac3e6579093918c95143087b8a41f3011ad"
        }
        self.assertEqual(
            {name: hashlib.sha256(text.encode()).hexdigest()
             for name, text in SDK4CF_PREPARATION_FIXTURE.items()}, expected)
        arguments = self.make_fixture()
        self.commit_sdk_inputs(arguments, SDK4CF_PREPARATION_FIXTURE)
        sdk, hanlin, output = (arguments[name] for name in ("sdk_root", "hanlin_root", "output"))
        before = (self.tracked_bytes(sdk), self.tracked_bytes(hanlin))
        receipt = self.adapter.prepare_actions_lab(**arguments)
        self.assertEqual({name: row["sha256"] for name, row in receipt["sdkInputs"].items()}, expected)
        self.assertEqual((self.tracked_bytes(sdk), self.tracked_bytes(hanlin)), before)
        self.assertEqual(receipt, json.loads((output / "PREPARATION.json").read_text()))
        self.assertFalse(receipt["producerExecuted"])
        self.assertFalse(receipt["buildExecuted"])
        self.assertFalse(receipt["systemTestsExecuted"])
        self.assertEqual({path.name for path in output.iterdir()}, {
            "ActionsLabApp.swift", "Info.plist", "project.json", "HanlinSDK.lock.json",
            "HanlinMiniAppsQA-Info.plist", "HanlinShareSystemTests.swift", "PREPARATION.json",
        })
        app = (output / "ActionsLabApp.swift").read_bytes()
        self.assertEqual(hashlib.sha256(app).hexdigest(),
                         "8d9f79f083f6c6cb1242e2b15221cd7564ef2addd746575274c01d1cec5db011")
        restored = app
        for start, end in ((2546, 2560), (376, 518), (158, 335)):
            restored = restored[:start] + restored[end:]
        self.assertEqual(restored, before[0]["Examples/ActionsLab/Sources/ActionsLabApp.swift"])
        bundle = "il.itorah.shortcuts.qa.sdkpr5.s3be487f3"
        group = "group.il.itorah.shortcuts.qa.sdkpr5.s3be487f3"
        configuration = {"AppGroupIdentifier": group, "StorageNamespace": "SystemShareQA/3be487f3"}
        for name in ("Info.plist", "HanlinMiniAppsQA-Info.plist"):
            self.assertEqual(plistlib.loads((output / name).read_bytes())["HanlinExtensionHost"], configuration)
        overlay = json.loads((output / "project.json").read_text())
        self.assertEqual(set(overlay["targets"]), {"ActionsLab", "HanlinMiniAppsQA", "HanlinShareSystemTests"})
        self.assertEqual(overlay["targets"]["HanlinMiniAppsQA"]["settings"]["base"]["PRODUCT_BUNDLE_IDENTIFIER"],
                         bundle + ".hanlinshare")
        self.assertEqual(overlay["targets"]["HanlinMiniAppsQA"]["settings"]["base"]["ITORAH_APP_GROUP"], group)
        ui = overlay["targets"]["HanlinShareSystemTests"]
        self.assertEqual(ui["sources"], [str(output / "HanlinShareSystemTests.swift")])
        self.assertEqual(ui["settings"]["base"]["PRODUCT_BUNDLE_IDENTIFIER"], bundle + ".shareuitests")
        original_ui = (hanlin / self.adapter.FIXTURE / "HanlinShareSystemTests/HanlinShareSystemTests.swift").read_bytes()
        bound_ui = (output / "HanlinShareSystemTests.swift").read_bytes()
        old_literal, new_literal = b'"com.itorah.shortcuts.kit.actionslab"', ('"' + bundle + '"').encode()
        self.assertEqual(original_ui.count(old_literal), 3)
        self.assertEqual(bound_ui.count(new_literal), 3)
        self.assertNotIn(old_literal, bound_ui)
        self.assertEqual(bound_ui.replace(new_literal, old_literal), original_ui)
        installer = str(hanlin / "Scripts/SDK/install.py")
        common = [sys.executable, installer, "--host-root", str(output),
                  "--lock", str(output / "HanlinSDK.lock.json"), "--destination", "Vendor/HanlinSDK"]
        self.assertEqual(receipt["commands"], [
            {"argv": [*common, "--cache", str(arguments["native_cache"]),
                      "--source-cache", str(hanlin)], "cwd": str(hanlin)},
            {"argv": [*common, "--check"], "cwd": str(hanlin)},
            {"argv": [sys.executable, str(sdk / "Examples/ActionsLab/generate.py")],
             "cwd": str(sdk / "Examples/ActionsLab")},
            {"argv": ["xcodegen", "generate", "--spec", str(output / "project.json"),
                      "--project", str(sdk / "Examples/ActionsLab")], "cwd": str(sdk / "Examples/ActionsLab")},
        ])
        self.assertFalse((output / "Vendor").exists())
        self.assertFalse(arguments["native_cache"].exists())
        self.assertFalse((sdk / "Examples/ActionsLab/Generated/Host").exists())

    def test_optional_preparation_rejects_mixed_incomplete_or_dirty_sdk4cf_profile(self):
        variants = [
            ("mixed:" + changed, {**SDK4CF_PREPARATION_FIXTURE, changed: SDK580_PREPARATION_FIXTURE[changed]}, None)
            for changed in ("Examples/ActionsLab/generate.py", "Examples/ActionsLab/project.yml")
        ]
        variants += [("missing:" + missing, {**SDK4CF_PREPARATION_FIXTURE, missing: None}, None)
                     for missing in SDK4CF_PREPARATION_FIXTURE]
        variants += [("dirty:installer", SDK4CF_PREPARATION_FIXTURE, "HostIntegration/install.py")]
        for name, profile, dirty in variants:
            with self.subTest(variant=name):
                arguments = self.make_fixture()
                self.commit_sdk_inputs(arguments, profile)
                if dirty:
                    path = arguments["sdk_root"] / dirty
                    path.write_bytes(path.read_bytes() + b"\n# uncommitted SDK4cf input\n")
                before = (self.tracked_bytes(arguments["sdk_root"]),
                          self.tracked_bytes(arguments["hanlin_root"]))
                with self.assertRaises(ValueError):
                    self.adapter.prepare_actions_lab(**arguments)
                self.assertEqual((self.tracked_bytes(arguments["sdk_root"]),
                                  self.tracked_bytes(arguments["hanlin_root"])), before)
                self.assertFalse(arguments["output"].exists())
                self.assertFalse((arguments["sdk_root"] / "Examples/ActionsLab/Generated").exists())



    def test_optional_preparation_binds_complete_sdkqa44_profile(self):
        expected = {
            "Package.swift": "4ec9bd793dcf3fca0e1a79dff942cb578f5b6a81c19418cfb34cd8a42cd5375e",
            "HostIntegration/install.py": "216574cc16d5be613a5c68bb843fcd29a297a9315d3b28aba43bfc592e4b536d",
            "Examples/ActionsLab/generate.py": "0d38ae9e7dfebfe1a4dae5c5485b3eedca0c292a14ce88682ab2bc3a940ae4b1",
            "Examples/ActionsLab/project.yml": "797081e74e234cd8f4e350ac094c21eddf61024905f6c6a27ddfb2ca36acf499",
            "Examples/ActionsLab/Sources/ActionsLabApp.swift": "2a28c5bfb1014d90992b4cad67e9c5c313c340b7bd7ce39cef33cbe61dafe4f8",
            "Examples/ActionsLab/Info.plist": "29fa63d5d8051c34afd5716c20383a73c69230ab7671d8d3bbe1efb8648666d7",
            "Examples/ActionsLab/Group.entitlements": "fafc2ed1ace17c13faa3bc7938a00ac3e6579093918c95143087b8a41f3011ad"
        }
        self.assertEqual(
            {name: hashlib.sha256(text.encode()).hexdigest()
             for name, text in SDK_QA44_PREPARATION_FIXTURE.items()}, expected)
        arguments = self.make_fixture()
        self.commit_sdk_inputs(arguments, SDK_QA44_PREPARATION_FIXTURE)
        sdk, hanlin, output = (arguments[name] for name in ("sdk_root", "hanlin_root", "output"))
        before = (self.tracked_bytes(sdk), self.tracked_bytes(hanlin))
        receipt = self.adapter.prepare_actions_lab(**arguments)
        self.assertEqual({name: row["sha256"] for name, row in receipt["sdkInputs"].items()}, expected)
        self.assertEqual((self.tracked_bytes(sdk), self.tracked_bytes(hanlin)), before)
        self.assertEqual(receipt, json.loads((output / "PREPARATION.json").read_text()))
        self.assertFalse(receipt["producerExecuted"])
        self.assertFalse(receipt["buildExecuted"])
        self.assertFalse(receipt["systemTestsExecuted"])
        self.assertEqual({path.name for path in output.iterdir()}, {
            "ActionsLabApp.swift", "Info.plist", "project.json", "HanlinSDK.lock.json",
            "HanlinMiniAppsQA-Info.plist", "HanlinShareSystemTests.swift", "PREPARATION.json",
        })
        app = (output / "ActionsLabApp.swift").read_bytes()
        self.assertEqual(hashlib.sha256(app).hexdigest(),
                         "8d9f79f083f6c6cb1242e2b15221cd7564ef2addd746575274c01d1cec5db011")
        restored = app
        for start, end in ((2546, 2560), (376, 518), (158, 335)):
            restored = restored[:start] + restored[end:]
        self.assertEqual(restored, before[0]["Examples/ActionsLab/Sources/ActionsLabApp.swift"])
        bundle = "il.itorah.shortcuts.qa.spotlightcancel.s3be487f3.candidate"
        group = "group.il.itorah.shortcuts.qa.sdkpr5.s3be487f3"
        configuration = {"AppGroupIdentifier": group, "StorageNamespace": "SystemShareQA/3be487f3"}
        for name in ("Info.plist", "HanlinMiniAppsQA-Info.plist"):
            self.assertEqual(plistlib.loads((output / name).read_bytes())["HanlinExtensionHost"], configuration)
        overlay = json.loads((output / "project.json").read_text())
        self.assertEqual(set(overlay["targets"]), {"ActionsLab", "HanlinMiniAppsQA", "HanlinShareSystemTests"})
        self.assertEqual(overlay["targets"]["HanlinMiniAppsQA"]["settings"]["base"]["PRODUCT_BUNDLE_IDENTIFIER"],
                         bundle + ".hanlinshare")
        self.assertEqual(overlay["targets"]["HanlinMiniAppsQA"]["settings"]["base"]["ITORAH_APP_GROUP"], group)
        ui = overlay["targets"]["HanlinShareSystemTests"]
        self.assertEqual(ui["sources"], [str(output / "HanlinShareSystemTests.swift")])
        self.assertEqual(ui["settings"]["base"]["PRODUCT_BUNDLE_IDENTIFIER"], bundle + ".shareuitests")
        original_ui = (hanlin / self.adapter.FIXTURE / "HanlinShareSystemTests/HanlinShareSystemTests.swift").read_bytes()
        bound_ui = (output / "HanlinShareSystemTests.swift").read_bytes()
        old_literal, new_literal = b'"com.itorah.shortcuts.kit.actionslab"', ('"' + bundle + '"').encode()
        self.assertEqual(original_ui.count(old_literal), 3)
        self.assertEqual(bound_ui.count(new_literal), 3)
        self.assertNotIn(old_literal, bound_ui)
        self.assertEqual(bound_ui.replace(new_literal, old_literal), original_ui)
        installer = str(hanlin / "Scripts/SDK/install.py")
        common = [sys.executable, installer, "--host-root", str(output),
                  "--lock", str(output / "HanlinSDK.lock.json"), "--destination", "Vendor/HanlinSDK"]
        self.assertEqual(receipt["commands"], [
            {"argv": [*common, "--cache", str(arguments["native_cache"]),
                      "--source-cache", str(hanlin)], "cwd": str(hanlin)},
            {"argv": [*common, "--check"], "cwd": str(hanlin)},
            {"argv": [sys.executable, str(sdk / "Examples/ActionsLab/generate.py")],
             "cwd": str(sdk / "Examples/ActionsLab")},
            {"argv": ["xcodegen", "generate", "--spec", str(output / "project.json"),
                      "--project", str(sdk / "Examples/ActionsLab")], "cwd": str(sdk / "Examples/ActionsLab")},
        ])
        self.assertFalse((output / "Vendor").exists())
        self.assertFalse(arguments["native_cache"].exists())
        self.assertFalse((sdk / "Examples/ActionsLab/Generated/Host").exists())

    def test_optional_preparation_rejects_mixed_incomplete_or_dirty_sdkqa44_profile(self):
        variants = [
            ("mixed:" + changed, {**SDK_QA44_PREPARATION_FIXTURE, changed: SDK580_PREPARATION_FIXTURE[changed]}, None)
            for changed in ("HostIntegration/install.py", "Examples/ActionsLab/generate.py")
        ]
        variants += [("only:qa-project", {
            **SDK_PREPARATION_FIXTURE,
            "Examples/ActionsLab/project.yml": SDK_QA44_PREPARATION_FIXTURE["Examples/ActionsLab/project.yml"],
        }, None)]
        variants += [("missing:" + missing, {**SDK_QA44_PREPARATION_FIXTURE, missing: None}, None)
                     for missing in SDK_QA44_PREPARATION_FIXTURE]
        variants += [("dirty:installer", SDK_QA44_PREPARATION_FIXTURE, "HostIntegration/install.py")]
        for name, profile, dirty in variants:
            with self.subTest(variant=name):
                arguments = self.make_fixture()
                self.commit_sdk_inputs(arguments, profile)
                if dirty:
                    path = arguments["sdk_root"] / dirty
                    path.write_bytes(path.read_bytes() + b"\n# uncommitted SDKQA44 input\n")
                before = (self.tracked_bytes(arguments["sdk_root"]),
                          self.tracked_bytes(arguments["hanlin_root"]))
                with self.assertRaises(ValueError):
                    self.adapter.prepare_actions_lab(**arguments)
                self.assertEqual((self.tracked_bytes(arguments["sdk_root"]),
                                  self.tracked_bytes(arguments["hanlin_root"])), before)
                self.assertFalse(arguments["output"].exists())
                self.assertFalse((arguments["sdk_root"] / "Examples/ActionsLab/Generated").exists())



if __name__ == "__main__":
    unittest.main()
