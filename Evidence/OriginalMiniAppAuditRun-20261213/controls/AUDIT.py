import os,sys,json,pathlib,hashlib,stat,subprocess,time,datetime,signal,ctypes,fcntl,shutil,re,resource
# New bounded orchestration of the original Audit producers and original fixture entries.
# No generator, test, source-overlay, Git acquisition or package-install implementation is replaced.
ROOT=pathlib.Path("/mnt/development/projects/worktrees/hanlin-audit-real-git-uid999-3be487f3-01")
SRC=ROOT/"source";EVID=ROOT/"evidence";PHASE="original-audit-producer-fixtures-01"
PHASEDIR=EVID/PHASE;LOGS=PHASEDIR/"commands";RESULT=PHASEDIR/"result.json"
ROOT_DEVICE=2049;ROOT_INODE=5333146;ACQUISITION_GIT="7bd9ab86ca03cba5388217a1c50807240c6be925"
ACTIVATION_GIT="07431e9fd475e4297a160941e6f555f298adaa0d"
ACTIVATION_TEXT=r'''{
  "schema": "hanlin-original-audit-qualified-failed-acquisition-activation.v1",
  "status": "SOURCE_BINDINGS_ONLY_AUDIT_PRODUCERS_AND_FIXTURES_NOT_RUN",
  "repository": "davidpovarsky/hanlin-ai",
  "parentController": {
    "git": "65912608c0a793de53aae03e49930638cf78cb49",
    "bytes": 65575,
    "sha256": "30939bfe7cb698fc27cf61b46281220f4260922a8d124dfa3c1dca81fe5215ac"
  },
  "originalAuditInputs": {
    "git": "363dc912bb98e35d4dc2a4ae3bf308fdb593f298",
    "bytes": 14908,
    "sha256": "7362186cf75dd545fc643d6c171465d56b8ac9b064d4b207e295b92c121063fe"
  },
  "sourceCommit": "be0944851401f384e55a40c723e222f8d82dd298",
  "sourceTree": "8a053bd9007e3c18772fcf39a42633f0e0d8b1e1",
  "rootPath": "/mnt/development/projects/worktrees/hanlin-audit-real-git-uid999-3be487f3-01",
  "root": {
    "dev": 2049,
    "gid": 1003,
    "inode": 5333146,
    "mode": "0o2700",
    "uid": 999
  },
  "evidence": {
    "dev": 2049,
    "gid": 1003,
    "inode": 5333160,
    "mode": "0o2700",
    "uid": 999
  },
  "failedAcquisition": {
    "identity": {
      "git": "7bd9ab86ca03cba5388217a1c50807240c6be925",
      "bytes": 4332084,
      "sha256": "93a091f2dba9a8207c9253fcaf4c7d469376d0d60f99eed02c99491dec39aad4"
    },
    "physical": {
      "allocatedBytes": 4337664,
      "bytes": 4332084,
      "ctime_ns": "1797170096143439768",
      "dev": 2049,
      "gid": 1003,
      "git": "7bd9ab86ca03cba5388217a1c50807240c6be925",
      "inode": 5363932,
      "mode": "0o600",
      "mtime_ns": "1797170096143439768",
      "sha256": "93a091f2dba9a8207c9253fcaf4c7d469376d0d60f99eed02c99491dec39aad4",
      "uid": 999
    },
    "status": "FAILED_OR_INCOMPLETE_REAL_GIT_MATERIALIZATION",
    "errors": [
      "final custody: AssertionError: closed Git log physical identity changed"
    ],
    "provider": {
      "git": "d164c7165176780657d3e4023fe39e1a64c227f1",
      "bytes": 1721,
      "sha256": "777e4e4853cba5073154499a9ce231131477294f2bba8349c5d8ce15c3d57065"
    },
    "terminalBudgetFlagMissing": true,
    "originalFinalStreamCaptures": 11,
    "originalFinalStreamRechecksMissing": 23
  },
  "failedObserver": {
    "commandPath": "/var/lib/sentinelx/uploads/.sentinelx_uploads/script_job_a2814ec4d0374495990c3805c01f563c/shortcuts-git-failure-postflight-6077-3be487f3.py",
    "controller": {
      "bytes": 36827,
      "git": "6077b823cd98ee301f45a7eb7350d48625f7986b",
      "sha256": "318a19a17c6b2bfe3181a9b7438dec5aa2970cb1535943b421f51c988ab90e8b"
    },
    "durationSeconds": 0.93,
    "originalStatusPreserved": true,
    "provider": {
      "bytes": 794,
      "git": "b198841a7a97836167bd258d1395e9c1d3683dea",
      "sha256": "52c94f74a017bbb739cc8feb654c7613bf7431a69f893aede38051e741def8a9"
    },
    "qualificationProduced": false,
    "reportedFailureLine": 211,
    "returncode": 1,
    "sourcePeer": "737f20c49d3a072520d90263b4d39a5c78fbb139",
    "sourceReceipt": "21ec0d5573cfe565ffa2d3ec2672b33326a97103"
  },
  "qualification": {
    "identity": {
      "git": "130da12d02f96705207a490b13caf001994bca59",
      "bytes": 2840177,
      "sha256": "e60cf16adf8c653a2cbae68b0756b290a4e0729a0a893f447289a2671a592b0a"
    },
    "physical": {
      "dev": 2049,
      "inode": 5363986,
      "uid": 999,
      "gid": 1003,
      "mode": "0o600",
      "mtime_ns": "1797172119866873898",
      "ctime_ns": "1797172119866873898",
      "allocatedBytes": 2842624,
      "bytes": 2840177,
      "git": "130da12d02f96705207a490b13caf001994bca59",
      "sha256": "e60cf16adf8c653a2cbae68b0756b290a4e0729a0a893f447289a2671a592b0a"
    },
    "path": "/mnt/development/projects/worktrees/hanlin-audit-real-git-uid999-3be487f3-01/evidence/independent-git-materialization-return-02.json",
    "status": "QUALIFIED_INDEPENDENT_EXACT3103_FULL_INDEX_ALL34_LOGS_AND_RETURN_ORIGINAL_ACQUISITION_REMAINS_FAILED",
    "controller": {
      "git": "32d828b564c177323231fbd480a58e4741b4c2f0",
      "bytes": 42526,
      "sha256": "3b54213073ab40a469e04e67a35b1a033ac6b0e937174fe0a279dc7e26c83b86"
    },
    "sourcePeer": {
      "git": "da45b109f387cde6f91678a225e2a46b3ee34882",
      "bytes": 19253,
      "sha256": "459bc9c82960e8754fea97a1e574ad1ac06c5b741928fd843b958accc3e04362"
    },
    "started": "2026-12-13T14:28:31.614517+00:00",
    "finished": "2026-12-13T14:28:39.757347+00:00",
    "observer": {
      "pgid": 773853,
      "pid": 773853,
      "pythonOptimize": 0,
      "pythonVersion": "3.12.3 (main, Nov 25 2026, 18:13:16) [GCC 13.3.0]",
      "sid": 773853,
      "startTicks": 6145683
    },
    "originalProcessBirths": 26,
    "originalProcessGroups": 18,
    "originalSessions": 18,
    "futureAuditOrFixtureAdmission": false,
    "independentActualPeer": {
      "git": "0b558125df00be6d1ff957c3bbb1f27b8d4f93ed",
      "bytes": 24690,
      "sha256": "28a9266c53a0c77ebb014573968b5b054790194fc59ffa4d1a59e8ca5f8ef244"
    }
  },
  "qualificationProvider": {
    "identity": {
      "git": "b1832f1699472a4096bb0a30645a941f29ad10e7",
      "bytes": 1392,
      "sha256": "4b55e6001ff4d24138f99d4532565cba93b0af473886712d393935eabcd31d56"
    },
    "returncode": 0,
    "durationSeconds": 8.75,
    "commandPath": "/var/lib/sentinelx/uploads/.sentinelx_uploads/script_job_ea20de267088425f99095cd5b3db4775/shortcuts-independent-observer02-32d828-3be487f3.py",
    "ephemeralBytesIndependentlyHashed": false
  },
  "independentReturn": {
    "identity": {
      "git": "61ac9db05c6a8631700707a5b4769004396622b4",
      "bytes": 2940,
      "sha256": "b2c1582178032da6fa72154466d954ca17cdd3ceb997f040b9eecefebae9a08e"
    },
    "status": "OBSERVER02_PROVIDER_TERMINAL_AND_27KNOWN_BIRTHS_19GROUPS_19SESSIONS_ABSENT_TWICE_OWN_LOCK_AVAILABLE",
    "UTC": "2026-12-13T14:30:38.724575+00:00",
    "providerReturncode": 0,
    "processIdentityCount": 27,
    "groups": [
      733898,
      733899,
      733902,
      733906,
      733917,
      733918,
      733954,
      733959,
      733998,
      733999,
      734000,
      734003,
      734592,
      734596,
      734747,
      734783,
      734807,
      734809,
      773853
    ],
    "sessions": [
      733898,
      733899,
      733902,
      733906,
      733917,
      733918,
      733954,
      733959,
      733998,
      733999,
      734000,
      734003,
      734592,
      734596,
      734747,
      734783,
      734807,
      734809,
      773853
    ],
    "returnSamples": [
      {
        "UTC": "2026-12-13T14:30:36.583764+00:00",
        "ownedBirthGroupOrSessionMatches": [],
        "namespaceMatches": [],
        "unresolved": []
      },
      {
        "UTC": "2026-12-13T14:30:36.839195+00:00",
        "ownedBirthGroupOrSessionMatches": [],
        "namespaceMatches": [],
        "unresolved": []
      }
    ],
    "lock": {
      "path": "/mnt/development/projects/worktrees/hanlin-audit-real-git-uid999-3be487f3-01/evidence/materialization.lock",
      "dev": 2049,
      "inode": 5333437,
      "uid": 999,
      "gid": 1003,
      "mode": "0o600",
      "availableWithoutCreation": true
    },
    "ephemeral": {
      "observerCommandPath": "/var/lib/sentinelx/uploads/.sentinelx_uploads/script_job_ea20de267088425f99095cd5b3db4775/shortcuts-independent-observer02-32d828-3be487f3.py",
      "observerCommandPathAbsent": true,
      "priorFailedObserverCommandPathAbsent": true,
      "originalAcquisitionCommandPathUnavailable": true
    },
    "uploadChild": {
      "pid": 774994,
      "startTicks": 6158275,
      "pgid": 774994,
      "sid": 774994
    },
    "uploadReturncode": 0,
    "uploadReturnSamples": [
      {
        "UTC": "2026-12-13T14:30:38.455675+00:00",
        "matches": []
      },
      {
        "UTC": "2026-12-13T14:30:38.708737+00:00",
        "matches": []
      }
    ],
    "originalFailuresRetained": true,
    "productCommandsExecuted": false,
    "retainedFilesFreed": false
  },
  "diagnostic": {
    "git": "ac08b46be5872d094e108e9959564104ee1e8853",
    "bytes": 3454487,
    "sha256": "c396bae223ed125eea817acf62d57740c98c5f390dc504923c3ee653e3972089"
  },
  "freshMetadataBaseline": "Use qualified gitMetadataAfter, requiring whole equality with qualified gitMetadataBefore and stable-field equality with both unchanged failed-acquisition metadata snapshots.",
  "freshFullIndexStreamBaseline": "Use the exact qualified full-stage-zero-index/stdout actual tuple, requiring stable-field equality with its original7bd9 capture; all full index bytes/parse/HEAD/tree/current-local-object checks remain original.",
  "crossTimeAllocationPolicy": {
    "categories": [
      "closed Git streams",
      "Git metadata between failed acquisition and qualified fresh baseline"
    ],
    "onlySeparatedField": "allocatedBytes",
    "everyOtherRecordedFieldExact": true,
    "sourceControlToolsCompilerFullPhysicalEqualityRetained": true,
    "freshWithinPhaseGitMetadataEquality": "Full tuple equality including allocatedBytes"
  },
  "phaseOwnedNEWBytes": 134217728,
  "receiptReserveBytes": 8388608,
  "freshness": "This descriptor binds actual closed records. Original controller rechecks current files/tools/compiler/index/process/resource state; Root alone admits the subsequent operation.",
  "noRetroactiveAcquisitionSuccess": true,
  "noAutomaticAuditAdmission": true
}
'''
INPUTS_GIT="363dc912bb98e35d4dc2a4ae3bf308fdb593f298";ACQUISITION_INPUTS_GIT="0bcebf2004532fc84261d52440bf772b753a2d9e"
AUDIT_INPUTS_TEXT=r'''{
  "schema": "hanlin-original-audit-producer-fixtures-inputs.v1",
  "status": "SOURCE_ONLY_ACTUAL_ACQUISITION_BINDINGS_UNBOUND",
  "repository": "davidpovarsky/hanlin-ai",
  "root": "/mnt/development/projects/worktrees/hanlin-audit-real-git-uid999-3be487f3-01",
  "sourceCommit": "be0944851401f384e55a40c723e222f8d82dd298",
  "sourceTree": "8a053bd9007e3c18772fcf39a42633f0e0d8b1e1",
  "acquisitionInputs": {
    "git": "0bcebf2004532fc84261d52440bf772b753a2d9e",
    "bytes": 736957,
    "sha256": "0858b13992cf66da6d31c56570a1cb1273dc184a7ca241178c744e7fe9df1ccc"
  },
  "sourceJoin": "3e4c532c83067ec1f7359652ef924fb8442dc7d0",
  "instructionJoin": "feb697a3d8fd6fc4ba87a89553cb04acb605364d",
  "sourceTotals": {
    "files": 3103,
    "logicalBytes": 42234097,
    "uniqueBlobs": 3035,
    "swiftFiles": 2971,
    "producerFiles": 3062,
    "producerLogicalBytes": 41616283,
    "originalFixtureExtraFiles": 6,
    "metadataFiles": 15,
    "instructionFiles": 17
  },
  "fullIndexCount": 23272,
  "metadataPaths": [
    ".gitattributes",
    ".gitignore",
    "Packages/HanlinPresentationSDK/Sources/HanlinRichUI/Resources/OpenUI/.gitattributes",
    "Scripts/CI/ChatRegressionValidation/.gitignore",
    "Scripts/ChatRendering/.gitignore",
    "Scripts/OpenUI/.gitignore",
    "Scripts/Runtime/DependencyUpdates/.gitignore",
    "Scripts/Runtime/HostGrammarTools/.gitignore",
    "Scripts/Skills/OpenClaw/.gitignore",
    "Services/HanlinExternalGateway/.gitignore",
    "Tests/ProductSplit/.gitignore",
    "docs/SDK/Validation/provider-summary-count-20261123/.gitattributes",
    "docs/agent-sdk/evidence/foreground-reuse-20261123/.gitattributes",
    "docs/agent-sdk/evidence/paired-native-45260265662/.gitattributes",
    "docs/product-split/.gitattributes"
  ],
  "instructionPaths": [
    ".agents/roles/dana.md",
    ".agents/roles/eitan.md",
    ".agents/roles/maya.md",
    ".agents/roles/noam.md",
    ".agents/roles/roni.md",
    ".agents/roles/tomer.md",
    ".agents/roles/yael.md",
    "AGENTS.md",
    "CLAUDE (2).md",
    "CLAUDE.md",
    "GEMINI.md",
    "PROJECT_AGENT_GUIDANCE.md",
    "PROJECT_BOARD.md",
    "docs/ai-team/ASANA_POLICY.md",
    "docs/ai-team/PROJECT_ASSIGNMENTS.md",
    "docs/ai-team/TEAM.md",
    "docs/continuation-20261117/OWNER_AUTHORIZATION_20261118.md"
  ],
  "outputPreimages": [
    {
      "path": "docs/miniapp-sdk/MANIFEST_REFERENCE.md",
      "mode": "100644",
      "git": "b966fc24fadae8626467d5e533e469452ef450ef",
      "bytes": 150303,
      "sha256": "fd8f35e0f20b0ae59a0d972e42a3b80d1f969f27ad2889f48dd9e3096cfc1018"
    },
    {
      "path": "docs/miniapp-sdk/extension-reachability.json",
      "mode": "100644",
      "git": "88f5c7e67ff9f7e5fee27becd41471d914bdeb15",
      "bytes": 219403,
      "sha256": "a84659d40e16986af5718c17842cb41725b49ab801875e31d004edc057d9b6aa"
    },
    {
      "path": "docs/miniapp-sdk/extension-reachability.md",
      "mode": "100644",
      "git": "01ea7aa0330c4cd10532fa8f0206c90f8b3d7c7a",
      "bytes": 41015,
      "sha256": "afd4b7ad5ff932dc354cd4c2a658ba2a48420551714fd72747de45a12a38c27b"
    },
    {
      "path": "docs/miniapp-sdk/source-inventory.json",
      "mode": "100644",
      "git": "15e55623dcfb59f6b7543bd3673a23bcb0a8a86b",
      "bytes": 603098,
      "sha256": "5b9b4202b4b341e46106279790ec1d3dff374282b34e41d64698d696971cba4e"
    }
  ],
  "originalRecipe": "16f61a978aeaf6d4ddcb51c3159bc7d3969ac957",
  "historicalActualAudit": "4a24f932067f5b39f92b984b5a530d66d82415c8",
  "historicalOuterOperatorBodyHeld": false,
  "commands": [
    {
      "name": "inventory-write",
      "role": "original-producer",
      "argv": [
        "/usr/local/bin/node",
        "/mnt/development/projects/worktrees/hanlin-audit-real-git-uid999-3be487f3-01/source/Scripts/Audit/audit-miniapp-sdk.mjs",
        "--typescript-module",
        "/mnt/development/projects/worktrees/hanlin-share-reachability-pr68-uid999-3be487f3-01/toolchain-typescript6-20261213-01/node_modules/typescript/lib/typescript.js",
        "--write"
      ],
      "seconds": 60,
      "allowedWrites": [
        "docs/miniapp-sdk/source-inventory.json",
        "docs/miniapp-sdk/MANIFEST_REFERENCE.md"
      ]
    },
    {
      "name": "inventory-check",
      "role": "original-producer",
      "argv": [
        "/usr/local/bin/node",
        "/mnt/development/projects/worktrees/hanlin-audit-real-git-uid999-3be487f3-01/source/Scripts/Audit/audit-miniapp-sdk.mjs",
        "--typescript-module",
        "/mnt/development/projects/worktrees/hanlin-share-reachability-pr68-uid999-3be487f3-01/toolchain-typescript6-20261213-01/node_modules/typescript/lib/typescript.js",
        "--check"
      ],
      "seconds": 60,
      "allowedWrites": []
    },
    {
      "name": "reachability-generate",
      "role": "original-producer",
      "argv": [
        "/usr/bin/python3",
        "-B",
        "/mnt/development/projects/worktrees/hanlin-audit-real-git-uid999-3be487f3-01/source/Scripts/Audit/audit_miniapp_reachability.py"
      ],
      "seconds": 60,
      "allowedWrites": [
        "docs/miniapp-sdk/extension-reachability.json",
        "docs/miniapp-sdk/extension-reachability.md"
      ]
    },
    {
      "name": "reachability-check",
      "role": "original-producer",
      "argv": [
        "/usr/bin/python3",
        "-B",
        "/mnt/development/projects/worktrees/hanlin-audit-real-git-uid999-3be487f3-01/source/Scripts/Audit/audit_miniapp_reachability.py",
        "--check"
      ],
      "seconds": 60,
      "allowedWrites": []
    },
    {
      "name": "node-fixtures",
      "role": "original-fixture",
      "argv": [
        "/usr/local/bin/node",
        "--test",
        "Scripts/Audit/Tests/expo-operation-contract.test.mjs",
        "Scripts/Audit/Tests/manifest-contracts.test.mjs",
        "Scripts/Audit/Tests/runtime-version-contract.test.mjs"
      ],
      "seconds": 120,
      "allowedWrites": []
    },
    {
      "name": "python-fixtures",
      "role": "original-fixture",
      "argv": [
        "/usr/bin/python3",
        "-B",
        "Scripts/Audit/Tests/test_native_presentation_reachability.py",
        "-v"
      ],
      "seconds": 120,
      "allowedWrites": []
    }
  ],
  "fixtureOracle": {
    "node": [
      {
        "path": "Scripts/Audit/Tests/expo-operation-contract.test.mjs",
        "git": "9423a69545751e6c29fcb26d309ac5432adfef08",
        "bytes": 14418,
        "sha256": "33f2680eb86fb5cff6bbd2629b2660b734b89a8f1cc17c673833cbadef04b8af",
        "names": [
          "actual Expo grouped cases and explicitly connected external cases cover the typed facade",
          "a delegated prefix cannot hide a missing operation or a disconnected callback",
          "the connected assistant factory is explicit without relaxing other constructor arguments",
          "Shortcuts progress requires its actual validated callback and owned claimed dispatch",
          "unconnected or dead helper validation cannot qualify the Shortcuts operation",
          "external operations retain the actual load, request and callback connection",
          "dead external callback helpers do not replace the connected scoped declarations"
        ]
      },
      {
        "path": "Scripts/Audit/Tests/manifest-contracts.test.mjs",
        "git": "c346a16333365855538563ceb2a7c5ec8e433c2f",
        "bytes": 14447,
        "sha256": "6b6973b45cc646639e23747c96b5de5d18289065e71608313fcdf77ae82bfd6e",
        "names": [
          "all current manifest fields have source authorities and future reader/schema drift is visible",
          "declared action schemas remain mapped to the original canonical reader and fail on field drift"
        ]
      },
      {
        "path": "Scripts/Audit/Tests/runtime-version-contract.test.mjs",
        "git": "418de853342dc1ac37dee5d81c3039b5d329a477",
        "bytes": 14539,
        "sha256": "c22c56e849feaa95cf5c8e01303ef1f0fb3073e228f8340073c87ef6ccc97d13",
        "names": [
          "actual importer and sessions reconcile independent original versions and the bridge baseline",
          "future independent Core iOS and SwiftUI updates reach both generated consumers",
          "stale direct-session runtime and using iOS as the Core ceiling both fail the audit",
          "original dependency drift and public runtime metadata drift remain rejected separately",
          "Native API facade versions follow the resolved graph and reject an actual exported mismatch",
          "Expo UI public runtime metadata follows the installed original runtime across every mirror",
          "Worklets native compiler flags belong to the dynamic core and match the resolved original JS graph",
          "Worklets native compiler definition follows future exact resolver selection without changing other settings"
        ]
      }
    ],
    "nodeDeclaredTests": 17,
    "python": {
      "path": "Scripts/Audit/Tests/test_native_presentation_reachability.py",
      "git": "a9ec089617364746f137eae9092704c239631dd9",
      "bytes": 5735,
      "sha256": "d630a33bf299a7451e848c0474ab2c12cbfbc95efb8e8f1985463d43c4639c16",
      "class": "NativePresentationReachabilityTests",
      "methods": [
        "test_local_results_do_not_inflate_canonical_runtime_or_os_acceptance",
        "test_openui_draft_ack_output_and_schema_records_follow_original_source_boundaries",
        "test_removed_native_intent_or_share_adapter_fails_source_admission"
      ],
      "negativeSubtestCases": 13
    },
    "noSkippedCancelledTodoAllowance": true,
    "actualReporter": "Original default reporter; raw complete logs decide actual counts/names, never forced to TAP",
    "actualOutcome": null,
    "originalFixturesUnchanged": true
  },
  "tools": {
    "node": {
      "bytes": 126816376,
      "gid": 1001,
      "mode": "0o755",
      "name": "node",
      "path": "/usr/local/bin/node",
      "resolved": "/opt/nodejs/bin/node",
      "sha256": "67ca5783febb8bf85736c79fcdd92c8d6d465a0eb2a082672bcdfa76a506751c",
      "uid": 1001,
      "authority": "7ce9a07c3ada415ffcae4bce5a973cb738b051a6",
      "expectedVersion": "v24.22.0\n"
    },
    "python": {
      "bytes": 8025024,
      "ctime_ns": "1796191442105927517",
      "dev": 2049,
      "gid": 0,
      "inode": 4291,
      "mode": "0o755",
      "mtime_ns": "1795630396000000000",
      "path": "/usr/bin/python3",
      "resolved": "/usr/bin/python3.12",
      "sha256": "6aadb2fdb67d93edade833a074619e6be6b060d25ef47b0cebb6f0aa952bd410",
      "uid": 0,
      "authority": "bd07c386e96a32bf42c3cc1dbec85113882f801c",
      "expectedVersion": "Python 3.12.3\n"
    },
    "git": {
      "path": "/usr/bin/git",
      "resolved": "/usr/bin/git",
      "bytes": 4066232,
      "sha256": "2aec6b5c6b431d8d8dee3ef02158dc01547392f57c6255a27c6d77ecacd2308a",
      "authority": "f1e06264423570d8e74ee1cc28fe05c4b0b6ed5c",
      "expectedVersion": "git version 2.43.0\n"
    }
  },
  "compiler": {
    "root": "/mnt/development/projects/worktrees/hanlin-share-reachability-pr68-uid999-3be487f3-01/toolchain-typescript6-20261213-01",
    "entry": "/mnt/development/projects/worktrees/hanlin-share-reachability-pr68-uid999-3be487f3-01/toolchain-typescript6-20261213-01/node_modules/typescript/lib/typescript.js",
    "entryGit": "5128c03b4d33cd8005b7e10f5a1d2fc6787553be",
    "entryBytes": 45,
    "entrySHA256": "d3f3cd2b04b7f466f4484df921b744223f7bd1f3e353ec9110bdf52695b983d5",
    "package": "@typescript/typescript6",
    "packageVersion": "6.0.2",
    "realCompiler": "@typescript/old",
    "realVersion": "6.0.3",
    "original": {
      "path": "/mnt/development/projects/worktrees/hanlin-ts-native-results-uid999-3be487f3-01/evidence/COMPILER-TUPLE-CLOSURE.json",
      "git": "8ec4f8f2ba9cdf9e9cca4fbff9f2b945c84350da",
      "bytes": 42526,
      "sha256": "96f16cb8db0d6c6c73b90f13c5edd0a750fffe2195f9cfc2baf9778d197d27ff"
    },
    "supplement": {
      "path": "/mnt/development/projects/worktrees/hanlin-ts-native-results-uid999-3be487f3-01/evidence/COMPILER-NAMESPACE-SUPPLEMENT-02.json",
      "git": "341abd2377ba24db04c6417a3677441cc7083595",
      "bytes": 8713,
      "sha256": "0c8b1155134a483a2828ae0d1936071086c43a589b6e4eecd2a5cf5645befcbe"
    },
    "originalFileCount": 151,
    "originalDirectoryCount": 20,
    "originalSymlinkCount": 3,
    "supplementFileCount": 8,
    "supplementDirectoryCount": 18,
    "wholeNamespaceMembers": 199,
    "noInstall": true
  },
  "environment": {
    "GIT_ALLOW_PROTOCOL": "",
    "GIT_ATTR_NOSYSTEM": "1",
    "GIT_OPTIONAL_LOCKS": "0",
    "GIT_TERMINAL_PROMPT": "0",
    "TMPDIR": "ROOT/tmp",
    "PYTHONDONTWRITEBYTECODE": "1",
    "PYTHONUTF8": "1"
  },
  "environmentRefusals": [
    "GIT_DIR",
    "GIT_WORK_TREE",
    "GIT_INDEX_FILE",
    "GIT_CONFIG",
    "GIT_CONFIG_COUNT",
    "GIT_CONFIG_GLOBAL",
    "GIT_CONFIG_SYSTEM",
    "GIT_EXEC_PATH",
    "GIT_TEMPLATE_DIR",
    "GIT_CONFIG_PARAMETERS",
    "GIT_COMMON_DIR",
    "GIT_OBJECT_DIRECTORY",
    "GIT_ALTERNATE_OBJECT_DIRECTORIES",
    "GIT_NAMESPACE",
    "GIT_REPLACE_REF_BASE",
    "GIT_CEILING_DIRECTORIES",
    "GIT_DISCOVERY_ACROSS_FILESYSTEM",
    "PYTHONPATH",
    "PYTHONOPTIMIZE",
    "PYTHONHOME",
    "PYTHONSTARTUP",
    "NODE_OPTIONS",
    "NODE_PATH",
    "NODE_COMPILE_CACHE",
    "HANLIN_AUTHORING_TYPESCRIPT"
  ],
  "bounds": {
    "proposedControllerAndFamilyRAMBytes": 536870912,
    "proposedIncrementalOwnedNEWBytes": 134217728,
    "entryAvailableRAMFloorBytes": 1073741824,
    "remainingDiskMarginBytes": 1073741824,
    "originalProducerOuterSecondsEach": 60,
    "originalFixtureOuterSecondsEach": 120,
    "readOnlyGitSeconds": 20,
    "versionProbeSeconds": 5,
    "checkedWholeSeconds": 600,
    "providerSeconds": 660,
    "closureReserveSeconds": 15,
    "diagnosticStdoutStderrCapEachBytes": 4194304,
    "fullTreeIndexObjectStdoutCapBytes": 8388608,
    "outputFileCapBytes": 16777216,
    "receiptReserveAndCapBytes": 8388608,
    "sampledNotHardQuota": true,
    "internalProducerOrFixtureTimeoutAdded": false,
    "oneRunNoRetry": true
  },
  "sourceAndAcceptanceBoundaries": [
    "Exactly four original output paths may change; every other selected identity and all real Git metadata/index remain exact.",
    "Full actual real HEAD and 23272-entry stage-zero index; all2971 tracked Swift paths already local and selected, including publisher evidence Swift.",
    "No source overlays, npm install, native/Swift/Apple execution, old-root mutation, network acquisition or configuration repair.",
    "Current instruction adoption and Main/SQC source acceptance remain independent.",
    "Compiler namespace authority is original151/20/3 plus pinned current-observed26 supplement, not subset membership or historical equality for extras.",
    "Parent controller return requires Root independent later observation; successful raw child exits are not an inferred fixture/native PASS."
  ]
}
'''
GIT=pathlib.Path("/usr/bin/git")
RAM=536870912;NEW=134217728;ENTRY_RAM=1073741824;DISK_MARGIN=1073741824
WHOLE_SECONDS=600;DIAGNOSTIC_LIMIT=4194304;INDEX_LIMIT=8388608;OUTPUT_LIMIT=16777216;RECEIPT_RESERVE=8388608
COMPILER_RECEIPT_GIT="8ec4f8f2ba9cdf9e9cca4fbff9f2b945c84350da"
COMPILER_SUPPLEMENT_GIT="341abd2377ba24db04c6417a3677441cc7083595";COMPILER_SUPPLEMENT_BYTES=8713;COMPILER_SUPPLEMENT_SHA256="0c8b1155134a483a2828ae0d1936071086c43a589b6e4eecd2a5cf5645befcbe"
if sys.flags.optimize!=0:raise SystemExit("NORMAL_NONOPTIMIZED_PYTHON_REQUIRED")
def now():return datetime.datetime.now(datetime.timezone.utc).isoformat()
def digest(b):return {"bytes":len(b),"git":hashlib.sha1(b"blob "+str(len(b)).encode()+bytes([0])+b).hexdigest(),"sha256":hashlib.sha256(b).hexdigest()}
def filehash(p):
 h=hashlib.sha256()
 with p.open("rb") as f:
  for chunk in iter(lambda:f.read(1048576),b""):h.update(chunk)
 return h.hexdigest()
