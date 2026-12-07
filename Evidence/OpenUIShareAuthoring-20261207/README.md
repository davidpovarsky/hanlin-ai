# Original OpenUI Share authoring contract

The original system-surfaces declaration package is now version1.1.0. It preserves the public widget NativePresentationDefinition and adds the explicit OpenUIPresentationDefinition union member through NativePresentationDeclaration in the existing entrypoint map. It does not introduce another component catalog, TypeScript compiler, UI runtime, installed-action list or result store.

The OpenUI declaration selects an original sourcePath, profileID/profileVersion and exact resultStateKey. Widget-only engine/sourceFormat/actions/input fields are excluded from that alternative. Legacy widget declarations may omit contentType. The original native metadata validator remains responsible for UTF-8 byte bounds, positive integral profile versions and valid raw keys; TypeScript only proves the declared types. Share is the admitted surface for this source contract; no OpenUI Snippet support is implied.

The original staging fingerprint now includes the existing OpenUI contracts, compiler preparation, executor, upper adapter, Share session and original renderer catalog. The original generator was used without modification. Its API inventory remains41 globals,24 objects and118 methods; the existing original-api.d.ts is byte-identical. native-api.json changes only existing provenance hashes. This is source preparation; a new staged SDK distribution has not been claimed.

## Actual validation

The original TypeScript6.0.3 compiler, SHA256569177652966bd528c319171c7dd22860dbf72bde116cbc4f644f1d02bb12e39, executed the targeted suite:4PASS,0FAIL,0SKIP. Three new cases qualify legacy/OpenUI assignment and narrowing in the same entrypoint map, invalid declaration rejection, and the actual documentation JSON example. The fourth existing case qualifies generated API inventory freshness. Original generator and --check both exited0. EXECUTION.json binds the actual commands, duration and raw stdout/stderr hashes.

The independent presentation owner reviewed all six changed files against the native metadata contract and original profile resolver. The sole follow-up correction uses the real Get MiniApp Result action title in prose; the tested JSON is unchanged. SOURCE-REVIEW.json records reviewed file hashes and this distinction. Valid tests were not repeated for this wording correction.

## Remaining acceptance

Native metadata has its own10-case evidence under OpenUIPresentationMetadata-20261207. It does not qualify the lower state or upper mounted components. Native upper compilation, actual editable UI, Shortcuts/system Share result consumption, Snippet, physical devices, Form rules and output-schema validation remain separate gates. The authoring guide states these limits and retains explicit foreground launch, exact invocation identity, commit acknowledgment and terminal-winner semantics.
