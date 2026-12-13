# Native Hanlin Launcher Lab

The new HanlinChatPresentation product is part of the canonical HanlinPresentationSDK. Hosts keep their existing chat session, draft and stream owner. The product owns only native SwiftUI sheet/inspector presentation and Liquid Glass entry controls, with an optional native zoom transition.

Use a host-owned HanlinChatPresentationController, with a HanlinChatPresentationConfiguration specifying [.sheet], [.inspector], or both. Attach hanlinChatPresentation(controller:labels:transition:chat:) once to the host root. Supply the existing Hanlin conversation view in its content closure, with a session owned outside that closure. Place HanlinLauncher(style:controller:draft:labels:transition:onQuickSubmit:) in a ToolbarItem, overlay or safe area. The quick-submit closure routes directly to the host's existing send action. The switch control is hidden if the policy permits just one mode. The native inspector retains system appearance and adaptive behavior; clear glass is a sheet setting.

The example is an offline UI harness, not a provider integration: HanlinChatView, HanlinUserMessageBubble, HanlinAssistantMessageBubble, HanlinMarkdownView, HanlinMorphComposer, NativeMultilineTextEditor, and HanlinComposerDraft are actual HanlinChatUI components. The transcript and scripted stream are owned by the host and do not require a network or credentials. The three launcher styles, permitted modes, initial mode, RTL and optional zoom can be changed in the app.

Target iOS/iPadOS 27. The new presentation API is iOS-only; the independent policy model compiles on macOS for tests. For a full consumer app, use the normal SDK SwiftPM product graph rather than copying sources.


## 2026-11-25 device IPA evidence

The new presentation module and demo host were compiled for arm64-apple-ios27.0 on Scaleway Mac, Xcode 27 (27A266a). The demo linked authentic HanlinChatUI, HanlinPresentationKit, HanlinLocalization, HanlinRichUI and their dependency artifacts from the existing ca6310219ca104d5db44c7fbbb64766eb6d78c19 device archive. Shell, user/assistant bubble, Morph composer, draft and Markdown source blobs match the d2d47489dcd70ae3f40389758fe5d78278b66f3e base; NativeMultilineTextEditor and HanlinAnimatedDisclosure donor sources differ. This is not a complete rebuilt current SDK graph or provider integration. Unsigned IPA SHA256: 46957f961b6016c10901d9512492894fe3e946dcd42b851d0cc983e235204b7b. Size: 18175432 bytes. Archive integrity, binary target and Info.plist checked. Physical iPad interaction acceptance is pending. The project.yml below describes a normal source consumer for independent validation; that full package-graph path was not executed for this IPA.

## 1.0.1 — physical iPad feedback

Native toolbar launchers use the system's own automatic toolbar styling (no nested GlassButtonStyle). Floating capsule uses sparkle and title only; no outbound arrow. All three entry styles are absent while the conversation is open or transferring between native Sheet and Inspector. The header close button is the only conversation-close entry. The demo removes the entire native ToolbarItem or floating overlay while the controller's showsLauncher is false. Quick composer retains its local collapse button before the conversation opens; drafts remain host-owned. Optional native zoom is retained as an experiment; because entry controls are removed while open, the system can fall back to the normal dismissal transition. Native geometry and animation still require a physical iPad check.

Build 1.0.1 (2): the changed presentation module and demo host were freshly compiled and linked on the same Mac against the existing original chat SDK objects, as described above. IPA SHA256 28f99252c0e451ac604b7f36c6e4c8b11647e6b81beeacff6a4acbab338c9500; 18174367 bytes. Archive integrity, plist, arm64 and iOS 27 binary load command verified. No physical-device QA of the new visual fixes is claimed.

## 1.0.2 — native zoom source regression repair

Keep the original matchedTransitionSource and its native ToolbarItem/overlay mounted throughout the presentation. Conceal the launcher with opacity, disable hit testing and hide it from accessibility while the chat owns the presentation. Restore the visual destination during final zoom-sheet dismissal without making it interactive until closed. Do not change the native navigationTransition(.zoom), sheet/inspector presentation or the conversation UI. The host uses Apple's sharedBackgroundVisibility for the toolbar's own background and locks the launcher style until dismissal. Prior single-glass toolbar, arrow removal and hidden entry controls are retained. Device appearance, including actual native zoom motion, must be checked on iPad.