def bounded_identity(p,maximum_bytes):
 try:
  s=p.lstat()
  if not stat.S_ISREG(s.st_mode) or p.is_symlink() or s.st_size>maximum_bytes:
   return {"capture":"NONREGULAR_SYMLINK_OR_OVERSIZED_RETAINED","bytes":s.st_size,"mode":oct(stat.S_IMODE(s.st_mode)),"uid":s.st_uid,"mtime_ns":str(s.st_mtime_ns),"ctime_ns":str(s.st_ctime_ns)}
  def stable_tuple(x):return (x.st_dev,x.st_ino,x.st_uid,x.st_gid,x.st_mode,x.st_size,x.st_mtime_ns,x.st_ctime_ns,x.st_blocks)
  fd=os.open(p,os.O_RDONLY|os.O_NOFOLLOW)
  with os.fdopen(fd,"rb") as f:
   opened=os.fstat(f.fileno())
   if stable_tuple(opened)!=stable_tuple(s):return {"capture":"CHANGED_BEFORE_OPEN_RETAINED"}
   b=f.read(maximum_bytes+1);after_fd=os.fstat(f.fileno())
  after_path=p.lstat()
  if len(b)>maximum_bytes or len(b)!=s.st_size or stable_tuple(s)!=stable_tuple(after_fd) or stable_tuple(s)!=stable_tuple(after_path):
   return {"capture":"CHANGED_DURING_BOUNDED_READ_OR_OVERSIZED_RETAINED","beforeBytes":s.st_size,"afterBytes":after_path.st_size,"capturedBytes":len(b)}
  return {"dev":s.st_dev,"inode":s.st_ino,"uid":s.st_uid,"gid":s.st_gid,"mode":oct(stat.S_IMODE(s.st_mode)),"mtime_ns":str(s.st_mtime_ns),"ctime_ns":str(s.st_ctime_ns),"allocatedBytes":s.st_blocks*512,**digest(b)}
 except (OSError,AssertionError) as exc:return {"capture":"UNAVAILABLE","error":type(exc).__name__+": "+str(exc)}
