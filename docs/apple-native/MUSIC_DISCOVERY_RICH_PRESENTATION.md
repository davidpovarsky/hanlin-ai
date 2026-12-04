# Original music discovery result presentation

`AppleNativeTool+MusicDiscovery.swift` maps the original MusicKit, ShazamKit, MusicUnderstanding and MediaIntelligence DTOs into the existing `HanlinAgentActivityCore.NativeUIBlock` schema. It introduces no renderer, media engine, player, identity resolver or store. The original iOS `AppleNativeTool` owns execution and the existing scoped artifact retention path.

## Original host integration

The four instance methods are `musicResultBlocks(json:context:)`, `shazamResultBlocks(json:context:)`, `musicUnderstandingResultBlocks(json:context:)` and `mediaIntelligenceResultBlocks(json:context:)`. They are `async throws -> [NativeUIBlock]`. Central tool kinds, invocation, schemas, composer, attachment admission and broker dispatch remain in the original host owner's files.

The existing `retainArtifact(_:fallbackFileName:)` needs module visibility for the Shazam wrapper. Signature, slice and custom-catalog bytes are retained by that original helper and offered through the existing native share-file action. They are never inserted into a card body or a raw-JSON copy action. An artifact retention error is shown separately and does not replace or repeat the native result.

The optional additive `hostSourceFile` field is a real `NativeUIFileReference` issued by the original host. The helper uses that exact value for original preview/share actions; the existing presenting conversation's authority checks still apply. It never constructs a reference, resolves an identifier as an attachment handle, or copies an input solely for presentation. Without an issued reference, no source Open button is rendered. This field is not claimed as currently bound by the broker.

## Native meaning and data fidelity

Music catalog and library identifiers remain distinct, even when their strings are equal. Queue-entry IDs are not catalog IDs. Only returned, valid HTTP(S) URLs become open/artwork links; identifiers and titles never become Apple links. The original ISO 8601 broker date codec is used.

Native operation acknowledgments and warnings remain visible. An acknowledgment does not claim audible playback. Empty pages, no recognition match, empty highlight ranges and missing optional analyses remain distinct states. Capabilities describe API presence and explicitly do not infer model readiness.

All six MusicUnderstanding analyses retain their native labels, time associations and scalar states. Infinite/NaN scalars are not converted to zero. Time-copy actions preserve the original rational value, timescale, epoch, flags and kind, including Int64 strings beyond JavaScript's exact integer range. Native highlight levels are not labeled as percentages or confidence.

Detailed analysis series display up to 64 original observations per series and report the total and displayed counts when abbreviated. The full native DTO is unchanged in the original tool response. Existing compact/expanded NativeUIBlock presentation is reused; no duplicate timeline or chart engine is added.

## Verification boundaries

The new presentation suite exercises actual typed DTO decoding and the original shared NativeUIBlock implementation: native identities/URLs/dates, acknowledgment preservation, no-link cases, no binary/JSON content leakage, all six analysis shapes, exact timestamps, special scalar states, empty/missing findings, bounded previews and source-reference pass-through. Fixture-based presentation tests do not claim native API execution; the native media service receipts are separate and reused.

The pure typed mapper is platform-neutral. The four original UIKit host wrappers are iOS-only. Focused macOS mapper execution is distinct from the original app's iOS compile, host artifact persistence, UI rendering and full-app acceptance.

## Localization seam

The original iOS wrapper delegates every user-facing label to `RuntimeL10n.string`; it passes the actual execution locale for numbers and dates. Central RuntimeL10n resources are owned separately and unchanged in this leaf. The accompanying handoff lists label keys requiring that owner's localized resource update. Native names, identifiers, status values, genres and scalar states remain verbatim.
