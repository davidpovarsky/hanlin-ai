# Actual bounded Mac1 power and thermal observation

Five read-only powermetrics samples were collected during the frozen original0801 native soak, from12:16:35.999439 to12:16:41.830158UTC on2026-12-08. The local tool help was read first and retained. The actual command exited0; exact stdout, empty stderr, timestamps and hashes are in receipt.json.

| Sample | CPU power (mW) | Thermal pressure |
| --- | ---: | --- |
| 1 | 5695 | Nominal |
| 2 | 115 | Nominal |
| 3 | 2654 | Nominal |
| 4 | 96 | Nominal |
| 5 | 98 | Nominal |

The raw host timestamps use the host offset+0100; the enclosing receipt uses UTC. These measurements cover a shared-host window of about5.8seconds. They do not isolate the runtime from other host work, supply an idle baseline, integrate the30-minute workload energy, measure battery drain, or represent an iPhone/iPad. No routing/engine superiority or complete energy/thermal acceptance follows. This one observation does not retroactively provide missing telemetry for the earlier Mac2 paired campaign.

The exact raw22427-byte stdout SHA-256 is f4ae460a21a2ec71710cf12b66df93e2dc59921537f8996df26b1b6e762aaa3b. Sampling did not alter the measured POC source, binary or run inputs.
