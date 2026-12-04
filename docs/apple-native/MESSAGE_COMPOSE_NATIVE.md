# Native mail and message composition

## Source scope

This continuation implements the APPLE-NATIVE-TOOLS-01 MessageUI requirement in the original HanlinScriptDeviceServices package and the original NativeApp/Host system.

The isolated source branch is hanlin/completion-message-compose-a88b616f, initially based on e6ab9af0f821dcddf8a7ae67e60c49f259093a25. The original bounded resource helper d9c861c5eecdbc60f6a7d62e88db385020e652fa is adopted as 794a3cea48dbb8ca7bde0b6eea1834fadea779aa. MessageUI does not edit that helper or create a second file store, permission engine, scene registry, mail transport or SDK.

Central broker dispatch, builtin tool bindings, global catalog registration and localization remain separately owned integration work. Existing MailUI/MessageUI scripting declarations are preserved; their runtime binding is not claimed by this leaf.

## Native contracts and visible continuation

The immutable HanlinAppleMessageComposeRequest supports:

| Operation | Native behavior |
| --- | --- |
| message_compose.capabilities | Fresh passive canSendMail/canSendText/canSendSubject/canSendAttachments observations. |
| message_compose.prepare_mail | Create an unpresented MFMailComposeViewController with the validated draft and authorized attachment bytes. |
| message_compose.prepare_message | Create an unpresented MFMessageComposeViewController after checking supported subject and attachment capabilities. |

HanlinAppleMessageComposeService.prepare(_:authorizedInputs:) returns HanlinAppleMessageComposePresentation, which owns the real native controller and delegate. It has viewController, receipt, completion and invalidate() surfaces. It never presents or invokes Send.

The original Host extension prepareMessageComposition(_:authorizedInputs:context:) checks the original message_compose capability, operation allowlist and canPresentUI before and after asynchronous attachment preparation. Files are additionally required when attachments are declared. The caller's original context, app/session identity and userGesturePresent value remain unchanged.

The native route is:

- appID: hanlin.apple.message-compose
- screen: compose
- sole payload key: requestJSON

HanlinAppleMessageComposeRoute.route(request:) seals the validated request as JSON. A route cannot contain raw files, absolute paths, permission claims or a caller context. The generic NativeApp entry has no initial draft and offers an empty native mail/message composer. It does not implement a competing editor.

NativeApp symbols are HanlinAppleMessageComposeNativeAppModule, HanlinAppleMessageComposeRegistration and HanlinAppleMessageComposeMiniAppProvider. The route is available under the same general compilation conditions as other original native routes; native UI/service implementation is iOS with MessageUI, excluding Mac Catalyst.

Opening, rendering, refreshing and returning to foreground only read passive availability. An explicit button calls preparation. Actual presentation is bound to the original open NativeAppSession, visible foreground scene and current prepared request. The user's Send/Save/Cancel choices are exclusively Apple's controls.

## Attachment authority and bounded IO

An attachment contains inputIndex, fileName, typeIdentifier and optional mimeType. Indices must be unique and contiguous. They select already authorized HanlinAppleResourceInput values supplied by the original Host; they are never filesystem locators.

A serialized draft is insufficient to read an attachment. The visible NativeApp asks the user to choose each requested file with the current native file importer and passes that granted URL only as a native value. Selection is cleared on backgrounding or session closure. JSON is never converted to an absolute URL or a new grant. No bytes are stored in a route or a new copy store.

The service validates UTType against the real framework, preserves file bytes and filenames, and uses the original HanlinAppleResourceAccess.snapshot with maximumByteCount set before copying. Each read receives min(10 MiB, remaining aggregate budget); the aggregate maximum is 25 MiB. Resource coordination, per-read cancellation, hard size admission and cleanup are implemented by the adopted original helper. Only call-owned temporary snapshots exist; native composers receive bytes.

Other limits are 16 attachments, 100 total recipients across To/Cc/Bcc, 1024 UTF-8 bytes per recipient/subject, 262144 body bytes and 524288 wire bytes. Recipient header control characters and filename paths are rejected. Apple remains responsible for editing/interpreting recipient addresses and checking configured accounts.

Unsupported requested message subjects or attachments fail before presentation. Native attachment rejection does not open a partially populated draft.

## Receipts and lifetime

| Status | Meaning |
| --- | --- |
| prepared | Native controller and validated draft have been prepared; this is not proof of presentation or submission. |
| cancelled | Actual native delegate reported cancellation. |
| saved | Native mail delegate reported a saved draft. |
| sent | Native delegate accepted/queued submission; recipient delivery is not known. |
| failed | Native delegate reported failure, with error domain/code when supplied. |
| interrupted | Host closed/backgrounded before receiving a native result; no native cancellation or delivery is invented. |
| unknown | A future native enum result was not recognized. |

Every receipt has recipientDeliveryConfirmed=false and automaticRetryAllowed=false. The first actual native delegate result is preserved. If a late native result is still observed after a host interruption, it supersedes the earlier unknown outcome. Error localized text is not copied into receipts.

Backgrounding and session closure cancel pending preparation, discard attachment bindings and dismiss the owned composer. Returning to foreground does not replay the draft. Closing a composer does not automatically create or send another one.

## Verification state

The source defines 21 new focused native methods / 42 planned executions. These exercise strict immutable requests, UTF-8/header/index limits, actual MessageUI enum mapping and passive availability, actual UTType metadata, bounded native Data/file attachment resolution, aggregate/per-file caps, and cancellation before resource or controller access.

A separate original App suite defines 15 methods / 20 planned executions using the real NativeAppSession/route/Host types. It covers passive launch, explicit single preparation, no replay after background/session closure, current-session attachment selection, headless Host rejection, metadata and native registration. Lifecycle closures observe admission/cancellation; they do not replace native controllers or claim live-account behavior.

Native execution, Apple typechecking, original App/UI, signed-device/account behavior and sending remain NOT_RUN at this source checkpoint. No composer is displayed or used to submit messages during preparation. Prior Contacts, Music, Calendar and Notification suites are not rerun. Execution belongs to the existing shared native queue; preparing or staging the exact source packet is not execution.

## SDK sources

The implementation was checked against the installed iPhoneSimulator27.0 MessageUI headers on 2026-12-04:

- MFMailComposeViewController.h SHA256: f12a5b19508c887e5360281ef9c35bfc693816f01533d5f3539a56a89586b236
- MFMessageComposeViewController.h SHA256: 80d09bb7a3b01aa3c450a41843de12b01fce4be313a6b6c09b9250014953fa1e

Apple references:

- https://developer.apple.com/documentation/messageui/mfmailcomposeviewcontroller
- https://developer.apple.com/documentation/messageui/mfmessagecomposeviewcontroller
- https://developer.apple.com/documentation/messageui/mfmailcomposeresult

## Swift6 native delegate conformance

The actual iOS27 component gate03 rejected the implicit isolation of both MessageUI delegate conformances before any tests. Each conformance is now explicitly MainActor-isolated, matching the existing MainActor presentation/controller ownership and the installed compiler guidance. Delegate behavior, result distinctions, source assertions and all authorization checks remain unchanged. No preconcurrency escape or unchecked Sendable conformance is used. The failed receipt is retained; later native results are recorded separately.
