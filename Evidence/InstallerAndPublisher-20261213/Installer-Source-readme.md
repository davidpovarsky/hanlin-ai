# AppIntents installer: retain the original projector inputs

This is an isolated two-file source proposal on own draft PR71 commit `860264fc9331cd5cad4a6b785cb6c3d53f3d1dbc`. This lane published source/evidence blobs only; it performed no host, Git checkout, installer process, Swift process, test, tree, commit or ref operation. Main's exact no-overlap response is separate from Main/SQC adoption.

## Problem and bounded correction

The unchanged AppIntents producer reads the original shortcut declaration and application host when it computes its outputs:

- `AI_HLY/Downstream/SystemIntegrations/ChavrusaSystemIntegrations.swift`, blob `65456fe83ed004674507fda5387635e9cdd264d9`.
- `AI_HLY/AI_HLY.swift`, blob `60534af2366820d04daed2da519f5817274a570d`.

The installer currently selects the host resource table when `HanlinScriptingWidgets` is an owner, but it does not retain those two read inputs in the sparse checkout. The existing AppIntents fixture also renders the original producer before supplying either real source body. These are source-derived missing-input findings; this proposal does not claim they were reproduced.

The installer candidate adds one ordered tuple containing those two exact paths, retains it only inside the existing widget-projection branch, and treats only those two selected leaves as anchored file patterns. The existing generic Python/Package.swift and directory pattern rules stay intact. In particular, the entire original bootstrap tuple is exact: there is no unconditional application source download and no general `.swift` wildcard exception.

The fixture copies the two genuine source bodies using the original producer's `SHORTCUT_SOURCE` and `HOST_SOURCE` constants before its unchanged render call. The existing selected-widget/application loop additionally checks that both inputs are selected and byte-identical. The existing Core-only case additionally checks that neither input is selected or materialized.

## Exact operative pair

| Path | Current preimage | Candidate |
|---|---|---|
| Scripts/SDK/install.py | 57da54ad1bf5fbb3e61d50279861a0f3c290b872 | 591fc538e3718f4d13a7976aee41b5e5f20c2b44 |
| Scripts/SDK/tests/test_app_intents_install.py | 640476d0e8d5946ce1ea2ec3f10a0bd65855a08b | f768d453f4260ea36d813ab8ea3ff425549fc6e0 |

Both paths retain mode 100644. The installer changes by 233 bytes and the fixture by 891 bytes. There are six complete edit groups and six strict hunks, totaling 21 added lines and one replaced line. The whole inverse restores both complete preimages.

The original donor at `48f747530cf03290b1a72fce9a4b0ecbbb940050` was checked first. Its installer `586300f213d332fe0401a6e05743872d0a54e934` has the same relevant bootstrap, selection branch and pattern helper; its test is exactly 640476. It therefore does not contain this remedy. The proposal is an explicit narrow correction to the original installer and fixture, not a wholesale donor replacement.

## What remains exact

All 24 other original installer functions, including profile generation, both projector --check call sites, package ownership, sparse Git operations, generated-file resets, native-asset selection and error propagation, are unchanged. Only selected_package_graph and source_patterns have the listed edits, plus the tuple declaration.

Both original test names/order, all 14 original assertion-call bodies/order, the original subTest loop, WIDGET_GENERATOR text and the three existing helper methods remain. Four assertion sites are added; no assertion, skip, failure or timeout is removed. The shared SDKInstallTests file stays byte-exact.

The original fixture's reduced manifest generator is retained as a fixture and is evaluated by genuine SwiftPM. It is not a new manifest substitute or a full Hanlin host acceptance. No application/provider Swift source is fabricated, patched or compiled by these Python projection checks. The current producer remains 3ee32 and retains the actual 160-key projection; no generated catalog or host output is supplied as a stale acceptance substitute.

## Complete selected test closure

The immutable closure `49fbf8133e7e475d1fc452ec065e98488c5fa428` contains seven complete files, 134,606 logical bytes:

1. Candidate install.py591fc.
2. Candidate test_app_intents_install.pyf768.
3. Original test_install.py0ed534a534762aa3e216d42d69dd50b3b5f5ada6.
4. Current original generate_app_intents_resources.py3ee32a5a6f2fea36fe310db8f439da0916ea29fa.
5. Original native_artifacts.py1452ae391816d1b35fe20818816bf3df87889cb6.
6. Original shortcut provider65456.
7. Original host60534.

The native helper is needed by the original installed-source ownership/reset code. These selected source-only fixtures have no managed native receipt; its original managed_source_outputs branch returns an empty mapping. No native download/install/publish entrypoint is selected.

From an admitted source root containing those seven exact paths, the intended original selection is:

```text
/usr/bin/python3 -B -m unittest -v Scripts.SDK.tests.test_app_intents_install.AppIntentsHostResourceInstallTests
```

This explicit existing class selects the two AppIntents methods. Selecting the entire module would also discover the imported SDKInstallTests class and its 14 methods, which would require a different closure. This proposal does not add a runner, hide a failing method, inherit the parent test class or reduce either selected test.

Real Git and real Swift with support for the fixture's swift-tools-version 6.2 are mandatory. The original install.run subprocess calls have no timeout argument; the separate validator suite's 120-second Swift timeout must not be borrowed. Root must qualify any actual outer execution/resource boundary separately. Existing authorized Maya Swift 6.3.3 is a possible genuine toolchain, subject to fresh read-only qualification and the supported cache controls in 1d862. No compiler copy, install, fake result or HOME reassignment is proposed.

The original `HANLIN_SDK_TEST_ROOT` environment variable can place both temporary test namespaces under a newly admitted owned parent. The existing test creates real local Git repositories and sparse checkouts, updates a pinned local fixture commit and uses its original cleanup. TemporaryDirectory cleanup remains enabled; failed fixture directories are not promised to survive it. Logs and exact outcomes require a separate admitted observer.

## Source and acceptance boundaries

The four complete current frontier directories join actual 860 and mechanically project source-only tree `eeafc8459b7d59d3b2490b29cd7ce6b11fb39948`. That tree is computed only; no tree object or ref was created. Every other direct child/mode in those directories is exact.

The optional same-final-fixture baseline would change only install.py back to 57da, leaving the final fixture and other five dependencies exact. Its 134,373-byte input set is described for review, but no baseline is queued. Missing selected inputs are a predicted baseline failure, not an actual result. Candidate success is likewise untested.

The current outcomes are explicit: syntax NOT_RUN, original two tests NOT_RUN, genuine Swift invocation NOT_RUN, native NOT_RUN. Existing projector generation, earlier SDK tests and the separate ten-validator preparation do not provide these results.

## Frozen proof locators

- Scope: 0591e46595426948dac0aace88865c86f79a3c6f.
- Complete inverse: 8d1a686c446e77c678b74b299f79a81d191d8e80.
- Strict patch: 1ffd1b0f0742f3954f1cb948af58926839f0eadc.
- Function/assertion preservation: 8f04d4f1cbe7618385b080a5bc51ea50cf11c665.
- Current path/tree proof: 360849a00235e69761464c3b7fab101311caa4ed.
- Seven-file original test closure: 49fbf8133e7e475d1fc452ec065e98488c5fa428.

All blobs are in davidpovarsky/hanlin-ai. Root owns independent review, any isolated source integration and future admitted execution.
