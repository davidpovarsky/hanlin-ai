# Bounded MiniApp Share JSON admission

## Source and result

Source commit: **6dec3121b941383ef9680d99b4cb9995ac011397** in davidpovarsky/hanlin-ai, based on **eb540223bd32aa56838462f04043d565c819df49**. Branch: **fix/shortcuts-share-json-bounds-20261207-3be487f3**. Three source/test files changed; this evidence commit does not change their qualified bytes.

**EXECUTED_PASS:** the complete original HanlinPlatformContracts module (34 Swift source files) and two real contract test files compiled and ran natively on Mac1. Swift Testing completed **29 test functions / 39 parameter-expanded cases**, with zero failed functions. This includes all ten original codec test functions and their existing assertions, ten added boundary/compatibility functions, and all nine unchanged ValueAndSchemaTests functions. Parameter-expanded counts are derived from the complete successful test-group lines; they are not additional test functions.

The final native job was job_c15895d4475c. Build and execution took 29.585 seconds; the test suite took 0.077 seconds. Native output was 117,205,736 bytes, within the declared 1GiB phase estimate. No simulator was used.

## Why the change is needed

HanlinPrepareMiniAppShareIntent previously called the two-argument ordinary-JSON codec, whose resource policy is intentionally unbounded for existing engine callers. This decoded the entire JSON into an intermediate tree before the Share request applied its canonical admission policy.

The additive overload is:

    public static func decode(
        _ input: String,
        as format: HanlinShortcutValueCodec.Input,
        limits: HanlinValueLimits
    ) throws -> HanlinValue

For JSON and dictionary/list input, the overload checks the original String's UTF-8 byte count before creating Data or the original parser's byte array. It then calls the existing HanlinJSONValue.decodeCanonicalJSON parser with the same supplied limits. The original parser already checks depth, node count and collection counts during parsing, before recursion or appending the next value.

There is no new parser or storage implementation. HanlinValue.swift is unchanged (SHA256 cd266a8b820ae8673fd576697bc30d77ba5dd563feaa670f7e5b2f18319ff3d8). Existing Int64 precision, finite binary64 values, negative zero, null, booleans, strict duplicate-key rejection and exact UTF-8 key identity are retained.

HanlinPrepareMiniAppShareIntent selects **limits: .canonical**. Its cancellation check and identifiers, return type, background support and existing request creation remain unchanged.

## Canonical admission limits

| Original limit | Value |
| --- | ---: |
| Raw JSON payload UTF-8 bytes | 1,048,576 |
| Nesting depth (root depth 0) | 64 |
| Object members | 4,096 |
| Array items | 65,536 |
| Decoded string UTF-8 bytes | 1,048,576 |
| Object key UTF-8 bytes | 16,384 |
| Value nodes | 100,000 |
| Inline binary bytes in the original value contract | 1,048,576 |

Ordinary JSON cannot carry the tagged binary data case; the inline-binary policy itself was not changed. The raw byte limit includes quotes, delimiters and whitespace. The caller's String already exists on entry: this gate prevents avoidable subsequent byte buffers and oversized tree construction.

The existing shared request still validates its tagged wire/envelope after decoding. Its overhead can make the effective accepted input size or depth smaller than the JSON-only limits. This change does not relax that request validation.

## Compatibility and errors

The existing public decode(_:as:) method still forwards to .unbounded. Literal .text remains unchanged and does not undergo JSON admission, including when passed to the explicit overload. Native homogeneous list decoding and JSON result encoding are untouched.

Raw oversize JSON throws the original error:

    HanlinContractError.sizeLimitExceeded(
        kind: "JSON payload bytes",
        measured: input.utf8.count,
        maximum: limits.maximumPayloadBytes,
        path: ""
    )

That check intentionally precedes syntax inspection for oversize malformed input. Depth, nodes, string/key size, array/object count, duplicate keys, malformed JSON and numeric errors continue to come from the original parser. A scalar passed as .dictionaryOrList still throws dictionaryOrListRequired after parsing.

The new cases cover exact UTF-8 byte boundaries, valid multibyte input that exceeds the canonical byte budget, malformed oversize input, accepted depth64, rejected depths65 and4096, original structure/string/key/node budgets, native types and Unicode key identity, exact null behavior, strict parser errors, and legacy JSON input beyond the canonical policy. All original tests remain byte-for-byte at the beginning of the same test file.

## Preparation side effects and acceptance boundary

