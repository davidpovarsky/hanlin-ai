# Original music discovery result presentation

`AppleNativeTool+MusicDiscovery.swift` maps the original MusicKit, ShazamKit, MusicUnderstanding and MediaIntelligence DTOs into the existing `HanlinAgentActivityCore.NativeUIBlock` schema. It introduces no renderer, media engine, player, identity resolver or store. The original iOS `AppleNativeTool` owns execution and the existing scoped artifact retention path.

## Original host integration

The four instance methods are `musicResultBlocks(json:context:)`, `shazamResultBlocks(json:context:)`, `musicUnderstandingResultBlocks(json:context:)` and `mediaIntelligenceResultBlocks(json:context:)`. They are `async throws -> [NativeUIBlock]`. Central tool kinds, invocation, schemas, composer, attachment admission and broker dispatch remain in the original host owner's files.

The existing `retainArtifact(_:fallbackFileName:)` needs module visibility for the Shazam wrapper. Signature, slice and custom-catalog bytes are retained by that original helper and offered through the existing native share-file action. They are never inserted into a card body or a raw-JSON copy action. An artifact retention error is shown separately and does not replace or repeat the native result.

The optional additive `hostSourceFile` field is a real `NativeUIFileReference` issued by the original host. The helper uses that exact value for original preview/share actions; the existing presenting conversation's authority checks still apply. It never constructs a reference, resolves an identifier as an attachment handle, or copies an input solely for presentation. Without an issued reference, no source Open button is rendered. This field is not claimed as currently bound by the broker.

## Native meaning and data fidelity

Music catalog and library identifiers remain distinct, even when their strings are equal. Queue-entry IDs are not catalog IDs. Only returned, valid HTTP(S) URLs become open/artwork links; identifiers and titles never become Apple links. The original shared DTO date transport is used by both the Music broker and the presentation decoder.

Native operation acknowledgments and warnings remain visible. An acknowledgment does not claim audible playback. Empty pages, no recognition match, empty highlight ranges and missing optional analyses remain distinct states. Capabilities describe API presence and explicitly do not infer model readiness.

All six MusicUnderstanding analyses retain their native labels, time associations and scalar states. Infinite/NaN scalars are not converted to zero. Time-copy actions preserve the original rational value, timescale, epoch, flags and kind, including Int64 strings beyond JavaScript's exact integer range. Native highlight levels are not labeled as percentages or confidence.

Detailed analysis series display up to 64 original observations per series and report the total and displayed counts when abbreviated. The full native DTO is unchanged in the original tool response. Existing compact/expanded NativeUIBlock presentation is reused; no duplicate timeline or chart engine is added.

## Verification boundaries

The new presentation suite exercises actual typed DTO decoding and the original shared NativeUIBlock implementation: native identities/URLs/dates, acknowledgment preservation, no-link cases, no binary/JSON content leakage, all six analysis shapes, exact timestamps, special scalar states, empty/missing findings, bounded previews and source-reference pass-through. Fixture-based presentation tests do not claim native API execution; the native media service receipts are separate and reused.

The pure typed mapper is platform-neutral. The four original UIKit host wrappers are iOS-only. Focused macOS mapper execution is distinct from the original app's iOS compile, host artifact persistence, UI rendering and full-app acceptance.

## Localization seam

The original iOS wrapper delegates every user-facing label to `RuntimeL10n.appleNative`; it passes the actual execution locale for numbers and dates. The original string-key lookups and all EN/HE values are retained. The narrowly qualified symbol metadata correction is described below. Native names, identifiers, status values, genres and scalar states remain verbatim.

## Fractional native dates

The Music Host result and the original presentation decoder now share
`HanlinAppleJSONValueTransport` for the existing DTO. The former generic
`JSONEncoder.iso8601` route discarded native subsecond values; changing only the
Host would also leave the former presentation `JSONDecoder.iso8601` unable to
read those fractions. Both original endpoints change together. No date field,
DTO, parser, result model, renderer or native Music operation is added.