## 1.0.3 — system horizontal size class

Apple's inspector documentation explicitly describes a trailing column in regular horizontal size classes and an adaptive sheet in compact ones: https://developer.apple.com/documentation/swiftui/view/inspector(ispresented:content:) . Read the system trait from the presentation owner's @Environment(\\.horizontalSizeClass), not the sheet/inspector content or a pixel threshold. Only .regular permits Inspector; compact/unknown uses the existing Sheet and hides the switch. The same native dismissal handoff redirects an active or pending Inspector to Sheet. Restore the configured policy on regular width; keep an active Sheet for a dual-mode configuration, but restore Inspector for an inspector-only configuration. Session ownership, launcher source, native Zoom transition, sheet appearance and chat UI are unchanged. Physical iPad resize/appearance remains a device acceptance gate.


## Shared message interactions and focused native validation

The current host uses HanlinMessageActionBar, HanlinMessageActionMenu,
HanlinMessagePreviewPresenter, HanlinMessageSelectionView and
HanlinMessageMarkdownView from the same HanlinChatUI product used by Hanlin.
Clipboard, text selection and deletion are real local host actions. Services
not owned by this offline host have no menu entries. The production Hanlin
adapter supplies its existing speech, translation, saved knowledge, personal
save, retry and continuation services.

The native consumer directly links SwiftStreamingMarkdown because the public
message-rendering API includes its configuration and selection types. Its
revision matches the canonical Hanlin SDK and application lockfile; this keeps
the consumer on the same original rendering implementation.

The XcodeGen test target references the original SDK test source files in place;
it does not copy source or substitute a second implementation. It contains the
five new viewport/host-authority methods and the original launcher policy tests.
Previously accepted unchanged policy evidence may be reused; filter to the two
new suites when only the new interaction contract needs execution.

For an isolated native validation copy, first use the original manifest
generator's supported product selection. This narrows dependencies while keeping
canonical implementation paths. Do not overwrite a working integration
checkout's generated manifest merely to run this focused consumer.

```sh
python3 Scripts/SDK/generate_manifest.py --products HanlinChatPresentation HanlinPresentationKit HanlinChatUI
xcodegen generate --spec Examples/HanlinLauncherLab/project.yml
xcodebuild test \
  -project Examples/HanlinLauncherLab/HanlinLauncherLab.xcodeproj \
  -scheme HanlinLauncherLab \
  -destination "${HANLIN_SIM_DESTINATION:?Select an available iOS simulator}" \
  -derivedDataPath "${HANLIN_UI_DERIVED_DATA:?Use the assigned validation products directory}" \
  -only-testing:HanlinLauncherLabTests/HanlinMessagePreviewMetricsTests \
  -only-testing:HanlinLauncherLabTests/HanlinMessageActionTests \
  CODE_SIGNING_ALLOWED=NO
```

The focused native route passed on 2026-11-26 at source
730bbb6d70e8c9f136c5ee21437f78cc5b6e7bfb: five new interaction methods
executed, all passed, with no skips. The source consumer was rebuilt from the
canonical six-target product closure and exact original dependency pins.
The native evidence directory under
docs/agent-sdk/evidence/shared-chat-interactions-20261126 retains the
result bundle, exact test identities, raw logs and preceding failed attempts.
Full application UI, live providers and physical-device appearance remain
separate acceptance gates.

## 1.1.0 (6) — isolated Plugins presentation experiment

The default screen is now a native split-view chat using the original HanlinChatView,
HanlinMorphComposer, native editor and message components. The previous launcher
lab remains accessible from the sidebar. The plus panel is content-only;
Plugins and model controls are separate. The Plugins browser supports search,
component filters, package details, whole-plugin selection, precise component
selection, local catalog add/remove, dependencies and a sample MiniApp preview.
Native @ suggestions use the existing composer query parser. Selections are
draft-owned and snapshot into submitted local messages; they do not run tools.
All plugin metadata, connections, installations and results are explicitly local
fixtures; this is not the production Plugin runtime or registry. No provider,
Node, Python, NativeScript, Expo or credentials are needed. File/photo selection
shows local attachment names only; no file content is uploaded. The UI lab
remains separate from the production app, and the branch must not be merged
before design approval.

