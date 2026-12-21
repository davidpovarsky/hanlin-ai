# Install one selected Hanlin SDK in an original host

Each host keeps a small lock file and consumes a pinned checkout of the original SDK. Shared modules are not copied into separate vendor packages or forked for the host.

## Host contract

Commit `HanlinSDK.lock.json` at the host root:

```json
{
  "revision": "<full 40-character Hanlin commit SHA>",
  "products": ["HanlinAgentCore", "HanlinChatUI"]
}
```

The placeholder must be replaced by an actual published source commit. Branch names and shortened SHAs are rejected. The exact public product names are passed to the canonical manifest generator.

Run the shared installer from an available checkout of that SDK:

```sh
python3 /path/to/hanlin-ai/Scripts/SDK/install.py \
  --host-root /path/to/original-host
```

It performs these steps:

1. Fetches the canonical Hanlin repository and verifies the full locked commit.
2. Prepares the managed `Vendor/HanlinSDK` sparse checkout with only canonical manifest metadata.
3. Runs `Scripts/SDK/generate_manifest.py --products ...` in that checkout.
4. Verifies the selected products and materializes only their original target source/resource paths.
5. Installs published native assets only if that product closure contains managed native binary targets.
6. Saves a receipt with the source revision, selected products and generated file hashes.

The generated files are only root `Package.swift` and `docs/agent-sdk/unified-package-manifest.json`. Their canonical source definitions remain in the SDK. SDK sources and prepared support retain their original implementation.

A host Swift package declares:

```swift
dependencies: [
    .package(name: "HanlinSDK", path: "Vendor/HanlinSDK")
]

// In the host target's dependencies:
.product(name: "HanlinAgentCore", package: "HanlinSDK"),
.product(name: "HanlinChatUI", package: "HanlinSDK")
```

For an Xcode application, add `Vendor/HanlinSDK` as the local package and select the same products. Commit the lock and host dependency declaration. A new host normally ignores the managed checkout and generated artifacts. An existing Gitlink-based integration retains its Gitlink and commits it at the same full SHA as the lock; its original CI can verify both identities. Do not commit generated selection files as a forked SDK implementation.

## Updating and checking

Change the locked revision or product list, then run the same installer. It verifies ownership of generated outputs before replacing them and updates the existing canonical checkout. A source edit or manually changed generated manifest causes an explicit failure and is preserved.

A read-only CI preflight is available:

```sh
python3 /path/to/hanlin-ai/Scripts/SDK/install.py \
  --host-root /path/to/original-host --check
```

This checks the lock, pinned Git HEAD, generated profile hashes, source edits and presence of managed native assets. It does not rebuild, download, or claim a native execution pass.

The default native cache is shared across hosts under the user's platform cache directory. `--cache` can select a different shared location. `--destination` can select another relative directory inside the host; the default contract remains `Vendor/HanlinSDK`.

For a constrained development server, `--source-cache /path/to/existing/canonical-checkout-or-mirror` borrows the existing Git objects and preserves the canonical remote origin. The cache must belong to the Hanlin repository and remain available while that checkout uses it. The full locked SHA is still verified. This avoids a second network clone/object store; CI can use the normal canonical remote route.

## Native hosts

A pure source product profile does not read or install native assets. A native profile requires a published URL/checksum catalog. It fails explicitly while `docs/native-artifacts.json` is unpublished; no stub is substituted and no runtime is compiled as a fallback.

The native installer selects support archives by target. NodeMobile receives its original RuntimeHostResources archive, Python receives its original framework/stdlib and version record, Expo receives original modular headers, and NativeScript receives the original metadata build tool and launcher. See [Native artifact distribution](NATIVE_ARTIFACT_DISTRIBUTION.md) for the shared Xcode host-stage commands and publication contract.

`installed` in the receipt means the pinned source profile and required assets are installed. The original host's Apple compile, resource embedding, metadata and runtime checks remain separate acceptance gates.

## Evidence

Eight focused tests exercised real Git repositories and the actual Swift manifest loader. They passed for source-only installation without native preparation, selecting a different product, updating a pinned revision, preserving a source edit, preserving a manual profile edit, rejecting mutable revisions/path escapes, borrowing an existing canonical Git object cache, and requiring publication when a native target is selected.

The test generator is an explicitly isolated fixture for installer behavior. It does not substitute for the original Otzaria/Lorvex/Hanlin host integration gate. The original shared generator and original host checks are owned by the integration lane.

The measured remote SwiftPM fixtures also showed that unused binary declarations still affect lightweight consumers. Selected profile generation is therefore required even after binary URLs are published; the original target/source definitions remain shared.

Evidence is retained in [consumer-installation-2026-11-23](evidence/consumer-installation-2026-11-23/receipt.json).

## Selected source checkout

