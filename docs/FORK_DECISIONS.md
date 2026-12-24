# Fork decisions

Deliberate choices in this SDK that a later change could undo by mistake. Read the entry for an area before
you change it. Each entry gives: what, why, what breaks if it is undone, where, and the test that guards it.

## Host colours

### The embedding app's colours reach every Hanlin screen
- **What:** `HanlinHostColors` holds optional colours for the screen, cards, text, separator and accent. A host
  sets it once with `.hanlinHostColors(_:)`; `HanlinBridgeAppearance.colors` carries it for the bridge views.
  Lists and forms are `HanlinHostList` and `HanlinHostForm`. A brand or system colour in a view is written as
  `HanlinHostStyle.accent(or: .hanlinHLBlue)`: the host's colour, or the original.
- **Why:** Owner decision, 2026-12-22: the SDK inherits the host app's colours, in settings and every other
  screen. A host cannot do it from outside, because SwiftUI ignores a row background applied to a list.
- **If undone:** White cards and blue controls inside a host with its own palette. A new screen that uses plain
  `List`, `Form`, `.hanlinHLBlue` or `systemBackground` has the same fault.
- **Section headers and footers** end with `.hanlinHostSecondaryText()`, because the system's grey is about 3:1 on
  a beige page. A new section must do the same; a plain `Section("Title")` keeps the system grey. Menus are left
  out: the system draws their titles.
- **Primary text in general lists** stays the system's label colour. A foreground style on a whole list may also
  recolour its buttons, so it would have to be set on each text. A host whose text is not the label colour sees
  the difference.
- **Nil is the original look.** Every value is optional and nothing is applied for nil, so other apps do not change.
- **Not covered on purpose:** errors, warnings, status colours, swipe actions, provider logos, code and search
  highlighting, camera overlays, colours a user picks for a chat.
- **UIKit boundaries:** a `UIHostingController` starts a new environment. `HanlinModelHostedView` and
  `HanlinMessagePreviewPresenter.Style` pass the colours by hand; a new boundary must do the same.
- **Order in chat:** an explicit `HanlinChatAppearance`, then the `HostSurfaceDescriptor`, then the host colours.
- **Where:** `Packages/HanlinPlatform/Sources/HanlinPlatformContracts/HanlinHostColors.swift`. It is there, and not
  in the bridge, because every Hanlin UI module already depends on that package.
- **Test:** `HanlinHostColorsTests`, `HanlinHostColorsMountedTests`, and the appearance tests in
  `HanlinBridgePresentationTests`.

### A wrapped value in the connection settings starts at the leading edge at accessibility sizes
- **Affects every app:** this is not tied to host colours. Every app that shows the connection settings gets it,
  at accessibility text sizes only. At other sizes nothing changes.
- **What:** `HanlinBridgeSettingsView.valueAlignment` is leading there and trailing otherwise.
- **Why:** `LabeledContent` puts the value under its label at those sizes. With trailing alignment the first line
  of a long device name looked indented.
- **If undone:** The Device row looks broken at large text.
- **Test:** none; it is a visual check.

### The connection status is one line
- **What:** The status value in the connection settings is one `Text` with its symbol inline, not a `Label`.
- **Why:** Seen in Maayanot's fourth integrated app (iPad, Hebrew): a `Label` as the value of `LabeledContent`
  drew the status row about three lines tall, with an empty band under "כבוי" and a short separator. Every
  host shows this row, so the fix belongs here.
- **If undone:** the tall status row with its empty band comes back in every app.
- **Where:** `HanlinBridgeSettingsView.connectionSection`. VoiceOver reads the status text, not the symbol name.
- **Test:** none; to be checked on a simulator screenshot (the cause is inferred from the code).

### The host gives the assistant's and the app's names
- **What:** `HanlinHostNames.current` (HanlinLocalization) holds the two names the SDK's own sentences insert:
  the assistant, and the app as iOS Settings lists it. Both default to "Hanlin", so a host that sets nothing
  keeps its names.
