# Simulator0804 R4 source-only continuation

The original R3 setup succeeded through exact generated dependency admission, then the newly created Simulator did not finish its reported data migration within 120 seconds. The separately frozen outcome and diagnosis remain unchanged. This source proposal increases only the owned readiness stage ceiling to 240 seconds and binds a fresh R4 attempt/workspace. It does not diagnose the migration delay or predict success.

`dispatcher-r3-to-r4.diff` preserves the exact delta. `source-qualification.json` records AST/source/spec comparisons: the boot function differs operationally by one integer argument; seven other consumed sources and 26 other functions are unchanged. The original Git-cache topology/admission fix, resolver options, original sandbox, precise pins, fixture, watchdog, result checks and owned cleanup remain identical. No behavioral controls, source imports, compiler, package/network request, device operation or runtime execution were performed during preparation.

The active 600-second deadline governs the full operation, with unchanged 650-second campaign and 45-second cleanup. Resolver120/readiness240/test 300 remain individual maxima; they cannot all be guaranteed their full maxima if the active deadline is reached. All memory/storage/jobs/test caps and first-failure behavior stay unchanged. Actual R4 input/resource eligibility is a later root-owned check.

The independent source review is pending at this freeze. Root retains sole dispatch authority. Every actual R4 stage is NOT_RUN, and no current Simulator, physical-device, product, security, distribution or G0/G1 acceptance is inferred.
