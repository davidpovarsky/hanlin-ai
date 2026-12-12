# Live Activity native-branch type discrimination

## Outcome

The existing public Live Activity union now excludes ScriptWidget selectors from its native-surface branch. This closes a structural-typing gap for values carrying a native root, a ScriptWidget selector and scalar state. The existing native implementation selects the ScriptWidget path when either selector is supplied and requires object state there.

The change adds only these two properties to the existing native-surface interface in `Packages/HanlinExpoUI/src/system-surfaces.ts`:

```ts
scriptWidgetEntrypointID?: never;
widgetInstanceID?: never;
```

The ScriptWidget branch, native runtime, manifest, stores and platform adapters are unchanged. This does not forbid every object containing a root and a selector: an object-state value may still match the existing ScriptWidget branch. No new engine, broker or storage mechanism is introduced.

## Source and execution

The integration starts from `a2244476f5633f3972fe569c6705160839985d19`. Three authored files change: the original type file and the existing source/package regression fixtures. The two fixtures preserve their original assertions and add structural mixed-selector cases and legitimate native/ScriptWidget controls.

Both comparison arms use the same final regression fixtures. The baseline has the old production type body; the candidate has the corrected type body. The original 29-file NativeScript producer cohort, original `build-host-services.mjs`, and preserved TypeScript 5.9.3 compiler are used. Node is the observed existing v24.22.0 executable. The compiler was borrowed read-only; no install or Expo graph receipt was manufactured.

The single actual execution `job_2ef49f51ff5f` completed naturally with exit 0 in 30.8 seconds on 2026-12-12, 03:37:20.025115–03:37:50.820593 UTC.

| Original command | Result | Meaning |
| --- | --- | --- |
| Baseline `--write` | Exit 1; 4.524 s | Expected failure at the original source-valid fixture gate. |
| Candidate `--write` | Exit 0; 10.568 s | Original strict source, negative-diagnostic, generation and packaged-facade gates passed. |
| Candidate `--check` | Exit 0; 9.541 s | Original compiler gates passed, ten generated outputs were unchanged, and both original Node suites passed. |

The baseline printed the original generic typecheck failure. It did not emit a detailed diagnostic vector and did not reach packaged-facade or Node acceptance. Its scope is recorded accordingly.

The candidate Node log reports **19 passed, 0 failed, 0 cancelled, 0 skipped, 0 todo**: 13 top-level tests plus six nested cases. Compiler fixture assertions are separate gates and are not added to this count.

## Generated output

All ten generated bodies were recovered and checked against their byte counts, SHA256 hashes and Git identities. Nine files change; generated `package.json` remains byte-identical.

All nine changed files have the original generator's four-source digest banner updated from `09ccd631f9ec753729817d939728dcf5078c2d46f5a39fed389ed7e336046a77` to `0b65ce4d13e5817363b3bc193f4845d3edc28cce099f20df5b5636938fc5e582`. The only change beyond these banners is the 68-byte emitted declaration insertion in `system-surfaces.d.ts`. All JavaScript module bodies, other declaration bodies and the workspace type projection remain unchanged after removing their original first banner line.

The generated files were obtained from the actual original producer; none was hand-edited.

## Independent physical evidence

The independent read-only observation verifies 29 files in each arm, all 18 original stdout/stderr logs, the original 19-line EVENTS file, all ten generated bodies and empty temporary directories. The complete RESULT is 89,749 bytes with SHA256 `1904291c80b7bef68c67141e2f9b972c5eac4c203dc1fe383dfbc36838c2db59`.

All ten recorded process IDs and process groups were absent at both 03:50:41.544140 and 03:50:41.804459 UTC. This is closure of the recorded scope; it does not assert closure of arbitrary descendants or the observer's own process.

The actual sampled peak owned RSS was 644,231,168 bytes under the admitted 1.5 GiB ceiling. The earlier 128 MiB source qualification exceeded its bound and remains a resource failure. It is not relabeled by this later, separately admitted execution.

The first read-only observer omitted the original EVENTS file from its expected root inventory and failed. That failed record is retained. Its successor verifies the exact original EVENTS bytes and membership. A later provider transport truncated only the appended raw RESULT string after the complete closure object; three stable, independently hashed chunks recovered the exact physical RESULT. No compiler or test execution was repeated for this recovery.

## Evidence and limits

[ROOT-ACCEPTANCE.json](ROOT-ACCEPTANCE.json) records the source, generated-file and execution joins. [ACTUAL-PEER.json](ACTUAL-PEER.json) independently reviews the actual original gates, every emitted body and the physical recovery. [RESULT.json](RESULT.json), [ACTUAL-STDOUT.jsonl](ACTUAL-STDOUT.jsonl), [PROVIDER.json](PROVIDER.json), [PHYSICAL-CLOSURE.json](PHYSICAL-CLOSURE.json) and [RECOVERY.json](RECOVERY.json) retain the raw evidence and boundaries. The exact original source bundle, typed inputs, runner and executed source are included for reproducibility.

Acceptance covers the exact NativeScript TypeScript/generation cohort and the 19 original Node cases. It does not establish Apple runtime, Expo graph, full Host, UI, physical device, Shortcuts, Share or Snippet behavior, or a new whole-branch CI run. Historical Swift/Host acceptance remains bound to its original tested sources. SDK pins, dependency locks, workflow files, signing and distribution are unchanged by this intake.