The selected products are HanlinChatPresentation, HanlinPresentationKit and
HanlinChatUI from the original SDK. Device export uses Xcode 27, arm64 iOS 27.
Build 6 is unsigned for user-managed signing; physical-device acceptance is
separate. The exact device-build and export evidence is tracked in Asana
1221195849791631.

## 1.1.1 (7) — Plugins inside the original morphing glass bubble

The chat picker is now an inline page of the original HanlinMorphComposer,
with the original measured viewport, back/close controls and morph animation.
The plus home contains a compact Plugins entry and content attachments.
The direct Plugins button opens the same inline page, not a modal sheet.
Search, category filters, package/component selection, nested plugin details,
dependency summaries and local MiniApp preview all stay in the bubble.
Selection chips and mention suggestions are inside the original input glass.
The separate Plugin Center in the sidebar remains for library management only.

## 1.2.0 (8) — original Hanlin tiles and dedicated Plugin Library

Restores the production morph capability-card grid with the public SDK's
HanlinMorphStyle metrics, typography and blue; removes nested glass from all
home tiles, inner editor controls and selection chips. The original outer
HanlinMorphComposer remains the only glass owner. The collapsed input has only
the editor and solid send/stop; selected-plugin editing appears conditionally.
The plus home has Camera, Photos and Files and a capability grid; tool/skill/
MiniApp/agent/workflow tiles are filtered routes into the single plugin picker.
Search/thinking/creation/model settings are inline local mode panels.
The standalone Plugin Library follows the owner-provided ChatGPT reference:
installed icon strip, editorial two-column sections on wide screens, bottom
search, add/manage and detail navigation. Installed, connected (simulated)
and selected states are separate. All catalog data and execution are local
fixtures; no actual provider or account connection. Camera uses the system
capture picker only on supported hardware and stores only a local attachment label.

## 1.2.1 (9) — iPad QA corrections

The build-8 iPad AX hierarchy proved the inline page opened correctly, but
the parent accessibility identifier propagated to the search field and
selection buttons. Keep container and child identities separate. The selected
chip row has the same explicit containment. Library uses exactly two columns
at regular horizontal size class and one in compact width.

## 1.3.0 (10) — draggable active-item drawer

The original OrganizerDock back-layer concept is adapted to the canonical
HanlinMorphComposer foreground. The active drawer owns no second editor or
runtime. Its automatic total height is at most min(160pt, 25% of the available
chat viewport); a continuous handle drag or explicit tap expands it, bounded
by 65% and the editor's reserved space. Content above the hard limit scrolls
inside the drawer. Manual height survives keyboard changes and action-page
navigation; clearing active items resets it. Empty drafts without active
settings have no drawer.

The action home has one Plugins hub, three original-style blue model tiles,
and a smaller parameter row. The composer has no separate settings/Plugins
button. The drawer uses original SDK capability and mode chips with exact
component configuration routing. Image/file rows follow the production
ChatViewBottom's 80pt rounded thumbnails and document capsules. Photos
and files are real local attachments in the lab, with image preview and
Quick Look. Tool/model settings are local demonstration state; no engines
or external accounts are invoked. The simulator-only -LabDrawerFixture
argument seeds sample media and active selections for automated QA.

## 1.3.1 (11) — original connected OrganizerDock layer host

Build 10 used a separate accessory card in a VStack and negative padding.
This was a source-level and visual regression. The original
`AI_HLY/Downstream/ChatInput/OrganizerDock/HanlinOrganizerDock.swift`
back/front ZStack and bounded frames are now extracted into
`HanlinChatUI/Composer/HanlinOrganizerDockLayers.swift`. Both the original
app dock and the native SDK Morph composer use that shared layer host.
In Morph the rear drawer extends behind the complete foreground row and
its material is in the same GlassEffectContainer and namespace as the
native launcher/input/panel. No independent drawer material is installed
by the lab; the lab supplies only its handle and measured accessory content.
Existing SDK callers have an optional default-nil drawer extension.
The experiment preserves the 160pt/25% automatic cap, continuous resizing,
65% maximum, attachment previews and exact capability editing.

