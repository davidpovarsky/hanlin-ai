# Original modular installer and MiniApp publisher integration

This change fixes the modular App Intents installer and reuses the original MiniApp publication path. It changes exactly three product files: two installer/fixture files and one publisher file. It adds4,279 bytes, deletes no path and changes no mode.

## Acceptance differs by component

| Component | Evidence-backed outcome |
| --- | --- |
| Modular installer | **The original two-test class passed**, using real Git and Swift633. Source, command logs, controls, selected tools, original cleanup and independent process return are verified. |
| Seven-group MiniApp publisher | **Independent source review passed.** Apple compilation and genuine host execution remain **NOT_RUN**. Installer tests provide no publisher execution credit. |
| Original ten-test system-extension validator | **FAILED:9 PASS /1 ERROR**, preserved in the preceding evidence commit. It is not changed by installer acceptance. |
| Corrected validator one-method proposal | **NOT_RUN and not included in this commit.** |
| Run/Snippet intent tail, refreshed audit producers | Separate source proposals; not included here. |
| Apple system UI, physical devices, signing and release | **NOT_RUN for this combined candidate.** |

## Modular installer change

The original App Intents resource projector reads two genuine Swift sources. A selected Widget/App Intents installation previously omitted those exact inputs, leaving the installed projection check without its original sources.

The installer now includes only `AI_HLY/AI_HLY.swift` and `AI_HLY/Downstream/SystemIntegrations/ChavrusaSystemIntegrations.swift` in the existing selected-resource branch. Their sparse patterns are exact file patterns. Core-only or other unselected installations keep both sources absent. The original bootstrap, source-lock behavior and24 unrelated installer functions remain unchanged.

The original fixture copies those two actual inputs into its genuine local test repository and adds four assertion sites to its existing two methods. Fourteen original assertion sites remain. It preserves the original reduced tools6.2 Swift manifest, actual Git operations and original cleanup. This is modular installer acceptance, not a full additional-host application build.

Original command:

```text
/usr/bin/python3 -B -m unittest -v Scripts.SDK.tests.test_app_intents_install.AppIntentsHostResourceInstallTests
```

Job`job_f7323ba5632e` ran **2026-12-13 11:54:36.213584–11:54:50.240644 UTC**, exit0/errornull/untruncated. The [complete original log](Installer-ORIGINAL-UNITTEST.log) reports both exact original methods in order, **2 tests in6.822s /OK**, without failure/error/skip. It tests selected resource installation and update from a locked commit, unselected resource/input absence, and rejection of stale selected projection. The imported parent's14 test methods were not selected.

All seven sources/134,606 bytes,13 source entries, three controls, genuine Git and five selected Swift tools remain exact. The independent [return](Installer-INDEPENDENT-RETURN.json) found35 PID/birth identities,14 groups and two sessions absent twice at11:57:48.737129 and11:57:48.989401 UTC. The existing own lock was free; the original fixture cleanup left its private parent empty. The outer controller deleted no fixture residue.

The sole [actual-result peer](Installer-ACTUAL-PEER.json) verifies the whole records, exact names/order and physical joins. Retained allocation925,696 bytes precedes the independent return's20,480 allocated bytes; nothing is reported as freed.

## Original publisher change

The existing `publishMiniAppExtensionCatalog` path now consumes the original Widget/OpenUI declaration union. Widget publication remains on the Widget variant. The original OpenUI program is validated, stored through the existing extension artifact store, and published with its profile/result-state metadata.

Per-action publication binds native and rich output schemas to the declared action ID, exported symbol and existing prepared handler. Existing action selection, actual host handlers, fallback identity, package failure handling, session/transfer ownership and retained Widget behavior are preserved. OpenUI remains the existing Share-supported variant; this change does not make it a Snippet renderer.

All seven groups are copied from the original donor`48f747530cf03290b1a72fce9a4b0ecbbb940050`. Ten unrelated donor groups remain excluded. The strict patch has five hunks;183,774 outside bytes and11 protected intervals remain exact. Six existing dependencies are reused without change. The sole [publisher source peer](Publisher-PEER.json) is clear.

The available genuine composition fixture does not currently provide sufficient descriptor/schema assertions and its configured stores are not isolated by the test marker. It was not executed. **No live AppGroup or default-store fixture run is credited.** Apple compilation and a qualified genuine host test remain necessary.

## Receiving source and history

Receiving commit is`212387eac57f693ce7fa0007bb45ea12db3f8666`, tree`16652ea9e3624ffe3ea7413bcd686beeb947a1ea`. It is an evidence-only descendant of979, so the earlier seven installer inputs and six publisher dependencies retain their exact source joins. The three new postimages match the accepted installer run and the independently reviewed publisher candidate. [INTEGRATION.json](INTEGRATION.json) includes every complete product tree boundary and complete raw-record hashes.

The earlier installer entry refused because available RAM was below the original10GiB gate. No tests ran in that refusal. A concrete memory recovery was observed, and a separate fresh entry passed the unchanged threshold before the first original test execution. No gate was lowered and no product test repeated.

