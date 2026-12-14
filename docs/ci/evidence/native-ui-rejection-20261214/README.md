# Native UI mount rejection follows exact request identity

Product source: `a8aadd38a89aa9663bf5a693a707270a1ee7b9e0`.
Baseline product source: `b2ed066e296a320ec74d61c807d43b4c16a3c7dc`.

The original mount tracker already compared the complete canonical request when
deciding whether a mounted view remained the same presentation. Its rejection
deduplication retained only result ID and error. A valid placement change within
one invocation, such as sheet to inline, therefore suppressed the replacement
request's rejection callback when the error stayed the same.

The tracker now retains the rejected ephemeral request and calls the existing
`HanlinHostNativeUIRequest.matches` method. An equivalent request/error
still emits only one rejection; changed presentation or binding gets its own
callback. This adds no public API, renderer, registry, dispatcher, store or grant.
Live authority checks, result ownership and error sanitization are unchanged.

## Executed evidence

The original `HanlinHostNativeUIMountObserver.swift`, complete canonical
HostContracts and PlatformContracts modules, and original AppKit test suite were
compiled and executed on replacement Mac1 M4 / 32 GiB, macOS 27.2.1, Xcode 27.0
(27A266a), Apple Swift 6.4, Swift language mode 6. The isolated package uses the
existing macOS 26 deployment floor. The exported slice preserves all input bytes;
its manifest and every input hash are in the receipts.

- `fixture-compile-failure/`: the first test preparation failed because
  the added `#require` lacked `try`. No test executed. The original
  compiler failure and receipt are retained. Only that test syntax was corrected.
- `baseline/`: the new regression compiled and ran against unchanged
  product code. A real, visible AppKit NSWindow was required. The test FAILED
  with two issues: the second rejection and the inline request callback were
  absent. Exactly one test ran.
- `fixed/`: 10/10 tests EXECUTED_PASS, exit 0, including the existing
  nine observer tests and the new rejection test. Their shared tracker changed,
  so the nine tests were invalidated and executed again; none is claimed reused.

The original tests exercised actual native probe attachment/detachment, hidden
and foreign windows, revoked authority, changed context, dismantling, synchronous
reconfiguration, stale rejection suppression, placement rebinding and the new
rejection identity rule. The suite used real AppKit/NSWindow and the original
tracker, probe, contracts and result validator. Every window was closed by its
fixture.

```sh
python3 Scripts/Tests/run_native_ui_mount_tests.py \
  --output <new-output-directory> \
  --source-sha a8aadd38a89aa9663bf5a693a707270a1ee7b9e0

```

The same corrected test bytes and canonical contract dependencies were used in
baseline and fixed runs. Receipts record raw log hashes, complete input hashes,
source, toolchain, manifest, command, UTC start/end, exit status and actual test
count. The new runner also refuses success if the expected test count differs.

This proves the isolated original mount observer with native AppKit windows.
It does not prove the full ChatUI package, iOS/UIKit, an application factory's
business UI, credential entry/Keychain, same-call business completion, physical
devices, consumers or release acceptance. NativeUI03/05 and the master remain
open for their remaining requirements.
