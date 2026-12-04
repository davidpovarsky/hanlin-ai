# Original W4 example propagation — source-only receipt

At source commit `6c80989a8e661d710aad4bedcb5ca8e7135df2b6`, one bounded exercise called only the existing exported `collectSDKSourceInputs` and `copySDKExamples` functions from `Scripts/MiniApps/stage-sdk.mjs`. The source was an isolated regular-file Git export of `Scripts/MiniApps/Examples`, not a staged or installed SDK.

## Observed result

The original collector admitted 78 files: the single original index and 77 project files. The original copy helper copied all 9 projects, preserving the 5 existing index records and all project source bytes. Each of the 4 new W4 projects contributed its 10 original files (40 total). Its generated copy index used the original schema and added the real `examples/<directory>` path and original authoring entry for every project. All input files were compared against the pinned Git commit before and after the call; the original helper sources were unchanged.

`INPUTS.json` was written before dispatch. `COPY-OUTPUT.json` retains the actual collector rows, output hashes and returned project entries. `RESULT.json` binds the command, Node 24.5.0 JITless execution, timestamps and raw output hashes. The temporary export/copy was removed after verification; it is reproducible from the source commit and retained driver. This was one source export exercise, not 9 app tests.

## Original product route

- `inputReceipt` recursively collects `Scripts/MiniApps`, including this one index and each new example directory, into the SDK source fingerprint.
- The existing `stageSDK` callsite uses `copySDKExamples` and assigns the returned entries to `engines[engine].examples`. It writes `examplesIndexPath: "examples/index.json"` in the original SDK manifest.
- `MiniAppsStudioSDK.examples` flattens the examples from those engine records. The existing Studio gallery iterates `sdk.examples`. No alternate index, catalog or renderer was introduced.
- `SOURCE-ROUTE.json` binds the exact original source files and relevant excerpts supporting this route. The caller is read-only source evidence; `stageSDK` itself was not invoked.

The new projects therefore enter the existing production route when the original owner produces and admits a later SDK from these inputs. The previous SDK 73ff artifact cannot contain or confer acceptance on these later sources. A source-qualified current shipping SDK, original compiler/Metro build, Studio import/install, native UI/Host persistence, RTL interaction, package isolation, relaunch and device gates remain open. No SDK producer, Host/native build, installation or native test ran here.