The native formatter retains the represented finite Date value within its
existing nine-digit temporal boundary. Original whole-second and timezone-offset
ISO inputs remain accepted; malformed and numeric date fields remain errors.
The result's identifiers, native URLs, optional false, warnings and acknowledgment
remain in the same DTO and original NativeUIBlock projection.

The three new methods passed **eight actual executions** on the exact source
`7256fca46863c926c8ad72f1243bbadb97593c64` with Xcode 27 / Apple Swift 6.4.
The original DTO codec and original presentation mapper were executed; the
legacy encoder's precision loss remains demonstrated by the same fixtures.
The selected cases were fractional dates (4), legacy ISO strings (2), and
malformed/numeric dates (2). The original earlier 14-method / 16-case mapper
receipt remains source-qualified and was not replayed or relabeled.

The focused native gate ran on Mac1 from 2026-12-04 18:12:15 through 18:13:17 UTC,
job `job_b69e79e490d6`, with all 601 original source/profile files unchanged.
Its complete dependency closure includes the actual original Localization and
PresentationKit targets required by the current mapper and NativeUIBlock. No
import substitution, module stub, source exclusion, or alternate renderer was
used. The original SoundAnalysis weak-capture warning is retained in the log.
Full iOS Host execution, rendering, service/account/player behavior, and App
acceptance remain separate gates.

## Original string-symbol generation correction

The first source-qualified gate at `8aab2950` failed before discovery: zero
methods and zero executions. Xcode's normal GenerateStringSymbols rejected the
existing `Type` key as a reserved Swift symbol and the pair
`bluetoothNative.authorization.denied` / `bluetoothNative.authorizationDenied`
as a generated-name collision. That failure remains in `native-failure-01`.

The original RuntimeLocalizable catalog already uses per-entry
`generatesSymbol: false`. The successor adds this exact supported metadata
only to `Type` and `bluetoothNative.authorization.denied` in
AppleNativeLocalizable.xcstrings. It retains the canonical
`bluetoothNativeAuthorizationDenied` generated symbol and leaves normal symbol
generation enabled. Both runtime keys remain present and readable by the
original string-key lookup. Removing the two metadata lines recovers the entire
original catalog byte for byte.

Normal symbol generation and compilation passed in the actual successor gate.
The generated AppleNative symbol source is 315,182 bytes, SHA-256
`a853bc9a14c30b0f84e089873b29f45d6d02f1cc6bc1e6a847f040c909b755cc`.
The actual compiled English and Hebrew catalogs each contain exactly **1,063
keys**, and every value matches the source. Root independently verified this
with the native plist reader and the unchanged compiled bytes.

## Evidence and custody

Evidence is retained under
`/mnt/development/projects/evidence/hanlin-completion-a88b616f/music-date-transport`.

- `NATIVE-ACCEPTANCE-12.json`, SHA-256
  `682de2bf8205e8f1074be3a361275f10c6abfe7d385f74198a5b9b6e6a9d959c`,
  binds the actual source, three methods/eight executions, raw result and log.
- Native log SHA-256:
  `424df50ef42cd6950429e8e93cea5280c756f4f4767331494b1278f4623ad4e5`.
- `GCP-CUSTODY-14.json`, SHA-256
  `8145e2cbd3f5bf2404c11c3cd6aa27e596686d0f0d01c425fff6037bc570cc21`,
  records 862 exact payload files including 601 source/profile files and 241
  products. Root independently rehashed all payloads and all 600 Git-owned source
  objects, then separately checked the actual Mac source and product bytes.
- The retained native test binary is 42,634,752 bytes, SHA-256
  `ca1316a2febb791fbc4a877c9110664749b8c08bd31779e6dc5d7fb3ec6ab77d`.
- The closed archive is 52,296,456 bytes, SHA-256
  `5195f06ef586547f8042ba520af2e3766337bd36a4bc7afd838c244765e035a1`,
  verified on both Mac1 and GCP. The separate encrypted remote upload returned
  the original Drive quota error at 18:19:17 UTC. No remote archive success or
  cleanup is claimed; original local and GCP copies are retained.

This acceptance successor changes documentation only after the native gate.
All tested production, presentation tests and resource bytes remain exactly
those of `7256fca46863c926c8ad72f1243bbadb97593c64`.
