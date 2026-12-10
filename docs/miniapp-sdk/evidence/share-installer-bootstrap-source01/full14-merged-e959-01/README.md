# Original installer suite: 14 passing methods at merged e959

This packet preserves the completed GCP run of the original `test_install` module against merged Hanlin source **e959c3d227f2e078b1d9618e76f80221d9eac81f**. The source donor is **6315f47e8c49c544e35c591d1b8a98a9257cd377**. The recorded command completed naturally with **14 PASS, 0 FAIL, 0 ERROR and 0 SKIP**. These are **14 unique methods**: the 13 prior installer methods plus the added nested NativeScript manifest regression. The separately selected regression is included in these 14; it is not a fifteenth method.

## Actual execution and source binding

The recorded argv is:

```text
/usr/bin/python3 -B -m unittest -v test_install
```

Its actual working directory, task environment, nine staged source inputs, six qualified tool identities and 16 protected metadata rows are preserved in [PREFLIGHT](Actual/PREFLIGHT.json) and [STAGED-INPUTS](Control/STAGED-INPUTS.json). The staged input bytes total 189,189. The original command ran once under Root's separate full-suite authority; this packet assembly did not invoke the command or any compiler, generator, installer or Git operation.

| Recorded result | Value |
| --- | --- |
| Test log | 14 methods; 14.510 seconds; `OK` |
| Child | PID 4058252; observed PGID 4058252; natural exit 0 |
| Child duration | 14.96140342100989 seconds |
| Provider | `job_522f3cb513bd`; natural exit 0; 24.76 seconds |
| Provider interval | 2026-12-10 00:35:04.053286–00:35:28.817827 UTC |
| Timeout / termination signals | None |

The [raw stderr](Actual/stderr.log), [empty stdout](Actual/stdout.log), [launch](Actual/LAUNCH.json), [result](Actual/RESULT.json), [provider terminal](Actual/PROVIDER-TERMINAL.json), [Root acceptance](Root/ROOT-ACCEPTANCE.json) and [14-method case ledger](CASE-LEDGER.json) retain the source of those counts. The case ledger compares the saved raw method names with the parsed test source and the original source review; it is a read-only reconciliation, not another test execution.

[The original source review](Source/ENTRYPOINT-REPORT.json) and [donor/merge join](Source/DONOR-AND-MERGE-JOIN.json) establish all nine source identities at both commits. The two changed product paths are `Scripts/SDK/install.py` (SHA-256 `5af797117070e63f31e8e7bca8b451d2f7e0f902e0775b31d160060cd5125301`) and `Scripts/SDK/tests/test_install.py` (`53a5880957da16c41ed37129aa3661c6b0cd1ddd3d12e5986e740a380f3a0cc1`). [Root's source-integration receipt](Root/SOURCE-INTEGRATION.json) binds the normal merge.

## Coverage and remaining acceptance

The suite retains its original embedded `GENERATOR` fixture, native-interface fixtures and existing mocks. It uses real temporary Git repositories and reaches real SwiftPM `dump-package` calls through the original test control flow. No new mock, skip, weakened assertion or replacement test runner was introduced for this result.

This is acceptance of the original installer fixture suite. It does **not** establish completion of the real seven-product Hanlin generation route, an Apple build, SDK native Phase A, Share/Shortcuts system behavior, or the 11 native UI methods. Those acceptance items remain **NOT_RUN** in this packet. The separately preserved selected comparison still records its authentic baseline **1 FAIL** and candidate **1 PASS**.

## Custody and historical records

[POSTRUN](Actual/POSTRUN.json) records all nine sources, six tools and 16 protected rows exact after the run. [ROOT-CLOSURE](Root/ROOT-CLOSURE.json) records two later observations of the known child PID/PGID and 19 recorded process identities. These are scoped closure observations, not a claim about every possible escaped descendant or the entire host.

The original full-suite envelope was 600 seconds, TERM 10 seconds, KILL 5 seconds, an observed group RSS ceiling of 2 GiB, a known-scope incremental disk ceiling of 512 MiB, and 16 MiB per log; the provider bound was 650 seconds. The sampled maximum aggregate RSS of 90,038,272 bytes and sampled known-scope figure of 1,286,144 bytes are retained as measurements, not exhaustive lifetime peaks or global cache containment. The original `HOME`, cache behavior and measurement qualifications are unchanged.

Every copied record keeps its original bytes and symbols. In particular, the source review's `full14Outcome: NOT_RUN` and staging record's `testsExecuted: 0` describe their pre-execution moments. `RESULT.json` retains `EXIT_ZERO_PENDING_CASE_RECONCILIATION`; the later Root acceptance supplies the completed 14-method reconciliation. No earlier record was relabeled.

The sibling [selected-regression01 packet](../selected-regression01/README.md) remains unchanged, including its historical full14 `NOT_RUN` status and original failures. [PROVENANCE](PROVENANCE.json) binds that sibling manifest by digest. [COPY-MAP](COPY-MAP.json) maps every original copy to its absolute source, byte length, SHA-256 and modes. [MANIFEST](MANIFEST.json) covers every packet payload. No Git commit, public push or native operation occurred during this assembly; Root owns publication.
