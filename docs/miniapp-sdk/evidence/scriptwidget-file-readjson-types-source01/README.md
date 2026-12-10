# ScriptWidget file JSON return refinement

At fixed Hanlin dc0afd47c4641608f21442a960f4e349e5f3cfd0, the existing $file.readJSON semantic shape returns ScriptWidgetJSONObject | undefined. The native optional dictionary implementation is unchanged. Apple JavaScriptCore documents native nil as JavaScript undefined, with NSNull separately mapped to null. The preliminary null alternative was corrected before any source write or test.

The original generator ran once and produced exactly original-api.d.ts and native-api.json. It retained41 globals,24 native objects,118 methods, the original catalogs and headers. The manifest also refreshes its already stale HanlinNativePresentation source digest97d6 to the actual fixed-source928a. The genuine baseline inventory failure remains separate from the nullability defect.

The unchanged original strict TypeScript helper and installed TypeScript6.0.3 ran the same selected command: baseline1 PASS/4 FAIL; candidate5 PASS. Each five-count is one old inventory test, one aggregate parent and three new nested cases. All14 old methods/helpers are byte-exact; only the inventory method was selected. The full15-method module, Mac/native behavior and Swift are NOT_RUN.

Each phase retains raw logs/result/provider and paired known child/controller PID/PGID closure. All59 source plus112 dependency identities were exact in paired checks. mtimeNs integers remain raw Python JSON. Runtime f447 is released by ba7c; evidence work continues under one inclusive16MiB/128MiB allowance. No Git refs/shared metadata/native inputs/installations changed.

REPORT, CASE-LEDGER, WHOLE-SOURCE-INVERSES and GENERATED-OUTPUT-CHECKS state exact claims. COPY-MAP lists exact retained origins. Uncopied full input sources are fixed-Git referenced by ORIGINAL-SOURCE-IDENTITIES and remain under the author namespace Original/ and Repository/.