## 1.3.2 (12) — independent foreground and rear glass

Build 11 shared a native GlassEffectContainer between the accessory drawer
and the input/launcher. The actual iPad screenshots proved the material
union erased the drawer and changed the original composer silhouette.
Restore the native foreground glass container (action panel, input and
launcher) as a stable subtree. The extracted original OrganizerDock
back/front host places a separate rear glass container behind it. The rear
material overlaps only the upper part of the original foreground, and ends
before the lower silhouette, so attaching/removing media or capabilities
does not reshape or displace the input or plus button. No new opaque card.
The drawer height/drag and original content routes remain unchanged.
SeparateDrawerUITests records empty/selected/collapsed/expanded screenshots
and checks rear overlap plus foreground frame invariance across states.

## 1.3.3 (13) — rear content compositing

Build 12 passed frame invariance tests, but actual simulator screenshots
exposed blurred drawer contents. The rear native glass effect is now applied
directly to the content-bearing view instead of a separate effect-bearing
background, while remaining isolated from the foreground GlassEffectContainer.
Visual review is a separate acceptance gate from geometry and interaction.

## 1.4.0 (14) — ML-231 response animation lab

The sidebar exposes **two independent** response animation choices. They are
persisted only in the local lab. SDK consumers can scope them with
`hanlinResponseMotion(HanlinResponseMotion(thinking: .dotOrb, streaming: .wordReveal))`.
The original defaults are unchanged. For a current response, pass the actual
activity title, phase, start date and state to `HanlinThinkingIndicator`; pass
`isStreaming: true` only for the live message to `HanlinMessageMarkdownView`.
Do not mark restored history as streaming. The nine original Canvas orb shapes
are ported from Tommy Purcell's MIT-licensed ML-231 commit
66f36378724c093793b7534e2c01aea272f5dc22; its notice is retained in the SDK.

The dedicated **Response Animation Lab** offers twenty deterministic local
fixtures: short Hebrew/English, mixed direction, long text, Markdown lists,
tables, code, math, Unicode, links, rapid bursts, slow deltas, long thinking,
nine activity phases, text/photos, image-only, empty response, cancellation,
completed history and arbitrary custom text. Controls include independent style
selection, character/word/burst chunking, interval, thinking duration, run,
pause/resume, stop, single-step, reset, dark/light, RTL, no-motion preset, orb
size/particles and repeatable bundled photo entrances with actual horizontal
scrolling. All inputs are local fixture data; the lab does not contact a model.

The native Markdown dependency is pinned on this experiment branch to the
isolated ML-231 motion branch. New appended words use the original 0.4-second
quintic curve, 0.075-second stagger, opacity and 9-point rise, with cached
blur-level blending. Native selection, document parsing, rich blocks and
canonical attributes remain authoritative. Links, wrapping/uncertain geometry,
attachments and large bursts retain safe native presentation; completed
history does not replay. Device appearance and performance remain acceptance
gates. The bundled photo cards are the selected upstream sample assets.

## 1.4.1 (15) — All fixtures inline in the actual main conversation

Removed the independent modal transcript and its stream task. The main
conversation exposes an inline fixture picker, Run, Pause/Resume, Stop,
Step and Reset. Its compact settings disclosure controls both independent
SDK motion options, timing, delta shape, appearance, orb size/phase/particles
and photo replay. Every fixture appends a real local user/assistant pair to
the same LabSession and renders through LabMessageRow, HanlinChatView and
the original composer; history, normal typed messages, plugins and
attachments remain part of the same conversation. A demo does not clear
the user's unsubmitted draft. No model call is made. Reset removes only the
most recent demo pair. The SDK indicator now accepts optional orb size and
particle density without changing its defaults. The UI tests assert the main
composer remains mounted and that the former modal navigation bar is absent.

## 1.4.2 (16) — body-aligned drawer and reversible morph experiment

Based on the already published response-motion lab revision f3679f1b.
This independent experiment preserves the existing content components.
The rear drawer uses the actual input-body width (excluding launcher and
gap), symmetric body insets, tucked underlap, and a masked rear seam.
The original foreground's glass remains independent until deliberate
expansion. A normal drag resizes the rear drawer; substantial further
upward travel interpolates drawer width/height and launcher rotation.
Releasing beyond the threshold hands off to the existing native Morph
action panel, on its Active items page using the same accessory content.
The active-page grip supports an interactive downward return, as well
as a tap and native close controls. No new runtime or attachment editor.
The threshold is a provisional lab design value, not a production policy.

