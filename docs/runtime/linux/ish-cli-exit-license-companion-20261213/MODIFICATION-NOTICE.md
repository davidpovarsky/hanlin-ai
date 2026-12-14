# iSH CLI exit-status patch: source and license companion

Prepared 2026-12-13 for Hanlin Linux Upstream by Matan, with source work by Nevo and independent source review by Avner.

## Exact upstream and modification

Upstream: https://github.com/OpenMinis/ish-arm64 at commit `0fd17a135e78b7a0cf08a4f5831217bbb76ed22f`.

The accompanying source-only patch is `ish-cli-exit-status.patch`, SHA256 `92b83289d8aa07cf7208e550ef647633a6224bb8a872df27b4f4708fbe4254c0`, published in the sibling `ish-cli-exit-status-20261213` evidence bundle. It changes only `kernel/exit.c` and CLI `main.c`. The init-process halt path forwards the existing raw status; the CLI halt implementation converts normal exits and signal exits into the corresponding host process status. The non-CLI default, original cleanup order, and iOS notification implementation are preserved. The unmodified upstream commit and the patch together identify the modified source. Existing source notices are retained.

This notice records the modification and its date. It does not assign ownership of upstream copyrights or claim that all historical upstream contributions have the same alternative license.

## Accompanying texts and scope

`UPSTREAM-LICENSE.md` and `UPSTREAM-LICENSE.IOS` are exact upstream files from that commit. They are preserved without paraphrase or edits. The upstream license file states GPL version 3 and describes an additional GPL version 2 option for specified contributions. That statement is not a blanket GPLv2-only clearance for the complete repository. `UPSTREAM-LICENSE.IOS` is the upstream additional permission with its original conditions; its presence does not establish that the combined Hanlin distribution satisfies those conditions.

The complete GPL-3.0 and GPL-2.0 texts accompany this patch for reference to those upstream notices. They are copied byte-for-byte from the SPDX license-list-data repository at commit `cc4fe1ac462bd3ad3c81a07234baf7d9541ee871`, paths `text/GPL-3.0-only.txt` and `text/GPL-2.0-only.txt`. Their hashes and Git blob identities are recorded in `manifest.json`.

This companion distributes patch source and notices. It contains no iSH binary, guest root filesystem, Apple signing material, or Hanlin app build. It adds no package to the runtime and makes no production-routing change. The original combined-license, source-custody, native acceptance, physical-device acceptance, and release gates remain open. Full corresponding-source completeness and any required rightsholder decision must still be established for an actual combined distribution.

## Evidence boundaries

The separately retained local C controls passed 24 cases using the original affected functions. Their stubs and platform limits are documented in the source evidence bundle; those results do not stand for a full Darwin/iSH build or Apple-device acceptance. The native continuation package is prepared separately and carries its own entry, process ownership, source identity, capacity, and closure requirements.
