# Original MiniApp creation transfer — 19 unique cases

Source commit: 18a5069ac8f58b369d7357d19223b8acb131a99d.
The test inputs were collected on base0723256 before that source commit; full SHA256 identity in SOURCE-COMMIT.json and native-component/input.json binds the tested postimages to the committed source.

Mac2 executed the **exact original** MiniAppAuthoringTransfer.swift and registered MiniAppAuthoringTransferTests.swift using the recorded dependency-free SwiftPM harness. No substituted source, model, framework or fake implementation was used. Xcode27.0 (27A266a), Swift6.4 and the exact command lines are preserved.

The initial filter actually ran both suites: **19 unique tests PASS, zero failures**. These are five existing repair/install cases preserved byte-for-byte plus14 new creation cases. The second skip-build run repeated the14 creation cases and passed. **This is19 unique cases, not33**, and the first run is not reported as a five-only run. CASE-MANIFEST.json enumerates every actual case and the raw artifact hashes.

Coverage includes legacy v1 decoding, canonical URL/input validation, original-byte preservation, real acknowledgment fields, exact linked result identity, missing installed ID rejection, reverse-order completion, duplicate/concurrent publication, retry rules, late-result isolation, simulated orphan publication and failed-submission retry.

The isolated harness proves the original Foundation file/receipt code. It does not run the whole ProductSplit package graph, the app module, a real provider, signed cross-app invocation, native UI, installation on a device or TestFlight. The actual user-message and installed-package fields are contract fixtures here, not claims of live composer/importer execution.

Four new original AI_HLYTests cases were written but are NOT_RUN. Their app source has syntax-only parse receipts. The updated Delivery engine/source guard has its own final parse input hash; no full app typecheck is claimed. Parent FINAL05 and Original PRO03 retain actual candidate/consumer/native/release acceptance.

No test was rerun to collect this repository evidence. Raw outputs were copied from the completed private Mac2 component run and verified byte-for-byte against the durable GCP receipt.
