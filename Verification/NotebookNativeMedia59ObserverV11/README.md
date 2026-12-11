# Native59 observer bounded snapshot retry

This observer-only follow-up addresses the real Mac1 boot attempt's full-snapshot child timeout. It retains the original three-second child bound, four-attempt metadata budget, eight-second sample freshness, complete process ownership accounting and resource policy. Exactly one actual full-snapshot child timeout may consume a remaining attempt.

The original runner observer process group is bound from its existing immutable dispatch receipt, so reparented sampler descendants remain in the normal full census and birth-identity guards. No process groups or signals are added. A direct-child timeout does not prove its descendants ended.

GCP qualification: 65 passed, zero failed or skipped. Forty-four original cases are unchanged; twenty-one focused cases cover timeout typing, fresh full retry, ownership, stale LIVE rejection, total retry budget and real child timeout/reaping. See ROOT-REVIEW.json and original raw log.

Original native59 remains NOT_RUN on this helper. Frozen native source, signed Products and test assertions are unchanged. Run only with a fresh owned native admission.
