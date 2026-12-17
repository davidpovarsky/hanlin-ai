# Simulator acceptance and TestFlight gate

This versioned gate requires the actual `AI_Hanlin` Release application and
`AI_HLYUITests`, iPhone and iPad on actual iOS/iPadOS 27, English and Hebrew,
asserted post-interaction results, raw xcresults and screenshots. A source review,
component package, generic renderer, command exit or authored test is insufficient.

For the 149202 hotfix follow the [current product acceptance instructions](../../../docs/qa/simulator27/ACCEPTANCE.md#p0-product-checks)
alongside this automated contract. Check current PRO-01/02/03 assignments before
editing fixtures or runner policy. Distribute independent runs across both Macs
with isolated devices and writable caches. Preserve one owner per run and one
upload of the integrated candidate.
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
BUILD_NUMBER="${reserved_build_number:?Set the verified unused build number}" UI_ACCEPTANCE_EVIDENCE=/absolute/owned/evidence \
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

Build calls have a 1,800-second deadline and utility calls have 120 seconds.
Simulator test calls start at 1,200 seconds for cohorts with up to nine
explicit selectors and add 120 seconds for each additional selector. The
nine-case baseline took 842.94 seconds before its Stop journey could complete.
Newer cohorts have up to thirteen selectors, including larger Dynamic Type
and window-resize journeys. This process budget leaves the original
assertions and selectors in place. When all selected tests have already reported a
result and Xcode reports the exact result bundle at the deadline, the same process
has up to 20 seconds to close that bundle and return its actual status. Each bounded
subprocess owns a process group; a timeout terminates that group and retains an explicit
timeout receipt and raw output. A killed manager may not have recorded its
normal final lease status. The queue owner must reconcile the actual owned
processes and lease before another run; a timeout is never a success or an
automatic permission to retire a cache. This runner does not modify the coverage
contract, reduce required cases or establish physical-device acceptance.

## Scaleway execution with genuine original Actions provenance

The registered `build-ios26-unsigned-ipa.yml` workflow has one explicit
`target_validation_group=scaleway_release_ingest`, `testflight_upload=true`
mode. It verifies existing Scaleway evidence on Ubuntu. Its original hosted
Apple release call and every other build/test mode are excluded. All other
dispatch options must retain false/empty defaults; `runtime_publish_release`
may retain its inert default because its planner is excluded. No dispatch
input is added or repurposed. The verification job waits within the original
120-minute release window, has a 150-minute overall job limit, and cannot cancel
another release attempt automatically.

The final source **must contain this implementation before production UI is
frozen**. A prior regression or production packet remains bound to its literal
commit. Do not relabel its source after a CI-only change. The Mac retains sole
ownership of production UI, archive/export, original signed-payload checks,
Apple validation/upload and actual ASC processing/readback. Ubuntu never runs
Xcode or signs an application.

### Source-controlled native entry points

Run from the clean, prepared, exact committed source checkout. Use absolute
owned paths and the centrally reserved build. The existing Apple identity,
profiles, key placement and private ASC environment must already be usable.
These commands do not configure a keychain, install/copy credentials, create a
GitHub login, fetch an ASC key, or grant tester access.

After the complete original production UI and actual archive/export:

```sh
python3 Scripts/CI/SimulatorAcceptance/scaleway_release.py native-verify \
  --source-sha "$FROZEN_SOURCE_SHA" --build-number "$RESERVED_BUILD" \
  --ipa "$EXPORTED_IPA" --ui-evidence "$UI_EVIDENCE" \
  --build-dir "$OWNED_RELEASE_BUILD" --verify-dir "$FRESH_IPA_VERIFICATION" \
  --team-id "$EXISTING_APPLE_TEAM" --output "$FRESH_SIGNED_PACKET"
```

An actual existing runtime artifact run may be recorded with
`--runtime-artifact-run-id`. An absent artifact run remains empty; it is never
invented. `verify_signed_release.sh` contains the complete original workflow
validation block in the original order. Its only adaptations are an explicit
fresh extraction directory and an explicit source SHA checked against Git HEAD.
Hosted Actions passes its genuine SHA. Local execution never fabricates
`GITHUB_SHA`, `GITHUB_RUN_ID`, or `GITHUB_ACTIONS`.

The signed packet contains seven files: the source/IPA/prepared-input receipt,
sanitized native facts, actual process record, and the original/copy stdout and
stderr logs. Actual decoded profile payloads and full signed-entitlement plists
stay in the private owned build directory. The receiver rejects unexpected
packet members. Native `codesign`, `security cms`, `lipo`, UUID, localization,
resource, privacy and entitlement checks remain mandatory. A decoder or signing
failure must be repaired at its actual cause, never changed into a PASS receipt.

### Exact draft asset admission

The existing authenticated repository operator stages one unpublished draft:
`hanlin-scaleway-release-<full-source-SHA>`, with `target_commitish` equal to that
full SHA. Its author, asset uploader and original dispatch actor must be the
same verified GitHub user. Stage the complete pre-upload UI ZIP, actual signed
IPA and signed packet ZIP. ZIP paths start directly at their evidence root.
Every asset reference contains exactly `id`, `name`, `size`, `digest`, copied
from live GitHub metadata; IDs are positive integers and digest is the actual
authenticated `sha256:...` field. Do not substitute URLs, release labels,
caller-created checksums or branch names for that metadata.

Construct the final request **after** uploading those three assets, using
`--asset-refs` JSON keyed by `ui`, `ipa`, `signed`, and `--asset-files` JSON with
the same keys mapped to exact local files:

```sh
python3 Scripts/CI/SimulatorAcceptance/scaleway_release.py request \
  --source-sha "$FROZEN_SOURCE_SHA" --build-number "$RESERVED_BUILD" \
  --asset-refs "$LIVE_ASSET_REFS" --asset-files "$TRANSFERRED_FILES" \
  --output "$FRESH_REQUEST_JSON"
```

The constructor compares every local file against its uploaded size and digest;
the receiving job independently authenticates those descriptors against the
same draft and numerical asset IDs. Upload this file with the exact asset name
`request.json` **before** dispatch. Then dispatch the registered wrapper at the
immutable source ref with just the two mode inputs above. Keep the actual API
response and re-read the real run ID/attempt/head; never derive or invent a run
ID. The verifier uses read-only GitHub APIs. Its job-scoped `contents: write`
permission is required for unpublished draft visibility, not for publishing or
altering assets; the operator's established authenticated route owns transfers.

Admission runs the unmodified full original `gate.verify`, recomputes source
tree/assertion/fixture closure, hashes every UI member, opens the actual IPA,
checks all five bundle identities/build numbers, privacy/translation placement,
embedded framework metadata, source-bound runtime bytes, and the actual native
validator's raw execution/IPA receipt. It rejects already-bound upload proof,
stale/mismatched source, missing raw evidence, or an already-retained original
UI artifact for this build. Portable checks do not claim to execute Apple's
signature verifier; the source-controlled Mac command supplies that actual
execution bound to the exact IPA bytes.

### Real run admission on the Mac

The job publishes the immutable artifact
`Hanlin-Scaleway-Admission-<run-ID>-<attempt>` containing only `admission.json`.
The existing authenticated Windows operator downloads its actual ZIP using its
numerical artifact ID and transfers the unchanged ZIP to the Mac through the
pinned transport. The public repository exposes run/artifact **metadata** over
HTTPS; the Mac authenticates the ZIP's complete SHA256 and origin against that
live metadata without a GitHub token. Binary download remains authenticated on
the existing Windows route. If the repository becomes private, metadata access
fails closed; this is not permission to copy credentials onto the Mac.

After root's actual release admission and fresh ASC build-number check:

```sh
python3 Scripts/CI/SimulatorAcceptance/scaleway_release.py native-upload \
  --source-sha "$FROZEN_SOURCE_SHA" --ipa "$EXPORTED_IPA" \
  --ui-evidence "$UI_EVIDENCE" --signed-evidence "$SIGNED_PACKET" \
  --admission-zip "$ACTUAL_ACTIONS_ADMISSION_ZIP" \
  --admission-artifact-id "$ACTUAL_ARTIFACT_ID" \
  --run-id "$ACTUAL_RUN_ID" --run-attempt "$ACTUAL_RUN_ATTEMPT" \
  --asc-python "$EXISTING_ASC_VENV_PYTHON" --output "$FRESH_UPLOAD_PACKET"
```

The existing private `ASC_KEY_ID`, `ASC_ISSUER_ID` and `ASC_KEY_PATH` are required.
Original altool key lookup must already work; the helper does not copy a P8.
Optional `--audience-source <previous-build>` invokes the original read-only
audience verification, preserving its genuine relationship checks. The command
first authenticates the running original workflow/source/attempt and admission
artifact, then rechecks exact UI/IPA/signed proof. It calls the unchanged
`release_gate.seal` with the **real** run ID, the original `altool --validate-app`
and `--upload-app`, and the original ASC verifier with explicit checked source.
The ASC polling contract remains forty attempts at thirty-second intervals.
Actual child exit codes, times, sanitized argument records, raw process logs,
ASC readiness and the original `uploaded-build.json` are retained.
Each command owns its process session/group. At an actual deadline or
interruption, the original UI runner's bounded group cleanup terminates that
owned process and its descendants; this prevents an altool/Transporter upload
from continuing after an untracked direct-child timeout. The actual timeout,
termination and raw logs are retained even on failure. A timed-out or interrupted
process cannot satisfy signed verification or upload receipt acceptance.

### Final proof and successful original workflow

Stage the final UI ZIP and upload packet ZIP, then construct `final-manifest`
using asset maps keyed by `ui` and `upload`, and `--admission` pointing to the
actual admitted JSON. Upload the resulting file under exactly
`final-<run-ID>-<attempt>.json` to the same draft:

```sh
python3 Scripts/CI/SimulatorAcceptance/scaleway_release.py final-manifest \
  --source-sha "$FROZEN_SOURCE_SHA" --admission "$ACTUAL_ADMISSION_JSON" \
  --asset-refs "$LIVE_FINAL_ASSET_REFS" --asset-files "$FINAL_TRANSFER_FILES" \
  --output "$FRESH_FINAL_JSON"
```

The verifier requires every pre-admission UI byte unchanged, with exactly the
two original upload binding files added. It re-runs the same complete original
bound-payload checks used by `release_gate existing`, pins the actual IPA,
requires the same live run/attempt/request/admission, checks ordered real Apple
processes and raw logs, and binds actual ASC `VALID` plus an accepted internal
testing state to its app/build IDs. Only then is `Hanlin-App-UI-<build>` retained.
No receipt is a release success until the actual workflow finishes successfully.
Root finally invokes the original authenticated `release_gate existing` on
that unique successful approved run and artifact; its origin policy is intact.

Missing, failed, stale, changed or timed-out evidence remains blocked. A failure
after actual upload requires root's explicit source/ASC/resume review; do not
automatically upload again, substitute another run, or delete evidence to retry.
The portable protocol tests use clearly synthetic unsigned IPAs, API responses
and UI fixtures. They qualify rejection/binding behavior only, not production
UI, Apple signing, uploaded binaries, TestFlight processing or physical devices.

## Finite execution between complete cohorts

The original runner supports --cohorts-per-invocation 1 --fail-fast-cohorts.
It finishes the current complete device/locale cohort, recorder and shutdown
before exiting **2**, with PAUSED_BETWEEN_COHORTS. This is explicitly incomplete
coverage and never release approval. No process is detached or kept running.

Use the same source, frozen plan, prepared dependencies, actual products,
toolchain, managed profile, arguments and evidence path with --resume-cohorts
for the next finite invocation. The runner authenticates the previous raw
xcresult exports, screenshots, recording bytes and closed process receipts.
It hashes the actual compiled products and prepared inputs before continuing,
retains every original selector, and does not repeat the successful build or
earlier complete cohorts. A failed, interrupted, modified or still-live
invocation cannot be resumed. Prior raw evidence and boundaries are retained.

The final invocation still calls the unchanged original complete application
gate; all required cohorts and cases must pass. Each invocation still needs
fresh original resource admission and external ownership coordination.
Simulator disposal is a separate owned operation and is never performed by
this option. Actual visual review and all signed-release gates remain required.
