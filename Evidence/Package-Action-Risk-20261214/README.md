# Preserve declared MiniApp action risk at registration

The stored-package producer previously replaced every declared action risk with `read`. That discarded the manifest's existing risk contract before original canonical discovery, even when the native tool catalog preserved its own declaration.

This change reads the existing `HanlinRiskLevel` directly from `actions[].risk`. All six supported values remain exact. A missing field retains the legacy `read` default. A present malformed value fails with the original `HanlinContractError.invalidSchema`; it cannot produce a partially accepted catalog row. Capability grants, handlers, schemas, entrypoints and the independent capability risk behavior remain unchanged.

## Source and regression coverage

Two production hunks add 12 lines and remove one. One 58-line additive fixture hunk adds two methods and 11 parameter rows. The three valid rows cover scriptingJSC, hanlinExpo and hanlinNativeScript through the original manifest codec, registration, canonical catalog and descriptor codec. Eight malformed values cover non-string values, unsupported spelling, case and whitespace. All 22 original methods, helpers and assertions are preserved.

`SOURCE.json` records complete before/after identities and the current parent. `INDEPENDENT-PEER.json` contains the independent source review. The reviewer did not author the change. This is an isolated extension of Root's existing draft PR114; it does not modify another owner's worktree or change dependency locks.

## Validation

Whole-file inverse, original contract review and current parent preimages: **PASS_SOURCE_REVIEW**.

Swift compilation, fixture execution, native UI, Shortcuts/Share, signing and release: **NOT_RUN** for this candidate. No earlier SDK or RC result is transferred. The next execution gate is the original complete `HanlinScriptMiniAppRegistrationTests` fixture at this new source, using existing Apple infrastructure and current resource admission.

The genuine installed module/context/scene producer and caller composition remain separate integration work. The original Host write guarantee is unchanged; a declared risk does not itself grant execution permission. Main's exact additive fixture ownership courier remains pending before integration into its working branch.