def create(p,b):
 fd=os.open(p,os.O_WRONLY|os.O_CREAT|os.O_EXCL|os.O_NOFOLLOW,0o600)
 with os.fdopen(fd,"wb") as f:f.write(b);f.flush();os.fsync(f.fileno())
def allocated(root):
 total=0;seen=set()
 for parent,dirs,files in os.walk(root,followlinks=False):
  for name in [".",*dirs,*files]:
   p=pathlib.Path(parent) if name=="." else pathlib.Path(parent)/name
   try:s=p.lstat()
   except FileNotFoundError:continue
   key=(s.st_dev,s.st_ino)
   if key not in seen:total+=s.st_blocks*512;seen.add(key)
 return total
def procrows():
 out={}
 for p in pathlib.Path("/proc").iterdir():
  if not p.name.isdigit():continue
  try:
   if p.stat().st_uid!=999:continue
   text=(p/"stat").read_text();right=text.rfind(")");a=text[right+2:].split()
   pid=int(p.name);out[pid]={"pid":pid,"state":a[0],"ppid":int(a[1]),"pgid":int(a[2]),"sid":int(a[3]),"startTicks":int(a[19]),"rssBytes":int(a[21])*os.sysconf("SC_PAGE_SIZE")}
  except (FileNotFoundError,ProcessLookupError,PermissionError,ValueError,IndexError):continue
 return out
OWN=os.getpid();known={}
def family():
 rows=procrows();ids={OWN}
 changed=True
 while changed:
  changed=False
  for pid,x in rows.items():
   if x["ppid"] in ids and pid not in ids:ids.add(pid);changed=True
 for pid,x in rows.items():
  if (pid,x["startTicks"]) in known:ids.add(pid)
 current=[rows[pid] for pid in ids if pid!=OWN and pid in rows]
 for x in current:known[(x["pid"],x["startTicks"])]=x.copy()
 return current
def reap_adopted(main_pid):
 for x in family():
  if x["ppid"]==OWN and x["pid"]!=main_pid and x["state"]=="Z":
   try:os.waitpid(x["pid"],os.WNOHANG)
   except (ChildProcessError,ProcessLookupError):pass
def signal_owned(sig):
 rows=procrows()
 for x in family():
  current=rows.get(x["pid"])
  if current and current["startTicks"]==x["startTicks"] and current["pid"]!=OWN:
   try:os.kill(current["pid"],sig)
   except ProcessLookupError:pass
def process_memory():
 return int(next(x.split()[1] for x in pathlib.Path("/proc/self/status").read_text().splitlines() if x.startswith("VmRSS:")))*1024
def owned_directory(path):
 assert path.is_dir() and not path.is_symlink() and path.resolve()==path and path.lstat().st_uid==999
def closed_log(path,limit,closed):
 if not path.exists():return {"path":str(path),"capture":"MISSING"}
 if not closed:return {"path":str(path),"capture":"RETAINED_WITHOUT_FULL_CAPTURE","bytes":path.lstat().st_size}
 value=bounded_identity(path,limit)
 return {"path":str(path),"capture":"COMPLETE_STABLE" if "capture" not in value else value["capture"],**value}
def safe_relative(value,pattern=False):
 p=pathlib.PurePosixPath(value)
 assert value and not p.is_absolute() and p.as_posix()==value and all(x not in ("",".","..",".git") for x in p.parts)
 assert "\x00" not in value
 if pattern:
  assert not any(ord(c)<32 or ord(c)==127 for c in value)
  assert not any(c in value for c in "\\*?[]") and not value.endswith(" "),"unreviewed sparse-pattern metacharacter"
 return value
def parse_index(raw):
 assert raw and raw.endswith(b"\0"),"full index requires natural complete NUL stream"
 result={}
 for line in raw[:-1].split(b"\0"):
  header,path=line.split(b"\t",1);mode,oid,stage=header.split(b" ")
  name=path.decode("utf-8");safe_relative(name)
  m=mode.decode("ascii");g=oid.decode("ascii")
  assert stage==b"0" and m in ("100644","100755","120000","160000") and not name.endswith("/") and re.fullmatch("[0-9a-f]{40}",g)
  assert name not in result;result[name]={"mode":m,"git":g}
 return result
