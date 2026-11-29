# Share terminal broker audit - reviewed source proof

Source commit changes only the original Share test. The one added actor audit read occurs after the original failed-terminal marker, filters the actual invocation UUID, and emits at most eight rows within a complete 16 KiB line. It is an observation, not a functional correction or native result.

Every original statement, fixture, assertion, engine, two-session/duplicate/disable check and 100 ms/25 ms/120 s boundary is preserved. The whole inverse is retained in candidate/. Existing Release90 failure and focused Debug route distinctions remain explicit.

candidate/ and diagnosis/ preserve every manifest-bound payload and both original manifests. Larger plain-text inputs are losslessly gzip-compressed; lossless-index.json binds the exact originals, modes and stored representations. The sparse/index initialization stop and qualification preparation stops are preserved. Original raw authorities remain in H.

This proof-only commit runs no tests, compiler, planner, native workflow or API request. Root owns publication.
