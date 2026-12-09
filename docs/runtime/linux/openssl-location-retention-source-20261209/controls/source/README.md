# OpenSSL private Location-retention controls

This source defines eight focused unittest methods for the frozen collector. It is **NOT_RUN** and adds no source custody or product, signature, distribution, or legal claim.

## Exact subject

The collector is commit 5cac28f1b25ff42db2c3cb0a4fab93401720def5, 33,152 bytes, SHA256 6f01a10bdc822a067bdbc2d1d66e104b3c0d1fb0683f3a93137c127da5717c8d. Future execution requires an explicit collector path matching both size and digest. No target import, test, request, actual output probe or capacity observation occurred during authoring.

## Coverage and reuse

The eight groups cover absent Location; empty/nonempty single values; the inclusive 8,192-byte UTF-8 limit; ordered equal/different duplicates; Unicode and JSON escapes; the original 65,536-character header-accounting cap; original 302-prefix and 200-body/digest/archive guards; and write-error/cancellation propagation before a successful trace identity.

The harness invokes original collect, write_json, digest comparison and archive inspection with all caps unchanged. Four fixture helpers are byte-identical to the original HDR harness. The new class, scenario and CLI are an explicit structural adaptation; the seventeen historical HDR tests are not rerun or counted as new coverage.

## Controlled boundaries

Every scenario uses a temporary owned directory and fake HTTPS objects. Socket creation, connection and DNS have tripwires. Reference authentication, reported free space, monotonic time, alarm delivery and TLS are controlled. A small generated USTAR/gzip archive supplies the expected fixture digest; mismatch and wrong-root cases still exercise original failures. The unknown-length case writes the unchanged 8 MiB compressed cap within its temporary directory.

Normal trace writes delegate to the original stream and original write_json. A failure injects OSError before the data write, or original Refusal after a bounded partial write. Original collect must propagate and close without retry or successful receipt identity. This tests exception handling, not OS signal delivery.

## Later invocation

Root must approve concrete frozen paths, owned TMPDIR and a bounded outer invocation. The ordinary entrypoint is:

    python3 <frozen-test_openssl_location_retention.py> --run-controlled-fixtures --collector <exact-frozen-collect_openssl_source.py>

No new runner is introduced. Target loading occurs only in authorized test setup after exact source binding; importing the test module alone does not authorize it.

## Limits

UTF-8 identities describe returned logical header strings, not wire bytes or real-header/URL validity. Interrupted trace writes can leave incomplete owned files until fixture cleanup. Temporary-directory removal is distinct from actual process cleanup.

Git/API/recipe authentication, real network/body provenance, main, the original outer, real alarms/capacity, source-to-binary correspondence and product/legal completeness remain unvalidated. Original source-stage and historical actual-result labels stay unchanged.

A private authoring history records one JavaScript delimiter error before any remote tool call. It caused no target/source operation. Static syntax checks below are AST parsing only.
