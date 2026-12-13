# CloudKit typed native results and original Host transport

This change continues the existing CloudKit service and the original Host bridge at local `3370dd3259bee7fd216ffc8fd2d76877915e65f7` (public `615d547a08bfc27f061e9ebfcbeac17b5fae5fff`). It completes metadata, the original Host transport boundary and focused contract tests. It adds no CloudKit store, DTO implementation, entitlement, container, synchronization owner, or service retry.

## One installed transport contract

`HanlinAppleCapabilityCatalog.cloudTransportDescriptor(_:)` is the shared, idempotent metadata projection. The original global catalog registration and `HanlinSystemServicesBroker.cloudHostDescriptor(_:)` both call it. Native DTO schemas remain available internally. The published operation map describes the actual `operationID` / `nativeResult` Host envelope, with required completion/configuration/output/revocation/retry fields. Local definitions are hoisted to the document root so nested references resolve correctly.

| Existing operation | Typed `nativeResult` |
| --- | --- |
| collections, status, fetch, query, modify | Existing `HanlinAppleCloudResult`, with the exact operation literal |
| changes | Existing `HanlinAppleCloudChangesPage` |
| ensure_zone, ensure_subscription, remove_subscription | Existing `HanlinAppleCloudControlReceipt`, with the exact operation ID |
| export_asset | Original Host's sanitized collection/record/field/byte-count/committed receipt |
| prepare_share | Original Host's sanitized collection/record/per-item receipts/failure/cancellation/account-change receipt |

Named closed definitions cover collection metadata, all eight typed Cloud value variants, records, assets, item outcomes, failures, change pages and control receipts. Cloud integers retain the existing canonical signed Int64 decimal **string** representation. The schema keeps its original canonical decimal pattern; the original native decoder additionally enforces Int64 range. Date values remain ISO 8601 strings and bytes retain the original base64 strategy.

An acknowledged save is allowed to have no record readback, and may retain a readback failure. Such a receipt must not be reclassified as an uncommitted write. Cancellation, account changes, partial failures, reconciliation and unknown outcomes remain explicit. Automatic write retry stays false.

Late-revocation responses use a closed `payloadWithheldAfterRevocation: true` variant. It preserves original saved/deleted/unknown receipts and failures while excluding record read payloads, collection lists and file actions. It is not falsely typed as the complete native result. The false variant retains the full original native DTO and normal output metadata.

## Canonical transport and existing storage codecs

The independent schema/TypeScript gate exposed that the original Host was using `HanlinJSONValue`'s tagged Codable storage representation inside public responses. `HanlinAppleJSONValueTransport` now bridges only fixed, trusted field paths using the original canonical JSON and Codable codecs. Cloud declares `nativeResult` and every `hostOutputs[].nativeReceipt`; other native file/artifact DTO fields retain their original Codable implementation. The original Host formatter, builtin consumer and late-revocation receipt consumer use the same boundary. Shared `HanlinValue` storage encoding is unchanged.

The adapter supports an array root, omitted optional paths and exact native numeric tokens. Present containers with the wrong shape and overlapping declarations reject. The original DTO decoder still enforces required fields. Paths are supplied by source code, never by model arguments. Native fixtures call this actual production formatter. Original App tests additionally exercise the real Host response DTOs and consumers when the coordinated App target is available.

The actual formatter probe at `720a11b0` demonstrated that the prior `.iso8601` encoder discarded a `.125` fraction. Foundation's ordinary fractional formatter also reduces finer fractions to milliseconds. The production formatter now combines Foundation's UTC ISO base and native Calendar nanosecond component, and the original `HanlinComposerTemporalValue.dateTime` parser decodes its output. The original ISO decoder remains a fallback for previously accepted inputs. Cloud's strict request decoder, its original Host route and the response decoder share this boundary. Whole-second values remain whole-second strings. Focused cases compare the original native `Date` directly at fractions `0`, `.125`, `.123456` and `.000001`, alongside signed Int64 extrema. This preserves the represented native values tested; it does not assert arbitrary decimal timestamp precision beyond native `Date` or the parser's nine-digit boundary.

## Original files, artifacts and sharing

The export request exposed to scripts and agents does not contain `outputResourceID` or a physical output path. The existing Host chooses its original scoped new-file destination. A successful export returns its committed native receipt even when later fingerprinting or artifact registration fails.

The output schemas describe the actual original `NativeUIFileReference`, `HanlinAgentArtifactFileReceipt`, artifact metadata and optional call provenance. These serialized identities are metadata; only the original Host can authorize access. Existing numeric artifact revision counters are described as their existing numeric wire values; they are separate from lossless Cloud field integers.

The sharing receipt contains no `CKShare`, `CKContainer`, native context, participants or physical URL. The existing trusted presenter remains responsible for UI. Presentation failure leaves native acknowledgments intact and yields a partial result. Export's native Swift `fileURL` and sharing's native Swift context are intentionally absent from JSON schemas because the existing Host does not serialize them.

## Verification boundary

The focused `HanlinAppleCloudSchemaTests` use the original native Codable contracts, original shared catalog and original TypeScript generator. They export native fixtures, separately labeled expected Host transport JSON, positive TypeScript assignments and negative type fixtures. An independent JSON Schema validator and installed TypeScript compilers validate those exact exported artifacts. No test-only substitute App types are compiled.

These schema tests do not repeat the previously verified Cloud service tests. They are not live CloudKit CRUD, signed development-container, account-change, device UI or full App acceptance. The original Host source and its registration must join the independently owned coherent App build. Existing FINAL04 build ownership is respected.

Exact source commit, manifest, compiler versions, process result and fixture counts are recorded in the accompanying Cloud schema handoff evidence. Until that receipt reports success, the candidate is unverified; source compilation or a wrapper exit alone is not a passing contract gate.

Preserved discovery evidence includes the initial Swift 6.4 heterogeneous-expression compilation failure at `2bda5c25` and the independent `28be78ba` schema/TypeScript failures caused by tagged export receipts. Neither is relabeled as a successful transport gate. A fractional native Cloud date probe is part of the formatter regression boundary alongside signed Int64 extrema.
