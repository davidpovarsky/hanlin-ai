# Original global Apple catalog: three-family acceptance

## Qualified source and scope

The source gate is `d09e356a1b5087a07d261e16ee20e2be7b1f43cb`, tree
`8c0cb731b9f821564ef711eaf9114723be4d46c4`, based on the frozen integration
commit `d4167b06ca9411ba84a7e8c53a9d61f7cd806189`. That integration source has
the public equivalent `b25e874af34d39ddd1b267cca7cc14d77dddfdc8`, with identical
tree `32b31b0ee11e673da1e0ce1ce290fb6318f1609b`.

The only code addition is
`Packages/HanlinPlatform/Tests/HanlinScriptDeviceServicesTests/HanlinAppleContinuationCatalogTests.swift`.
It tests the actual original `HanlinAppleCapabilityCatalog.operations`,
`descriptor(for:)` and `search(_:)`, including exact encoded descriptor identity
with the original family definitions. No production catalog, service, Host,
tool, generator or runtime implementation changes are included.

The three parameterized cases cover seven operation IDs:

- `message_compose.capabilities`, `message_compose.prepare_mail`, and
  `message_compose.prepare_message`.
- `speechSynthesis.capabilities`, `speechSynthesis.voices`, and
  `speechSynthesis.synthesize`.
- `vision.track_object`.

The checks reject duplicate global IDs and missing/duplicated discoveries.
They preserve static `unknown` availability, absent live observations,
`NOT_RUN` device verification, and the catalog's current `notExposed` agent/Expo
labels. The speech result includes the original Host's `hostOutputs` projection,
including native receipts, issued-file metadata, artifact receipts and
`automaticRetryAllowed: false`. Metadata itself grants no access.

## Executed native gate

Mac2 job `job_9c8275db4d75` ran from **09:29:03 to 09:29:44 UTC on 4 December
2026**, exit zero. Xcode was 27.0 (27A266a), Apple Swift 6.4
(swiftlang-6.4.0.34.1), on macOS 27/arm64. The original four native modules were
compiled in an isolated focused profile with 196 exact Git source/test files
and the unchanged original focused `Package.swift` (197 hashes total).

Swift Testing recorded **two methods and four executions, all passing**:

1. The new global-family method, with the three family arguments above.
2. The unchanged original
   `HanlinAppleIntegrationCatalogTests.originalGeneratorExportsTheActualIntegratedSchemas`.

The runner selected only those methods, used two Swift build workers and its
own managed workspace lock/cache, and checked source hashes before and after.
No source drift occurred. No simulator, native message composer, synthesis,
tracking operation, camera, authorization probe or full App was invoked.
The preexisting SoundAnalysis weak/strong-capture compiler warning remains in
the raw log; no unrelated source was edited to suppress it.

The actual full global generator output is 450,785 bytes:

`HanlinAppleCapabilities.d.ts`

SHA256 `5b300e3c20e637c1f0c4cf173f7b115037cb4767e448a037777c36fa9d64966d`.

## Schema and consumer verification

The native test exported the actual globally resolved descriptors for all
seven operations. The subsequent original-toolchain gate passed:

- 14 request/response schemas checked with Draft 2020-12 JSON Schema validation.
- Nine valid request examples and 16 invalid request examples, including
  unauthorized serialized paths, operation-inapplicable fields, ambiguous
  speech voice selectors, invalid tracker revision and invalid bounds.
- Five original native speech DTO fixtures and 15 invalid mutations reused
  from `d5c11bab596505281785bbc7f6cad57c5fad3ac1`. The relevant production files
  are byte-identical at the frozen integration source. Their previously emitted
  request/response schemas equal the new globally resolved schemas exactly.
  This reuses prior DTO encoding evidence; it does not claim a new audio run.
- Strict TypeScript checks against the complete actual global declaration,
  with `exactOptionalPropertyTypes` and `noUncheckedIndexedAccess`, positive
  examples for all seven operation keys, 19 expected negative fixtures, and
  the five original emitted speech DTO literals.
- Node v24.22.0 parsing of all seven descriptors and speech receipts, preserving
  exact decimal-string counts such as `9007199254740993` and
  `9223372036854775807`.

The original installed Expo and NativeScript compiler files were read-only.
The gate recorded resolved entry paths, package metadata, reported compiler
versions, and before/after hashes and presence of `tsc.js`, `package.json`, and
`_tsc.js`. Every observed file remained unchanged. Expo's package metadata says
6.0.2 while its executable reports `Version 6.0.3`; both labels are retained.
NativeScript's package and executable both report 5.9.3. No installation or
dependency mutation occurred.

## Durable evidence and remaining boundaries

Canonical evidence is under:

`/mnt/development/projects/evidence/hanlin-completion-a88b616f/catalog-three-families/`

Key records are `SOURCE-FREEZE-01.json`, `OWNERSHIP-PREWRITE-02.json`,
`NATIVE-CUSTODY-01.json`, `SPEECH-FIXTURE-REUSE-01.json`,
`VALIDATOR-EXECUTION-01.json`, and
`native-closure-01/generated-d09e356a/CROSS-RUNTIME-RESULT-01.json`.

`native-closure-01` contains 212 hash-verified source/evidence/generated files,
including the full original native log and runner. Its archive SHA256 is
`6da45320acaf9b26fe01957c47feb8875a00e04dcabec7c0eb63f14227087561`.
The native log SHA256 is
`66f1bd92ddf9f9f96457cbf6506d0d4bd14fc1cfd1ae808a48d685a2ffec9c37`.

This acceptance closes global registration, descriptor identity and generation
for this exact frozen source. It does not establish a JavaScript native bridge,
consumer execution exposure, original App/Host runtime, native UI, live account,
physical device or release acceptance. Those gates retain their own source and
execution records. Later integrations, including DataDetection and VisionKit,
are outside this frozen seven-operation acceptance and must retain their own
evidence.
