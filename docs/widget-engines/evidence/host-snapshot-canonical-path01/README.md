# Observe restored editor snapshots through their canonical file identity

## Actual failure

App6 run48757754006, job149889734950, at source1524c41f8f99ddf6019c02587d1969a4ea98c590 passed original source/native dependency preparation and then failed in step18. The original RuntimeCore preparation invoked the original RuntimeHost preparer and its unchanged `npm test` / `node --test Tests/*.test.mjs` command.

The result was350 tests:348 passed,1 failed,1 skipped,0 cancelled,0 todo;325721.25325ms. The sole failure was `the same original service restores exact source and version after accepted failed and cancelled proposal analysis`, at line300. The observer saw the deliberately untouched disk fixture instead of the original virtual editor source. App6 build-for-testing and its six native cases did not run.

The full5,075,672-byte provider log and all55 step summaries are retained, not replaced by a success summary.

## Source correction

The production service already canonicalizes the project root and uses the resulting filename as the virtual editor snapshot/version identity. The test observer used an unresolved temporary path.

Only its filename binding changes:

```diff
- const filename = path.join(f.project, f.file);
+ const filename = await fs.realpath(path.join(f.project, f.file));
```

This19-byte addition aligns the observer with the existing service contract. Every other byte is unchanged: all14 methods, all assertions, accepted/failure/cancellation modes, exact restored source, version23:binding-2 and unchanged-disk check remain intact. Both production finally blocks remain unchanged. The original composition and bindings tests already canonicalize their temporary fixture roots.

The observed saved-fixture value matches this source diagnosis. The log does not print the two absolute alias spellings, so no specific /var versus /private/var pair is claimed as directly observed.

## Evidence and acceptance

- Old test e83d21a85ae567232b07d536732651d1dc5e2a18.
- Corrected test284d17f754db79c6d0ce9dd92943d9597fc6b169.
- Full raw e9909e724693bc634462a54f0b29208a9009b3e0; SHA2561891fbaa2b645604696ba1cafd43a80cc94cbedbe28f435ad637aceb926dbb17.
- Provider custody c99926850ac19e720735c9c831a7ade8c8464429.
- Author diagnosis/inverse852712b33390cca7b85f79f9883b714b1ecd0b33.
- Strict patch06223a99c148b179b98efd930580a79ec0c3ebd1.
- Independent Root source review9b6218740fa0b5c60eaabbeacdfbef105aae1223.

Both author and Root verified the complete original/candidate reversal and unchanged ordered14 methods. Root independently inspected the actual original service snapshot keys/finally and the full provider log.

Candidate execution is NOT_RUN at integration. No local fixture was launched below the unchanged GCP1GiB floor. The existing hosted RuntimeHost prerequisite must exercise the corrected test before any native acceptance. Original input fingerprints include Tests, so this change automatically invalidates an old prepared Host; no cache rule or proof gate changes.

Paired step15 also reaches this original Host preparer unless genuine existing proof reuse is admitted. Its result and the Notebook10 result are separately observed, never inferred from this diagnosis. Full post-resolver source vectors remain independently required for application acceptance.
