# Notification response admission — reused system identifier

## Product defect and fix

Apple's original notification request documentation permits a new request to replace an already delivered notification with the same identifier. The content extension's existing response handler only refreshed its cached presentation when that identifier changed. A response carrying a different MiniApp payload under the same identifier could therefore enqueue the previous presentation's continuation. An ordinary replacement could replay an old MiniApp event; an invalid replacement could bypass the response's category validation.

The single production-file change always invokes the existing didReceive(response.notification) admission before enqueue/forwarding. The original decoder, descriptor checks, queue, dismissal behavior and error handling are retained. No alternate dispatcher or schema was introduced.

Original full controller SHA256 at both Git73ff and the worker's0da lineage: 51d2d6ebb03b74cbcc26ba1449a70c16ba778c102a814e1cf18683f7d04a4eef.
Candidate full controller SHA256: f723ad3e020a1f9ee8e824d2eedc1d9487d801bc4e350ceadb879ce4cba13538.

Official primary references, read2026-12-04:

- https://developer.apple.com/documentation/usernotifications/unnotificationrequest/init(identifier:content:trigger:).md
- https://developer.apple.com/documentation/usernotificationsui/unnotificationcontentextension/didreceive(_:completionhandler:).md

## Meaningful routing regression and explicit boundaries

The repeatable component driver byte-extracts THREE complete original methods without editing their bodies: initial notification admission, response handling, and enqueueContinuationIfPresent. Both unchanged-method hashes are identical in RED/GREEN; only the actual changed response method differs. It uses real UNNotificationRequest/UNMutableNotificationContent, original Hanlin presentation/event decoders, original descriptor validation, immutable snapshots, and the actual durable invocation queue.

The component explicitly substitutes OS-created UNNotification/UNNotificationResponse wrappers, UI model/view/size objects, and an overload that supplies the test's real Store instead of an App Group entitlement lookup. It does not execute UIKit, an actual OS notification delivery, an App Group entitlement or a Host handler. These substitutions are retained in Harness.template.swift and all raw receipts. The warning about an unnecessary try is confined to the configuration fixture initializer; the original method's throwing initializer call is deliberately unchanged.

Frozen regression source SHA256: 5ff4967aadc7ad69b05181848013a7395f5ab8783d5b0ff28921875c0fe2b051.

| Case | Baseline | Candidate |
| --- | --- | --- |
| Same system identifier, replacement installation and actual new event payload | FAIL: previous owner queued and new event missing | PASS: only new owner's original event queued; repeated identical response preserves receipt |
| Same identifier, ordinary replacement | FAIL: cached MiniApp event replayed | PASS: no MiniApp continuation queued |
| Same identifier, invalid replacement category | FAIL: previous envelope forwarded | PASS: doNotDismiss/error and no queued continuation |
| Dismissal | PASS | PASS |

Baseline4 cases:3FAIL/1PASS at03:18:54–03:19:06 UTC. Candidate4 cases:4PASS/0FAIL/0SKIP at03:19:49–03:19:54 UTC, build2.92s, tests0.061s. No fixture/preparation failure occurred. Exact same tests, template, original dependencies and assertions were used.

Before both runs, all487 original Platform sources were checked against the0da Git manifest with only three explicitly qualified current overlays: ShareStore15e8e558, Widget executor0750b119, and Widget storage Session6369224e. Other484 source files remained equal. Original Package.resolved1111cd72 remained unchanged. The source_qualification.test_sha256 field records the unchanged preceding storage test; new_test_sha256 records the four notification routing cases.

The complete candidate controller also passed an iOSSimulator27 Swift syntax parse. This is syntax only. Full UIKit target typecheck, iOS appex, actual notification replace/action interaction, physical device and signing remain NOT_RUN by this component proof. The previously compiled full notification SERVICE target is a different source scope and is not reused to claim content-controller acceptance.

## Original SDK producer boundary

SOURCE-INPUT-MEMBERSHIP.json records actual original collectSDKSourceInputs output: this controller belongs to the recursively fingerprinted HanlinAppExtensionsSDK/Sources root. It is not a native16 recipe. The existing original producer must include the changed source in the single coherent Node Host SDK preparation. No generated API/provenance, native catalog, SDK producer or upload was changed or started.

## Evidence custody

RAW.tar.gz contains byte-exact runner/logs/results, both complete controller sources, extracted method harnesses, frozen test, fixture template, original source manifest, original dependency pin file, driver, toolchain and membership/capacity receipts. RAW-MANIFEST.json enumerates every member with length/SHA256, and every member was read back after archive creation. Selected results and the complete repeatable regression sources are also readable beside the archive.

Ownership claim: Asana1220374216588741 comment1221154939871062. Parent approved the narrow original-controller scope; no active writer was displaced.
