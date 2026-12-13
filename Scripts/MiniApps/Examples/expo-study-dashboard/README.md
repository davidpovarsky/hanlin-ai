# Study Dashboard / לוח לימוד

An original Expo source example for the W4 **dashboard / chart** family. It uses the existing original authoring compiler, `@expo/ui` 58.0.29 native controls, and the single original `Examples/index.json`. No new renderer, catalog, engine, SDK producer or shared store is introduced.

## Source and behavior

The seven weekday values are entered manually in 5-minute steps, from 0 to 240. The daily goal is from 5 to 240. Total, rounded average, active days, goal days and bounded progress are derived from those exact values. Both bar and line presentations receive the same ordered points. The original upstream Chart component renders with native Swift Charts; no JS/SVG chart renderer or invented telemetry is added.

The seven labels identify weekdays, not an automatically selected current calendar week. There is no clock, account, imported study history or automated session tracking. An empty dataset is stated explicitly, not filled with fabricated values.

The source is bilingual Hebrew/English with the original Host RTL/LTR environment, native Form scrolling and system appearance. All controls use original upstream types; the original admitted SDK must still validate the complete project and bundle it. Open the project in the existing MiniApps Studio/authoring flow. `hanlin.authoring.json` selects Expo and `tsconfig.json` lists authored files only; do not override the SDK resolver/compiler policy or install a competing dependency tree.

## Persistence and authority

The manifest requests only `files`. Original `@hanlin/expo-ui` hostServices reads/writes `study-dashboard-v1.json` in area `state`; the original broker supplies the installed-package scope and applies the existing owner-authorized capability policy. The `files` declaration documents use; the current personal runtime does not add an approval gate based on that metadata. There is no UserDefaults/global fallback, network/device/native-API escape, host document access or external tool call. Save is explicit and reported successful only after the actual write resolves. Unsaved changes can be lost on close and the UI says so.

The exact v1 payload is validated on reading and before writing. Unknown fields, versions, invalid values, invalid UTF-8, corrupt JSON and oversized data fail closed. Corrupt/unreadable saved work is preserved until a successful retry or two-step confirmed reset; editing cannot silently replace it. A failed write retains onscreen work. Load/save callbacks are generation-qualified and ignored after unmount. JSON writes use the ASCII subset of UTF-8 JSON; no optional TextEncoder global is assumed.

## Actual acceptance procedure

1. Use the original source-qualified Expo SDK to validate/build/import/install with its existing capability policy. Do not introduce an additional grant prompt. This gate is not implied by portable source-model tests.
2. Begin with all seven values at zero. Set Sunday to 30, Tuesday to 15 and Saturday to 60 with a 30-minute daily goal. The total must be 105, rounded daily average 15, active days 3, goal days 2 and weekly progress one half. Switch bar/line and language: values must remain the same. Save and reopen; all values, selected day, chart type and goal must return.
3. Test Hebrew/English, RTL/LTR, large text, light/dark appearance and compact/wide windows. Inspect the native chart or game interactions and capture real screenshots; no rendered result is claimed in the source proof.
4. Exercise an actual isolated filesystem/service failure and verify no false Saved status; removing `files` metadata alone is not a denial under the original policy. In a separate test installation, inject malformed/version-mismatched saved bytes through the original scoped file route; loading must preserve them. Cancel reset first, then explicitly confirm it and verify recovery.
5. Verify isolation from another installed package and host and preservation through the original upgrade/reopen route. Do not count model JSON round trips as this native data gate.

Stable identifiers use prefix `demo.studyDashboard.`. Common identifiers: `root`, `language`, `status`, `diagnostic`, `save`, `retryLoad`, `reset`, `confirmReset`, `cancelReset`. Feature identifiers: `day`, `minutes`, `goal`, `chartType`, `chart`, `total`, `goalDays`, `progress`, `value.0` … `value.6`. They identify actual product controls; no acceptance flag or synthetic callback is added.

## Verification boundary

`Scripts/MiniApps/Tests/w4-dashboard-game-models.test.mjs` compiles these real pure models with the existing original Expo TypeScript module and tests their algorithms, replay, bounds, payloads and original index/manifest binding. Set `HANLIN_EXPO_TYPESCRIPT_PATH` to that existing module and run with original Node 24.5 JITless. UI checking in this file is syntax-only.

Original-SDK project validation, Metro/native compilation, install/open, actual Host file operations, real chart/game rendering, layout/performance and physical-device acceptance remain separately recorded gates. No Swift/NativeScript implementation of this family or completion of all five W4 families is inferred from this Expo source.
