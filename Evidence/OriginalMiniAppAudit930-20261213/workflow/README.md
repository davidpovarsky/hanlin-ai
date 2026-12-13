# Existing workflow: original MiniApps Audit-only execution

Source-only proposal for davidpovarsky/hanlin-ai. The single operative path is `.github/workflows/build-ios26-unsigned-ipa.yml`, mode 100644, based on immutable product commit `9308600a2b55ea5a11a40263f65e6ae44e751155` / tree `d3afcfebb27a7b8e8e25762f290f9af6c6116c40`. This packet creates Git source/evidence blobs only. It does not create a tree, branch, commit, workflow run, checkout, installed compiler, or product result.

## Entry and preservation

Use the existing default-empty input `target_validation_group=original_miniapp_audit` on workflow_dispatch. All 25 input definitions/defaults and the complete 5,535-byte pre-concurrency header remain exact. Every one of the 30 existing jobs retains its complete original body, with only its original if expression wrapped by the negation of this exact Audit discriminator. The original native/signing/upload/reusable jobs are excluded for the Audit value. Other values preserve original conditions and behavior.

The workflow-level concurrency retains its original workflow/ref prefixes and non-Audit expression. Audit uses its own run/attempt identity and does not cancel an existing run. The new independent job uses ubuntu-24.04, contents:read, exact version tags already present in the parent for setup-node@v7.1.0, setup-python@v7.1.0, checkout@v7.0.1, and upload-artifact@v7.0.2. These are version tags, not immutable action commit pins.

The new job always checks out product930, irrespective of the driver branch. The actual workflow SHA/ref are required context fields and are recorded separately from product930; the code does not assert that the two SHA values differ. No arbitrary command or product-ref input is added.

## Original sources and commands

The selected vector a6f2c6687985c1ce32f96d556b8c1b5c7e212f7a has 3,103 rows / 42,299,849 bytes, including all 2,971 tracked Swift files. The original command/output/oracle data are dd283c4f1a07ab13f5c5c998553c029cf628f6c1. Fresh actual git ls-tree and full stage-zero index must agree on all 23,342 leaves; HEAD and tree must equal930/d3af. Checkout must begin clean.

The original compiler package f85262330b7e8c428f7699112c9f139f25e8192f and lock34a47059db79e11d003098d1a06faa7e7c51485f are embedded byte-exact. One new hosted npm ci installs them into an owned namespace. All149 package-distribution files and the three original bin links are checked against e131940125fda192906334dc43bf54a060b65e19; the npm hidden lock is newly observed. The wrapper package is @typescript/typescript6 version6.0.2; its @typescript/old alias resolves the actual typescript package version6.0.3. No GCP physical identity or historical npm argv is promoted to a hosted fact.

The only five producer/test commands are, in original order:

1. Node audit-miniapp-sdk.mjs with the qualified compiler and --write, 60seconds.
2. The same original inventory producer with --check, 60seconds.
3. Python -B audit_miniapp_reachability.py, 60seconds.
4. The same original reachability producer with --check, 60seconds.
5. Python -B Scripts/Audit/Tests/test_native_presentation_reachability.py -v, 120seconds.

Only venue executable/root/compiler paths are substituted from dd283. The original five-method oracle, source guards and generated-output checks remain. Node17 and Source Hygiene67 are not executed; their historical acceptance is not reattributed. Both Swift/native changes remain NOT_RUN.

## Custody and limits

The outer Python controller is observation/acquisition/control, not a replacement producer or test. Sixteen original02502 helper bodies (7,419 bytes) are whole-exact, including the 2,037-byte generated_output_join. Three helpers have explicit hosted UID/cwd/install-role adaptations. Other functions implement hosted metadata and custody.

Managed checkout/setup occur before, and outside, the execution-phase budget. The execution phase samples controller plus owned descendants against512MiB RAM, and owned new allocation against128MiB with an8MiB receipt reserve. The source checkout resides separately: positive allocated-byte growth of each of the four qualified output paths above its initial block allocation is added to allocated(ROOT) at every checkpoint and the terminal gate. Components and baseline are recorded. Decreases do not offset other growth. Sampling is not a kernel quota or continuous bound.

The phase has a600second checked budget with closure reserve; npm ci has180seconds; original command limits stay60/60/60/60/120. Entry includes the stated ordinary/OS residual margins. Full original stdout/stderr are capped at4MiB each; tree/index streams8MiB; individual output reads16MiB. Own subreaper/known-birth family cleanup and two empty family samples are retained. No global process absence or parent-controller return is claimed by the child receipt.

All3,099 selected nonoutputs must preserve physical/raw identities. Only docs/miniapp-sdk/source-inventory.json, MANIFEST_REFERENCE.md, extension-reachability.json and extension-reachability.md may change under the individual original command's write scope. Git metadata/index, complete checkout membership, tool identities, compiler distribution and evidence controls must remain stable. Complete logs, failures, four actual output bodies and custody are uploaded by always(); a failed gate remains failed. No public Apple or native acceptance follows from a hosted success.

## Exact proofs and state

Final operative d55aa7db392ffeae3a37c39239b34ce33450d7b0 is284,104bytes. The complete inverse f8f5770df69a85947b98f9a5cc6711dcc13779cc has33 author groups/32 cumulative line groups and9 refinement line groups. Strict patch efc4c66a3fc6adc7750fcdcb782d6e5c6db3a66d has28 context hunks (+660/-32). Both directions reconstruct complete bodies. Unexecuted predecessor59ac3860f99c43a42b3919665d2bc0844cad004c remains historical. The previously reported missing newline was a rendered-excerpt misunderstanding and was retracted without a source change.

No workflow/helper/product execution occurred in this author lane. Root's separate inert YAML/Python syntax observations and Share's independent peer are additive evidence, not claims supplied by this source packet. Root owns the isolated driver publication, fresh hosted admission, single dispatch and actual result review.
