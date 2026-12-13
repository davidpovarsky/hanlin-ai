# Original Share system acceptance cohort restoration

Status: source-only proposal on Hanlin `818c4ed62740e68416e4a992baab4ba08c984cdc`, tree `16ffce28504e68a379a802774fcda41e042150a6`. Python syntax, portable tests, preparation, generation, native builds, signing and system UI have not been run for this proposal.

## Why this restores an existing route

The receiving source retains the shipping Share adapter, its execution/session contracts, and four component test files, but lacks the original optional `SystemFixtures` directory and `Scripts/SDK/tests/test_miniapp_share_adapter.py`. The complete original cohort exists at Hanlin `84a6273d42513e5bc43b9ca4d9c8a04bebafc5d1`, tree `c1ab9a307fe98791e035c11e51105a11f216d0d0`.

This proposal restores precisely those seven absent paths. Five bodies are the original bytes. The preparation adapter gains a complete compatibility profile for canonical SDK product `4cf4a56d3967c422bf33d8108b0344dc471a817b`; its existing regression file gains two methods that cover that profile. The four original compatibility profiles, all 15 existing Python methods, and all 11 original UI methods are preserved.

The current and original `Packages/HanlinAppExtensionsSDK/Package.swift` are the same blob, `5d6981e20ffb710ef2610d767dc599dd75552a07`. Its existing `HanlinMiniAppShareUITests` declaration already excludes `SystemFixtures`. The restoration therefore needs no package declaration, shipping target, PBX, application, entitlement or runtime engine change.

## Exact seven receiving additions

All seven paths use mode `100644`. The first six paths are below `Packages/HanlinAppExtensionsSDK/Tests/HanlinMiniAppShareUITests/SystemFixtures/`.

| Relative path | Original blob | Proposed blob | Bytes |
|---|---|---|---:|
| HanlinSystemShareLab.swift | 2c122ac586a42703b5a9ef134e4d1b62a809263b | 2c122ac586a42703b5a9ef134e4d1b62a809263b | 20612 |
| HanlinMiniAppsQA/HanlinSystemShareViewController.swift | f803669558956cdb7a5e4acc1fab4d1c27cb1e91 | f803669558956cdb7a5e4acc1fab4d1c27cb1e91 | 7403 |
| HanlinMiniAppsQA/Info.plist | 670a5714ca21df86605001138f080272e9b1cf51 | 670a5714ca21df86605001138f080272e9b1cf51 | 1540 |
| HanlinShareSystemTests/HanlinShareSystemTests.swift | 1f0cf3e0a0eba834652b1af1ddf745c07d106756 | 1f0cf3e0a0eba834652b1af1ddf745c07d106756 | 20009 |
| prepare_actions_lab.py | 88b0af44114601c62ac2aec5dad2a3f11ca79df1 | 16589f24b93299aef29c693d0ccc1cbe65d60118 | 18393 |
| README.md | 664f973b93bd1f446b485c0460db9c59526799da | 664f973b93bd1f446b485c0460db9c59526799da | 12225 |
| Scripts/SDK/tests/test_miniapp_share_adapter.py (repository relative) | 8f01057f215581345df792e5f2ca1ae2bfe56e16 | 49154d2caeb9a4288d3cdfbb6f860deb6ab45320 | 79743 |

The seven proposed files total **159,925 bytes**, compared with the donor's 148,104 bytes. The two derivatives add 295 and 11,526 bytes respectively. The five exact original bodies total 61,789 bytes. The restored original README remains historical documentation; this receipt states the current profile and present execution limits.

## Complete SDK4cf compatibility binding

The profile binds all seven original preparation inputs from the exact SDK product tree `033e31a83034c4e79d1e42d38441505bef0ea4ff`: Package.swift, HostIntegration/install.py, and ActionsLab's generate.py, project.yml, ActionsLabApp.swift, Info.plist and Group.entitlements. The whole source bodies and path/mode entries were read and hash-joined. The new embedded test data equals those seven bodies exactly.

Six inputs already equal the original SDK16 profile. Only the canonical installer changed: its SHA256 is now `216574cc16d5be613a5c68bb843fcd29a297a9315d3b28aba43bfc592e4b536d`. The old adapter necessarily rejects that complete current profile. The three adapter edits add one seven-input profile, add it to the existing alternatives, and use the unchanged SDK16 app/QA branch when either complete SDK16 or SDK4cf matches. Matching remains by a whole profile, with the original full selected Git inventory and dirty-source checks.

The SDK QA overlay b9 is not substituted. The seven compatibility inputs are not a complete native build closure: the original adapter still inventories the complete selected checkout through Git, and the delegated original producers remain responsible for their original dependencies.

## Original preparation and project route

Default preparation for the exact SDK4cf profile creates the original seven owned derived files: ActionsLabApp.swift, Info.plist, project.json, HanlinSDK.lock.json, HanlinMiniAppsQA-Info.plist, HanlinShareSystemTests.swift and PREPARATION.json. Older profiles retain their own original output sets. The destination must remain the absent optional `Examples/ActionsLab/Generated/HanlinShareSystemLab` directory; the original symlink, occupied-output, source revision and source-byte guards are unchanged.

