# Canonical SDK test-target graph acceptance

## Candidate and scope

Source candidate: `f271a27f702837f5e2f0f3ea831f8c7431495fd2`.
Base: `fd3a1b5c74f81c6425b6f4eeae989dcfef67c887`.
The five-file candidate extends the original SDK graph, generator and installer with optional canonical test-target selection. These results cover only the existing Python graph suite and its two new methods. They do not establish full installer, Swift, App Intents, Share, Snippet, physical device, signing or distribution acceptance.

This directory retains all 25 original graph proof paths (135,091 bytes), including the failed baseline. INDEX.json records the exact source-file byte counts, SHA-256, Git blobs and string-preserved physical identities. Repeated RUN.py copies are identical original controller bytes. Source inputs themselves are pinned in INPUTS.json and the original source commit.

## Actual baseline

- Provider job: `job_3df3a14fdb64`; natural exit 1 at 2026-12-10T07:41:01.625Z.
- Same 15 methods, candidate tests/installer, old base generator.
- Thirteen original methods passed. Two new methods produced 15 unsupported-`include_test_targets` error records including subtests.
- This is a genuine failed baseline, classified by Root as EXPECTED_FEATURE_ABSENCE; it is never relabeled as a passing suite.
- Controller PID 118483 / PG 118482; child PID/PG 118485.
- Root independent read `script_job_c7eeffc0ed1746018b335000fdcafc08`: paired 07:45:27/28 observations found every known PID/PG absent and namespace process rows empty. Five source files, Python, vector and authority were unchanged; the temporary directory was empty.
- Root closure SHA-256: `ba8f387c2aa17253ef03b872c35e824213c4e84451589c8bd648659e1f3db0a3`.

## Actual candidate

- Provider job: `job_cd10ba3670c6`; natural exit 0 at 2026-12-10T07:48:26.204548Z.
- All 15 methods passed in 0.112 seconds; no failures, errors or skips.
- Controller PID 121604 / PG 121603; child PID/PG 121606.
- Child elapsed time 0.416538513 seconds; reported child RSS 26,740 KiB and controller peak RSS 25,368 KiB.
- Root independently read the complete raw output, provider terminal, PRE and summary in `script_job_545a95f73db944f7b53f7f9c35cb3469`.
- Paired 07:53:22.634/22.953 observations found every known PID/PG absent and namespace process rows empty; source, Python, vector and authority remained exact, with an empty temporary directory.
- Root closure SHA-256: `d41aa76a58606f38bd5c0372043c3b06e361fe1a5547299ad439f21289d1f573`.
- The finite candidate allocation was released only after this independent closure, in original inbox notice `msg-2c8282e409a640caa2cdc1becd3e1e9d`. Retained evidence was not deleted and no reclaimed bytes were claimed.

## Execution and resource boundary

The original process control retained 60 seconds, TERM drain 5 seconds, KILL wait 2 seconds, provider 180 seconds, address-space limit 256 MiB per process, and per-file output limit 8 MiB. The exclusive tmpfs phase had a 64 MiB retained bound and 512 MiB aggregate RAM forecast. Fresh admission used 3,408 MiB tmpfs free and 6,528 MiB MemAvailable with recorded named and opaque peer growth plus OS margins.

This is a reviewed storage-specific incremental admission. The original /mnt 5 GiB source-write prohibition remained unchanged. There was no Git checkout/index/configuration write, native invocation, Swift invocation, Mac operation or weakening of a test assertion. Baseline and candidate were sequential, each independently closed.

## Remaining gates

Full installer baseline4/candidate18 remains NOT_RUN at this evidence cut. The current cold Swift caches require a separately admitted trial. GetResult19 and the original Apple/system/physical acceptance remain NOT_RUN. The two integration branches remain fd3a1b5 and PR47 remains a draft; this source feature has not been integrated on the strength of graph results alone.
