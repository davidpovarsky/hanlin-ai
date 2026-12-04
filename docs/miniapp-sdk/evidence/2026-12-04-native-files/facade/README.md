# NativeScript files — facade and shared broker source checkpoint

This source leaf adds `files.readBase64/writeBase64/delete/list` to the original bound NativeScript Host facade. The native adapter routes those operations through its existing request admission, captured context, task map and invalidation. The existing Expo file wire implementation is moved into `HanlinHostServicesBroker.invokeHost` and reused by both adapters; storage still uses the original file service and package/app scope.

The original four areas, base64 payloads, missing-read null, empty-file bytes, error messages and successful acknowledgements are retained. The facade requires a real positive write/delete receipt and validates read/list response shapes. No caller-supplied identity selects a storage scope. Cooperative task cancellation checks precede native file work.

The current owner policy in task `1220016619489134` remains unchanged: original MiniApp contexts include the existing all/direct-access authority. Declared capability metadata does not introduce a new approval or denial gate. The shared existing broker enforces its actual context policy and path rules. The four W4 sample READMEs were already corrected in `6c809` to reflect that policy.

## Actual verification

- The five new test bodies were first run unchanged against the original generated facade. All five failed because that facade had no `files` namespace. Original baseline source hashes and the raw test report are retained.
- The actual edited TypeScript facade and its three canonical upstream facade inputs were compiled with the original TypeScript 5.9.3, strict checking and `skipLibCheck:false`. A private CommonJS output permits Node execution without modifying shipping generated files. This output is a test harness artifact; the shipping generator uses its own original ES module/declaration options.
- The same five test bodies then passed under original Node 24.5.0 JITless. They exercise exact wire bytes/areas and null-versus-empty results, independent bound providers with reverse completion, native-error forwarding, malformed/false receipts, and acknowledgement timing. Native transports in these tests are explicitly fixtures. They do not prove native file I/O, permissions, session invalidation or a NativeScript VM.
- The positive typed fixture produced no diagnostics. The negative fixture produced exactly three original TS2345 diagnostics: numeric path, unsupported area and byte-array instead of base64 string.
- All ten candidate source/test inputs were recorded before dispatch and remained byte-identical after it. These are five unique behavioural cases, not ten because a RED baseline also ran.

`facade-green-result.json` binds the actual compiler/test commands, temporary emitted-file hashes, complete source hashes and raw results. The original four action tests were not changed or rerun in this checkpoint.

## Remaining closure

Shipping facade/declaration regeneration is deliberately pending intake of the original closed FINAL04 Workspace restore leaves `7cf5ad095f97c2e01c806e909de40a7949baed91` and `9d09b913d6abf3f2cbd0ade5abb55016554a70c7`. Generation must use their complete native and typed source closure, not overwrite the owner's newer generator inputs. No generated shipping file has been hand-edited here.

Original Host/native tests, App compilation, installed NativeScript execution, actual storage/session/package-isolation/cancellation and SDK/Host production remain separate open gates. Existing frozen `99158` App and `3aeb` producer inputs are unchanged. This is an isolated source checkpoint for continuation and review, not shipping SDK or native acceptance.
