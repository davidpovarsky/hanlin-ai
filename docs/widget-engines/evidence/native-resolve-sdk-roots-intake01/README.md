# NativeScript resolved packages and explicit SDK declaration roots

This change composes the two owner-released original MiniApps fixes into the existing Host implementation, on parent `cbec99b2e6d94b7706eb9ac031ac80d739b0b43a`. It also retains the prerequisite original emitter change from commit `485533a2107152a3ba883eac34b73e5664193825`. No separate resolver, compiler, runtime, catalog, or input store is introduced.

## Resulting behavior

- `runtimeImports` includes a literal package passed to `.resolve` only when the existing lexical classifier already identifies that receiver as a genuine runtime loader. Ordinary local objects with a `resolve` method remain ordinary data.
- Explicit SDK declaration roots use the genuine TypeScript declaration-file classifier, preserving `.d.ts`, `.d.mts`, and `.d.cts` roots.
- The existing NativeScript emitter retains roots identified as declaration SourceFiles by the already-created program. This is the original emitter prerequisite; accepting the declarations during validation alone was insufficient.

Exactly two product/test paths change. The production delta is 253 bytes across three original functions. All 26 other complete declaration spans remain exact. All 64,785 prior test bytes and 41 prior callbacks remain an exact prefix; two authentic donor callbacks add 6,487 bytes.

## Source provenance and review

| Subject | Immutable identity |
| --- | --- |
| Original resolve leaf | `058a8fdcb098b0aad0c88104e62ef49a2a40f135` |
| Original declaration-roots leaf | `86cd9465b8d63c1d70134ae672290d0cc5f5d106` |
| Original emitter prerequisite | `485533a2107152a3ba883eac34b73e5664193825` |
| Current production preimage | `7437fecf7c8effc56d6eb93678fa6744228f7397` |
| Candidate production | `b941d413b9b5016bddf4a430de34d846b6071130` |
| Same final test in both phases | `1ae14fb6db4b8b0e34796b6c581db0e3e86d47ae` |
| Independent source peer | `8bc5f0f1de5636c2a73bafef6df5d4d45d13cd45` |
| Independent runner peer | `10c87eca8379e6f1ffa0c10847ab553d97aee1d1` |
| Independent actual-result peer | `151ff67c3911a926ffca61adb641ca3026b63ff0` |

The complete source receipt and strict patch retain all five forward/reverse groups and their intermediate identities. Root independently applied and reversed all four patch hunks against both complete Git bodies. The source peer joined the actual sibling and prerequisite parent commits, twenty original/dependency bodies, and the complete twelve-file/seventeen-import-edge focused closure.

## Actual original focused execution

Sentinel job `job_e7396d85a8e5` ran from 2026-12-11 18:27:44.102 UTC through 18:28:08.564 UTC, natural outer exit 0. The original runner records each raw test outcome; its outer exit is not a replacement for reading those outcomes.

| Phase | Selected tests | Passed | Failed | Child exit | Duration |
| --- | ---: | ---: | ---: | ---: | ---: |
| Current production + final tests | 2 | 0 | 2 | 1 | 7.067 s |
| Candidate production + same final tests | 2 | 2 | 0 | 0 | 9.235 s |

Both phases report zero skipped, cancelled, and todo. The 41 other callbacks were unselected; they were not skipped or reaccepted by this focused run.

The baseline reached both intended assertions. The resolved-package case successfully built but found no copied runtime package at the prepared sibling output, producing `RESOLVED_RUNTIME_PACKAGE_NOT_COPIED`. The explicit-roots case failed validation with `SDK_DECLARATION_ROOTS_NOT_INCLUDED` and actual TS2552/TS2304 diagnostics. The candidate executed both callbacks successfully, including runnable emitted ESM, exact copied package/source contents, and unchanged original project/SDK inputs.

The runner preserves its original four functions, 50-second shared deadline, 15-second child timeout, TERM/KILL two-second waits, and initial free-space floor strictly greater than 512 MiB. Its source adaptation contains only 43 embedded data changes and eight other literals. All twelve files per phase and the pinned Node 24.22.0 executable plus 146 genuine compiler files were verified before and after execution. The compiler's package identity is `@typescript/typescript6` 6.0.2, reporting compiler version 6.0.3.

Both temporary directories were empty. Root re-read all 24 source files and raw logs after completion. Child PIDs/process groups 1391866 and 1391917 were absent in both independent observations at 18:30:05.386 and 18:30:05.795 UTC. Exact controller-command and owned-working-directory process scans were also empty. The controller PID was not captured before natural termination; no retroactive identity claim is made. The original runner has no RSS cap or peak-RSS measurement; neither is inferred. Actual retained allocation is 679,936 bytes, not a freed-space claim.

## Acceptance boundary

This is actual acceptance of the two selected portable regressions on the composed source. Full Host/docs CI for the new integrated commit remains a separate gate. The earlier 353-pass CI result belongs to exact source `7c651ecbd9ca36e6d26b61a607185322d712dc3a`; see the sibling `host-docs-7c651-ci01` evidence directory. No Apple build, native test, Share/Snippet execution, physical-device test, dependency repin, signing, archive, or TestFlight acceptance is added here.

The existing physical API110 SDK stage contains ScriptWidget only. The genuine Expo engine is inside the independently verified current-7c three-engine archive; its metadata pointer does not establish an extracted Expo stage or Notebook473 compatibility.
