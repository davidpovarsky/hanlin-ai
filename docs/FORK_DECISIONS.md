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

## Hosted chats

### A saved chat belongs to its host, not to the open book
- **What:** `openHostedConversation` recognises a chat by its ID and the host's namespace
  (`HanlinHostedConversation.ownerDigest`). The document, selection and revision are not part of it.
- **Why:** 183775d7b hashed them too, so a saved chat was refused as soon as the reader moved to another book.
- **Permission** is not in the saved row at all. Each session brings its own `validate` and `services`, and an
  earlier session of the same chat admits nothing after it is closed.
- **Rejected:** accepting the old digest as well. This branch never wrote one. A host built from the other branch may
  hold such chats, and they are refused here; it would have to convert them.
- **Storage is a separate check:** a chat whose model history the host keeps in its own store is not opened from
  the SDK's, or the other way round. The messages would show while the model knew nothing of them.
- **If undone:** every change of book loses the chat.
- **Test:** `HanlinHostedConversationTests`.

### The host's draft waits in the mounted composer
- **What:** `initialDraft` is handed to the composer when it appears, once, and only if it is empty.
  `initialDraftPlacement` tells the host whether it was placed or the reader's own draft was kept.
- **Rejected:** writing it into the row when the chat opens. A closing screen saves its draft late, after the
  sheet's animation, and erased the new one. For the same reason a closing screen no longer saves once another
  screen of that chat is open.
- **If undone:** a quotation sometimes vanishes, or replaces what the reader was writing.

### One Connect action when no model is ready
- **What:** a hosted chat shows one row with "Connect", which opens the SDK's providers screen. Afterwards the
  chat takes its saved model, or the default one if it never had any.
- **Rejected:** the earlier menu with providers and models. No model works before a provider is connected.
- **If undone:** an error alert on opening, and a composer without a model after connecting.

### A tapped link or source is offered to the host first
- **What:** `hanlinOpenSource`. Without it nothing changes; when the host returns false the SDK opens the link.
- **Why not only `openURL`:** the chat replaces that action to use its own browser, so a host's was never asked,
  and it carries neither the title nor the reference.
- **UIKit boundaries:** the handler is an environment value, so a new `UIHostingController` must pass it on.
- **Test:** `tappedLinkGoesToTheHostFirst`, `chatLinksAskTheHostAndStayUnchangedWithoutOne`.

### Hosted chats stay out of the application's own lists
- **What:** `ListView`, the canvas library and `conversations()` skip them; `HanlinHostedConversationListView`
  shows one host's chats. A chat that was opened but never written in is not listed.
- **If undone:** rows in the full app that cannot be opened there.
- **Test:** `historyListsOnlyThisHost`.

### Send is an arrow in every composer
- **What:** `arrow.up.circle.fill` where a filled triangle stood: the shared `HanlinChatSendButton`, the camera
  screen, the web address row in knowledge writing, and the two canvas edit buttons.
- **Why:** Owner decision, 2026-12-24: the triangle reads as "play", and the full conversation already used an arrow.
- **Not changed on purpose:** the triangle in voice input stops a recording, and the downward ones in the quick
  tools do not send a message.
- **If undone:** the same action has two different icons again.
- **Test:** `HanlinChatSendButtonTests`, `Scripts/SDK/tests/test_composer_source_contract.py`.

### The composer always shows the model's own name and icon
- **What:** The capsule draws `presentationName` (the identifier when there is no display name) and the icon from
  `HanlinComposerModelCapsule`, which ends in one that exists: `defaultIcon` for an unknown company or a missing
  asset, `circle.dotted.circle` for a missing symbol.
- **Why:** Owner decision, 2026-12-24. A person must see which model answers. An empty symbol name, which is the
  stored default, drew an empty space. The two texts without a model were looked up in the host's bundle, so other
  apps showed them in Chinese.
- **Rejected:** showing the assistant's name there.
- **If undone:** a capsule without an icon, or in Chinese, comes back in some hosts.
- **Test:** `HanlinComposerModelCapsuleTests`, `modelCapsulePlaceholdersAreTranslated`, and the source contract above.

### The opening: Navon's wave and the four tiles of the MiniApps app

- **What:** On a full launch Navon draws its wave from right to left, two stars light up, and a greeting for the hour
  appears. The MiniApps app puts its four tiles in place. 0.85 s and 0.7 s. The MiniApps app's opening stays while the
  storage is prepared, says so after 1.6 s, and leaves after 6 s at the latest. A tap skips it. With Reduce Motion the
  finished picture only fades in.
- **Why:** Owner request: an opening that suits each app, as in Nook (2026-12-25).
- **Not played:** on return from the background; in a second window; when a link, a widget, a notification or a shortcut
  opened the app (then only the launch colour stays until it is ready); when tests launch the app with arguments, unless
  `-AppOpening` is one of them.
- **Why this way:** a window of its own leaves the app's screens untouched, and Core Animation keeps moving while the
  app's own preparation holds the main thread, where a SwiftUI animation would stand still. The movement starts at
  `willEnterForeground`, because some apps begin that work before `didActivate`.
- **Launch screens:** Navon's no longer shows the logo, which would jump when the drawing begins. The MiniApps app's is
  written in its `Info.plist`, because a generated one cannot have a colour.
- **If undone:** return the logo to Navon's launch storyboard, and `INFOPLIST_KEY_UILaunchScreen_Generation` to the
  MiniApps target.
- **Where:** `AI_HLY/AppOpening.swift` (the same file in every iTorah app; also a member of the HanlinMiniApps target),
  `AI_HLY/AppOpeningArt+Navon.swift`, `HanlinMiniAppsApp/AppOpeningArt+MiniApps.swift`, one line in each app's `init`.
  The framework has none, so hosts of the SDK are unaffected.
