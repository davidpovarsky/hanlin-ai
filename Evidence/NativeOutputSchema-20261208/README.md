# Native presentation output-schema binding

Status: **source candidate and authored regressions; native compilation and test execution NOT_RUN**.

Base: `3610398804bfd72b99f0404561a3f86c4846960e`.
Branch: `hanlin/native-output-schema-20261208-3be487f3`.
The prior lean validator's eight actual macOS cases belong to commit35ebb151 and are not
reassigned to this combined candidate.

## Original source owners

The existing action descriptor and installed catalog remain the schema authority.
HanlinScriptExtensions owns native/rich content bindings, durable drafts, revision checks,
the confirmation lock and terminal outcome. The publisher binds the native declaration
through the same action/symbol/handler policy as the existing rich declaration.

HanlinTranslationUI now owns the single thin surface schema adapter, using the existing
HanlinSchemaValidation leaf product. HanlinMiniAppShareUI already depends on TranslationUI
and retains its old internal adapter name as a type alias. The package dependency moves
from the Share target to that existing shared UI target. The adapter uses the existing package and shared UI target; there is no new
schema engine, catalog or store. HanlinPlatform and iTorahShortcutsKit gain no AgentSDK
dependency.

Native validation calls the original exact JSON conversion; rich validation retains
JavaScript Binary64. Both use the same offline, bounded original semantic validator.

## Behavioral regressions authored

The complete original NativeSnippetConfirmation suite keeps its14 existing methods and
adds6 methods /13 expanded cases: native Snippet and Share terminal validation; missing
validator and rejected output preserving byte-exact drafts; corrected output and durable
winner; schema content/addition/removal fencing; irrelevant claimed-hash changes; legacy
descriptor/state omission; exact action authority, duplicate/absent/schema-less declarations;
and validator cancellation without a terminal write.

The complete original Share schema adapter suite keeps its2 existing methods and adds3
methods /6 expanded cases: exact Int64 minimum, maximum and9007199254740993 with adjacent
values rejected; preserved Rich numeric rejection; unsupported schemas and nonfinite values;
and the typed persisted Int64.max result confirmed through the actual schema adapter for
Snippet and Share.

The typed persistence test first runs the original ScriptWidget producer with zero, then
seeds only the durable output using the original HanlinValue codec. It proves nothing about
a JavaScript or Apple UI producer generating Int64.max. Its intended acceptance boundary is
the typed persisted result through the original confirmation operation and real validator.

No native test has run at this source checkpoint. The two complete test files contain25
authored methods /40 expanded cases including unchanged baseline cases. The19 new cases are
not added to old RC/other-head PASS counts.

## Limits retained

Run MiniApp Snippet's existing outer catch cancels the session on a confirmation error.
Shared-core correctability and Share refresh do not imply same-session retry in Apple
Snippet UI. Generic non-presentation action runtime output enforcement is outside this patch.
Real Share/Shortcuts, Snippet interaction, returned output in the following action, final
receipts, whole-app build, physical devices and distribution still need their own evidence.

SOURCE-CANDIDATE.json pins the original eight product files. TEST-CANDIDATE.json pins
the new whole test files. Peer receipts distinguish source review from runtime qualification.

## Generated consumer graph gate

The inherited generated root Package.swift predated the HanlinSchemaValidation leaf
introduced by35ebb151. The original generator has now regenerated it using25 source-exact
retained native evaluations plus2 newly accepted original package evaluations. The graph
contains60 products/133 targets and the same761 application source paths. The original
selected-product graph for HanlinSchemaValidation has4 targets and0 package dependencies.
See Graph/README.md and Graph/GENERATION.json for raw evidence, provenance and peer review.
Native root-manifest evaluation, source compilation, new tests and shipping acceptance
remain separate NOT_RUN gates; graph generation alone does not establish them.
