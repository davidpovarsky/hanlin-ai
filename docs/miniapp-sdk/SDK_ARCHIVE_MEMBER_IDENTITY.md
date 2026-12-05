# SDK archive member identity

## Scope

The original authoring-guide checker accepts an exported RuntimeHost ZIP through
`--sdk-archive`. Its `extractOriginalSDKArchive(archive, destination)` function
selects non-directory `MiniAppSDK/` members with Python's original `zipfile`
implementation. The CLI creates a private temporary directory, calls the
extractor, then uses the original SDK reader and guide validator. It removes that
temporary directory in its existing `finally` block.

This change is confined to that function, a new focused test file and this
document. SDK production, runtime import/install, metadata, manifests, compiler
resolution, guides, existing tests, CI triggers and release controls are unchanged.

## Demonstrated defect

On the unchanged source, an archive containing two `MiniAppSDK/member.txt`
records returned successfully and replaced the first payload with the second.
Two different names, `MiniAppSDK/member.txt` and
`MiniAppSDK/inner/../member.txt`, did the same. The original containment check
kept both paths inside the selected root but did not establish a unique member
identity.

The bounded original-function diagnostic used the complete five-file original
static JavaScript closure. All source bytes remained unchanged. Node 24.22.0 and
Python 3.12.3 executed two duplicate fixtures and one successful distinct Unicode
control; this was not a whole SDK, compiler, App or native run.

Evidence:
`miniapps-ci-release/EXTRACTOR-ORIGINAL-REPRO-14.json`,
SHA `e78d1fff4e84276ef000aacbeaf78a69a1d93d5df4269ba10560b0f2b80e01a7`.

The current checker is exactly the one in the completed SDK05 delivery
`df07b8da7933e66180df8bfa8838a8617b6be00d`. Its historical shipping receipt
`docs/miniapp-sdk/evidence/sdk05-current-shipping-20261124/receipt.json`
(SHA `f8c940f0ae15dd3ec5a8778a5028c937da4e6ef3f7c3b37ed8a095eb9b623ecf`)
retains the actual earlier guide execution. That old result is not relabelled as
fresh validation of this change.

## Correction

Before writing any selected file, resolve each selected member with the original
path rule, retain the original containment check, and reject a repeated resolved
output path. Equal payloads do not make duplicate members unambiguous. Unique
normalized names remain accepted; there is no new spelling policy.

After admission, read the same original `ZipInfo` records in order and create
output files exclusively. An existing file or alias recognized by the actual
filesystem cannot be overwritten. No case folding or Unicode normalization is
invented. Existing selected files now cause a failure; the existing CLI's empty
private destination remains compatible.

Read each payload before creating its output file, preserving the original CRC
failure behavior. Parent directories may already exist when a read fails.
Exclusive-open, CRC, file/directory and other I/O failures may leave earlier writes
inside the caller-owned destination. This is not an all-or-nothing archive
transaction. The original CLI still cleans its own temporary directory.

Directories and members outside `MiniAppSDK/` remain ignored. This adapter does
not independently decide whether an archive is a complete valid SDK. The original
subsequent SDK reader, manifest and guide checks retain that responsibility.

## Focused validation contract

The new `Scripts/MiniApps/Tests/sdk-archive-extraction.test.mjs` imports the actual
exported extractor through its original module. Its child process captures
original Python diagnostics; it does not substitute filesystem calls or an
extractor implementation. Tiny real ZIP fixtures use Python `zipfile`, fixed
timestamps and test-owned temporary directories.

The authored suite has **18 named cases**:

| Group | Cases | Required behavior |
|---|---:|---|
| Ambiguous member names | 7 | Exact duplicate, equal payload, dot/parent/repeated-separator/Unicode aliases and two noncanonical names fail before any selected file is written. |
| Original containment | 3 | Escaping selected paths keep the original error and leave an unrelated sentinel unchanged. |
| Existing output | 2 | Regular files and a resolved in-root symlink cannot be overwritten. |
| Valid selection | 1 | Exact binary and Unicode bytes, distinct nested basenames, unique normalized input, directories and ignored Host duplicates preserve original selection semantics. |
| Empty selection | 1 | Directory-only/non-SDK input preserves the extractor's existing no-output behavior, without claiming SDK validity. |
| Malformed ZIP / CRC | 2 | Original ZIP parser failures remain visible; CRC failure does not create the current output file. |
| Actual filesystem identity | 2 | Case and normalization witnesses determine the current filesystem's behavior; distinct names stay distinct or exclusive creation rejects the observed alias without replacing its first bytes. |

