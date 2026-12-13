# Original activity label reveal

## Product use

The existing `HanlinActivityTitle` applies `hanlinLabelReveal(isActive:)` to its original Text after the existing shimmer modifier. Its public initializer, string, font, base color, timestamps, layout and accessibility content are unchanged.

The sole trigger is an observed `true -> false` activity transition while the label is mounted and eligible. A completed history row, a title/token update, remount, an offscreen completion or restoration of a collapsed branch does not generate a transition. Returning to active state, removing the label, changing the motion preset, leaving the active scene or suppressing the parent branch retires the pending operation. Reduced Motion, Reduced Transparency and VoiceOver suppress the effect.

This is a small shared visual leaf in the original Chat motion implementation. It uses `chatMotion.resultAnimation` and the existing preset mapping. One structured task yields before requesting the finite native animation; that yield alone does not prove a display frame was committed. There is no timer, repeating task, external rendering loop, runtime status, word layout, action dispatcher or separate motion engine. The interpolation gate returns the identity presentation immediately when eligibility is lost.

The Text remains one native view. No characters, whitespace, graphemes, line breaks or RTL runs are split or reordered. No renderer, selectable Markdown, source editor or voice-timing surface is replaced. Blur is bounded to four points; opacity never falls below 0.6. No layout offsets are applied.

## Original mapped source and rights

Visual technique inspiration is the originally audited [BlurInText.swift](https://github.com/BigTsung/SwiftUI-Motion-Library/blob/541f258939b7e0b69c4225174c98b42931150317/Sources/MotionLibrary/Text/BlurInText.swift).

| Input | Exact identity |
| --- | --- |
| Original repository revision | `541f258939b7e0b69c4225174c98b42931150317` |
| Source Git blob | `3ac830b7e9970dd2bf6883c6463c0b2af2b1301e` |
| Source SHA256 | `19cbdbed50b8be619d3a6edad25f96eb920f5072bb32da5ff942cf5ebd515c86` |
| MIT LICENSE SHA256 | `4f92942961d88df5bd7c548376e2dcc07e34a8a838cc1293e1a3a8f75a1bf33a` |
| Original PRO01 A–E manifest | `b314b9f883e53a97183f4cb6eb68b9345eed062d3e82010964f92bbaac119a08` |

The upstream word/character splitting, FlowLayout, text identity replacement, per-text replay, staggered delays and GCD reveal callback are not imported. The actual source and license were read from the original immutable W0 packet; no library dependency, demo asset or binary was downloaded for this implementation.

## Acceptance boundaries

The original-target `HanlinLabelRevealLifecycleTests` mounts the public product component in a real foreground UIKit host and captures actual rendered pixels. It must prove a transient after a genuine completion followed by settled pixels; title changes and remounts must remain static. Interruption checks preserve the original native title marker and a sibling editor's identity, draft and selection.

The fixture does not read the spoken accessibility label; native accessibility-label and VoiceOver output acceptance remain pending. Source review only establishes that the original Text and accessibility content were not replaced.

Actual OS accessibility configuration is read from public `UIAccessibility` flags. A standard run cannot claim Reduce Motion, Reduce Transparency or VoiceOver acceptance. No get-only SwiftUI accessibility environment is fabricated. iPhone/iPad, dark/light, full App, physical device and performance acceptance remain separate source-bound gates.

Changes affect the public activity title's completion presentation. Any existing title/shimmer cases selected for reuse require exact dependency and behavioral review; a newer SHA alone is neither PASS nor a reason to repeat unrelated Core/viewport cases.

## Retained upstream MIT notice

```text
MIT License

Copyright (c) 2026 Yu-Tsung Chiu (Anson)

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
```
