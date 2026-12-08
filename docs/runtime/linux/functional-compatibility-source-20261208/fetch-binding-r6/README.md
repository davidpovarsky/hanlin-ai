# R6 source freeze: exact-name fetch with a complete metadata identity proof

This is a source-only successor to the closed R5 operation. R5 genuinely booted
the original source-built 0804 native runtime, qualified the original APK CLI
and signed indexes, checked the initial 16 installed packages, obtained the
original 56-record world query, and completed the original strict add simulation
with unchanged database/world and an empty payload directory. Its original
nonrecursive `apk fetch` then exited 40 with 40 package-selection errors. Payload
verification, installation, and all seven functional tool fixtures were not run.
The immutable R5 result remains in commit
`9851ae7dbce0aedfaafd382e0f1ee26c94fb9004`.

The retained original APK source explains why passing `name=version` to this
nonrecursive exact-name fetch path fails: its name matcher retains the full
argument for string comparison while separately parsing the dependency name.
This is a source-supported explanation, not an instruction trace or evidence of
a kernel or HTTP failure. R6 changes only the dynamic fetch arguments to bare
names after an additional fail-closed identity admission. The pinned original
world query and strict add simulation remain unchanged; original APK remains
the only dependency solver and package manager.

## Fixed proof and admission

The independent metadata observer enumerated all 28,524 records in the complete
closed main and community indexes for the actual 40 R5 selected names. Each has
one direct-name candidate. The only alternate declaration is the plain `nodejs`
alias in the differently named `nodejs-current` package. The exact original
nonrecursive matcher excludes that package at `query.c:738`; provider priority
does not establish this exclusion, and the conclusion does not extend to other
selection modes.

The initial observation is preserved with its original
`METADATA_BINDING_BLOCKED` status and two omitted-zero flags. Its separate
source-backed disposition resolves those flags: `pyc` and `python3-pyc` have
authenticated installed size zero, which the original serializer omits and the
existing controller already handles. Both reports are required by the new
28,884-byte `compatibility/fetch-name-bindings.json` fixture. The fixture was
derived from those closed reports without another index scan or dependency
resolution; `derive_fetch_binding.py` records the derivation.

At the existing fetch gate, the controller requires the exact 40-name set and
each candidate's version, architecture, repository, APK control checksum,
download URL, archive size, installed size, and complete-record hash binding.
It rejects missing, duplicate, ambiguous, altered, or unqualified proof inputs.
The fixture binds the original APK executable, four original selector/source
files, both metadata reports, and the same authenticated input closure.

The gate rehashes both complete index archives, their complete plaintexts, and
their retained signature-authentication receipts against the fixed proof. It
also matches the freshly captured guest index archives. This reuses the existing
authenticated signature chain by byte identity; it does not claim to repeat a
signature verification or index enumeration. Two bounded original SDK reads
capture the repository override and existing empty APK_CONFIG file immediately
before the fetch request. Those bytes must match the original configuration.

Only then can the controller emit one original, nonrecursive bare-name fetch.
The emitted command and new binding receipt remain tied to this operation's
actual solver stdout, phase, request hash, and run ID. R5 runtime acceptance is
not transferred. Original download control-checksum verification, separate
signature verification, exact payload size/set capture and whole-archive SHA,
offline local-file simulation, installation and installed-database checks stay
in place. The `C:Q1` index identity is not described as a whole-APK SHA-256.

## Source scope and verification

Runtime changes are limited to the controller's new identity admission, its
small consumed metadata fixture, and the two captures in the appended Swift
compatibility mode. Canonical bytes preceding that mode, 17 fixed commands,
five dynamic commands, six gates, 11 guest fixtures, resource/time bounds and
the shared watchdog are unchanged. No upstream engine, source producer,
signature policy, package solver, benchmark source, or production file changed.

The compatibility module now contains 44 pure test methods. Exactly 11 affected
methods ran once and passed: seven new controls plus four directly affected
admission/specification/canonical checks. They cover absent or changed proof,
missing/duplicate/ambiguous candidates, incorrect identities, unsupported alias
or selector scope, missing or altered complete index inputs, and absent or
changed immediate repository/config captures. The positive admission control
also confirms bare fetch names, unchanged pinned query/simulation, original
offline verification/local simulation, and receipt/run binding. The complete
44-method module and native workload were not replayed.

## Execution status

R6 consumer compilation, guest boot, package download, installation and tool
execution are **NOT_RUN**. The source freeze authorizes none of them. Any later
operation requires root authorization, the frozen controller/specification,
fresh resource/input/workspace checks, the unchanged finite watchdog envelope,
and stop at the first failure. There is no automatic retry, index substitution,
recursive-fetch fallback, alternative resolver, registry access or expanded
budget. Actual APK payloads and original executable artifacts remain private.
