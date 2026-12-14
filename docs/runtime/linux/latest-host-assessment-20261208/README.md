# Bounded 39e consumer-host and Node staging assessment

The newly retained Share11ConsumerBuild02 evidence establishes a signed RequestFile consumer build. It does **not** supply the original CPython Swift Apple callback and full RuntimeCore service graph required for three-engine coexistence. The latest Libffi installer correction does not affect the unchanged Node native/catalog inputs or the recorded coexistence staging path. A separate four-file Host source drift prevents wholesale transfer of the old Host receipt to the entire current source tree.

## Exact source and observed scope

The source comparison is `65901ab12e170d140b6317a71a238f6a464bf895` to `39e7a491c3fa61fd0325cbb96fef0669b52cb5a0`. The published Share11 evidence is retained under [published/](published/), with exact Git paths, sizes and hashes in [retained-inputs.json](retained-inputs.json).

The actual consumer run used source `af437518b474f38bacec7325d0fc888d1b79483c`. Its original build exited successfully and signatures/static loader checks were reviewed by its owner. It freshly compiled two host files and two complete test files, with **zero fresh production Swift files**. It reused the previously produced `HanlinRequestFileNativeHost` framework. The published loader receipt records **zero runtime tests**, the runtime app manifest says `runtimeAdmitted: false`, and live type/dladdr identity remains `NOT_RUN`. These observations are preserved as the other owner's receipts; this audit did not execute the consumer.

## Why it does not close the CPython prerequisite

The original retained producer workspace exists on Mac2 at `/Users/m1/builds/hanlin-request-file-af437518-3be487f3/native-reuse-attempt01`. Its source manifest SHA256 `943548709c0bb1d02232b786d2c49541ccfd3efb887be61b54e79bf4a55c2727` and complete fixture manifest SHA256 `9e32d76c1f9b21d1871eb908da3bbe902de671adb6328dc2e00f1dfc73cdd6b8` match the published consumer controller's references.

That projection contains 145 original production/fixture Swift sources and two whole test sources. It freshly builds the 87-file ScriptExtensions target, reuses five complete target objects and the original 113-member dependency archive, and explicitly excludes a whole-app acceptance claim. Its source inventory contains no original RuntimeCore source entries. The retained NativeHost anchor imports Platform/Script contracts, compiler, store, extensions and the legacy widget fixture. Exact projection/anchor/package text is in [retained-host-source/](retained-host-source/).

The original 52,984,047-byte framework link map was streamed and checked against its published SHA256 `c07f074d476cada0fdf69af389dddfa9669d3f3c01ee7e359ed710c20c31d0c6`. It contains zero literal matches for `HanlinPythonInvokeApple`, `PythonRuntimeBridge`, `PythonAppleContext`, `Py_Initialize`, `PyConfig`, `HanlinRuntimeAppleBinding`, `RuntimeCommandDispatcher`, Python/Shell/Node runtime services, `HanlinHostServicesBroker`, `IOSSystemLite`, `AppRuntimeCore` or `HanlinRuntimeBroker`. This is a statement about the authenticated source projection and retained link-map text, not a new executable symbol inspection or runtime observation.

The current original Python native bridge still creates the Apple callable, and `PythonAppleContext.hpp` still calls the strong `HanlinPythonInvokeApple` declaration. Its Swift definition remains in `Python/PythonRuntimeBridge.swift`; it depends on the original Apple transport, IOSSystemLite/resource and execution support. `HanlinRuntimeAppleBinding` constructs the original `RuntimeCommandDispatcher`, which depends on Python, shell and Node services and invokes `HanlinHostServicesBroker.shared`. These source files are unchanged across 659→39e; their hashes are retained in the Git assessment.

The projected compiler flags expose Python and Node header/module-map paths. That visibility supplies neither the missing linked Swift callback nor its service implementations. A qualified source-matching original runtime/application host and its real dependencies remain necessary; this RequestFile-only product cannot be used as a callback substitute.

## Libffi delta and Node impact

`Scripts/SDK/native_artifacts.py` changed from SHA256 `fad044e7a60c72a40c59795a83b4394dc163715122282054c8713c29265d9e3b` to `2e608da621da4205e738d75bd9143ef1164183db85acf4220bdd099603cd6570`. The AST comparison shows one added function, `verify_pristine_tracked_libffi`, and one changed function, `install`; 31 other functions are unchanged. The added branch requires the exact Libffi target, xcframework kind and destination, authenticates pristine tracked files/modes against the verified archive, and retains existing handling for other unmanaged targets. The actual diff is [published/libffi-installer.diff](published/libffi-installer.diff).

The SDK catalog remains SHA256 `c43be9d4b0558cac48e460243a696d06edd60c26a6ba427188528ecaa2ea591b`. All seven Node bridge/package/license source inputs selected by the coexistence helper are unchanged from its audited source. NodeMobile's catalog ZIP remains SHA256 `4961d30c9f061d04f6ba7ab02e16505b4e6100a4aedc43a3f27d57fb29ff5597`; its Simulator binary remains `353324c68fe2dc42053477277fdc4cc48147a381b8b507f041e64f1201b293f0`.

The recorded coexistence staging helper at `e04bcdbb86575e451cc60a1c544fa6bbaa7b40a4` (SHA256 `26e2fa66949a07d2c78cabdc94416fe782c9ed82e8ab8af39b57ba3cd6ded5b7`) reads the original catalog and authenticated archive inputs directly. It does not call/import the changed SDK installer. This establishes the narrow lack of impact from the new Libffi branch; it is not acceptance of all native installers, new staging, Mac S2 or complete application compilation.

## Host freshness limit

The complete Node tree is not unchanged from coexistence source `aa2ad17349f7b7ba1b2c302f5049a3d1e83077ab`. These four paths changed before 659 and remain changed at 39e:

| Change | Exact path |
|---|---|
| Added | `AI_HLY/Downstream/RuntimeCore/Node/Host/Tests/miniapp-visual-native-values.test.mjs` |
| Modified | `AI_HLY/Downstream/RuntimeCore/Node/Host/miniapp-authoring.mjs` |
| Added | `AI_HLY/Downstream/RuntimeCore/Node/Host/miniapp-visual-native-values.mjs` |
| Modified | `AI_HLY/Downstream/RuntimeCore/Node/Host/miniapp-visual-structured-values.mjs` |

Their exact current hashes and sizes are in [latest-host-git-assessment.json](latest-host-git-assessment.json). No further Host changes occur in 659→39e. The actual coexistence receipt remains evidence for its recorded original Host archive and sources. It is **not transferred wholesale** to current 39e Host code; no fresh authoring-path or full application result is inferred. No rerun or restaging occurred here.

## Reproduce the bounded read-only audit

[audit_latest_host_scope.py](audit_latest_host_scope.py) has two modes. `--mode git --git-repo <verified-repository>` reads the exact frozen commits and receipts. `--mode host --host-root <retained-producer-root>` validates the exact Mac2 source/fixture identities and streams the original bounded link map. It does not fetch, stage, build, run a consumer or invoke a native symbol tool. The retained private producer inputs are required for the host mode; no full binary or archive was copied into this commit.

Both modes were executed successfully. Their results are [latest-host-git-assessment.json](latest-host-git-assessment.json) and [latest-host-host-assessment.json](latest-host-host-assessment.json); [audit-execution.json](audit-execution.json) records hashes and times. [manifest.json](manifest.json) authenticates all text payloads except itself. Product/physical-device acceptance remains false.
