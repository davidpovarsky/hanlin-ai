# NS pre-Home observation: actual compiler result and CI qualification

The unchanged source commit is e57757e449f273d5536584b970fbfe04f153516f (UI b187e1c53bff1873b9bf51500bbdbf592fead39ac892fc5578c8ca7d7647db36). The source/proof parent is 4dfe550b424320a795bfa6b39ebf1fdadf0f6417. This child adds only the evidence below; it changes no production, test, workflow, selector, assertion or deadline.

## Actual compiler result

The sole Mac owner executed the original seven-input whole-52 UI typecheck once on e577. It passed in 2.589756291010417 seconds, exit 0, zero stdout/stderr, with all seven source inputs unchanged. The original 120-second deadline and 5+5 owned shutdown remain. Actual receipt SHA256 is 16328dd47284348a333b2745537005e6c392cc0efb09649d898f80f186101767. Root accepted it in cf8f11062deb5530b4f495bb69dc16d7c6a556d93b0bd9c06940c61625ba64d4.

Attribution is local Xcode 27.0/SDK 27.0 UI-only. It is not an app build, Simulator/native case, hosted 27.2 acceptance, or a new compiler invocation on this proof child. Seven-input equality makes the actual result applicable to the unchanged source in this child. The complete 38-member terminal remains in H/ns-prehome-observation-ui-typecheck-e57757e4-terminal-r1; its full manifest is retained here, together with exact original receipts, logs, source snapshots, controller, toolchain and admission.

## CI reuse boundaries

The actual prior full portable command ran on c1f3941f96b20a465b43a5e24b9ac75be2506e6e: 796 identities, 794 PASS and the same 2 original SKIP, across 65 modules. It retains that source attribution. Across its complete 20,469 recorded tracked paths, 20,466 mode/blob rows match e577 and 3 differ: the shared UI, observe_liveactivity_lifecycle.py, and test_liveactivity_lifecycle.py. No original path is removed. The inherited branch adds 38 proof files before this NS source/proof chain.

All 65 module names remain present; 64 full module bytes/modes are exact. The lifecycle module preserves its 10 original methods and contains 4 added replay controls. Therefore the whole c1f 796 outcome is not eligible as a complete current-source pass, and no aggregate 800 PASS is claimed. No CI command was run for this seal.

There is separately retained actual 14 PASS lifecycle evidence from the earlier controlled source directory. All 20 recorded before/after Python inputs match e577 and 4dfe exactly, including test/observer and imported dependencies. That bounded prior result remains eligible with its original execution attribution. It does not close current native admission or automatically aggregate with the other c1f cases.

Direct source inspection distinguishes path strings from byte reads: affected-validation uses the UI path as a constructed changed-file input; fixture-producer controls write their own synthetic UI bytes. Native lifecycle source_identity/load_inputs read and hash the real current shared UI, so fresh native source/fixture preparation remains required. Literal inspection is not claimed as exhaustive dynamic dependency analysis.

The adjacent source-comparison and consumer records provide actualGit objects, recorded source hashes, preservation rows, and qualified limits. A fresh full CI run, if required by root's publication/dispatch gate, remains pending rather than relabeled.

## Retention and release

All raw historical results remain immutable. Complete compiler terminal payloads not copied here stay at their manifest-bound H paths. This documentation commit authorizes no publication, API/POST, test, compiler or native run. Root owns a later fresh remote-state check and normal non-force publication of the isolated NS branch. Integration/PR/main and every other existing ref remain protected.
