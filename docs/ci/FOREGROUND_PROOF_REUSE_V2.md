# Foreground proof reuse, version 2

The existing foreground suite still requires exactly 53 unique actual passing cases, zero failed commands, the same Swift compiler and macOS/Xcode identity, and complete retained raw execution and compiled-binary provenance.

`restore_host_proof.py` recognizes two explicit source-closure versions: version 1 contains 35 sources; version 2 contains the current 38 sources. Both require the full current source-name/hash map to equal the original report and the complete compiled canonical/binary source map. The two original Python producer files are compared by exact size and SHA-256. Other source counts, missing inputs and changed contents remain ineligible. Reuse receipts report the actual `source_files` and `source_contract_version`; the original execution report and raw bytes remain unchanged.

A completed workflow whose later native step failed or was cancelled can supply this foreground proof only when its toolchain and foreground steps actually succeeded and its authenticated artifact contains the complete original passing proof. Foreground reuse never establishes application builds, UI tests, signing, installation or native acceptance.

When paired reuse is required, a verified foreground proof can accompany either an already verified legacy Host archive or explicit version-2 Host179 source eligibility. In the latter case `reused=false` and `host_prerequisites_deferred=true` remain unchanged. The existing preparation phase must still check the actual locked dependencies, fresh SDK/archive and packed JITless execution. Ineligible or missing lookup proofs stop required-pair admission. The original legacy153 route and Host179's later validation/fallback behavior are unchanged.

For the retained current evidence, the intended inputs are `foreground_proof_run_id=46209370538` and `host_proof_run_id=46198966816`. These select original evidence; each future runner must still pass every current source, compiler, dependency and packed-output check. They do not relabel earlier execution as a fresh test run.

Portable regression checks use an explicitly supplied immutable proof fixture and source checkout through `HANLIN_FOREGROUND_REUSE_PROOF_ZIP` and `HANLIN_FOREGROUND_REUSE_SOURCE_ROOT`. They exercise the actual verifier and required-pair control flow, with raw-proof tamper controls. They do not run the foreground binary, Host suite or native builds.
