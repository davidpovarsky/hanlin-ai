# One-off final inventory parity reader

Prepared source only. No inventory, loader, verifier, test suite, native workload or hosted workflow has run through this reader.

The parent first runs the ORIGINAL inventory once from the final committed admission worktree, using the already qualified Node 24.22.1 executable:

    /Users/m1/builds/hanlin-linux-upstream-ff770f81/build/upstream-tooling/node-v24.22.1-darwin-arm64/bin/node Scripts/Runtime/inventory-upstream-dependencies.mjs build/upstream-updates/final-inventory.json

That original command invokes loadUpstreamSourceMonitors internally. This reader neither invokes nor imports either tool. Its inputs are the parent's exact final commit and the SHA256 from the retained original inventory execution receipt. Do not use a branch name or substitute an earlier source head.

After separate parent authorization, run from any directory:

    /Applications/Xcode.app/Contents/Developer/usr/bin/python3 /Users/m1/builds/hanlin-linux-final-inventory-parity-ff770f81/verify_final_inventory.py --root /Users/m1/builds/hanlin-linux-admission-ff770f81 --expected-head FINAL_COMMIT --report /Users/m1/builds/hanlin-linux-admission-ff770f81/build/upstream-updates/final-inventory.json --report-sha256 ACTUAL_REPORT_SHA256 --output /Users/m1/builds/hanlin-linux-final-inventory-parity-ff770f81/verification.json

FINAL_COMMIT and ACTUAL_REPORT_SHA256 are required placeholders, not approved identities. verification.json must be absent. Output is restricted to a new file beside the private reader, outside the Git worktree. The reader writes no repository/index/source files, never downloads inputs, and calls only local Git commands.

The proof independently enumerates the original five manifest basenames plus the top-level native lock, with the exact original exclusions. The entire staged index must equal authorized HEAD. A first batched cat-file pass admits object type/size, followed by a streamed content pass recomputing both Git blob IDs and SHA256. Existing working inputs must equal those immutable bytes; only genuinely absent skip-worktree manifests may use Git blobs. The report path set, per-row identities, origin accounting and native lock are compared independently. The source registry, candidate manifest, passed-gate payloads and both original reader sources get explicit current Git/working-byte parity. Source HEAD/index and observed input file identities are checked again before PASS.

Bounds: original 8MiB targeted filename response, 16MiB per Git/input file, 128MiB logical aggregate across selected inputs, 128MiB input/output report and 20,000 eligible manifests. Candidate payloads retain the original 256KiB cap; passed-gate payloads retain the original 1MiB cap. Each local Git process has a 45-second bound and 64KiB stderr bound. Object payload reads stream in 64KiB chunks. No additional execution or updater mechanism is introduced.

PASS means parity of the selected source/report/evidence bytes. It does not claim whole-repository working-tree cleanliness, reproduce native receipt semantics, re-execute a native test, grant product/device/security/license acceptance or authorize distribution. All explicit product flags remain false. The parent retains the separate actual inventory execution receipt; this reader cannot prove which historical command generated a report by itself.

Frozen reader SHA256: fb32400fa871acaf1f1615ff754d10e890d20998b1edad953a1557676c676b5c
Frozen reader bytes: 26691
Preparation validation: static AST parse only; reader not executed.
