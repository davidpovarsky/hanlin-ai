# Core NFC: bounded original NDEF operations

## Source scope and authority

This leaf implements the approved Core NFC portion of APPLE-NATIVE-TOOLS-04
(Asana 1221037366220771, Apple master 1221037595047730). It adds one shared
HanlinAppleNFCService, value contracts, original family descriptors and focused
native tests. The original HomeKit Widget provider, ScriptingPlatform, central
catalog, Host, Tool, NativeApp registration, locales, entitlements and release
producer remain with their current owners.

Base: 40fed869239e7ee0f374fc8d6261d1388b4a07b3.
Branch: hanlin/completion-nfc-ndef-a88b616f.
Ownership proof: personal-next-hardware-1230/NFC-OWNERSHIP-01.json,
SHA256 2035f68ad3b124a23f53515ee8bf9d06549651d9b5efea7370b2276fc9451ce3.
The fresh scan inspected 1610 refs, 1179 heads and 4417 unique original native source
blobs, plus actual registered/physical worktrees, processes, Heartbeat and
explicit peer acknowledgments. No NFC engine or claimant was found. Existing
ScriptWidgetRuntimeHome.swift was read in full and is preserved.

## Public Swift surface

- HanlinAppleCapabilityCatalog.nfcDescriptors exposes family definitions only.
- HanlinAppleNFCRequest.decode(_:budget:) checks UTF-8 size before Data or JSON,
  exact applicable fields, canonical Base64 and native data bounds.
- @MainActor HanlinAppleNFCService.capabilities() returns passive actual
  readingAvailable and usage-description presence.
- @MainActor HanlinAppleNFCService.execute(_:presentation:budget:) performs
  read_ndef or write_ndef through NFCNDEFReaderSession.
- HanlinAppleNFCPresentation is Swift-only and non-Codable. Its requireCurrent
  closure comes from the original admitted visible host session after the
  user's explicit Scan/Write action. It cannot be supplied by JSON or a route.
- HanlinAppleNFCBudget is Swift-only. Custom values may tighten the original
  ceilings, never enlarge them.

The three stable operation IDs are nfc.capabilities, nfc.read_ndef and
nfc.write_ndef. Passive requests contain only operation:capabilities. Interactive
requests may include timeoutSeconds and alertMessage; write additionally
requires message.records. Every record has typeNameFormat, typeBase64,
identifierBase64 and payloadBase64. The DTO retains exact bytes, including
binary identifiers and NUL/non-UTF-8 payload bytes. Tag content is untrusted
data and is never interpreted as an instruction or automatically opened URL.

Example request:

~~~json
{
  "operation": "write_ndef",
  "timeoutSeconds": 30,
  "message": {
    "records": [{
      "typeNameFormat": 5,
      "typeBase64": "",
      "identifierBase64": "",
      "payloadBase64": "AQ=="
    }]
  }
}
~~~

An original visible host calls the same native service:

~~~swift
let request = try HanlinAppleNFCRequest.decode(requestJSON)
// Build admittedPresentation from the original current NativeApp session and
// operation/capability authority at the actual user's Scan/Write action.
let receipt = try await HanlinAppleNFCService.execute(
    request, presentation: admittedPresentation)
~~~

The closure does not grant NFC entitlement or manufacture canPresentUI or
userGesturePresent. The central Host must keep its original policy and admission
checks. The native service requires an active main application before begin.
During the system NFC sheet it accepts foreground-inactive state, while actual
backgrounding invalidates the session. This follows Apple's documented session
lifetime and does not mistake presentation of the system sheet for background.

## Original native behavior

The service creates one call-owned NFCNDEFReaderSession with a main callback
queue and invalidateAfterFirstRead:false. The native optional didDetect(tags:)
delegate selects Apple's read/write mode. Exactly one detected tag is required;
ambiguous detection terminates without connection/write and never restarts
polling automatically.

The original session connects to the actual detected NFCNDEFTag, queries its
NDEF support/status and capacity, then reads or writes using Apple's methods.
Read-only/unsupported/unavailable tags and insufficient capacity never receive
a write. Native status, capacity, errors and actual message length are retained.
NFCNDEFTag exposes neither a stable hardware identifier nor a technology
subtype. Neither is fabricated. This operation supports the NDEF-formatted
native tag families; it does not claim arbitrary raw ISO7816/APDU, ISO15693,
FeliCa or MIFARE command access. Permanent writeLock, payment-card, emulation
and Secure Element APIs are not exposed.

