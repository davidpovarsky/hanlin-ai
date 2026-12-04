# FINAL-05: exact original widget observer repair intake

The current observer rejected the original native Matrix tagged integer wire value because it expected a Python float. Its old test fixture also authored floats, so it concealed the mismatch. The exact existing repair from `ed55e2d5d9936a52b00b4ee95aadd4cab892bb88` has now been admitted into the current source.

## Changed original files

- `Scripts/ProductSplit/observe_widget_state.py`: preserve integer count in the strict expected state; retain the first actual rejected transition as bounded diagnostic evidence without replacing or weakening the original rejection.
- `Scripts/CI/Tests/test_widget_state_observer.py`: use original tagged integer/Boolean wire shapes and the existing historical regression, rejecting numeric-float, Boolean, string and fractional impostors.

Both full candidate files are byte-identical to those files at the original historical commit. No UI test file, renderer, engine, SDK generator, native test assertion or acceptance classification was changed. The separate historical paired-descriptor module and its callers were not partially copied.

## Current-source reproduction and validation

At current baseline `9d2a1cea5014a949fa8ebfc4ef4a1f691bb8b0b3`, the original historical tagged-integer test failed before the reader repair with exactly `The actual AppIntent did not commit exactly the intended typed state transition`. The test is an input-type regression, not a fabricated native run.

After the exact reader repair, all22 original widget observer controls passed, including the new-to-this-branch tagged-integer test and negative type/nonce/identity/UI-binding controls. All12 affected original fixture-producer controls also passed. These are34 portable control tests, not34 system/native acceptance cases; no simulator, widget placement, signing or producer/native lab was launched.

UTC: baseline02:18:12–02:18:13; observer22PASS02:18:43–02:18:44; fixture-producer12PASS02:18:44–02:18:46, 4 Dec2026. All commands, return codes, source digests and raw logs are retained.

## Remaining historical intake

The `ed55` UI hunks (actual app icon versus widget icon, exact Shortcuts input-type action) remain owned by the UX worker. The historical `paired_descriptor_products.py` module is absent in the current branch, and so are all its callers. Therefore the current branch does not have an unresolved import caused by that missing module. A same-build descriptor route must be reviewed and admitted together with its original caller/receipt changes by the native acceptance owner; copying only the module would not establish acceptance.

The `c562bf7` runtime harness intake remains with the runtime worker. Existing signed8401 and historical native receipts keep their original source boundaries.
