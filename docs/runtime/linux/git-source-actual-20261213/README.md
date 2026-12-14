# Git 2.56.1: actual first hosted attempt and preserved refusal

The original source acquisition was dispatched once on 2026-12-13. Workflow commit W was `9e8c98a4850fd2656d9f98f0f223de15eedf75c1`; immutable source commit S was `0d1dd6b0ca27caa8c62c9b0f393f4a8e733d2fc8`. Run [49068524496](https://github.com/davidpovarsky/hanlin-ai/actions/runs/49068524496), attempt 1, completed with failure.

The fixed-profile selection, exact workflow/source checkouts, imported reference pack, and hosted preflight completed. The collector received HTTP 200 from the original kernel.org URL with Content-Length **8,494,608 bytes**. Its original compressed cap is **8,388,608 bytes**. It correctly refused the response before reading the archive body. The difference is 106,000 bytes.

No archive checksum, expanded size, archive root, extracted corresponding source, or new custody was established. Custody remains 243/266. The original plan explicitly said that archive fit had not been established, so this result is a measured contract refusal, not evidence of a broken cap check. No second attempt, redirect, alternative compression, range workaround, or threshold change was performed.

The original outer and workflow retained terminal and two-sample known-scope PID/PG closure evidence. Those receipts establish only their recorded scope. They do not imply global process absence, native-product success, physical-device acceptance, or release readiness.

## Preserved evidence

- `artifact.original.zip` is the exact Actions artifact 16657251912: 175,445 bytes; SHA256 `5ec0ca9c394af4b69d35fab5237714f9ba1381d3445495d3446421cad97e1fbb`. All 32 members were checked for path safety, size, and hashes. The separate manifest identifies every member.
- `selected/` contains byte-exact primary receipts copied from that artifact for direct review.
- `diagnosis.json` is the independent source diagnosis that checked the original collector and plan without executing them or altering their gates.
- `consumer-receipt.json` is the exact independently generated consumer result. The consumer run [49068546481](https://github.com/davidpovarsky/hanlin-ai/actions/runs/49068546481) completed successfully, but its semantic result is **NOT_APPLICABLE**, with no actions, no merge, and no proof verification, because no open current-head PR targeted its protected acceptance base. This does not resolve the historical protected acceptance 403 or establish an acceptance PASS.
- `git-r2-proposal-not-authorized.json` is an inert proposal awaiting the owner's decision. It is not executable, does not alter the original attempt or source, and grants no retry. The precise question is recorded in Asana stories 1221443320887277 and 1221443304197487.

Independent PCRE2/CA source transport and iSH/Darwin acceptance work continues while that decision remains pending. PR48 stays a draft and all distribution gates remain open.