NFCNDEFPayload and NFCNDEFMessage construct and measure messages. There is no
second NDEF parser/encoder. Standalone writes reject TNF unchanged/chunk
continuations, empty-format fields and invalid unknown-format type fields.
Reads preserve native record bytes and native TNF values.

## Bounds

The standard policy allows at most 64 records, 128 KiB native encoded message and
256 KiB UTF-8 request JSON. Native type/identifier fields are each at most 255 bytes.
The request validator checks canonical Base64 and aggregate decoded field sizes
before native construction; NFCNDEFMessage.length then includes actual native
header overhead before any write. Native read projection checks record count,
field sizes, aggregate bytes and native encoded size before Base64 expansion.

Timeout is finite, positive and at most 60 seconds, matching the native session
limit. The default is 30 seconds or a tighter trusted policy maximum. Alert text
is nonempty, at most 256 UTF-8 bytes and excludes control characters. No unbounded
monitor, file path, network URL, polling registry or hidden retry is added.

## Cancellation, receipts and context lifetime

The MainActor serializes callback state. The first termination cause is retained
separately from writeState:

| writeState | Meaning |
| --- | --- |
| not_submitted | No native write was invoked. |
| submitted_outcome_unknown | Native write was invoked; no completion was observed before return. |
| succeeded | The native write completion returned no error. |
| failed_outcome_unknown | Native write returned an error; this does not prove the tag stayed unchanged. |

A native completion arriving during invalidation may still set succeeded or
failed_outcome_unknown without replacing an earlier cancelled/timed_out/context
termination. Duplicate callbacks cannot overwrite the first write completion.
There is no automatic retry after any result.

Cancellation, deadline, background and context failure request native
invalidation once. The service waits for the real native invalidation callback.
A bounded cleanup wait of at most 2 seconds prevents an absent callback from
holding the call indefinitely; nativeInvalidationObserved remains false in that
case. The result does not fabricate a successful native cleanup.

Native invalidation errors are separate from operational errors: a normal
explicit invalidation can carry the native user-cancel code even after a
successful read/write. The result preserves both facts rather than treating all
invalidation codes as write failures. Deadline tasks are cancelled and joined;
observers and session/tag references are released.

A late host failure annotates contextError without replacing the first cause.
The production receipt projection redacts read message, length, status,
capacity and tag-availability metadata when the context no longer permits
disclosure. Write effects, native errors and first termination remain available.
No new grant store or serialized authority exists.

## Availability and integration boundary

Core NFC is iOS-only, requires supported physical NFC hardware and is unavailable
to application extensions. The service uses the actual native readingAvailable
fact rather than assuming support from an iPhone/iPad name. The original host
must provide NFCReaderUsageDescription and the
com.apple.developer.nfc.readersession.formats entitlement with NDEF. Discovery
reports the entitlement requirement and entitlementVerified:false; it does not
pretend to inspect or provision an entitlement. Native start errors remain
actual native errors. Existing release/entitlement owners perform signed-host
integration.

The original global catalog must register nfcDescriptors and the existing
Host/Tool/NativeApp must supply the explicit user continuation. Family-only
descriptors do not prove global discovery, builtin Tool execution, free-code,
MiniApp, SDK-consumer or full-App acceptance. No nonexistent external Open
destination is supplied for a physical tag.

## Source-qualified verification

The initial immutable source `9f9f4dffa6ae0bac53503bffa53c492c7c317a2c`
failed its first iOS Simulator build-for-testing with exit 65 and zero test
executions: the test fixture nested two Swift Testing `#require` expansions.
All production modules compiled. The original failed log and full xcresult
remain preserved.

The test-only successor `7ad11a65005c8a8f14b0778a26bd70c1573fe973` separates the
URL and payload requirements without changing any assertion, fixture value or
production byte. Its exact original 223-file closure passed
`-sdk iphonesimulator -destination 'generic/platform=iOS Simulator'`,
arm64, Xcode 27.0/27A266a. This is Simulator compilation, not an iPhoneOS
device build or full-App acceptance.

On 2026-12-04 at 13:04 UTC, the same product ran only
`HanlinAppleIntegrationTests/HanlinAppleNFCTests` through the original
public xcodebuild selector and qualified xctestrun. **25 methods / 86 executions
passed**, with no failure, skip, source drift or product drift. The output
environment variable was the only semantic xctestrun change; no test identifiers
were injected into the plist.