## 1.4.3 (17) — continuous native glass morph

The active accessory surface no longer swaps the rear drawer for a measured
detail page at the end of a gesture. The SDK owns a single progress scalar,
one grip gesture and a stable content viewport. The native panel material
keeps its original glass ID and travels toward the plus in the original
GlassEffectContainer; the independently tucked rear material recedes.
The leading inset, height, native material approach, radius, grip, toolbar
reveal and launcher rotation derive from the same progress. Both gesture
commit endpoints preserve the surface/content identity. The gesture uses
unanimated direct changes and a non-bouncing smooth settle. Natural height
measurement is held during dragging and settling. Other action center pages
continue using the native measured panel.

## 1.4.4 (18) — frame-coherent native glass

Build 17's actual screenshot exposed a residual line from an opacity-zero
native glass shape. It also exposed that the content AX bounds end at
the editor while the rear material intentionally continues underneath.
The progress driver now animates one scalar and derives every geometry
value from the presentation sample. Inactive glass uses Glass.identity
rather than opacity alone. Simulator QA exposes the actual rear
material frame, independently of its content frame, and checks both.

## 1.4.5 (19) — non-interfering geometry diagnostics

The frame probe no longer creates a separate accessibility element covering
the drawer. Actual SwiftUI global frame measurements of the rear material,
editor and launcher are included in the existing grip's accessibility value
only for the simulator test launch argument. The original nested attachment
rails no longer inherit the collapsed vertical scroll-disable environment.

## 1.4.6 (20) — single visible drawer surface and native attachment thumbnails

Build 19's physical-device screenshot showed two glass outlines mid-drag
because independently sized rear/native material passes crossfaded.
Both hosts now use one geometry and exclusive material ownership. At the
transfer sample the rectangles match and the foreground merge distance is
zero; subsequent samples use the original native plus-open material
geometry. The inactive effect is identity, with no outline or shadow.
The grip and contents remain mounted. No new attachment/editor UI.
The active page is titled Attached files (Hebrew: קבצים שצורפו) whenever
media exists and Active capabilities when only capabilities exist.
Photos and document tiles share the original horizontal 80pt thumbnail rail.
Document previews/icons use QLThumbnailGenerator with iconMode and native
UIDocumentInteractionController icon fallback; fixed tile size and a bounded
UUID-keyed cache avoid reloading during the morph. Quick Look and removal
routes remain the same. Added mixed PDF/JavaScript fixture and file-only
keyboard scenario. All content is local in the SDK-only lab.

## 1.4.7 (21) — native action header and full-screen file previews

The drawer grip fades and contracts to zero at the native panel endpoint.
The title region supports reverse drag without an extra visible control.
The back arrow explicitly keeps the action center expanded and navigates
to the original home. Files use a fullScreenCover with the native
QLPreviewController inside UINavigationController and explicit Done.
IPA tiles read the actual declared bundled icon from a bounded archive
inspection using the existing pinned ZIPFoundation 0.9.19 dependency.
Only metadata and selected image entries are decoded; no archive
execution or full extraction. If no readable standalone icon is present,
a native archive glyph is used. Asset-catalog-only icons are not fabricated.
A simulator-only IPA fixture verifies extraction, native back routing,
absence of the old handle, and full-screen Quick Look dismissal.

## 1.4.8 (22) — remove settled grip and hidden toolbar identities

Build 21 confirmed real SideStore IPA icon extraction on macOS using the
exact parser, and the keyboard morph and skill tests passed. Two UI
assertions found settled zero-height controls still present in the AX
tree. Remove the grip and hidden toolbar entirely at their opposite
endpoints while keeping the gesture and animated intermediate content.

## Parallel streaming lab — builds 20–22 (synchronized source 905844e42)

## 1.4.6 (20) — original ML-231 SwiftUI word presentation

