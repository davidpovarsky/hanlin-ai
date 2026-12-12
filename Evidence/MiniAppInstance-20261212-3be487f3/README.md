# Owner-backed MiniApp factory and instance source composition

This change applies the original four-file factory delta from fec268dad45fee37b28c07a69240bbc1c8afcea1 to the exact PR60 source at 7004ca0c7cc46d337a7f3c315101ed1b7a57e3ca, then the original five-file instance proposal. The provider is the sole overlap. All eight postimages match the supplied original source; no competing factory or conflict-specific production code is introduced.

The configured owner retains the catalog, store, service configuration, durable queue and foreground continuation. Each child retains independent presentation and callbacks. The optional instance path carries the original native reference and operation identity, preserves returned native outcomes across late cancellation or retirement, and requires a registered compiled provider to explicitly adopt the interface. Unsupported scripted snapshot/input-drain behavior remains unavailable.

## Verification

Root independently applied and reversed all 44 combined hunks against complete current source. Independent peer 561d72a05c1125e8888fe56639cc813f87b3c896 verifies the nine original stages, all full postimages, current tree membership, unchanged capability/schema/expectedAction handling, deliveryID/ACK paths and all 13 old factory tests.

There are 10 added original factory test methods and 6 instance test methods (one conditional on SwiftUI). These are declarations; compilation and runtime are NOT_RUN at this source checkpoint. No old result is assigned to the new candidate.

## Existing focused acceptance route

Workflow 360824688, unchanged .github/workflows/validate-expo-runtime-spike.yml, accepts validation_scope=widget-package and package_test_filter=HanlinMiniAppInstancePortTests. It retains its mandatory nine Node callbacks, public HanlinPlatform dependencies and 30-minute job ceiling. The actual six Core method identities, toolchain and results must be checked after dispatch against the published candidate. It does not validate the app-host factory, native editor persistence, registered-app adoption or physical UI.

The original factory-ten app-host route requires both private TaskVisualizationKit and iTorahShortcutsKit dependencies. The existing proposed helper supports one selected target per job; its present source does not establish simultaneous access to both. Permissions are not changed by this commit.

## Remaining integration

The original Editor adapter and TextStudio adoption remain under their existing owners. Scripted state replacement/input drain, document commit/reopen/export behavior and real Shortcuts/Share/Snippet acceptance remain separate open obligations. Main/f91 composition is not performed here. iTorahShortcutsKit remains independent; no SDK or package dependency is added by this source overlay.
