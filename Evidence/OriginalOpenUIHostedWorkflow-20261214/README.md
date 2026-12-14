# Original OpenUI workflow intake

This commit adopts the reviewed focused path in the existing build-runtime-bundle workflow into the owned PR90 branch. It adds no runtime, renderer, product source, package lock, signing or release change.

The immutable workflow is cb0a9a3d1263c742d3e4a6ce0aa278cc881ce34f. Main owner merged this exact file in PR92 (merge 2bc0fe3d519ff4e78e6a3ffbfcd8e9cc89b478de) and explicitly assigned one closed invocation to D14 via msg-01d43d2d99a844bcbd3a8bb7f65083bd. The only authorized inputs are host_only=true, openui_services_only=true, publish_release=false, force_rebuild=false, reuse_artifacts_run_id empty. The original default path is not dispatched.

The original fixed source remains 0314486abb46e489a2f11cce285bfbc80403ac8e, controller a1811853ff053423797de1c4be80c572c1559502 and input c8b4126c27b630ae62ea64471c7adbdcfa50e5b7. The preceding NativeUI12 intake is outside this selected cohort. Existing job gates, original release bodies and original resource limits are preserved.

Actual inert syntax qualification returned 0 in 1.66 seconds: one embedded Python body parsed/compiled, 24 multiline Bash blocks parsed with bash -n, and one fixed JSON input parsed. Target workflow/controller commands and the four functional cases were not executed by that check. The raw stdout and provider record retain the exact resource qualification and its limits.

This intake does not claim a dispatched run or a functional PASS. Root must bind the reviewed client to the actual published head, observe fresh capacity and workflow state, and join any equivalent active run before the sole permitted POST. No automatic retry is permitted. Runtime, UI, Apple, physical-device and release acceptance remain separate.

Original source/author files intentionally retain their status at authorship; ROOT_INTAKE.json and actual syntax evidence record the later disposition without rewriting history.
