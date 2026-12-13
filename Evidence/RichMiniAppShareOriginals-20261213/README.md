# Original rich MiniApp Share source composition

This proposal composes the existing Hanlin rich presentation, Share and invocation implementations on PR68, rather than introducing a parallel renderer, runtime, registry or result store.

## What changes

The 65 operative source paths contain 35 modifications and 30 additions. The original Share request file and ingress use the existing installed MiniApp/action identities and invocation UUID. The extension uses the original rich renderer, explicit user confirmation/cancellation and existing durable invocation outcome storage. Get/Wait/Cancel select an exact invocation; no latest-request selector or implicit main-app launch is introduced.

The composed form bridge carries current values and commit acknowledgment before validation and completion, retains editable drafts after rejection, and keeps lifecycle/currentness checks that reject stale callbacks. Original package and product-source declarations expose the existing schema facade and optional Share UI. Bounded native JSON decoding is added as an explicit overload while the legacy overload retains its original unbounded policy.

Original fixtures are included alongside their source prerequisites. The additional 13-path packet preserves all 39 existing methods and adds 117 declarations, for 156 declared methods in that packet. These are source counts, not executed checks. Original public-intent fixtures require a genuinely unconfigured package host; the storage permission fixture requires an ordinary non-root Apple process. Mounted UIKit and initialized AppGroup fixtures have distinct original host requirements.

The localization composition is sequential: a52f7987 → reviewed93790f7 →9de4adaf. All 1,502 original catalog entries and the two earlier added entries remain exact; 31 further original donor translations result in 1,535 entries. The projector preserves 125 existing keys and adds 34 original keys, for 159 selected keys. Existing English, Hebrew and Simplified Chinese translations are reused.

## Source and review evidence

Receiver: e46f792c95dd76c03a966c54d1fa1b260ccc0b1f, tree 7a2dffaefc515be1a75c62b66ddc1f271cdc754c. Original implementation donor: 48f747530cf03290b1a72fce9a4b0ecbbb940050, with the separately attributed b41 lifecycle companions.

COMPOSITION-51.json supplies the first 51 paths. Share13/MAP.json adds 13 disjoint paths. ProjectorLocale2/SOURCE.json adds the projector change and updates the already composed catalog. SOURCE-OVERLAY-65.json is the exact ordered final membership. Each original packet retains its source receipt, inverses/patches and attributed peer; the51 map itself is data-only and provides no additional semantic verdict.

Root fetched and hashed every distinct operative before/after body, joined all receiving preimages or absences, reconstructed the complete receiving tree, and verified every unaffected leaf. The computed source-only tree is 1aaf6a7ec208d7ab982cf4d1326b04ca7462a145 with 22,912 leaves; 22,847 old leaves stay exact. The complete source inverse reproduces 7a2dffaefc515be1a75c62b66ddc1f271cdc754c. This tree identity excludes this evidence directory and is not the final commit tree.

The sole independent Share13 peer is 1e650a92b7ab30490c1b9ed7bfc1c19e24f1c81a; the projector/localization peer is 6d1173530f053c6969c27b32930daf330e0469bf. Both found no source correction and explicitly leave compilation, generation, host execution and receiving adoption unqualified. The original frozen 51 packet peers remain individually attributed.

Root actually parsed four changed Python files with Python 3.12.3 and checked the changed native-runtime.mjs with Node 24.22.0. STATIC-SYNTAX.json records these five parse-only successes. No Swift or JSX compilation is credited.

## Remaining integration and acceptance

Main/SQC's application publisher HanlinScriptingPlatform.swift is excluded pending its exact owner handoff. Core M8, the Main app scene/share coordinator, ordinary HanlinShareViewController and MiniApps app startup remain byte-exact. The separate PR69 action-registry cancellation proposal is not silently imported.

The original AppIntents resource, OpenUI bundle, root manifest and Xcode project producers have not run on this composition. Their existing generated outputs remain unchanged and may be stale for this new source. ORIGINAL-GENERATION-RECIPE.json and PROJECTOR-WRITER-SCOPE.json identify the original producer order, input/output ownership and prerequisites. The current GCP Python/Node environment has no qualified Swift compiler; this is a real blocker for the original SwiftPM-based manifest/project steps.

The four successful original audits in PR70 apply only to PR68 e46f, not to this new source composition. No prior compilation, fixture, simulator, Shortcut, Share, Snippet, physical-device, signing or TestFlight evidence transfers.

Next: receive the source-owner publisher disposition, execute the independent original portable producers on an isolated exact source root, run the original manifest/project generation on a qualified Apple/Swift venue, refresh source authority with original audit producers, then execute the original meaningful package and host gates. The central Shortcuts→interactive MiniApp→exact result→next Shortcut action scenario remains NOT_RUN.
