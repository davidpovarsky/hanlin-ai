# Hanlin Ocean Blue — Unified Design System & Component Catalog

This document catalogs the shared SwiftUI design tokens, components, and layout rules used across Hanlin AI Settings, Library, Editors, Packages, MCP Servers, Environment Variables, and the Action Center.

> **Live Interactive Catalog inside the app:**
> Open **Settings → Developer / Diagnostics → Interface catalogue** (`HanlinComponentCatalogView`) to preview and interact with all palettes, lively badges, the unified icon picker, tag chips, hero headers, rows, and empty states live on device.

---

## Core Principle: Single Shared Infrastructure (Zero Screen Duplication)

All screens across `AI_HLY` and `Packages/HanlinPresentationSDK` MUST compose from these shared primitives rather than re-declaring custom gradients, icon pickers, hero banners, empty states, or environment editors per screen.

| Layer | Module | Source File |
|---|---|---|
| Pure design tokens & layout primitives | `HanlinPresentationKit` | `Packages/HanlinPresentationSDK/Sources/HanlinPresentationKit/HanlinLivelyChrome.swift` |
| Unified Icon & Color Picker | `HanlinChatUI` | `Packages/HanlinPresentationSDK/Sources/HanlinChatUI/HanlinUnifiedIconPicker.swift` |
| Tool / Server / Skill / Agent Identity | `HanlinChatUI` | `Packages/HanlinPresentationSDK/Sources/HanlinChatUI/HanlinToolIdentityIcon.swift` & `HanlinToolIdentityEditor.swift` |
| Unified Environment Variable UI | `HanlinChatUI` | `Packages/HanlinPresentationSDK/Sources/HanlinChatUI/HanlinEnvironmentComponents.swift` |
| Live Interactive Showcase | `HanlinChatUI` | `Packages/HanlinPresentationSDK/Sources/HanlinChatUI/HanlinComponentCatalogView.swift` |
| App-level Typealiases | `AI_HLY` | `AI_HLY/Downstream/ChatPresentation/HanlinTypographyBridge.swift` |

---

## 1. Color Palettes (`HanlinBadgePalette`)

Twelve dual-tone gradient palettes anchored around **Hanlin Ocean Blue**:

| Palette | Semantic Usage |
|---|---|
| `.oceanBlue` | Primary brand accent, Library, Models, Python, Knowledge, primary actions |
| `.cobalt` | User profile, Canvas, Permissions, Imports |
| `.azureSky` | Web search, Embedding models, MiniApps, Prompts |
| `.sapphire` | Optimization models, Agents, Assistant groups |
| `.teal` | MCP servers, Translation dictionary, Network & Integrations |
| `.royalPurple` | Memory archive, Skills, Speech/TTS |
| `.emerald` | Node / npm packages, Maps, Linked / Ready statuses, Plain env vars |
| `.amber` | API Keys, Keychain secrets, Weather, Saved bookmarks, Sensitive warnings |
| `.coral` | Calendar & Reminders, Destructive / Stop actions |
| `.rose` | Health & Wellness |
| `.slate` | General settings, Diagnostics, Logs, Secondary system rows |
| `.midnight` | Terminal, Code execution, Shell capabilities |

Auto-resolution helper:
`HanlinBadgePalette.semantic(key:symbol:)` automatically maps any tool, server, agent, or skill identifier to the appropriate lively palette.

---

## 2. Lively Icon Badge (`HanlinLivelyIconBadge`)

- Rounded squircle (`cornerRadius = size * 0.26`, `.continuous`), dual-tone diagonal gradient, subtle top-left specular glow, crisp inner hairline rim, and soft tinted drop shadow.
- Supports `palette: HanlinBadgePalette`, explicit `topColor`/`bottomColor`, or arbitrary `tintColor: Color`.
- Standard sizes:
  - **`30pt`**: Settings & Form list rows (`HanlinSettingsRowLabel`)
  - **`32pt`**: Library rows, MCP/Package/Environment rows
  - **`48pt–52pt`**: Hero headers (`HanlinSettingsHeroHeader`)
  - **`54pt`**: Empty states (`HanlinEmptyStateView`)
  - **`64pt`**: Unified Icon Picker live preview (`HanlinUnifiedIconPickerSheet`)
