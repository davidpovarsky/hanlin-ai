# Require a schema for optional synchronous native results

This two-path change updates the existing ScriptWidget service-type generator and its original test module at Hanlin `ea02c10eac5ea3dbf374be573404c968febe2771`.

The generator now requires an explicit semantic result schema when a synchronous native source method has an optional return annotation and neither an existing refinement nor an original catalog value supplies that schema. The change is one 119-byte guard before the original primitive fallback. The existing refinement, catalog and asynchronous handling order remains intact. No native implementation or current generated API/declaration file changes.

The test file appends 2,023 bytes. Its complete 22,232-byte preimage, fifteen existing top-level methods and three earlier readJSON subcases are preserved.

## Actual focused results

Both phases used the same test bytes, original Node entrypoint, original strict TypeScript helper and installed compiler. The command selects the existing inventory check and the new regression parent; it does not run the full module.

| Phase | Actual command result | Reported outcomes |
| --- | --- | --- |
| Original generator plus new regression | Node exit 1 | 2 PASS / 5 FAIL / 0 SKIP |
| Reviewed generator plus identical regression | Node exit 0 | 7 PASS / 0 FAIL / 0 SKIP |

The baseline has four specific missing-rejection assertions for `String?`, `String!`, `[String]?` and `[AnyHashable: Any]!`, plus the parent failure. The original inventory check and the nonoptional `String` control pass in both phases. The positive control uses the original strict compiler helper. Seven reported outcomes means two selected top-level tests and five children.

Each phase ran once. Both completed naturally without timeout or signals. The separate original closure procedure verified all 134 physical source inputs and 112 dependency/tool identities twice, recorded absence of the known child/controller PIDs and process groups, and verified an empty owned temporary directory. It makes no claim about unrelated processes. Only the generator source identity changed between phases; the other 133 source identities and the generated output bytes remained exact.

Root independently reviewed the source/control cut, classified the baseline failure and accepted the candidate result. Their original receipts are included. The two finite runtime notices were released, returning the author to the single existing metadata allowance.

## Evidence layout and provenance

`COPY-MAP.json` binds the two canonical product paths and 56 original proof bodies (411,482 bytes). All twenty-three original source-packet payloads remain represented: twenty-one under `source01/` and the two canonical product blobs identified in the map. The original source manifest and source readback retain their historical `NOT_RUN` fields; `REPORT.json` and the actual phase directories describe the subsequent execution.

Both original provider envelopes, stdout/stderr, command results and paired closures are preserved byte-exact. The initial metadata recorder syntax failure stopped before executing its program. The independent absence check and the narrow literal-binding correction are retained. No test was repeated. Later intermittent metadata transport errors are recorded separately, along with the read-only raw-byte relay used to finish publication.

The source fixtures themselves are not duplicated into this proof folder. The original 134-file Git inventory, two actual physical vectors, unchanged dependency vector, exact stage scripts and provider receipts bind them. Raw JSON, including nanosecond integers, is retained as its original text. Additional retained GCP records are explicitly listed as references rather than presented as public copies.

`MANIFEST.json` binds all proof payloads. `READBACK.json` records actual immutable Git-object creation/fetch verification. The author creates no commit or ref; Root owns integration and publication.

## Scope limits

The full sixteen-top-level-method module was not run. The old readJSON cohort was not replayed. There was no separate generator CLI, Swift build, native or Apple execution. This regression validates the existing source-schema generator and strict TypeScript contract; it is not evidence of a new native runtime failure or native acceptance.
