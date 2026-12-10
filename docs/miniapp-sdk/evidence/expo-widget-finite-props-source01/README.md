# Expo prepared-widget finite props — local regression evidence

This packet accompanies the two-file correction based on Hanlin commit 9826e2040421b638be306217111fd7c9381225ed. It contains a compact, byte-exact subset of the author’s frozen source and actual-run evidence, together with the independent source review. COPY-MAP.json identifies every physical origin. author/MANIFEST.json describes the complete 79-payload author cut; the top-level MANIFEST.json describes only the subset present here. Large fixed-Git readsets, compiler/package payloads and unrelated inbox records are not duplicated.

## What changed

The original Expo host-services invoke function now checks JSON numbers during serialization only for widgets.publishPrepared. NaN and positive/negative infinity reject through the existing async Promise before the native call instead of becoming null. The implementation uses the existing finite-number replacer idiom and adds no API or alternate runtime.

Every other operation keeps its original serialization behavior. The positional widgets.publish date conversion/storage receipt and MiniApps complete/cancel acknowledgment and return paths are byte-exact. The regression module preserves its original 10,796-byte prefix, nine top-level methods, twelve ACK subcases and the real four-module facade loader.

Product bytes:

| File | SHA-256 |
| --- | --- |
| Packages/HanlinExpoUI/src/host-services.ts | f3a0b1137f675bf857baaddf3b3dd20b867d0e09cd1c3145cf229b70c81a6a3d |
| Scripts/Expo/Tests/host-services.test.mjs | 76128d2e0d1d6b1d5ebaf2785b19f9c395c659de2759a52c607ae67a76f611a3 |

## Actual outcomes

| Run | Result | Scope |
| --- | --- | --- |
| New regression against unchanged original384c | Node exit1;2 pass/7 fail/0 skip,9 outcomes | All six direct/nested NaN/±Infinity cases reached native publication with null. The parent counts as the seventh failure. Two preservation methods passed. |
| Complete affected file against candidatef3a0 | Node exit0;30 pass/0 fail/0 skip | Twelve top-level methods plus eighteen nested cases, including all prior cases and the new valid-retry, null/finite/receipt, legacy and native-error controls. |

The historical21-outcome receipt is unchanged and is not relabeled. There was one baseline invocation and one candidate invocation. Both used the original60s/TERM5/KILL2 controller, provider180s, and qualified retained Node/locked dependencies. Both children exited naturally without signals. The separate paired closures authenticate the actual provider/result and verify the recorded child PID/PGID absent twice plus all37 source/dependency/metadata identities and two links.

## Generated and native boundary

The Expo package exports its canonical TypeScript source directly. The retained original NativeScript generator does not consume the modified Expo facade, so no generated output or generator invocation is involved. Exactly one of the104 current inventoried source rows changes. Both product paths are outside retained A2UI837/14 and standaloneSDK44 membership.

This is portable facade validation. Swift, widget rendering, native persistence, system UI, device behavior, installation and Mac work are NOT_RUN for this cut. The existing separate publication test was read and preserved, but its independent registerHooks route was not executed.

Current TypeScript6.0.3 bytes match the locked underlying compiler used by the original6.0.2 alias. Its physical mode is0664 with a later mtime than the historical0644 receipt; no shared file was repaired, substituted or rewritten. Git product mode is100644, working-file mode0664, evidence-copy mode0644.

All original baseline failures and read-only setup diagnostics are preserved. Refer to author/REPORT.json, author/SOURCE-IMPACT.json, author/PRODUCT-INVERSES.json, the two actual-run folders and peer/REVIEW.json for the detailed source and evidence boundaries. Root owns integration, audit refresh and public publication; this local packet does not claim a push or native acceptance.