The optional ML-231 Original choice uses the upstream SwiftUI Flow layout and
direct per-word Text opacity, blur and y-offset, with its exact 0.4 s quintic
curve and 0.075 s stagger. Unlike the earlier raster approximation, it does
not call MotionLabWordLayer or animate native glyph foreground attributes.
The SDK owns the SwiftUI presentation; an optional live-paragraph callback
receives the existing parser's attributed prose. Uniform styled words use
the host font/color. Paragraph direction is determined from its content;
RTL uses explicit physical right-to-left placement in a single LTR coordinate
system. Links, attachments, mixed strong directions and nonuniform inline
styling retain the canonical native renderer rather than guessing a layout.
The ordinary Hanlin style is unchanged. Completed messages and document
selection use the canonical continuous native Markdown document. Optional
isLiveResponse distinguishes pause from completion; resuming keeps the
existing words' clocks. Existing drawer code is unchanged from Build 19.
The experimental Markdown dependency is pinned to c894bec8e31cdb71bfa1d2adadcdf218deabb3dc.

### 1.4.7 (21) — preserve content direction after reveal

The ML-231 original frame is unchanged. The existing native Markdown
natural-direction option is used for ML-231, including its settled document,
so an English answer does not jump to the right at completion in a Hebrew
interface. Hanlin Original continues to use its original interface policy.

### 1.4.8 (22) — scoped native direction handoff

Build 21 improved punctuation but the completed English row remained
right-aligned inside an RTL host. Build 22 scopes the Markdown environment
to the content direction for simple, single-direction prose only when
ML-231 is selected. The original Flow and per-word effects are unchanged.
Rich Markdown and Hanlin Original retain the interface direction.

## 1.4.9 (23) — file-type icon fallback and synchronized streaming

Merged the separately approved original ML-231 streaming branch at
905844e42a145e227b4576022a479de8f146e3c6 with drawer Build 22; the Markdown
dependency is c894bec8e31cdb71bfa1d2adadcdf218deabb3dc. Both histories are
preserved. The lab itself previously shipped without declared application
icons, explaining why embedded-icon extraction alone was insufficient.
For IPA imports, request a native file icon from the original security-
scoped provider URL. Reject featureless grey provider placeholders,
then use the actual archive-declared icon where available. The last
resort is an explicit lab IPA-type artwork asset extracted from the
official SideStore 0.7.0-alpha release, not a claim to know the device's
installed or default file handler. Source:
https://github.com/SideStore/SideStore/releases/download/0.7.0-alpha/SideStore.ipa
Quick Look's close control is now a neutral native plain xmark bar button.
Added an iconless-IPA regression alongside the existing bundled-icon test.

## 1.4.10 (24) — canonical reference consumer

This experiment extends the merged drawer/streaming branch without changing the
SDK implementation or the production Hanlin app. The host only produces local
fixture receipts and owns the conversation. The visible activity hierarchy is
the original `HanlinAgentActivityView`, using `AgentRun`,
`AgentActivityStep`, `AgentTranscriptItem`, the canonical tool presentation
registry, approval presentation, and original per-message presentation store.
The native original Thinking style now takes the canonical model-request
presentation route rather than a stand-in spinner. The independent Dot Orb and
ML-231 options remain available.

Nine local activity fixtures cover web search and sources, computer and file
receipts, terminal/code, parallel calls, nested agents, allow/deny approval,
failure, cancellation, and a complete walkthrough. No actual provider, shell,
computer, tool or plugin is executed. Copy and selected-text copy use the same
per-message feedback deadline, with a generation token for repeated taps.

Rich output uses the original `HanlinCitationProjection`, `HanlinSourcesButton`
and `HanlinSourcesList`, the original inline OpenUI part splitter and
`OpenUIBlock` (local-preview policy), and the official `HanlinA2UISession`
and `HanlinA2UIResultView`. A2UI form input and button events stay local; no
RPC listener or external service is installed. The OpenUI fixture is native
interactive tabs. Only explicitly tapped HTTPS source destinations may leave
the offline host.

An isolated consumer build uses the canonical generator, selecting
`HanlinChatPresentation HanlinPresentationKit HanlinChatUI HanlinAgentActivityCore
HanlinAgentActivityUI HanlinRichUI HanlinA2UI` (seven public products). The
temporary generated root manifest/receipt and generated Xcode project are
not source changes. Run the focused suites
`HanlinLauncherLabTests/ReferenceConsumerTests` and
`HanlinResponseMotionUITests/ReferenceConsumerUITests` using the original
XcodeGen scheme. Physical iPad acceptance, live provider execution, full SDK
cross-host synchronization and production adapter extraction are separate
gates. The follow-up SDK work is tracked in Asana 1221200618285012.


