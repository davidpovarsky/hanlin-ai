# MiniApps provider product projection

The existing MiniApps PBX target declares and links 40 products. The validation projection listed 37, so the original exact-product-set assertion rejected that current graph before the missing-link regression could reach its intended assertion. This change appends the three already-owned products: `iTorahShortcutsKit`, `iTorahShortcutsActions`, and `HanlinSchemaValidation`.

Only `Scripts/CI/IntegrationValidation/miniapps_provider_sources.json` changes. All previous entries/order and every other JSON value remain exact. The PBX, original project writer, SDK pin, packages, lock files, validator and tests are unchanged.

## Actual validation

The same two unchanged original methods ran once against each source at base `7c2454c971953e31fa08090cbcec19e534f13123`:

- `test_registered_graph`
- `test_reject_declared_but_unlinked_product`

Baseline: **2 FAIL**, natural exit 1, 0.087 seconds reported by unittest. Candidate: **2 PASS**, natural exit 0, 0.123 seconds. Both known PID/PGID pairs were subsequently absent in two observations. Neither run timed out or received a signal. The original 60-second child / 5-second TERM / 2-second KILL boundaries and raw output are retained.

The other **22 original methods and all native/Apple acceptance are NOT_RUN** for this cut. No new test or harness was introduced, and publication did not rerun tests or producers.

## Evidence and scope

`author/` is the complete immutable author cohort, including original source, input vectors, failed baseline, successful candidate, setup/transport diagnostics and exact source reversal. `author-readback.json` is the separate frozen readback. `peer/` is the complete independent Source cohort and manifest; `peer-readback.json` is its separate readback. `SOURCE-COPY-MAP.json` binds every copied file to its original absolute path, bytes, SHA-256 and physical mode.

Independent review `peer/REVIEW.json` reports no blocking scoped finding. It verifies the existing 40 declared/linked products and the actual two-run evidence. Its bounded audit-dependency trace finds this CI JSON outside the existing inventory/reachability producers' content-dependent input vectors. Earlier audit receipts keep their **actual sourceCommit/HEAD**; they are not relabeled as executions of this local commit.

Original source modes 0664, Git mode 100644 and immutable evidence modes 0644 are recorded separately. All raw failure/proof bytes are preserved, including any whitespace reported by a full evidence diff check. The one local commit contains this reviewed product file and its proof only; Root owns integration and public publication.
