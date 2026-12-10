# Original resolver: optional task-local cache paths

The existing app dependency resolver can now opt into cache and temporary paths under its existing `RUNNER_TEMP` directory. This helps the native validation lane account for its own resolver output while retaining the original resolver and dependency contracts.

The source change is one added block in `Scripts/CI/IntegrationValidation/resolve_skill_format_app.sh`. With `HANLIN_RESOLVE_OWNED_PATHS` unset or set to `0`, the original command arguments and environment remain unchanged. Setting it to `1` adds the installed Xcode's public `-packageCachePath` and `-derivedDataPath` arguments and sets the source-documented `SWIFTPM_MODULECACHE_OVERRIDE` and `TMPDIR` inputs under the supplied absolute task directory. Other values and a relative directory in opt-in mode fail before the resolver subprocess.

The caller remains responsible for supplying an existing directory it owns. This block does not claim complete filesystem isolation. It does not change `HOME`, create another resolver, hand-edit the lockfile, or change the original 900-second timeout, source checks, Yams 6.2.2 pin assertion and result handling.

## Validation and evidence

Seven focused source-configuration tests passed, covering default/unset behavior, explicit zero, exact option/value pairs with spaces, the two opt-in environment assignments, invalid flags, relative paths and preservation of the entire original remainder. The tests execute only the actual original/candidate configuration AST and explicitly reject hidden child calls. They do not invoke Xcode or resolve dependencies.

The independent reverse patch restored the complete original SHA-256 `52eeb197b29c8ea6af5fd83b8fcb33b1a60cc1c94738be72c0a79a2b5a452561`. The candidate is `160d1b468b170196b663466a34316fa8578730339b6f839bc5cb2480b9946568`. An independent peer reviewed the full delta and actual installed Xcode 27.2 help. Root reviewed the source, tests, raw result, independent remainder and peer record before integrating the exact candidate bytes. The product file retains its original Git mode `100644`; the source evidence preserves its recorded candidate-file mode independently.

The source package is retained at this directory's root with its original [MANIFEST.json](MANIFEST.json). The [validation-execution01](validation-execution01/CONTENTS.json) directory retains the seven-case result, raw logs, test source, independent reverse and peer review. Its test file is reproducible from this evidence layout using the same original source snapshots. [ROOT-REVIEW.json](ROOT-REVIEW.json) and [INTEGRATION-MANIFEST.json](INTEGRATION-MANIFEST.json) bind the exact intake.

Actual help establishes that the CLI options are available. The cited upstream SwiftPM sources describe the hooks; they are not asserted to be byte-identical to the installed Xcode implementation. Applied cache locations and Git-helper lifetime must still be verified during an independently controlled native resolver run. The existing compiler-only process observer does not yet establish ownership of Git helpers that may run in separate process groups.

## Native scope

This is source-level acceptance only. The accepted source85 and its 15-artifact Mac installation remain unchanged. No resolver, native compilation, runtime test or dependency-lock update was performed by this change. Advancing the native checkout to the new candidate requires its own source/custody verification; prior installation evidence is not silently relabeled.

The complete cached whitespace diagnostic reports one new blank line at the end of the immutable installed Xcode help output. Its exact bytes and hash are retained. Product source, the CI map and root-authored documents pass the scoped whitespace check; the full raw-output check is recorded as exit 2, not relabeled as a pass.
