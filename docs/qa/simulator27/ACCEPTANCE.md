# iOS and iPadOS 27 application UI acceptance

For the 149202 hotfix, complete the [P0 product checks](#p0-product-checks) below **and** the existing simulator contract. The counts here describe the automated baseline only. Preserve previous results as history.

This source inventory selects fifteen actual original-app UI methods across four
iPhone/iPad and English/Hebrew cohorts. It preserves all three original
HanlinSimulatorAcceptanceUITests selectors. The matrix contains 28 independent
executions: iPhone-en 7, iPhone-he 6, iPad-en 8 and iPad-he 7. These are planned
obligations, not executed results.

## Original application and data boundary

Run the actual HanlinSimulatorAcceptance Release application and AI_HLYUITests
on freshly created, exclusively owned disposable iOS 27 simulators with no user
data or synced accounts. The original acceptance provider normally reseeds local
fixture storage. In opted-in Agent Runtime/Skills simulator builds, including
Release, a valid `HANLIN_PHASE2_STORE_ID` selects the original App container's
`Application Support/Phase2Acceptance/<UUID>/Chat.store` with CloudKit disabled;
an already populated Phase2 store is reused. The separate Native A2UI fixture
store retains priority when enabled. Presentation-preview and live-provider
opt-ins remain `DEBUG`/`HANLIN_TESTING`-only. This is simulator fixture isolation,
not a physical-device or production-backend isolation claim. Same-launch
route/draft assertions do not prove cold persistence or a live production backend.

The runner supplies HANLIN_SIM_ACCEPTANCE_LOCALE to the test bundle. Select only
the matching fixed-language method in each cohort; a skip never satisfies an
obligation. Observed SwiftUI, UIWindow and original native-editor traits establish
Dynamic Type, not the requested launch argument. The simulator-only opt-in probe
does not change traits, font, layout, editor state or focus and exports no draft
text.

## Source-backed coverage to execute

| Behavior | Actual original scenarios |
| --- | --- |
| Navigation | Existing English/Hebrew full-screen Settings/Library routes and repaired same-seeded-chat Settings roundtrip with complete draft equality |
| Keyboard and Dynamic Type | Locale-specific baseline/large actual category, font and line-height readback, real software keyboard, editor/launcher occlusion and complete long mixed-direction draft |
| Forms | Existing SkillEditor rules: empty/invalid values block Save; correct the same form, save, reopen original catalog item and compare all values in actual EN/HE |
| Gestures and transitions | Original native long-press Copy/Select and presentation/dismissal endpoints; actual per-cohort recording requires visual frame review |
| Error recovery | Original HTTP400 fail-once UI07, actual localized retry, removed stale error and unique assistant/user rows; the inherited selector name does not establish a separate Stop action |
| Rotation | Original English roundtrip retained plus measured portrait/landscape/portrait in both observed-category methods |
| Window behavior | Both-family actual full-screen bounds and original iPadOS Windowed Apps physical corner drags, actual width below/above 700, side geometry and wide-sidebar restoration |
| Hebrew direction | Original Hebrew panel/launcher assertions and actual right-edge compact iPad history; locale labels alone are insufficient |

The `coverage.json` file binds exact method identities, supported families/locales, complete
owner test sources and original fixture/witness files. No required contract tag,
original assertion, original timeout or original cohort was removed. Existing
compact-only drag tests are not relabelled as wide-iPad behavior. The DynamicType
journey is not a general long-conversation/performance test.

## Reproduce the December 4 regressions

* Open Skill Center from the sidebar Settings screen. Save a uniquely named
  test Skill, search within Skill Center, reopen it and compare every edited
  value. The underlying conversation search can remain in the accessibility
  tree. Delete only the owned fixture. Verify localized empty results. Compare
  the same preferred tool in import preview, detail, editor, runtime settings,
  picker and activity. Retain a screenshot of the actual artwork.
* On wide iPad, focus the map radius, enter 1500 and leave the number keyboard
  open. Capture the entire window. Check the last field, confirmation and bottom
  launcher against the keyboard including predictions. Save, reopen and compare
  the coordinates, radius and chip. A successful save can coexist with clipping.
* With enlarged text, tap inside the visible intersection of each scrolled row
  and the viewport below the fixed toolbar. Demand the intended destination.
  Enter the long draft in one burst. Wait for exact equality without retyping.
  On failure compare length-only editor delivery, binding and rendering traces.
* Read the original orientation from the device or mounted scene before changing
  it. Verify real window rotation, then restore the starting orientation. On iOS
  27 a visible keyboard can expose a single accessibility plane. Compare it with
  the UIKit keyboard end frame and inspect screenshots. Keep the exact typing,
  first responder, font growth and unobscured editor and launcher assertions.
* Check first model dispatch with diagnostics enabled. Record elapsed time from
  send through the first provider request and from terminal failure to Retry.
  Distinguish recorder startup stalls from schema rejection. For UI07 require
  one matching request before the localized manual retry, two after, one user
  row and one recovered answer. Test actual cancellation separately. Check
  speech playback, pause and resume after ordinary silent message rendering.
* Record the complete SHA beside every result. Keep failed attempts, timing,
  screenshots, recordings and xcresults. Rerun the combined product checks on
  the source selected for distribution. Never transfer a pass from another SHA.

## Execution and evidence

Check current Git, ownership and Heartbeat before scheduling. Coordinate existing
PRO-01/02/03 work. Assign one owner per run, device, mutable cache and worktree.
Use development-server for integration and both scaleway-mac and scaleway-mac-2
for independent Apple jobs as capacity permits. Reuse matching evidence. Keep
one owner for signing and upload. For the contracted suite use the managed production
profile documented in Scripts/CI/SimulatorAcceptance/README.md; regression
products compiled with HANLIN_TESTING are a separate qualification. Canonical
manifest/project membership must include the probe exactly once in AI_Hanlin,
while the synchronized UI target includes the actual test/helper files.

The original strict gate freezes the exact source/build identity, contract,
coverage and whole selected test/fixture source before execution. Require all 28
actual case results with raw xcresults, case-associated screenshots, device/OS,
toolchain, locale, build identity and unchanged prepared native/runtime inputs.
Retain failures, skips and unavailable evidence literally. Record actual H264
video for each cohort and review initial/intermediate/final frames before claiming
transition quality; CAPTURED_REQUIRES_VISUAL_REVIEW is not a visual pass.

The original unit/performance regressions, native tools/runtime, live models,
other applications/SDK consumers and physical-device obligations remain separate.
This source inventory, a successful build, or a component result does not close
those gates. Final archive/upload acceptance must bind the actual signed IPA,
same candidate/build, original complete UI seal and verified App Store Connect
build identity. Existing-build reuse requires the authentic original successful
workflow artifact and complete equivalence, not a newly labelled receipt.

## P0 product checks

Applies to the unified successor to 0.7.3 build 149202, including visual identity
(Asana 1220968704307165, updates 1221145191852678 and 1221145803415791).
The previous build at `024a5941e213e7992365a7a3ab6950be212b76f9` supplies
the upgrade fixture and defect references only. Refresh the integration branch
HEAD and compare the merged fixes with the previously accepted behavior before
running. These instructions record expectations. Every result starts unverified.

### How to record a result

- Record case, observed result, pass/fail/skipped/blocked, reason, owner and run ID,
  full Git SHA, source cleanliness, prepared dependencies, build, device or
  simulator, OS, locale, appearance, actual window dimensions and evidence paths.
  Distinguish intercepted transport, live provider, simulator and physical device.
- Exercise iPhone and iPad, Hebrew RTL and English LTR, light and dark, rotation,
  keyboard, narrow and wide layouts, real iPad Split View and resizing. Document
  which combinations were actually exercised. Include repeated transitions,
  fast scrolling and long histories. Check taps and content after each transition.
- Review screenshots of the actual integrated UI against the owner's numbered
  photos. Inspect frames during motion. A static endpoint cannot verify Zoom or
  a partial drag. Photo 6 illustrates behavior only. Retain Hanlin colors, native
  animations, gestures and Liquid Glass. Protect personal data and credentials.
- If hardware is absent, complete all feasible simulator cases and list exactly
  which physical checks remain unverified. Never mark a skipped case passed or
  erase an earlier failure when retrying.

### Cases to exercise on the integrated candidate

1. **Chat and tools.** Reproduce schema preparation with the original tool set,
   including apple_media progressIntervalSeconds and apple_photos compressionQuality.
   Compare the exact decimal values before and after provider projection. Exercise
   malformed inputs and denied permissions. Keep validation and every eligible
   tool enabled. The five failed attempts prepared 48 schemas but reached zero
   model rounds. Capture actual provider, rounds, tool calls and final replies.
   A different current catalog size is possible. Test real new and existing chats
   on at least two distinct providers, switch mid-conversation, verify a contextual
   follow-up, incremental streaming, supported reasoning display, tool plus Skill,
   consent, cancellation, retry and recovery without duplicate bubbles. Check
   citations open their sources, rich content renders and internal tool instructions
   stay out of normal transcript previews (photos 1, 7). Catalog refresh, replay
   and intercepted publication are separate checks.
   Run testLiveSwitchProviderKeepsConversation with the two isolated accounts.
   Record which provider is local. Verify both completed records in the same
   store, the first random code recalled without resending it in the second
   prompt, and disappearance of Stop. For testLiveSkillCalculationReply inspect
   both load_skill and quick_calculate receipts. Preserve stream and final frames
   separately. Check finalized quotation links after the response has ended.
   If dispatch stalls, capture the last preparation stage, process sample and
   persisted run before retrying. A pending answer or a correct number alone fails.
2. **Model picker.** Refresh the expanded OpenRouter catalog including pricing
   overrides. Select, tap outside, toggle again and use explicit close. Repeat with
   search, keyboard and resize. Only selection changes the model. Verify persistence,
   an intact draft, readable Hebrew badges and friendly names in the closed control.
3. **Routes and drawer (3, 5–8).** From recent chats tap Show All. Observe native
   matched Zoom into the existing full conversation library. Cancel and complete
   interactive Back. Open a regular chat directly and through the drawer. No stray
   Back control there. Real secondary and project routes return to their origins.
   Confirm independent drafts. Inspect all four corners and safe areas at rest,
   mid-drag, fully open, scrolling to both ends and resizing. The fixed Hanlin
   backdrop fills the window in both themes. Fail on white strips, scrolling
   background, clipped controls, overlapping chrome or stuck gestures.
   Run both physical strip taps in HanlinSidebarNavigationUITests. On a narrow
   phone (for example 402 points), run testNarrowHistoryStripInterceptsLauncherAndKeepsDraft.
   On a wider phone (for example 440 points), run
   testHistorySeparatesPinnedAndTodayWithoutDuplicatingChats with more than four
   points of the actual editor visible beside the drawer. Record measured frames.
   Each tap must only close history. Verify the unchanged draft, subsequent
   editing and the keyboard-to-dock spacing. Neither case substitutes for the other.
   Include the contiguous system prediction row in keyboard bounds when present.
   Verify the launcher stays a button-sized target after dismissing the keyboard.
   Check the same point opens the palette with the drawer closed. From the full
   library, open a chat and physically exercise History and Back after animation.
4. **Composer and forms (1, 2, 9, 10).** Type and scroll with the keyboard visible.
   Enter a draft to reveal Expand. Measure the original editor growing inline,
   type into it, collapse using the same control and verify the edited draft
   and attachment. Remove obsolete expectations for a separate editor sheet.
   Repeat in a compact window, at large text sizes and in a wide workspace.
   In the map form replace the selected radius, confirm and reopen. Compare the
   exact radius and coordinates with the saved values and inspect field clipping.
   Exercise short and long forms for tools, Skills, MCP, Apple native and MiniApps.
   One animated bubble fits available space, scrolls long content and keeps compact
   confirmation or autosave reachable. Reject technical descriptions, clipped
   actions and oversized controls. Attach several items. Verify icon, short name,
   selected action and meaningful localized values (e.g. Sefaria five results,
   Contacts search David, current-location weather three days). Tap to edit, reopen,
   remove one and send. Compare each summary with saved values and actual arguments.
   Check optional fields, dates, changed actions and removal. Preserve complete
   model-facing descriptions and omit raw IDs, ISO strings and unused defaults in UI.
5. **Skills, prompts and language (2, 7–10).** Persistent enabled Skills come first.
   Verify per-message choices are distinct and expire correctly. Insert a built-in
   prompt inside an existing mixed-direction draft at the caret, edit and send.
   Check surrounding text, cursor, exactly one payload occurrence and absence of
   any prompt attachment. Repeat with a user template in its original language.
   Inspect defaults, unknown-model fallback, titles, fields and menus for unintended
   Chinese or untranslated copy. Preserve user content.
6. **Bridge (1, 4, 5, 8).** Standalone Hanlin is an AI client. Any host button,
   blue link, status strip, host settings destination or automatic host installation
   fails, including after upgrade. Moving the link to Settings also fails. Verify
   both languages and client MCP access. Exercise an embedded SDK host separately,
   including Bridge availability, MCP Gateway, OAuth and allowed/denied operations.
   In a disposable store run testUI08ConversationalMCPLifecycleAndSecondTurnReuse.
   Confirm installation, discover the new tool within the same turn, verify its
   own consent, and check both actual echo results without reinstalling. Check
   deselection, uninstall, unrelated dormant selections and restricted profiles.
7. **Artifacts.** Verify empty state and a mixed library of actual files, documents,
   images, code and media. Open, preview, export, share, change version and reopen.
   Compare bytes/content, permissions and retained versions. Check run history
   separately. Reject chat rows, UUIDs and technical run entries as library items.
   On iPad scroll the native detail list below the preview. Execute Export and
   inspect the completed file receipt and its contents in each language.
8. **Unified icons.** For each tool, Skill, agent, MCP and MiniApp editor, change,
   reopen and reset appearance. Exercise independently colored and multicolor
   symbols, optional background, Files, Photos, HTTPS, app resources and package
   assets. Switch light/dark variants while loading. Verify automatic MCP and
   package artwork, personal overrides, reset, and isolation of same-named tools
   on two servers. Compare the same capability in picker, @ completion, lists,
   chips, settings, activity tree, relevant result cards and SDK consumers.
   Logos retain original colors. Check search cyan, calendar red, multicolor
   weather, memory purple, code green, distinct Contacts and licensed Sefaria art
   when available. Reject a generic wrench where specific artwork exists.
   Scroll rapidly, test warm cache and cold offline launch, missing or invalid
   images and unsupported URLs. Require responsive scrolling, a local fallback
   and no stale row image. Compare identity, schemas, consent and execution before
   and after visual edits, including old chats with no artwork metadata.
   Compare editor swatches against the saved card. For legacy SDK asset names
   check SDK artwork first and host artwork when absent. An explicitly scoped
   external package must stay isolated even when another bundle has the same name.
9. **In-place upgrade.** Use an owned disposable installation of 149202 with
   representative chats, drafts, selected model, preferences, user templates,
   attachments, artifacts, versions and permissions. Record a privacy-safe inventory.
   Install over it without erasure or fixture reseeding. Compare after launch,
   change a model and reopen cold. Verify the same records, values and access.
   Keep separate evidence for clean installs and migration.

Useful starting points include HanlinNativeCatalogPublicationTests,
HanlinCompactRoutingUITests, HanlinPost149201NavigationUITests,
HanlinMorphComposerUITests, HanlinEditablePromptUITests, HanlinArtifactLibraryUITests,
HanlinToolIdentityTests and AgentRuntimeConversationUITests. Inspect actual assertions
and fill uncovered behaviors with targeted runs. The automated inventory above
does not enforce these additional product checks by itself.

### Distribution decision

Keep distribution pending while required product behavior has failed or lacks
evidence. Report physical limitations explicitly under the owner's simulator
fallback. Preserve raw xcresults, redacted logs, screenshots and reviewed motion
evidence. Update Asana and Development Heartbeat at milestones using the existing
conversation and distinct run IDs. Retain local originals if encrypted Development
Archive storage or verification fails.

After acceptance, assign an unused build number, bind the tested source and
prepared inputs to the signed archive and IPA, and upload once. If source changes,
re-establish acceptance for the actual candidate. Verify the matching build directly
in App Store Connect has VALID processing, IN_BETA_TESTING and group בדיקה.
Record the build ID, TestFlight link, SHA and outstanding limitations. Uploaded,
processing and group availability are separate observations.
