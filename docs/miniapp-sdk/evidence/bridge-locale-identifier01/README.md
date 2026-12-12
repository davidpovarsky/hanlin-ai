# Bridge catalog locale identifiers — selected acceptance

The existing MiniApps catalog now tries the canonical hyphenated locale key after the original exact identifier and before the language fallback. The two production additions reuse the released owner implementation. Catalog schema, invocation identity, callbacks and storage are unchanged.

## Executed comparison

| Arm | Exact head | Original CI run | Actual selected result |
|---|---|---|---|
| Baseline | `9ffa1ff7f8378c897d0d243e91a9004ec4121148` | [48931041235](https://github.com/davidpovarsky/hanlin-ai/actions/runs/48931041235) | Compiled; four intended title/subtitle lookup failures for en_GB and sr_Latn_RS |
| Candidate | `454832f1b8bab96d47abae82519f784a397955c2` | [48931043256](https://github.com/davidpovarsky/hanlin-ai/actions/runs/48931043256) | Both selected Swift methods passed: three parameterized locale cases plus the exact-identifier precedence case |

Both arms passed all nine original Node prerequisite tests, with zero failures, skips, cancellations or todos. The native builds reported 25.30 and 27.40 seconds. The actual toolchain was Xcode 27.2 (27B52), Swift 6.4.2 and Node 24.5.0. Unrelated Expo jobs were skipped.

The two corrected QA trees differ only in `MiniAppContracts.swift`. They share the exact test, package and workflow. The complete raw job logs, provider metadata, two-artifact custody and independent peer are retained here. All six raw artifact members match their lengths, SHA-256, Git hashes, CRCs and complete timestamp-stripped console segments.

## The initial failed fixture remains visible

The first pair, runs 48929206047 and 48929208447, failed with six and two issues. The test incorrectly assumed Foundation always preserved the input locale spelling. Actual Foundation returned zh-Hans for zh_Hans and sr-Latn_RS for sr_Latn_RS. Only that precondition was corrected to compare the normalized actual identifier with an independent literal canonical fixture. Every title, subtitle, Codable, language fallback and exact-key assertion was retained. The initial logs, source fixture, diagnosis and correction patch are preserved; those runs remain failures.

## Original workflow reuse

Workflow 360824688 remains the existing `validate-expo-runtime-spike.yml`. Its focused job now accepts `bridge-package` in addition to `widget-package`. Package selection is restricted to the two literal original paths; the Bridge selection requires exactly `MiniAppCatalogLocaleIdentifierTests`. Existing defaults, Node prerequisite, Xcode selection, other jobs and artifact handling remain. The Platform cache is used only by the original Platform scope. No new runner or workflow is introduced.

## Acceptance scope

This accepts the selected real Foundation/package locale behavior on the exact tested source. Integration preserves that package by tree identity; the recorded CI executions are not a new run on the later integration commit. The full Bridge suite, configured app Host, Share Extension, Snippet, actual Shortcuts input/output chaining, physical devices, full app builds, signing and TestFlight remain separate gates.

The original artifact reader completed naturally and wrote no payload files. Its output does not contain controller/child PID or process-group identities, so no independent process-absence claim is made.

Start with [ROOT-ACCEPTANCE.json](ROOT-ACCEPTANCE.json), [ACTUAL-RECEIPT.json](ACTUAL-RECEIPT.json) and [ACTUAL-PEER.json](ACTUAL-PEER.json). The Core capability-set proposal and its separate package execution are outside this change.
