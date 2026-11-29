# Original SDK rich documents — verification scope

Base: `018981a3af55f4e524c3c3886003991eb243e7c3`. All existing host core, auth,
MCP transport, caching and SwiftAISDK dependency pins are retained. The newer
`a478f9ac` distribution branch was inspected but rejected as a consumer baseline
because its unrelated core revisions diverged from the installed host SDK.

The isolated Mac proof uses exact original HanlinPresentationKit source files;
its source manifest records canonical paths and SHA-256 hashes. This small test
manifest removes unrelated dependencies, not original source or assertions.

- Xcode 27.0 / Apple Swift 6.4 / macOS 27 on the existing Scaleway Mac.
- Nine focused Swift tests passed: versioned JSON, original state snapshots,
  scoped duplication, Unicode byte limits, future-schema preservation, typed
  original actions, friendly authoring and exact generated OpenUI programs.
- Eleven actual original upstream OpenUI runtime tests passed against the seven
  programs emitted by the current Swift authoring implementation. They cover
  catalog admission, no effects during rendering, checklist and editable-table
  save/reopen, chart bindings and explicit button action emission.
- The roundtrip test was rerun after adding an actual Node-helper fixture. Swift
  successfully decoded, retained Hebrew/state, and re-encoded that exact output.
- Both macOS and iOS Simulator frontend syntax checks passed for the changed UI
  wrappers and original renderer. These are syntax checks, not module builds.
- The root-owned portable SDK helper and its eight tests preserve the same
  original catalog and enforce identity, version, state and transport limits.

The Foundation/runtime proof does not certify SwiftUI/WebKit visual behavior,
consumer-module compilation, real-device rendering or TestFlight. Those gates
belong to GSD and Lorvex's exact consumer builds and acceptance evidence.

Mac incremental proof size: 422,464 KiB including 134,360 KiB Swift build output,
255,308 KiB pinned node_modules and 32,428 KiB package cache. Measured free space
after the original proof: 19,716,808 KiB. All evidence files and generated programs
are retained here; no app archive, simulator or signing resources were removed.
