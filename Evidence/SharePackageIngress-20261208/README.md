# Share and Open In package ingress

This seven-file source change restores the original package ingress and preview path from 8a5cf4f and 4b0184f, plus only the two-file generic ZIP correction from 33771f7. The unrelated twelve-commit branch tail was not merged. The isolated branch is based on 039c6292.

HanlinShareInboxStore remains the durable inbox authority. The existing verified file-copy helper, HanlinPackageCenter and ScriptingPackageImportView retain file ownership, full validation and installation decisions. A payload-free Darwin notification asks the active host to rescan the existing authenticated store. Removing that wake addition restores the entire newer Share controller, including committed-batch handling, cancellation and terminal behavior. Ordinary documents retain QuickLook. No replacement parser, store, queue or runtime was added.

## Localization and import correction

Three alert keys use the existing HanlinLocalization catalog in English, Hebrew and Simplified Chinese. Removing them reconstructs the original catalog bytes and all 1,462 prior entries; the current count is 1,465. Six call-site changes use the existing localization bundle. The original 101-key AppIntents table is unchanged.

Independent review found that the MiniApps target links HanlinLocalization but does not compile the other application's exported-import files. The final successor adds only an explicit import to HanlinMiniAppsApp.swift. Removing that line restores cut02 exactly. No package or project dependency changed.

## Complete evidence

Source02 preserves all 46 predecessor payloads and its manifest. Successor03 preserves the six changed or new payloads and the final manifest. SUCCESSOR03-CUSTODY.json maps every one of the 48 final logical rows to its actual file: 42 reuse byte-identical Source02 evidence and six use successor files. The complete frozen03 snapshot also remains at the durable GCP path recorded in that receipt.

The historical SOURCE-PROOF.json covers cut01; localization02/SOURCE-PROOF.json covers cut02; IMPORT-FIX.json and CURRENT-SOURCE-BINDING.json establish the final seven-file cut. These scopes are not conflated. Peer/ contains the complete independent review and its source, API, project-membership and import-correction evidence.

## Actual validation and remaining gates

The original localization generator write and check passed. The unchanged installer class was attempted on GCP: two methods produced four ERROR events, beginning with missing Swift and followed by an initially absent sparse rollback module. The raw failure is retained. The rollback source was materialized byte-exact afterward, without retry or compiler installation. The import-only correction changes no generator or fixture input.

All eight original Share/ingress Swift methods, UIKit/AppGroup/Open In/Share Sheet behavior and locale/RTL presentation remain NOT_RUN for this source. The historical four-pass ingress owner comment and earlier two-pass Mac installer receipt do not qualify the current cut.

FutureMacFixture is an inert seven-input packet for the original Mac installer fixture: only the canonical catalog changed; the other six inputs match its historical accepted cohort. All staging/test/native grants remain false and current ledger, capacity and namespace observations remain null. That fixture does not cover the eight Share methods. The separate unchanged original executor successor and source peer are recorded in the durable handoff, with no Mac action by this source branch.

Root owns integration and PR47. The original reachability producer must refresh its four existing source references after integration; the source-inventory input set is unaffected. No capability or native acceptance is promoted. Exact archived patch context and one raw failed-unittest line retain their historical trailing spaces; the seven product paths pass diff --check. No ignore, hook or audit rule was changed.
