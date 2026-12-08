# Lower19 runtime preparation and missing-device evidence

This evidence records source-controller staging and a blocked runtime admission. It does not record an executed test suite.

The product and test input is frozen at `7e906e280cf60ff4ddb4121aca8b480706fa3727` (15 methods, 19 expected expanded cases). Its signed packaging03 build is documented separately in `Evidence/Lower19RuntimePackaging03Build-20261208`. The application product changes remain at `4a3496a4cb13d71d432b0f426545886dfb028859`; importing these receipts changes no product input.

## Actual sequence

| Gate | Observed result | Evidence |
| --- | --- | --- |
| Stage01, 10:40 UTC | Refused before any controller-file write. The original first RAM estimate was 2,678,865,920 bytes, below the unchanged 2,684,354,560-byte requirement. | Stage01Refusal/STAGE-LIFECYCLE-PACKAGING03-CONTROLLER01.json (`0781ce4f`) |
| Stage01 closure | Controller PID/group 99504 absent. Destination, runtime gate, handoff and execution directory absent. | Stage01Refusal/LIFECYCLE-STAGE01-INDEPENDENT-CLOSURE.json (`2585d512`) |
| Stage02, 10:54 UTC | Eight exact controller files staged. The only stager source change is the exclusive receipt filename. Source/cache/product/generation checks passed, and runtime remained locked. | Stage02DeviceMissing/STAGE-LIFECYCLE-PACKAGING03-CONTROLLER02.json (`baa0e81e`) |
| Stage02 closure | PID/group 50882 absent; all eight file bytes/modes match. Runtime gate, handoff and execution directory absent. | Stage02DeviceMissing/LIFECYCLE-STAGE02-INDEPENDENT-CLOSURE.json (`86da98f0`) |
| Preactivation observation, 10:55 UTC | Original resource probe exited on the exact device-directory assertion before emitting any resource sample. This is not a memory-pressure measurement. | Stage02DeviceMissing/LIFECYCLE-PACKAGING03-PREACTIVATION-READONLY01.json (`9a82623f`) |
| Exact public device query, 10:56 UTC | `simctl list -j devices 1BD85C21-37D8-42FB-85A8-369C6D01FE63` exited 0 with no matches; the exact default device path returned ENOENT. | Stage02DeviceMissing/LIFECYCLE-PACKAGING03-EXACT-DEVICE-DIAGNOSIS01.json (`1891355f`) |
| Retained custody, 10:57 UTC | The original handoff/shutdown bytes and current eight controller files remain exact. Runtime admission files are absent. | Stage02DeviceMissing/LIFECYCLE-MISSING-DEVICE-CUSTODY01.json (`d47aa775`) |

The retained 10:08 UTC observation `c2b4b629` showed the same device available and Shutdown, with 2,685,812,736 allocated bytes. The later absence has an unknown cause. These receipts contain no deletion, erase, reset, boot, install or test action by the staging/observation phases. They do not establish who or what caused the disappearance.

## Acceptance and continuation

- Runtime remains **19 NOT_RUN**; controller materialization and signed compilation are separate gates.
- The original RAM/resource predicates and original test assertions were not relaxed.
- The original device's state, applications and prior acceptance must not be attributed to any replacement simulator.
- A dedicated replacement can be prepared through the existing owned simulator-creation mechanism. Actual creation, exact identity/runtime and new lifecycle admission require their own evidence.
- Physical iPhone/iPad, Apple Shortcuts UI, Snippet, Share-to-next-action and distribution acceptance are not established by this collection.

The two source directories include their original manifests and raw outcomes. `CONTENTS.json` indexes every payload in this collection except itself. The root review records byte and mode verification against those manifests; no source controller was executed during that intake.