Before its first Git checkout, the installer enables sparse checkout for the
canonical module manifests, project dependency metadata and shared installer
scripts. It derives the requested product closure from those original manifests
and only then materializes the selected target source/resource directories.
The bootstrap also includes the original extension inventory imported by the
project graph parser. This shared metadata is required even by source-only
profiles; it does not materialize extension implementations or native assets.
Unselected application resources and native blobs are never written to disk
during this bootstrap. Remote clones use Git's blob filter; an Oracle
`--source-cache` installation reuses the existing object store without
copying it.

Full application selection materializes its original `AI_HLY` source tree and
then regenerates the app source/resource inventory. The same original source
files remain authoritative. NativeScript selection additionally includes the
original public-header inventory and metadata-tool provenance helpers used by
its packaged host launcher.

The receipt records `checkoutMode: "sparse"`, selected source paths, and sparse
patterns alongside the locked revision and generated manifest hash. Updating a
product or revision first checks for user source edits, then adjusts this managed
checkout. It does not replace edited files.

A focused bootstrap regression makes the pinned generator fail if an unrelated
app resource was ever materialized before product selection. That regression
passed, in addition to the eight existing Git/update/native-selection checks
rerun for this changed checkout path. See
`evidence/consumer-installation-2026-11-23/sparse-bootstrap-regression.txt` and
`sparse-installer-regressions.txt`. These checks verify installation mechanics;
the original host's acceptance remains separately recorded.

The focused project-graph bootstrap regression imports and executes the original
parser with its canonical extension inventory from a real sparse Git checkout.
It catches missing transitive generator inputs that the smaller fixture generator
alone cannot detect. The original generator and selected consumer profile still
require their separate integration receipt.


## Original auxiliary surfaces and system actions

`HanlinApplicationPanelView(context:panel:)` exposes the original provider,
model, MCP, Skills, runtime and MiniApps screens, plus `.prompts`, `.memory`,
`.translations`, `.knowledge`, `.diagnostics`, `.toolPermissions`, `.guide`,
`.costs` and `.support`. These are adapters around the existing screens, with
the same model container and lifecycle. They do not create separate view or
storage implementations. The host supplies the containing navigation and
placement; screens that already own a navigation stack keep that behavior.

`HanlinVisionView(context:onClose:)` embeds the original camera and visual
analysis screen. Its close callback is the same original workspace return
binding, routed to the host. Camera/photo privacy declarations and permissions
belong to the host application as usual.

The original `OpenVisionIntent`, `EnableChavrusaNotificationsIntent` and
`ScheduleChavrusaAlarmIntent` are public. Import `AppIntents` and `AI_Hanlin` in
the host application and register the package where the host indexes intents:

```swift
struct HostIntents: AppIntentsPackage {
    static var includedPackages: [any AppIntentsPackage.Type] {
        [HanlinApplicationIntentsPackage.self]
    }
}
```

Hanlin's own thin app target uses this registration. Its explicit `.hanlin`
configuration retains `chavrusachat://openVisionView`. Other hosts configure
`systemIntegrations.visionURL` and register/handle their own URL scheme, or present
`HanlinVisionView` from their own existing
routing action. Notification and alarm intents retain the original system
permission requests. Intent metadata labels use the canonical generated
HanlinAppIntents table referenced in each participating executable's resources,
as described below. Ordinary runtime/UI translations retain the shared module
bundle.

