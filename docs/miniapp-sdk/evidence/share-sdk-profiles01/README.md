# Complete SDK profiles for the original Share fixture

The original Share preparation fixture accepted only SDK1f1 input hashes and rejected canonical SDK580 at generate.py. The producer now accepts either entire authenticated seven-file profile. It still rejects mixed, missing, dirty, occupied and overlapping inputs before creating output. The original profile, real Git revision checks, targets, App Group, producer commands and application-switch behavior remain unchanged.

## Actual portable acceptance

Root ran the unchanged OptionalSystemSharePreparationTests entrypoint on an isolated GCP source copy with Python 3.12.3 and Git 2.43.0. Both arms used the same final test source and thirteen authenticated input files. Only the preparation producer differed.

- Baseline: six methods passed; the SDK580 positive method raised the original ValueError. Process exit 1; seven methods ran in 5.674 seconds.
- Candidate: all seven methods passed. Process exit 0; seven methods ran in 5.727 seconds.
- The three new methods cover nineteen declared cases: one canonical profile, two mixed pairs, fourteen missing-member cases and two dirty files. These are cases within seven methods, not nineteen additional test methods.
- All staged source bytes remained unchanged. Both original TemporaryDirectory roots were empty afterward and both owned process groups were absent.
- Root verified all four edit groups forward and backward against complete original/candidate bodies. Independent peer review is retained separately.

Actual receipt SHA-256: d9947d582b63d999c4117af4b411907458e622a4ea9bb1d36bc0cd706a4a23fc. Read RESULT.json and the unedited baseline/candidate stderr logs for commands, source hashes, timestamps and outcomes.

## Acceptance boundary

This fixes source preparation compatibility. No generator, Xcode build, Apple Share sheet, UI test, Shortcuts execution, device action, Snippet or foreground assertion ran in this check. The real Share/Shortcuts and Apple gates remain NOT_RUN for this candidate. Canonical SDK580, SDK10 QA identities, historical native evidence and release ownership remain separate.
