# Root-owned execution of the unchanged 0804 Simulator fixture

`dispatch.py` is the concrete, opt-in controller for the staging plan in `specification.json`. Root is the sole dispatcher. This source freeze has not resolved a dependency, applied a sandbox, built a target, created or booted a Simulator, invoked XCTest, or checked a new signature. No behavioural control has been executed; source qualification is limited to syntax parsing, retained-input comparison and local Apple usage/manual reads. Independent source review and separate root authorization must precede the single operation.

The original XCTest and baseline manifest/lock remain byte-identical. The new consumer manifest pins the official `12384d711b95fce50da5ec43acba78e3be45c0b6` package. The controller imports the existing immutable POC launcher and owned-process/resource watchdog; it does not introduce another runtime, resolver, queue, producer or package manager.

## Source and dependency custody

The required command is recorded in `dispatch-specification.json`. Root supplies the actual frozen controller commit, exact specification and new `/Users/m1/builds/hanlin-linux-sim-0804-ff770f81` directory with `--execute`. The controller checks nine consumed source files against both the specification and that Git revision. A docs-only HEAD may be newer, but the consumed bytes must still match the supplied frozen revision.

The donor is read-only. The controller copies the two archive-cache entries and one bounded bare Git repository into the new private cache, checking copied bytes. It rejects links, external object alternates and live lock files in that repository. It never copies a donor checkout, `workspace-state.json`, consumer lock or originHash. The original resolver must produce new `SourcePackages` and `Package.resolved` outputs. Their sole dependency, exact commit, original upstream manifest, private checkout object/origin paths, declared archive checksums and the two actual iOS Simulator binary slices are validated before testing and again afterward. Fixed staged consumer/test/rootfs/profile bytes and the original copied inputs are checked at closeout.

## Resolver network restriction and its limits

The original Xcode resolver is prefixed with `/usr/bin/sandbox-exec` using the frozen `resolver-network-denied.sb` profile. The profile allows normal operations but denies `network*` to that process and inherited descendants and denies writes to the donor and historical Simulator workspace. Apple’s installed manual documents child inheritance and marks this tool deprecated. The usage result and manual text are retained with this source freeze.

This is an OS restriction on the resolver process tree. It is not a claim about pre-existing XPC/system services, later XCTest/guest network confinement, or a proven successful nested SwiftPM sandbox invocation. The command has not been applied. A missing/refused profile, nested-sandbox incompatibility, cache miss or resolver failure stops the operation before Simulator creation. There is no unsandboxed retry or new download fallback. The specification records the exact repository/commit and two artifact URLs that would require a separately reviewed authorization if an alternative ever became necessary; the controller does not implement that alternative.

The resolver now explicitly uses the same owned `DerivedData` as the test, closing the omission in the original preparation argv. The real HOME is preserved. Cache/temp directories are private, and Git’s no-system/no-global settings are child environment values; there are no global configuration writes or proxy settings. Incidental authentication/signing variables are not inherited.

## One operation and cleanup

The active deadline is 600 seconds with up to 45 seconds for cleanup inside a 650-second campaign. The bounds remain resolver 120 seconds, owned-device readiness 120 seconds, test command 300 seconds, unchanged XCTest allowance 90 seconds and two compiler jobs. Admission requires the actual 2 GiB workspace plus 2 GiB device estimate and 6 GiB reserve. The unchanged shared guard monitors the owned command ancestry, 4 GiB RSS, workspace storage, host reserve and memory pressure. A supplemental callback samples only the new Simulator’s allocated storage. CPU/load values are observations, not admission gates. Simulator daemon RSS is not represented as fully attributable to the command process group; host pressure covers shared-resource risk.

Only one newly created unique Simulator is eligible. Its name, exact runtime/device type, returned UDID, absence from the prior device set and current state must match. The original `simctl bootstatus <owned UDID> -b` operation performs the only boot/readiness attempt. There is no target fallback, reboot, erase or deletion. Cleanup can recover the exact unique absent-before name after a partially failed create, then shut down only that device and verify its state. The existing guard cleans and rechecks actual owned process identities; any incomplete cleanup prevents a passing outcome.

The single original test result must contain one Passed XCTest on that new UDID, the corresponding current attachment, all 11 expected rows, the original exit-7/file/boundary/cancellation outcomes and unexpanded acceptance flags. The exact test binary, generated lock, actual consumed slices, Simulator platform and code-sign display/verification are retained. First failure remains terminal with its raw logs/xcresult where present; late input observations are distinct from a missing historical success-path receipt.

Even a future pass provides only standalone original0804 iOS Simulator evidence. Physical-device, product, G0, full G1, security and distribution acceptance remain false.
