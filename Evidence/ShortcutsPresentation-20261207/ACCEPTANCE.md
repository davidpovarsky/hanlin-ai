# Confirmed native MiniApp snippet candidate — 2026-12-07

This change extends the original Hanlin native presentation executor, session
files, ScriptWidget runtime, Expo Widgets effect and prepared SwiftUI renderer.
It introduces no renderer, JavaScript runtime, invocation queue or result store.

## Source and behavior

Base: 7de4b7fd086e8278bfb1cd3de73205c2c20f019e.
Shared result-file dependency: 53bb576e5fdba98f8f9c40af03908f216872d2af,
with original test correction 88da2df7c6a8393fb104af079ac2f79cfa24f59f.
The candidate calls the shared HanlinShortcutResultFile.make conversion.

Run MiniApp Snippet uses Apple's background confirmation request and the existing
native SnippetIntent. It confirms the exact displayed revision after an atomic
state write and file synchronization. Output is explicit, not copied from internal
storage. The original Show action retains its immediate UUID result.

The same original session file now records an optional typed output, terminal
status and confirmation mode. Old requests and persisted records remain decodable.
Confirmed actions require the displayed revision, acknowledged nonces cannot execute
again, and cancellation persists a tombstone even before the first render.
The original translation/keyboard/notification contracts remain unchanged.

## Evidence

| Gate | Result |
| --- | --- |
| TypeScript original generator and generated projection | PASS |
| Original ScriptWidget services suite plus new explicit-output type test | 8 PASS, 0 FAIL, 0 SKIP |
| Full original HanlinScriptExtensions module, 83 Swift source files and three original resources | Compiled with Swift 6.4.2 and iOS Simulator 27.2 SDK |
| Exact native presentation consumer against the fresh module | Typecheck PASS |
| New lifecycle, existing Expo toggles, existing Get Result test sources against the fresh module | Typecheck PASS |
| Swift test runtime execution | NOT_RUN; zero test cases executed |
| App Intent metadata extraction / app integration build | NOT_RUN |
| Actual Shortcuts confirmation / next-action result / cancellation | NOT_RUN |
| Physical iPhone / iPad | NOT_RUN |

The TypeScript compiler is the exact 6.0.3 artifact pinned in the repository's
original Host package-lock. SHA-512 was verified before extraction into an isolated
tool directory. The installed original compiler path used by earlier work had
already been reclaimed. The first test attempt failed its missing-environment
assertion and executed no tests; the recorded successful run used the verified
compiler.

Native validation used unchanged original source bodies and original resource
bytes. SwiftPM generated its actual bundle accessor. The Release cache was read
only. A first accessor admission probe failed because the cached module was not
compiled for testing. The next attempt compiled the original module but the
consumer selected the cached old module ahead of the new one; it also identified
a missing try for the throwing default store initializer. Search precedence and
the source error were corrected. Those failed attempts remain recorded in
native-compile.json; final consumer and test typechecks exited zero.

## Remaining system acceptance

The fixture exercises native JSON results, replay, stale controls, immutable
request identity, cancellation before/after interaction, old persisted state,
explicit null and invalid ScriptWidget results. Runtime execution is still required.
The native system surface uses the original prepared tree and App Intent buttons
and toggles. No arbitrary text-input, web renderer or full Expo/NativeScript
execution inside a remote snippet is claimed.

The direct snippet result is not a queued invocation receipt. Exact queue result
lookup remains owned by the original HanlinInvocationReceipt store. The native
session's UUID and its result must never be reported as a fabricated queue receipt.
