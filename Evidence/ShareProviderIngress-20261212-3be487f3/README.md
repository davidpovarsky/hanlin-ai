# Original prepared Share provider integration coverage

Status: **AUTHORED_NOT_RUN**. This is a test-only candidate over Hanlin PR60 head `11d4778d203e714c67e3e0de3c890fd9768e5416`. No production defect or new native acceptance is claimed.

## Why this addition exists

The existing Share request/Inbox tests copy request bytes directly with `inbox.copyFile`. The existing UIKit provider tests cover ordinary or malformed file-URL names. They do not join a genuine prepared request artifact through an actual Foundation item provider and the original loader to the retained batch, invocation executor and exact result reader.

The addition belongs to the existing `HanlinSharedMiniAppIngressTests` suite. The complete original 15,181-byte file remains unchanged and contiguous; only two imports and one appended method are added. All 13 original methods, helpers and assertions remain. The appended method has two source-declared cases: a JSON file representation and a file-URL object.

## Observable oracle

Each case prepares two requests through the existing `HanlinSharedMiniAppRequestTests.Fixture` and real `HanlinSharedMiniAppRequestFile.make`. Both use the original public filename, but their artifact URLs, retained batch IDs and invocation UUIDs remain separate. Each original `IntentFile` leaves scope before its actual `NSItemProvider` is loaded.

The original loader must produce exactly one file per provider, retain its name/type/size and copy its exact bytes into the original Inbox. Preparation, intake and admission must create no receipt or pending command. After both stores are reopened, selecting the older batch must recover that request's exact wire bytes and UUID.

The original executor runs explicit fixture handlers and records distinct values for both UUIDs, with the newer invocation completed last. The same reader used by Get MiniApp Result must return each UUID's own JSON value. An unknown UUID must fail as missing. Repeating the selected completed command must retain its receipt without invoking the handler again. Both batches and both original artifact files remain unchanged.

## Existing validation route

Use the unchanged `.github/workflows/validate-expo-runtime-spike.yml` (`067f3c7ca3a08cf3692b84cf077314d94a208625`), registry 360824688, with `validation_scope=widget-package`, `package_test_filter=HanlinSharedMiniAppIngressTests`, `simulator_suite=all`, and an empty `simulator_tests` input. The original commands are:

```sh
node --test Scripts/Widgets/Tests/compiler-and-actions.test.mjs
swift test --package-path Packages/HanlinPlatform --filter HanlinSharedMiniAppIngressTests
```

The existing workflow selects its Xcode 27 runner/toolchain, Node 24.5.0 and 30-minute job budget. No workflow, package, dependency, resource limit or runner is changed. The expected source inventory is 14 Swift methods / 28 expanded cases (13 / 26 unchanged plus 1 / 2 added), and the original nine Node callbacks. These are source counts, not executed results. There is no production change requiring an old/new behavior comparison.

## Acceptance boundaries

This is Foundation/provider and package-level integration coverage. The fixture supplies executor handler results; it does not run the immutable MiniApp program, render UIKit/OpenUI, commit native input, or perform the public Get intent against a configured App Group host. It does not prove Apple Shortcuts IPC, the signed 14-action flow, the following Show 20 action, foreground behavior or a physical device.

The four old bundle references in the original Cherri fixture remain unchanged. Genuine current optional product18980/Hanlin host and extension `Metadata.appintents` are still required before their rebind and original sign/import route. Spotlight QA9f7/e37 metadata is not substituted. Completed SharedItems work, ordinary provider controls, the original catalog and all production sources remain outside this diff.

`SOURCE.json` binds the exact source/readset, ownership and current task observations. `TEST.patch` and `INVERSE.json` reconstruct and reverse the one-file change. Root owns any later CI/ref/native operation.
