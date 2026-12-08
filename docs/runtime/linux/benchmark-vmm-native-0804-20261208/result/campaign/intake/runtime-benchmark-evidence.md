# Runtime benchmark evidence

Campaign: `hanlin-linux-benchmark-0804-ff770f81`

Status: **MEASUREMENTS_COMPLETE**. Physical acceptance and routing defaults remain unchanged.

| Consumer | Engine | Workload | Variant | Cache | Parallel | Status | Timed / warmup | Median ms | p95 ms | Variance ms² |
|---|---|---|---|---|---:|---|---:|---:|---:|---:|
| swipterm-upstream | swipterm-native | shell-sum10000 | upstream | warm | 1 | MEASURED | 30 / 5 | 1042.4192 | 1129.2450 | 6672.8957 |
| swipterm-upstream | swipterm-vmm | shell-sum10000 | upstream | warm | 1 | MEASURED | 30 / 5 | 2119.2806 | 2186.4146 | 5137.9560 |

Missing/unavailable values are never zero-duration measurements. Raw receipt validity does not establish device acceptance.
