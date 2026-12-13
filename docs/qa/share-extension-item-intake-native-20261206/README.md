# Original Share extension item intake — native qualification

The existing Share extension ignored `NSExtensionItem.attributedContentText` and flattened only its attachments. A body-only item therefore reached the original store with an empty batch. Production leaf `b59ae61d5d5fc4c4471975c06106ead8323b3ecf` adds one overload to the original item loader and forwards the existing controller through it.

The overload snapshots every body's plain string and attachment membership before awaiting any provider. It keeps the original async provider loader, owned file copies, error records, cancellation, commit/abort owner and MiniApps Inbox route. It preserves input order and attachment IDs/file metadata, assigning contiguous final ordinals. It suppresses a repeated body only when an attachment in that same input is successful plain text with identical UTF-8 bytes. Typed URLs, distinct byte sequences, failures and repeated items in different inputs are preserved. Sharing still sends nothing to a model.

## Actual execution and verified reuse

The first native macOS run compiled successfully and executed all eight new methods: seven passed and the body-only method failed its original UTF-8 expectation. A small native Foundation witness then established the source of the difference: `NSAttributedString` retained the decomposed input, but `NSExtensionItem.attributedContentText` returned its canonically equivalent precomposed form before the loader received it. Spaces, newline and tab were retained. The witness is retained in `nativeFoundationBytes.json` and its owned-process receipt.

Test-only leaf `2f82b4970dc761e8ace8dd44111122c8bca228e8` compares the loader's exact bytes to that received native input. It separately checks that the supplied input equals the original fixture under Swift's Unicode equality, preserving its content and whitespace. Production was unchanged.

Only this previously failed method was rerun. It passed with the original managed four-target package and native compiler. The preceding seven passed method bodies, their shared fixtures, all production sources, target definitions, resources, toolchain and managed plan were verified unchanged. They were not replayed.

| Method | Accepted evidence |
|---|---|
| bodyOnlyPreservesUnicodeWhitespaceAndPublishesOriginalBatch | Executed PASS at 2f82b497, singleton retry |
| bodiesAndAttachmentsKeepInputOrderAndRepeatedItems | Executed PASS at b59ae61d; verified reuse |
| onlyExactPlainTextBodyDuplicatesAreSuppressed | Executed PASS at b59ae61d; verified reuse |
| bodyInsertionPreservesOwnedFileIdentityAndMetadata | Executed PASS at b59ae61d; verified reuse |
| providerErrorsRemainVisibleBesideTheBodyAndFollowingItems | Executed PASS at b59ae61d; verified reuse |
| emptyExtensionItemsDoNotFabricateAnImport | Executed PASS at b59ae61d; verified reuse |
| allBodiesAndProviderMembershipAreSnapshottedBeforeTheFirstAwait | Executed PASS at b59ae61d; verified reuse |
| cancellationAfterAnOwnedFileDoesNotPublishAPartialBatch | Executed PASS at b59ae61d; verified reuse |

At the final source, the accounting is **1 EXECUTED_PASS + 7 REUSED_VERIFIED_PASS**. It is not a claim that all eight were executed again at the later commit. Both native process groups are confirmed empty. Initial elapsed time was 15.253 seconds including a 10.88-second build; the singleton retry took 5.845 seconds including a 3.58-second build and a 0.031-second test.

## Evidence and scope

`QUALIFICATION.json` joins the exact manifests, original native receipts/logs, Foundation byte witness and original/singleton runner. The original package contains HanlinPlatformContracts, HanlinMiniAppCore, HanlinScriptContracts and HanlinScriptStore, with all original resources and ScriptStore test membership plus one new test file. The package manifest remained unchanged. Sixty-six manifest/source rows match between the two new source snapshots; only the failed method's test file changed.

The accepted nine earlier cancellation methods and six earlier public presentation methods were not rerun. Their distinct evidence is retained in their original records.

This is native macOS acceptance of the original intake boundary. It does not claim a new iOS extension build, Share sheet UI acceptance, original compact-chat runtime/history/tool-host parity, device acceptance, archive or TestFlight delivery. The active main release candidate `861770582464931a530a57164fea9920bf87585d` was not modified.

Task: [HANLIN-SHARE-COMPACT](https://app.asana.com/0/0/1221196545910356/f). The full feature remains open.

Apple input contracts: [attributedContentText](https://developer.apple.com/documentation/foundation/nsextensionitem/attributedcontenttext) and [attachments](https://developer.apple.com/documentation/foundation/nsextensionitem/attachments). The Unicode conversion above is an observed native Foundation result, not a promised cross-platform normalization rule.
