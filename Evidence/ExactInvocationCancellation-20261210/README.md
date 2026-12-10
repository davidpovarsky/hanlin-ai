# Exact invocation cancellation — source integration and actual resources

This cut adds the original-queue cancellation App Intent and its original-suite regression cases, regenerates the existing host string table, and extends the existing MiniApp SDK system-surface guide. The source base is `ac1f71d3f0941c2b833245877288389b8966695d`.

## Behavior

`Request MiniApp Cancellation` uses the existing exact invocation UUID parser and host-scoped queue. A queued receipt becomes cancelled through the existing queue. Running work receives the existing cancellation request; the actual executor still owns its eventual outcome. Existing terminal outcomes stay terminal. The returned status is a recorded snapshot and does not guarantee that running work has stopped. A later `Get MiniApp Result` query uses the same invocation ID.

The operation follows the original background App Intent policy. It creates no new queue, renderer, MiniApp catalog or namespace. The guide distinguishes an imported Share invocation from a prepared request and a Snippet session ID, and preserves the original Share Cancel UI path.

## Actual acceptance

The original `Scripts/SDK/generate_app_intents_resources.py` and its original `--check` ran exactly once each on the qualified GCP Python dependency vector. Both exited 0. The resulting host table has 103 keys: all 101 prior entries are unchanged, and two new keys use the canonical English, Hebrew and Simplified Chinese entries. The actual generated blob is `fcd504a51da9d37c8b2734052bd58c5269963fe3`, 62,062 bytes, SHA-256 `f425cca6584db9dead42bc27d84d888aaedd2cc74310c7fb77d740f461121675`.

Original paired closure checks independently found each known child/controller PID and process group absent twice. All 130 regular source/dependency identities and the Python symlink remained exact. The owned temporary directory was empty. Resource generation/check is the scope of this acceptance.

## Open gates

The existing 19 queue test methods remain exact, with five new methods covering eight source-derived cases: 24 methods and 27 cases total. **Swift compilation and all 27 native cases remain NOT_RUN.** App Intents discovery, real Shortcuts cancellation, Share/Shortcuts result flow, physical devices and release acceptance remain open. Existing historical RC results are not transferred to this source cut. The SDK archive has not been rebuilt.

`Source/` contains the reviewed authored packet and its historical state, including its earlier NOT_GENERATED result. `Controls/` preserves the inert control proposal and original ancestors. Those historical files are unchanged. `Actual/` contains the real admitted run, generated identity, raw provider envelopes and paired closures. `ROOT-ACCEPTANCE.json` records the current scoped result and the six exact product leaves. This is a draft source integration, with no native or release approval.
