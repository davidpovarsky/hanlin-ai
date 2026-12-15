# Shared host surfaces — version 1

`HostPresentationDescriptor.surface` describes the current app's appearance. Apply
the same `HostSurfaceDescriptor` to an app's conversation history and its original
Hanlin chat with `hanlinHostSurfaceStyle(_:)`. An absent or unsupported descriptor
retains the original Hanlin values; no default brand palette is invented.

The descriptor carries a display title, native symbol, optional semantic sRGB
colors, native material, directional insets and six typography roles: body,
headline, source, code, metadata and composer. A host supplies its real existing
colors and font choices. The native `hanlinHostSurface` environment exposes these
tokens to history rows and trusted host slots. SwiftUI consumers read the merged
`HanlinChatAppearance`, where explicit fields take precedence over surface
defaults. The original Markdown renderer, native multiline editor and native
search field resolve their `UIFont` values separately from the typed host
descriptor. Opaque SwiftUI `Font` fields such as `bodyFont`, `composerFont` and
`codeFont` do not override those UIKit fonts. The existing original
`hanlinMarkdownConfiguration` transform runs after typed host fonts and remains
the final Markdown configuration override. Original bubble geometry, composer
behavior, activity, animation, selection, renderer implementation and effect
handlers are retained.

```swift
historyOrOriginalChat
    .hanlinHostSurfaceStyle(hostDescriptor.surface)
```

Inside a history or host-slot view:

```swift
@Environment(\.hanlinHostSurface) private var hostSurface

Text(conversation.title)
    .font(hostSurface.font(for: .headline) ?? .headline)
```

The original twelve-parameter `HanlinChatAppearance` initializer and
seven-parameter `HostPresentationDescriptor` initializer retain their exact
declarations, including defaults and named/typed initializer references. They
forward to expanded overloads with absent new tokens. Expanded overloads require
an explicit `conversationBackground:` or `surface:` argument (which may be `nil`)
so existing calls remain unambiguous.

## Defaults, accessibility and lifecycle

- Every absent color/font is an override absence, preserving the original value.
- Light, dark and increased-contrast palettes are separate. Missing dark colors
  inherit Hanlin's native dark appearance, never a light-only host palette.
- Semantic system text styles scale with Dynamic Type. An optional local font
  uses a PostScript name and a finite base size, scales relative to a semantic
  text style, and is used only if UIKit/AppKit finds it locally. No font download
  or registration occurs here. The host owns licensing and prior registration.
- Leading/trailing spacing preserves the current layout direction. The modifier
  does not force locale, Dynamic Type size or layout direction.
- Native materials are suppressed for Reduce Transparency; an explicit opaque
  background remains available.
- The per-view modifier has a stable identity when the host changes or becomes
  unavailable. It neither stores a global appearance nor rewrites a user's draft.
- Unknown symbols use the native `app` symbol. Unknown descriptor versions or
  invalid finite spacing/font metadata produce the original surface fallback.

## Profiles and historical messages

`HostPresentationDescriptor.contentProfiles` optionally maps a content kind
(`generic`, `torah`, `documents`, `research`) to an existing, pinned
`PresentationReference`. The original `ProfileResolver.resolve` API is retained.
The new overload with `contentKind:` uses this precedence:

1. Explicit conversation assignment.
2. The host's matching content binding.
3. The host's original default profile.

The selected reference still passes the existing profile, shell, catalog,
render-target and capability intersection checks. Conflicting defaults fail
with `duplicateRegistration`; an unavailable selected profile remains an error.
Neither appearance nor profile registration grants permission.

Current host surfaces are not added to `ResolvedPresentationProfile` or message
snapshots. Historical semantic/catalog versions therefore remain pinned while
the current host provides colors and typography. Unsupported renderers retain
the original fail-closed behavior. Existing trusted SwiftUI slots and bounded
component catalogs remain the only extension mechanisms.

The original consumers use the same six roles:

| Role | Original consumers |
| --- | --- |
| body | Inherited SwiftUI text, Markdown paragraphs/lists/quotes/tables/links, native search field |
| headline | Markdown headings and tool activity titles |
| source | Markdown citations, source button title and source list rows |
| code | Markdown fenced and inline code |
| metadata | Code-block chrome, source counts and tool activity status |
| composer | The canonical chat's SwiftUI composer slot and original native multiline editor |

`HanlinChatView` also consumes the optional background for its existing composer
backdrop. UIKit consumers resolve `HanlinHostSurface.uiFont(for:dynamicTypeSize:)`
directly from the typed descriptor; they do not introspect or rescale an opaque
SwiftUI `Font`. Registered custom faces are scaled once with `UIFontMetrics`
using the requested semantic style and current Dynamic Type category. Missing
local faces use the semantic system design. The original Markdown configuration
transform runs last, preserving explicit renderer overrides. Absent roles keep
the exact original per-component fonts, including the original heading hierarchy.
The native editor changes its existing font in place only outside marked-text
composition; draft ownership, selection, focus and callbacks remain unchanged.

## Verification contract

`HostSurfaceDescriptorTests` covers old descriptor decoding, optional defaults,
round trips, invalid metadata, light/dark/contrast resolution, profile precedence,
registry rejection, capability intersection and historical snapshot preservation.
`HanlinHostSurfaceStyleTests` mounts the actual SwiftUI modifier and canonical
chat in a UIKit host to verify independent embeds, draft retention across host
changes, restored nil defaults, explicit overrides, direction, Dynamic Type and
native UIKit contrast traits. The public surface resolver separately verifies
Reduce Transparency suppresses materials without removing opaque host tokens.
The mounted surface reads the actual system accessibility setting. OS-level
Reduce Motion/Reduce Transparency toggling is not simulated: those SwiftUI
environment values are read-only in Xcode 27. These native tests require an actual
host scene; a missing scene is a setup failure, never a passing skip.

`HanlinHostTypographyConsumptionTests` exercises the typed UIKit bridge and the
actual Markdown configuration hook, native editor/search field, SwiftUI composer
environment, and rendered source/activity dimensions. It verifies all six roles,
custom-face family and Dynamic Type behavior, nil fallback, renderer override
precedence, and retained native editing state across host changes.

Source authored 2026-12-02. Execution results belong to the exact native evidence
receipt for this topic; source presence alone is not native or physical-device
acceptance. Final cross-app/iPad acceptance remains with PRO-03.

API semantics checked against Apple's documentation for
[custom font scaling](https://developer.apple.com/documentation/swiftui/applying-custom-fonts-to-text),
[Font](https://developer.apple.com/documentation/swiftui/font), and
[environment transforms](https://developer.apple.com/documentation/swiftui/view/transformenvironment(_:transform:)).
The installed SDK/compiler remains the authority for compilation.
