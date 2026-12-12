# Restore the original relocated CLI import closure

## Observed failure

Original paired workflow run `48757762599`, job `149889519662`, at commit `1524c41f8f99ddf6019c02587d1969a4ea98c590` failed in the mandatory Host lifecycle/real-CLI prerequisite. The relocated CLI directory contained two entry modules but omitted nine required sibling modules. Node reported `ERR_MODULE_NOT_FOUND` for `apple-type-overlays.mjs` before the selected regression body and before native preparation. The original 53 foreground and 7 lifecycle prerequisites passed; the 52 paired native cases did not execute.

The full provider log and run/job/step custody are retained here. They remain failure evidence; no native failure or success is inferred from them.

## Focused change

Replace the two individual Host module copies in `.github/workflows/validate-app-split.yml` with the original `cp "$host_root"/*.mjs "$miniapp_cli_root/"` source-family pattern already used by `Scripts/Runtime/prepare-runtime-host.sh`.

This is one hunk: 148 bytes become 55 bytes, and the other 39,707 workflow bytes are exact. The current family is 42 top-level modules / 471,609 bytes; the complete required static import subset is 11 modules / 227,105 bytes with 16 edges. Copying the family does not execute other entrypoints.

The existing relocated regression remains unchanged: `the real CLI archives and revalidates retained source, diagnostics and output identity`. It exercises the real public CLI, genuine TypeScript compiler, original archive/extraction path, retained-source validation and exact source-map content. No additional test harness was added.

Original Node 24.5.0, compiler-override removal, real dependency symlink, source locks, 210-minute job bound, artifact gates, selectors, test assertions, permissions, and signing/release inputs remain unchanged.

## Evidence and execution boundary

- Original workflow: `2a221e4192e0f571a60a0013f7eb1ef1cd93e6ea`.
- Corrected workflow: `3726f6b4f9300e18ff618e0288fb6b6db7636363`.
- Full failed log: `4181982b834afcb4c97f845a9d62afc8d31353a1`.
- Provider custody: `26adec6f9d51bd4e6325dd048a1e61c63b0f2e97`.
- Author source/import receipt: `157f14d085904d06049d030abff283b05587f6ff`.
- Strict patch: `6adc71561e6fdd780b6691a12872e7df013938d7`.
- Independent source review: `ffbfb4b36500aba3aa49445849291b7bb6ca4966`, CLEAR_SOURCE_ONLY_CANDIDATE_EXECUTION_NOT_RUN.

At integration, candidate portable and native acceptance remain NOT_RUN. The current GCP volume is below the unchanged 1 GiB producer admission floor, so no local relocated fixture was launched. Root will obtain the actual unchanged prerequisite result through the original paired GitHub Actions route; a successful prerequisite does not by itself accept the 52 native cases. No limits, compilers, guards or fixtures were substituted to overcome the resource refusal.