Two Root observation mistakes are preserved separately: an incorrect expected function count in a source-only AST observer, and an initial result-reader comparison that included access time. The corrected observers retain the original source controls and use the original stable read helpers. They neither modify product assertions nor change the actual test outcome.

The raw authority receipts and logs below retain their exact original bytes and nanosecond strings. The provider API confirms the submitted command/job/result but does not expose a separately observed temporary script-file hash; exact content-to-job attribution is Root's recorded invocation.

No dependency lock, Main worktree/ref, production installation, signing or release state changes here. Exact Main no-overlap scopes allow this isolated source intake; no semantic SQC or native/release approval is inferred. Subsequent work uses the same original engines and stores.

## Complete records

| Record | Git blob | Bytes |
| --- | --- | ---: |
| [Installer-Source-installer.py](Installer-Source-installer.py) | `591fc538e3718f4d13a7976aee41b5e5f20c2b44` | 28245 |
| [Installer-Source-test.py](Installer-Source-test.py) | `f768d453f4260ea36d813ab8ea3ff425549fc6e0` | 7715 |
| [Installer-Source-inverse.json](Installer-Source-inverse.json) | `8d1a686c446e77c678b74b299f79a81d191d8e80` | 8474 |
| [Installer-Source-patch.patch](Installer-Source-patch.patch) | `1ffd1b0f0742f3954f1cb948af58926839f0eadc` | 4162 |
| [Installer-Source-functionMap.json](Installer-Source-functionMap.json) | `8f04d4f1cbe7618385b080a5bc51ea50cf11c665` | 31654 |
| [Installer-Source-pathmap.json](Installer-Source-pathmap.json) | `360849a00235e69761464c3b7fab101311caa4ed` | 44555 |
| [Installer-Source-closure.json](Installer-Source-closure.json) | `49fbf8133e7e475d1fc452ec065e98488c5fa428` | 11065 |
| [Installer-Source-readme.md](Installer-Source-readme.md) | `9d797f2390583da063ac32ea4b2c51c7f154a342` | 7886 |
| [Installer-Source-source.json](Installer-Source-source.json) | `7124eb84ea16c9d541a104aace8973e20febd124` | 29831 |
| [Installer-Source-AUTHOR.json](Installer-Source-AUTHOR.json) | `6f229c2265003f66af6a9505b028d999ba5d7d6e` | 5345 |
| [Installer-Source-PEER.json](Installer-Source-PEER.json) | `378be7ba9ad33ea12b502cdb0e832fa9a23459a7` | 58737 |
| [Installer-Control-inputs.json](Installer-Control-inputs.json) | `7bed7f7d64ccd8e5e39b5ea83db2815ae26a60eb` | 16244 |
| [Installer-Control-stager.py](Installer-Control-stager.py) | `9aed34f31527ca353046f92ea0a702576b077806` | 41641 |
| [Installer-Control-execution.py](Installer-Control-execution.py) | `c14ed05b318e5c8990dc85c3494d3e4dd8d23016` | 27219 |
| [Installer-Control-inverse.json](Installer-Control-inverse.json) | `cbf1b4865c80385c18e73282510029e8d55c8b2b` | 152175 |
| [Installer-Control-patch.patch](Installer-Control-patch.patch) | `5963043296dd7b4306fc36eeff5c8eecbf4693d9` | 129829 |
| [Installer-Control-functionMap.json](Installer-Control-functionMap.json) | `defcea3342cec500a34c888c8589ff34ff9ce8e3` | 29774 |
| [Installer-Control-readme.md](Installer-Control-readme.md) | `78a31240c68adbcb3eab27cda644a649de946009` | 9694 |
| [Installer-Control-source.json](Installer-Control-source.json) | `0ccb726793fdbf1614357920aed3840fc580f79d` | 32781 |
| [Installer-Control-AUTHOR.json](Installer-Control-AUTHOR.json) | `aad140bec080ac18c78819490f09b01350d1b81f` | 5036 |
| [Installer-Control-PEER.json](Installer-Control-PEER.json) | `93da0cdc17e8a788acb2347b2c38725506ee4b57` | 31721 |
| [Installer-Current979-Join.json](Installer-Current979-Join.json) | `31f92b94c3bbd954fa49073edadd3c8d7a1af302` | 31174 |
| [Installer-Root-AST.json](Installer-Root-AST.json) | `30524994aa83c683b5d94153f314b3df19a349d7` | 1463 |
| [Installer-MATERIALIZATION.json](Installer-MATERIALIZATION.json) | `c958c3403ac17ff473c75456276a787caf0d9a1e` | 50129 |
| [Installer-MATERIALIZATION-RETURN.json](Installer-MATERIALIZATION-RETURN.json) | `432e1b40e0388a66b20a062de4ee587042a40b73` | 20124 |
| [Installer-MATERIALIZATION-PROVIDER.json](Installer-MATERIALIZATION-PROVIDER.json) | `d73718ea3839b96ded844a6a03481787a88554b7` | 1694 |
| [Installer-MATERIALIZATION-OBSERVER.py](Installer-MATERIALIZATION-OBSERVER.py) | `4f3fae5dff4867f28e296da5a0017051bd54d3e9` | 35967 |
| [Installer-MATERIALIZATION-ROOT.json](Installer-MATERIALIZATION-ROOT.json) | `f87bd8dd629b5e8ad0049b912da7f1dba9dd0e90` | 3094 |
| [Installer-MATERIALIZATION-PEER.json](Installer-MATERIALIZATION-PEER.json) | `32b8b9544c0004a13aac5a4098f7c57ad19ad3ee` | 28437 |
| [Installer-BOUND-RUNNER.py](Installer-BOUND-RUNNER.py) | `a3bdb53e6270139d29a3b508e0b7b211772bf89d` | 27260 |
| [Installer-BINDING-PROOF.json](Installer-BINDING-PROOF.json) | `7fbf1ae74c70968c5f3b5d877ac0b9c89861955a` | 1263 |
| [Installer-BOUND-AST-PHYSICAL.json](Installer-BOUND-AST-PHYSICAL.json) | `4d9ce8a303216fdba6c12d6313aefba776e5348d` | 1315 |
| [Installer-RAM-ENTRY-REFUSAL.json](Installer-RAM-ENTRY-REFUSAL.json) | `c8b9fb6c3960a7f3b3a7edf6df5dce728a5c6238` | 1635 |
| [Installer-ORACLE.json](Installer-ORACLE.json) | `b4d0455f34a7bf2005490de296ac34cf20f74973` | 7107 |
| [Installer-ACTUAL.json](Installer-ACTUAL.json) | `2cef40bef5de79710255b8ed124a8e122a3c62a0` | 35740 |
| [Installer-ORIGINAL-UNITTEST.log](Installer-ORIGINAL-UNITTEST.log) | `ec0d5b1bc7f888596c61dcbc0c737f484783d0cd` | 574 |
| [Installer-PROVIDER.json](Installer-PROVIDER.json) | `f1c04c70debed8bff5effd0d63a68c28f38d207b` | 1745 |
| [Installer-INDEPENDENT-RETURN.json](Installer-INDEPENDENT-RETURN.json) | `12af4c561a5d7e0cdd1d8fe50ee4dcf623ed7877` | 17401 |
| [Installer-RETURN-SUMMARY.json](Installer-RETURN-SUMMARY.json) | `5451ceba8cfa92ed81b7daf3002a19e0c1626d1f` | 2501 |
| [Installer-RETURN-OBSERVER.py](Installer-RETURN-OBSERVER.py) | `2fe19d32de015b5181352a348710c64cb9a19bcd` | 36888 |
| [Installer-INVOCATION.json](Installer-INVOCATION.json) | `855e5f6e0d6f789ecc6d123e174599a665e6dfb4` | 4224 |
| [Installer-RAW-READ-OBSERVER-CORRECTION.json](Installer-RAW-READ-OBSERVER-CORRECTION.json) | `6c41873509e21adb12e372449968e26033dddaab` | 2860 |
| [Installer-GIT-AUTHORITY.json](Installer-GIT-AUTHORITY.json) | `f1e06264423570d8e74ee1cc28fe05c4b0b6ed5c` | 765 |
| [Publisher-candidate.swift](Publisher-candidate.swift) | `6a461028a26706e67961a235f4c4cc7678762e39` | 187516 |
| [Publisher-inverse.json](Publisher-inverse.json) | `59c2cc1c8a7efcb66437b32552a80e76c5746531` | 17737 |
| [Publisher-patch.patch](Publisher-patch.patch) | `6126f4409d6a55ec886f64104b653a10a705fcc3` | 7024 |
| [Publisher-pathProof.json](Publisher-pathProof.json) | `d5c20235d26dfd1d2eefb9c4c107ab3c3e4589f7` | 39675 |
| [Publisher-receivingJoin.json](Publisher-receivingJoin.json) | `4f3a84500a39b95e641940aac465c37128d58be2` | 19008 |
| [Publisher-readme.md](Publisher-readme.md) | `33b39277d2d3b1814fc6e2862ca1cfc851dfdb45` | 6796 |
| [Publisher-source.json](Publisher-source.json) | `5e40f4eb5bc5f2bc606fdb86cb87e427b84e445b` | 31218 |
| [Publisher-AUTHOR.json](Publisher-AUTHOR.json) | `a270dd3b6b33d22c8b39d1850ce0ed8afb01f5ee` | 3529 |
| [Publisher-PEER.json](Publisher-PEER.json) | `d44e50f215e956e8f5870a1f2811c5e8aa2f72a2` | 38618 |
| [Installer-ACTUAL-PEER.json](Installer-ACTUAL-PEER.json) | `8bbb33146ce8cd18b89c1b1ba67dcb0a92a82df1` | 30578 |
| [Installer-ROOT-AST-OBSERVER-HISTORY.json](Installer-ROOT-AST-OBSERVER-HISTORY.json) | `2bc3307884e0419b1bc9f164da7340d055bdf555` | 1368 |
