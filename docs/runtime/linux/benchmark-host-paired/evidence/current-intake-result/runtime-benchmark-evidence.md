# Runtime benchmark evidence

Campaign: `conv-ff770f81be75451e8b0afb40f1d7e7da-Mac2-host-paired-shell-sum10000`

Status: **MEASUREMENTS_COMPLETE**. Physical acceptance and routing defaults remain unchanged.

| Consumer | Engine | Workload | Variant | Cache | Parallel | Status | Timed / warmup | Median ms | p95 ms | Variance ms² |
|---|---|---|---|---|---:|---|---:|---:|---:|---:|
| ish | ish | alpine-shell-sum10000 | reference | warm | 1 | MEASURED | 30 / 5 | 748.7466 | 944.0399 | 3575.9790 |
| swipterm-upstream | swipterm-upstream | alpine-shell-sum10000 | upstream | warm | 1 | MEASURED | 30 / 5 | 1004.4749 | 1188.8456 | 3439693.8253 |

Missing/unavailable values are never zero-duration measurements. Raw receipt validity does not establish device acceptance.
