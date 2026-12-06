# Original A2UI presentation SDK extraction

Asana: https://app.asana.com/0/1219603102275846/1221071215513385

Source base: `e414788966becca0d0f5565b7ac23aac7a473cf0`.
Implementation owner: actual ChatGPT subagent `/root/hanlin_release`,
agent `agent-06f59e79f12e4d54b051b5c076ebeebf`,
parent conversation `conv-8c41bf36fbf9486abf72060e38d617e3`.

## Change and ownership

The existing public consumer was exposed only by the full `HanlinApplication`
product, while its adapter and validator remained app-internal under
`HANLIN_A2UI_POC`. A renderer-only external SDK consumer therefore could not
select this original event-to-presentation bridge as a product.

`HanlinA2UIAgentPresentation` now owns the same three implementations in
`Packages/HanlinPresentationSDK`. The unified SDK generator exports the new
product and adds its original application dependency through
`Scripts/SDK/application_products.json`. The app retains typealiases to the
same implementation; its public consumer name remains source compatible.
No extra Xcode product edge or second static implementation was added.

The bridge depends on the original A2UI renderer, AgentCore, HostContracts and
PlatformContracts. Its local dependency closure has 13 targets and does not
include `AI_Hanlin`. Renderer-only `HanlinA2UI` consumers still do not acquire
AgentCore. Platform minimums and external dependency pins are unchanged.

The original adapter and validator bodies are exact after the declared access
and module-guard changes. The facade additionally forwards the original
`bindUnavailableCatalogsForReplay(runID:)` operation so a shared host can
preserve an unavailable saved catalog without replacing it with current
configuration. Callback ownership, canonical ordering, catalog admission,
bounded transient state, read-only replay, action provenance, successful EOF
drain, invalidation and disposal retain their original implementations.

## Verification

| Evidence | Observed result |
| --- | --- |
| `SOURCE-BODY-EQUIVALENCE.json` | Exact original bodies after the explicit visibility/guard delta and forwarding addition. |
| `MANIFEST-BOUNDARY.json` | Original generator succeeded; evaluated manifest exposes one new product/target, preserves 755 app source paths, and verifies all 27 input hashes. |
| `NATIVE-COMPILER-RESULT.json` | Shared Swift module emitted, external normal-import SDK consumer typechecked, and original app alias files emitted successfully. |
| `NATIVE-TERMINAL-OBSERVATION.json` | All owned compiler processes terminal before the next agent's original unit run. |
| `NATIVE-ATTEMPTS.json` | Preserves both failed import-environment preparations and the successful final attempt. |

Native verification used the installed Xcode 27.2 / Apple Swift 6.4.2 compiler,
Swift language mode 6, the iPhoneSimulator 27.2 SDK and an
`arm64-apple-ios27.0-simulator` target. The shared module did not define the
app feature flag. The external witness imports the SDK normally, with neither
`AI_Hanlin` nor `@testable` access. The original app aliases retain their
existing app feature flag.

The three successful stages took 10.555, 0.507 and 1.151 seconds, respectively,
with no diagnostics. Existing e414 native dependency modules came from a
closed, hash-qualified snapshot. Required C module maps and headers came from
closed package checkouts at the exact original lockfile revisions; all 49
copied input files matched their tracked Git blobs. Active UI and unit caches
were not read or mutated. The isolated successful compiler output/cache was
70,457,880 bytes.

## Acceptance still open

This is native module and public-access verification, not a linked full
application, a new simulator runtime test pass, a physical-device result or a
TestFlight release. No runtime tests were executed by this extraction proof.
The existing adapter, validator and public-consumer suites retain their
assertions; only the validator's internal Debug-hook import and type
qualification move to the new module. Run the affected original suites against
the integrated product and verify the external application's real session,
replay, action and lifecycle intake before closing those acceptance gates.

The broad ComponentKit task and Maktabah W5 task remain open. The canonical
release branch and UI experiment branches are unchanged by this isolated
source commit.