def source_inventory():
 rows=[]
 for parent,dirs,files in os.walk(SRC,followlinks=False):
  if pathlib.Path(parent)==SRC:
   assert ".git" in dirs and ".git" not in files
   dirs.remove(".git")
  for name in sorted(dirs+files):
   assert len(rows)<10000,"bounded selected-source inventory exceeded"
   p=pathlib.Path(parent)/name;s=p.lstat()
   assert not stat.S_ISLNK(s.st_mode) and s.st_uid==999
   kind="directory" if stat.S_ISDIR(s.st_mode) else "file" if stat.S_ISREG(s.st_mode) else "other"
   assert kind!="other" and (kind!="file" or s.st_nlink==1)
   rows.append({"path":p.relative_to(SRC).as_posix(),"kind":kind,"uid":s.st_uid,"mode":oct(stat.S_IMODE(s.st_mode))})
 return sorted(rows,key=lambda x:x["path"])
def own_git_directory():
 owned_directory(SRC);owned_directory(SRC/".git")
 assert (SRC/".git").resolve()==SRC/".git","external Git directory forbidden"
 for rel in ("objects/info/alternates","objects/info/http-alternates","info/attributes","refs/replace","index.lock"):
  assert not os.path.lexists(SRC/".git"/rel),"unexpected fresh Git alternate, attribute, replace or index-lock path: "+rel
 assert not os.path.lexists(SRC/".git"/"commondir"),"shared Git common directory forbidden"
def git_metadata_observation():
 own_git_directory();result={}
 for rel in ("HEAD","index","config","config.worktree","info/sparse-checkout","shallow"):
  file=SRC/".git"/rel
  if os.path.lexists(file):
   identity=bounded_identity(file,INDEX_LIMIT);assert "capture" not in identity and identity["uid"]==999
   result[rel]=identity
 assert "HEAD" in result and "index" in result and "config" in result and "info/sparse-checkout" in result and "shallow" in result
 assert (SRC/".git"/"HEAD").read_bytes()==(inputs["sourceCommit"]+"\n").encode(),"HEAD is not the actual detached bound commit"
 assert (SRC/".git"/"shallow").read_bytes()==(inputs["sourceCommit"]+"\n").encode(),"unexpected shallow boundary"
 return result
def read_owned_payload(path,maximum_bytes,expected=None,physical=None):
 s=path.lstat()
 assert stat.S_ISREG(s.st_mode) and not path.is_symlink() and s.st_uid==999 and s.st_nlink==1 and s.st_size<=maximum_bytes
 def same(x):return (x.st_dev,x.st_ino,x.st_uid,x.st_gid,x.st_mode,x.st_size,x.st_mtime_ns,x.st_ctime_ns,x.st_blocks,x.st_nlink)
 fd=os.open(path,os.O_RDONLY|os.O_NOFOLLOW)
 with os.fdopen(fd,"rb") as f:
  assert same(os.fstat(f.fileno()))==same(s),"retained payload changed before open"
  body=f.read(maximum_bytes+1);after_fd=os.fstat(f.fileno())
 assert len(body)==s.st_size and len(body)<=maximum_bytes and same(after_fd)==same(s) and same(path.lstat())==same(s),"retained payload changed during read"
 actual={"dev":s.st_dev,"inode":s.st_ino,"uid":s.st_uid,"gid":s.st_gid,"mode":oct(stat.S_IMODE(s.st_mode)),"mtime_ns":str(s.st_mtime_ns),"ctime_ns":str(s.st_ctime_ns),"allocatedBytes":s.st_blocks*512,**digest(body)}
 if expected is not None:assert {k:actual[k] for k in ("bytes","git","sha256")}=={k:expected[k] for k in ("bytes","git","sha256")},"retained payload whole-body mismatch"
 if physical is not None:assert actual==physical,"retained payload physical identity changed"
 return body,actual
def directory_identity(path):
 s=path.lstat();assert stat.S_ISDIR(s.st_mode) and not path.is_symlink() and path.resolve()==path and s.st_uid==999
 return {"dev":s.st_dev,"inode":s.st_ino,"uid":s.st_uid,"gid":s.st_gid,"mode":oct(stat.S_IMODE(s.st_mode))}
def compiler_observation():
 base=pathlib.Path(compiler["root"]);assert base.resolve()==base and base.is_dir() and not base.is_symlink()
 def row(p,rel):
  s=p.lstat()
  return [rel,oct(stat.S_IMODE(s.st_mode)),s.st_uid,s.st_gid,s.st_dev,s.st_ino,s.st_nlink,s.st_size,s.st_blocks,s.st_mtime_ns,s.st_ctime_ns]
 files=[];directories=[];links=[]
 expected_members=compiler_original_members|compiler_supplement_members
 found=set()
 for parent,dirs,names in os.walk(base,followlinks=False):
  for name in dirs+names:
   rel=(pathlib.Path(parent)/name).relative_to(base).as_posix();found.add(rel)
   assert len(found)<=512,"compiler membership exceeds bounded observation"
 assert found==expected_members,"original compiler namespace membership changed"
 for expected in compiler["directories"]:
  p=base/expected[0];assert p.is_dir() and not p.is_symlink()
  actual=row(p,expected[0]);assert actual==expected,"original compiler directory tuple changed: "+expected[0]
  directories.append(actual)
 for expected in compiler["symlinks"]:
  p=base/expected["path"];assert p.is_symlink()
  actual={"path":expected["path"],"target":os.readlink(p),"tuple":row(p,expected["path"])}
  assert actual==expected,"original compiler link changed: "+expected["path"];links.append(actual)
 for expected in compiler["fileRows"]:
  p=base/expected[0];first=row(p,expected[0]);assert first==expected[:11],"original compiler file tuple changed: "+expected[0]
  value=bounded_identity(p,expected[7]);assert "capture" not in value,"original compiler stable read refused: "+expected[0]
  actual=first+[value["git"],value["sha256"]]
  assert row(p,expected[0])==first and actual==expected,"original compiler file bytes/tuple changed: "+expected[0]
  files.append(actual)
 supplementary_files=[];supplementary_directories=[]
 for expected in compiler_supplement["directories"]:
  p=base/expected[0];assert p.is_dir() and not p.is_symlink()
  actual=row(p,expected[0]);assert actual==expected,"supplementary compiler directory tuple changed: "+expected[0]
  supplementary_directories.append(actual)
 for expected in compiler_supplement["fileRows"]:
  p=base/expected[0];first=row(p,expected[0]);assert first==expected[:11],"supplementary compiler file tuple changed: "+expected[0]
  value=bounded_identity(p,expected[7]);assert "capture" not in value,"supplementary compiler stable read refused: "+expected[0]
  actual=first+[value["git"],value["sha256"]]
  assert row(p,expected[0])==first and actual==expected,"supplementary compiler file bytes/tuple changed: "+expected[0]
  supplementary_files.append(actual)
 final_found=set()
 for parent,dirs,names in os.walk(base,followlinks=False):
  for name in dirs+names:
   rel=(pathlib.Path(parent)/name).relative_to(base).as_posix();final_found.add(rel)
   assert len(final_found)<=512,"compiler membership exceeds bounded observation"
 assert final_found==expected_members,"qualified compiler namespace membership changed during observation"
 assert bounded_identity(supplement_path,COMPILER_SUPPLEMENT_BYTES)==supplement_identity,"pinned compiler supplement changed"
 return {"fileRows":files,"directories":directories,"symlinks":links,"namespaceSupplement":{"authority":digest(supplement_raw),"physicalAuthority":supplement_identity,"fileRows":supplementary_files,"directories":supplementary_directories,"symlinks":[],"wholeMembers":len(expected_members),"wholeMembershipBeforeAfterExact":True},"atimeExcluded":True,"moduleExecutedByObserver":False}
def tool_observation():
 rows=[]
 for x in tools["executables"]:
  p=pathlib.Path(x["path"]);rp=p.resolve()
  assert str(rp)==x["resolved"]
  s=rp.stat();assert stat.S_ISREG(s.st_mode) and s.st_size==x["bytes"]
  sha=filehash(rp);e=rp.stat()
  a=(s.st_dev,s.st_ino,s.st_uid,s.st_gid,s.st_mode,s.st_size,s.st_mtime_ns,s.st_ctime_ns)
  b=(e.st_dev,e.st_ino,e.st_uid,e.st_gid,e.st_mode,e.st_size,e.st_mtime_ns,e.st_ctime_ns)
  assert a==b and str(p.resolve())==str(rp) and sha==x["sha256"]
  rows.append({"path":x["path"],"resolved":str(rp),"dev":s.st_dev,"inode":s.st_ino,"uid":s.st_uid,"gid":s.st_gid,"mode":oct(stat.S_IMODE(s.st_mode)),"bytes":s.st_size,"mtime_ns":str(s.st_mtime_ns),"ctime_ns":str(s.st_ctime_ns),"sha256":sha})
 return rows
def receipt_parent_is_owned():
 try:
  if not phase_created:return False
  for path,key in ((ROOT,"rootIdentity"),(EVID,"evidenceIdentity"),(PHASEDIR,"phaseDirectoryIdentity"),(LOGS,"logDirectoryIdentity")):
   value=r.get(key)
   if value is None:return False
   if directory_identity(path)!=value:return False
  return True
 except (OSError,AssertionError):return False
def checkpoint(stage):
 assert receipt_parent_is_owned(),"owned phase namespace identity changed"
 elapsed=time.monotonic()-wall_start;used=allocated(ROOT);free=shutil.disk_usage(ROOT).free
 rss=process_memory()+sum(x["rssBytes"] for x in family())
 r["maximumObservedAllocatedBytes"]=max(r["maximumObservedAllocatedBytes"],used)
 r["maxSampledControllerAndFamilyRSSBytes"]=max(r["maxSampledControllerAndFamilyRSSBytes"],rss)
 r["resourceCheckpoints"].append({"at":now(),"stage":stage,"elapsedSeconds":elapsed,"allocatedBytes":used,"incrementalBytes":used-start_alloc,"freeBytes":free,"controllerAndFamilyRSSBytes":rss})
 if elapsed>WHOLE_SECONDS-15:raise TimeoutError("checked600s Audit closure reserve reached")
 if used-start_alloc+RECEIPT_RESERVE>NEW:raise RuntimeError("incremental owned allocation plus8MiB receipt reserve exceeds128MiB")
 if free<DISK_MARGIN+RECEIPT_RESERVE:raise RuntimeError("remaining1GiB disk margin plus receipt reserve unavailable")
 if rss>RAM:raise RuntimeError("sampled controller and family RSS exceeds512MiB")
