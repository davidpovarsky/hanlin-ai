# Ordinary Widget callbacks and Live Activity intent separation

Source commit: `201709948df3bd5957226ed81a4bacdca4adb24f`, based on `3e987a59a92a129de24f94b9873966749629d59a`.

## Corrected behavior

Ordinary prepared Expo and ScriptWidget buttons and toggles receive separate App Intent identities. On iOS27 those identities restrict execution to the WidgetKit extension and declare background operation. Their validated parameters are copied without re-encoding and passed by a direct Swift call to the original implementation.

The original Generic and SetValue intent declarations, complete perform bodies, and LiveActivityIntent conformances remain byte-exact. Explicit Live Activity and native presentation contexts keep those existing intents. Declared host actions and supplied native action builders retain their existing precedence. A rejected ordinary Widget context keeps a disabled control with its label and modifiers.

The original ScriptWidget delegation still refreshes its Live Activity controller, controls and timelines. Keeping those calls does not prove their cross-process effect; the native acceptance gates remain necessary.

## Original failure and limits

The retained cb31 Recovery attempt executed once and failed its original compound last-good-layout and app-not-running assertion. The real callback changed state, and the observer recorded the same cached render afterward. Own final AX and PNG evidence retained Count 0 and Recover. Its render event came from the Widget extension and does not identify the callback process. The raw application-state value 2 has no independently retained numeric mapping in this packet.

Apple documents app-process execution for LiveActivityIntent. The source therefore establishes an inappropriate routing requirement for ordinary Widget interactions. It does not by itself prove the complete native failure cause or a repaired native result.

The same original evidence packet contains four failed Expo native-list cases. Boolean stopped at an empty indexed-app search with no Contacts overlay; that cause remains open. The other three final images show a Contacts modal over the editor; the already reviewed Contacts correction addresses that observed first-stage transition, with no new result claimed here.

## Source and regression boundary

Exactly four production files and one existing package test file changed. The two added plain tests are:

- `widgetExtensionIntentsPreserveInstalledCallbacksAndValues`
- `widgetExtensionIntentsRejectNonWidgetAndRestoredInvalidParameters`

They cover the actual wrapper validation/forwarding seam, an installed source callback and nonce replay, Boolean forwarding, and restored invalid parameters through the real perform entry points. These methods have not executed. The original package file is recovered exactly by removing the added insertion and reversing its two preparation corrections; all 212 original expectations and 75 requires remain intact. No original UI method, fixture, selector, assertion or timeout changed.

The committed source intersects three of the completed3e SDK's 396 direct inputs and none of the recorded99 Host paths. Canonical reachability/source documents require final regeneration and binding. Root separately owns the reachability anchor correction. These observations are not a final SDK or Host reuse decision.

## Verification status

Source reconstruction and whole-file inverse checks passed against actual Git objects. Root independently approved R3. The exact two new background-mode declarations reverse to R2, and the original3590-byte Generic/SetValue file is retained as a byte-exact prefix.

No compiler, package test, app build, Simulator, native Recovery, Activity, SDK producer or migration execution occurred in this source lane. Final iOS compilation, package regressions, original Recovery acceptance and corrected-product migration remain pending. The genuine old five-parameter migration app remains unchanged.

The manifest covers only files actually committed here. Larger original logs, media and private source qualification remain in their immutable evidence locations, identified by hashes in the references.
