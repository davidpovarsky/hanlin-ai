# Current paired selection and frozen historical-source protection

The current original runner now includes all six existing direct Shortcuts concurrency methods in its ordinary MiniApps runtime selection. It keeps their original XCTest identities and the pre-existing selector order. Current ordinary counts are:

| Scope | Application cases | MiniApps cases | Total |
| --- | ---: | ---: | ---: |
| miniapp_authoring | 28 | 24 | 52 |
| miniapp_complete | 30 | 32 | 62 |

The separate historical paired54 + extra26 route keeps its original 25 + 29 + 26 = 80 counts. That route already includes the five original direct-concurrency methods through its continuation wildcard. It does not qualify the current six-method source as frozen80. The original source snapshot now enforces all 20 original Swift source bindings before boot/build, after the existing simulator creation/metadata steps. The obsolete control-runner self-hash is not treated as frozen test source; the existing before/after snapshot still binds that runner.

## Actual portable regression

Root ran the original command with Python 3.12.3 in two isolated, genuine ten-file layouts:

`/usr/bin/python3 -B Scripts/ProductSplit/test_run_paired_acceptance.py PairedSwiftTestingSelectorTests -v`

- Same final test against the preceding 8d3a runner / f86d extra26: **3 failures**, exit 1. Two assertions expose stale ordinary29 instead of30; the third exposes the missing changed-source rejection.
- Candidate 4a1c runner / 659d extra26: **3 methods passed**, exit 0, original unittest duration0.066 seconds.
- The baseline has 526,735 input bytes; the candidate has 527,136. All 10 input files in each layout remained byte-exact and both owned temporary directories were empty after execution.
- The source-snapshot regression hashes real isolated files. Its Git responses are unit inputs. No actual Git child, native main, compiler, simulator or device is executed by this selected class.

The complete on-disk receipt is Git69e5cb18b998091a13bc5171c6f7072707d59aab, 11,054 bytes, SHA2569a08f33217144d203c50c3b9105277a5ff89a048dd864a163fa56c51ef6aa1df.

Root independently applied and reversed every full-file source group: five groups in the initial two-file direct append, then ten groups in the three-file count/source-binding successor. The initial preimages are exact at parentc929e4343c2aca09727e85f52343480f7f65f83a. The previously reviewed original command, native execution, timeout, diagnostics and cleanup bodies remain unchanged.

## Review and limits

The initial peer review is retained together with its explicit frozen-route wording correction. The separate count/binding peerb0f384 found no blocking scoped source issue. These source and portable checks do not claim current native52/62 or frozen80 acceptance. The six direct native methods and full application/system routes still require their original Apple gates.