def run_command(label,argv,seconds,role="read-only-qualification",stdout_limit=DIAGNOSTIC_LIMIT):
 global proc,current
 proc=None
 checkpoint("before-"+label);assert not family(),"owned descendant remains before command"
 assert tool_observation()==tools_before,"qualified Node/Python/Git identities changed"
 assert shutil.which("git",path=env["PATH"])==str(GIT),"original Git PATH resolution changed"
 outpath=LOGS/(label+".stdout");errpath=LOGS/(label+".stderr")
 command_env=env.copy()
 current={"label":label,"argv":argv,"cwd":str(SRC),"secondsLimit":seconds,"role":role,"networkAllowed":False,"tracePacket":False,"stdoutLimitBytes":stdout_limit,"stderrLimitBytes":DIAGNOSTIC_LIMIT,"started":now(),"returncode":None,"status":"IN_PROGRESS"}
 r["commands"].append(current)
 try:
  outfd=os.open(outpath,os.O_CREAT|os.O_EXCL|os.O_WRONLY|os.O_NOFOLLOW,0o600)
  errfd=os.open(errpath,os.O_CREAT|os.O_EXCL|os.O_WRONLY|os.O_NOFOLLOW,0o600)
  start=time.monotonic()
  with os.fdopen(outfd,"wb",buffering=0) as out,os.fdopen(errfd,"wb",buffering=0) as err:
   proc=subprocess.Popen(current["argv"],cwd=SRC,env=command_env,stdin=subprocess.DEVNULL,stdout=out,stderr=err,start_new_session=True)
   current["directPID"]=proc.pid;last_checkpoint=0
   if role in ("original-producer","original-fixture"):r["originalSixCommandCount"]+=1
   while True:
    members=family();elapsed=time.monotonic()-start
    if current.get("directIdentity") is None:
     current["directIdentity"]=next((x.copy() for x in members if x["pid"]==proc.pid),None)
     if current["directIdentity"] is None:raise RuntimeError("direct command birth identity unavailable")
    if outpath.stat().st_size>stdout_limit or errpath.stat().st_size>DIAGNOSTIC_LIMIT:raise RuntimeError(label+" complete capture cap exceeded")
    if elapsed>seconds:raise TimeoutError(label+" command deadline reached")
    if time.monotonic()-wall_start>WHOLE_SECONDS-15:raise TimeoutError("checked600s Audit closure reserve reached")
    if elapsed-last_checkpoint>=2 or last_checkpoint==0:checkpoint(label);last_checkpoint=elapsed
    rc=proc.poll();reap_adopted(proc.pid)
    if rc is not None:current["returncode"]=rc;break
    time.sleep(.2)
   drain_end=min(wall_start+WHOLE_SECONDS-12,time.monotonic()+5)
   while time.monotonic()<drain_end:
    reap_adopted(proc.pid)
    if not family():break
    time.sleep(.2)
   samples=[]
   for _ in range(2):
    reap_adopted(proc.pid);members=family();samples.append({"at":now(),"members":members});time.sleep(.2)
   current["returnSamples"]=samples
   if any(x["members"] for x in samples) or family():raise RuntimeError(label+" returned with remaining owned descendants")
  current["stdout"]=closed_log(outpath,stdout_limit,True);current["stderr"]=closed_log(errpath,DIAGNOSTIC_LIMIT,True)
  assert current["stdout"]["capture"]==current["stderr"]["capture"]=="COMPLETE_STABLE","original command capture incomplete"
  assert current["returncode"]==0,label+" returned nonzero"
  stdout=outpath.read_bytes();stderr=errpath.read_bytes()
  assert digest(stdout)=={k:current["stdout"][k] for k in ("bytes","git","sha256")}
  assert digest(stderr)=={k:current["stderr"][k] for k in ("bytes","git","sha256")}
  assert bounded_identity(outpath,stdout_limit)=={k:v for k,v in current["stdout"].items() if k not in ("path","capture")},"stdout identity changed during full read"
  assert bounded_identity(errpath,DIAGNOSTIC_LIMIT)=={k:v for k,v in current["stderr"].items() if k not in ("path","capture")},"stderr identity changed during full read"
  current["status"]="RETURNED_ZERO_COMPLETE_LOGS_OWNED_FAMILY_ABSENT";current["finished"]=now();current["elapsedSeconds"]=time.monotonic()-start
  checkpoint("after-"+label)
  return stdout,stderr
 finally:
  if current is not None:current["captureAttemptEnded"]=now()
def capture_source():
 found={}
 for number,row in enumerate(selected):
  p=SRC/row["path"]
  for parent in [p.parent,*p.parent.parents]:
   if parent==ROOT:break
   owned_directory(parent)
  maximum=OUTPUT_LIMIT if row["path"] in allowed_changes else row["bytes"]
  actual=bounded_identity(p,maximum);r["latestSelectedSourceRead"]={"path":row["path"],"actual":actual}
  assert "capture" not in actual and actual["uid"]==999 and p.lstat().st_nlink==1,"selected source physical read failed: "+row["path"]
  mode="100755" if stat.S_IMODE(p.lstat().st_mode)&0o111 else "100644"
  assert mode==row["mode"],"selected executable-bit/Git mode mismatch"
  if row["path"] not in allowed_changes:
   assert actual==before[row["path"]],"immutable selected source tuple/body changed: "+row["path"]
  else:
   assert all(actual[k]==before[row["path"]][k] for k in ("dev","uid","gid","mode")),"original output ownership or mode changed: "+row["path"]
  found[row["path"]]=actual
  if number%128==0:checkpoint("source-identity-"+str(number))
 return found
def verify_boundary(label,permitted,reference):
 observed=capture_source()
 assert set(observed)==set(reference)==set(before)
 for path in observed:
  if path not in permitted:assert observed[path]==reference[path],label+": unexpected source/output tuple change: "+path
 namespace=source_inventory()
 assert namespace==source_members_before,label+": source namespace or modes changed"
 metadata=git_metadata_observation()
 assert metadata==metadata_before,label+": original real Git metadata/index changed"
 r["sourceCheckpoints"].append({"at":now(),"label":label,"completeSourceCount":len(observed),"immutableSourceCount":len(before)-len(allowed_changes),"completeSourceRecord":digest((json.dumps(observed,sort_keys=True,separators=(",",":"))+"\n").encode()),"sourceNamespacePreserved":True,"realGitMetadataPreserved":True,"permittedWrites":sorted(permitted),"outputs":{p:observed[p] for p in sorted(allowed_changes)}})
 checkpoint("boundary-"+label)
 return observed
def generated_output_join(with_reachability):
 raw,identity=read_owned_payload(SRC/"docs/miniapp-sdk/source-inventory.json",OUTPUT_LIMIT,physical=latest["docs/miniapp-sdk/source-inventory.json"])
 inventory=json.loads(raw)
 assert inventory["sourceCommit"]==inputs["sourceCommit"] and inventory["uncommittedSourcePaths"]==[]
 expected_sources=[{"path":x["path"],"sha256":x["sha256"]} for x in selected if "source-inventory-105" in x["roles"]]
 assert len(expected_sources)==105 and inventory["sources"]==expected_sources,"original inventory did not read the exact current105 sources"
 assert inventory["auditParser"]["package"]=="@typescript/typescript6" and inventory["auditParser"]["version"]=="6.0.2" and inventory["auditParser"]["reportedCompilerVersion"]=="6.0.3" and inventory["auditParser"]["sha256"]==audit["compiler"]["entrySHA256"]
 value={"inventory":digest(raw),"sourceCommit":inventory["sourceCommit"],"all105CurrentSourceHashes":True,"uncommittedSourcePaths":[],"auditParser":inventory["auditParser"],"nativeAcceptance":"NOT_RUN"}
 if with_reachability:
  raw,identity=read_owned_payload(SRC/"docs/miniapp-sdk/extension-reachability.json",OUTPUT_LIMIT,physical=latest["docs/miniapp-sdk/extension-reachability.json"])
  reachability=json.loads(raw)
  assert reachability["sourceCommit"]==inputs["sourceCommit"] and reachability["uncommittedSourcePaths"]==[] and reachability["sdkSources"]==inventory["sources"]
  assert len(reachability["matrix"])==100 and len({(x["surface"],x["engine"],x["runtime"]) for x in reachability["matrix"]})==100
  assert all(x["realSurfaceE2E"] is False and x["onDeviceProof"] is None for x in reachability["matrix"])
  for x in reachability["sourceRefs"].values():
   assert x["file"] in latest and x["sha256"]==latest[x["file"]]["sha256"],"generated source-ref bytes differ from exact selected source"
  value.update({"reachability":digest(raw),"matrixCells":100,"sourceRefCount":len(reachability["sourceRefs"]),"allCurrentSourceRefs":True,"physicalAndE2EAcceptance":"NOT_RUN"})
 return value
