# Installer sparse-bootstrap selected regression

The original sparse bootstrap omitted the existing NativeScript CoreSupport Package.swift, although the canonical package manifest requires it. The two-file fix adds that one bootstrap path and one real-Git regression without selecting the native payload.

The same test bytes ran once against the original installer and once against the candidate. The baseline failed specifically at the explicit is_file assertion for Packages/HanlinNativeScriptRuntime/Sources/HanlinNativeScriptCoreSupport/Package.swift (one test, 0.140 seconds). The candidate passed that one method (0.144 seconds; no errors or skips). These durations are raw observations, not performance claims. The original failure is retained unmodified.

Actual/ contains exact original stdout, stderr, command results, driver failure/success status, provider terminal records and separate closure-provider outputs. Root/ contains the authentic baseline and regression acceptance plus actual source-merge receipt. COPY-MAP.json binds every copied file to its original path and hash.

The complete paired physical-custody records and original input vector remain at the exact durable paths and hashes in FULL-CUSTODY-REFERENCES.json. They are not replaced by a shortened closure. Both recorded test children/groups were absent in the original separate paired checks; that is not a whole-host or all-descendant claim.

The source was executed before commit on fixed base 17449361, committed as donor 6315f47e, and normally merged by Root as e959c3d2. MERGE-INPUT-JOIN.json independently joins the four candidate source inputs at the actual merge to the frozen/tested bytes. Source/SOURCE-MANIFEST.json is the original pre-execution freeze; its actualTests=0 remains historical. Current selected outcomes come from the original actual records and Root acceptance.

All 13 pre-existing test methods remain unchanged. The full 14-method suite, generator, Swift/native route and 11 Share UI methods remain NOT_RUN in this evidence cut. Any separately qualified full-suite execution needs its own current input binding. Nothing here claims system Share behavior, a subsequent Shortcut action, or native acceptance. Original metadata preparation diagnostics and the pre-dispatch observer shadowing finding remain in History/.

This packet is prepared outside Git for Root review. No source, donor, Root/WCI worktree, shared config, push, merge, test or native operation was performed while preparing it.