The actual native-emitted exports then passed **6 JSON schemas, 10 valid
fixtures, 25 rejected fixtures and 8 negative TypeScript assertions** under
both installed original Expo and NativeScript compilers. Entry/package/implementation
hashes were unchanged before and after execution. Expo's package metadata is
6.0.2 while its executable reports 6.0.3; that observed discrepancy is retained,
not normalized. NativeScript package and executable both report 5.9.3.

| Source-qualified stage | Evidence |
| --- | --- |
| Initial 9f9f build failure, zero tests | `job_71d4ab7610cd`; log SHA256 `7f5f2637e0ab6959c5d71c0cd5700f8bb4bab7705db072026ad081e56ad734ff` |
| Successor 7ad Simulator build, zero runtime tests | `job_745a9802c5c3`; log SHA256 `c7bb3ddded94880127449bfcbe06567c3320e6e7e79eb7a7b21508098ef0190a` |
| Successor 7ad native 25/86 | `job_b37d8af9a120`; log SHA256 `bf8229d230d0f3a3f536659eace47b32fac622c46939b938576350467a953a95` |
| Actual emitted JSON/types, both original compilers | `native-run-7ad1/CROSS-RUNTIME-7AD1-01.json`, SHA256 `0f77615f70d1b639db1e0fd19a575f24622abe7b2c60c009053b8140697a56d5` |
| Released owned simulator/workspace/cache locks | `PHASE-AND-SIMULATOR-RELEASE-01.json`, SHA256 `b39c9e32c9a71cce6a5579714d71dd301b118cdfd944b62a79791957449e32bc` |

Physical NFC system UI/tag read/write, signed entitlement/usage integration,
NativeApp/Host/global discovery/SDK consumers and release remain **NOT_RUN**.
The focused gate uses the complete original four-module dependency closure
and only HanlinAppleNFCTests. It constructs real native NFCNDEFPayload and
NFCNDEFMessage objects, including Apple's text/URI helpers; checks exact bytes,
encoded header length, limits, cancellation admission, terminal/write receipt
transitions and actual read redaction; and queries passive native capability only.
The gate never creates/begins an NFC reader session and never scans or writes a
physical tag.

HANLIN_NFC_OUTPUT causes the actual native test process to export six original
family schemas, native capabilities/value projections, ten labelled valid and
twenty-five invalid fixtures, and declarations from the original shared
TypeScript generator. Receipt fixtures are labelled as fixtures. The existing
Expo and NativeScript compilers run strict/exactOptionalPropertyTypes/
noUncheckedIndexedAccess with eight negative assertions. Installed compiler
identity/version and immutable hashes are recorded; no compiler installation.

Generic iOS Simulator build-for-testing, native simulator executions, schema/TypeScript,
physical hardware/system UI, original App/Host/SDK and release are separate
gates. No physical NFC read/write is inferred from constructors, fixtures,
simulator or compile success. Initial and corrected attempts stay immutable.

Evidence root:
 /mnt/development/projects/evidence/hanlin-completion-a88b616f/nfc-ndef/

## Authoritative API sources

Verified against installed iPhoneOS 27.0 public CoreNFC headers on 2026-12-04:
NFCNDEFReaderSession.h, NFCReaderSession.h, NFCNDEFTag.h, NFCNDEFPayload.h,
NFCNDEFMessage.h and NFCError.h. Exact header hashes accompany the source packet. NFCReaderSession.h's sessionQueue
contract explicitly covers both delegates and tag operation completion blocks;
NFCNDEFTag.h independently specifies its query/read/write completion queue.
The exact installed-header proof is `NATIVE-CALLBACK-QUEUE-PROOF-01.json`,
SHA256 `8746595538a254ed762beaa2a47482a4715a12b72187d95f39bb1d89aff322ac`.

- https://developer.apple.com/documentation/corenfc
- https://developer.apple.com/documentation/corenfc/building-an-nfc-tag-reader-app
- https://developer.apple.com/documentation/corenfc/nfcndefreadersession
- https://developer.apple.com/documentation/corenfc/nfcndeftag
- https://developer.apple.com/documentation/corenfc/nfcndefpayload
- https://developer.apple.com/documentation/corenfc/nfcndefmessage
