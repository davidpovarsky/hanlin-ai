# Original ScriptWidget timeline exact storage

The original preparation transaction compared typed dictionaries through Swift Equatable. Canonically equivalent Unicode strings with different UTF-8 bytes compared equal and their real storage writes were discarded. The existing action-side exact storage fix did not cover this timeline path.

The change in7c641659 compares the bytes of the existing HanlinScriptExtensionStore.encoded result. Both reads remain inside the original update transaction. Revision overflow, committed nonces, unrelated values, renderer, successful-render cache and the Store schema remain unchanged.

## Actual reproduction and correction

The complete original product dependency graph was compiled and the same three new tests executed on Mac2 with Xcode27.0/27A266a and Swift6.4. The fixture uses original storeArtifact/load, HanlinWidgetPreparation.prepare and JavaScriptCore. It creates no replacement engine or storage implementation.

The baseline3cfd has two failed cases and one passing unchanged-write control. Both changed-value cases retained revision7 rather than8 and the original bytes after a cold reopen. The corrected7c641 has3PASS/0FAIL/0SKIP. The tests cover string and nested JSON writes, a new Store instance, the next original timeline invocation, original nonce history and unrelated state. Rewriting identical bytes leaves the revision unchanged.

Each phase has496 measured inputs:492 complete Platform Git files plus the private carrier, original resolved pins, unchanged test copy and driver. All inputs were unchanged before/after and all492 rows were independently joined to their exact Git revisions. Only HanlinPreparedWidget.swift differs between phases. All six upstream checkout heads were verified before and after; tracked checkout cleanliness was checked after. The actual package pins never changed.

The private test carrier selects these three tests. It does not replace the Platform manifest or product target. Older unrelated cohorts were not repeated. The existing graph/cache was explicitly yielded by the Bridge owner, used with nice10/jobs1, and returned after exact RAW readback. Compiler warnings are retained.

## Boundaries and custody

This proves the three runtime/storage cases on the actual macOS component graph. It is not acceptance of every Platform test, a WidgetKit OS timeline, iOS App/extension, LiveActivity, device, SDK/Host artifact, upgrade or release.

RAW.json.gz.base64 is the exact deterministic compressed30-member native capture. RAW-MANIFEST and VERIFICATION bind all logs, input manifests, actual source files, driver, original package manifests/locks and terminal outcomes. No log or assertion was weakened. READBACK-ATTEMPT-1 preserves a root audit-script counting error; its correction reread the same native archive and did not rerun tests.

The product file is outside native-api41 and native_artifacts16, but inside the original NodeSDK collected source tree. It is following-stage source for the original composer. Frozen3aeb/run47264940363, Host4a, App991 and the public catalog remain with their existing owners.
