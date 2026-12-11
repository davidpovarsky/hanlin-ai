# Original Node + Swipterm same-process Simulator evidence

**EXECUTED_PASS for the scoped two-engine experiment.** The original NodeMobile 24.5.0 engine, unchanged original NodeRunner bridge and original Host protocol ran alongside SwiptermKit 0.2.2026120802 in one iOS Simulator XCTest process, PID **43324**. This result does not accept CPython coexistence, RuntimeCore, HanlinRuntimeBroker, either product, a physical device, security, licensing or distribution.

The passing source is frozen at **dbcf9637d6e90278fd3b99481236739a5022ebab**. Its Swift test SHA256 is `e0eadb654a520ae06ce35a75cd2957df84b5c77bd5e45143ee6da15681b94f21`. The subsequent source edit only corrects the wording about temporary fixture retention; it was not part of the executed binary. The original engine, bridge and Host source were not modified.

## Observed result

The explicit second attempt ran on December 8, 2026, from **12:49:31.622654 to 12:50:14.668352 UTC** including preparation/cleanup. The actual xcodebuild invocation took 41.960 seconds and exited 0. XCTest reported one test passing in 2.501 seconds. These are execution receipt timings, not comparative performance measurements.

The raw test emitted **19 rows: 14 passed checks, four signal observations and one input identity verification**, all with the same host PID. `raw/attempt2-summary.json` and `raw/attempt2-functional-rows.json` contain the exact result and its scope flags.

| Observation | Actual evidence |
|---|---|
| Original Node launch | Original `HanlinNodeStart`, Node 24.5.0, original protocol 2 and module-policy hooks available |
| Same process | Original Node Worker returned PID 43324, matching the native XCTest host |
| Host descriptors and IPC | The same five owned descriptors survived Node initialization, guest boot and guest shutdown; file contents, pipe exchange and UNIX socketpair exchange passed |
| Concurrent original jobs | An original Node Worker held an open file and a live TCP server while the guest booted and executed |
| Guest behavior | Original native kernel identified as `6.12.120-swipterm`; actual shell output and exit 7 preserved |
| TCP | Guest loopback TCP and original Node loopback HTTP both worked while the other engine remained active; guest host forwarding stayed disabled |
| Guest cancellation | Original guest SIGKILL returned signaled(9), with original Node health still available |
| Node cancellation | Original Host job cancellation returned `wasCancelled: true`; the guest then executed successfully |
| Once-only Node peer | One submission, correct held-file contents, successful completion and no timeout |
| Node after guest shutdown | A new original Node job completed after guest shutdown |

JIT was disabled and unprepared. There was no new execution queue, package manager, engine replacement, CPython callback stub or implicit replay after a failed POST.

## Signal observations remain limited

Node initialization changed the observed registrations for **SIGINT, SIGTERM, SIGPIPE, SIGSEGV, SIGBUS and SIGUSR1**. Those registrations then remained unchanged through guest boot and shutdown. Raw handler addresses, masks and flags are retained; the derived comparison is in `signal-observation-assessment.json`.

The experiment did not deliver process-global/fault signals or test handler chaining. Its baseline occurs after frameworks have loaded, so it is not a pre-Go-loader baseline. Passing functional operations therefore do not establish full signal compatibility.

## Preserved failure and actual environment

Attempt 1 used source `337bbd241ebe7115c381bae14c8eb7faf5381682`. It failed during Swift compilation after 17.572 seconds, exit 65, because `Darwin.sigaction` resolved to the struct initializer. No engine or test execution occurred in that attempt. An isolated typecheck against the installed Simulator SDK verified the unqualified POSIX function call; the one-line instrumentation correction was committed before attempt 2. Both failed and passing xcresults/logs are retained.

The actual environment was Xcode **27.0 (27A266a)**, Apple Swift **6.4 (swiftlang-6.4.0.34.1)**, arm64 iOS Simulator 27.0, an owned iPhone 17 Pro simulator, private DerivedData/SwiftPM/module caches and at most two compiler jobs. The original input-staging controls passed all four tests on both the local Python and the Mac's Python 3.9.6; the second run specifically checked compatibility with that older interpreter.

The first owned simulator `0F4C873A-B601-4686-99E4-81D2F1E6C9E7` and passing simulator `C0FBB30A-BED9-400B-B8F8-B14446774032` were both confirmed **Shutdown** after completion. XCTest had already stopped them; the explicit shutdown command returned 149 with “current state: Shutdown.” No other owner's simulator was selected, reset or erased.

## Binary and input identities

| Artifact | Bytes | SHA256 |
|---|---:|---|
| Executed CoexistenceTests binary | 35,823,376 | `06132ba3a26f4297470ff3496ae4fb835938ce2de3f98bc42897894b3f77c20c` |
| Built original HanlinNodeBridge dynamic framework binary | 72,144 | `124b523746cffe2570d9e5176c5b92506103195d1b428bf27c35d94ac02a31ff` |
| Original NodeMobile Simulator input and PackageFrameworks copy | 99,995,904 | `353324c68fe2dc42053477277fdc4cc48147a381b8b507f041e64f1201b293f0` |
| Xcode-signed embedded NodeMobile copy | 99,977,920 | `171b76f4cc92f2b0f5a4f3265fd548ea2ea582df8f807d5c6ed6fc74ca279cb8` |

Xcode's embedded Node copy has different whole-file signing/link-edit metadata. All Mach-O section sets and section payload hashes match the original input, with zero changed sections. The exact dyld-selected NodeMobile image path was not captured, so the records distinguish original and packaged-copy identities instead of assigning an unobserved loaded-file hash. The actual original bridge linkage, all qualified copies, copy/sign command excerpts and section comparison are retained.

SwiftPM's exact upstream checkout revision was **9b6bfa2dd81067757c0c2b771ced948a5cda1ec6**, and its original manifest and selected Simulator binaries matched the independently verified 0802 hashes. The native test binary includes the upstream static library payload; the small signed framework wrappers produced by Xcode are not mistaken for the original static archive. Full input provenance is in `raw/inputs-attempt2.json` and `raw/consumed-upstream.json`.

## Retention and remaining prerequisite

The completed hostless XCTest used `CoexistenceTests.xctest`, not an `AI_Hanlin.app` test host. The platform removed its temporary guest/Node fixture tree after process exit. The raw returned Node journal outputs, values, cancellation flags and output-file hashes remain in JSON/stdout/xcresult; the temporary journal files themselves are absent. The old final test row's retention wording is explicitly superseded by `raw/executed-binary-retention.json` and this limitation. No native test was repeated merely to recapture files or dyld selection.

The exact executed XCTest bundle, original dynamic bridge/Node framework variants, verified input archives, immutable source, both xcresults and raw receipts are closed locally for the coordinator's existing encrypted archive pipeline. Local files remain pinned; no upload or remote verification is claimed by this lane. The companion archive receipt supplies the final container identity.

The three-engine original API prerequisite remains open because CPython's unchanged Apple callback closes over original Swift runtime/host services and the application graph. Read-only source analysis, existing-host discovery and the bounded archive status timeout are documented in [FEASIBILITY.md](FEASIBILITY.md) and its raw observations. No existing release workspace, cache or credential was changed.
