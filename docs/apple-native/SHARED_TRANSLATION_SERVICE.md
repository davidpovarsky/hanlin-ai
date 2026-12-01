# Shared Apple Translation service

## Ownership and contract

Asana wave 3: 1221037587993893. The business implementation is
HanlinAppleTranslationService in the existing HanlinScriptDeviceServices target.
HanlinSystemServicesBroker, the existing native tool, free-code bindings and
Swift/Expo/NativeScript adapters call this service. They do not instantiate a
second translator. The previous broker's unconditional "interactive session
required" response is obsolete for installed language pairs on OS26+.

Public entry point:

    @MainActor
    HanlinAppleTranslationService().execute(
        request,
        session: actualSystemTranslationSessionOrNil,
        progress: { event in ... }
    ) async throws -> HanlinTranslationResult

The existing SwiftUI host obtains an interactive configuration using
HanlinAppleTranslationService.interactiveConfiguration(for:) and passes it to its
real .translationTask. Only the session from that task, whose
canRequestDownloads is true, can execute interactive requests. This service
does not create SwiftUI scenes or UI routing infrastructure.

| Operation | Native Apple call | Meaning |
|---|---|---|
| supported_languages | LanguageAvailability.supportedLanguages | Current native language list; no download |
| language_pair_status | LanguageAvailability.status(from:to:) | installed, supported or unsupported for a given pair |
| text_language_status | LanguageAvailability.status(for:to:) | Source detection plus availability; native errors remain distinct |
| session_readiness | TranslationSession.isReady, canRequestDownloads | Current readiness; not a promise that assets remain installed |
| translate_text | TranslationSession.translate(String/AttributedString) | Exact native response and aligned formatting |
| translate_batch | TranslationSession.translate(batch:) | Actual per-item progress, stable caller ordering |
| prepare_languages | TranslationSession.prepareTranslation() | Explicit native UI download consent/preparation |

All operation IDs use the translation. prefix and schema revision 1. The
catalog contains full request/response schemas and examples; host exposure is
decorated only when an actual binding exists.

## Native version and installation semantics

The package currently targets iOS27 and macOS26. Apple introduced the
installedSource initializer, native cancellation, readiness and
canRequestDownloads in OS26. Strategy selection and attributed text translation
require OS26.4. Each newer feature has a runtime guard on macOS26.

mode:installed is the default for translation/readiness. A sourceLanguage is
required; targetLanguage can be omitted so Apple uses the person's preferred
languages. The result reports the actual source and target languages returned by
Apple. An absent model throws language_assets_not_installed. This path neither
opens a view nor requests a language download.

mode:interactive requires the actual authorized host session. Source detection
is allowed when sourceLanguage is omitted. prepare_languages defaults to
interactive mode and cannot be made headless. Discovery never calls prepare.
The system does not provide byte/percentage progress for model preparation, so
the only preparation events are actual stage changes/readiness.

preferredStrategy can be lowLatency or highFidelity on OS26.4+. When omitted,
the native default remains in effect. The result reports the native preferred
strategy, which does not prove which model produced text: Apple can fall back
internally. There is no cloud translation fallback. No language is advertised as
installed or supported without the native availability result.

## Text, formatting, batching and cancellation

The wire contract supports inline presentation intents, links and
skipsTranslation using UTF-16 spans. Public OS26.4 value helpers
HanlinAppleTranslationService.makeAttributedText(_:) and spanValues(_:) let the
existing UI/SDK render or encode those spans through the same implementation.
They do not create sessions or perform translation. Surrogate halves and out-of-bounds ranges
are rejected before native work. Mixed RTL/LTR, emoji and combining marks are
retained. Overlapping inline intents merge; later explicit link/skip values take
precedence. Apple aligns formatting in the translated AttributedString. The
wire contract does not claim to encode arbitrary custom native attributes.

A batch uses one source language, as required by Apple. Caller identifiers can
repeat; exact input positions use requestIndex. Native streaming correlation
uses local indices and restores the caller's identifier. Progress is emitted
only after a real native response. Final responses are sorted in input order.

If the native batch produces some responses and then fails, completionStatus is
partial, failure carries the native error code/description, and responses
contains only completed items. No missing response is invented. A zero-response
native failure throws. A partial batch can be resumed by explicitly submitting
missing requestIndex values; it is never blindly retried.

Task cancellation calls TranslationSession.cancel and suppresses further
translation completion. If prepareTranslation has already returned successfully,
its actual preparation acknowledgment/readiness is retained despite late
cancellation. A native preparation error remains visible because assets may
already have changed; it is normalized to cancellation only when Apple itself
acknowledges cancellation. The supplied UI session belongs to the one invocation, because
Apple's cancellation affects work in that session and a cancelled session
cannot be reused. Headless calls own independent sessions. Native batches have
backpressure through awaited progress handlers. There are no application
quotas on text length, number of items, concurrency or model usage.

Model downloads may remain installed after cancellation; use native pair
availability to reconcile. An isReady result can become stale if the person or
OS removes models.

## Acceptance evidence

Authored, not yet run on the native source:

- HanlinAppleTranslationTests: invalid/null/unknown fields, Unicode boundaries,
  unbounded caller batches, exact catalog/DTO keys, actual Apple availability
  parity without downloads, actual native configuration and attributed-string
  mapping, session origin and pre-cancellation.
- AI_HLYTests/HanlinAppleTranslationNativeFixtures:
  actualInstalledTextAndBatchTranslationPreserveIdentityAndFormatting and
  cancellationAfterActualNativeBatchResponseSuppressesCompletion.
  These hosted fixtures require actual installed English and Spanish models.
  They translate known text, preserve a skipped formatted token, exercise
  concurrent sessions and cancel only after a real native response.
  A missing model is a failed prerequisite, not a skipped or mocked success.

Schema/source inspection and git diff --check are separate from native
compilation, model execution and host/UI acceptance. No native PASS is claimed
by this change.

## Primary Apple sources

- https://developer.apple.com/documentation/translation/translationsession
- https://developer.apple.com/documentation/translation/translationsession/init(installedsource:target:)
- https://developer.apple.com/documentation/translation/languageavailability
- https://developer.apple.com/documentation/translation/translating-text-within-your-app
- https://developer.apple.com/documentation/foundation/attributescopes/translationattributes

The exact Xcode27 installed Translation.swiftinterface was read for initializer,
strategy, attributed-response, batch, readiness and cancellation signatures.
