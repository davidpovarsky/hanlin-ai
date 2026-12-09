# Prepared original candidate metadata refresh

Status: SOURCE_PREPARED_NOT_EXECUTED.

The prepared capture-source.py differs from the retained original by exactly one string literal: its private output directory. All other AST fields and all other source bytes are unchanged. The exact original endpoint-input bytes and the prior six-request receipt are retained here for custody. Neither the original nor the prepared capture script was imported or executed during preparation.

The original six metadata GETs are latest SwiptermKit release, fixed 0804 tag ref, Kit main ref, fixed binary release, own PR48, and original App160 branch ref. The original separate optional repository-secret request is preserved with its names-only jq selection. Raw names stay private; no secret values are requested. No artifact body is requested.

Root alone may execute the recorded command once after checking its source SHA, the endpoint-input SHA and absence of the actual output root. Use a finite outer deadline (90 seconds suggested) and keep Python assertions enabled. The unchanged script gives each of seven sequential gh subprocesses an 8-second timeout and has no retry. It does not itself impose a response byte cap or an overall wall deadline, and a subprocess timeout can precede the current call's raw stdout/stderr save. Preserve the partial result and wrapper terminal diagnostics if that happens.

The script records the current latest release separately from fixed 0804/tag/binary metadata. It does not automatically change pins or promote runtime, security, licensing, product, or distribution acceptance. The tag ref raw object type must be consulted before interpreting its recorded SHA as a peeled commit. Repository secret-name availability does not establish organization/environment inheritance or effective-job permissions.

The actual output directory has not been created. Preparation used only retained Git text and standard-library source inspection; there was no HTTP, collector, test, native operation, root Git mutation, or publication.