The registration follows Apple's
[AppIntentsPackage contract](https://developer.apple.com/documentation/appintents/appintentspackage)
and [Swift package support described at WWDC25](https://developer.apple.com/videos/play/wwdc2025/244/).
Native compilation, metadata extraction and system invocation remain separate
acceptance checks; a source or syntax check does not prove Siri invocation.


## Original extensions and per-view appearance

The shared SDK also exposes `HanlinExtensionContracts`, `HanlinShareExtensionUI`,
`HanlinNotificationExtension`, `HanlinTranslationUI` and `HanlinWidgetUI`.
Each participating executable declares its own immutable extension policy;
selecting a chat-only profile does not initialize or add extension ownership.
See [Original extension integration](../../Docs/SDK/HanlinExtensionSourceOwnership.md)
for the real host targets, App Intents registration and saved type identities.

For per-view colors, original activity motion presets and the original Markdown
renderer configuration, see [Host presentation customization](../../Docs/SDK/HanlinHostPresentationCustomization.md).
These modifiers apply to the full original conversation or individual components.
Defaults keep the original Hanlin design, and siblings can select different settings.

## Host AppIntents localization

Profiles containing the original HanlinScriptingWidgets target, including
HanlinWidgetUI and HanlinApplication, also materialize
Packages/HanlinWidgetSDK/HostResources. The shared installer verifies that
the checked-in HanlinAppIntents.xcstrings table exactly matches its canonical
localization catalog, both during installation and during --check.
A missing or stale table fails installation; an actual host edit is preserved
by the existing source-ownership guard.

For each app or widget executable that registers these SDK intents, add the
following **file reference** to its Xcode target resources:

    Vendor/HanlinSDK/Packages/HanlinWidgetSDK/HostResources/HanlinAppIntents.xcstrings

Reference the file in the installed canonical checkout; do not maintain a
second translated catalog in the host. Xcode compiles this table into that
executable's main bundle. The SDK metadata declarations use the documented
default-main LocalizedStringResource initializer and the HanlinAppIntents table.
The SDK's ordinary SwiftUI/runtime localized strings continue
to use the original shared module bundle. Hanlin's own app and widget Xcode
targets already include this resource through the canonical project updater.

A later SDK pin update brings the same generated table from the canonical
source. Its generator is Scripts/SDK/generate_app_intents_resources.py; new
or changed translations belong in the original localization catalog, followed
by regeneration. Chat/Agent-only profiles do not fetch or validate unrelated
host resources.

See [the original AppIntents bundle repair](../../Docs/SDK/HanlinAppIntentsLocalization.md).
The focused installer proof covers real Git/sparse checkout, both selected
public products, immutable revision updates, source-only exclusion, stale
projection rejection and deleted-source rejection. It is not an Apple build,
metadata extraction or translation-rendering result; those are verified by
the original native app gate.


## Explicit canonical test targets in a selected profile

A consumer that needs an original Hanlin test target can opt in through the
same SDK installer and manifest generator. Keep the public product selection
in `products` and add `includeTestTargets` to `HanlinSDK.lock.json`:

```json
{
  "revision": "<reviewed immutable 40-character commit containing this feature>",
  "products": ["HanlinScriptExtensions"],
  "includeTestTargets": ["HanlinScriptExtensionsTests"]
}
```

Replace the example revision with the actual reviewed commit. Run the existing
`Scripts/SDK/install.py --host-root HOST` command and its existing
`--check` operation. The installer reads the optional selection from the
lock; it does not add a separate test-selection command-line interface.

Each entry must be a unique exact canonical target name, and the original
manifest must declare that target as a test target. Null, malformed, duplicate,
unknown, and non-test entries are rejected. An explicit test selection requires
a nonempty public-product selection and the default profile. It does not
extend the separate `application-coreai27` full-application profile.

The canonical generator exposes the corresponding repeatable option:

```sh
python3 Scripts/SDK/generate_manifest.py \
  --products HanlinScriptExtensions \
  --include-test-target HanlinScriptExtensionsTests
```

This invokes the existing generator in its source checkout and writes its two
managed outputs there; use the installer for a consumer checkout. Multiple
test roots use repeated `--include-test-target` flags. The existing
`--check` verifies those same generated outputs and provenance.

Requested test roots enter the same dependency traversal as the public
products. The original renderer keeps each target's type, source path,
excludes, resources, settings, and dependencies. The existing installer then
materializes that exact canonical source closure and applies its existing
retained-package and native-artifact checks. Test targets and their private
fixtures are not added to the package's public products. This selection does
not create another test harness, runtime, result store, or package copy.

Omitting `includeTestTargets` or setting it to an empty array keeps the
original product-only output and receipts. A nonempty selection is recorded in
both the existing installation receipt and
`docs/agent-sdk/unified-package-manifest.json`. Adding, removing, or
changing the selection makes the existing read-only installation check reject
the stale profile until the original installer runs again. Revision, source
ownership, generated-file hashes, native assets, and dependency checks remain
required.

Opt-in requires both an installer that recognizes this field and a pinned
generator that implements the option. Older installers ignored unknown lock
fields and therefore cannot establish this contract. A pinned generator that
rejects the option, omits a requested test target, emits a regular target with
that name, or omits the matching provenance fails installation through the
existing failure/reset path; there is no product-only fallback.

### Test selection and acceptance

The installer regressions use the existing temporary Git repositories and
small fixture generator. The graph regressions use the existing canonical
manifest fixtures and the original generator/renderer. They distinguish source
selection, exact retained resources, public-product boundaries, stale locks,
and failed generation. Those fixture results do not establish an actual
Hanlin or Apple build.

The existing full-package validation route remains
`.github/workflows/validate-scripting-runtime.yml`, invoked by the
existing `focused-scripting-package-tests` job. It runs the original
`swift test --package-path "$PACKAGE_PATH" --filter "$TEST_FILTER"`
command against `Packages/HanlinPlatform`. A filter controls test
execution, not the package's compile closure. Selecting a test target in an SDK
profile does not itself schedule that route or qualify a host, toolchain,
source pin, generated graph, test discovery, or result.

The current `HanlinGetInvocationResultTests` source has ten methods and
nineteen authored cases. Their current native execution remains **NOT_RUN**.
The separately accepted e959 Share installation and standalone SDK 1f1 inputs
remain historical fixed profiles; this optional selection does not change
them in place or transfer their acceptance to a new profile.
