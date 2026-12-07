# Public SDK thinking and model controls — Build 49

Owner-approved Build 48 behavior is exported by **HanlinChatUI** without an application catalog or inference engine dependency.

## Host appearance

Set the parent once with `hanlinHostSurfaceStyle(descriptor)` (typed host style), or `hanlinChatAppearance(.init(composerAccent: brandColor))`.
`resolvedComposerControlAccent` resolves explicit component override, composer highlight, composer accent, typed host accent, then the original component default. The ring, new-arc highlight, full-ring gradient, slider slot, capsule tint, picker rows and selected marks use this scope. The native UIKit hosting boundary forwards the appearance environments. No process-global tint or static blue is required. Brand/provider logos may retain their identity.

## Independent composition

- `HanlinThinkingDepthGlyph(fraction:accent:)`: standalone animated icon. The host maps supported levels to a normalized fraction and owns actual inference settings.
- `HanlinThinkingDepthButton`: 44-point accessible target and measured source; alternatively attach `hanlinThinkingOverlaySource` to a host's own button.
- A per-view `HanlinThinkingOverlayController` owns transient presentation and backdrop only. Mount `hanlinThinkingOverlay` on the chat viewport. Call `present`, `toggle` or `dismiss` from the host; no coupling to tool drawer/navigation, provider settings or attachment state.
- `HanlinThinkingDepthContent`: bare title and slider builder. Builder receives the resolved accent and accepts any host slider. Original pinned SwiftPieces ML-005 remains app-internal in the reference lab, because its MIT + Commons Clause terms prohibit redistributing the component itself as a separate reusable SDK. No duplicate licensed source was added.
- SDK captures bounded local backdrop before presenting, with existing Core Image falloff. It stores no persisted or uploaded screenshot and dismisses on viewport/source changes. Reduce Transparency disables capture; Reduce Motion suppresses glow transitions.
- `HanlinNativeModelPopover` exports the original UIKit bar-item morph with a single capsule (native shared background hidden). `HanlinModelPickerContent`, `HanlinModelPickerRow`, and `HanlinModelCapsuleLabel` provide the original SDK pages. Host supplies a `HanlinModelPopoverPresentation` owner; use optional standalone `HanlinNativeModelPopoverState` or conform an existing coordinator. `HanlinNativeModelPopoverGeometry.preferredSize` and `size(in:)` keep compact/catalog size constant with viewport clamping. Visible close footer defaults off in SDK content; outside dismissal and accessibility escape retained.
- Existing application bridge owns real SwiftData and model selection. Reference lab imports and exercises public SDK types rather than maintaining its own copy.

## Approved transitions

Existing `HanlinThinkingDepthTransition` retains 1.05 s ordinary increase, 1.70 s maximum, 0.48 s decrease. At intermediate increases only newly filled tip glows; at maximum only full-ring gradient glows after fill. Decreases never glow. All luminous colors are derived from the resolved host accent, with white highlights. No continuous animation in idle state.

## Release boundary

Source integration on experimental SDK branch. Offline reference consumer validates actual shared implementation. This is not a production app/TestFlight release. Complete original production composer adoption and its end-to-end inference runtime validation remain separate.
