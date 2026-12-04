# Native Contacts presentation

## Scope and current gates

This leaf adds exact-contact presentation and explicit access management to the
original Hanlin NativeApp platform. It is a source checkpoint, not a completed
App, simulator, account, or device acceptance claim.

- Source branch: `hanlin/completion-contacts-ui-a88b616f`.
- Base: local a2eb990d68e0a336d2875c42eefe8a1c7af249ea, public c4593404825987e4803266522d8102ce7a6ab238.
- Root's three existing module-internal Contacts seams were consumed from
  a769bc3e91a462ad652e1a06c610d54891fe5fa6 as isolated local
  b044612f349fc5322203a6b747036849825f32d7. Their authority logic is unchanged.
- Native component suite: eight new methods, intended fifteen parameterized
  executions. NOT_RUN at this checkpoint. Both admission attempts exited before
  xcodebuild because another project had live compiler jobs.
- Original App suite: twelve new methods, including four route-injection
  arguments. NOT_RUN; no replacement App/Host/session types are used.
- Prior Contacts ten methods / thirty-eight native cases are preserved and
  reused. Existing execute, CRUD, field conversion and patching bodies are
  byte-identical; those cases have not been rerun.
- Native picker interaction, permission prompts, limited-access UI, real
  historical/deleted contacts, multi-window behavior, physical device,
  VoiceOver, and rendered Hebrew/English acceptance remain NOT_RUN.
- No user-contact-store mutation is used for tests.

The canonical evidence directory is
`/mnt/development/projects/evidence/hanlin-completion-a88b616f/contacts-ui`.
Native source manifests distinguish actual Git sources from the one generated
component Package.swift harness. That harness does not stand in for the App.

## Original service and exact identity

The existing HanlinAppleContactsService actor keeps its existing private
CNContactStore. A new native-only entry point fetches an immutable native
CNContact through that same store:

```swift
public func contactForNativePresentation(
    _ request: HanlinAppleContactPresentationRequest,
    keysToFetch: sending [CNKeyDescriptor]
) throws -> sending CNContact
```

HanlinAppleContactPresentationRequest is immutable and validates the original
typed get request. It retains the exact identifier without a name search,
normalization, URL reconstruction or fallback to another record.

The new fetch path checks cancellation and actual CNContactStore authorization
before the read and again after it. Only authorized or limited access is
accepted. A not-determined state is denied without invoking requestAccess.
The returned contact must have the exact requested identifier and every required
key. A unified lookup resolving a linked/replaced identifier does not silently
open a different record.

Existing execute(_:) behavior, including its prior authorization flow, is
unchanged. The new viewer never calls that implicit-prompt read path.

## Original Host and native UI

The new broker extension exposes:

```swift
@MainActor
public func prepareContactPresentation(
    _ request: HanlinAppleContactPresentationRequest,
    context: HanlinHostCallContext
) async throws -> HanlinAppleContactPresentation
```

It invokes the original requireCapability("contacts") and
requireAppleOperation("contacts.get") checks, requires the original
canPresentUI context, and uses the existing contactsService. No JSON parameter
can configure a Contacts store, native required-key descriptor, session, or grant.

The MainActor caller supplies Apple's
CNContactViewController.descriptorForRequiredKeys(). The presentation copies the
actual native contact into an immutable native snapshot. Its actual
CNContactViewController is read-only: editing, contact actions and linked-contact
navigation are disabled. No DTO-to-contact reconstruction is used.

A UIViewControllerRepresentable embeds the real Apple controller inside the
original NativeApp scene. It clears its child controllers when dismantled and
replaces the native controller when the validated snapshot changes. It does not
select a process-global foreground window or introduce a scene registry.

## Routes and registrations

Stable integration symbols:

| Purpose | Symbol |
| --- | --- |
| App identity | HanlinAppleContactsRoute.appID = "hanlin.apple.contacts" |
| Exact contact route | try HanlinAppleContactsRoute.route(identifier:) |
| Access screen | HanlinAppleContactsRoute.accessRoute() |
| Native module | HanlinAppleContactsNativeAppModule() |
| Canonical registration | HanlinAppleContactsRegistration() |
| Compiled provider | HanlinAppleContactsMiniAppProvider() |

