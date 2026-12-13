# Widget parameter: actual original projection

This change adds the existing `Widget parameter` localization to the canonical Hanlin catalog and to the original App Intents producer's selected keys. The generated Widget resource table comes from one actual run of that producer. No replacement generator or rendering engine was added.

## Product changes

| Path | Change |
| --- | --- |
| `Packages/HanlinPresentationSDK/Sources/HanlinLocalization/Resources/Localizable.xcstrings` | One 535-byte entry with the reviewed English, Hebrew and Simplified Chinese values; all 1,535 previous entries preserved. |
| `Scripts/SDK/generate_app_intents_resources.py` | One 24-byte key-selection insertion; the original producer functions remain exact. |
| `Packages/HanlinWidgetSDK/HostResources/HanlinAppIntents.xcstrings` | Actual original output: 160 selected entries, including all 159 prior entries without changes. |

The exact receiving parent is `d78f6b9e4036246d8172d0d67f856f1cea530802`. Root verified all three current preimages and the whole forward/reverse byte transformations. The complete integration inverse restores root tree `438e2a4961efccbeabed07d4ae5c79c30aace526`; publication additionally verifies every affected tree boundary. The previous five generated outputs and all unrelated source, dependencies and locks remain unchanged.

## Actual execution

The one original run was `job_063d7787ffc6`, from 08:47:25.450166 to 08:47:29.071820 UTC on 13 December 2026, as normal UID 999 in a new private namespace.

| Original command | Result | Observed command time |
| --- | --- | --- |
| `python3 -B Scripts/SDK/generate_app_intents_resources.py` | Exit 0 | 0.511069241 s |
| Same command with `--check` | Exit 0 | 0.475518155 s |

The resulting table is blob `c71c6ff9b5fc1bd3af383b53cc251b986758d022`, 94,805 bytes. Its only delta is one actual 535-byte insertion. All 159 previous raw entries, whole values and ordering remain exact. All 160 selected entries and 480 locale units match the canonical source. The host Swift file's body remains `60534af2366820d04daed2da519f5817274a570d`; its normal original write changed only modification/change timestamps. Three nonoutput inputs remain physically identical. All five files remain exact throughout the check and final capture.

The full original receipt, provider result, complete stdout/stderr, separate source review, AST-only result, input metadata, independent actual-output review and return record are retained alongside this document. Their original bytes are preserved, including integer nanosecond tokens. The producer's legacy stdout phrase “18 original retained” is unchanged and is not the independently established 159-entry preservation count.

## Review and custody

P authored the two source insertions and outer controller. Root independently reviewed their source before running the original producer. P then independently reviewed Root's actual output, full records and later return. An observer-only correction in the unexecuted controller predecessor is preserved in `CONTROLLER-CORRECTION.json`; it did not change product source, input bodies, original commands or limits.

`INVOCATION.json` records Root's exact tool content argument and returned job. The provider summary does not expose an independently measured server-side script-file hash, so that source attribution remains explicitly Root-attributed.

The separate return observed the controller and both producer children, their three process groups and owned namespace absent in two samples at 08:52:43.696574 and 08:52:43.951361 UTC, with the own lock free and no observation errors. Own future RAM and new-storage forecasts returned to zero. Retained files were not deleted. The observed 1,163,264 allocated bytes precede the separate 2,032-byte return file and are not claimed as the later total.

The maximum sampled simultaneous controller-plus-family RSS was 52,031,488 bytes. Sampling and the kernel lifetime maxima are distinct metrics; no continuous hard memory quota is claimed.

## Acceptance boundary

This evidence accepts original Python projection, the real original check, localization preservation and owned-scope custody/return. Swift compilation, Apple extraction, Widget placement, native UI, physical devices and real Shortcuts interaction are **NOT_RUN for this combined candidate**. Core's Widget Swift/test changes and Main adoption remain with their existing owners. No native, physical or TestFlight result is inferred from this source-level success.

See `INTEGRATION.json` for all exact source and evidence identities, `ACTUAL-PEER.json` for the independent actual review, and `GENERATED-INVERSE.json` for the complete actual-output inverse.
