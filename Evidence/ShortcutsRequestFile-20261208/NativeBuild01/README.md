# Request-file native build01 — failed link, no runtime result

The first native build for the exact `af437518b474f38bacec7325d0fc888d1b79483c` request-file candidate ran on Mac2 at 2026-12-08 07:55:25 UTC and finished at 07:56:23 UTC. Xcode returned 65 after 57.964 seconds. The strict guardian returned 125. The complete original result and native log remain in `Native/execution-build01`; the original xcresult has seven files.

## What actually completed

Stage03 verified all 353 reused files, 80 original external headers, 87 production Swift sources, three generated project files and the exact empty directory skeleton created by the original preparation. It installed only the six reviewed controller files. Both admission samples passed the unchanged resource predicates. The independent stage PID and process-group closure was ESRCH before the native build.

The original HanlinScriptExtensions source file list contains all 87 source files plus the generated resource accessor. Xcode produced the fresh module/object and an arm64 HanlinRequestFileNativeHost framework. Its binary is 83,345,656 bytes with SHA256 `a13b387265b4f966957bb8dcdfdbf98fe960a1be9a63e5fd6865e5b701b98a48`. The framework link map includes the two fresh objects, each of the five reused original objects exactly once and 22 members of the verified retained archive. No old HanlinRichStateNativeHost framework is linked. This records a produced image and source compilation, not a successful overall build or runtime acceptance.

## Actual failure and scope

The test bundle link failed with 7,190 duplicate symbols. The raw linker command includes each of the five ReusedOriginalTargets objects twice. The private native-host package's unsafe linker flags propagate through the host and direct package dependency. The app's debug image also receives those objects in addition to the dynamic framework. Therefore removing one duplicate argument would not by itself establish the required single image for shared types.

Production source, original tests and assertions were not changed. The narrow next source proposal uses the existing Lower consumer pattern to reference the exact built framework directly. Any next generation or build needs a separate reviewed source and actual resource admission. No retry was dispatched.

## Closure and limits

No resource abort or signal was recorded. The guardian observed one indeterminate EPERM state and then an actual absent process group; the raw observation is retained. Its nonzero return is not rewritten. All 43 known PIDs and 38 known process groups were independently ESRCH at 07:57:44 UTC; the controller and guardian process groups were also checked absent in the read-only link review. All 40 observed compiler workers closed. The original source/cache guards and build growth postflight passed. The 1.5 GiB phase forecast was released in the original inbox.

Runtime tests executed: **0**. The 11 request-file cases remain **NOT_RUN**. This candidate is separate from quota27, schema59, Lower19 and the previous system Shortcuts proof. No signing, simulator boot, installation, physical-device test or distribution occurred.

The full 52,984,047-byte framework link map remains in the owned Mac namespace; its hash and complete object table are in the product review. `proof.tar.gz` contains all 22 transferred payloads, including the complete result, native log, xcresult files, original fixture inputs and derived product/closure receipts. `CUSTODY.json` binds every published payload. The earlier Stage01/02 failures are preserved in the preceding NativeBuild01Staging evidence.
