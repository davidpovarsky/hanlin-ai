# Original Gauge merge repair and retained failure inputs

## Source

This patch is based on c6e31273 and integrates after its evidence-only child b26a51716b220906cdae2f212ba145c41f17fcd7. It repairs the existing original ScriptWidget Gauge source and the existing upstream failure-artifact path; it adds no renderer or merge engine.

Fresh authenticated upstream input: everettjf/scriptwidget `1bc8d280eaa0ed4c36be9baeb3fcd87f1c7c3ec9`, Gauge blob `5ee69c50f1c6a95e380e5c44932a16a61d5665fd`. This is a new source candidate. The upstream identity used by failed CI48712239622 was not retained and remains unknown.

The Gauge adopts the original getPropDouble numeric/string accessor while preserving every existing Hanlin finite/nonnegative diagnostic guard, MainActor isolation and rendering byte outside the one parsing line. Only the Gauge manifest row's four leaves advance; all other 258 rows remain exact. One new original raster test covers numeric/string equivalence, distinct numeric values and negative-number rejection; all prior tests remain intact.

The existing git merge-file invocation, equality shortcuts, nonzero-status rejection, successful cleanup and apply rollback are preserved. Failed local/previous/upstream/conflict buffers and a source-identity record now reside under the existing report artifact directory, which the original workflow already uploads.

## Actual portable regression

Root executed the unchanged original command `node --test Scripts/MiniApps/Tests/upstream-resolution.test.mjs` on the existing Google Cloud host with Node **24.22.0**, git **2.43.0** and Python **3.12.3**. This is distinct from the native workflow's Node24.5.0 pin.

The same extended original test file with old refresh/resolver bodies produced **12 pass / 1 fail**, exit1, specifically missing inputs.json in the original conflict regression. The reviewed candidate produced **13 pass / 0 fail / 0 skipped**, exit0, in 0.247 seconds wall time. Original per-case temporary directories were empty after both natural exits.

All six exact candidate inputs (86,875 bytes) were fetched through the existing authenticated gh client and verified by Git identity, byte count and SHA256. The actual RESULT.json and stdout logs were read back from disk and published byte for byte. RESULT.json is 8,914 bytes, SHA256 `fbc53db28425d009dadaa5754b18bc0dfe505f96d103e201a686343a4c457410`.

## Review and limits

Root independently fetched all six complete new/old source bodies, verified eleven ordered inverse groups restoring the exact old files, and verified the manifest's four-leaf scope. Independent peer: c63e59f7e481391ff4513feb2be2824c064b1e6f.

These portable tests exercise merge behavior and source-evidence retention. The new SwiftUI raster method, full upstream resolution/app preparation, the six reload app tests and real Shortcuts/Share/Snippet acceptance remain **NOT_RUN on this candidate**. No npm installation, remote source refresh, Apple build, simulator or distribution was performed by the portable test. The original native gate must run on the repaired source before acceptance.
