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

### The source reader shows clean text, the reference, and the library's commentaries
- **What:** `TorahSourceReaderView` shows the text without its HTML markup (`TorahDisplayText`), the written
  reference instead of the line number, and the commentaries the library links to the line. It loads again when
  another source link arrives while it is open.
  Links are named in Hebrew, give their place in the book, and a passage linked twice is listed once.
  Tapping one opens its whole text. The
  whole source reads from the right.
- **Why:** Opening the shared Otzaria library in the simulator showed tags inside the verses, "2" instead of
  the reference, no commentaries, and the previous book's text under the new title.
- **Kept:** the providers still return the text exactly as stored, for the tools that check quotations.
- **If undone:** those four faults return.
- **Test:** `TorahCommentaryReadingTests`.
