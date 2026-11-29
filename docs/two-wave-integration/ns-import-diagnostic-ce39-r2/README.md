# NativeScript import diagnostic from ce39

This isolated diagnostic branch retains the original import and native test behavior while adding opt-in phase and actual Node-job observations for the original NativeScript Live Activity import.

The immutable candidate packet contains all 28 original payloads and its manifest. Its source was implemented by /root/w2_source_resume and reviewed mechanically and semantically by /root. All 52 original test bodies, the 120-second import helper, original polling/retry/cancellation/cleanup behavior and test budgets remain unchanged. At most 16 changed states already fetched by the existing Node loop are logged. Ordinary callers pass no diagnostic context.

This is diagnostic source, not a causal fix or a native acceptance result. The prior import failure remains open. Swift compilation and native execution are pending. One SDK source input changes; the earlier SDK cannot be relabeled as execution on this branch. Host closure intersections are documented, not an unconditional reuse approval.

The integration branch remains on ce39 while its independent runs and migration keep their actual source attribution.
