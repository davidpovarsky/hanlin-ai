# Native attachment transport

The existing `AuthorizedAttachmentRegistry.FileAccess` is issued by the actual
root or child `HanlinAppAgentSessionOwner`. `NativeToolExecutionContext` now carries
that optional typed resolver alongside the original byte resolver. A rejected
typed lease never falls back to the legacy route.

Apple tools validate the complete request before resolving a file. Speech,
SoundAnalysis, Vision, PDF and PhotoKit pass `HanlinAppleResourceInput` values to
the original `HanlinSystemServicesBroker.executeApple` and the same native Swift
services. Multi-input order and Vision's separate comparison input are preserved.
Resource URLs are Swift arguments, not model JSON, permissions or identities.

Every input lease encloses the whole native call. Its post-callback authority
result is checked before returning read or derived data. Actual committed PhotoKit
receipts are preserved even when the original input authority ends after the
effect; the original failure envelope forbids automatic retry. Progress delivery
revalidates the same issued lease. No registry, dispatcher, model engine or file
store was added.

Vision's overlay source is published with `HanlinFileService.writeStream` under
the existing scoped `AppleOutputs` directory. The original file bytes and hash
are retained without base64-expanding file-backed inputs. Native image decoding
still has the framework's own memory requirements. Explicit base64 and original
byte-resolver callers remain supported.

The active Expo and NativeScript assistant-tool factories capture the original
non-Codable `HanlinAgentWorkspaceAccess` before suspension and pass it directly
to their existing host adapters. This value is never placed in environment
variables, JavaScript props or JSON. Its original owner continues to validate
every workspace operation. Historical embedded-result handles use the separate
canonical receipt route already present in the application.

The fixed 256-entry limit on the original owner event bindings was removed.
Existing session, run, row and generation checks remain the admission conditions.

## Validation status

`HanlinAppleAttachmentStreamingTests` contains real hosted fixtures for a
file-imported PDF after its source disappears, a revoked typed lease without
legacy fallback, invalid typed inputs before permissions or IO, and exact Vision
source retention through the original file writer. These tests were authored;
their native execution is pending the App build gate. No E2E, performance or
TestFlight result is asserted by this document.

The JSON `apple.invoke` transport remains the existing data contract; arbitrary
file URLs are not accepted. Typed Swift host input support does not imply that
every free-code or MiniApp wire file-reference route has been implemented.
Swift foreground MiniApp workspace factory binding and those wire routes remain
explicit integration work, as do native consumer-app and UI acceptance tests.
