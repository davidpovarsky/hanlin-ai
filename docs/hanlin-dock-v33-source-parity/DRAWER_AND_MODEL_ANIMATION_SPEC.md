# OrganizerDock and model picker geometry

The [source ledger](SOURCE_REFERENCE_AND_SHA.md) records the exact reference equations, declarations and behaviors. The production source below is pinned to `f09628577b5d0a946b59a60e82e405b988602604` and matches the selected integration checkout `4ed3b35da2e3e8debca8e6e595efa245bcefd5f1` for these files.

## Drawer and composer

- The original bottom-aligned `dockLayout` at lines 639–648 layers a bounded drawer and composer. `HanlinOrganizerDock` retains the geometry, with a single panel-height container and separate front/back layers. The General and Tools pages use their own production routing and data.
- The source drawer drag is simultaneous on the drawer surface (lines 682–691). Hanlin uses a high-priority global drag on the handle. Both retain minimum distance 20 pt and ±34 pt thresholds. Hanlin's drawer reopens the last active General or Tools mode.
- The source composer has a measured vertical field and separate resize handle (lines 750–805 and 906–921). Hanlin uses a high-priority global drag with minimum distance 7 pt, ±72 pt accessibility adjustment and separately measured attachment/editor geometry.
- The reference springs are 0.48/0.87 for expansion and 0.38/0.88 for composer height. Hanlin preserves both configurations and disables motion when Reduce Motion is active. [Drawer and composer](https://github.com/davidpovarsky/hanlin-ai/blob/f09628577b5d0a946b59a60e82e405b988602604/AI_HLY/Downstream/ChatInput/OrganizerDock/HanlinOrganizerDock.swift#L36)

## Size and keyboard

| Geometry | Selected Hanlin source |
| --- | --- |
| Auto composer | `base = min(226, max(126, max(26, measuredInputHeight) + 99))`. With attachments, `min(440, base + attachmentOverheadHeight)`. |
| Maximum and manual | Effective viewport starts at `max(200, availableHeight - max(0, keyboardHeight))`. Cap is `max(autoComposerHeight, min(515, effectiveAvailable * 0.76))`. Manual height clamps between automatic and maximum. |
| Panel | Collapsed is `composerHeight + 35`. Expanded is `min(max(composerHeight + 36, effectiveAvailable - 10), composerHeight + 321)`, with its own viewport floor of `composerHeight + 46`. |
| Editor | `editorMaxHeight = max(140, composerHeight - 88 - attachmentOverheadHeight)`. The displayed editor frame follows its intrinsic size in automatic mode and its available space when manually expanded. |
| Keyboard | Sanitize the keyboard delta, then subtract safe-area height already removed by the host before applying the remaining overlap. |

[State formulas and editor sizing](https://github.com/davidpovarsky/hanlin-ai/blob/f09628577b5d0a946b59a60e82e405b988602604/AI_HLY/Downstream/ChatInput/OrganizerDock/HanlinOrganizerDockState.swift#L65) · [Keyboard accounting](https://github.com/davidpovarsky/hanlin-ai/blob/f09628577b5d0a946b59a60e82e405b988602604/AI_HLY/Downstream/ChatInput/OrganizerDock/HanlinOrganizerDockState.swift#L273)

## Model picker and management routes

- The original capsule applies native popover zoom at lines 835–851 and 875. `ModelPickerPopover` at 967–1137 expands its frame, waits for a 0.24 s animation completion, then pushes All Models with the second matched zoom. Returning shrinks only after the catalog disappears and the path is empty.
- Historical Hanlin at `c7b8d0127ddd980f29735aba8ae7fc4a3d8c0207` implemented a two-phase route and executed `testModelPopoverZoomExpandThenNavigate`. The selected app now anchors `HanlinModelZoomPopover` in the composer and updates the expanded size and All Models content in one transaction. UIKit owns the outer resize. The completion checks the presentation generation and bounds before clearing resize state. The current design omits the delayed inner push and second SwiftUI zoom. This is a source-level parity difference from the demo and the historical passing test. [Historical test ledger](EXECUTED_TEST_AND_DEVICE_GATE.md) · [Current composer anchor](https://github.com/davidpovarsky/hanlin-ai/blob/f09628577b5d0a946b59a60e82e405b988602604/AI_HLY/Views/Components/ChatViewBottom.swift#L1646) · [Current popover body](https://github.com/davidpovarsky/hanlin-ai/blob/f09628577b5d0a946b59a60e82e405b988602604/AI_HLY/Downstream/ChatInput/HanlinModelPickerPopover.swift#L125) · [Current coordinator](https://github.com/davidpovarsky/hanlin-ai/blob/f09628577b5d0a946b59a60e82e405b988602604/AI_HLY/Downstream/ChatInput/HanlinComposerPopupCoordinator.swift#L329)
- The selected Tools drawer keeps embedded sections inline and presents Skills and MCP management from a native sheet. The standalone path uses navigation links. Build 87901's owner report preceded this source mapping. A fixed build and physical confirmation remain needed for compact Tools/Skills management and the accepted All Models interaction. [Management routing](https://github.com/davidpovarsky/hanlin-ai/blob/f09628577b5d0a946b59a60e82e405b988602604/AI_HLY/Downstream/ChatInput/HanlinComposerPopupView.swift#L1350) · [Physical gate](EXECUTED_TEST_AND_DEVICE_GATE.md#5-testflight-delivery-and-physical-ipad-findings)
