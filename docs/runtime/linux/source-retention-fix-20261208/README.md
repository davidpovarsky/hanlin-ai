# Future generated-table byte retention

The original source pipeline recorded SHA256 and size for all six generated Arm tables but did not place their bytes in the uploaded native evidence tree. The completed original 0804 local run retains those bytes through a separate verified supplement. Its executed helper remains `4dd661bfe4d607292e0ed1be481858d9bdc8e9cd34eaaa9dcf4783dfb8267acc`; none of its raw receipts were rewritten.

This future-only change adds `retain_aarchmrs_tables` to the existing source helper and calls it from `record_aarchmrs`. It copies the observed files into `source/aarchmrs/generated/` inside the existing artifact output. The generated receipt adds `retainedArtifacts`, containing relative paths, sizes and SHA256 values. Existing artifact upload routing already includes this directory; no new workflow or executor is introduced.

The bounded helper allows only the six known names and nonempty regular files of at most 64 MiB each. It verifies every observed input before copying any, rejects source/destination escapes and existing evidence, reserves each destination exclusively, and requires copied bytes to match the original observed fingerprint. A copy failure cannot produce `RECORDED`: the original recorder retains `PARTIAL` or `NOT_RUN` evidence and the existing native stage fails closed.

## Validation

The [focused control receipt](raw/focused-tests.json) and [raw output](raw/focused-tests.stderr) show **8/8 controls passed**. They cover missing inputs before staging, input mutation between observation and copying, unsafe source/destination links, existing-evidence protection, invalid names/size bounds, actual complete-table retention, missing generated outputs, and receipt status on mutation. Only these directly affected controls ran; no full suite, producer, simulator or native POC was repeated.

The strongest positive check used the **actual six unchanged generated files from the completed 0804 run**, totaling 2,870,390 bytes. The new pure retention function copied them into a fresh owned output, and every output hash/size matched the original raw generated receipt. The source bytes and original receipt remained identical. See [the actual closed-byte check](raw/actual-closed-byte-retention.json), SHA256 `9e05a4cf5022dbad4be675e6c7a204a261d9ed02765f2879fe54a7156fb238ed`.

The future helper tested here is SHA256 `c29a615b301bf7a0be78ff183f58e936f435664ab3cbc15ab4de56fd5ffba83c`; the focused test source is SHA256 `e1d147bc85a6d8c6a919a9f939c7c399fd129a62794cbbacc275f6563a96d03c`. This is byte-retention validation, not a claim that the completed source producer ran this new helper or that a new hosted build passed. It changes no upstream engine, source/release pin, canonical runtime workload, licensing gate, device gate or product integration status.