- **Why:** The owner saw the old name in Maayanot and asked for one place to change it.
- **Covered:** the sentences Maayanot can reach: MCP install, package import, prompt caching, the Keychain
  notice, the alarms add-on, and the compact assistant's prompt. The help pages, the camera and notification
  intents and the runtime tool descriptions are not shown there and still say Hanlin.
- **Not covered on purpose:** Hanlin AI and Hanlin MiniApps where they name those separate apps, model provider
  names, file formats and identifiers.
- **Hebrew:** three alarm sentences were reworded in every host, because a Hebrew prefix joins a Hebrew name
  without a hyphen.
- **If undone:** a host with its own name for the assistant shows "Hanlin" in those screens again.
- **Test:** `HanlinHostNamesTests`.

### The chat sheet opens on the side of its button
- **What:** The default placement is trailing. The edge is swapped only when the host's SwiftUI content runs in
  another direction than the app itself (`sheetPlacement(content:app:)`).
- **Why:** In Hebrew the sheet opened on the right, away from its button on the left. The system resolves the edge by
  the app's direction, so leading was the right side there.
- **Rejected:** 528a04929 (2026-12-16), which swaps the edge for every right-to-left host. It suits an app that the
  system runs left to right with Hebrew content; in an app that runs in Hebrew, as Maayanot does, it brings the
  sheet back to the right. That fix and 267597934 also never reached the branch Maayanot uses.
- **If undone:** the sheet covers the start of the text in Hebrew, on the side opposite its button.
- **Test:** `testTheSheetOpensOnTheTrailingSideInEveryKindOfHost`.

### The chat sheet has no close button
- **What:** The sheet closes by pulling it down from its grabber, or with VoiceOver's escape gesture. The side
  column keeps a plain, quiet button, because it has no such gesture.
- **Why:** Owner decision, 2026-12-24: the X was not nice to look at and the sheet does not need it.
- **If undone:** a glass X returns to a header that already has a grabber.
- **Also:** the panel is an accessibility container. Without that its identifier replaced those of the buttons in
  its header, so no test could find them.
- **Test:** the host's UI tests close the sheet by pulling it down.

## Providers and models

### A provider can use an account from the host's shared store
- **What:** A host passes `externalCredentials` to `HanlinApplicationConfiguration`. A provider row then keeps only
  the account's reference, and `HanlinAppProviderCredentials.resolve` reads the key from the host at each request.
  Without a source nothing changes.
- **Why:** Owner decision, 2026-12-24: accounts are added once and used by every iTorah app. The SDK kept its keys
  per app, so its own screens could not show them.
- **Never another key:** a removed account, an unapproved address or a locked store is an error. The row keeps its
  reference, because clearing it would let the old private key or another account answer.
- **A private key stays** in use until the person picks an account or types another key, and is kept after that.
- **Several accounts of one provider:** one is active at a time, because requests find their provider by
  `company`. Without a default the person chooses.
- **Models:** only what changed in the store since the last read is applied, so a model hidden here stays hidden.
- **Compact extension:** its file carries a key or a Keychain handle of this app. With a shared account it is
  cleared, and the extension has no assistant until it can read the shared store itself.
- **Rejected:** copying shared keys into the SDK's Keychain (a removed or changed key would live on); a row for each
  account (the original request code depends on the built-in `company` names); moving the SDK database to the App
  Group; a dependency on the shared store's package (hosts outside iTorah have none).
- **If undone:** rows with a reference lose their key, and accounts must be entered again in each app.
- **Where:** `HanlinExternalCredentialSource.swift`, `HanlinExternalAccounts.swift`.
- **Test:** `HanlinExternalCredentialSourceTests`.

### A new chat starts with the last model used
- **What:** Every host remembers it between launches. With shared accounts the store's value is used and updated.
  When that model or its account is gone, the chat opens without a model and says so.
- **Why:** Owner decision, 2026-12-24. Choosing the first model instead could charge another account.
- **Rejected:** keeping it in the database, which synchronizes between devices in the original app.
- **If undone:** each new chat goes back to the first model in the list.
- **Test:** `HanlinExternalCredentialSourceTests`.
