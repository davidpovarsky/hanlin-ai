# Explicit upstream candidate probe

The existing `run_poc.py` accepts `--candidate-spec candidate-0802.json` for
the **all** phase only. The default Package.swift pin remains the audited `0801`
baseline. This option writes a candidate-specific consumer manifest only in a
new private test workspace; it never edits the upstream package or a product
dependency. The original Swift workload remains byte-for-byte unchanged.

Example on the assigned Apple Silicon test host:

```sh
python3 run_poc.py --workspace /Users/m1/builds/hanlin-linux-candidate-0802-ff770f81/native --phase all --candidate-spec candidate-0802.json --rootfs-archive /path/to/verified/alpine-minirootfs-3.25.0-aarch64.tar.gz
```

Use the coordinator-assigned new workspace, resource preflight, and private
caches. The candidate path always uses two compiler jobs. `--dry-run` performs
local input checks and prints its plan without networking, writing, compiling,
or executing. Candidate use with soak or the other phases is rejected; the
existing soak/benchmark identity strings remain baseline-specific.

Before building, the test verifies the exact current tag and producer refs,
public asset digests/sizes, immutable package-manifest hash, and complete
downloaded archive hashes. Before native execution, it checks the actual clean
SwiftPM checkout revision and manifest, Package.resolved, and every extracted
framework regular file and symlink against the verified archives. It checks
public ref/asset identity again before and after the native run. A change or
unavailable required identity stops the attempt and preserves its receipts;
there is no automatic retry, fallback engine, or acceptance reuse.

The twelve canonical all-phase rows must pass, including JIT disabled/unprepared,
root installation, native boot, eight-process readiness barrier, combined PTY
output and exit 7, Unicode files, controlled host-mount boundaries, guest-only
loopback, cancellation, suspend/resume, and shutdown. The unchanged configuration
uses the new release's default `blocksDevicePairing=false`; this does not test
the new optional inspector's behavior. A full producer rebuild, source advisory
clearance, physical-device testing, product integration, and distribution gates
remain separate.

The selected `0802` revision, producer and archive hashes are committed in the
candidate specification. Its original source/artifact audit is commit
`6108bf8adbdd030ac03143681a52aa0cd39f8d2e`. All prior native R5, simulator, soak,
and source-CI receipts remain bound to their original `0801` inputs.
