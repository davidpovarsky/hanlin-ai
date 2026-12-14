# Original Share17 through the existing hosted Audit job

## Source-only result

This packet adds the fixed `HanlinMiniAppSharePortable17` selection to the existing `original-miniapp-audit` job in `.github/workflows/build-ios26-unsigned-ipa.yml`. It is a source proposal, with no author-run YAML/Python syntax, fixture, native, workflow dispatch, tree, commit or ref operation.

The receiving driver parent is PR74 commit `5a4a4e786b00136ca74b114cf36302732b067f9c`, tree `767f47364d70ef49babfd12ea689fe2246fc925b`, and workflow `d55aa7db392ffeae3a37c39239b34ce33450d7b0`. The corrected workflow is `d5605083a3ca881f513279bc124fa83b4d4aac9e`. Its separate extracted Share17 Python body is `7958ff07656b17b3445ecbd0074c55895f1d9bbf`; this is an analysis/publication convenience, not a second executed script or kernel attestation.

## Closed selection and preservation

Use the existing `target_validation_group=original_miniapp_audit`. The existing `exact_test_selector` has exactly two admitted values:

- Empty: the original Audit job path checks out `9308600a2b55ea5a11a40263f65e6ae44e751155` and preserves its entire 41,829-byte Python body `7e1af8d0b08c3dc9be345919cc53e288e6108c7b`.
- `HanlinMiniAppSharePortable17`: the Share17 path checks out `f87cc63cf37aa206e78cefdfa48214bf4c850f9c`, tree `b98f80ade2cac6ebbe1830c5bb5d18470d51b35c`, then runs the existing full module.
- Any other value is refused before setup/checkout/product steps.

All 25 dispatch input definitions remain exact. The complete 234,598-byte prefix before this job, including the other 30 jobs and their exclusions, workflow concurrency and cancellation rules, is unchanged. No new job or pipeline is introduced. Node setup runs only for the original empty selection. The selected Share17 path uses the existing Python setup and normal fixed checkout; it does not install or run Node, npm, TypeScript, Audit generators or any Apple/native test.

## Exact original source and command

The immutable input authority is `203a3a5a0d32021439a8b629b911586fb7ef9f17`, with 14 complete source bodies / 637,146 logical bytes and modes 100644. These bodies are current at f87; the seven SDK4cf bodies used by the fixture are already embedded original test data. There is no second SDK checkout, source overlay, replacement test harness or altered fixture.

The one product command is the original full invocation, using the actual qualified hosted Python executable:

```text
python3 -B Scripts/SDK/tests/test_miniapp_share_adapter.py -v
```

All 17 exact class-qualified outcomes must be present in normal unittest order, with `Ran 17 tests`, `OK`, and no skipped, failed, errored, expected-failure or unexpected-success cases. The 143 original plus 28 added assertion sites are source counts, not separately reported runtime cases. The fixture performs its original temporary Git operations and source preparation inside the owned temporary directory, with its own cleanup. Success requires that directory to be empty; failure residues are retained.

## Hosted custody and finite scope

The source and workflow identities are separate: product source is fixed f87, while actual workflow SHA/ref, hosted run/attempt and UID are observed. The code requires ordinary Linux GitHub-hosted identity, Python 3.12.3 and fresh Python/Git executable identities. It does not transplant GCP physical tuples, UID, tool hashes, host admission or prior results.

Before and after the original command, the controller qualifies genuine Git HEAD/tree/full index/status, every selected source body and physical identity, the full checkout namespace, Git metadata, immutable controls and all raw logs. Only its fresh run/attempt namespace is created. Original source files and the checkout remain unchanged.

The execution bounds are 180 seconds for the original command and 210 checked seconds for the phase, inside a four-minute workflow step. Combined sampled controller/family memory is 256 MiB, with 64 MiB controller and 192 MiB family limits. The whole owned execution namespace is limited to 128 MiB, including an 8 MiB complete-receipt reserve; original fixture stdout and stderr have a combined 4 MiB cap. Original 2 GiB OS residuals, 512 MiB RAM margin and 128 MiB disk margin remain. Managed checkout and setup are explicitly outside this execution-phase allocation budget and are not relabeled as GCP admission.

The existing subreaper, exact observed PID/birth/PG/SID sampling, abort drain and unconditional lock release are retained. The complete 649-byte exception drain and 326-byte lock finalizer are byte-exact. Success still requires two empty observed-family samples, whole final custody and resource bookends. A workflow-level timeout or cancellation is not an independently accepted process-return receipt.

## Resolved draft metadata finding

Unexecuted workflow `357ea9042398730e169d19f064f7d71a713a4228` and extracted body `171ab59ed4171ece41321c13555465d88f3bd618` are preserved as source history. Source identified that a launched child failing before `run_command` returned could otherwise retain the initial `NOT_RUN` outcome. Root agreed.

The corrected body adds only two status assignments to resolve that finding: successful original child launch records `ATTEMPTED_RESULT_PENDING`; finalization converts an unresolved attempted state to `ATTEMPTED_FAILED_OR_INCOMPLETE`. A child that never launches remains `NOT_RUN`; a zero return remains separately recorded even if later oracle/custody review fails. No command, test, oracle, timeout, cleanup or admission guard changed.

## Mechanical proof and integration boundary

Mechanics `431b20339214091a2c61582eb0fb33d9276299e4` supplies eight complete sequential workflow replacements, the strict three-hunk patch (+536/−4), whole forward/reverse hashes, all 29 function extents and the separate two-insertion draft correction. Twenty-five original helper extents are whole-exact: 12,393 bytes including separator LFs (12,368 excluding those separators). Two helpers are narrowly adapted; the original 676-byte temporary observer body changes only its fixed UID reference and receives one formatting separator LF, and the original 17-name log oracle is reused for separate stdout/stderr.

SOURCE includes all three complete direct tree pairs. The computed-only one-file root is `c965362fcdd1aa86ec1b2d329acc8046c177c1cd`; reversing the workflow leaf restores the actual parent root exactly. These trees have not been created by this lane.

Root retains publication, current-ref checks, actual inert syntax validation, fresh CI dispatch and complete terminal artifact/log review. Source is the sole independent peer. Their later facts are additive to this author snapshot. Portable17, native11, current source/tool physical custody and all actual returns remain NOT_RUN/unobserved in this source packet.

The initial mechanics f7534a54790ddde5d48ae6d56e1fee7afee7afbc and SOURCE137264be053652ede01ce4df8970bc0aa529868e are retained metadata history. The final mechanics corrects the temporary_capture donor from a mistakenly extended 677-byte authority to its actual 676-byte source extent, Git baf87a90bbe72aa59ec457b6fa1e1688a72bc4fe. The existing candidate extent remains 677 bytes. This proof-only correction changes no operative byte.