preflight_entry={"schema":"hanlin-original-audit-producer-preflight.v1","at":now(),"phase":PHASE,"root":str(ROOT),"status":"PREFLIGHT_ENTERED_NOT_QUALIFIED","controller":procrows().get(OWN),"uid":os.getuid(),"euid":os.geteuid(),"pythonVersion":sys.version,"pythonOptimize":sys.flags.optimize,"originalCommandsStarted":0}
print(json.dumps(preflight_entry,ensure_ascii=False),flush=True)
assert preflight_entry["controller"] is not None,"early controller identity unavailable"
if ROOT_DEVICE is None or ROOT_INODE is None or ACQUISITION_GIT is None:raise SystemExit("ACTUAL_REAL_GIT_ACQUISITION_ROOT_BINDINGS_REQUIRED")
assert type(ROOT_DEVICE) is int and type(ROOT_INODE) is int and re.fullmatch("[0-9a-f]{40}",ACQUISITION_GIT)
audit_raw=AUDIT_INPUTS_TEXT.encode();assert digest(audit_raw)["git"]==INPUTS_GIT
audit=json.loads(audit_raw);assert audit["schema"]=="hanlin-original-audit-producer-fixtures-inputs.v1"
assert audit["sourceCommit"]=="be0944851401f384e55a40c723e222f8d82dd298" and audit["sourceTree"]=="8a053bd9007e3c18772fcf39a42633f0e0d8b1e1" and audit["root"]==str(ROOT)
assert audit["bounds"]["checkedWholeSeconds"]==600 and audit["bounds"]["providerSeconds"]==660
assert audit["bounds"]["proposedControllerAndFamilyRAMBytes"]==RAM and audit["bounds"]["proposedIncrementalOwnedNEWBytes"]==NEW and audit["bounds"]["entryAvailableRAMFloorBytes"]==ENTRY_RAM and audit["bounds"]["remainingDiskMarginBytes"]==DISK_MARGIN
assert [x["seconds"] for x in audit["commands"]]==[60,60,60,60,120,120]
assert audit["fixtureOracle"]["nodeDeclaredTests"]==17 and len(audit["fixtureOracle"]["python"]["methods"])==3 and audit["fixtureOracle"]["python"]["negativeSubtestCases"]==13
activation_raw=ACTIVATION_TEXT.encode();assert digest(activation_raw)["git"]==ACTIVATION_GIT
activation=json.loads(activation_raw);assert activation["schema"]=="hanlin-original-audit-qualified-failed-acquisition-activation.v1"
assert activation["parentController"]["git"]=="65912608c0a793de53aae03e49930638cf78cb49" and activation["originalAuditInputs"]["git"]==INPUTS_GIT
assert activation["sourceCommit"]==audit["sourceCommit"] and activation["sourceTree"]==audit["sourceTree"] and activation["rootPath"]==str(ROOT)
assert (activation["root"]["dev"],activation["root"]["inode"])==(ROOT_DEVICE,ROOT_INODE)
assert activation["failedAcquisition"]["identity"]["git"]==ACQUISITION_GIT
assert activation["qualification"]["identity"]=={k:activation["qualification"]["physical"][k] for k in ("bytes","git","sha256")}
assert activation["qualificationProvider"]["returncode"]==activation["independentReturn"]["providerReturncode"]==0
assert activation["independentReturn"]["processIdentityCount"]==27 and len(activation["independentReturn"]["groups"])==len(activation["independentReturn"]["sessions"])==19
assert len(activation["independentReturn"]["returnSamples"])==2 and all(not x["ownedBirthGroupOrSessionMatches"] and not x["namespaceMatches"] and not x["unresolved"] for x in activation["independentReturn"]["returnSamples"])
assert activation["independentReturn"]["originalFailuresRetained"] and activation["independentReturn"]["lock"]["availableWithoutCreation"] and activation["independentReturn"]["productCommandsExecuted"] is False and activation["independentReturn"]["retainedFilesFreed"] is False
assert activation["phaseOwnedNEWBytes"]==NEW and activation["receiptReserveBytes"]==RECEIPT_RESERVE and activation["noRetroactiveAcquisitionSuccess"] and activation["noAutomaticAuditAdmission"]
tools={"executables":[audit["tools"][name] for name in ("node","python","git")]}
proc=None;current=None;lockfd=None;lock_acquired=False;phase_created=False;start_alloc=0
before=None;latest=None;tools_before=None;compiler_before=None;metadata_before=None;source_members_before=None;compiler=None;compiler_supplement=None;inputs=None;control_records={}
wall_start=time.monotonic()
r={"schema":"hanlin-original-audit-producer-fixtures-run.v1","status":"PREFLIGHT","started":now(),"phase":PHASE,"root":str(ROOT),"sourceRoot":str(SRC),"sourceCommit":audit["sourceCommit"],"sourceTree":audit["sourceTree"],"inputGit":INPUTS_GIT,"acquisitionGit":ACQUISITION_GIT,"activationGit":ACTIVATION_GIT,"qualificationGit":activation["qualification"]["identity"]["git"],"qualificationAccepted":False,"originalAcquisitionRemainsFailed":True,"closedLogAllocationObservations":[],"sourceJoin":audit["sourceJoin"],"instructionJoin":audit["instructionJoin"],"controller":{**preflight_entry["controller"],"pythonVersion":sys.version,"pythonOptimize":sys.flags.optimize,"subreaper":False},"uid":os.getuid(),"euid":os.geteuid(),"limits":audit["bounds"],"wholeClock":"Begins before physical preflight; checked prospective budget, not a hard kernel deadline","commands":[],"errors":[],"sourceCheckpoints":[],"resourceCheckpoints":[],"maxSampledControllerAndFamilyRSSBytes":0,"maximumObservedAllocatedBytes":0,"originalSixCommandCount":0,"sourceOverlaysWritten":False,"networkAcquisitionInvoked":False,"oldRootWrites":False,"npmOrSwiftOrNativeInvoked":False,"HOMEReassigned":False,"partialFailurePolicy":"Keep actual partial outputs, complete available logs and all source; no repair, rollback, cleanup or retry.","testOutcome":"NOT_RUN","controllerReturn":"REQUIRES_INDEPENDENT_POSTFLIGHT"}
try:
 assert os.getuid()==os.geteuid()==999 and sys.version_info[:3]==(3,12,3)
 r["rootIdentity"]=directory_identity(ROOT);r["evidenceIdentity"]=directory_identity(EVID)
 assert (r["rootIdentity"]["dev"],r["rootIdentity"]["inode"])==(ROOT_DEVICE,ROOT_INODE)
 for path in (SRC,ROOT/"tmp"):owned_directory(path)
 for parent in [ROOT.parent,*ROOT.parent.parents]:
  assert parent.is_dir() and not parent.is_symlink() and parent.resolve()==parent and not os.path.lexists(parent/".git")
 assert not os.path.lexists(PHASEDIR),"fresh Audit phase already exists; no reuse, repair or overwrite"
 start_alloc=allocated(ROOT)
 mem=int(next(x.split()[1] for x in pathlib.Path("/proc/meminfo").read_text().splitlines() if x.startswith("MemAvailable:")))*1024
 free=shutil.disk_usage(ROOT).free;r["entry"]={"at":now(),"memoryAvailableBytes":mem,"freeBytes":free,"allocatedBeforePhaseBytes":start_alloc}
 assert mem>=ENTRY_RAM and free>=NEW+DISK_MARGIN,"new Audit resource entry refused"
 PHASEDIR.mkdir(mode=0o700);phase_created=True;r["phaseDirectoryIdentity"]=directory_identity(PHASEDIR)
 LOGS.mkdir(mode=0o700);r["logDirectoryIdentity"]=directory_identity(LOGS)
 lockfd=os.open(PHASEDIR/"run.lock",os.O_CREAT|os.O_EXCL|os.O_RDWR|os.O_NOFOLLOW,0o600)
 fcntl.flock(lockfd,fcntl.LOCK_EX|fcntl.LOCK_NB);lock_acquired=True
 lock_stat=os.fstat(lockfd);r["ownLockIdentity"]={"dev":lock_stat.st_dev,"inode":lock_stat.st_ino,"uid":lock_stat.st_uid,"gid":lock_stat.st_gid,"mode":oct(stat.S_IMODE(lock_stat.st_mode))}
 create(PHASEDIR/"EXECUTION-INPUTS.json",audit_raw)
 raw,ident=read_owned_payload(PHASEDIR/"EXECUTION-INPUTS.json",1048576,expected=digest(audit_raw));control_records["phaseInputs"]={"path":str(PHASEDIR/"EXECUTION-INPUTS.json"),"identity":ident}
 create(PHASEDIR/"ACTIVATION-QUALIFICATION.json",activation_raw)
 raw,ident=read_owned_payload(PHASEDIR/"ACTIVATION-QUALIFICATION.json",1048576,expected=digest(activation_raw));control_records["activationBindings"]={"path":str(PHASEDIR/"ACTIVATION-QUALIFICATION.json"),"identity":ident}
 raw,ident=read_owned_payload(EVID/"ACQUISITION-INPUTS.json",2097152,expected=audit["acquisitionInputs"]);control_records["acquisitionInputs"]={"path":str(EVID/"ACQUISITION-INPUTS.json"),"identity":ident}
 assert digest(raw)["git"]==ACQUISITION_INPUTS_GIT
 inputs=json.loads(raw)
 assert inputs["sourceCommit"]==audit["sourceCommit"] and inputs["sourceTree"]==audit["sourceTree"] and inputs["fullIndexCount"]==audit["fullIndexCount"]==23272
 assert inputs["currentCompleteSourceJoin"]==audit["sourceJoin"] and inputs["currentInstructionJoin"]==audit["instructionJoin"]
 assert inputs["totals"]==audit["sourceTotals"] and inputs["totals"]["files"]==3103 and inputs["totals"]["swiftFiles"]==2971
 assert inputs["metadataPaths"]==audit["metadataPaths"] and inputs["instructionPaths"]==audit["instructionPaths"]
 selected=[dict(zip(inputs["columns"],x)) for x in inputs["rows"]]
 assert len(selected)==3103 and sum(x["bytes"] for x in selected)==42234097 and len({x["git"] for x in selected})==3035
 assert [x["path"] for x in selected]==sorted(x["path"] for x in selected) and len({x["path"] for x in selected})==3103
 for row in selected:safe_relative(row["path"],pattern=True)
 selected_by_path={x["path"]:x for x in selected}
 allowed_changes={x["path"] for x in audit["outputPreimages"]}
 assert allowed_changes=={"docs/miniapp-sdk/source-inventory.json","docs/miniapp-sdk/MANIFEST_REFERENCE.md","docs/miniapp-sdk/extension-reachability.json","docs/miniapp-sdk/extension-reachability.md"}
 for x in audit["outputPreimages"]:assert all(selected_by_path[x["path"]][k]==x[k] for k in ("mode","git","bytes","sha256"))
 raw,ident=read_owned_payload(EVID/"git-materialization.json",8388608,expected=activation["failedAcquisition"]["identity"],physical=activation["failedAcquisition"]["physical"]);assert digest(raw)["git"]==ACQUISITION_GIT
 control_records["acquisitionResult"]={"path":str(EVID/"git-materialization.json"),"identity":ident}
 m=json.loads(raw)
 assert m["schema"]=="hanlin-original-audit-real-git-materialization.v1" and m["status"]==activation["failedAcquisition"]["status"]=="FAILED_OR_INCOMPLETE_REAL_GIT_MATERIALIZATION"
 assert m["errors"]==activation["failedAcquisition"]["errors"]==["final custody: AssertionError: closed Git log physical identity changed"]
 assert "terminalBudgetWithReceiptReservePassed" not in m,"original aborted terminal budget remains unclaimed"
 assert m["inputGit"]==ACQUISITION_INPUTS_GIT and m["sourceCommit"]==inputs["sourceCommit"] and m["sourceTree"]==inputs["sourceTree"]
 assert m["rootIdentity"]==r["rootIdentity"] and m["evidenceIdentity"]==r["evidenceIdentity"] and m["uid"]==m["euid"]==999
 assert m["fullStageZeroIndexEntries"]==23272 and m["allTrackedSwiftFiles"]==2971 and m["fullIndexEqualsActualHeadTree"] and m["requiredLocalObjectsPresent"] and m["sourceNamespaceExact"]
 assert m["allSelectedPhysicalIdentitiesPreserved"] and m["realGitMetadataPreserved"] and m["originalOfflineStatusClean"] and m["wholeFamilyCurrentlyAbsent"] and m["ownLockReleased"] and m["lockDescriptorClosed"]
 assert m["auditsExecuted"] is False and m["fixturesExecuted"] is False and m["compilerExecuted"] is False and m["sourceOverlaysWritten"] is False
 qualification_path=EVID/"independent-git-materialization-return-02.json";assert str(qualification_path)==activation["qualification"]["path"]
 qualification_raw,qualification_identity=read_owned_payload(qualification_path,8388608,expected=activation["qualification"]["identity"],physical=activation["qualification"]["physical"])
 control_records["qualificationResult"]={"path":str(qualification_path),"identity":qualification_identity}
 qualified=json.loads(qualification_raw)
 assert qualified["schema"]=="hanlin-real-git-acquisition-independent-postflight.v1" and qualified["uid"]==999
 assert qualified["status"]==activation["qualification"]["status"]=="QUALIFIED_INDEPENDENT_EXACT3103_FULL_INDEX_ALL34_LOGS_AND_RETURN_ORIGINAL_ACQUISITION_REMAINS_FAILED"
 assert qualified["sourceCommit"]==inputs["sourceCommit"] and qualified["sourceTree"]==inputs["sourceTree"]
 assert qualified["root"]==r["rootIdentity"]==activation["root"] and qualified["evidence"]==r["evidenceIdentity"]==activation["evidence"]
 assert qualified["originalReceipt"]==control_records["acquisitionResult"]["identity"] and qualified["originalReceiptStatus"]==m["status"]
 assert qualified["originalFailurePreserved"]=={"status":m["status"],"errors":m["errors"],"receipt":qualified["originalReceipt"],"originalTerminalBudgetFlagMissing":True,"noOriginalReceiptRewrite":True}
 assert qualified["priorObserverFailurePreserved"]==activation["failedObserver"] and qualified["observer"]==activation["qualification"]["observer"]
 assert qualified["futureAuditOrFixtureAdmission"] is False and qualified["productOrTestExecutedByObserver"] is False and qualified["sourceOrGitFilesWrittenByObserver"] is False
 assert qualified["sourceAfter"]==m["filesAfter"] and len(qualified["sourceAfter"])==3103 and sum(x["bytes"] for x in qualified["sourceAfter"].values())==42234097
 assert qualified["sourceInventoryBefore"]==qualified["sourceInventoryAfter"]==m["sourceInventoryAfter"] and len(qualified["sourceInventoryAfter"])==3824
 assert qualified["controls"]==m["controlFilesAfter"] and qualified["tools"]==m["toolsAfter"]
 closed=qualified["closedCommandEvidence"]
 assert closed["commands"]==17 and closed["fullTreeEntries"]==closed["stageZeroIndexEntries"]==23272 and closed["trackedSwiftFiles"]==2971 and closed["requiredLocalObjects"]==3037 and closed["allRawStreamsRehashed"] and closed["noGitCommandRepeated"]
 qualified_streams={(x["label"],x["kind"]):x for x in qualified["streams"]};assert len(qualified_streams)==len(qualified["streams"])==34
 assert set(qualified_streams)=={(c["label"],kind) for c in m["commands"] for kind in ("stdout","stderr")}
 for command in m["commands"]:
  for kind in ("stdout","stderr"):
   row=qualified_streams[(command["label"],kind)];old=command[kind]
   assert row["path"]==old["path"] and row["originalCapture"]==old and row["originalTerminalCapture"]==command.get(kind+"After")
   assert {k:v for k,v in row["actual"].items() if k!="allocatedBytes"}=={k:v for k,v in old.items() if k not in ("path","capture","allocatedBytes")}
 assert qualified["originalTerminalRecheckCoverage"]["recordedCaptures"]==11 and qualified["originalTerminalRecheckCoverage"]["notRecorded"]==23 and qualified["originalTerminalRecheckCoverage"]["all34FreshlyCapturedByObserver"]
 assert len(qualified["observedOriginalIdentities"])==26 and len(qualified["originalProcessGroups"])==len(qualified["originalSessions"])==18
 assert len(qualified["samples"])==2 and all(not x["exactBirthMatches"] and not x["processGroupMatches"] and not x["sessionMatches"] and not x["namespaceMatches"] and not x["unresolved"] for x in qualified["samples"])
 assert qualified["ownObservedLock"]["availableWithoutCreation"] and qualified["ownObservedLock"]["bytes"]==0 and qualified["privateTemporaryEntries"]==[]
 assert all(qualified["ownObservedLock"][k]==activation["independentReturn"]["lock"][k] for k in ("path","dev","inode","uid","gid","mode","availableWithoutCreation"))
 accounting=qualified["freshResourceAccounting"]
 assert accounting["newAccountingIsIndependent"] and accounting["originalTerminalBudgetCheckWasNotReached"] and accounting["originalAggregateBoundBytes"]==536870912 and accounting["currentAllocatedBytes"]+accounting["observerEvidenceAllowanceBytes"]<=536870912
 assert qualified["crossTimeIdentityContract"]=={"allocationSeparatedOnlyFor":["Git metadata","closed Git streams"],"allOtherRecordedFieldsExact":True,"sourceAndControlsFullPhysicalIdentityExact":True,"freshBeforeAfterMetadataAndStreamsFullIdentityExact":True,"allocationIsIndependentlyAccountedWithinOriginalAggregateBound":True}
 r["qualificationPhysicalRecord"]=control_records["qualificationResult"];r["qualificationAuthority"]=activation
 r["originalFailurePreserved"]=qualified["originalFailurePreserved"];r["priorObserverFailurePreserved"]=qualified["priorObserverFailurePreserved"];r["qualificationAccepted"]=True
 before=m["filesAfter"];assert before==m["files"] and set(before)==set(selected_by_path)
 for path,value in before.items():assert {k:value[k] for k in ("bytes","git","sha256")}=={k:selected_by_path[path][k] for k in ("bytes","git","sha256")}
 source_members_before=m["sourceInventoryAfter"];assert source_members_before==m["sourceInventory"]
 metadata_before=qualified["gitMetadataAfter"];assert metadata_before==qualified["gitMetadataBefore"]
 assert m["gitMetadataAfterVerification"]==m["gitMetadataBeforeVerification"] and set(metadata_before)==set(m["gitMetadataAfterVerification"])
 for rel,value in metadata_before.items():assert {k:v for k,v in value.items() if k!="allocatedBytes"}=={k:v for k,v in m["gitMetadataAfterVerification"][rel].items() if k!="allocatedBytes"}
 r["qualifiedGitMetadataAllocationObservations"]=qualified["gitMetadataAllocationObservations"]
 r["acquisitionPhysicalRecord"]=control_records["acquisitionResult"]
 for name,value in m["controlFilesAfter"].items():
  assert name in ("ACQUISITION-INPUTS.json","sparse-patterns.stdin","selected-paths.stdin")
  raw,ident=read_owned_payload(EVID/name,value["bytes"],physical=value)
  control_records["acquisitionControl:"+name]={"path":str(EVID/name),"identity":ident}
 assert set(m["controlFilesAfter"])=={"ACQUISITION-INPUTS.json","sparse-patterns.stdin","selected-paths.stdin"} and m["controlFilesAfter"]==m["controlFilesBefore"]
 lock_path=EVID/"materialization.lock"
 raw,ident=read_owned_payload(lock_path,0);control_records["acquisitionLock"]={"path":str(lock_path),"identity":ident}
 oldfd=os.open(lock_path,os.O_RDWR|os.O_NOFOLLOW)
 try:fcntl.flock(oldfd,fcntl.LOCK_EX|fcntl.LOCK_NB);fcntl.flock(oldfd,fcntl.LOCK_UN)
 finally:os.close(oldfd)
 r["acquisitionLockWasFree"]=True
 env=os.environ.copy()
 for key in audit["environmentRefusals"]:assert not env.get(key),"unqualified tool/Git/source override: "+key
 assert not any(v for k,v in env.items() if k.startswith("GIT_TRACE") or k=="GIT_CURL_VERBOSE"),"ambient Git trace not admitted"
 explicit={k:(str(ROOT)+v[4:] if v.startswith("ROOT/") else v) for k,v in audit["environment"].items()}
 env.update(explicit);r["explicitEnvironment"]=explicit
 assert shutil.which("git",path=env["PATH"])==str(GIT) and shutil.which("node",path=env["PATH"])=="/usr/local/bin/node"
 assert pathlib.Path(sys.executable).resolve()==pathlib.Path(audit["tools"]["python"]["resolved"])
 tools_before=tool_observation()
 assert tools_before[1]=={k:v for k,v in audit["tools"]["python"].items() if k not in ("authority","expectedVersion")}
 assert tools_before[2]==m["toolsAfter"]["git"],"Git identity differs from actual acquisition"
 r["toolsBefore"]=tools_before
 compiler_path=pathlib.Path(audit["compiler"]["original"]["path"])
 compiler_raw,compiler_identity=read_owned_payload(compiler_path,audit["compiler"]["original"]["bytes"],expected=audit["compiler"]["original"])
 control_records["compilerOriginal"]={"path":str(compiler_path),"identity":compiler_identity}
 compiler=json.loads(compiler_raw)
 assert compiler["status"]=="PASS" and compiler["root"]==audit["compiler"]["root"] and compiler["complete151TuplesMatchPredecessor"] and compiler["wholeSetStableAtReturn"]
 assert len(compiler["fileRows"])==151 and len(compiler["directories"])==20 and len(compiler["symlinks"])==3
 supplement_path=pathlib.Path(audit["compiler"]["supplement"]["path"])
 supplement_raw,supplement_identity=read_owned_payload(supplement_path,COMPILER_SUPPLEMENT_BYTES,expected=audit["compiler"]["supplement"])
 control_records["compilerSupplement"]={"path":str(supplement_path),"identity":supplement_identity}
 compiler_supplement=json.loads(supplement_raw)
 assert digest(compiler_raw)["git"]==COMPILER_RECEIPT_GIT and digest(supplement_raw)=={"bytes":COMPILER_SUPPLEMENT_BYTES,"git":COMPILER_SUPPLEMENT_GIT,"sha256":COMPILER_SUPPLEMENT_SHA256}
 assert compiler_supplement["schema"]=="hanlin-ts-compiler-namespace-supplement.v1" and compiler_supplement["root"]==compiler["root"] and compiler_supplement["originalClosure"]==digest(compiler_raw)
 assert compiler_supplement["failedObservation"]=={"bytes":206161,"git":"2d68525c0b1ae6a1a66a495c982861f6d10e9abc","sha256":"0cd5fdc9f42bd238039b2fbecb223d3274136d34893bdc4258177b597bb01b56"}
 assert (compiler_supplement["historicalMembers"],compiler_supplement["supplementMembers"],compiler_supplement["wholeMembers"])==(173,26,199)
 assert len(compiler_supplement["fileRows"])==8 and len(compiler_supplement["directories"])==18 and compiler_supplement["symlinks"]==[]
 assert compiler_supplement["fileBytes"]==4525496 and sum(x[7] for x in compiler_supplement["fileRows"])==4525496
 assert all(len(x)==13 for x in compiler_supplement["fileRows"]) and all(len(x)==11 for x in compiler_supplement["directories"])
 assert all(x[7]<=16777216 and x[6]==1 for x in compiler_supplement["fileRows"])
 original_root_tuple=next(x for x in compiler["directories"] if x[0]=="")
 assert compiler_supplement["rootTupleBefore"]==compiler_supplement["rootTupleAfter"]==original_root_tuple and compiler_supplement["rootTupleMatchesOriginalClosure"]
 compiler_original_members={x[0] for x in compiler["fileRows"]}|{x[0] for x in compiler["directories"] if x[0]}|{x["path"] for x in compiler["symlinks"]}
 supplement_paths=[x[0] for x in compiler_supplement["fileRows"]]+[x[0] for x in compiler_supplement["directories"]]
 assert all(isinstance(rel,str) and rel not in ("",".") and not pathlib.PurePosixPath(rel).is_absolute() and ".." not in pathlib.PurePosixPath(rel).parts and pathlib.PurePosixPath(rel).as_posix()==rel for rel in supplement_paths)
 compiler_supplement_members=set(supplement_paths)
 assert len(compiler_original_members)==173 and len(compiler_supplement_members)==len(supplement_paths)==26 and compiler_original_members.isdisjoint(compiler_supplement_members) and len(compiler_original_members|compiler_supplement_members)==199
 compiler_before=compiler_observation();r["compilerBefore"]=compiler_before
 assert all(row["path"] in selected_by_path and {k:selected_by_path[row["path"]][k] for k in ("git","bytes","sha256")}=={k:row[k] for k in ("git","bytes","sha256")} for row in audit["fixtureOracle"]["node"]+[audit["fixtureOracle"]["python"]])
 latest=capture_source();assert latest==before
 assert source_inventory()==source_members_before and git_metadata_observation()==metadata_before
 r["sourceBefore"]=latest;r["sourceInventoryBefore"]=source_members_before;r["gitMetadataBefore"]=metadata_before
 tmp_before=sorted(x.name for x in (ROOT/"tmp").iterdir());assert tmp_before==[];r["tmpEntriesBefore"]=tmp_before
 libc=ctypes.CDLL(None,use_errno=True);assert libc.prctl(36,1,0,0,0)==0
 subreaper=ctypes.c_int(0);assert libc.prctl(37,ctypes.byref(subreaper),0,0,0)==0 and subreaper.value==1
 r["controller"]["subreaper"]=True
 checkpoint("complete-physical-preflight")
 for name in ("node","python","git"):
  stdout,stderr=run_command("tool-version-"+name,[audit["tools"][name]["path"],"--version"],5)
  assert stdout==audit["tools"][name]["expectedVersion"].encode() and stderr==b""
 index_commands=[x for x in m["commands"] if x["label"]=="full-stage-zero-index"]
 assert len(index_commands)==1 and index_commands[0]["status"]=="RETURNED_ZERO_COMPLETE_LOGS_OWNED_FAMILY_ABSENT"
 index_record=index_commands[0]["stdout"]
 index_path=EVID/"git-commands"/"full-stage-zero-index.stdout"
 assert index_record["path"]==str(index_path) and index_record["capture"]=="COMPLETE_STABLE"
 qualified_index=qualified_streams[("full-stage-zero-index","stdout")]["actual"]
 assert {k:v for k,v in qualified_index.items() if k!="allocatedBytes"}=={k:v for k,v in index_record.items() if k not in ("path","capture","allocatedBytes")}
 expected_index_raw,index_identity=read_owned_payload(index_path,INDEX_LIMIT,expected=qualified_index)
 assert {k:v for k,v in index_identity.items() if k!="allocatedBytes"}=={k:v for k,v in qualified_index.items() if k!="allocatedBytes"},"qualified historical index stream immutable identity changed"
 r["closedLogAllocationObservations"].append({"stage":"entry-historical-index","path":str(index_path),"originalAllocatedBytes":index_record["allocatedBytes"],"qualifiedAllocatedBytes":qualified_index["allocatedBytes"],"freshAllocatedBytes":index_identity["allocatedBytes"],"immutableIdentityPreserved":True})
 control_records["acquisitionFullIndexStream"]={"path":str(index_path),"identity":index_identity}
 actual_index=parse_index(expected_index_raw);assert len(actual_index)==23272
 assert {name for name in actual_index if name.endswith(".swift")}=={x["path"] for x in selected if x["path"].endswith(".swift")} and sum(name.endswith(".swift") for name in actual_index)==2971
 for row in selected:assert actual_index[row["path"]]=={k:row[k] for k in ("mode","git")}
 local_options=["-c","core.hooksPath=/dev/null","-c","core.autocrlf=false","-c","core.attributesFile=/dev/null","-c","gc.auto=0","-c","maintenance.auto=false"]
 for label,expression,expected in (("entry-head","HEAD",inputs["sourceCommit"]),("entry-tree","HEAD^{tree}",inputs["sourceTree"])):
  out,_=run_command(label,[str(GIT),*local_options,"-C",str(SRC),"rev-parse",expression],5);assert out==(expected+"\n").encode()
 out,_=run_command("entry-full-index",[str(GIT),*local_options,"-C",str(SRC),"ls-files","--sparse","--stage","-z","--full-name","--abbrev=40"],20,stdout_limit=INDEX_LIMIT)
 assert out==expected_index_raw and parse_index(out)==actual_index,"full real stage-zero index differs from closed actual acquisition"
 out,_=run_command("entry-local-objects",[str(GIT),*local_options,"--no-pager","-C",str(SRC),"cat-file","--batch-all-objects","--batch-check=%(objectname)","--unordered"],20,stdout_limit=INDEX_LIMIT)
 assert out.endswith(b"\n")
 local_oids=out.decode("ascii").splitlines()
 assert len(local_oids)==len(set(local_oids)) and all(re.fullmatch("[0-9a-f]{40}",x) for x in local_oids)
 required_oids={x["git"] for x in selected}|{inputs["sourceCommit"],inputs["sourceTree"]}
 assert required_oids<=set(local_oids),"selected original Git objects are not local; producer must not fetch"
 r["entryLocalObjects"]={"actualCount":len(local_oids),"requiredCount":len(required_oids),"allSelectedPresent":True,"missingNamedObjectQueries":False}
 out,_=run_command("entry-clean-status",[str(GIT),*local_options,"-C",str(SRC),"status","--porcelain","--untracked-files=all"],20);assert out==b""
 latest=verify_boundary("after-offline-entry-qualification",set(),latest)
 r["fullRealIndexBeforeExact"]=True;r["all2971TrackedSwiftSelectedAndLocal"]=True;r["entryOriginalGitStatusClean"]=True
 r["status"]="ORIGINAL_COMMANDS_IN_PROGRESS"
 for item in audit["commands"]:
  assert item["role"] in ("original-producer","original-fixture")
  r["activeOriginalCommand"]=item["name"]
  if item["role"]=="original-fixture":r["testOutcome"]="STARTED_LOG_REVIEW_PENDING"
  out,err=run_command(item["name"],item["argv"],item["seconds"],role=item["role"])
  prior=latest;latest=verify_boundary(item["name"],set(item["allowedWrites"]),prior)
  if item["name"]=="inventory-check":r["inventoryOutputJoin"]=generated_output_join(False)
  if item["name"]=="reachability-check":r["reachabilityOutputJoin"]=generated_output_join(True)
  if item["role"]=="original-fixture":r.setdefault("completedFixtureCommands",[]).append(item["name"])
 assert r["originalSixCommandCount"]==6
 for label,expression,expected in (("final-head","HEAD",inputs["sourceCommit"]),("final-tree","HEAD^{tree}",inputs["sourceTree"])):
  out,_=run_command(label,[str(GIT),*local_options,"-C",str(SRC),"rev-parse",expression],5);assert out==(expected+"\n").encode()
 out,_=run_command("final-full-index",[str(GIT),*local_options,"-C",str(SRC),"ls-files","--sparse","--stage","-z","--full-name","--abbrev=40"],20,stdout_limit=INDEX_LIMIT)
 assert out==expected_index_raw and parse_index(out)==actual_index,"full stage-zero real index changed during Audit"
 out,_=run_command("final-source-status",[str(GIT),*local_options,"-C",str(SRC),"status","--porcelain","--untracked-files=all"],20)
 status_lines=out.decode("utf-8").splitlines()
 assert all(line.startswith(" M ") and line[3:] in allowed_changes for line in status_lines),"source status contains non-output or staged/untracked changes"
 assert len({x[3:] for x in status_lines})==len(status_lines)
 r["finalOriginalGitStatus"]=out.decode("utf-8");r["fullRealIndexAfterExact"]=True
 latest=verify_boundary("after-final-offline-Git",set(),latest)
 r["allSixOriginalCommandsReturnedZero"]=True;r["allPerCommandSourceAndOutputBoundariesPreserved"]=True
 r["testOutcome"]="COMPLETE_ORIGINAL_RAW_LOGS_REQUIRE_INDEPENDENT_17_NODE_3_PYTHON_REVIEW"
