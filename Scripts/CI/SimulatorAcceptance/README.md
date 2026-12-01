# Simulator acceptance and TestFlight gate

This versioned gate requires the actual `AI_Hanlin` Release application and
`AI_HLYUITests`, iPhone and iPad on actual iOS/iPadOS 27, English and Hebrew,
asserted post-interaction results, raw xcresults and screenshots. A source review,
component package, generic renderer, command exit or authored test is insufficient.

PRO-01 owns the original UI test and fixture source. PRO-03 owns
`docs/qa/simulator27/coverage.json`, this runner, the acceptance policy and
existing workflow wiring.
Missing cases, skipped cases, gaps, unknown devices, bad provenance or changed
inputs block release. Hebrew requires RTL coverage; English validates its LTR
cohort. The reviewed fifteen methods map to twenty-eight device/locale obligations.
Their actual execution and visual review remain required. Planning them with
`--allow-incomplete-coverage` never makes their evidence release-eligible.

The application acceptance fixture reseeds/deletes its local model data on every
launch. `run_app.py` creates each disposable simulator, rejects any ID present in
the original inventory, boots it, and rejects an existing application data
container **before** fixture-enabled tests execute. It never erases another
simulator or uses a personal device. This fixture cannot establish relaunch
persistence. Runtime, model, API and signed physical iPad obligations remain
separate from these local UI journeys.

The fresh TestFlight path freezes candidate Git/coverage inputs before release
work, runs UI before archive, and verifies the same prepared dependency/resource
inputs and signed IPA identity before upload. The artifact binds original source,
build number, IPA hash, complete UI plan/results, toolchain/runtime/locale, raw
dependencies and original upload run. Upload readback adds the actual App Store
Connect app/build IDs. Raw UI evidence is retained even when blocked or failed.

Existing-build distribution downloads a unique original UI artifact through
authenticated GitHub APIs, checks its ZIP digest, original successful approved
release workflow/repository/source, exact source tree and assertion/fixture
blobs, versioned contract, raw results, transitive/resource inventory, build/IPA
binding and App Store Connect IDs. The audience helper must select that exact
build ID before it can assign groups. It does not pretend that today's checkout
is the uploaded build's source. No cross-build or cross-source UI reuse is
permitted. A missing historical proof blocks distribution.

`run_parity.sh` is a separate buildable-target UI observation. Its disposable
application mounts the **whole existing** Swift Parity Mini App package with
real canonical private storage, broker and URLSession. Its tests exercise real
save/reload/relaunch behavior. It never enables the destructive application
fixture. Its scope is `compiled-swift-parity-miniapp-ui-only`; that result is
explicitly rejected by the comprehensive app release gate. It does not prove the
AI app, live provider, NativeScript/Expo, transport or physical hardware.

XCUITest is the interaction runner. The installed simulator-toolkit skill at
revision `86fb9ba90a438bd2ee7ab640165bd77da396d941` informs safe per-run simulator
lifecycle and evidence capture. Maestro and private Duo helpers are not used.
Locale uses Apple's documented test-runner environment prefix:
[Apple environment variables](https://developer.apple.com/documentation/xcode/environment-variable-reference).
Artifact origin/digest checks use the
[GitHub artifact API](https://docs.github.com/en/rest/actions/artifacts).

Portable checks are `python -m unittest discover -s Scripts/CI/SimulatorAcceptance`
and the scoped `test_verify_testflight_build.py` suite. Their records are synthetic
validator/transport fixtures, never application UI execution or release approval.

## Managed production application execution

On the shared Mac, use the existing storage manager for the complete original
runner. First freeze the exact candidate and complete coverage plan using the
original gate. Supply a unique evidence directory and the centrally reserved
build number. For example, after recording the actual measured disk need and
margin in the queue:

```sh
BUILD_NUMBER=149202 UI_ACCEPTANCE_EVIDENCE=/absolute/owned/evidence \
python3 Scripts/CI/SimulatorAcceptance/run_app.py \
  --managed-storage /Users/m1/.local/bin/mac-storage \
  --managed-profile xcode27-ios27-production-ui-release \
  --managed-need-gib "$measured_incremental_gib" \
  --managed-margin-gib "$measured_margin_gib"
```

The manager's original plan owns all three cache locations. Do not combine this
mode with caller-supplied DerivedData, SourcePackages or package-cache paths.
Every Xcode settings, build and test call uses the original manager's workspace
lock and measured resource admission. The runner checks the exact plan prefix
returned by each invocation. The dedicated production profile keeps the original
Release application separate from regression products compiled with
`HANLIN_TESTING` or enabled testability.

The production invocation reuses the canonical eight importer compatibility
settings and verifies effective settings from Xcode. It does not override the
application's Swift compilation conditions. Source SHA, root manifest, unified
receipt, Config hash and prepared native/runtime resources are bound before
execution and compared afterward. Config values and configured credentials are
not included in the public settings receipt.

Each device/locale cohort records actual Simulator H.264 video after observing
the recorder's startup confirmation. Video hashes, timestamps and stderr are
retained alongside case-associated screenshots and xcresults. A recording is
labelled `CAPTURED_REQUIRES_VISUAL_REVIEW`; capture never establishes a visual
acceptance pass. Missing or invalid recordings block release.

Original build/test deadlines remain 1,800/900 seconds. Each bounded subprocess
owns a process group; a timeout terminates that group and retains an explicit
timeout receipt and raw output. A killed manager may not have recorded its
normal final lease status. The queue owner must reconcile the actual owned
processes and lease before another run; a timeout is never a success or an
automatic permission to retire a cache. This runner does not modify the coverage
contract, reduce required cases or establish physical-device acceptance.
