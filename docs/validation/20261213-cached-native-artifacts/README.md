# Restore native metadata pruned by the original sparse bootstrap

Owner: Noga (נוגה), real subagent `/root/noga_integration` of Shira, conversation `conv-49d39a71127443fc99200a3cd6820598`.

## Product correction

The original `install.prepare_checkout` runs `verify_owned_changes`, `reset_generated`, and then the bootstrap sparse checkout. That removes Git-tracked native metadata outside the bootstrap patterns while Git-ignored static archives survive. The old native-artifact cache test accepted the remaining root plus its unchanged checksum receipt. Pinkha SDK58 therefore retained both Libffi archives while losing `Info.plist`, four headers and two header directories. The canonical Git revision and immutable ZIP still contained those originals.

The new `cached_xcframework_complete` checks a cached XCFramework against its existing content-addressed archive when that framework contains Git-tracked paths. Every declared existing archive member must retain its type, bytes and the permissions restored by the original extractor. A missing-only exact subset enters the existing verified extraction/replacement path. Modified members and additional inputs that replacement would discard cause a failure before replacement. The original receipt format, extraction validation, backup/rename/rollback, source checks and per-target commit remain unchanged.

A complete cached tree keeps any extra files without replacing it. This preserves independently recovered sealed metadata absent from a historical archive; it does not certify those extra files. Incomplete trees with any extras, including `.DS_Store`, are refused. Entirely untracked XCFrameworks retain the original cache path: Git sparse checkout cannot prune their files. This is a correction for the demonstrated sparse/tracked metadata failure, not a claim of universal cache-damage detection.

The immediate base is `8744493eb41adccf28b6ed473f796aa5faa180b4`, which already contains the separately reviewed original publisher correction preserving signed `.artifact-manifest.json` files. The live Pinkha App `c821f0c60a640cb2f6e8771919edcc700461caa9`, SDK `58a3ade7353cc083263124730e246560eeb14daa`, original catalogs, release assets and historical receipts were not changed by this candidate.

## Actual verification

The new packaging fixture uses a real temporary Git repository with five tracked metadata files, two ignored archive fixtures, the original immutable ZIP exporter, an actual original fresh install and receipt, and the original ownership/reset/sparse sequence. Archive fixture bytes are explicitly packaging-only and are never native acceptance evidence. Network calls are rejected; the original verified cache is used. Neither the installer nor its source checks are mocked.

The final test file was run byte-for-byte against the old `8744493e` native installer. It reached the post-install assertion and failed because the seven missing nodes were still absent. See `FINAL-TEST-BASELINE.json` and its complete raw log. The candidate restores the exact tree and leaves the Git HEAD, archive and receipt bytes unchanged.

GCP `controls02/RESULT.json` records **22 tests passed, zero failures**: all 12 original exporter controls, all four original provenance controls, and six new cache regressions. The 16 original test bodies and supporting installer/runtime validator files are byte-identical to the base. The new controls cover real sparse loss, one missing header with an existing plist, healthy cache reuse and retained extras, modified bytes/permissions/symlinks, refusal to discard additional inputs, and preservation of original directory permission bits. All checked source files remained exact before and after each run.

Ayala's source review identified that directory comparison initially discarded special permission bits. The successor now follows `extract_verified` exactly: compare full `stat.S_IMODE` only when the archive declares a Unix file type; otherwise the original extractor does not impose a directory mode. The new `02750` directory regression failed on the first candidate and passed on the successor. Both results are retained in `gcp/controls02`; the earlier 21-test result is retained in `gcp/controls01`.

An initial local fixture sequence omitted the original ownership/status refresh before sparse checkout. Git consequently retained recently reinstalled files, so both baseline and candidate stopped at the sparse precondition. Those failed logs remain under `fixture-sequence01-*`. Adding the actual original `verify_owned_changes` and `reset_generated` calls corrected the fixture sequence without changing its assertions. The final byte-identical baseline confirms the product failure independently of that calibration.

Reproduction from a real SDK checkout:

```sh
python3 -B Scripts/SDK/tests/test_native_artifacts.py -v
python3 -B Scripts/SDK/tests/test_native_provenance.py -v
python3 -B Scripts/SDK/tests/test_cached_native_artifacts.py -v
```

## Future Pinkha adoption

`CONSERVATION.json` binds all 26 manifest inputs and all six required original source records to Appc821's contract. `install.py`, the original generator, root `Package.swift`, generated graph and native catalog are byte-identical to SDK58. The graph still declares 643 application sources and 127 targets. No generated manifest or graph is hand-edited.

Only the new SDK revision and the `bootstrap["Scripts/SDK/native_artifacts.py"]` identity need changing in a future Pinkha `application-source.json`. `CONSUMER-CONTRACT-DELTA.json` supplies the exact bootstrap bytes/hash/Git blob. The revision must be the published commit containing this document, as recorded by its publication receipt; this file is a source handoff, not an activation contract.

The future consumer must run the original installation/check and verify its complete physical SDK inventory, then perform the actual App build and runtime acceptance. The legacy native release catalog remains unchanged; adopting this script does not retroactively republish its assets or erase the separate sealed-resource recovery evidence.

**Apple generation/check, original production SDK installation with this successor, native compilation, signing, UI execution and TestFlight: NOT RUN in this change.** Source and Python/Git packaging results do not qualify those stages. No Mac or simulator operation was performed by Noga.
