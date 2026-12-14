# PCRE2 and CA bindings for the existing archive job

Prepared by Nevo under Matan's explicit isolated-source assignment. Publication and all hosted execution remain owned by Matan/root. The candidate changes exactly five repository paths: the existing workflow, two bound original UNIT7 outers, and the two genuine packs exported once on 2026-12-13. No branch was changed.

## Fixed source identities

| Item | Identity |
| --- | --- |
| Workflow base W | `9e8c98a4850fd2656d9f98f0f223de15eedf75c1` |
| Original workflow blob / SHA256 | `aa88a103cec45a747d5829d3f4dbd32eb5c6ed90` / `341b3b7029d77689752b56718629906a2f62e86414d7966717b9b00e38c2216a` |
| PCRE2 runtime source S8 | `1d33cf93dfb052d1ee6e1fbcb155275a6d5805b5` |
| CA runtime source S9 | `33098916f9950d27d4c47991b91074d57b3c166e` |
| Original Git UNIT7 outer SHA256 | `4c96c74f158ac133ed330d42e491aec8d70da7940c367109805e32304c548b04` |
| Candidate workflow SHA256 | `5b5254712080d4db9a56d4478141180e159fdfe0b32ae22604595e8f8f538086` |
| PCRE2 outer SHA256 | `9eca0f875c761ba8bd90a9c568feb5e832560dc2fe59eb69d161168c7ad398b9` |
| CA outer SHA256 | `c811f40f8180520570bb927120dd724c3bdd3ce71f335adee5cd646277ad14d1` |

The collectors, reference maps and BZIP2 policy were retrieved from exact S8/S9 via GitHub and matched both their genuine blob identities and original manifest SHA256/byte sizes. Plans, source policies, contracts, peers and delta files were retained from root's original-source recovery and rehashed against the published source manifests and closed peer identities. All remain under `originals/`; none is changed or added to the five-file publication delta.

The packs are byte-exact copies of the actual original exports. PCRE2: 93692 B / SHA256 `ff4f989b0ffba385fa944a7a4088b7dcbdf9a5da40e7c1c2d0c02c1ea5406703` / Git blob `3ee0d71778833554fd818450af5571d81b584bc7`. CA: 94342 B / SHA256 `c76c4b85a00c60f1fb8934e8d152a4b74061c58bb3cda6131a18c93f5aded8f6` / Git blob `4c63f19442bf44e456e19a943f2072191a0849e9`. Their original records and complete 7-reference/51-call verification are in `../nevo_dependency_exports_20261213/`; no export was rerun. `packGitBlobID` is publication provenance, as in the existing Git profile, not a newly asserted runtime guard.

## Exact change

The workflow gains two literal profile choices and two fixed data entries. All five previous profile dictionaries and the selector function remain exact. The only additional runtime code is a prerequisite check for `bz2.BZ2Decompressor`, conditional on the two new fixed prefixes. It records module identity and callability; it does not decode a fixture or archive. Both source collectors already require function-local `bz2` and top-level `lzma`; the existing `lzma` observation remains unchanged.

Each outer changes 11 literal classes at 12 sites: fixed collector path, source commit, collector/plan hashes, output/outer/bound file paths, original closed-peer/delta hashes, and unit. Reversing these exact string substitutions reproduces all 4448 original bytes. The original absolute delta join, self-copy, clean checkout, source/plan identity checks, owned group signaling, deadlines, output capture and final status logic remain exact.

Original collection semantics remain HTTP 200 only, one request, zero redirects/retries/alternate URLs, 8 MiB compressed, 64 MiB expanded, 96 MiB owned storage plus 64 MiB margin, 1 GiB RAM forecast, 120-second request deadline, 570-second work and 600-second total/outer deadline, followed by original TERM10/KILL5 behavior. Workflow external GNU timeout655 plus KILL5, raw failure capture, two saved leader/group absence observations, upload-on-failure and compression-level0 remain exact. BZIP2 does not gain an XZ decoder memory limit or a hard RSS quota.

## Verification performed

`prepare_profiles.py` performed local text/AST/data comparison only. It parsed the candidate YAML and all archive-job inline Python, parsed both bound outers without executing them, compared all retained manifest-backed source identities, verified each outer's complete literal inverse and the workflow's complete inverse, and checked that all other jobs, job conditions and archive-job metadata remain exact. `binding-evidence.json` records the mappings and identities. `candidate.diff` contains the workflow delta and each outer delta against its original Git donor; binary packs are identified by the manifest.

The existing archive-job gate remains: named repository, non-main branch, workflow_dispatch, operation=linux-source-archive and attempt1. The seven unrelated jobs still exclude that operation or require a different one. The existing concurrency group is shared per branch with cancel-in-progress=false. Each root-selected profile invokes one collector; there is no matrix, parallel collector or automatic successor.

No collector/outer/import/codec/HTTP/workflow execution occurred during preparation. No synthetic archive or custody evidence was produced. Hosted interpreter capability, actual reference import, live resource admission, HTTP result, tar/notice acceptance and saved process-group closure remain to be established by the original workflow if root admits it. This source review does not waive the Git header-cap refusal, any previously denied host/route, ancillary CA requirements or licensing boundaries.

## Root continuation

After independent frozen source review, root can publish these five exact files against a freshly verified parent, preserving S8 and S9. Subsequent guarded dispatch uses only `operation=linux-source-archive` and the selected `archive_profile=pcre2` or `ca-certificates`, with root's original one-POST/no-retry custody mechanism and a distinct correlation. Each actual result requires independent original receipt/intake review; there is no automatic retry or second-cohort entry.

Custody remains 243/266 with G0, G1 and G6 OPEN. SOURCE is prepared for peer review; BUILD, hosted NATIVE/product acceptance, PHYSICAL closure and TestFlight are NOT_RUN for these newly bound collectors. Main UI SDK and MiniApps ownership and files remain untouched.