The exact-contact route carries only identifier and opens the "contact" screen.
The access route opens "access" with an empty payload. Unknown payload keys,
operation replay, serialized authorization and mismatched app/screen identities
are rejected. Root owns the existing module/provider registries and central
native-tool action bindings.

Only actual contact records from the original service should receive the contact
Open action. Group and container identifiers must not be routed as contacts.
Opening a historical route always performs a fresh exact lookup.

## Explicit access and limited authorization

Opening the app, refreshing it, or returning to the foreground reads only the
current native authorization status and, when already allowed, the exact
selected contact. None of those paths requests authorization.

The explicit Request Contacts access button is the only path to the original
contacts.request_access operation. Production checks the original App usage
description before asking the OS. An inactive permission dialog does not trigger
a duplicate request. A native permission result is retained as a receipt after
late cancellation, while contact data remains withheld.

The original CNContactPickerViewController chooses an identifier. Its one-time
snapshot is never promoted into persistent store authorization and is not used
as the displayed contact. The original service must successfully refetch that
identifier with current access. With limited access, an unshared selection stays
unavailable and the user can manage the shared set explicitly.

The public SwiftUI contactAccessPicker is offered only for current limited
access. Its completion reports additions, not removals. An empty callback
therefore invalidates the old snapshot and refreshes actual access; it is not
treated as proof of cancellation or unchanged permission.

Closing/changing the original NativeAppSession, real backgrounding, a store
change notification and access-management dismissal invalidate the displayed
native contact. In-flight work is tracked by the original session; late results
cannot populate another session or revive a stale snapshot. Foreground recovery
performs a fresh read without replaying a permission operation.

## Localization

All new screen labels use the existing RuntimeL10n.appleNative(_:) helper and
AppleNativeLocalizable table. The parent integration owner receives twenty-four
English/Hebrew entries in CONTACTS-LOCALIZATION-EN-HE.json. This leaf does not add
a second bundle or localization helper. Actual RTL/LTR and VoiceOver behavior
must be checked in the original App gate.

## Evidence and remaining acceptance

The focused native suite uses actual CNMutableContact/CNContact objects,
CNAuthorizationStatus values, CNContactViewController and the original service.
It checks invalid identity, two equal names with different native identifiers,
missing required keys, immutable viewer snapshots, read-only controller flags,
authorized/limited versus denied/not-determined states and cancellation before
store access. It never saves contacts.

The original App tests cover route authority rejection, passive access-screen
opening, exact original reads, permission revocation during an awaited read,
session closure, background/store-change invalidation, empty limited-access
callbacks, picker versus persistent permission, wrong prepared identity, one
explicit permission request across inactive state, late permission receipts,
and original Host rejection of headless presentation.

Source-only checks and component evidence must remain separate from real
NativeApp execution. Full original App acceptance, system UI, live contact
access and TestFlight are owned by the existing integration/release pipeline.

## Apple API references

- [CNContactViewController](https://developer.apple.com/documentation/contactsui/cncontactviewcontroller)
- [Required contact-view keys](https://developer.apple.com/documentation/contactsui/cncontactviewcontroller/descriptorforrequiredkeys())
- [Contact access picker](https://developer.apple.com/documentation/swiftui/view/contactaccesspicker(ispresented:completionhandler:))
- [CNContactPickerViewController](https://developer.apple.com/documentation/contactsui/cncontactpickerviewcontroller)
- [Accessing the contact store](https://developer.apple.com/documentation/contacts/accessing-the-contact-store)
- [Contact Access Button and picker behavior, WWDC24](https://developer.apple.com/videos/play/wwdc2024/10121/)

These APIs were checked against Apple's documentation and the installed iOS
27.0 SDK. Source/header inspection is not a claim that a live user permission
flow has been exercised.