except BaseException as exc:
 r["errors"].append(type(exc).__name__+": "+str(exc));r["status"]="FAILED_OR_INCOMPLETE_ORIGINAL_AUDIT_PHASE";r["aborted"]=True
 if proc is not None:
  try:
   signal_owned(signal.SIGTERM);stop=time.monotonic()+5
   while time.monotonic()<stop:
    proc.poll();reap_adopted(proc.pid)
    if not family():break
    time.sleep(.2)
   if family():
    signal_owned(signal.SIGKILL);stop=time.monotonic()+5
    while time.monotonic()<stop:
     proc.poll();reap_adopted(proc.pid)
     if not family():break
     time.sleep(.2)
   try:
    rc=proc.wait(timeout=1)
    if current is not None:current["returncode"]=rc
   except subprocess.TimeoutExpired:r["errors"].append("direct Git child did not return")
  except BaseException as cleanup_exc:r["errors"].append("owned cleanup: "+type(cleanup_exc).__name__+": "+str(cleanup_exc))
finally:
 r["ownLockAcquired"]=lock_acquired;r["ownLockReleased"]=False;r["lockDescriptorClosed"]=False;r["wholeFamilyCurrentlyAbsent"]=False
 def capture_error(stage,exc):r["errors"].append(stage+": "+type(exc).__name__+": "+str(exc))
 try:
  try:
   samples=[]
   for _ in range(2):
    if proc is not None:proc.poll();reap_adopted(proc.pid)
    members=family();samples.append({"at":now(),"members":members,"phase":"POST_COMMAND_OR_ABORT_CLEANUP"});time.sleep(.2)
   r["finalDescendantReturnSamples"]=samples;r["remainingOwnedDescendants"]=family()
   r["wholeFamilyCurrentlyAbsent"]=all(not x["members"] for x in samples) and not r["remainingOwnedDescendants"]
   if not r["wholeFamilyCurrentlyAbsent"]:r["errors"].append("owned descendants not proven absent")
  except BaseException as exc:capture_error("final process",exc)
  if phase_created:
   try:
    assert receipt_parent_is_owned(),"phase namespace identity changed"
    r["controlsAfter"]={}
    for key,value in control_records.items():
     if key=="acquisitionFullIndexStream":
      raw,ident=read_owned_payload(pathlib.Path(value["path"]),value["identity"]["bytes"],expected=value["identity"])
      assert {k:v for k,v in ident.items() if k!="allocatedBytes"}=={k:v for k,v in value["identity"].items() if k!="allocatedBytes"},"historical index stream immutable identity changed"
      r["closedLogAllocationObservations"].append({"stage":"terminal-historical-index","path":value["path"],"beforeAllocatedBytes":value["identity"]["allocatedBytes"],"afterAllocatedBytes":ident["allocatedBytes"],"immutableIdentityPreserved":True})
     else:raw,ident=read_owned_payload(pathlib.Path(value["path"]),value["identity"]["bytes"],physical=value["identity"])
     r["controlsAfter"][key]={"path":value["path"],"identity":ident}
    r["controlFilesPreserved"]=set(r["controlsAfter"])==set(control_records) and all(r["controlsAfter"][key]["path"]==value["path"] and ({k:v for k,v in r["controlsAfter"][key]["identity"].items() if k!="allocatedBytes"}=={k:v for k,v in value["identity"].items() if k!="allocatedBytes"} if key=="acquisitionFullIndexStream" else r["controlsAfter"][key]==value) for key,value in control_records.items())
    if before is not None:
     r["sourceAfter"]=capture_source()
     r["all3099ImmutableSourceIdentitiesPreserved"]=all(r["sourceAfter"][p]==before[p] for p in before if p not in allowed_changes)
     r["sourceInventoryAfter"]=source_inventory();r["sourceNamespacePreserved"]=r["sourceInventoryAfter"]==source_members_before
     r["gitMetadataAfter"]=git_metadata_observation();r["realGitMetadataPreserved"]=r["gitMetadataAfter"]==metadata_before
     r["finalOutputs"]={p:r["sourceAfter"][p] for p in sorted(allowed_changes)}
     r["allPostCommandIdentitiesPreserved"]=latest is not None and r["sourceAfter"]==latest
     if not r["all3099ImmutableSourceIdentitiesPreserved"] or not r["sourceNamespacePreserved"] or not r["realGitMetadataPreserved"]:r["errors"].append("final full selected-source/real-Git custody changed")
     if r.get("allSixOriginalCommandsReturnedZero") and not r["allPostCommandIdentitiesPreserved"]:r["errors"].append("source/output tuple changed after last completed command")
    r["tmpEntriesAfter"]=sorted(x.name for x in (ROOT/"tmp").iterdir())
    assert len(r["tmpEntriesAfter"])<=64
    r["tmpEmptyAfter"]=not r["tmpEntriesAfter"]
    if not r["tmpEmptyAfter"]:r["errors"].append("original fixture temporary root contains unexpected residue")
   except BaseException as exc:capture_error("final source/control",exc)
   try:
    if tools_before is not None:
     r["toolsAfter"]=tool_observation();r["selectedToolsPreserved"]=r["toolsAfter"]==tools_before
     if not r["selectedToolsPreserved"]:r["errors"].append("Node/Python/Git tool identity changed")
    if compiler_before is not None:
     r["compilerAfter"]=compiler_observation();r["compilerNamespace199Preserved"]=r["compilerAfter"]==compiler_before
     if not r["compilerNamespace199Preserved"]:r["errors"].append("original compiler plus supplement namespace changed")
   except BaseException as exc:capture_error("final original tools/compiler",exc)
   try:
    for command in r["commands"]:
     for kind,limit in (("stdout",command["stdoutLimitBytes"]),("stderr",DIAGNOSTIC_LIMIT)):
      after=closed_log(LOGS/(command["label"]+"."+kind),limit,r["wholeFamilyCurrentlyAbsent"]);command[kind+"After"]=after
      if kind in command:
       assert {k:v for k,v in after.items() if k!="allocatedBytes"}=={k:v for k,v in command[kind].items() if k!="allocatedBytes"},"closed original command log immutable identity changed"
       r["closedLogAllocationObservations"].append({"stage":"terminal-own-phase","label":command["label"],"kind":kind,"path":after["path"],"beforeAllocatedBytes":command[kind]["allocatedBytes"],"afterAllocatedBytes":after["allocatedBytes"],"immutableIdentityPreserved":True})
      else:command[kind]=after
    checkpoint("terminal-before-receipt")
    r["allocatedBytesBeforeReceipt"]=allocated(ROOT);r["incrementalBytesBeforeReceipt"]=r["allocatedBytesBeforeReceipt"]-start_alloc
    r["terminalBudgetWithReceiptReservePassed"]=r["incrementalBytesBeforeReceipt"]+RECEIPT_RESERVE<=NEW
    r["childrenMaximumRSSKiB"]=resource.getrusage(resource.RUSAGE_CHILDREN).ru_maxrss
   except BaseException as exc:capture_error("final complete logs/resources",exc)
 finally:
  try:
   if lock_acquired:fcntl.flock(lockfd,fcntl.LOCK_UN);r["ownLockReleased"]=True
  except BaseException as exc:capture_error("unlock",exc)
  finally:
   try:
    if lockfd is not None:os.close(lockfd);r["lockDescriptorClosed"]=True
   except BaseException as exc:capture_error("close lock",exc)
 r["knownProcessIdentities"]=[{"pid":pid,"startTicks":ticks,"last":v} for (pid,ticks),v in known.items()]
 r["finished"]=now();r["elapsedSeconds"]=time.monotonic()-wall_start
 if r["elapsedSeconds"]>WHOLE_SECONDS:r["errors"].append("checked600s whole budget exceeded")
 good=(not r["errors"] and r.get("qualificationAccepted") and r.get("originalAcquisitionRemainsFailed") is True and r.get("allSixOriginalCommandsReturnedZero") and r.get("allPerCommandSourceAndOutputBoundariesPreserved") and r.get("all3099ImmutableSourceIdentitiesPreserved") and r.get("allPostCommandIdentitiesPreserved") and r.get("fullRealIndexBeforeExact") and r.get("fullRealIndexAfterExact") and r.get("sourceNamespacePreserved") and r.get("realGitMetadataPreserved") and r.get("controlFilesPreserved") and r.get("selectedToolsPreserved") and r.get("compilerNamespace199Preserved") and r.get("tmpEmptyAfter") and r.get("terminalBudgetWithReceiptReservePassed") and r["wholeFamilyCurrentlyAbsent"] and r["ownLockAcquired"] and r["ownLockReleased"] and r["lockDescriptorClosed"] and receipt_parent_is_owned() and all(x.get("status")=="RETURNED_ZERO_COMPLETE_LOGS_OWNED_FAMILY_ABSENT" and x["stdout"].get("capture")==x["stderr"].get("capture")=="COMPLETE_STABLE" for x in r["commands"]))
 r["status"]="ORIGINAL_FOUR_PRODUCERS_AND_TWO_FIXTURE_COMMANDS_COMPLETE_CUSTODY_LOG_REVIEW_PENDING" if good else "FAILED_OR_INCOMPLETE_ORIGINAL_AUDIT_PHASE"
 body=(json.dumps(r,ensure_ascii=False,indent=2,sort_keys=True)+"\n").encode()
 if len(body)>RECEIPT_RESERVE or not receipt_parent_is_owned():
  print(json.dumps({"status":"FAILED_RECEIPT_SIZE_OR_NAMESPACE_CUSTODY_NOT_WRITTEN","fullRecordIdentity":digest(body),"completeReceiptSaved":False,"root":str(ROOT),"controller":r["controller"],"originalCommandsStarted":r["originalSixCommandCount"],"knownIdentityCount":len(known),"wholeFamilyCurrentlyAbsent":r["wholeFamilyCurrentlyAbsent"],"ownLockReleased":r["ownLockReleased"],"lockDescriptorClosed":r["lockDescriptorClosed"],"errors":r["errors"],"originalSourcesOutputsAndLogsRetained":True,"noPASSOrCapacityReturn":True},ensure_ascii=False),flush=True)
  raise SystemExit(1)
 create(RESULT,body)
 print(json.dumps({"receiptPath":str(RESULT),"receiptIdentity":digest(body),"status":r["status"],"controller":r["controller"],"originalCommandsStarted":r["originalSixCommandCount"],"commands":[{"label":x["label"],"role":x["role"],"returncode":x["returncode"],"elapsedSeconds":x.get("elapsedSeconds"),"stdout":x.get("stdoutAfter"),"stderr":x.get("stderrAfter")} for x in r["commands"]],"outputs":r.get("finalOutputs"),"elapsedSeconds":r["elapsedSeconds"],"maxSampledControllerAndFamilyRSSBytes":r["maxSampledControllerAndFamilyRSSBytes"],"allocatedBytesBeforeReceipt":r.get("allocatedBytesBeforeReceipt"),"errors":r["errors"]},ensure_ascii=False),flush=True)
if not good:raise SystemExit(1)