### Build 25 — canonical semantic Dot Orb
- Select **Dot Orb** in Thinking settings: the SDK root activity header uses
  the original ML-231 orb/title instead of its original blue-shimmer label,
  not a second header. The tool disclosure hierarchy, row animations, approvals
  and history are unchanged. Original remains the default.
- HanlinOrbActivityPolicy resolves the nine shapes from live projected tool
  families, exact native identities, concurrent operations, child runs and
  explicitly attributed current-round semantic receipts. No timer-driven
  cycling or natural-language classification is used in ordinary conversations.
- Try **Activity · Audio, writing & image creation**, **Parallel tools** or
  **Complete local walkthrough**. The separate nine-phase fixture exercises
  typed local progress receipts. All tool and model responses remain local
  demonstration data. Selecting a manual phase is limited to that fixture.
- On approval, completion, cancellation or final answer without live tools,
  the active orb retires and canonical history remains. Pause, reduced-motion
  and visibility settings use the same SDK motion lifecycle.


### Build 26 — shared shimmer, full tool details, tool-free history
- Both thinking styles use the original ChatShimmerModifier. The default
  highlight is adaptive neutral gray. The existing appearance gradient or
  single shimmerColor override wins, then the existing typed host surface
  accent or supplied tool/composer accent. SwiftUI's implicit system tint
  is not treated as an explicit brand color. Hosts may use hanlinShimmerColor
  or their existing HanlinChatAppearance/HostSurfaceDescriptor.
- Ordinary tool output and approval review expand to the natural height of
  selectable text, in the outer chat scroll. Explicit finite viewport height
  remains available for other SDK consumers.
- Measured run history persists without tool rows. Public reasoning receipts
  and attributed summaries remain visible, including transcript-only public
  reasoning; empty history has no enabled disclosure. Private blocks remain
  filtered by the original public-channel sanitizer.
- Try the public-summary and duration-only thinking fixtures, Terminal & code
  (40 local result lines), and the shimmer color selector in Animation settings.

## 1.4.14 (28) — retained sent media and clean attachment presentation

Based directly on 990ae1bfc (Build 27), including the latest transcript,
streaming and activity corrections. The draft transfers ownership of local
images/files to the actual sent message before clearing; it does not retire
the file or evict the icon cache. Message deletion/new chat retires those
files. Attachment-only sending is supported. This offline lab retains
attachments for the in-memory transcript lifetime, not across relaunches.
The existing SDK image/document components have opt-in clean inline
presentation: natural image aspect, max 320pt, two-column multi-photo
rows without cropping, no surrounding colored card; document rows use the
same native thumbnail cache and full-screen Quick Look. Draft file tiles
and their rail no longer have a second background. Other SDK callers
keep their original layout by default. Added two real iPad UI scenarios.

## 1.4.15 (29) — ChatGPT-style compact sent gallery

The Build 28 screenshot showed a semantic-trailing stack on the physical
left in Hebrew, and two-column natural-aspect rows that consumed too much
vertical space. Sent content now uses the physical right edge in both RTL
and LTR. A single photo retains its original aspect (240×272pt bounds);
multiple photos use up to three square 136pt previews with 5pt gutters,
including right-aligned incomplete rows. Tapping opens the original
uncropped content. Files remain separate, compact unframed rows. Image
files imported through Files are decoded once into bounded previews and
join the gallery while their original file remains retained and openable.
The photo picker cap is 10 to support the reference's nine-photo layout;
the existing document limit is unchanged. No drawer, streaming or
assistant activity implementation was altered. Existing SDK clients keep
the original strip/bubble defaults until opting in. UI acceptance tests
cover single, mixed, nine-photo RTL and five-photo LTR layouts.

