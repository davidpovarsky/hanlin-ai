# Three original outer templates: review binding pending

These are source-only templates for alpine-baselayout (12), ICU (4), and guest nodejs (15), in that fixed serial order. Each differs from original UNIT6 outer bc548775 by exactly ten string literals. Imports, all non-string literals, control AST, minimal child environment, nice19, 600-second child wait and 10/5-second cleanup grace are unchanged. The source/spec/plan identities and whole batch/manifest match frozen d30e9ee9.

The new review path is confirmed by its reviewer, but no report hash or approval is claimed. The explicit non-digest placeholder cannot satisfy the original review SHA assertion. Do not invoke these templates. Only the new closed attributed review may be bound; earlier approvals must not be substituted.

Preserved profile limits: 20 seconds/request, 570 seconds of work plus 30 seconds closure, 1 MiB decoded/file, 8 MiB decoded/profile, 16 MiB responses/profile, and 64 MiB owned/profile. The separately proposed Sentinel timeout is 660 seconds. The total planned disk envelope is 192 MiB for three profiles plus 64 MiB margin, exactly 256 MiB. This is a declared bound, not a current capacity observation or a new aggregate monitor.

Root alone decides each operation after publication, new independent source acceptance, final hash binding and current capacity/authorization. First nonaccepting or unknown outcome stops the sequence. No new batch runner, retry, alternate source, collector import, request, native/test operation, active-directory probe or root/source mutation occurred.
