# Original disclosure lifecycle

## Scope and source

This change extends `HanlinAnimatedDisclosure` in the original `HanlinChatUI`
target. The inspected parent is
`c374b20eb096fad0491a0af257569cce86a6d073`, tree
`9dd683bbc8d18b12ccbbeb3ceecc9ecbf6df7bb3`; the original component blob is
`61cb61519fd309b6600b36af2daaf1d4fea735ec`.

The existing Activity disclosure style, inline tool review, and shared native
DisclosureGroup style already consume this component. Their public initializers,
actions, expansion state, labels and original scrolling owners are unchanged.

This is an original lifecycle correction. No additional library source, shader,
binary, dependency, asset or license permission is introduced. The component's
existing Fatbobman article attribution remains; no unlicensed Gist was copied.
The original W0 twenty-group inventory is a source and license record, not a
claim that those libraries have been integrated or accepted in all three hosts.

## Behavior

The component now uses the same inherited `scenePhase`,
`hanlinActivityBranchVisible` and `ChatMotionConfiguration` as the other shared
effects. Only a changed logical expansion state in a presented, visible, active
branch can begin a finite transition. The public host motion modifier still
applies the real system Reduce Motion preference.

An inactive scene, hidden branch, changed motion configuration or disappearance
settles the existing progress to its logical endpoint and retires the current
completion generation. Returning to visibility does not replay that transition.
A nonanimatable gate in the original height and opacity presentation makes the
settled endpoint effective even when SwiftUI is still retiring an interpolation
whose stored target value was already the endpoint.

First collapsed presentation stays unmounted. Once content exists, immediate
settlement retains the same hosting graph, just as the original animated collapse
does. Completed collapse keeps the original physical detachment and accessibility
boundary; reopening attaches the same native editor. A rapid reversal invalidates
the earlier completion before it can detach the reopened child.

No clock, timer, delayed task, model status or second animation engine is added.
Natural-height measurement, finite geometry, existing preset curves, hit testing,
logical accessibility hiding and the full inherited environment are preserved.

## Authored acceptance

`Tests/HanlinChatUITests/HanlinDisclosureLifecycleTests.swift` belongs to the
existing `HanlinChatUITests` target by its original package directory discovery.
No manifest or App-target membership is changed. It is not part of the separately
frozen a210 Map harness or that gate's 553 compiled artifact entries.

| Original component case | Invocations | Native oracle |
| --- | ---: | --- |
| Interruption during opening and closing | 4 | Hidden branch, inactive scene, static preset and another animated preset; actual transient pixels must precede immediate endpoint pixels, with the same native editor text and selection |
| Reversal | 1 | Reopened pixels and the original editor remain attached beyond the retired collapse's deadline |
| Retained parent disappearance and return | 1 | Actual public UIKit containment/appearance changes, no delayed replay, same editor identity and selection |
| Actual system Reduce Motion | 1 | A real UIKit OS flag is required; both immediate endpoints retain the same editor |

The fixture uses the original Swift Testing `.enabled(if:)` environment-opt-in
pattern already present in the repository
(`HanlinAppleMotionNativeTests` and `HanlinAppleHealthStoreIntegrationTests`).
There is no checked-in XCTest plan that independently separates these new cases.
The traits therefore make discovery mutually exclusive before either body runs:

| Test-process selection | Enabled invocations | Required observed OS state | Excluded gate |
| --- | ---: | --- | --- |
| `HANLIN_DISCLOSURE_SYSTEM_SCENARIO` unset or `standard` | 6 lifecycle cases | Actual Reduce Motion off | The one Reduce Motion case remains OPEN, not PASS |
| `HANLIN_DISCLOSURE_SYSTEM_SCENARIO=reduce-motion` | 1 Reduce Motion case | Actual Reduce Motion on | The six standard cases receive no new runtime credit |

The setting only selects tests; it never changes or replaces UIKit OS flags.
An unsupported nonempty scenario fails the standard body validation. A selected
scenario with the wrong real OS setting fails its unchanged actual-flag assertion.
Default whole-suite discovery can run the six ordinary cases without making the
seventh impossible in that OS state. Any disabled/skipped case is explicitly
unexecuted, never accessibility acceptance or a seven-case PASS.

The real-OS gate must use its exact original method selector after authentic
setup, enumerate exactly one enabled original case, execute it, and restore
the prior OS state and foreground. The standard gate selects the other three
method identifiers (four interruption parameters plus reversal and return),
requires six executed invocations, and leaves the OS gate open. Neither selection
changes assertions, time bounds, the hosting fixture or the current Map harness.

The branch and inactive-scene inputs in the first case are inherited SwiftUI
context changes, not a claim of physical device backgrounding. The retained-parent
case uses real public UIKit containment and appearance notifications.

The fixture draws the actual foreground window and measures the distance between
two rendered marker strips around the disclosure. It requires a transient frame
before the ordinary animation deadline, then checks the next committed frame.
It also retains the original `UITextView` so address reuse or a newly mounted
replacement cannot satisfy the identity oracle. It does not inspect private
SwiftUI descendants or private implementation state.

All seven new native invocations are **NOT_RUN** at source preparation. Existing
App disclosure assertions are untouched. Earlier label, shimmer and viewport
passes remain attributed to their actual source and do not accept this change.
Spoken VoiceOver output, actual Reduce Transparency, physical iPad/iPhone,
whole-App integration and measured CPU/GPU/frame pacing remain separate gates.