## Build 41: correct selected component identities
ML-005 is the original horizontal `LevelPicker` at SwiftPieces
`6bc1c77b3a1f1b2bc23258160c7e544264bd0446`; the prior vertical
production adapter is not compiled into this lab. ML-012 is the original
`IndexScrubber` at that same pinned revision. Its original numbered
rail/bead/budding animation maps ordinal labels to stable message UUIDs.
Both embedded sources are app-internal only, with complete MIT + Commons
Clause notices; no reusable SDK export. Build 41 removes the unused
custom navigation view but retains the SDK identity/geometry contract.
The composer now has a persistent model choice and a direct thinking-depth
button. Model selection uses a native local popover adapter with the
existing Hanlin compact/catalog design and SDK styling. Model names and
capabilities are explicit local fixtures, not real connected providers.


### Build 50 — native conversation toolbar and Dot Orb placement

The SDK has three mutually exclusive thinking styles: original, dotOrb
(inline), and toolbarOrb. Existing stored raw values and the Original default
are unchanged. A native host can consume HanlinChatNavigationToolbar with its
own principal content, optional new-conversation callback and More menu.
HanlinToolbarActivityTitle consumes a HanlinAgentActivitySnapshot from the
current admitted run, uses HanlinOrbActivityPolicy and the original ML-231
Canvas, and supports a host-supplied idle view or static orb. The transcript
retains the original activity title, disclosure, tool rows and history when
the toolbar owns the orb. No alternate provider/phase timer is introduced.

HanlinChatPresentation also has an optional header builder for the original
Sheet and Inspector. Existing consumers without this argument keep their
original title and native controls. The Lab demonstrates the shared toolbar
and optional header. Its new-chat action retains prior local LabSession
instances (including draft, messages and attachments) for the lifetime of the
Lab process. The production app uses its existing authorized conversation
creation and guarded navigation; the SDK has no storage mutation authority.
The production temporary conversation policy is unchanged.

Try Thinking animation → Dot Orb in toolbar and Activity · Web search &
sources. More contains the demonstration and plugin controls. The pencil
creates a different local conversation; earlier local conversations can be
reopened from the sidebar. The app's new-chat action is not the original
destructive clear-history action. The full app release gate is separate from
the focused Lab build and simulator acceptance.


### Build 51 — six rich OpenUI conversations

Choose the **OpenUI · Rich conversations** section in the existing response
fixture picker and press Run. Six realistic offline prompts stream mixed
Markdown and 13 native OpenUI blocks: business dashboard, family trip,
workstation comparison, event budget, project report and interactive study.
Use tabs, charts, tables, accordions, option cards, checkboxes, radio controls,
selectors, sliders and text areas. Each response owns its existing
MessageOpenUIStateStore. The local-preview callback validates the originating
message and completed part, and appends the canonical follow-up plus actual
form state to the existing composer draft. It does not send, call a model,
execute a tool or acquire data. All example data is fictional; the fixtures
exercise the SwiftUI catalog, not the React-only or live-host tool features.


### Original Motion Library OpenUI catalog (candidate)

Select **Original SwiftUI catalog** in the top-bar actions. The source
inventory includes all 251 entries from Motion Lab 1.9.1 build 15 and
retains 36 original family labels, source identifiers, and file hashes.
The inventory is not an admission list. Ten source entries currently
provide eleven native OpenUI adapters. Unmapped entries, reference
samples, and sources requiring redistribution review do not offer an
active preview.

The **OpenUI · Original Motion Library** fixture streams the same
components inside the conversation. Each preview is an actual OpenUI
program evaluated by the bundled original runtime and rendered by the
source-backed SwiftUI views; local controls do not call external tools.

Host opt-in: `OpenUICatalogs.host(appID: ..., motion: true)` selects
`hanlin.motion@1`, native-only. Existing original/Torah profiles and
their prompts are unchanged. The new schema uses the original component
definition and reactive binding mechanisms. The child Icon type is
retained because the original ChipItem schema depends on it; no new
standalone Icon renderer is advertised.

Source provenance and exact MIT license:
`Packages/HanlinPresentationSDK/Sources/HanlinRichUI/Resources/OpenUI/motion-source-inventory.json`
and `MotionLibrary-LICENSE.txt`. Source files are copied byte-for-byte
from the verified Motion Lab package (including prior RTL adaptations
recorded in its ledger). This is not a claim that all 251 previews are
integrated or visually accepted.
