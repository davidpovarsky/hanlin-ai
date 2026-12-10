# Actual paired portable selector acceptance

**Candidate PASS for the two selected original unittest methods. Native acceptance remains NOT_RUN.**

## Source and actual execution

The source changes are based on Hanlin `5522d91ab5dc7e5027977e97e1bd115937861859`. Both physical repositories contained the same complete candidate test module `834ef26a45f9de18c9a275c6114f9769937b0bae`. The sole source difference between arms was the original runner `cc704a7cee2302a15ef3b0b00824dddceec9fdf2` versus candidate `8b9164ecf344d817ec1745d92be766ce9754e460`. Each arm contained eight frozen source files and used the same qualified Python, 336 regular dependency files, one tool link, existing original fixture closure and owned empty temporary directory. No production source was imported during the earlier metadata qualification.

The actual child command in each arm was:

```text
/usr/bin/python3 Scripts/ProductSplit/test_run_paired_acceptance.py PairedSwiftTestingSelectorTests -v
```

| Actual arm | Child result | Selected methods | Elapsed child time | Child maximum RSS |
| --- | --- | --- | --- | --- |
| Baseline, 2026-12-10 18:37 UTC | Exit 1, expected missing-helper failure | Signature method passed; selection method produced three subtest errors | 0.3154305990319699 s | 58244 KiB |
| Candidate, 2026-12-10 18:47 UTC | Exit 0, PASS | Both methods passed; zero skips | 0.31577936303801835 s | 58252 KiB |

The three baseline errors were the same missing `select_original_runtime_tests` helper across the authoring, complete and complete-with-frozen-extra26 selection branches. They were classified from the full original stderr before the separate candidate grant. The baseline result was not changed. This was not an Apple runtime failure. Provider wrapper exit 0 is not the baseline test's exit status.

The two methods exercise six source-signature filters and three selection configurations. This source accounting does not turn them into nine independently executed native test cases. No unrelated unittest subprocess methods or native tests were executed by this phase. Each arm ran once; neither was replayed.

## Exact process and file closure

Original `CLOSE.py` independently observed all four recorded child/controller PID and PGID identifiers absent twice for each arm. Baseline observations: 2026-12-10T18:41:13.357087+00:00 and 2026-12-10T18:41:13.878413+00:00. Candidate observations: 2026-12-10T18:49:49.071547+00:00 and 2026-12-10T18:49:49.641266+00:00.

At both observations in each arm, all 344 regular source/dependency identities and the tool link were exact, and the owned temporary directory was empty. The candidate retained 2,105,344 allocated bytes. This closure is limited to the recorded identities; it makes no host-wide idle claim. No timeout or signal occurred. The stage producer was separately closed before either arm.

The test retained its original 60-second child deadline, 5-second TERM drain and 2-second KILL wait, with a 180-second provider bound. RUN imposed 256 MiB address space per process and 8 MiB per file, plus a 64 MiB owned-disk check. The 256 MiB resource forecast is not an aggregate hard RSS guarantee. Fresh original disk/memory floors and the separately joined current peer aggregate were checked; no other owner's resource floor was relaxed.

## Evidence and authority

`INDEX.json` binds the exact raw RESULT, stdout, stderr, provider terminal and paired closure files for both arms, source freezes, original controls, metadata closure, and separate Root grants. Raw dependency timestamps remain in their original byte representation. Original PLAN proposal flags remain unchanged; they are not retroactive execution authority. Actual authority is the original stage/baseline grant and separate candidate grant following baseline classification.

Canonical stage/baseline notice: `msg-bf16c51ce23144e59c3e69d208cc44ae`. Separate candidate notice: `msg-cbaa76d607604a3893fbe8e8791323f3`. Scoped runtime handback: `msg-2ea5ed81a61b490293a0505fbc19153c`. Only Root's finite portable phase ended; retained bytes remain occupied and the existing standing forecast remains once. No foreign scope was released.

## Gates still open

- The new cancelled-caller Swift regression, including seven variants, is **NOT_RUN**.
- Toggle's three methods and ten declared cases are **NOT_RUN**. This is a coverage addition, not a reproduced production defect.
- Frozen native80, current full-host Swift/AppIntents/UI execution and interactive Apple Snippet/Share acceptance are **NOT_RUN** for this new candidate.
- Actual next-action Shortcuts output, physical iPhone/iPad, RTL/accessibility, signing, Archive and TestFlight are not established by these results.
- SDK pins, generated producer inputs, package locks and original native commands are unchanged.
