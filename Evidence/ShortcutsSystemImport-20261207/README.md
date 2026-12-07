# Actual signed Shortcut import and first-action system approval

Product source remains `95dfb60041f3e8ea913c2dfa39a5515104068cce`. The signed synthetic workflow comes from `252e209ee71c9860515ac72735674c1f37a85279`. This evidence distinguishes actual Apple import from an unfinished end-to-end execution gate.

## Observed on iOS 27.2

**Official import passed.** Safari displayed its Download prompt for the exact public signed `share.shortcut`. Files then displayed the downloaded 23 KB document. Opening that actual document presented Apple's Shortcuts import preview, and the observed Add Shortcut button added it under the name **share**. No database writes, private import endpoint, unsigned-import bypass, account change or permission-database edit was used.

The native Editor displayed all 14 original actions: Prepare MiniApp Share with the original Ask Each Time entity picker, Hebrew text and `{"seed":41}`; dictionary extraction of `command.id`; Share of the original prepared file; Get MiniApp Result using that saved identity; result dictionary/count; Number; multiplication by 10; Show. This verifies how the generated workflow was actually interpreted, not merely its source plist.

Play started the original Prepare action. Its system log records starting followed by waiting=true. A native simulator screenshot then identified the exact reason: **“Allow ‘share’ to run actions from ‘ActionsLab’?”**, with Apple's Allow and Don't Allow buttons. That system overlay is absent from the observed Shortcuts app accessibility tree. No SDK or AppEntity defect is inferred from waiting at this authorization boundary.

The main host was not running at the recorded Play/waiting checkpoints while Shortcuts was foreground. This does not yet prove a complete Share-to-Get-to-next-action roundtrip or uninterrupted absence of main-app foreground activity. No final output or actual Snippet result is credited.

## Controlled continuation

The existing diagnostic XCTest driver currently permits four apps. Root authorized a one-line addition of `com.apple.springboard` so it can inspect and accept this already-observed standard QA system prompt. The candidate source hash is `0cb68d313705c8d4adb2889553576abddd61a950537d02b3e478e1644438a633`; it is staged separately and **not applied or built** at this cut. The actual tested harness remains `d5336055fe9f6f6959e6027b8f5cc358bfa8aca9211ed8ac2f0d9b6e7abbb94e`.

All nine UI inspection runs are retained as diagnostics, not counted as nine product acceptance tests. Each recorded unchanged product source535 and candidate file hashes. The last test ended at 18:50:01 UTC. A targeted process read confirmed all 12 owned build/test PIDs absent at 18:53:11 UTC. No new test/build was started during the coordinated Lorvex-to-VReader window. VReader's actual later admission is recorded in acceptance.json; resumption requires its real terminal handoff and fresh resource observation.

## Durable evidence and current archive blocker

`proof-compact.tar.gz` contains 73 raw hierarchy logs, exact UI steps, execution receipts, manifests, metadata authentication, the actual native JPEG and the separately staged harness amendment. It is 839,235 bytes, SHA256 `fe7329162b02222e0121e05f997ad3df007e2cb1002ccda72c7aa0907aad9874`; every member was rehashed after authenticated Mac-to-GCP transfer.

A metadata-preserving local container also includes the **full native11, actual Share accessibility and import xcresults**, logs and source manifests: 14,240,882 bytes, SHA256 `ab4346f3d89c0d4ed86211803f99cd1228280f172ad234aafddbe84cce54f351`, 624 recorded filesystem nodes. Original compiled products and all original evidence remain local.

Two bounded calls to the original immutable archive helper failed with Google Drive **403 RATE_LIMIT_EXCEEDED** while resolving the encrypted destination. The first failed at 19:02:25 UTC; the normal later retry failed at 19:06:05 UTC. Both raw failures are preserved in acceptance.json. No credentials or archive configuration were changed, and retries stopped after the second failure. **This container has no verified encrypted offload or restore yet.** The separate earlier verified terminal-winner archive remains unaffected.

The full roundtrip, actual OS Snippet, editable forms, physical device and distribution gates remain open.
