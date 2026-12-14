# Simulator0804 R5 source-only continuation

This frozen successor implements the narrowly authorized original device-measurement allowance after the separate R4 outcome and diagnosis. The original runtime du maximum changes from 3 to 5 seconds, with an explicit remaining-active-time cap and successful-measurement signal/deadline recheck. The original 2 GiB allocation cap and every unavailable/error/timeout cancellation remain fail-closed. No retry, fallback or additional native operation is introduced.

The only other code changes bind the explicit new probe limit and fresh R5 schema/attempt/workspace. Exact source comparisons preserve 26 other functions, seven other consumed sources, the entire readiness/create path, original shared guard and final 3-second shutdown measurement. Resolver and test argv differ only in fresh workspace paths. Historical specs, original manifests and R1-R4 outcomes are untouched.

No claim is made that a 5-second probe will finish, that future cold boot will succeed, or that the observer necessarily joins within 16 seconds. Unchanged filesystem operations have no distinct hard sub-deadline. The configured active 600/campaign 650/cleanup 45 limits, first-failure stop and closed-thread/owned-cleanup gates remain. No native operation, helper import, behavior test, measurement, help or HTTP request ran during source preparation.

The independent source review is pending at this freeze. Root owns cohort publication, a separate fresh input/resource guard and any actual R5 dispatch. Actual R5 execution is NOT_RUN; current Simulator, physical-device, product, security, distribution and G0/G1 acceptance remain false.
