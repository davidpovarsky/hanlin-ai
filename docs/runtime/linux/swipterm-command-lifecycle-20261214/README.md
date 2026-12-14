# Swipterm POC command reader cleanup

The original `command()` helper opened a terminal and started its output reader before calling `runtime.spawn`. A spawn error or cancellation of the later output-drain sleep left the helper before its normal terminal close and reader join.

The helper now catches those errors, calls the existing terminal `close()`, cancels and joins its own Swift reader Task, and rethrows the same error. The successful path, output, process result, command arguments, environment, terminal identity and existing 100 ms drain remain unchanged. No guest-kill policy, fallback, provider registration or launch mechanism is added.

Only this helper changes in the maintained `Sources/HanlinLinuxUpstreamPOC/main.swift`. Every other byte of that file is preserved. Historical compiled POC sources and receipts remain immutable.

## Actual focused result

On the verified Mac2 normal m1 user:

| Case | Original helper | Fixed helper |
| --- | --- | --- |
| Terminal creation failure | Pass; original error preserved, no spawn or reader | Pass |
| Spawn failure after reader entry | Fail: terminal not closed and reader not joined before return | Pass |
| Spawn cancellation after reader entry | Fail: terminal not closed and reader not joined before return | Pass |
| Cancellation during output-drain transition | Fail: terminal not closed and reader not joined before return | Pass |
| Successful output and nonzero exit 7 | Pass | Pass |

The original helper compiled successfully, then produced **3 failing cases and 2 passing controls**. Its fixture explicitly cleaned up the three retained readers after recording each failure. The corrected helper compiled and passed **5/5**, with no fixture cleanup needed. Both compiler and executable direct children were reaped. The candidate retained the original baseline input bytes.

The tests ran real Swift Tasks, cancellation, asynchronous output consumption and joins. The Swipterm runtime/terminal/process boundary is synthetic and prominently declared in the fixture. These results establish helper control flow only; they do not establish actual kernel, terminal-C-bridge, guest, device or Hanlin integration acceptance. No engine boot, Simulator, archive, signing or distribution occurred.

All raw compiler/run output, timestamps, source hashes, host identity and per-case results are in `verification.json`. Native workspaces retain the exact assembled sources and executable receipts.

## Reproduction

`Scripts/Runtime/linux-poc/prepare_command_lifecycle_fixture.py` only reads the exact maintained helpers and inserts them into the declared fixture. It refuses an existing output file and does not invoke a compiler or engine. For example, from the repository root:

```sh
python3 Scripts/Runtime/linux-poc/prepare_command_lifecycle_fixture.py --output /your-owned-new-path/command-fixture.swift
```

On a measured, owned Mac workspace, the receipt records the exact `swiftc -parse-as-library -swift-version 6` invocation with a private module cache. The resulting fixture binary runs the five cases above. No upstream binary or package download is required.

The pinned upstream terminal and cancellation source were inspected at `3ddefa0506f162e45c7191497f959726c9530334`; their exact blobs and the narrow source inference are recorded in the proof. The original `Package.swift` pin, Darwin/iSH supervisors, capacity contracts and all G0/G1/release gates are unchanged.
