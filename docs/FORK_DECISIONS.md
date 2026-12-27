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

### The composer measures again when its width changes
- **What:** `MultilineInnerTextView` reports a new width after layout, and a height that waited for an older width
  is measured again instead of dropped.
- **Why:** UIKit can resize the box without a SwiftUI update. The height then stayed as measured for the old
  width. In Maayanot 11309 on iPhone the box stayed one line high around a quotation of three lines.
- **If undone:** text that wraps more after a resize is cut at the edges of the box.
- **Test:** `NativeMultilineTextEditorHeightTests`. `laterWidthChange` fails on the old code. The opening case
  passes on both, so it guards the behaviour but does not prove what happened in Maayanot.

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

### An unreadable shared store is named on the providers screen
- **What:** `loadFailure` keeps why the last read failed, and `APIKeysView` shows it with "Try again".
  `accessDenied` (no access at all) and `unavailable` (locked now) have different texts.
- **Why:** the read at start ignored its error, so a store that could not be opened looked like one without accounts.
- **Rejected:** clearing the rows after a failure. The account may still exist, and another key could answer.
- **If undone:** people add the same account again in each app and are not told why it does not appear.
- **Test:** `aStoreThatCannotBeReadSaysSoAndKeepsTheRows`.

### A key saved in one app is copied to the shared accounts only on request
- **What:** the provider's settings offer "Copy to the shared accounts". The provider then uses the shared account,
  and the private key stays and can be chosen again.
- **Rejected:** copying at start. Other apps would get a key nobody chose to share.
- **LAN is left out:** its address belongs to one device.
- **Test:** `copyingAPrivateKeyKeepsIt`.

### A new chat starts with the last model used
- **What:** Every host remembers it between launches. With shared accounts the store's value is used and updated.
  When that model or its account is gone, the chat opens without a model and says so.
- **Why:** Owner decision, 2026-12-24. Choosing the first model instead could charge another account.
- **Rejected:** keeping it in the database, which synchronizes between devices in the original app.
- **If undone:** each new chat goes back to the first model in the list.
- **Test:** `HanlinExternalCredentialSourceTests`.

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

- **Saved at once:** the placed draft is written into the row in the same step. SwiftUI may report one screen's
  appearance twice with no leaving between; the second time reads the row again, and the draft was gone.
- **Test:** `mountedScreenShowsTheDraftWithoutSendingIt`.

### A quotation is its own part of the message
- **What:** `initialQuotation` stands in `ChatRecords.quotationDraftData` until it is sent, then in
  `ChatMessages.quotationData`. `HanlinComposerCapabilities.messageText` and the exports put it before the question.
- **Why:** Owner decision, 2026-12-25: raw "> text" in the composer looked broken. No reply or quotation component
  existed here; `ChatSavedExcerpt` is a bookmark of an answer and `PromptCard` is an instruction.
- **Why written into the row, against the entry above:** the closing screen's late save touches only the text.
- **Rejected:** recognising "> " in the text. A reader may type it, and the source line has no mark of its own.
- **Rejected:** a tool attachment: it is refused by models without tools.
- **If undone:** raw marks in the composer, or a model that does not see what the reader asks about.
- **Before a release with iCloud storage:** two new optional fields for the CloudKit schema.
- **Test:** the quotation tests in `HanlinHostedConversationTests`.

### One bar for a chat inside the floating window
- **What:** `showsHeader: false` removes the panel's header. The chat's bar then shows the host's assistant name
  (`hanlinConversationBar`), and the host places `hanlinChatPresentationControls` in it.
- **Why:** Owner decision, 2026-12-25: two bars on two backgrounds. The default keeps the header, for other hosts.
- **Narrow column:** `combinesOptions` moves the options into the "…" menu. Seven items leave no room for the name.
- **If undone:** the double header returns; without the controls the side column cannot be closed.
- **Test:** `testTheColumnCanAlwaysBeClosedFromTheChatsOwnBar`.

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

### A host's old chats are imported once, by receipt
- **What:** `importHostedConversation` turns a host's own chat into a hosted chat. `HostedImportReceipt` (owner,
  conversation ID) is written in the same save. A receipt without its chat means the reader deleted it.
- **Why a receipt at import and not a mark at deletion:** a chat can be deleted by several routes, and each would
  have to remember to leave the mark.
- **Rejected:** keeping the emptied row as the mark: every lookup by ID would find it. UserDefaults or a file: not in
  the same save, so a crash between the two brings a deleted chat back.
- **Rejected:** writing the messages into the canonical model history. It needs runs and receipts that never took
  place here; the visible messages are already what the next question carries.
- **Too large:** the limit is that of the canonical history, 4 MiB, and such a chat is reported and not cut.
- **Unfinished answers** end with the notice of a stopped answer. Nothing is sent.
- **Tool results** are steps of kind `toolCall`: the activity list hides `result` steps. They are not sent to the model.
- **Dates** are nudged to be strictly rising and not in the future, because the chat sorts by date alone.
- **If undone:** deleted chats return at the next launch, or a continued chat is overwritten by its old copy.
- **Before a release with iCloud storage:** `CD_HostedImportReceipt` is a new record type for the CloudKit schema.
- **Test:** the import tests in `HanlinHostedConversationTests`.

## 2026-12-25: Conversation errors follow the app's language

- **Problem:** sending without a connected model showed "The selected original model is unavailable in this application
  context." in a Hebrew app. The text was fixed in `HanlinConversationControllerError`, outside every string table.