Source review and the recorded order check prove that perform first checks cancellation and then evaluates bounded decoding. Only after that returns does it access identity/action values, construct HanlinScriptExtensionStore, call the original request preparation or encode an IntentFile. The actual codec tests prove that invalid bounded input throws. Thus an error exits this source path before those later expressions.

This is **source/control-flow evidence**, not an execution of AppIntents perform. **Prepare.perform runtime, the full HanlinTranslationUI dependency closure, Shortcuts/Share UI, the whole Hanlin application and physical-device acceptance are NOT_RUN in this gate.** Earlier original Share request no-write tests remain independently scoped to their original run; this report does not claim they ran again.

Existing Show/Run Snippet callers are separate work owned by root/presentation_sdk. They were not edited in this branch. The old cold notification-association acceptance gate is also unaffected and remains open.

## Native provenance and preserved setup failure

The isolated fixture contains the complete original module with its original resource declaration, the actual two test files, and a small SwiftPM target-selection manifest. It contains no mocked dependencies or replacement product types. The original package target uses Swift6; the qualified adapter uses the original tools6.2 and macOS26 minimum.

Host: Mac1, macOS27.0 build26A428, Xcode27.0 build27A266a, Apple Swift6.4. xcrun reports installed MacOSX27.0.sdk. The emitted test binary separately records MACOS minos26.0/sdk26.0 in LC_BUILD_VERSION; both observations are retained rather than rewriting the binary metadata. This is a native contract/unit gate.

The first attempt failed before product compilation in 0.830 seconds because the nonshipping adapter declared tools 6.0 with .macOS(.v26), which requires PackageDescription 6.2. Only that adapter header was corrected to the original package's 6.2. The failed log, original manifest, exact correction and successful command are preserved. No product code or assertions changed to turn the run green.

Swift Testing emitted authentic XML as native/attempt02/test-results-swift-testing.xml, with the automatic -swift-testing suffix. It records 29 testcase elements and zero failures, errors or skips (SHA256 d6706c90757c13acf62b12a249eab042b23ae54aac4c2cf6c9439d8b240a4dfd). The initial lookup of only test-results.xml missed that suffix; the preliminary no-XML note is preserved in parsed-test-summary-initial.json and explicitly corrected by xml-verification-followup.json. The XML was already included in the immutable verified archive. No rerun or fabricated XML was needed. parsed-test-summary.json additionally derives 39 parameter-expanded cases from the completed raw successful group lines.

## Evidence and custody

- source-binding.json binds the exact tested source/test hashes to 6dec3121b941383ef9680d99b4cb9995ac011397.
- source-review.json records legacy call sites, original assertion preservation and preparation ordering.
- native/attempt02/native-tests.json and native-tests.log preserve the successful command and raw result.
- native/parsed-test-summary.json lists all 29 functions and expanded case counts.
- native/invocation-derivation.json matches 14 actual parameter invocation-start records to completed 2/2/5/5 case groups, plus 25 ordinary started/passed functions. No source argument multiplication is used.
- native/native-tests.json and native-tests.log preserve the initial adapter failure.
- native/harness-correction.json records the nonshipping manifest correction.
- native/NATIVE-PROOF-MANIFEST.json hashes all 82 archived source, product and evidence files.
- native/archive-put.json and restore-verification.json preserve remote readback and local container restore proof.

The closed native proof is **6,285,181 bytes**, SHA256 **42980c0de3518f9a938b5bb9aa41257d9dd6147d68ab8a90ca0f3a9a2b588b35**:

    dev_archive_crypt:evidence/iTorahShortcutsKit/json-bounds-20261207-3be487f3/jsonbounds-native-proof.tar.gz

The original archive helper reported VERIFIED_OFFLOAD_OK after upload/readback verification. Extracting the metadata-preserving container into a new local directory then matched all 82 file sizes and hashes. Local source and products remain retained; nothing was deleted. This new successful object does not retroactively change the earlier notification-proof403 receipts.

Native workspace: /Users/m1/builds/hanlin-jsonbounds-eb540-3be487f3.
Source workspace: /mnt/development/projects/worktrees/hanlin-shortcuts-jsonbounds-3be487f3.
Operational handoff: /mnt/development/projects/shortcuts-lab-native-3be487f3/json-bounds.

Execution attribution: actual internal worker /root/shortcuts_source, reporter agent-14daa35ad629433db81cee0c1ee427f6, conversation conv-3be487f363704f81bcec61339386b15f, run chat-f00a7368ad494192930e5fccece4add0.
