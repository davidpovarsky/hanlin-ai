# Apple Music native authorization continuation

## Original application integration

This leaf adds only the original Native App screen and its presentation state.
The original MusicKit service, host broker, player, capability authority, scene
registry, and canonical app registration indexes remain their existing owners.

- App ID: `hanlin.apple.music`
- Screen: `authorization`
- Presentation route: `HanlinAppleMusicRoute.route()` (empty payload)
- Native module: `HanlinAppleMusicNativeAppModule()`
- Canonical registration: `HanlinAppleMusicRegistration()`
- Compiled provider: `HanlinAppleMusicMiniAppProvider()`
- Capability: `music`, with original native system authorization
- Conditional availability: iOS, excluding Catalyst, and MusicKit available
- Localization: original `RuntimeL10n.appleNative(_:)` in
  `HanlinLocalization.bundle`, `AppleNativeLocalizable` table.
  The integration owner supplies the shared helper and EN/HE resource keys.

The central owner registers the module and provider in the original
`BuiltinAppsIndex` and `BuiltinCanonicalRegistrations`. An agent request for
`music.request_authorization` can return a presentation action for the empty
route after validating the original request. No serialized request, caller
identity, session ID, permission flag, or requested playback/library change is
accepted by this route.

## Real execution flow

An open screen reads `music.authorization_status` through its original
`NativeAppContext.platform.hostServices.invokeApple`. It reads
`music.subscription_status` only when the original native authorization result
is authorized. The three displayed subscription flags come directly from the
original `HanlinAppleMusicSubscription`; missing data is shown as unavailable.

Only the explicit visible-screen button calls `music.request_authorization`.
The original broker receives the original UI-capable host context, then calls
the original `HanlinAppleMusicService` and Apple's MusicAuthorization request.
The original service checks the real NSAppleMusicUsageDescription. This leaf
does not inject a bundle identity, invent an account, or write a token.

Denied/restricted access offers an explicit button to the app's real Settings
page. Returning from Settings refreshes passive status; it never replays the
authorization request or the agent's previous operation. No player or catalog,
library mutation, or subscription purchase is added.

## Ownership and native effects

The controller verifies the original NativeAppSession app/session identity
against the original host context and requires its canPresentUI capability.
The session tracks the actual task. Initiation requires a visible, active scene.
A native authorization alert may make the scene inactive, which does not cancel
the existing request. Backgrounding or closing the screen cancels its task.

An original acknowledged permission result is retained as a receipt after late
cancellation. Its current account snapshot is withheld when presentation ends,
and it does not establish authorization for a subsequent operation. Returning
foreground refreshes only passive status. Malformed, mismatched, playback, and
library results cannot populate authorization state. Unknown future statuses
do not grant access or trigger another prompt.

## Evidence boundaries

The focused native component gate compiles the exact new access-state source
with the original MusicKit framework and original Hanlin music DTOs. Tests use
native status constants, immutable supplied receipts, and original JSONDecoder;
they never call MusicAuthorization.request or query a live account.

The original AI_Hanlin test target contains additional route, real-session,
single-request, inactive-dialog, background cancellation, closed-owner, malformed
response, and canonical-provider fixtures. Their original App build/execution
gate is separate from the focused component gate and remains NOT_RUN until
collected by the integration owner. No replacement App/session/host types are
used to claim that gate.

Physical-device system prompts, signed app entitlement/account access,
subscription values, real Settings roundtrip, VoiceOver, and EN/HE rendered
interface acceptance remain NOT_RUN unless separately recorded.

Apple references checked 2026-12-04:
- https://developer.apple.com/documentation/musickit/musicauthorization
- https://developer.apple.com/documentation/musickit/musicauthorization/request()

## Shared capability consistency

The separately granted existing NativeCapabilityRequest, NativeCapabilityRegistry,
and NativeAppCanonicalShadowAdapter changes map canonical `music` and
`screen_capture` without a parallel registry. Music status reads Apple's passive
currentStatus. Screen-capture status remains notRequested because the original
system picker issues a grant to its own capture session; type availability or a
previous capture never establishes persistent authorization.

## Recorded focused native gates — 2026-12-04

- Original iOS 27 simulator 027B412D-C785-4FC7-8437-3002B619DEB7, Xcode 27.0.
- Receipt model: 7 methods / 44 case executions PASS, zero failures/skips.
  Sentinel job job_96ffa259aed8; actual xcodebuild exit 0; music-access-02.xcresult.
- Added passive original service call: 1 method / 1 case PASS, zero failures/skips.
  Sentinel job job_55794ccf4f68; actual xcodebuild exit 0;
  music-access-03-passive.xcresult. No previous passing case was rerun.
- Cumulative: 8 unique methods / 45 executions PASS. The passive call used the
  original HanlinAppleMusicService.authorizationStatus path and real MusicKit
  currentStatus, without requesting authorization or reading a live subscription.
- Exact GCP original-source hashes were checked before compilation. The original
  source closure was 44 files for the first gate and 48 for the added service call.
- The first harness command selected an absent scheme and ran zero tests
  (actual exit 65). Its receipt is preserved. xcodebuild -list identified the
  actual HanlinMusicAccessNativeChecks-Package scheme. No source assertions
  were weakened or removed to resolve that harness failure.
- Seven App/capability source files passed Swift frontend syntax parsing. This
  does not establish original App typechecking or runtime behavior.
- The 11 original App lifecycle/projection methods and physical-device/account/
  rendered-UI acceptance remain NOT_RUN pending the original integration gate.

Evidence root:
`/mnt/development/projects/evidence/hanlin-completion-a88b616f/music-app`
