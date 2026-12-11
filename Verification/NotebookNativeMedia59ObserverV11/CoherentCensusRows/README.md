# Coherent rows inside the original public census

This isolated change is based directly on `267d4964f09ff34b075f9fe1cff831485924845e`.
It addresses the actual Mac2 native59-07 metadata refusals; that run executed **zero native cases**.

The recorded initial short rows have no precise birth identity. In all three failures, the
later detailed and short rows agreed, but the collector aborted before its final precise
birth reread. The old-to-new row is therefore not labelled a proven same-lifetime sample.

## Bounded change

Only a stale command name or process group in an already required full-detail row can
request one refresh. PID, parent PID, current short agreement, launcher authority and the
existing census-completion birth ceiling remain required. A fresh precise BSD read,
original TASKALLINFO plus rusage, current short read and final precise BSD read must
agree. The fresh detail must retain the first detail's precise birth and positive resource
start identity. Its newly read RSS and physical footprint replace the provisional values.

After all required details, the collector recomputes the original ownership closure from
the complete current graph. It refuses any changed required set, rechecks omitted edges,
and reruns the original terminal-node checks against the current owned groups. No live
member is dropped and no terminal row gains zero-valued owned metrics.

The original OwnedScope, full global census, launcher argv binding, remembered-child
rules, warm transport, three-second request, eight-second LIVE freshness, four metadata
attempts, resource limits, signals and native test requirements are unchanged. Unrelated
foreign rows retain their original metadata-only path. There is no new native backend,
persistent worker, timeout, retry or process exception.

## Exact qualification

`TEST-PLAN.json` in the durable evidence directory planned four new focused methods and
four directly affected original methods. They ran once on GCP: **8 passed, 0 failed,
0 skipped**. Three captured inputs also reproduced the original helper's expected
refusals inside the first new test. They were not independent Apple executions.

The new controls cover each captured transition and a combined burst, exact fresh RSS
and footprint sums, retained live descendants, eighteen precise-identity/current-read
or read-error refusals, required-closure loss, new terminal-group contact, and the
unchanged fast path. All sixteen existing test files remain byte-identical.

- Actual observer failure: `b9e042d20da614a0afd3805de3aadb95ad7783792b6e86b12475749ebd2abcc4`
- Actual native result: `7c07122db3735e026e61ef4dffd25c01c693280123beb64965bef91ea9526d96`
- Actual physical return: `46d9ae861ac1ac54b73ff2f884be2cb07ae679f109ff78790331d66f70da8f0d`
- Focused test log: `91f06790e94d8f2191cd2e3ad3e0514178d2a24e76c658d9a27fdb14534da4df`

Implementation and these controls were performed by `/root/ui_upstream`. Independent
source review and actual original native execution are still required. No Mac allocation,
native run, product acceptance, SDK change or canonical integration is claimed.
