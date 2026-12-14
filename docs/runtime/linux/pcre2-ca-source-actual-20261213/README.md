# PCRE2 and CA source attempts — exact original evidence

These are the two actual, single hosted source attempts from 13 December 2026. The dispatcher used the existing authenticated route and the fixed workflow at `8433f1b055cbd29bc059db518d6a0635e82e89b3`. There was no retry, redirect follow, archive acceptance or custody increment.

| Source | Runtime source | Actual run | Result |
| --- | --- | --- | --- |
| PCRE2 10.49 | `1d33cf93dfb052d1ee6e1fbcb155275a6d5805b5` | [49072080537](https://github.com/davidpovarsky/hanlin-ai/actions/runs/49072080537) | HTTP 302; original zero-redirect policy refused before a response body or archive was accepted |
| ca-certificates 20261020 | `33098916f9950d27d4c47991b91074d57b3c166e` | [49072117068](https://github.com/davidpovarsky/hanlin-ai/actions/runs/49072117068) | HTTP 418 with a bot-challenge page; original request failed, and the challenge was not solved or bypassed |

Both runs authenticated the original fixed reference set and validated the original recipe before their HTTP failure. Their original closure receipts record two absence observations of their known controller/group scopes. This is scoped process closure, not a global host-idle or product-build claim.

## Original artifacts

| Artifact | Bytes | SHA-256 |
| --- | ---: | --- |
| PCRE2 original ZIP, artifact16658368532 | 168242 | `c73ec81455790463683ae990a8d35f68811e5539e0d57ffe17e5207e4c551ced` |
| CA original ZIP, artifact16658508023 | 177941 | `626f4f24561f752801d24ee69cfcd04a7764a1c8a15c11a4eefef3c735aa36c4` |
| CA bounded error-response body | 2573 | `39a4d97d6ec94e94da4e6700e87f037b7d2a1434bcb910b9b98c3e3570d1c13e` |

The complete original ZIPs are retained privately for the project owner. They were transferred and compared byte for byte with the original artifact intake records. The public evidence here contains the exact original dispatcher inputs/results, preflight, collector receipt, scoped closure and intake metadata. The CA server challenge body is intentionally not duplicated into this public evidence directory. Its identity remains in the original intake and transfer manifests; omission is explicit and is not a missing successful archive.

Each file in `published-files.json` is copied unchanged. `original-transfer-manifest.json` is the original complete nineteen-file transfer list, including the privately retained CA body. This publication adds no HTTP request or repeated test.

## Remaining decisions

The original bounds remain one GET, zero redirects/retries, 8 MiB compressed, 64 MiB expanded, 96 MiB owned storage plus 64 MiB margin, 1 GiB RAM and their original deadlines.

A separate proposed PCRE2/Expat R2 route would permit one bounded redirect to a proposed allowlisted HTTPS release-asset host. That proposal is **not approved or executable**; it does not describe an observed Location from these receipts. The question is recorded in the owner's personal inbox story1221443743329753 and source task story1221443488937476. CA needs the original fixed-SHA512 source archive through an authorized source; there is no challenge bypass or automatic retry.

Custody remains243/266. SOURCE collection acceptance is FAILED for both runs. BUILD, NATIVE, PHYSICAL and TestFlight are NOT RUN in this scope. G0, G1 and G6 remain open.

