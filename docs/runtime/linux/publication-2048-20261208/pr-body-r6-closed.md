## Purpose

Advance the original SwiptermKit integration for Hanlin AI and Hanlin MiniApps through the existing POC and upstream maintenance pipeline. The production adapter depends on the MASTER's G0/G1 decisions; signed distribution depends on G6. This draft preserves the existing engines, RuntimeCore, broker, registry, SDK, queues and permission infrastructure.

[MASTER](https://app.asana.com/0/0/1221274717260888) · Execution conversation `conv-ff770f81be75451e8b0afb40f1d7e7da`

## Changes

- Retains official release `0.2.2026120804`, package `12384d711b95fce50da5ec43acba78e3be45c0b6` and producer `3e36254af48c34214e739f5b5a0c09ae220a49ca`, with original source, kernel, rootfs, framework and integrity evidence.
- Extends the original standalone POC with lifecycle, VMM, pairing, package compatibility and measurement fixtures. The package fixture uses the original APK solver, strict transaction simulation, signed indexes, payload verification and offline installation.
- Fixes the POC's use of the original nonrecursive APK fetch selector. The R6 guard binds the 40 bare names to unique direct records in the complete authenticated indexes, actual solver versions/architecture/control identities/URLs/sizes, and immediate repository and configuration captures. Original engine and package-manager sources remain unchanged.
- Extends the existing upstream workflow with the scoped `linux-poc-controls` operation. The four original commands require 183 controls and 39 explicit source inputs; missing inputs, skipped tests, insufficient counts and failed commands reject the receipt.
- Retains actual raw outcomes, independent reviews, source and license projections, and the original inventory result. Candidate monitoring remains separate from shipping dependency admission.

## Actual execution

| Work | Observed result | Scope |
| --- | --- | --- |
| Canonical published 0804 native POC | 12 checks passed | Standalone macOS native kernel fixture |
| Original local 0804 producer and rebuilt consumer | Producer completed; consumer 12/12 passed | Separate hosted Apple job had zero steps and no acquired runner; it remains failed |
| Original update and rollback | 19 rows passed across 0801 → 0804 → 0801, four boots | Prior snapshot restored offline; full application migration remains open |
| VMM and pairing | VMM 12/12 and pairing 8/8 passed | Finite macOS boundary and host-loopback cases |
| Native/VMM measurement campaign | 70 invocations passed: five warmups and 30 timed samples per route | Different kernels and harnesses; no energy, thermal, iOS ranking or routing acceptance |
| Artifact comparison | All 340 members across six slices inspected | Real code/data/relocation differences remain; no binary or semantic equivalence claim |
| R6 ordinary packages and tools | All six gates, 40 actual APKs, exact 56 installed, seven tool fixtures passed | One native run; independent outcome review closed |
| Hosted original control workflow | 183 passed, zero skipped tests | Run 48150539677 attempt 1 on exact `d5a4d78471cb4c4f7ab1e4e213a7ddc6222832d8` |
| Original inventory | 1,925 manifests plus native lock; zero working-tree overrides | One execution on `c164f23c5f16c31be5500fb1ddd35287c7bf76e4`; independent Git parity passed |

### Closed R6 ordinary compatibility

[Actual R6 evidence](https://github.com/davidpovarsky/hanlin-ai/blob/202fb176545125edf45f8ff2a39b67f21ebcef9f/docs/runtime/linux/functional-compatibility-run-r6-20261208/README.md) records a single operation at 20:02:10–20:04:07 UTC on 8 December 2026, exit 0 in 116.990 seconds: 22.874 seconds to build and 92.189 seconds for the native fixture. Forty downloaded APKs totaled 65,581,656 bytes and passed the original payload verification. The final installed set is exactly 16 embedded rootfs packages plus those 40 packages.

The deterministic sh, git, bash, Python, Node, offline local npm and local pip-wheel fixtures all produced their required outputs. The engine's JIT was disabled; guest-language settings used ordinary package defaults. This is not an all-language JITless or performance result. Twenty-two command records comprise 17 ordinary exit-0 commands and five specifically qualified help commands returning 1.

Independent review binds all six gates, 40 payload identities, exact final package set, tool outputs, unchanged original inputs and cleanup of all 14 observed owned PIDs. Runtime peak owned-group RSS was 1,122,435,072 bytes; the finite guard limits were respected. Summary SHA-256: `f56957342c9747aec6ec4d28dbeb5fa7621873baf4d08115fa1ef1d05a768716`. Independent review: `5978165544573ada2246b6f22975bc1debd30ba6d2bdb30e58e48f159eab7346`.

R1–R5 remain immutable failed attempts: help-exit assumption, signed-index drift, installed-only query-field misuse, fixed command-count mismatch and full-selector versus bare-name fetch mismatch. Each was diagnosed before a separately reviewed successor. No automatic retry or engine fallback was introduced.

### Hosted CI and source continuity

[Run 48150539677](https://github.com/davidpovarsky/hanlin-ai/actions/runs/48150539677) actually passed 24 dispatcher, 91 POC, 24 framework-identity and 44 compatibility controls. Six unrelated workflow jobs were intentionally skipped; there were zero skipped tests in the four executed suites. The one authenticated artifact is 8,780 bytes, SHA-256 `853a0dd8d494f01835c64f2d044394f349acf74751dcf06217d5c9386eddaf68`. All nine raw members and the independent 39-source-input/three-Git-object review are [retained](https://github.com/davidpovarsky/hanlin-ai/blob/202fb176545125edf45f8ff2a39b67f21ebcef9f/docs/runtime/linux/upstream-poc-controls-ci-20261208/hosted183/README.md).

The run tested exact head `d5a4d784`. Later documentation commits are supported by an explicit unchanged-input comparison, not represented as a second CI execution. No native producer or product run was configured by this control operation.

### Original inventory and package provenance

The [original inventory and independent Git parity](https://github.com/davidpovarsky/hanlin-ai/blob/202fb176545125edf45f8ff2a39b67f21ebcef9f/docs/runtime/linux/final-original-inventory-20261208/README.md) used qualified Node v24.22.1 and the original monitor loader once. It counted 1,925 manifests, 1,884 sparse Git-blob fallbacks and no overrides. Report SHA-256: `afd29acf6ec6609b633c2553803841503e6442e541a21dbf81dc11abd0277b9c`. Independent parity verified the selected paths/blobs/hashes, native lock, registry, candidate and canonical 12-check receipt. All shipping/promotion flags remain false.

The [independently reviewed APK projection](https://github.com/davidpovarsky/hanlin-ai/blob/202fb176545125edf45f8ff2a39b67f21ebcef9f/docs/runtime/linux/apk-runtime-sbom-20261208/README.md) binds all 56 installed identities, 137 verbatim dependency tokens, 22 declared license expressions and 40 origin/commit groups. The 40 whole-APK hashes come from the later successful payload receipt; the 16 embedded packages retain rootfs provenance with null individual APK hashes. Exact referenced recipes currently cover two origins/five packages; 38 groups/51 packages still lack established recipe/source closure in the referenced evidence. Separate recipe and checksum-bound source-archive recovery work is in progress. No legal clearance is inferred.

## Ownership and custody

The [20:26–20:35 UTC freshness checkpoint](https://github.com/davidpovarsky/hanlin-ai/blob/202fb176545125edf45f8ff2a39b67f21ebcef9f/docs/runtime/linux/freshness-publication-20261208/README.md) confirms Kit 0804, App160 `b597867b`, Apple `4ddb6e7d` and release integration `a1fd228f` unchanged. MiniApps advanced to `289b78e9` with exactly 19 evidence files, no product source changes and no exact overlap. Eight maintained original contracts agree; our five protected product scopes remain unchanged. Other owners' builds and handoffs remain attributed to them and untouched.

The latest physical-device listings observed 12 and 25 simulated devices on the Macs and zero physical or unknown-reality devices. Raw identifiers remain private; no physical-device acceptance is transferred from an unrelated application or owner-reported standalone observation.

Fifteen explicitly tracked pending bundles now have verified private copies on both Macs, totaling 2,292,984,535 bytes, including the closed R6 ZIP and original CI183 artifact. Source-before, destination-after and source-after hashes match. The original cloud archive backend's quota-related 403 remains unresolved; private replicas are not cloud restore evidence. New published files are text/source/metadata; native binaries and third-party archives remain private.

## Remaining acceptance

G0 combined-work licensing and complete corresponding-source/notices; G1 reproducible source/build closure, security, full Apple coexistence and physical devices; G2/G3 original product adapters and both app consumers; G4 the complete engine/device/energy matrix; G5 protected upstream activation and full-product migration/rollback; and G6 licensed signed builds/TestFlight remain open.

The 19:44 UTC repository names-only observation returned all 14 entries and found neither original upstream activation credential name. Organization/environment inheritance and effective future token permissions were not inspected. No credentials or branch protections were changed.

No production provider, shipping pin, default routing, merge, signing or Swipterm-enabled TestFlight release is claimed. The separate release owner's work continues independently.

[Evidence index](https://github.com/davidpovarsky/hanlin-ai/blob/202fb176545125edf45f8ff2a39b67f21ebcef9f/docs/runtime/linux/README.md) · [Gate ledger](https://github.com/davidpovarsky/hanlin-ai/blob/202fb176545125edf45f8ff2a39b67f21ebcef9f/docs/runtime/linux/admission-status.json)
