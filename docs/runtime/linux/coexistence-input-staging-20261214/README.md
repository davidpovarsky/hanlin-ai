# Bounded coexistence input staging

The existing `checked_copy` verified an initial size and hash, then used an unbounded copy. A producer that grew an input during the initial hash or the subsequent copy could consume bytes beyond the declared cap. Rejection and interrupted copies could leave the newly created destination behind.

This change bounds both verification and copying. A read uses at most one additional byte to detect a cap overrun; excess data is never written. The final retained-file hash and source identity checks remain. Failure or interruption removes only a destination created by this call. Existing destinations are still refused and preserved. All input revisions, hashes, caps and receipt fields remain unchanged.

## Focused evidence

`baseline-result.json` preserves the actual original failure: four new methods produced five failure records, including 72 bytes read with a 9-byte allowed lookahead, 72 bytes written against an 8-byte fixture cap, and partial targets after OSError, KeyboardInterrupt and source identity drift. The tiny files are owned local test fixtures.

`candidate-result.json` records six passing methods: the four regressions and the two existing checked-copy methods affected by the change. The two unchanged ZIP extraction methods were not rerun. Commands, consumed source/test hashes and limits are in `verification.json`. Matan independently reviewed the source and test changes plus this test result before publication; the reviewer did not rerun the suite.

This is source staging evidence. No external input was downloaded, and no native, Simulator, guest or product test was run. Earlier coexistence results remain bound to their original inputs. The separate Darwin7 continuation remains NOT_ADMITTED because its current peer contract cannot yet be completed with an authenticated Run44 closure or forecast; its original resource and acceptance gates remain unchanged.
