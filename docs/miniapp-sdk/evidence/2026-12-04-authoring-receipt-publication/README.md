# Authoring success follows its persisted receipt

The original build operation set succeeded=true and published preparedPackagePath before writing hanlin.validation.json. A real EISDIR write error then returned a successful report with an error diagnostic, and the existing failure cleanup did not run.

The fix writes the successful, relocatable receipt first, then publishes success and the package path. A failed write keeps the default failure result and uses the existing owned-stage cleanup. No new producer, store, queue or permission policy is introduced.

## Regression evidence

The same two added tests used actual original TypeScript6.0.3, Node24.5 JITless and the real filesystem. The explicit SDK descriptor is a test fixture; it is not a shipping SDK or NativeScript/ScriptWidget runtime. A resource directory occupies the receipt pathname and causes actual EISDIR. The test requires false success status, no importable path, removal of only the newly owned output, and preservation of original source/resources and a separate previous package.

Baseline: one failure plus one passing successful-receipt control. Candidate: two PASS, zero FAIL/SKIP. The control reads the actual receipt and revalidates the emitted retained-source package. All four source/test inputs were hashed before and after each run. The same two test bodies and all twenty-five original test bodies are unchanged between runs. The twenty-five older cases were not rerun.

BASELINE-RESULT.json and CANDIDATE-RESULT.json bind the raw logs, actual argv and source hashes. VERIFICATION.json also binds the exact candidate and original test prefix.

## Source applicability

SOURCE-IMPACT.json records original RuntimeHost module/test membership and the unchanged sixteen native recipe inputs. This changes one actual Host module and its test; the existing Host archive cannot be relabeled as containing the fix. Original PRO03 must admit a later source-bound payload through its normal process. Host4a, SDK3aeb, App99158 and catalog c43 were not edited, rebuilt or retargeted. Full Host, shipping SDK, native/app/provider/install/device acceptance remains NOT_RUN for this leaf.
