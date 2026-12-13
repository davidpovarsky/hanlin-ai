# Preserve deadline failure even when a child exits zero

Base production bytes: the independently reviewed cleanup race fix, published as e1d9e67b195ad80b4e415f8cbafaf991bb38328f. This commit preserves the preceding Git profile and all prior receipt/cleanup fixes.

The original invoke final predicate checked only returncode. After an expired wait, a child that completed with exit zero could therefore return a successful result despite timed_out:true. A missing process group during the timeout signal also skipped bounded wait and the final receipt.

The correction catches only ProcessLookupError around the existing timeout-path owned-group SIGKILL, retains wait(timeout=5), writes the original durable receipt, and rejects timed_out regardless of a late zero exit. The caller timeout value, ownership, signal, wait bound and other paths are unchanged.

One new deterministic test method covers three scenarios: on-time zero exit; expired wait followed by zero exit; expired wait with an already-disappeared group and zero exit. It failed on the baseline and passed on the candidate. The timely case still succeeds; both expired cases preserve their receipt and fail. Independent review verified all 27 raw handoff files and the exact source diff without re-execution.

SOURCE/control-flow PASS only. This is one test method with three scenarios, not three independent methods, and does not model physical race scheduling. No new build, engine, native-product, physical device or TestFlight acceptance. The original iSH comparator expected7/observed0 failure is distinct from Swipterm checks and remains separately tracked. G0/G1/G6 and custody243/266 stay open.