- `HanlinToolIdentityIcon` renders inside `HanlinLivelyIconBadge` by default (unless a custom PNG/asset image is configured), guaranteeing lively icons across Action Center, Models, MCP, Skills, and MiniApps.

---

## 3. Unified Icon & Color Picker (`HanlinUnifiedIconPickerSheet` & `HanlinToolIdentityEditor`)

Single Scripting-inspired picker replacing all legacy pickers (`IconAndColorPicker`, `IconSelectionView`, and the old disclosure-group `HanlinToolIdentityEditor`):

- **Top Preview Card**: Centered 64pt live `HanlinLivelyIconBadge` + optional editable title field (used for Knowledge docs and Chats).
- **Color Palette Card**: 6-column swatch grid of all 12 `HanlinBadgePalette` gradients + native SwiftUI `ColorPicker`.
- **Search & Categorized SF Symbol Grid**: Real-time search + direct entry of any valid unlisted SF Symbol name across 8 curated categories (`General`, `Tools & Servers`, `Knowledge & Docs`, `Communication`, `Media & Design`, `Weather & Nature`, `Maps & Travel`, `Devices & Time`).
- **Custom Image Import** (in `HanlinToolIdentityEditor` for MCP/Skills/MiniApps/Agents): Clean Photos / File / HTTPS URL buttons + Restore Default.
- **Policy — Built-in System Tools**: Built-in system tools (Web Search, Knowledge, Canvas, Maps, Weather, Calendar, Health, Code, Native Assistant Groups) MUST NOT allow icon editing; they display a fixed `HanlinSettingsHeroHeader`.

---

## 4. Shared Structural Components

- **`HanlinSettingsHeroHeader`**: Compact horizontal hero row (lively 48–52pt badge + headline + footnote subtitle) for the top section of settings detail screens.
- **`HanlinSettingsRowLabel`**: Standard 30pt lively badge + primary label + optional secondary subtitle.
- **`HanlinEmptyStateView`**: Unified `ContentUnavailableView` with a 54pt `HanlinLivelyIconBadge`, title, optional description, and optional prominent Ocean Blue action button.
- **`HanlinTagChip`**: Compact capsule chip for environment tags, version badges, and status indicators (`isSelected` toggle state supported).
- **`HanlinEnvironmentVariableRow`, `HanlinEnvironmentTagFilterBar`, `HanlinEnvironmentVariableEditorSheet`**: Shared across Runtime Environment and MCP Server Environment — supports multiline values, Secret (Keychain) vs Plain toggle, Enabled toggle, optional Description, and filterable Tags.
- **`.hanlinReadableSettingsLayout()`**: Applies `72pt` horizontal content margins on regular-width (iPad) displays and `0pt` on compact (iPhone) displays so inset grouped forms and lists never stretch uncomfortably edge-to-edge.

---

## 5. Navigation & Presentation Rules

- **Settings → Models** and **Settings → Library**: Push inside Settings' `NavigationStack` (`NavigationLink`), never modal `.sheet` or replacing the parent Settings modal.
- **Library → Knowledge / Memory / Prompts / Canvas / Saved Messages**: Uniform Push navigation inside Library's `NavigationStack`.
- **No legacy `NavigationView`**: Always use `NavigationStack`.
- **No cramped bare text buttons in Forms**: Pair primary actions with `.buttonStyle(.borderedProminent)` (Ocean Blue tint) and secondary actions with `.buttonStyle(.bordered)`.
- **Real Section Footers**: Explanatory notes belong in `Section { ... } footer: { Text(...) }`, never inside fake white rounded cards.
