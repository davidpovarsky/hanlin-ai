# Original source-status timeout diagnostic

The ce39 original95 iOS native assertions passed, but its required sourceAfter read failed at the unchanged 20-second Git-status limit. The complete run remains failed; the cause is unknown.

This isolated source adds only bounded failure-path observation to the existing source_snapshot read. It records actual exception streams (unavailable differs from empty), command/cwd, effective timeout and read-boundary times, then rethrows the original exception. All acceptance requirements, selectors, commands, limits and cleanup are preserved. There is no extra status invocation or automatic retry.

The frozen candidate packet is byte-exact. The root review includes six injected method-boundary checks, not native acceptance. Source-only verifier preparation stops are retained. Fresh original CI and any later original native run are separate obligations.
