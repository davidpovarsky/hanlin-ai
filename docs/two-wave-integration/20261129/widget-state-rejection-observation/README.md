# Widget State rejected-transition observation

The original ce39 run46205673418 failed after the first real toggle. Its own accessibility records show count1 and the enabled switch; the exported evidence did not retain the exact persisted pair rejected by the observer. The stored type/revision cause remains unproven.

This diagnostic change retains the first already-read before/current pair when the original transition assertion rejects it. The record binds source, run, attempt, input manifest and action, preserves canonical state and decoded values, and is capped at64KiB. Exclusive creation keeps the first record. Any retention/logging error is best-effort, and the original ObservationError is rethrown. No new app read, app mutation, wait or retry is added.

All22 other functions and require_transition remain byte-exact. The original native test assertions, fixtures, original engines and all runtime limits remain unchanged. This is observation, not a production correction or native acceptance.

Base source: c1f3941f96b20a465b43a5e24b9ac75be2506e6e. Source candidate manifest:2f37bacff7b8ad7fc92c824b0365d0426b2e2e677547b2adaccde0641c0daa93. Independent source review by /root/w1_review_resume:669fc7568c9056efda8003dec56c93a513450d1d41b221ce43c81d73bc6dd0bf. /root integrates this isolated branch; the current integration/PR source staysc1f.

The existing direct Python observer and fixture-admission controls ran once on source72a5ceb5f4ba96cc2b0b6559325f0a82f478173c:33 passed, no skips/failures/errors,0.616 seconds. The original command and raw output are retained in focused-controls; root qualification8964fe0d binds all20,474 Git modes/objects and exact before/after source. This documentation child changes no executable source and reuses that exact evidence. These synthetic controls do not count as native WidgetKit acceptance. A separately attributed focused native State execution is still required to obtain the missing actual pair.
