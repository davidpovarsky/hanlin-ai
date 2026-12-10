# Official upstream and updater refresh

Observed 2026-12-10T09:59:25.301Z through 2026-12-10T10:02:33.612Z.

## SwiptermKit

The [official main ref](https://api.github.com/repos/swipt-automation/SwiptermKit/git/ref/heads/main) remains 3e36254af48c34214e739f5b5a0c09ae220a49ca, exactly matching the canonical monitoring pin. There is no newly observed tracked-main source change.

| Item | Current official observation |
|---|---|
| Latest release | [0.2.2026120804](https://github.com/swipt-automation/SwiptermKit/releases/tag/0.2.2026120804), ID473751750, published2026-12-08T13:08:39Z |
| Version tag | 12384d711b95fce50da5ec43acba78e3be45c0b6, direct child of tracked main |
| Binary tag | binary.b5c4478e10b3 points to tracked main |
| Packaging change | [Version commit](https://github.com/swipt-automation/SwiptermKit/commit/12384d711b95fce50da5ec43acba78e3be45c0b6): only Package.swift,4 additions/2 deletions; local framework paths become release URLs/checksums |
| Commit verification | GitHub reports tracked main verified/valid and the packaging commit unsigned |
| Binary payloads | Two asset metadata entries; no binary downloaded, hashed or signature-verified here |

The [LICENSE](https://github.com/swipt-automation/SwiptermKit/blob/3e36254af48c34214e739f5b5a0c09ae220a49ca/LICENSE) states GPL version3 or later with an additional naming/association condition. The repository API returns NOASSERTION; that classification does not resolve licensing or distribution approval. The tracked commit is unchanged and the reported packaging delta has no license-file change. Component, production-adapter and release gates stay open.

The tag collection selector was rejected. The two exact tag refs were read using names returned by official releases. No exhaustive tag inventory or absence of historic retargets is claimed.

## Existing original updater

| Existing run | Refreshed result |
|---|---|
| [Producer48457914031](https://github.com/davidpovarsky/hanlin-ai/actions/runs/48457914031) | Attempt1, completed/success, candidatec80f620ba8ed28243922728e00acffcdd439cc12 |
| [Consumer48460042378](https://github.com/davidpovarsky/hanlin-ai/actions/runs/48460042378) | Attempt1, completed/failure, main1900ede53a731848c2984ba8affa5ce2b2035e57 |

Both workflow registrations remain active. Producer153/152PASS/0FAIL/1SKIP and consumerREJECTED with protection403/GraphQL failure remain historical root-qualified facts. This refresh did not reread test artifacts or failure logs; current API conclusions match those existing outcomes.

The [existing route commit](https://github.com/davidpovarsky/hanlin-ai/commit/ab581ece28f7ec8120019e4c926d67cd99dfcff6) contains the original credential separation and attempt-bound proof delivery. Its [APPLIED record](https://github.com/davidpovarsky/hanlin-ai/blob/ab581ece28f7ec8120019e4c926d67cd99dfcff6/docs/continuation-20261117/acceptance/upstream-protection-and-handoff-20261119/APPLIED.json) records NOT_ACTIVATED, a credential not configured, and automatic handoff not run. These are historical source-record statements. Current credential state, trusted-source settings and live activation were not queried.

Both recent-run collection selectors were rejected, so no absence of newer runs is asserted. There was no dispatch, retry, alternate authentication, protected-setting read, Git command, binary download or target execution.

Root-reported custody stays240/266, remaining26, +0 here. G0/G1/G6 remain OPEN. Exact provider-returned document text and normalized full connector returns are retained privately; raw HTTP serialization is not claimed.
