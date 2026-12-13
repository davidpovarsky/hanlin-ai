# Original AppIntents projection over the PR71 source composition

The current original producer selects 159 canonical localization keys, while the committed host table at the receiving PR71 source still contained 125. This change commits the actual output produced by that original script and preserves the complete execution evidence.

## Source and actual commands

The five exact inputs/preimages were materialized as regular files under an exclusive UID999 source directory bound to commit `b998238509685b4f93a49596b973ed67f0cdf29b`, tree `2de9f696c1464bb66aed94336d512c06aef930f3`. Their combined size was 889,372 bytes. The original script resolves its root from its own relative path and consumes no Git index.

From that source directory, these original commands ran once each with `PYTHONUTF8=1` and `PYTHONDONTWRITEBYTECODE=1`:

```text
/usr/bin/python3 -B Scripts/SDK/generate_app_intents_resources.py
/usr/bin/python3 -B Scripts/SDK/generate_app_intents_resources.py --check
```

Generation returned 0 in 0.3307 seconds; its subsequent check returned 0 in 0.0851 seconds. Both stderr streams were empty. The complete original records, including timestamps, command arguments, stdout, and before/after physical identities, are retained without reserializing their nanosecond integer fields.

## Actual output and preservation

The only product change is:

`Packages/HanlinWidgetSDK/HostResources/HanlinAppIntents.xcstrings`

| Identity | Before | Actual generated output |
| --- | --- | --- |
| Git blob | `0dc274f4eb4002eed5ed0642519ac70c644bf8e5` | `fd818d66e3faa2797e1b93cf37d44aa73c2ca0d6` |
| UTF-8 bytes | 71,399 | 94,270 |
| Ordered keys | 125 | 159 |
| Git mode | 100644 | 100644 |

All 125 previous whole entries and their order are preserved. All 159 output entries equal the canonical catalog's complete entries, including the 477 required translated English, Hebrew and Simplified Chinese string units. These are localization-key counts, not action or runtime-test counts.

The exact byte inverse removes the single 22,871-byte insertion at UTF-8 offset 71,372, restoring the complete old 71,399-byte body. The independent peer and inverse record bind this operation.

Normal generation rewrote both original output paths, in the original order. The host `AI_HLY/AI_HLY.swift` remained byte-identical at blob `60534af2366820d04daed2da519f5817274a570d`; its recorded modification/change times changed. The three nonoutput source files retained their full physical and byte identities. The later original `--check` left all five files physically and byte-identical.

## Resource and integration boundary

The original commands had separate 30-second outer deadlines. Their observed child maximum RSS values were 19,560 and 19,572 KiB. The admitted forecast was 0.125 GiB RAM / 16 MiB new storage, without a hard RSS quota. Allocation fields in the receipts are explicitly sampled before the corresponding receipt is written. Both commands returned; the prospective scope was returned through the existing project mailbox. Retained files were preserved.

The independently reviewed result establishes this exact source projection. Full checkout/index audits, selected SDK installation, Swift compilation, actual Shortcuts execution, interactive Snippet/Share behavior, physical-device acceptance and distribution remain separate uncompleted gates.

The two prior Git endpoint trace refusals remain failures of the abandoned acquisition route. This independent original producer route does not retry those probes or enlarge their 65,536-byte gate.

## Evidence

- `MATERIALIZATION.json`: exact original five-file acquisition and physical preimages.
- `GENERATION.json`: actual original generation record and both complete output bodies.
- `CHECK.json`: actual original check and full unchanged physical identities.
- `SOURCE-READINESS.json` and `SOURCE-PEER.json`: original source/input-closure qualification.
- `ACTUAL-PEER.json`: independent review of the actual outputs and custody.
- `FULL-INVERSE.json`: exact generated-table byte inverse.
- `ROOT-INTEGRATION.json`: complete bounded integration overlay and preservation contract.

Earlier source-only evidence remains unchanged as creation-time provenance; this directory records the later actual projection result.
