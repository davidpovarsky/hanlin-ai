# Strict original SDK version provenance

This follow-up is based on source commit `17663cab5814943256e0417df619ba07ef5078d0`. Independent review found no other producer issue, but an absent package version could compare equal to an absent manifest entry and publish incomplete provenance.

The existing declaration verifier now requires an **own** package.json version containing a nonempty string with no surrounding whitespace, an own packageVersions map on the selected original SDK descriptor, and an own entry matching that exact version. Missing, empty, whitespace-only, padded and prototype-inherited authority cannot publish editable selection/property metadata.

Only that admission guard and new regression cases changed. The complete preceding 21-case test source remains a byte-identical prefix of the updated test file; no original assertion was removed or weakened. The Swift bridge is unchanged.

## Actual affected checks

- On the unchanged `17663` producer, both-missing and inherited-manifest cases failed: **2 FAIL**, specifically unexpected supported metadata.
- After the narrow correction, **9 PASS / 0 FAIL / 0 SKIP** on Node 24.5.0 JITless and the original TypeScript 6.0.3: seven new authority cases plus two unchanged valid Expo/NativeScript controls. The NativeScript control retains its real original-validator round trip.
- The seven negatives cover missing in both sources, empty, whitespace-only, padded, missing manifest entry, inherited manifest entry and inherited package field. Prototype fixtures are nonenumerable, sequential and restored in a finally block.
- Input source/compiler/executable hashes and raw commands/output are retained. Before/after source hashes agree. JavaScript syntax and source diff checks pass.

The preceding 21-case suite and four NativeScript 5.9.3 compiler confirmations were **not rerun** and retain their original source-bound receipts one directory above. There are **28 unique cases across these deliveries**, not 34: the follow-up repeats two positive controls and the other compiler repeats four cases.

This remains original language-service/validator fixture evidence. The current shipping SDK examples, full Swift application typecheck, native Studio interaction, device and installed Host gates retain their earlier PENDING/NOT_RUN status.
