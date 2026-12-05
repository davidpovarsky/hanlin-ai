# Reading Steps / צעדי קריאה

An original Expo source example for the W4 **reading / study utility** family. It uses the existing MiniApp authoring compiler and upstream `@expo/ui` 58.0.29 SwiftUI controls. It adds no renderer, component catalog, AI service or shared store.

## Open and build

Open this source project through the original MiniApps Studio/authoring flow with the original admitted Expo SDK. `hanlin.authoring.json` identifies the engine and entry. The local `tsconfig.json` lists source files only; the original SDK supplies compiler policy, types, dependencies and resolver configuration. Do not run a separate dependency producer or substitute a modified SDK extraction. The sole original `Examples/index.json` lists this project for SDK staging by its existing owner.

## Real behavior and data

The payload is tied to the original exercise's versioned content ID. Paragraph indices and bookmark are bounded, read marks are strictly increasing and unique, and font size is an even integer from 16 to 28. Unknown fields, content versions and invalid values are rejected.

Storage uses only the original `@hanlin/expo-ui` `hostServices.readFile/writeFile` APIs, area `state`, relative file `reading-study-v1.json`. The original broker selects the installed-package scope and applies the existing owner-authorized capability policy. The `files` declaration describes the example's use; removing that metadata does not impose an internal approval gate on the current personal runtime. Denied access is an error; there is no global UserDefaults or filesystem fallback. No network, camera, contacts, native-API escape, host document or tool permission is requested.

Save is explicit. Success appears only after the original write promise resolves. The UI blocks overlapping load/save actions and discards obsolete completions after unmount. Invalid or unreadable saved data remains untouched, editing stays blocked, and Retry Loading or a two-step confirmed reset is offered. Reset writes a fresh validated payload before replacing the visible state. A failed save keeps the onscreen work. Unsaved edits can be lost when closing; the UI states this.

`json-state.ts` reads bounded, valid UTF-8 JSON and writes the ASCII subset of UTF-8 JSON using JSON Unicode escapes. It preserves exact JavaScript strings, including Hebrew marks and emoji, without assuming optional TextEncoder/TextDecoder globals. The storage format is ordinary JSON, not a private URI encoding.

Hebrew is the default. The language picker selects Hebrew/English text and the original Host's RTL/LTR environment. The native Form scrolls with available space; system colors and font styles follow the host. The reader additionally offers a bounded text-size control. No forced light mode or fixed screen width is used.

## Acceptance procedure

1. Build and install with the original, source-qualified Expo SDK while preserving its existing capability policy. Do not add a grant dialog or count portable model checks as this gate.
2. Navigate between the five original paragraphs, change text size, mark and unmark a paragraph, place a bookmark and return to it. Navigation alone must not count as reading. Save, wait for confirmation, close and reopen: language, exact position, marks, bookmark and text size must return.
3. Change language in both directions and exercise the UI with large system text, light/dark appearance and compact/wide windows. Capture actual native screenshots and observed layout issues.
4. Exercise an actual storage failure through an isolated test installation (for example, an unavailable scoped filesystem fixture), then retry after that failure is resolved. Removing `files` metadata alone is not a denial under the original policy. Supply malformed/version-mismatched saved JSON through the original scoped file route: loading must fail without replacing the bytes. Confirmed Reset must recover, and a cancelled Reset must retain them.
5. Run another installed example and a separate host/package context: neither may receive this example's saved payload. Verify real upgrade/reopen behavior through the original installer before accepting data preservation.

Stable accessibility/action identifiers use prefix `demo.readingStudy.`. Common identifiers: `root`, `language`, `status`, `diagnostic`, `save`, `retryLoad`, `reset`, `confirmReset`, `cancelReset`. Feature identifiers: `position`, `paragraph.opening`, `paragraph.observe`, `paragraph.explain`, `paragraph.connect`, `paragraph.return`, `previous`, `next`, `fontSize`, `toggleRead`, `readCount`, `toggleBookmark`, `bookmarkPosition`, `returnBookmark`, `progress`. These are product controls, not test-only routes or synthetic success flags.

## Verification scope

`Scripts/MiniApps/Tests/w4-demo-models.test.mjs` compiles the real pure source models with the original Expo TypeScript compiler and exercises algorithms, payload validation, Unicode round trips and manifest/index binding. It also parses UI syntax. Set `HANLIN_EXPO_TYPESCRIPT_PATH` to the existing original compiler module and run that file with the original Node 24.5 runtime; it does not install dependencies.

Full original-SDK validation, Metro bundling, native build/install/open, real Host storage, RTL interaction, performance and physical-device acceptance are separate gates. They must be recorded against the actual compiler/SDK/source and must not be inferred from these model tests. Swift/NativeScript implementations of this family are not claimed by this Expo example.
