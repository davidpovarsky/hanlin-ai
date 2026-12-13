# Read access to the private Shortcuts SDK — reviewed proposal

Actual original App6 run [48766231204](https://github.com/davidpovarsky/hanlin-ai/actions/runs/48766231204), head `e862548ab0e918f0d4de1b195255af0ecb51adcc`, passed the full Host prerequisite (349 pass,0 fail,1 skip), then stopped at the unchanged Swift package-resolution command. Git could not authenticate the private `davidpovarsky/iTorahShortcutsKit` HTTPS clone and exited74 before native tests.

The proposal uses one local GitHub action in both existing workflows. A dedicated repository-read key would be kept in an owned temporary directory and supplied only for the exact SDK upload-pack operation. The checked-in GitHub host key is bound to official fingerprint data. Existing Git configuration is preserved; incompatible existing SSH configuration fails before writing key material. Setup rollback and the action's always-post cleanup remove the owned directory during normal runner operation.

The two workflow insertions are214 and264 bytes. All remaining workflow bytes, package URLs, SDK580 revision, locks, commands, selectors, deadlines, resource gates and original native acceptance conditions remain exact. The paired action is excluded from the original signing-preflight-only path. There is no new engine or alternative build route.

## Actual local tests and source review

The final helper is `522f54d3a53881716e2bb2ebaa76572bd5bc35c8`; the final test is `7fe951715a1ffb9b7ec4fd5a4b2b25500641cc31`.

The original nine local tests ran using Node24.22.0 at12:04:34UTC and passed9/9, with zero failures, cancellation or skips. Exact inputs remained unchanged, owned temporary directories were empty, and process group1237570 was absent twice. Tests use a deliberately unusable format fixture and do not generate a key, contact SSH/GitHub or compile an Apple product.

The independent reviewer joined all six source bodies, the complete six-hunk patch, both workflow inverses, the four correction groups and the actual full test result. The original `ssh.variant` compatibility finding and its exact correction remain documented.

## Access decision still required

**No key, deploy-key grant or secret has been created.**

The concrete requested grant is:
- one new read-only deploy key on private `davidpovarsky/iTorahShortcutsKit`;
- its private half stored only as encrypted Actions secret `ITORAH_SHORTCUTS_SDK_READ_KEY` in public `davidpovarsky/hanlin-ai`;
- no repository write or GitHub API permission.

This is read access to the whole SDK repository, including its history, not just the pinned revision. The key has no automatic expiry; Root owns later revocation. Abrupt runner loss cannot execute a post action, so normal ephemeral-runner teardown remains necessary. The proposal does not claim secure erasure or isolation from hostile code running as the same UID.

The12:05:46UTC metadata inspection found no existing deploy keys on the SDK repository. Earlier metadata found no existing Hanlin SDK-read secret or credential binding. No secret values were read.

After explicit approval and source integration, the unchanged original `xcodebuild -resolvePackageDependencies` command must prove actual Xcode/SwiftPM consumption of this Git configuration and successful pinned-source retrieval. Local tests do not prove that behavior. Native tests remain separate original gates.

## Evidence

- `SOURCE-RECEIPT.json`: authenticated current bodies, inverses, primary documentation and requested scope.
- `SOURCE-PEER.json`: independent source review and exact actual-test join.
- `SOURCE.patch`: six source changes.
- `LOCAL-TEST-RESULT.json`: complete actual local output/input/closure record.
- `APP6-FAILURE-REVIEW.json`, `APP6-PROVIDER.json` and `APP6-RAW.log`: retained actual failure, with its original source provenance.

This proposal is based on the accepted Share-profile successor `c6c72ef61a434078dc9b91b3620ea273405e7b61`; its two workflow preimages and all relevant production inputs remain identical to the reviewed e862 base.
