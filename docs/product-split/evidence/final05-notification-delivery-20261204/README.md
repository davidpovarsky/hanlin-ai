# FINAL-05 notification delivery ownership — 2026-12-04

## Source and behavior

Product base: `0da39210a607792feb67ebfd3a25da7a1ec0c548`. The original shared `HanlinNotificationService` retained one mutable content/callback pair and launched media-download tasks without retaining or cancelling them. A late completion could act on a replacement delivery, and expiry left payload work running.

The same service now owns a distinct `HanlinNotificationDelivery` for each received request. Its content, callback and task share one lock. Completion removes only that delivery; expiry removes and finishes all currently owned deliveries. Finishing cancels the actual task and invokes its original callback at most once, outside the lock. Task attachment after expiry is cancelled immediately. Late updates cannot mutate delivered content.

Original notification category, media attachment construction, event decoding, canonical durable queue admission, ingress rejection metadata and privacy-preserving diagnostics remain in the same service. No notification engine, dispatcher, App Group store or producer was added.

Apple's documented lifecycle requires terminating unfinished payload work in `serviceExtensionTimeWillExpire()`:
https://developer.apple.com/documentation/UserNotifications/modifying-content-in-newly-delivered-notifications
This reference supports expiry behavior; it is not an assertion about how many concurrent receives a specific OS process will issue.

## Executed evidence

Mac2, Xcode 27.0 (27A266a), Swift 6.4. UTC 2026-12-04 01:16:43–01:16:52.

The exact new production `HanlinNotificationDelivery.swift` and exact five package test bodies were compiled against Apple's real UserNotifications framework in an isolated SwiftPM component. There are no mock notification APIs or implementation stubs in this compiled component.

All **5 tests passed, 0 failed, 0 skipped**:

- Reverse completion preserves each request's original content/callback.
- Expiry cancels owned work, preserves best content and delivers once.
- Work attached after expiry is cancelled.
- 32 concurrent finish attempts invoke the callback exactly once.
- Finishing one delivery does not cancel another delivery's work.

The complete original shared service plus new helper also passed `swiftc -frontend -parse`. This is syntax only for the service, not full service typecheck or extension execution.

Commands, source hashes and raw results are adjacent. Complete reproducible component inputs/runner are retained at:

- `/Users/m1/builds/hanlin-final05-bridge-20261204/notification-delivery`
- `/mnt/development/projects/evidence/hanlin-pro-coordination-20261201/FINAL-05/bridge/notification-delivery-20261204`

The original SDK package now registers `HanlinNotificationExtensionTests` so these same tests are available under the full original dependency graph. Full original package/service integration, iOS appex, actual push/media/network delivery, OS expiry and physical-device gates remain **NOT_RUN** for this change. No previous signing, 8401 release or producer run is treated as acceptance of this source.

Ownership refresh: INT-05 `1220374216588741` and FINAL-03's Apple contract handoff `1221038421261141` were checked before edits. Scope claim: Asana story `1221153581163528`.