Each fixture and extraction child has an explicit timeout. Cleanup only removes
that test's own `mkdtemp` subtree. Filesystem identity tests report the observed
platform, not assumed macOS semantics.

The original-source RED selects only the nine ambiguous/overwrite regressions:

```sh
node --test --test-name-pattern='^(rejects ambiguous SDK member identity:|rejects existing output overwrite:)' Scripts/MiniApps/Tests/sdk-archive-extraction.test.mjs
```

The corrected-source GREEN selects only this new suite:

```sh
node --test Scripts/MiniApps/Tests/sdk-archive-extraction.test.mjs
```

The focused runs completed on GCP using **Node v24.22.0** (actual binary SHA
`67ca5783febb8bf85736c79fcdd92c8d6d465a0eb2a082672bcdfa76a506751c`)
and **Python 3.12.3** (actual binary SHA
`6aadb2fdb67d93edade833a074619e6be6b060d25ef47b0cebb6f0aa952bd410`).
No package installation or runtime substitution occurred.

| Phase | Exact source | Actual result | Duration |
|---|---|---|---:|
| Original-source regression | `f3436f09737069a6ff3eee8b99644b40439b748c` | 9 selected cases failed for the expected silent-success/overwrite assertions; exit 1; zero skipped/cancelled. | 2.223 s |
| Corrected-source acceptance | `504c00208479ecc28157aed748ecec867df759dc` | 18 passed; exit 0; zero failed/skipped/cancelled. | 6.597 s |

The test blob is identical in both phases
(`78faeedbc20cef5739682312d420f351c19e7250`, SHA
`03ba74c5a067ab210055d245b5bb46fb964804567e232a476e0cd6d64cfac47f`).
All six actual source/test inputs and both runtime binary hashes were checked
before and after each phase. Both test-owned temporary trees were empty after
execution. The four recorded child/supervisor PIDs were absent and the owned phase
lock was acquired/released independently after completion. These are portable
GCP filesystem observations; no macOS filesystem or native acceptance is claimed.

Evidence is retained under
`/mnt/development/projects/evidence/hanlin-completion-a88b616f/miniapps-ci-release/`:

- `ROOT-SOURCE-PEER-25.json`, independent full source/test review:
  `694e6e7bc4e0d8975089508ed43bf50ff21191c68b593f94cd173d8077cac8bb`.
- `EXTRACTOR-GATE-PLAN-26.json`, exact six-file closures, commands and runtime
  fingerprints:
  `eaee46ad2e8e97fd45317e898da6cb9f06157db5aad9ace2c15cfbe509675f2f`.
- `focused-node-504c/red-result-27.json`:
  `96cddc7b801c004483e6d57875ed7f83cf65eaafb289f6c9e58b8fb564003f69`;
  original raw TAP SHA
  `acf08c85f1d7adca243e3f81d553b7d8297b43da924199cfbb946a1c36c0cf8e`.
- `focused-node-504c/green-result-27.json`:
  `d19e557c827c73f2d33f464ce165c82803e9b23ef4efa9ff83dc1cfb3993bb6e`;
  actual raw TAP SHA
  `7780c9f52ecb4ab4f88a3b712a13ba2fecf7208a2801efdf6e89b171a758b14f`.
- `EXTRACTOR-PHASE-CUSTODY-28.json`, source/raw-log/PID/lock readback:
  `ad1f8b92a8af77f41f1f788932a5fa98a44d7d1f11f4b10add8dfd1c3725b456`.

The existing `.github/workflows/validate-app-split.yml` invokes the original
checker through `--sdk-archive`; that caller is unchanged. This leaf does not
add or execute a workflow step. Its new suite was run only with the focused
commands above. Earlier SDK05, guide, native and App evidence retains its original
source and scope. Preparation-only read/parser diagnostics and the actual RED
remain intact; none is hidden or converted into a GREEN result.

## Acceptance boundaries

The exact three-file leaf does not close SDK07, SDK08, native Host import,
full-guide/type checking, App, simulator/physical-device, SDK production, signing
or release requirements. No prior native or guide cohort is replayed. No size
quota, alternate ZIP parser, new dependency, global environment change or
producer ownership is introduced.

Implementation ownership is the isolated
`hanlin/completion-sdk-archive-identity-a88b616f` branch from
`b30eb67c200b3aefd2cb35d9da220ca31388f9b6`. The original four static helpers and
`authoring-examples.test.mjs` remain byte-identical; every byte of the checker
outside `extractOriginalSDKArchive` remains unchanged. Root retains integration
and publication. Active agent898, original producer/App owners and all inaccessible
or retained foreign workspaces remain protected.