The original project overlay still defines ActionsLab, HanlinMiniAppsQA and HanlinShareSystemTests, with the original `HanlinShareSystemLab` scheme and seven Hanlin products. It derives an owned copy of the original SDK app, and only the original three UI bundle literals are rebound in an owned test copy. Canonical source bodies remain exact.

Selecting the original explicit `--generate` option would invoke the same four commands in the same order:

1. Hanlin's original `Scripts/SDK/install.py`, with its original host-root, lock, destination, cache and source-cache arguments.
2. The same original installer with `--check`.
3. SDK's original `Examples/ActionsLab/generate.py`.
4. Original `xcodegen generate --spec <owned output>/project.json --project <SDK>/Examples/ActionsLab`.

No producer call is executed or replaced by this proposal. The original CLI body is byte-exact. Its compilation, signing and system-test stages remain separately selected operations; this packet introduces no new timeout, capacity manager or native harness.

## Preserved tests and new current-profile coverage

The existing file retains all five graph methods and ten preparation methods, including all **143 original assertion call sites**. Two appended methods add 28 sites, yielding **17 methods and 171 assertion call sites** in source. The original temporary-repository helpers and genuine Git subprocess route remain unchanged.

The positive method verifies all seven exact profile hashes, complete tracked-source preservation, the original seven-output set and preparation flags, the independently pinned augmented app and its byte inverse, original App Group/namespace and target bindings, the complete three-literal UI inverse, and the exact four original argv/cwd records. It also verifies that preparation has not generated Vendor, NativeArtifacts or SDK Generated/Host output.

The negative method retains strict failure for ten source-defined variants: two mixed SDK580 inputs, each of the seven missing current inputs, and a dirty current installer. These are subcases in one method, not ten observed successful result lines. None has been executed for this candidate.

The ordinary existing module entry remains:

```text
python3 -B Scripts/SDK/tests/test_miniapp_share_adapter.py -v
```

The first five methods consume the original current updater/extension/project-graph functions. This source review does not establish their runtime result or provider-wide graph acceptance.

All 11 original system UI methods are unchanged. They preserve ordinary Share Inbox behavior, exact invocation receipts, durable confirmation versus late cancellation, cancellation before confirmation, persistence-failure refusal, original native accessibility identity, and the original diagnostic/editor/observed-route cases. The first method's following Get is an in-process original intent call; it does not prove that Apple's next Shortcut action receives direct returnedItems. The observed signed-route case still needs its original actual route inputs and exact outcomes.

## Source metadata and actual host boundary

The current source-only binding is:

| Field | Value |
|---|---|
| App | il.itorah.shortcuts.qa.sdkpr5.s3be487f3 |
| Share extension | il.itorah.shortcuts.qa.sdkpr5.s3be487f3.hanlinshare |
| UI test bundle | il.itorah.shortcuts.qa.sdkpr5.s3be487f3.shareuitests |
| App Group | group.il.itorah.shortcuts.qa.sdkpr5.s3be487f3 |
| Fixture storage namespace | SystemShareQA/3be487f3 |

These values come from the exact canonical SDK project and original adapter. Actual built metadata, signing entitlements, application/extension membership, shared-container access, public AX state, Shortcuts import and system outcomes remain unbound. Historical readiness receipt `070afacdfd58a1179c6ba432865a2bd9352a9bfe` and its older diagnostics are not current SDK4cf acceptance. The historical PrepareLNConnectionError1100 and all prior NOT_RUN boundaries remain historical facts.

The separate personalHost/request-broker post-handler cancellation question has no positively qualified original completion/commit policy locator. No broker or cancellation-policy repair is included here.

## Ownership and publication boundary

Source and Presentation independently report NONE for active, pending, unpublished or equivalent work in the exact seven restored paths. Root relayed native message `msg-873b3c9f94a84b71860cead751647014`: Core Root/B/H/M independently report the same scoped NONE and no held accepted successor. Root's exact Main query `msg-281730ae4b8640d7ab657014f9f71420` is pending in this source snapshot. These facts do not grant a whole-file, native-host, signing or Main-adoption claim.

Root owns receiving integration and every later operation. This author used source reads, pure data transformations, immutable blob publication and full readback. No AST/compile, Git checkout/index/ref change, preparation, test, build, simulator, cleanup or native action occurred.

## Whole inverse and evidence

- Complete donor mechanics: `a4406bd210f0f5077b4663729e5bc8258a550637`.
- Five strict context hunks: `9811ada6ec211c0207e00c3c394012530152d40c`.
- Complete current/donor/SDK trees and receiving inverse: `bc7702e0bba87b42037c5132e4c76d92819a4579`.
- Function, dependency, oracle and host-boundary readset: `1d4c136bdaa5bfbe7a5afe279480af869f06589a`.

Both derivative bodies replay forward and backward exactly. The seven-file receiving plan is computed only: root `4834c63d4749d7133925425c995d8dd8d4ac278b`. Its 11 directory bodies preserve all other entries and modes; removing exactly the seven additions and three resulting empty directories restores receiving root `16ffce28504e68a379a802774fcda41e042150a6`. All four current component-test entries remain exact. No proposed tree or commit has been created.
