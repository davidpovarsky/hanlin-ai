# Original MiniApp visual property inspection — 2026-12-04

## Delivered source scope

The existing `inspectMiniAppSource` operation now returns additive `visual.schemaVersion = 1` metadata from its original TypeScript program/checker. It supports existing literal attributes on Expo JSX elements and one existing typed public property assignment on a NativeScript receiver. The original resolver, SDK manifest, installed declaration files, compiler, and generated Apple declarations remain authoritative.

Each supported selection and property carries the actual declaration package/version, SDK-relative file and SHA256. Editable values are finite numbers, booleans and strings whose resolved type is a supported primitive or literal enum. Callback/object/any/unknown values, dynamic expressions, JSX spreads, duplicate attributes, native readonly properties and declarations outside the selected engine's SDK are not authorized.

The optional `visualEdit` request is handled by the same operation and Swift bridge. It requires the inspected source version/hash, SDK/Apple hashes, current property ID, primitive kind and allowed value. The producer recomputes the selection and uses the original TypeScript factory/printer for one UTF-16 span proposal. It performs no disk write. A rejected proposal contains no replacement source. Implicit JSX booleans use an empty span at the attribute name end.

Studio owns the independent current-buffer/source/span checks and existing save/conflict handling. Preview remains the original validate/build/import/open path. This leaf does not introduce a parser, renderer, catalog, SDK producer or source transformer.

## Verification actually run

- **RED:** the two Expo/NativeScript selection cases against unchanged Host SHA256 `6a3273b004edfa7d5969e6b4c7b6fd9bc4084474e81b1c00da4178909cf357de` failed specifically because visual metadata was absent. Their original compiler diagnostics were empty.
- **GREEN:** all **21 unique** editor cases passed on Node **24.5.0**, JITless, with the original Expo compiler **6.0.3**. This includes the 8 original cases, unchanged except importing the existing validation operation, and 13 additions.
- The **same 4 NativeScript-specific cases** additionally passed against the original NativeScript compiler **5.9.3** on identical candidate source. They are compiler compatibility confirmations, not 4 additional unique cases.
- New checks include edit → real original validate round trips, Hebrew/emoji and UTF-16 boundaries, quoted JSX entity decoding, original declaration provenance, literal enum limits, source and SDK staleness, readonly/dynamic rejection, safe implicit boolean insertion, and declaration symlink/revision isolation.
- Host JavaScript syntax and Git diff whitespace checks passed.

The Node executable, both actual compiler files and all changed source files are hashed in the raw receipts. Candidate input hashes match at the start and end of each run. Runners use the existing original PRO03 dependency directories read-only; no package installation or native/SDK producer was run.

## Explicit limits and remaining gates

The tests use isolated **type-only fixture declarations** through the real original TypeScript language service and authoring validator. They do not establish native Expo/NativeScript component behavior, physical-device behavior, installed application UI, or compatibility of a shipping Host archive.

The additive Swift bridge has not yet been typechecked in the complete application target on these source inputs. Studio native interaction and full application/provider/system acceptance remain separate gates.

No current-source shipping MiniAppSDK directory has been admitted for this candidate. Validation of the original upstream examples is **PENDING** the existing producer owner's exact read-only SDK directory and source/compiler receipt. The historical extraction with generated overrides and old manifest is not relabeled as current SDK acceptance. No SDK staging or producer was repeated.

The six previously delivered creation transport/coordinator/tool files were not modified. Original release ownership and main remain unchanged.

## Evidence

`VERIFICATION.json` maps the unique cases, original/modified sources, actual compiler identities and raw artifact hashes. `baseline.*`, `candidate.*` and `nativescript.*` preserve the outputs and commands as executed. Runner scripts are retained to make the exact invocations reviewable.
