# Original producer input closure — 2026-12-08

Owner: `[SUBAGENT] /root/quality_upstream`; coordination conversation
`conv-ff770f81be75451e8b0afb40f1d7e7da`. Isolated change base:
`2f981668e7d657cf822361d189c69bc8bac7dc9a`.

This extends the existing optional `linux-source-poc` operation in
`check-runtime-dependency-updates.yml`. It changes no SwiptermKit engine source,
release pin, dependency version, product package, signing configuration, updater,
or original Go producer command. It adds evidence retention and input checks to
the already authorized source build. A new hosted execution of this correction
is **NOT_RUN** at handoff; the coordinator owns review and dispatch.

## Audit findings and changes

The original producer is
[`swipt-automation/SwiptermKit@05619decd1b7af167232d589cbd9081931d2ad51`](https://github.com/swipt-automation/SwiptermKit/tree/05619decd1b7af167232d589cbd9081931d2ad51).
The audited direct producer inputs are the pinned kernel Git source, independently
authenticated e2fsprogs archive, original Go module graph, original gomobile/gobind
bootstrap graph, Arm AARCHMRS data, and actual host compiler/SDK tools. The native
producer also has four published-release input fallbacks; the existing same-run
stage checks still require all four freshly produced inputs before execution.

### Arm machine-readable data

The original [`Tools/gen_a64/generate.py`](https://github.com/swipt-automation/SwiptermKit/blob/05619decd1b7af167232d589cbd9081931d2ad51/Tools/gen_a64/generate.py)
uses the Darwin user cache independently of `XDG_CACHE_HOME`, accepts already
extracted JSON without rehashing, and deletes its temporary download. Its original
`AARCHMRS_DIR` override provides the supported way to supply verified private
inputs. The workflow now sets that override to its unique job directory.

The wrapper downloads the **same official archive** with an HTTPS-only redirect
policy, a 120-second transfer limit, and its exact 5,371,270-byte upper bound. It
requires SHA-256
`4dc5da62a5c856d7b1086b895075f54807f821ea21a333049cb0f40f9479cecc`
before extraction. Extraction is streamed and selective: exactly 374 archive
members and 212,545,729 regular expanded bytes are admitted, with exact sizes and
hashes for the two JSON inputs and two notice files. Duplicate paths, escapes,
links, wrong types, missing notices and unexpected expansion fail closed. An
existing input directory is never trusted or overwritten. Darwin's `/var` system
alias is canonicalized without permitting cache-child or input-directory symlinks.

The original compressed archive retains every source file without duplicating
the 208 MB of selected JSON in the uploaded artifact. `README.md` and
`docs/notice.html` are copied verbatim. The latter states the Arm BSD 3-clause
terms; there is no file named `LICENSE` in this archive. Before recording a native
success, the wrapper rechecks both JSON inputs, both notices, the original
generator hash and all six generated table hashes. No generator implementation
or engine behavior is modified.

`arm-audit/aarchmrs-audit.json` and its adjacent notices are the untouched
independent `/root/upstream_gate` download/member audit. Its SHA-256 is
`d1aaa615945072362a9e1b3e40ef5395b17d8ef911d8f5531f2c41d355d21784`.
`actual-aarchmrs-extraction.json` records an actual complete extraction using this
wrapper's bounded extraction implementation. That execution used helper fingerprint
`189fc1cbb69ca2671b90f1ccb0c23bb3db620e451ea46836a705f696844e2869`,
before the subsequent Go graph and Darwin ancestor-path fixes. The archive pins
and extraction function were unchanged by those fixes. This receipt establishes
actual archive/member compatibility; it does not claim the final helper or a
native producer ran in CI.

### Root and bootstrap Go source graphs

The existing `go mod download -json`, `go mod verify`, exact Go **1.26.8** and
post-execution `go.mod`/`go.sum` drift checks are preserved. Immediately after the
original download, the wrapper retains every original declared module ZIP,
manifest, version, SHA-256 and original `h1` checksum. It verifies full declared
graph coverage, including on a valid-looking but truncated JSON stream. Original
checksum pins are bound to the preflight source fingerprints. An error retains
authenticated entries already processed and records `PARTIAL` or `UNAVAILABLE`;
it never qualifies as complete input retention. A later producer failure cannot
erase the source ZIPs retained earlier.

The original `go install ...@v0.1.13` commands use
[`sagernet/gomobile`'s own module graph](https://github.com/SagerNet/gomobile/blob/v0.1.13/go.mod),
which differs from the engine's selected graph:

| Module | Original engine selection | Original tool bootstrap selection |
| --- | --- | --- |
| `golang.org/x/mod` | `v0.31.0` | `v0.27.0` |
| `golang.org/x/sync` | `v0.20.0` | `v0.16.0` |
| `golang.org/x/tools` | `v0.40.0` | `v0.36.0` |

The wrapper authenticates the cached gomobile source ZIP using the original
engine's `go.sum`, then reads that authenticated ZIP's own `go.sum` to authenticate
the three older module versions. It records the actual installed gomobile and
gobind executable hashes and `go version -m` output, requiring exact tool package,
version, Go version and selected dependency checksums. These operations inspect
existing files and Go build metadata; they do not execute the installed tools,
download missing modules, invoke `gomobile init`, or change module selection.

Content checksums are recomputed from the actual ZIP bytes using the documented
[`Go 1.26.8 dirhash.HashZip/Hash1` algorithm](https://github.com/golang/go/blob/go1.26.8/src/cmd/vendor/golang.org/x/mod/sumdb/dirhash/hash.go),
instead of trusting a cached `.ziphash`. ZIPs are bounded to 512 MiB compressed
and expanded individually and 50,000 members; the root graph is bounded to 128
modules, 1 GiB of retained compressed archives and 4 MiB of download JSON. Module
source paths must belong to the private cache. These are input-evidence bounds,
not runtime benchmark claims.

Actual retained gomobile input from successful source run
[`48047989349`](https://github.com/davidpovarsky/hanlin-ai/actions/runs/48047989349)
was checked independently with the new checksum reader: its 295,211-byte ZIP,
original content `h1`, original `go.mod` `h1` and three declared bootstrap versions
all matched. See `actual-gomobile-archive-h1.json`. The other source-module license
review remains assigned to `/root/mac2_inventory`; this change does not claim
which packages are linked into each target or whether an advisory is reachable.

### Host inputs and failed-build evidence

Actual image identifiers, Linux dpkg/compiler/tool versions, selected Apple SDK
paths/versions/build versions, Xcode, clang and Swift versions are retained. The
hosted image, apt repository and compiler/SDK selection remain mutable; this
change neither freezes them nor changes the original producer. Source
reconstruction and byte-for-byte reproducibility are distinct obligations.

The authenticated Arm archive exists in evidence before native execution. Root
module sources are retained before each producer. Native recording attempts
bootstrap and generated-input retention even after a failed/skipped producer;
partial/unavailable metadata is explicit. Successfully produced outputs are still
copied before ancillary source validation, preserving the coordinator's previous
retention fix. Any missing requirement leaves the build receipt `FAILED`, which
the existing cross-job input verifier rejects even if payload files are present.

## Artifact paths

| Path below a stage's evidence directory | Meaning |
| --- | --- |
| `source/go-modules.json` | Preserved original root-module array schema, with verified source ZIPs and manifests |
| `source/go-modules-retention.json` | Complete/partial/unavailable root-graph capture status and inventory hash |
| `source/go-bootstrap-tools.json` | Actual installed tool identities, selected module metadata, original declared bootstrap source graph, errors/status |
| `source/go-bootstrap-modules/` | Exact cached bootstrap source ZIPs and module manifests |
| `source/gomobile-build-info.log`, `source/gobind-build-info.log` | Raw `go version -m` output |
| `source/aarchmrs/` | Original archive, original notices, preseed identity and generated-table hash receipt |
| `toolchain.log`, `preflight.json` | Actual host versions/image identity and source/input fingerprints |

## Validation and remaining gates

`focused-tests.json` and `focused-tests.log` record **40/40 executed passes** on
Mac1 Python 3.9. The suite covers archive tampering, bounds, unsafe paths, missing
notices/tables, cached module tampering, missing/partial graphs, bootstrap metadata,
failed-producer retention, preservation of the original NOTICE layout and existing
workflow routing. The first Mac run exposed the real `/var` ancestor alias issue;
its 32-pass/8-failure log is preserved separately as
`focused-tests-before-darwin-alias-fix.log`. No failure was relabeled as a pass.

The actual Arm extraction and actual retained Go ZIP checks are separate from
these fixture-based control tests. No native build or new CI run was performed
by this lane. The previous successful source-build/functional CI receipt is
immutable evidence owned by the coordinator, not an execution of this correction.
Hosted validation of the new input-retention path, dependency license assessment,
security reachability assessment, product rootfs admission, physical-device
acceptance and both-application acceptance remain separate open obligations.
Every receipt keeps distribution and product acceptance false.

The existing successful functional path now also retains
`functional/HanlinLinuxUpstreamPOC` for subsequent binary analysis. Its bytes must
match the fingerprint captured before actual execution, and retention is bounded
to 128 MiB. Three additional focused controls cover an exact copy, changed bytes,
and rejection of an oversized binary before copying. They are recorded separately
in `executed-binary-tests.json` and its raw log; the prior 40 controls were not
rerun for this isolated addition. A new hosted run is still needed to produce the
retained real executable using this correction.
