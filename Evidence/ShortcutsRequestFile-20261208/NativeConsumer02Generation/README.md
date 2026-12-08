# Native request-file consumer: generation and semantic project qualification

This cut preserves the successful source stage, the original failed generation-controller result, and a separate successful read-only qualification of the generated project's framework reference. No build, signing, runtime test, simulator, or device action was performed in this cut. The 11 request-file runtime cases remain **NOT_RUN**.

## Observed outcomes

| Phase | Actual outcome | Evidence |
| --- | --- | --- |
| Source stage02 | Exit0, 185 payload files / 1,933,014 bytes; 2,338,816 newly allocated bytes; controller elapsed3.0407s | Stage receipt29cc294c; independent PID/PGID39618 closure9ca36182 |
| Original XcodeGen generate01 | Generator child0 and guardian0; generator elapsed0.112441s. **Overall original controller FAILED** its project postflight assertion | RESULT82faf5b6; run UUID7055cb85-5b4b-497f-96e0-41ae33d10469 |
| Original generation closure | Controller40478, guardian40502, generator40503 PIDs/PGIDs observed absent; three generated files retained | Independent closure99c190c6 |
| Synthetic source guard checks | Six GCP methods passed. They exercise path identity rejection/acceptance only; they are not native Hanlin tests | SemanticSource01/PURE-GUARD-TESTS.json and exact source/test files |
| Separate original-plutil qualification01 | Exit0 in1.783222291s; exact semantic framework reference and source/product identity checks passed | Qualificationa24ec18b; job_a769b3a7c09d |
| Qualification closure | Controller PID/PGID67866 observed ABSENT_ESRCH at09:57:16 UTC; original failure and three generated files unchanged | Closure3ff3679c |

## Why the original controller failed

The original d86 controller required the absolute producer framework path to occur literally in the generated PBX text. XcodeGen emitted a valid group-relative PBXFileReference instead:

`../../../xcode-derived/Build/Products/Debug-iphonesimulator/PackageFrameworks/HanlinRequestFileNativeHost.framework`

The exact generated PBXProject has empty `projectDirPath` and `projectRoot`; its main/display groups have no filesystem path component. Apple's original `plutil -convert json -o -` parsed those existing bytes. The separate qualifier resolved the reference through its actual group ancestry to the exact original producer framework. Its binary remains SHA256 `a13b387265b4f966957bb8dcdfdbf98fe960a1be9a63e5fd6865e5b701b98a48`, 83,345,656 bytes. Exact regular-file identity, mode, hash, canonical path, and complete framework file-set checks passed.

The original RESULT82fa remains byte-for-byte **PHASE_FAILED_OR_BLOCKED**, including the original assertion error and false generationPostflightPassed flag. XcodeGen was not rerun. The separate qualification is additional evidence; it does not rewrite the original outcome.

## Scope of the successful qualification

Before and after qualification, all185 staged source/controller files and14 produced inputs were checked against their original receipts. The original failed result/run identity and all three generated files were bound exactly. The helper source is the byte-identical reviewed1b4 prefix; source02 adds only the empty project-root field/canonical-directory boundary identified during root review.

The parsed graph links the exact framework once from each original app and test target, embeds it only in the app, and sets CodeSignOnCopy on that exact embed entry. Both host configurations set SKIP_COPYING_TEST_FRAMEWORKS=NO. Original private-package/raw-object/archive113/old8358-image rejection checks remain. These are project-graph facts; actual consumer linker maps, signing, XCTest support copying, runtime image identity, and11 test outcomes remain open.

The qualifier retained the original paired/postflight memory, swap, disk, ownership and16MiB sampled-growth predicates. All three pressure samples were1; swapouts stayed23899228 and observed producer allocated bytes stayed697,663,488 before the bounded new receipt. Only original read-only resource probes and plutil were launched. The original353 cached-copy and80 external-header verification remain mandatory for any future build; this narrower qualifier does not claim to repeat them.

## Custody and source boundaries

The earlier producer build remains FAILED65 with7190 duplicate-symbol diagnostics. Its completed a13b framework is an explicitly retained input; no production source was sliced or replaced. The original87 production Swift sources and whole request-file test file are unchanged. No old8358 framework is accepted alongside a13b.

Source01/02, original raw results, their independent closure observations, admissions, peer helper review, and tool receipts are retained here. Raw Native files retain their original bytes and0644 modes. GCP proposal artifacts are normalized to Git0644 where necessary, with source and destination modes recorded in CUSTODY.json. This is evidence publication, not a new phase admission.
