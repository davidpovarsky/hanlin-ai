# Production Motion catalog opt-in — 2026-12-09

Base integration: f2453a19d18d37d409d505cbd7627f626541cd2d.
This changes the actual Hanlin AI consumers. The public SDK's defaults and the
tested renderer/catalog/state implementation remain byte-identical to that base.

## Producer and consumer map

| Production entry | Resulting behavior |
| --- | --- |
| HanlinAppRichPresentation.profile(for:) | Explicitly installs original Motion v1 and v2; unassigned current conversations resolve v2. Saved assignments keep their exact reference. |
| HanlinAppRichPresentation.select(_:PresentationReference,...) | Persists the selected ID and version in the original conversation assignment, under the existing write authority. Existing String calls retain version-one semantics. |
| ChatView presentation menu | Offers localized Interactive conversation and passes the original motionV2ProfileReference, not a versionless string. |
| HanlinAgentPresentation.applyToNewConversation | Validates the agent's exact selected reference against the installed v1/v2 host before pinning a new conversation. Existing assignments/messages are untouched. |
| HanlinAgentHomeView | Resolves the existing home catalog/profile and renders through the original OpenUI block and action path. |
| HanlinAgentConfigurationView / HanlinAgentPresentationSection | Exposes installed profiles and retains the exact reference key. Current and classic interactive profiles have distinct localized labels. |
| HanlinApplicationAgentCreator.agentAuthoringInventory | Serializes the actual installed componentNames and modelInstructions through the existing authoring inventory. No separate advertised list. |
| HanlinA2UIAppCatalogSelection.resolve | Accepts explicit Motion v1/v2 references but serializes only the original A2UI builders actually installed for that run. |

There are seven direct OpenUICatalogs.host constructions across six production
files; all now explicitly pass motion: true and motionV2: true. The first two
map rows correspond to separate constructions in HanlinOpenUIPresentation.

## Protocol boundary and compatibility

OpenUI Motion v2 contains 76 unique original native component names. V1 retains
73. The v2 additions are MotionParallaxPhotos, MotionProgressRing and
MotionStudyCard, with their existing original state/binding implementation.

A2UI is a different wire protocol. Its configuration for an explicit Motion
profile installs the original Basic/Media plus Rich/Charts implementations.
The actual renderer capability serializer remains authoritative. It does not
advertise the 76 OpenUI names as A2UI implementations. Model guidance explicitly
states this boundary. Nil, Standard and Research A2UI profiles keep their
original Basic/Media behavior; the separate Maps opt-in is unchanged.

The public OpenUICatalogs.host default signature still delegates with
motionV2: false. Both old Motion v1 and new v2 are installed explicitly only
by this product integration. Historical message snapshots retain their saved
profile and catalog bytes; selecting another profile does not rewrite them.

Existing A2UI runtime callbacks, saved-run replay and action authority code are
unchanged. The original OpenUI renderer configuration, streaming forwarding,
state/action callbacks and rendered-copy handling are unchanged. No parallel
catalog, renderer, engine or state store is introduced.

## Validation

- Swift frontend parse with HANLIN_A2UI_POC enabled: PASS for all ten modified
  Swift files, including the two new regression cases.
- git diff --check: PASS.
- Bundled manifest: 73 v1 names, 76 distinct v2 names; only the three original
  additions listed above.
- English, Hebrew and Simplified Chinese entries are present for the new menu
  labels. All prior localization entries compare equal.
- Protected source comparison against f2453a1: original renderer/streaming tail,
  A2UI runtime/action/replay tail and shared RichUI/PresentationKit unchanged.
- New actual-app regression cases are included in the existing test suites:
  exactMotionVersionPersistsWithoutReinterpretingExistingMessage and
  motionProfileSerializesOnlyItsInstalledA2UISubset.
  They exercise persisted version/history isolation and the real A2UI capability
  serializer. They have not been executed in this source-only integration step.

Product native runtime: NOT RUN for this opt-in change. The release owner must
run the complete product gate against the final merged candidate. Previously
recorded component native evidence applies to the unchanged shared component
bytes only; it is not a replacement for the product gate.
