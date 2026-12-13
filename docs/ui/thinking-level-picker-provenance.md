# Original Composer vertical Thinking control

## Source and distribution boundary

This is an app-internal adaptation of the original SwiftPieces LevelPicker. It replaces the one existing segmented Thinking picker in `HanlinComposerPopupView`; it does not add another Composer, provider menu, capability catalog or Presentation SDK product.

| Original input | Authenticated value |
| --- | --- |
| Repository | [Saivion/SwiftPieces](https://github.com/Saivion/SwiftPieces) |
| Revision | `6bc1c77b3a1f1b2bc23258160c7e544264bd0446` |
| Source | `registry/swift/controls/LevelPicker.swift`, component version `1.0.0` |
| Source SHA-256 | `591f3ae5d2679cef8098f40c3ac1e76f7822ae22faed00f3e4f1ecc3de408597` |
| Original PRO-01 installed source | `63f4ba6c634c1ca5f4a1c648d47244ff53da11178d46dc84997cd7d0a6ef5d2f`; body from first import equals the original source |
| Original license SHA-256 | `f6ecce48aaf9883d5e1537aef65ff539c40431a13fd209375afceccaf86648ba` |
| Original inventory | `PRO-01/shared-motion-w0-f-inventory-20261202`; CLI version `0.4.1` is distinct from the component version |

The complete original copyright and MIT + Commons Clause notice is retained in the component source. The original license permits integration into an application and restricts selling, sublicensing or redistributing the components themselves, including ports. The original inventory therefore identifies this as **host-only first**. This change places no standalone SwiftPieces component in a shared SDK/package export. It does not establish redistribution permission for a future component library.

## Original production integration

The existing `ModelCapabilitySnapshot.supportsThinkingLengthMenu` and `supportsReasoning` determine whether the control is available. The existing `thinkingLength` binding still owns exactly the values `0`, `1`, `2`, `3`, with the existing localized Default, Brief, Medium and Deep labels. Rendering preserves any unknown restored value until the user explicitly changes it. The existing active Thinking chip omits its effort suffix when that same menu capability is absent; reasoning itself is not disabled.

There is no new effort conversion or per-model availability claim. The original six-provider menu flag remains unchanged. The source audit at `369dab25` found that the legacy request builder maps these UI indices to efforts/budgets while the SDK provider factory consumes explicit effort/direct budget fields. FINAL02 owns that engine contract; the exact question is in W3 story `1221171276095238` and inbox `1221171300663985`. This UI change preserves both producer contracts and does not infer a live-provider result from the source distinction.

## Vertical adaptation and lifecycle

The original named stops, capsule/detent presentation, direct selection binding, projected drag endpoint and user-triggered selection feedback are retained. The axis is vertical, as required by W3. Native wrapping Button rows have a minimum height of 44 points. Their measured centers define the rail stops, so larger text and unequal label heights do not rely on fixed row spacing. The rail occupies only its semantic leading 44-point area; labels remain native buttons and the surrounding popup can scroll.

The original component's private motion helpers and separate spring state are not imported. The thumb uses Hanlin's existing `chatMotion.updateAnimation`; no timer, display link, second motion policy or second selected-value store exists. Reduce Motion, VoiceOver, disabled/inactive scenes and a live drag suppress the animated transition. Reduce Transparency uses an opaque system background; otherwise the app's current iOS 27 target uses native Liquid Glass. RTL moves the rail and label layout without reversing the vertical value order.

A mount generation is only an input lifetime witness. Disappearance or a rendered capability/enabled/scene change retires old input callbacks. It does not grant provider authority or claim to identify replacement of an external binding with otherwise identical context. Buttons, drag/tap, arrow keys and the single adjustable accessibility element all write the same original binding through that guard. The native accessibility label/value use the original localization bundle.

## Validation boundary

Installed Xcode 27.0 SDK declarations were read for public UIKit adjustable actions/container traversal and SwiftUI keyboard actions. The current app project declares iOS 27.0. Source review or syntax parsing alone does not establish SwiftUI typechecking or runtime behavior.

`HanlinThinkingLevelPickerTests` adds three original App-target methods / four invocations:

- English and Hebrew mounted-control invocations call the actual public UIKit accessibility actions, require exact binding writes and preserved unknown values, verify narrow/large-type layout without remount, and deny disabled, unmounted and unavailable actions.
- Measured-stop projection covers unequal row centers, clamping and invalid geometry.
- The real active-chip bridge preserves Thinking while omitting an unavailable effort suffix.

These are authored acceptance cases until an original source-qualified App gate executes them. Programmatic UIKit accessibility calls do not establish touch dragging, hardware keyboard operation, spoken VoiceOver output, actual OS preference changes, visual acceptance, physical-device behavior or provider effort execution. Those product gates remain explicit. Existing passed Motion/Map cases and other library inventory rows are not credited to this source.
