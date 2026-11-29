# Post-149301 native SDK distribution

## Publication checkpoint

This document records the original native publication for app source `c96d2975a2fa80d60686d159b090e9e2bd74bfc8`, qualified in native generation 17. It accompanies the separate distribution commit containing the published `docs/native-artifacts.json`. The app build and runtime evidence remain attributed to the app source.

The actual published release is [sdk-native-v1-e8daa24dda5e6a392f9fbda1a19613e465979d3e8fedaaacf8a675569419870a](https://github.com/davidpovarsky/hanlin-ai/releases/tag/sdk-native-v1-e8daa24dda5e6a392f9fbda1a19613e465979d3e8fedaaacf8a675569419870a). Its [public catalog](https://github.com/davidpovarsky/hanlin-ai/releases/download/sdk-native-v1-e8daa24dda5e6a392f9fbda1a19613e465979d3e8fedaaacf8a675569419870a/native-artifacts.json) has SHA-256 `da5eaca19ca815eea02a232593d5ab2201864577fbf36dd1ae1617a37c3ad4cb`.

The cold consumer install/check follows publication of this exact Git pin. Its actual full revision, original installer/check receipts and final result are recorded in the [delivery task](https://app.asana.com/1/1219597879016953/project/1219603102275846/task/1220968704307165) and [SDK parent](https://app.asana.com/1/1219597879016953/project/1219603102275846/task/1219613181643838). This is an immutable publication checkpoint, not a live installation-status page.

## Catalog compatibility repair

The preceding public catalog, from `0a8e90dcf81c1ce71d01555d64b07d0142362f1d`, had one incompatible entry in its complete 16-file preparation-input map: `Scripts/Expo/package-lock.json`. Its hash was `c08757cf46ac4d5c86a873f676af4a3be585db64ae2e1aa1e8288277d4eb63b8`; the current source hash is `3b31e1c8fd34145df900764a2cda013ab02ecea7f890c969ad5e0a92925d0dd8`. The source change updates only the pinned `@types/react` development dependency from 19.3.1 to 19.3.2.

The new catalog was produced by the original exporter from actual qualified files. The complete lock and all other declared source-input hashes remain authoritative. No old catalog hash, producer receipt or acceptance result was restamped, and the original source verifier remains unchanged.

## Original producer provenance

The retained SDK19 prepared catalog is `docs/agent-sdk/evidence/sdk19-native-reuse-149101-20261125/sdk19-original-prepared-catalog.json`, SHA-256 `3a8dc08f21556547720111e3ad31df314458f5cf75428adf2d69450965036a0d`. It remains historical **prepared** evidence. It was not promoted or edited.

ExpoUI and ExpoAsset retain their genuine earlier source-build identity `a85fc86c413d87679e62878cc4b7b512e925c36806a9b383daf095dab9c55159`. ExpoModulesJSI retains its earlier `c08757cf...` lock and version 58.0.23. The original export packages those qualified existing binaries and preserves their source-build receipts; it does not describe them as freshly rebuilt engines.

Current Node Host and Expo Widget support are packaged from their actual qualified bytes. The original exporter validates the Node archive against the current tracked Host source before packaging. Its acceptance fields explicitly record `validated-existing-binaries` and `reuse-producer-evidence`.

The native source root retained its authorized generated `HanlinDiagnosticsBuildProvenance.json` modification. Its SHA-256 was `ca47e657f90b27191094d352a331a48a97aff087dd4d739b9cbe8bc6c2672008`; the exact tracked-diff hash was `f64ef01797c9028449d8964c1f7bd6885b677257f2dd44139f9743cf8ee92579`. Both source status and generated provenance were preserved across export. The exporter has no global clean-worktree gate; it records the source revision and declared inputs and validates prepared support and the Node closure.

Generation 16's prerequisite failure remains a failure before Xcode. The authenticated two-helper Python restoration and the generation 17 qualifications have their own original receipts. No earlier failed receipt was relabelled.

## Executed export, verification and publication

The native owner ran the original full `export` and `verify` commands, both with exit code zero. The export contains 15 XCFramework ZIPs and five support ZIPs: 261,318,648 compressed bytes and 783,439,751 uncompressed member bytes. Member bytes are not filesystem allocation measurements.

The exact 21 files, including the original prepared catalog, were transferred through the established pinned SSH connection. Every size and SHA-256 matched, and the original verifier passed again on Oracle.

The original publisher created the content-addressed release, refused differing immutable assets, uploaded the actual files and independently downloaded all 20 public native/support URLs. A separate readback of the public catalog also matched exactly. All 21 remote release assets were observed; no prior release asset was overwritten.

| Original evidence | SHA-256 |
| --- | --- |
| G17 original export/verify result | `3f8fc2e0f11c0bea070c7aa63de3c7a43a39bf51eabc16e3500e9bc688c8eae9` |
| Original prepared catalog | `31038f38aca974e920b86df2f675ffc831d07bffcbf362f732aed4540e063fbd` |
| Transfer manifest | `91c64926aa7a5eae1697ac9426a197606c3bf2397f18415405cd2f994917b2a2` |
| Exact transfer and original Oracle verification | `7976eb3d60790e240cc44061c858a3501367eec73703598c4e3d346734540c73` |
| Original publication and public readback result | `9107425d22ee699714c700f5e7461b00ead35d35a7041f4d1086fcb7296aa1a0` |
| Published and publicly read-back catalog | `da5eaca19ca815eea02a232593d5ab2201864577fbf36dd1ae1617a37c3ad4cb` |

The operational evidence root is `/mnt/development/projects/evidence/hanlin-sdk-distribution-post149301-20261129`. The native export result retains the exact original build/seal, units, imported-store model roundtrip, public-client, source-reuse and Python-restoration receipt hashes. The original exporter/publisher script SHA-256 is `7aff0e079a3aa88bf68ff25323adae910fb15e43494754b4cf66caf412774334`.

## Exact-pinned consumer installation

The consumer fixture starts with no `Vendor/HanlinSDK` and an empty native archive cache. Its `HanlinSDK.lock.json` contains the complete published distribution Git revision and `products: ["HanlinApplication"]`.

The original `Scripts/SDK/install.py` performs installation and the same original command with `--check` verifies it. The planned `--source-cache` borrows Git objects from the verified canonical mirror; the receipt must explicitly disclose that source cache. The native archive cache starts empty, so the native/support files are downloaded from their published URLs. A prepared Mac native directory is not substituted for those downloads.

Retain both real exit statuses and the original installed receipts: exact revision/product, `packageName: HanlinSDK`, `checkoutMode: sparse`, `hostRelativePath: Vendor/HanlinSDK`, generated manifest hashes and native source/asset ownership. The original generator materializes the selected source/resource closure. The original `--check` verifies the source pin, selected products, generated ownership and native source/receipt requirements; it is not a second exhaustive hash audit of every installed binary.

The original installer script SHA-256 is `0dbaa3da8ed5b981c5994ce541382d00ab8f0c7b7cf2b9261c0eace85c108b1e`. Installation uses Python and the Swift manifest loader, and does not rebuild the engines. Apple host integration, signing and runtime behavior remain attributed to their actual Apple evidence.