- **Decision:** the three texts of that error are keys of `HostedConversations` and say what can be done.
- **If undone:** the alert is English again in every language.
- **Test:** `conversationErrorsAreInHebrew`.

### An answer names a model only when one was recorded
- **What:** the line above an answer shows the recorded model, with the catalog's name when only its ID was saved.
  Without a record it shows no name (`HanlinModelDisplayName.answer`).
- **Why:** answers imported from a host's old chats often have no model. They were headed "Unknown", in English in
  every language.
- **Rejected:** naming the model chosen now. It did not write the old answer.
- **Test:** `HanlinModelDisplayNameTests.anAnswerWithoutARecordedModelHasNoName`.

### The model capsule gives up its own padding before it cuts the name
- **What:** where the name does not fit, `composerModelCapsuleLabel` uses smaller gaps inside the capsule and a
  slightly smaller letter. Where it fits, nothing changes.
- **Why:** owner decision: the model's name and icon are always visible. On a 402-point iPhone the row has no free
  width left beside the three buttons, and "Claude4.5-Sonnet" was cut a few points short.
- **Rejected:** smaller buttons (below the 44-point touch size); removing the arrows that say it opens a menu.
- **Limit:** a longer name is still cut on iPhone.

### A later screen of the same open chat takes over from an idle one
- **What:** `HanlinHostedConversation.attach` accepts another session owner while the earlier one is idle.
- **Why:** in Maayanot's sheet SwiftUI built the chat's screen twice. The first owner was still alive, so each
  question was refused with "The original account, Space, document or scene is no longer current."
- **Kept:** an owner that is still answering is not replaced, and another scene is still refused.
- **Rejected:** dropping the check. Two screens could then write one chat at the same time.
- **Test:** `aSecondScreenOfTheSameChatCanSend`.

- **Correction (2026-12-26):** this was only part of the cause. The box stayed too short after it because the lines
  were counted wrongly; see "The composer counts lines in the measured height".

### The composer counts lines in the measured height
- **What:** `visualLineLimit` gives the text container the height from `sizeThatFits` before it counts lines, in TextKit 2
  as it already did in TextKit 1, and then restores the container.
- **Why:** an editor that does not scroll has a container only as high as its box. When the text needed one more line than
  the box had, TextKit 2 left that line out. The count was then "incomplete", and the height fell back to two lines. Measured
  with the draft from Maayanot (reference, empty line, Genesis 1:3): needed 104 pt, published 60 pt, for every editor
  width from 180 to 216 pt, and in the hosting composer at every tested width from 300 to 398 pt.
- **If undone:** a draft present at opening loses its last line whenever the real width is narrower than the 240 pt of the
  first measurement and one more line is needed.
- **Rejected:** `invalidateLayout` before counting again. The container stays too low and the result is the same.
- **Test:** `countsLinesBelowTheBox` and `wholeDraftAtOpening` in `NativeMultilineTextEditorHeightTests` fail without it.

### Tool schemas are written with the number the tool declared
- **What:** `HanlinToolSchemaData.encode` writes the assistant's tool schemas; a Double is written as its shortest
  decimal.
- **Why:** JSONSerialization writes 0.1 as 0.10000000000000001. The hosted session compares schemas as exact
  decimals, so one media tool with the default 0.1 refused every message in a hosted chat
  ("HanlinHostSchemaValidation.Failure - 2").
- **Rejected:** comparing as Double. Two different large integers would then count as equal.
- **Test:** `HanlinToolSchemaDataTests`.

### What a reader sees when a hosted chat fails
- **What:** `HanlinHostError` has its text in Hebrew too; an error without a text of its own is shown as one general
  sentence (`HanlinHostedText.message(for:)`). A provider's refusal of the key, credit, model or rate, and a fault
  of its service, have texts of ours; other answers of a provider are shown as they came.
- **Why:** the Hebrew chat showed English sentences and "HanlinHostSchemaValidation.Failure error 2".
  A refused key was "invalid x-api-key", and some providers repeat a part of the key in that answer.
- **Rejected:** a string catalogue for `HanlinHostContracts`. The module has no resources and also builds on Linux.
- **Test:** `everyRefusalHasAHebrewTextWithoutATypeName`, `aSendErrorNeverShowsATypeName`.

### A low window keeps the composer's lower edge
- **What:** `HanlinChatView` gives its stack the window's height with bottom alignment.
- **Why:** at the lowest height of a host's sheet (240 pt) a waiting quotation made the composer taller than the
  window. SwiftUI centred the overflow, so the send button left the screen.
- **Rejected:** hiding the quotation or raising the window. Both change what the person chose.
- **Test:** `aComposerTallerThanTheWindowKeepsItsLowerEdge`.

### The side column builds its chat when it opens
- **What:** `HanlinPresentationModifier` leaves a surface without a chat while it is closed.
- **Why:** SwiftUI calls `onAppear` of a hidden inspector when the host appears, and not again when it first opens. Measured
  in a small app with this module: the column appeared 3 s before the window opened, and not at the first move to it.
- **If undone:** the first move of a new chat to the column shows an empty page without the draft.
- **Rejected:** fetching the messages again when the relationship is empty, or refilling an empty page later. Both leave a
  second hidden chat screen alive with an old draft, which it can save over the new one.
- **Test:** `theSideColumnBuildsItsChatOnlyWhenItOpens`.
