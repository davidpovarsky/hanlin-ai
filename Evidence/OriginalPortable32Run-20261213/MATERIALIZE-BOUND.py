import os,sys,json,pathlib,hashlib,stat,subprocess,time,datetime,signal,ctypes,fcntl,shutil,resource,base64,re
# Adapted accepted absent-only delivery wrapper; neither original portable module is invoked here.
ROOT=pathlib.Path("/mnt/development/projects/worktrees/hanlin-portable32-uid999-3be487f3-01")
SRC=ROOT/"source";EVID=ROOT/"evidence";FETCH=EVID/"fetch";RESULT=EVID/"materialization.json";PHASE="portable32-materialization-01"
GH=pathlib.Path("/usr/bin/gh");GH_RESOLVED="/usr/bin/gh";GH_SHA256="8b9e0e460b7373a42296b83d2683b12af7f2c6e0c7007d01252fc066acbf83cb"
RAM=268435456;NEW=67108864;OS_RESERVE=2147483648
WORK_SECONDS=8;WHOLE_SECONDS=240;LOG_LIMIT=8388608;STDERR_LIMIT=1048576;RECEIPT_RESERVE=8388608
RUNTIME_ADMISSION_TEXT="{\"phase\":\"portable32-materialization-01\",\"root\":\"/mnt/development/projects/worktrees/hanlin-portable32-uid999-3be487f3-01\",\"sourceCommit\":\"940c6d3116b6f6fb1a335d32f705a45976969d8d\",\"inputsGit\":\"2cc937e8c67bcda3f609d8289a6d16d81d125dbc\",\"observedAtUTC\":\"2026-12-13T21:00:40.965998+00:00\",\"authority\":\"Root actual observation f5330faab23db0a52fb3aa1b10cadb70b31924b9; source review8caf8224fc8503db3a5a9a12727d8ef9b95365b5; finite ps observed at same entry\",\"namedPeerReviewComplete\":true,\"ownRAMBytes\":268435456,\"ownNEWBytes\":67108864,\"osRAMReserveBytes\":2147483648,\"osDiskReserveBytes\":2147483648,\"ordinaryRAMMarginBytes\":536870912,\"ordinaryDiskMarginBytes\":134217728,\"peers\":[{\"name\":\"Observed foreign vitest process group1288161\",\"authority\":\"Actual21:00:40 finite ps; Root conservative incremental reserve, not a peer allocation or zero-use claim\",\"ramBytes\":2147483648,\"newBytes\":536870912},{\"name\":\"Observed archive rclone1288113 and parent1270118\",\"authority\":\"Actual21:00:40 finite ps; Root conservative growth reserve; no process or archive changes\",\"ramBytes\":536870912,\"newBytes\":2147483648},{\"name\":\"Other observed GCP services and unclaimed development growth\",\"authority\":\"Root additional conservative reserve after complete finite ps snapshot; no global-idle claim\",\"ramBytes\":536870912,\"newBytes\":536870912}],\"precision\":\"Forecast for this one absent-only phase. No reservation or claim of foreign owner-granted limits. Runtime rechecks live resource residuals. All3 internal lanes have no GCP execution.\"}"
if not isinstance(RUNTIME_ADMISSION_TEXT,str):raise SystemExit("UNBOUND_FRESH_PORTABLE32_STAGE_ADMISSION_NOT_READY")
INPUTS_TEXT=r'''{
  "schema": "hanlin-portable32-existing-custody-inputs.v1",
  "status": "SOURCE_ONLY_ORIGINAL_TWO_MODULES_NOT_RUN",
  "repository": "davidpovarsky/hanlin-ai",
  "root": "/mnt/development/projects/worktrees/hanlin-portable32-uid999-3be487f3-01",
  "sourceBasis": {
    "baseCommit": "940c6d3116b6f6fb1a335d32f705a45976969d8d",
    "baseTree": "92e26ea70d5d1b57e19f3b3488314f7cee82d351",
    "originalClosure": "1ebacd5296e108160537f9548d731b39e6c5a34f",
    "correctedClosure": "181d02dad1b2b5171816ddae7209b4e330a7ab99",
    "correctedSourcePeer": "65781a3e18b4078b519ae1491cd6e98110e4126d",
    "currentFullBodyReads": [
      {
        "path": "Scripts/ProductSplit/run_paired_acceptance.py",
        "git": "c146fdebe3a372b263ba1a92ee897435769c4f9f",
        "bytes": 135799,
        "sha256": "e4444e542b34c7773148a0072b8bb7fc71e4d07c40eb847f64143e8100253406"
      },
      {
        "path": "Scripts/ProductSplit/observe_shortcut_surfaces.py",
        "git": "2d88d78d6470285f25431ea578ec6de8786a5597",
        "bytes": 102376,
        "sha256": "b130a1da8312bb4ed3fa54727a616ea7f175008f3db7b1a6b3ccb11b44e44bee"
      },
      {
        "path": "Scripts/ProductSplit/test_run_paired_acceptance.py",
        "git": "be3115876ab2278d7cbeba60b50c4e1a6ae59b12",
        "bytes": 21177,
        "sha256": "2877ef94f31f987d2d9ec4e867bf24571f61fa24e6a07ab3155a4557f6dc3f3f"
      },
      {
        "path": "Scripts/ProductSplit/Tests/test_shortcut_surface_observer.py",
        "git": "445843f47f26cb5b6fc2b088dbdb75edf3b1e5c7",
        "bytes": 28326,
        "sha256": "1f815e35156e64bb63ee7a13fc06b1e790ff079f76d7db09607bfd4aed79f2a1"
      },
      {
        "path": "Scripts/ProductSplit/simulator_entitlements.py",
        "git": "252ad38403dbd7fe5bcf9c3d30c5e8ab63a3b9d0",
        "bytes": 3658,
        "sha256": "aa1cfcd4f371dd25a637bc56ab281ef94f8bcdcc2bb415b9125dd0b0aa0b27a8"
      },
      {
        "path": "Scripts/ProductSplit/capture_swift_module_provenance.py",
        "git": "3cead9e6c65edb44ceeb3a574f6fb029aaa85e08",
        "bytes": 14031,
        "sha256": "dd2c3ba670a5b74f139b4a57e29d9c6dce72ae9ef529d3fbfc68fcbe88ee7b06"
      },
      {
        "path": "AI_HLYTests/HanlinOrganizerDockParityTests.swift",
        "git": "8df5b7b81a95752ac6b28d074d47e38b508a1461",
        "bytes": 156953,
        "sha256": "24bc101d9591e71e6d4500536f5f7f0a05b63fa031f97580de2a4e134a790fe7"
      },
      {
        "path": "AI_HLYTests/HanlinScriptingPlatformCompositionTests.swift",
        "git": "e1df85c55848565d896a3ecb55639cf73a6f172f",
        "bytes": 62380,
        "sha256": "8423fe28351c2e1f804972646263a9593a74a901280e87443c3d1c9f76e67e36"
      },
      {
        "path": "AI_HLYTests/MiniAppAuthoringToolTests.swift",
        "git": "6caba4e4c79d8bf35575d3052e00b0f410f2844a",
        "bytes": 13330,
        "sha256": "296e98dea0bee39e7c802a685a136a26f1f7e9262ef078860ad1e66ea3a7f8f9"
      },
      {
        "path": "HanlinMiniAppsTests/CrossAppInvocationTests.swift",
        "git": "fe4b69244e7fa39658804d24c358a270c421ecd3",
        "bytes": 40566,
        "sha256": "11e10021a0361fceec66d9190139ef828ccd242a84733cd00175d0e4c41f04af"
      },
      {
        "path": "docs/two-wave-integration/20261127/native-union-16b4af44.json",
        "git": "e51005071347c574ecf487d91fac6a479a9eb02e",
        "bytes": 60562,
        "sha256": "f6ab65b8a897238f52cecefa2cdfe43f38bf359bbd82bbf0251fc7a7f34d3f5e"
      },
      {
        "path": "Packages/HanlinPlatform/Tests/HanlinScriptStoreTests/HanlinCanonicalEntrypointProjectionTests.swift",
        "git": "fe26d4a5d8f3ff31adacefbaa564d0d055a3aa51",
        "bytes": 13538,
        "sha256": "5babc16bfe0a33eaa723f8915f4b64eb4292fefd075da0a047201fca09722d70"
      }
    ],
    "overlays": [],
    "meaning": "All twelve selected bodies are current committed PR79 source at exact940c6d3116b6f6fb1a335d32f705a45976969d8d; the reviewed be311 literal is committed. Exact regular-file delivery is not a checkout/index or whole-source-tree materialization claim.",
    "originalLiteralCorrection": {
      "path": "Scripts/ProductSplit/test_run_paired_acceptance.py",
      "before": {
        "git": "834ef26a45f9de18c9a275c6114f9769937b0bae",
        "bytes": 21142,
        "sha256": "48ae766a40eff2e58987c12e9d3372c020e2bb15f7dd5c7110e4d7b5bf529d72"
      },
      "after": {
        "git": "be3115876ab2278d7cbeba60b50c4e1a6ae59b12",
        "bytes": 21177,
        "sha256": "2877ef94f31f987d2d9ec4e867bf24571f61fa24e6a07ab3155a4557f6dc3f3f"
      }
    }
  },
  "sourceFiles": [
    {
      "path": "Scripts/ProductSplit/run_paired_acceptance.py",
      "git": "c146fdebe3a372b263ba1a92ee897435769c4f9f",
      "bytes": 135799,
      "sha256": "e4444e542b34c7773148a0072b8bb7fc71e4d07c40eb847f64143e8100253406",
      "gitMode": "100644",
      "overlay": false
    },
    {
      "path": "Scripts/ProductSplit/observe_shortcut_surfaces.py",
      "git": "2d88d78d6470285f25431ea578ec6de8786a5597",
      "bytes": 102376,
      "sha256": "b130a1da8312bb4ed3fa54727a616ea7f175008f3db7b1a6b3ccb11b44e44bee",
      "gitMode": "100644",
      "overlay": false
    },
    {
      "path": "Scripts/ProductSplit/test_run_paired_acceptance.py",
      "git": "be3115876ab2278d7cbeba60b50c4e1a6ae59b12",
      "bytes": 21177,
      "sha256": "2877ef94f31f987d2d9ec4e867bf24571f61fa24e6a07ab3155a4557f6dc3f3f",
      "gitMode": "100644",
      "overlay": false
    },
    {
      "path": "Scripts/ProductSplit/Tests/test_shortcut_surface_observer.py",
      "git": "445843f47f26cb5b6fc2b088dbdb75edf3b1e5c7",
      "bytes": 28326,
      "sha256": "1f815e35156e64bb63ee7a13fc06b1e790ff079f76d7db09607bfd4aed79f2a1",
      "gitMode": "100644",
      "overlay": false
    },
    {
      "path": "Scripts/ProductSplit/simulator_entitlements.py",
      "git": "252ad38403dbd7fe5bcf9c3d30c5e8ab63a3b9d0",
      "bytes": 3658,
      "sha256": "aa1cfcd4f371dd25a637bc56ab281ef94f8bcdcc2bb415b9125dd0b0aa0b27a8",
      "gitMode": "100644",
      "overlay": false
    },
    {
      "path": "Scripts/ProductSplit/capture_swift_module_provenance.py",
      "git": "3cead9e6c65edb44ceeb3a574f6fb029aaa85e08",
      "bytes": 14031,
      "sha256": "dd2c3ba670a5b74f139b4a57e29d9c6dce72ae9ef529d3fbfc68fcbe88ee7b06",
      "gitMode": "100644",
      "overlay": false
    },
    {
      "path": "AI_HLYTests/HanlinOrganizerDockParityTests.swift",
      "git": "8df5b7b81a95752ac6b28d074d47e38b508a1461",
      "bytes": 156953,
      "sha256": "24bc101d9591e71e6d4500536f5f7f0a05b63fa031f97580de2a4e134a790fe7",
      "gitMode": "100644",
      "overlay": false
    },
    {
      "path": "AI_HLYTests/HanlinScriptingPlatformCompositionTests.swift",
      "git": "e1df85c55848565d896a3ecb55639cf73a6f172f",
      "bytes": 62380,
      "sha256": "8423fe28351c2e1f804972646263a9593a74a901280e87443c3d1c9f76e67e36",
      "gitMode": "100644",
      "overlay": false
    },
    {
      "path": "AI_HLYTests/MiniAppAuthoringToolTests.swift",
      "git": "6caba4e4c79d8bf35575d3052e00b0f410f2844a",
      "bytes": 13330,
      "sha256": "296e98dea0bee39e7c802a685a136a26f1f7e9262ef078860ad1e66ea3a7f8f9",
      "gitMode": "100644",
      "overlay": false
    },
    {
      "path": "HanlinMiniAppsTests/CrossAppInvocationTests.swift",
      "git": "fe4b69244e7fa39658804d24c358a270c421ecd3",
      "bytes": 40566,
      "sha256": "11e10021a0361fceec66d9190139ef828ccd242a84733cd00175d0e4c41f04af",
      "gitMode": "100644",
      "overlay": false
    },
    {
      "path": "docs/two-wave-integration/20261127/native-union-16b4af44.json",
      "git": "e51005071347c574ecf487d91fac6a479a9eb02e",
      "bytes": 60562,
      "sha256": "f6ab65b8a897238f52cecefa2cdfe43f38bf359bbd82bbf0251fc7a7f34d3f5e",
      "gitMode": "100644",
      "overlay": false
    },
    {
      "path": "Packages/HanlinPlatform/Tests/HanlinScriptStoreTests/HanlinCanonicalEntrypointProjectionTests.swift",
      "git": "fe26d4a5d8f3ff31adacefbaa564d0d055a3aa51",
      "bytes": 13538,
      "sha256": "5babc16bfe0a33eaa723f8915f4b64eb4292fefd075da0a047201fca09722d70",
      "gitMode": "100644",
      "overlay": false
    }
  ],
  "sourceDirectories": [
    "",
    "AI_HLYTests",
    "HanlinMiniAppsTests",
    "Packages",
    "Packages/HanlinPlatform",
    "Packages/HanlinPlatform/Tests",
    "Packages/HanlinPlatform/Tests/HanlinScriptStoreTests",
    "Scripts",
    "Scripts/ProductSplit",
    "Scripts/ProductSplit/Tests",
    "docs",
    "docs/two-wave-integration",
    "docs/two-wave-integration/20261127"
  ],
  "totals": {
    "sourceFiles": 12,
    "sourceDirectoriesIncludingRoot": 13,
    "nonrootMembershipEntries": 24,
    "logicalBytes": 652696,
    "uniqueSourceBlobs": 12
  },
  "gitDelivery": {
    "path": "/usr/bin/gh",
    "resolved": "/usr/bin/gh",
    "bytes": 41373856,
    "sha256": "8b9e0e460b7373a42296b83d2683b12af7f2c6e0c7007d01252fc066acbf83cb",
    "actualIdentityReceipt": "aac822f2ddd9e44c04518d931a7f06a8ad453b45",
    "authorization": "Existing authorized GitHub account/configuration only; no credentials/configuration copied or changed."
  },
  "pythonTool": {
    "requested": "/usr/bin/python3",
    "resolved": "/usr/bin/python3.12",
    "bytes": 8025024,
    "sha256": "6aadb2fdb67d93edade833a074619e6be6b060d25ef47b0cebb6f0aa952bd410",
    "version": "3.12.3 (main, Nov 25 2026, 18:13:16) [GCC 13.3.0]",
    "versionInfo": [
      3,
      12,
      3
    ],
    "originalObservation": {
      "git": "dae98c05652b001746bf56fefedf16bf510592c6",
      "bytes": 2169,
      "sha256": "033deb667684ca7b42b3a45c57d2dfd1e17ff0ece6cecbc6802c9b5eeeacdbbc"
    },
    "rawObservation": "{\"schema\": \"FIRST_CURRENT_READONLY_INTERPRETER_AND_CAPACITY_OBSERVATION\", \"utc\": \"2026-12-13T20:30:54.779275+00:00\", \"uid\": 999, \"sysExecutable\": \"/usr/bin/python3\", \"version\": \"3.12.3 (main, Nov 25 2026, 18:13:16) [GCC 13.3.0]\", \"optimization\": 0, \"requested\": \"/usr/bin/python3\", \"resolved\": \"/usr/bin/python3.12\", \"link\": {\"st_dev\": 2049, \"st_ino\": 1393, \"st_mode\": 41471, \"st_uid\": 0, \"st_gid\": 0, \"st_size\": 10, \"st_mtime_ns\": 1762949744000000000, \"st_ctime_ns\": 1795594193506384245}, \"physical\": {\"st_dev\": 2049, \"st_ino\": 4291, \"st_mode\": 33261, \"st_uid\": 0, \"st_gid\": 0, \"st_size\": 8025024, \"st_mtime_ns\": 1795630396000000000, \"st_ctime_ns\": 1796191442105927517}, \"bytes\": 8025024, \"sha256\": \"6aadb2fdb67d93edade833a074619e6be6b060d25ef47b0cebb6f0aa952bd410\", \"stableRead\": true, \"plannedRoot\": \"/mnt/development/projects/worktrees/hanlin-portable32-uid999-3be487f3-01\", \"rootExists\": false, \"parentPhysical\": {\"st_dev\": 2049, \"st_ino\": 1312303, \"st_mode\": 17917, \"st_uid\": 1000, \"st_gid\": 1003, \"st_size\": 65536, \"st_mtime_ns\": 1797172018854709634, \"st_ctime_ns\": 1797172018854709634}, \"availableRAMBytes\": 8985034752, \"swapTotalBytes\": 0, \"swapFreeBytes\": 0, \"freeDiskBytes\": 9249382400, \"topResidentProcesses\": [{\"pid\": 1049, \"name\": \"otelopscol\", \"uid\": 0, \"rssBytes\": 92672000}, {\"pid\": 545, \"name\": \"MainThread\", \"uid\": 0, \"rssBytes\": 71065600}, {\"pid\": 1269536, \"name\": \"git\", \"uid\": 999, \"rssBytes\": 67563520}, {\"pid\": 1269100, \"name\": \"rclone\", \"uid\": 0, \"rssBytes\": 67559424}, {\"pid\": 512, \"name\": \"sentinelx-cloud\", \"uid\": 999, \"rssBytes\": 65122304}, {\"pid\": 551, \"name\": \"MainThread\", \"uid\": 63839, \"rssBytes\": 57606144}, {\"pid\": 557, \"name\": \"tailscaled\", \"uid\": 0, \"rssBytes\": 39895040}, {\"pid\": 1267318, \"name\": \"du\", \"uid\": 0, \"rssBytes\": 34209792}, {\"pid\": 1133, \"name\": \"python3\", \"uid\": 999, \"rssBytes\": 33452032}, {\"pid\": 1269492, \"name\": \"python3\", \"uid\": 999, \"rssBytes\": 31506432}, {\"pid\": 136, \"name\": \"systemd-journal\", \"uid\": 0, \"rssBytes\": 27897856}, {\"pid\": 535, \"name\": \"snapd\", \"uid\": 0, \"rssBytes\": 27271168}], \"note\": \"Read only. No source materialization, import, test or capacity reservation. Not a later execution admission.\"}",
    "sourceAndCompositeReceipt": "2a5fb7b5b026d2f28a3948e2b59ee6ee3d2f68ac",
    "precision": "Only the untouched raw stdout numeric lexemes are used for Python's exact integer tuple comparison. The earlier composite was JSON.parse/stringified and is not the nanosecond authority.",
    "currentExecutionBeforeAfterRequired": true,
    "stdlib": "Existing normal CPython3.12.3 stdlib/import environment; no virtualenv/install/replacement interpreter or module execution by staging. The driver bytes/link are pinned, not a claim that every stdlib file is individually hashed."
  },
  "environmentRefusals": [
    "PYTHONPATH",
    "PYTHONHOME",
    "PYTHONSTARTUP",
    "PYTHONUSERBASE",
    "PYTHONINSPECT",
    "PYTHONOPTIMIZE",
    "PYTHONPLATLIBDIR",
    "PYTHONPYCACHEPREFIX",
    "PYTHONEXECUTABLE",
    "__PYVENV_LAUNCHER__",
    "PAIRED_SIM_RUNTIME",
    "SPLIT_DERIVED_DATA",
    "MINIAPP_SNIPPET_SYSTEM_AX",
    "MINIAPP_SNIPPET_SYSTEM_AX_SHA256",
    "SHORTCUT_MIGRATION_OLD_ADMISSION",
    "SHORTCUT_MIGRATION_OLD_ADMISSION_SHA256"
  ],
  "explicitEnvironment": {
    "TMPDIR": "ROOT/tmp",
    "PYTHONDONTWRITEBYTECODE": "1",
    "PYTHONNOUSERSITE": "1",
    "PYTHONUTF8": "1",
    "PAIRED_TEST_SCOPE": "cross_product",
    "PAIRED_COMMAND_TEST_EVIDENCE": "ROOT/evidence/paired-command-cases",
    "SPLIT_EVIDENCE": "ROOT/evidence/paired-command-cases"
  },
  "modules": [
    {
      "label": "paired-command-tests",
      "argv": [
        "/usr/bin/python3",
        "-B",
        "Scripts/ProductSplit/test_run_paired_acceptance.py",
        "-v"
      ],
      "source": "be3115876ab2278d7cbeba60b50c4e1a6ae59b12",
      "methods": [
        {
          "class": "PairedCommandEvidenceTests",
          "name": "test_build_phase_aggregation_requires_both_builds_and_ignores_cleanup"
        },
        {
          "class": "PairedCommandEvidenceTests",
          "name": "test_external_termination_preserves_precompletion_checkpoint_and_partial_output_through_cleanup"
        },
        {
          "class": "PairedCommandEvidenceTests",
          "name": "test_failed_minibuild_records_execution_without_starting_ai_or_ui"
        },
        {
          "class": "PairedCommandEvidenceTests",
          "name": "test_keyboard_interrupt_keeps_child_cleanup_and_unfinished_receipt"
        },
        {
          "class": "PairedCommandEvidenceTests",
          "name": "test_launch_failure_is_not_reported_as_an_executed_build"
        },
        {
          "class": "PairedCommandEvidenceTests",
          "name": "test_nonzero_and_signal_exit_keep_failure_policy_without_inventing_timeout"
        },
        {
          "class": "PairedCommandEvidenceTests",
          "name": "test_success_keeps_streamed_output_environment_and_completed_contract"
        },
        {
          "class": "PairedCommandEvidenceTests",
          "name": "test_timeout_retains_partial_output_kills_child_and_preserves_minus_one"
        },
        {
          "class": "PairedSwiftTestingSelectorTests",
          "name": "test_current_runtime_selection_preserves_order_and_frozen_extra26"
        },
        {
          "class": "PairedSwiftTestingSelectorTests",
          "name": "test_method_filters_match_the_original_swift_testing_signatures"
        }
      ],
      "declaredMethods": 10
    },
    {
      "label": "observer-control-tests",
      "argv": [
        "/usr/bin/python3",
        "-B",
        "Scripts/ProductSplit/Tests/test_shortcut_surface_observer.py",
        "-v"
      ],
      "source": "445843f47f26cb5b6fc2b088dbdb75edf3b1e5c7",
      "methods": [
        {
          "class": "ShortcutEvidenceControls",
          "name": "test_current_expo_result_qualifies_only_its_exact_challenge"
        },
        {
          "class": "ShortcutEvidenceControls",
          "name": "test_current_identity_and_exact_native_payload_are_required"
        },
        {
          "class": "ShortcutEvidenceControls",
          "name": "test_duplicate_execution_and_unmatched_private_result_fail"
        },
        {
          "class": "ShortcutEvidenceControls",
          "name": "test_native_window_and_mode_are_independently_bound"
        },
        {
          "class": "ShortcutEvidenceControls",
          "name": "test_original_wire_format_preserves_unicode_and_types"
        },
        {
          "class": "ShortcutEvidenceControls",
          "name": "test_os_delivery_and_mode_cannot_be_inferred"
        },
        {
          "class": "ShortcutEvidenceControls",
          "name": "test_pending_and_preexisting_invocations_cannot_pass"
        },
        {
          "class": "ShortcutEvidenceControls",
          "name": "test_primary_catalog_requires_enabled_current_supported_action"
        },
        {
          "class": "ShortcutEvidenceControls",
          "name": "test_recorded_partial_native_action_is_admitted_without_rewriting_catalog"
        },
        {
          "class": "ShortcutEvidenceControls",
          "name": "test_recorded_partial_native_action_still_rejects_invalid_contracts"
        },
        {
          "class": "ShortcutEvidenceControls",
          "name": "test_returned_and_private_scalar_types_cannot_coerce"
        },
        {
          "class": "ShortcutEvidenceControls",
          "name": "test_run_path_and_preparation_schema_are_strict"
        },
        {
          "class": "ShortcutEvidenceControls",
          "name": "test_self_reported_engine_labels_without_outputs_cannot_pass"
        },
        {
          "class": "ShortcutEvidenceControls",
          "name": "test_snapshot_hash_and_links_are_checked"
        },
        {
          "class": "ShortcutEvidenceControls",
          "name": "test_terminal_failure_or_cancellation_never_qualifies"
        },
        {
          "class": "ShortcutEvidenceControls",
          "name": "test_ui_configured_input_rejects_consistently_coerced_native_results"
        },
        {
          "class": "WidgetRecoveryObservationTests",
          "name": "test_actual_event_fields_must_match_one_current_failed_render"
        },
        {
          "class": "WidgetRecoveryObservationTests",
          "name": "test_foreign_identity_generation_family_program_revision_render_and_process_are_rejected"
        },
        {
          "class": "WidgetRecoveryObservationTests",
          "name": "test_nonce_and_other_instance_changes_cannot_self_validate"
        },
        {
          "class": "WidgetRecoveryObservationTests",
          "name": "test_old_event_and_event_after_authored_failure_window_are_rejected"
        },
        {
          "class": "WidgetRecoveryObservationTests",
          "name": "test_passive_clock_expiry_cannot_satisfy_a_recover_callback"
        },
        {
          "class": "WidgetRecoveryObservationTests",
          "name": "test_widget_request_requires_its_fresh_ui_created_instance_and_exact_scope"
        }
      ],
      "declaredMethods": 22
    }
  ],
  "caseDirectories": [
    "test_build_phase_aggregation_requires_both_builds_and_ignores_cleanup",
    "test_external_termination_preserves_precompletion_checkpoint_and_partial_output_through_cleanup",
    "test_failed_minibuild_records_execution_without_starting_ai_or_ui",
    "test_keyboard_interrupt_keeps_child_cleanup_and_unfinished_receipt",
    "test_launch_failure_is_not_reported_as_an_executed_build",
    "test_nonzero_and_signal_exit_keep_failure_policy_without_inventing_timeout",
    "test_success_keeps_streamed_output_environment_and_completed_contract",
    "test_timeout_retains_partial_output_kills_child_and_preserves_minus_one"
  ],
  "originalSourceMethodCount": 32,
  "originalCommandsUnchanged": true,
  "executionPolicy": "Run the two original direct module commands serially. Preserve each raw return/log and continue after a nonzero module result only when source/tool/family/log/evidence custody remains safe. An infrastructure exception/timeout/custody failure aborts the remaining module; no test rewriting, rerun or failure masking.",
  "unittestVerdict": "Full raw-log review remains independent. Zero command exit/custody is not a32-test claim. Require both exact selected name sets,10+22 actual complete module summaries and no missing/skipped/extra/error/failure outcome.",
  "originalDurations": [
    {
      "name": "success",
      "methods": [
        "test_success_keeps_streamed_output_environment_and_completed_contract"
      ],
      "timeout": "Original command default 60 seconds"
    },
    {
      "name": "build aggregation",
      "methods": [
        "test_build_phase_aggregation_requires_both_builds_and_ignores_cleanup"
      ],
      "timeout": "Original command default 60 seconds for each"
    },
    {
      "name": "launch failure",
      "methods": [
        "test_launch_failure_is_not_reported_as_an_executed_build"
      ],
      "timeout": "Original command default 60 seconds, never entered"
    },
    {
      "name": "exit and signal",
      "methods": [
        "test_nonzero_and_signal_exit_keep_failure_policy_without_inventing_timeout"
      ],
      "timeout": "Original command default 60 seconds for each"
    },
    {
      "name": "timeouts",
      "methods": [
        "test_timeout_retains_partial_output_kills_child_and_preserves_minus_one"
      ],
      "timeout": "0.2 seconds each; original public -1 result and actual SIGKILL observation"
    },
    {
      "name": "KeyboardInterrupt",
      "methods": [
        "test_keyboard_interrupt_keeps_child_cleanup_and_unfinished_receipt"
      ],
      "timeout": "5-second observation and wait bounds; original child command20, child sleep30; original final driver wait can be unbounded after kill"
    },
    {
      "name": "external termination",
      "methods": [
        "test_external_termination_preserves_precompletion_checkpoint_and_partial_output_through_cleanup"
      ],
      "timeout": "5-second observation/wait, original command20, child sleep30; requires Root outer own-family/subreaper return"
    },
    {
      "name": "failed mini-build reporting",
      "methods": [
        "test_failed_minibuild_records_execution_without_starting_ai_or_ui"
      ],
      "timeout": "Original stub requires timeout3600 on mini-build.log; do not change it. An outer phase deadline remains separately proposed."
    }
  ],
  "originalChildBoundary": "The corrected original mini-build fixture exercises the mini-build unit case's real Python exit65 child, while all native calls remain original mocks. Its asserted3600 child argument stays exact; the separately proposed180-second outer module limit is retained as an observation/abort bound, not a rewrite of that original argument.",
  "expectedEffects": {
    "source": "No changes or extra files in source; all12 full bytes and physical tuples stay exact.",
    "retainedCases": "Eight original evidence case directories below evidence/paired-command-cases. Journals/logs and mocked acceptance/provenance output are retained, never rewritten by the outer runner.",
    "temporary": "Original TemporaryDirectory fixtures below owned TMPDIR. One test deliberately creates an internal symlink; no live temp traversal follows it. All temp entries should be removed by the original test cleanup at module return; any residue is observed and retained, not deleted by the controller.",
    "signals": "The original tests signal only their own driver/child. The outer subreaper/process-family helper handles adopted orphans; test process exit alone is not complete return.",
    "noNative": "No actual Git, Swift, build, simulator, native app/account/AppGroup, AX or Shortcuts action selected by these portable commands."
  },
  "proposedBounds": {
    "stage": {
      "combinedRAMBytes": 268435456,
      "wholeNamespaceBytes": 67108864,
      "stdoutBytes": 8388608,
      "stderrBytes": 1048576,
      "receiptReserveBytes": 8388608,
      "perFetchSeconds": 8,
      "checkedWholeSeconds": 240,
      "providerSeconds": 300
    },
    "execution": {
      "descendantRAMBytes": 536870912,
      "controllerAllowanceBytes": 134217728,
      "totalRAMForecastBytes": 671088640,
      "wholeNamespaceBytes": 67108864,
      "mergedLogBytes": 4194304,
      "perCaseFileBytes": 4194304,
      "caseEvidenceTotalBytes": 16777216,
      "caseEntryCap": 256,
      "receiptReserveBytes": 8388608,
      "perModuleSeconds": 180,
      "prospectiveWholeSeconds": 400,
      "providerSeconds": 450,
      "controllerAllowanceEnforced": "Sampled current controller RSS and self ru_maxrss at final custody; not a kernel memory quota.",
      "noSilentPredecessorBudgetClaim": "Explicitly replaces the installer controller's 2 GiB descendant/2 GiB incremental NEW/16 MiB log assumptions with 512 MiB descendant +128 MiB controller,64 MiB whole namespace and4 MiB logs for this12-file pure-Python closure. Original numerical values are not claimed unchanged."
    },
    "admission": {
      "inheritedProtocolSource": "69a7317d675c6d9f7a62a37abaed4ab3f8ce1a62",
      "osRAMReserveMinimum": 2147483648,
      "osDiskReserveMinimum": 2147483648,
      "ordinaryRAMMarginMinimum": 536870912,
      "ordinaryDiskMarginMinimum": 134217728,
      "ageSeconds": [
        -5,
        120
      ],
      "namedPeerReviewRequired": true,
      "phaseSpecificOwnFootprint": true,
      "notAReservation": true,
      "noSilentPredecessorFloorClaim": "The installer-specific fixed10 GiB RAM/fixed4 GiB disk margins are replaced by the already reviewed named-ledger protocol from69a731, with explicit phase footprint,>=2 GiB OS residuals and ordinary/peer margins. Root's new approval and fresh observations remain required."
    },
    "precision": "Explicit new proposed caps for this small pure-Python closure. Not inherited runtime acceptance or silently reduced original product deadlines. Original mechanism remains sampled, with prospective whole/provider deadlines and external named-ledger admission; no kernel quota, complete transient-process census or global-idle claim."
  },
  "originalControlDonors": {
    "runner": "c14ed05b318e5c8990dc85c3494d3e4dd8d23016",
    "stager": "9aed34f31527ca353046f92ea0a702576b077806",
    "source": "0ccb726793fdbf1614357920aed3840fc580f79d",
    "peer": "93da0cdc17e8a788acb2347b2c38725506ee4b57",
    "processAncestor": "93ee6c9fc41ab26ffafe5a3dbac880c43362465a",
    "historicalTSActualPeer": "032a45fae6efdad5ea966dd6226b38fcb50a4738"
  },
  "readiness": {
    "source": "SEALED_SOURCE_ONLY_REQUIRES_INDEPENDENT_PEER",
    "rootDevice": null,
    "rootInode": null,
    "materializationGit": null,
    "stageAdmission": null,
    "executionAdmission": null,
    "stage": "NOT_RUN",
    "modules": "NOT_RUN",
    "independentReturn": "NOT_RUN"
  }
}
'''
INPUTS_GIT="2cc937e8c67bcda3f609d8289a6d16d81d125dbc";SOURCE_CLOSURE_GIT="181d02dad1b2b5171816ddae7209b4e330a7ab99"
DEPENDENCIES=json.loads(r'''[{"path":"evidence/SOURCE-CLOSURE.json","git":"181d02dad1b2b5171816ddae7209b4e330a7ab99","bytes":25387,"sha256":"3a41ca5eb76e90285e920c3f59292431ebd8fb6d1be8507024802ee21b17f40d"},{"path":"controllers/run_original_portable32.py","git":"64bf07c3c5084fe0f601c7c0d5a3dc982b4dc7f5","bytes":32647,"sha256":"ec6bf1af9fec7aaa0118dc10313eca3f9bffde9a13739ca2b1b8d2c714a8b3f6"}]''')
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
def executable_observation(path,expected_resolved,expected_sha,expected_bytes=None):
 p=pathlib.Path(path);rp=p.resolve();assert str(rp)==expected_resolved
 s=rp.stat();assert stat.S_ISREG(s.st_mode) and (expected_bytes is None or s.st_size==expected_bytes)
 sha=filehash(rp);e=rp.stat()
 first=(s.st_dev,s.st_ino,s.st_uid,s.st_gid,s.st_mode,s.st_size,s.st_mtime_ns,s.st_ctime_ns)
 second=(e.st_dev,e.st_ino,e.st_uid,e.st_gid,e.st_mode,e.st_size,e.st_mtime_ns,e.st_ctime_ns)
 assert first==second and str(p.resolve())==str(rp) and sha==expected_sha
 return {"path":str(p),"resolved":str(rp),"dev":s.st_dev,"inode":s.st_ino,"uid":s.st_uid,"gid":s.st_gid,"mode":oct(stat.S_IMODE(s.st_mode)),"bytes":s.st_size,"mtime_ns":str(s.st_mtime_ns),"ctime_ns":str(s.st_ctime_ns),"sha256":sha}
def selected_python_observation():
 expected=python_expected;p=pathlib.Path(expected["requested"])
 assert sys.version==expected["version"] and tuple(sys.version_info[:3])==(3,12,3) and sys.flags.optimize==0
 assert pathlib.Path(sys.executable).resolve(strict=True)==pathlib.Path(expected["resolved"]) and os.access(p,os.X_OK)
 link=p.lstat();physical=p.resolve(strict=True).stat()
 for name,value in expected["link"].items():assert getattr(link,name)==value,"selected Python link tuple changed:"+name
 for name,value in expected["physical"].items():assert getattr(physical,name)==value,"selected Python binary tuple changed:"+name
 observation=executable_observation(expected["requested"],expected["resolved"],expected["sha256"],expected["bytes"])
 for name,value in expected["link"].items():assert getattr(p.lstat(),name)==value,"selected Python link changed during observation:"+name
 return {"binary":observation,"link":{k:str(getattr(link,k)) if k.endswith("_ns") else getattr(link,k) for k in expected["link"]},"version":sys.version}

def owned_directory(path):
 assert path.is_dir() and not path.is_symlink() and path.resolve()==path and path.lstat().st_uid==999
def source_inventory():
 rows=[]
 for parent,dirs,files in os.walk(SRC,followlinks=False):
  for name in sorted(dirs+files):
   assert len(rows)<512,"selected source membership cap512"
   p=pathlib.Path(parent)/name;s=p.lstat()
   rows.append({"path":p.relative_to(SRC).as_posix(),"kind":"directory" if stat.S_ISDIR(s.st_mode) else "file" if stat.S_ISREG(s.st_mode) else "other","uid":s.st_uid,"nlink":s.st_nlink,"symlink":stat.S_ISLNK(s.st_mode)})
 return sorted(rows,key=lambda x:x["path"])
def safe_relative(value):
 p=pathlib.PurePosixPath(value)
 assert value and not p.is_absolute() and p.as_posix()==value and all(x not in ("",".","..",".git") for x in p.parts) and "\x00" not in value
 return value
def receipt_parent_is_owned():
 try:
  if not root_created:return False
  for path,key in ((ROOT,"rootIdentity"),(EVID,"evidenceIdentity")):
   value=r.get(key)
   if value is None:return False
   observed=path.lstat()
   if not stat.S_ISDIR(observed.st_mode) or path.is_symlink() or path.resolve()!=path:return False
   if {"dev":observed.st_dev,"inode":observed.st_ino,"uid":observed.st_uid,"gid":observed.st_gid,"mode":oct(stat.S_IMODE(observed.st_mode))}!=value:return False
  return True
 except OSError:return False
def checkpoint(stage):
 assert receipt_parent_is_owned(),"owned namespace identity changed"
 elapsed=time.monotonic()-t0;used=allocated(ROOT);free=shutil.disk_usage(ROOT).free
 current_family=family();rss=process_memory()+sum(x["rssBytes"] for x in current_family)
 r["maximumObservedAllocatedBytes"]=max(r["maximumObservedAllocatedBytes"],used);r["maxSampledControllerAndFamilyRSSBytes"]=max(r["maxSampledControllerAndFamilyRSSBytes"],rss)
 r["resourceCheckpoints"].append({"at":now(),"stage":stage,"elapsedSeconds":elapsed,"allocatedBytes":used,"freeBytes":free,"controllerAndFamilyRSSBytes":rss})
 if elapsed>WHOLE_SECONDS:raise TimeoutError("checked240s materialization budget exceeded")
 if used+RECEIPT_RESERVE>NEW:raise RuntimeError("complete namespace plus receipt reserve exceeds64MiB")
 if free<DISK_MARGIN+RECEIPT_RESERVE:raise RuntimeError("disk margin unavailable")
 if rss>RAM:raise RuntimeError("sampled controller plus family RSS exceeds256MiB")
def closed_log(path,limit,closed):
 if not path.exists():return {"path":str(path),"capture":"MISSING"}
 if not closed:return {"path":str(path),"capture":"RETAINED_WITHOUT_FULL_CAPTURE","bytes":path.lstat().st_size}
 value=bounded_identity(path,limit)
 return {"path":str(path),"capture":"COMPLETE_STABLE" if "capture" not in value else value["capture"],**value}
def read_blob(expected):
 global proc,current
 sha=expected["git"];assert re.fullmatch("[0-9a-f]{40}",sha)
 if sha in payload_cache:
  body=payload_cache[sha];assert digest(body)=={k:expected[k] for k in ("bytes","git","sha256")}
  return body
 checkpoint("before-fetch-"+sha)
 assert not family(),"owned descendant remains before exact blob read"
 assert executable_observation(GH,GH_RESOLVED,GH_SHA256)==gh_before,"gh binary changed"
 stdout=FETCH/(sha+".json");stderr=FETCH/(sha+".stderr")
 assert not stdout.exists() and not stdout.is_symlink() and not stderr.exists() and not stderr.is_symlink()
 proc=None;current={"git":sha,"argv":[str(GH),"api","repos/davidpovarsky/hanlin-ai/git/blobs/"+sha],"started":now(),"returncode":None,"status":"IN_PROGRESS"}
 r["fetches"].append(current);command_start=time.monotonic()
 outfd=os.open(stdout,os.O_CREAT|os.O_EXCL|os.O_WRONLY|os.O_NOFOLLOW,0o600)
 errfd=os.open(stderr,os.O_CREAT|os.O_EXCL|os.O_WRONLY|os.O_NOFOLLOW,0o600)
 with os.fdopen(outfd,"wb",buffering=0) as out,os.fdopen(errfd,"wb",buffering=0) as err:
  proc=subprocess.Popen(current["argv"],cwd=ROOT,env=env,stdout=out,stderr=err,start_new_session=True)
  current["directPID"]=proc.pid;last_checkpoint=0
  while True:
   members=family();elapsed=time.monotonic()-command_start
   if "directIdentity" not in current:
    current["directIdentity"]=next((x.copy() for x in members if x["pid"]==proc.pid),None)
    if current["directIdentity"] is None:raise RuntimeError("direct gh birth identity unavailable")
   if stdout.stat().st_size>LOG_LIMIT or stderr.stat().st_size>STDERR_LIMIT:raise RuntimeError("bounded blob-delivery output exceeded")
   if elapsed>WORK_SECONDS:raise TimeoutError("exact blob read exceeded8s")
   if time.monotonic()-t0>WHOLE_SECONDS:raise TimeoutError("checked240s materialization budget reached")
   if elapsed-last_checkpoint>=2 or last_checkpoint==0:checkpoint("fetch-"+sha);last_checkpoint=elapsed
   rc=proc.poll();reap_adopted(proc.pid)
   if rc is not None:current["returncode"]=rc;break
   time.sleep(.2)
  drain_deadline=min(t0+WHOLE_SECONDS,time.monotonic()+10)
  while time.monotonic()<drain_deadline:
   reap_adopted(proc.pid)
   if not family():break
   time.sleep(.2)
  if family():raise RuntimeError("gh returned with descendants retained")
  current["descendantReturnSamples"]=[]
  for _ in range(2):
   reap_adopted(proc.pid);members=family();current["descendantReturnSamples"].append({"at":now(),"members":members})
   if members:raise RuntimeError("gh descendant return sample nonempty")
   time.sleep(.2)
 current["stdout"]=closed_log(stdout,LOG_LIMIT,True);current["stderr"]=closed_log(stderr,STDERR_LIMIT,True)
 assert current["stdout"]["capture"]==current["stderr"]["capture"]=="COMPLETE_STABLE","blob delivery output capture incomplete"
 assert current["returncode"]==0,"exact authorized Git-blob fetch returned nonzero"
 raw=stdout.read_bytes();assert digest(raw)=={k:current["stdout"][k] for k in ("bytes","git","sha256")}
 response=json.loads(raw)
 assert response["sha"]==sha and response["size"]==expected["bytes"] and response["encoding"]=="base64"
 body=base64.b64decode(response["content"].encode("ascii").replace(b"\n",b""),validate=True)
 assert digest(body)=={k:expected[k] for k in ("bytes","git","sha256")},"Git source body identity mismatch"
 assert bounded_identity(stdout,LOG_LIMIT)=={k:v for k,v in current["stdout"].items() if k not in ("path","capture")},"source response changed during decode"
 current["payloadIdentity"]=digest(body);current["status"]="EXACT_BLOB_READ_AND_FAMILY_RETURNED";current["finished"]=now();current["elapsedSeconds"]=time.monotonic()-command_start
 payload_cache[sha]=body;checkpoint("after-fetch-"+sha)
 return body
if sys.flags.optimize!=0:raise SystemExit("normal nonoptimized Python required")
assert os.getuid()==os.geteuid()==999
assert GH_RESOLVED is not None and GH_SHA256 is not None,"Root must qualify actual original gh path/SHA before materialization"
inputs=json.loads(INPUTS_TEXT);assert digest(INPUTS_TEXT.encode())["git"]==INPUTS_GIT
assert inputs["root"]==str(ROOT) and inputs["sourceBasis"]["baseCommit"]=="940c6d3116b6f6fb1a335d32f705a45976969d8d"
assert inputs["sourceBasis"]["baseTree"]=="92e26ea70d5d1b57e19f3b3488314f7cee82d351" and inputs["sourceBasis"]["overlays"]==[]
assert len(inputs["sourceFiles"])==12 and sum(x["bytes"] for x in inputs["sourceFiles"])==652696
assert len({x["path"] for x in inputs["sourceFiles"]})==12 and all(x["gitMode"]=="100644" for x in inputs["sourceFiles"])
for item in inputs["sourceFiles"]:safe_relative(item["path"])
for item in DEPENDENCIES:safe_relative(item["path"])
assert set(inputs["sourceDirectories"])=={""}|{parent.as_posix() for item in inputs["sourceFiles"] for parent in pathlib.PurePosixPath(item["path"]).parents if parent.as_posix()!="."}
assert len(inputs["sourceDirectories"])==13
assert len(DEPENDENCIES)==2 and {x["path"] for x in DEPENDENCIES}=={"evidence/SOURCE-CLOSURE.json","controllers/run_original_portable32.py"}
python_raw=inputs["pythonTool"]["rawObservation"].encode();assert digest(python_raw)==inputs["pythonTool"]["originalObservation"]
python_expected=json.loads(python_raw)
assert python_expected["requested"]=="/usr/bin/python3" and python_expected["resolved"]=="/usr/bin/python3.12" and python_expected["uid"]==999 and python_expected["optimization"]==0 and python_expected["stableRead"] is True
assert {k:python_expected[k] for k in ("bytes","sha256","version")}=={k:inputs["pythonTool"][k] for k in ("bytes","sha256","version")}
python_before=selected_python_observation()
assert ROOT.parent.is_dir() and not ROOT.parent.is_symlink() and ROOT.parent.resolve()==ROOT.parent and os.access(ROOT.parent,os.W_OK|os.X_OK)
for name in ("st_dev","st_ino","st_mode","st_uid","st_gid"):assert getattr(ROOT.parent.lstat(),name)==python_expected["parentPhysical"][name],"proposed root parent identity changed"
assert not ROOT.exists() and not ROOT.is_symlink(),"proposed root already exists; no overwrite or resume"
for parent in [ROOT.parent,*ROOT.parent.parents]:assert not os.path.lexists(parent/".git")
admission=json.loads(RUNTIME_ADMISSION_TEXT)
assert admission["phase"]==PHASE and admission["root"]==str(ROOT) and admission["sourceCommit"]==inputs["sourceBasis"]["baseCommit"] and admission["inputsGit"]==INPUTS_GIT
observed=datetime.datetime.fromisoformat(admission["observedAtUTC"].replace("Z","+00:00"))
age=(datetime.datetime.now(datetime.timezone.utc)-observed).total_seconds()
assert -5<=age<=120 and admission["authority"] and admission["namedPeerReviewComplete"] is True
assert admission["ownRAMBytes"]==RAM and admission["ownNEWBytes"]==NEW
assert admission["osRAMReserveBytes"]>=OS_RESERVE and admission["osDiskReserveBytes"]>=OS_RESERVE
assert admission["ordinaryRAMMarginBytes"]>=536870912 and admission["ordinaryDiskMarginBytes"]>=134217728
for peer in admission["peers"]:
 assert peer["name"] and peer["authority"] and type(peer["ramBytes"]) is int and type(peer["newBytes"]) is int and peer["ramBytes"]>=0 and peer["newBytes"]>=0
required_ram=RAM+admission["osRAMReserveBytes"]+admission["ordinaryRAMMarginBytes"]+sum(x["ramBytes"] for x in admission["peers"])
required_disk=NEW+admission["osDiskReserveBytes"]+admission["ordinaryDiskMarginBytes"]+sum(x["newBytes"] for x in admission["peers"])
DISK_MARGIN=required_disk-NEW
mem=int(next(x.split()[1] for x in pathlib.Path("/proc/meminfo").read_text().splitlines() if x.startswith("MemAvailable:")))*1024
free=shutil.disk_usage(ROOT.parent).free;assert mem>=required_ram and free>=required_disk
gh_before=executable_observation(GH,GH_RESOLVED,GH_SHA256,inputs["gitDelivery"]["bytes"])
assert not any(os.environ.get(x) for x in [*inputs["environmentRefusals"],"PYTHONOPTIMIZE"])
libc=ctypes.CDLL(None,use_errno=True);assert libc.prctl(36,1,0,0,0)==0
subreaper=ctypes.c_int(0);assert libc.prctl(37,ctypes.byref(subreaper),0,0,0)==0 and subreaper.value==1
proc=None;current=None;payload_cache={};lockfd=None;lock_acquired=False;root_created=False;t0=time.monotonic()
r={"schema":"hanlin-portable32-exact12-materialization.v1","phase":PHASE,"status":"IN_PROGRESS","started":now(),"uid":os.getuid(),"euid":os.geteuid(),"baseSourceCommit":inputs["sourceBasis"]["baseCommit"],"baseSourceTree":inputs["sourceBasis"]["baseTree"],"sourceOverlays":inputs["sourceBasis"]["overlays"],"sourcePeer":inputs["sourceBasis"]["correctedSourcePeer"],"inputsGit":INPUTS_GIT,"sourceClosureGit":SOURCE_CLOSURE_GIT,"controller":{**procrows()[OWN],"subreaper":True,"pythonOptimize":sys.flags.optimize,"pythonVersion":sys.version},"root":str(ROOT),"sourceRoot":str(SRC),"checkoutOrIndexClaim":False,"productProducerExecuted":False,"testsExecuted":False,"compilerExecuted":False,"HOMEReassigned":False,"explicitNetworkMaterialization":True,"originalCustodyDonor":"9aed34f31527ca353046f92ea0a702576b077806","adaptedCustodyWrapper":True,"admission":admission,"entry":{"memoryAvailableBytes":mem,"freeBytes":free},"limits":{"proposedCombinedRAMBytes":RAM,"proposedWholeNamespaceBytes":NEW,"requiredRAMBytes":required_ram,"requiredDiskBytes":required_disk,"diskMarginBytes":DISK_MARGIN,"perExactFetchSeconds":WORK_SECONDS,"checkedWholeSeconds":WHOLE_SECONDS,"providerSeconds":300,"hardWholeDeadline":False,"hardKernelQuota":False,"sampledNotContinuousPeak":True,"stdoutLimitBytes":LOG_LIMIT,"stderrLimitBytes":STDERR_LIMIT,"receiptReserveBytes":RECEIPT_RESERVE},"ghBefore":gh_before,"pythonBefore":python_before,"pythonObservationRecord":digest(python_raw),"files":[],"dependencies":[],"fetches":[],"errors":[],"resourceCheckpoints":[],"maximumObservedAllocatedBytes":0,"maxSampledControllerAndFamilyRSSBytes":0,"originalCompilerWritesAllowed":False,"partialFailurePolicy":"Retain all owned files/logs; no cleanup, overwrite, implicit retry or repair."}
try:
 ROOT.mkdir(mode=0o700);root_created=True;owned_directory(ROOT)
 birth=ROOT.lstat();r["rootIdentity"]={"dev":birth.st_dev,"inode":birth.st_ino,"uid":birth.st_uid,"gid":birth.st_gid,"mode":oct(stat.S_IMODE(birth.st_mode))}
 for name in ("source","evidence","controllers","tmp","delivery-tmp","delivery-cache","evidence/paired-command-cases"):(ROOT/name).mkdir(mode=0o700)
 evidence_birth=EVID.lstat();r["evidenceIdentity"]={"dev":evidence_birth.st_dev,"inode":evidence_birth.st_ino,"uid":evidence_birth.st_uid,"gid":evidence_birth.st_gid,"mode":oct(stat.S_IMODE(evidence_birth.st_mode))}
 FETCH.mkdir(mode=0o700)
 for rel in sorted((x for x in inputs["sourceDirectories"] if x),key=lambda x:(x.count("/"),x)):
  p=SRC/rel;p.mkdir(mode=0o700);owned_directory(p)
 create(EVID/"EXECUTION-INPUTS.json",INPUTS_TEXT.encode())
 create(EVID/"PYTHON-OBSERVATION.json",python_raw)
 lockfd=os.open(EVID/"materialization.lock",os.O_CREAT|os.O_EXCL|os.O_RDWR|os.O_NOFOLLOW,0o600)
 fcntl.flock(lockfd,fcntl.LOCK_EX|fcntl.LOCK_NB);lock_acquired=True
 env=os.environ.copy();env.update({"TMPDIR":str(ROOT/"delivery-tmp"),"XDG_CACHE_HOME":str(ROOT/"delivery-cache"),"GH_PROMPT_DISABLED":"1","GH_HOST":"github.com","NO_COLOR":"1"})
 # Existing gh authentication/configuration is read through the current account; no credentials are copied or rewritten.
 r["explicitEnvironment"]={k:env[k] for k in ("TMPDIR","XDG_CACHE_HOME","GH_PROMPT_DISABLED","GH_HOST","NO_COLOR")}
 for expected in DEPENDENCIES:
  body=read_blob(expected);p=ROOT/expected["path"];create(p,body)
  actual=bounded_identity(p,expected["bytes"]);assert "capture" not in actual and {k:actual[k] for k in ("bytes","git","sha256")}=={k:expected[k] for k in ("bytes","git","sha256")}
  r["dependencies"].append({"path":expected["path"],"actual":actual})
 for expected in inputs["sourceFiles"]:
  body=read_blob(expected);p=SRC/expected["path"];create(p,body)
  actual=bounded_identity(p,expected["bytes"]);assert "capture" not in actual and actual["uid"]==999 and actual["mode"]=="0o600"
  assert {k:actual[k] for k in ("bytes","git","sha256")}=={k:expected[k] for k in ("bytes","git","sha256")}
  r["files"].append({"path":expected["path"],"expectedGitMode":expected["gitMode"],"overlay":expected["overlay"],"actual":actual})
  checkpoint("wrote-"+expected["path"])
 r["status"]="MATERIALIZED_PENDING_FINAL_CUSTODY"
except BaseException as exc:
 r["errors"].append(type(exc).__name__+": "+str(exc));r["status"]="MATERIALIZATION_FAILED_OR_CUSTODY_INCOMPLETE"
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
   except subprocess.TimeoutExpired:r["errors"].append("direct gh did not return")
  except BaseException as cleanup_exc:r["errors"].append("owned cleanup: "+type(cleanup_exc).__name__+": "+str(cleanup_exc))
finally:
 r["ownLockAcquired"]=lock_acquired;r["ownLockReleased"]=False;r["lockDescriptorClosed"]=False;r["wholeFamilyCurrentlyAbsent"]=False;r["rootCreated"]=root_created
 try:
  try:
   samples=[]
   for _ in range(2):
    if proc is not None:proc.poll();reap_adopted(proc.pid)
    members=family();samples.append({"at":now(),"members":members});time.sleep(.2)
   r["finalDescendantReturnSamples"]=samples;r["remainingOwnedDescendants"]=family()
   r["wholeFamilyCurrentlyAbsent"]=all(not x["members"] for x in samples) and not r["remainingOwnedDescendants"]
   if not r["wholeFamilyCurrentlyAbsent"]:r["errors"].append("owned descendants not proven absent")
  except BaseException as exc:r["errors"].append("process observation: "+type(exc).__name__+": "+str(exc))
  if root_created:
   try:
    assert receipt_parent_is_owned(),"created root/evidence identity changed"
    r["after"]={x["path"]:bounded_identity(SRC/x["path"],x["bytes"]) for x in inputs["sourceFiles"]}
    r["sourceFiles"]=sum("capture" not in x for x in r["after"].values());r["sourceBytes"]=sum(x.get("bytes",0) for x in r["after"].values() if "capture" not in x)
    r["sourceInventory"]=source_inventory();expected_members={**{path:"directory" for path in inputs["sourceDirectories"] if path},**{x["path"]:"file" for x in inputs["sourceFiles"]}}
    r["sourceMembership12Exact"]={x["path"]:x["kind"] for x in r["sourceInventory"]}==expected_members and all(x["uid"]==999 and not x["symlink"] and (x["kind"]!="file" or x["nlink"]==1) for x in r["sourceInventory"])
    r["all12BytesExact"]=all("capture" not in r["after"][x["path"]] and {k:r["after"][x["path"]][k] for k in ("bytes","git","sha256")}=={k:x[k] for k in ("bytes","git","sha256")} for x in inputs["sourceFiles"])
    r["allWrittenSourceTuplesUnchanged"]=all(r["after"][x["path"]]==x["actual"] for x in r["files"])
    r["dependenciesAfter"]={x["path"]:bounded_identity(ROOT/x["path"],x["bytes"]) for x in DEPENDENCIES}
    r["dependenciesExact"]=all("capture" not in r["dependenciesAfter"][x["path"]] and {k:r["dependenciesAfter"][x["path"]][k] for k in ("bytes","git","sha256")}=={k:x[k] for k in ("bytes","git","sha256")} for x in DEPENDENCIES)
    r["inputExact"]=bounded_identity(EVID/"EXECUTION-INPUTS.json",len(INPUTS_TEXT.encode()))["git"]==INPUTS_GIT
    r["ghAfter"]=executable_observation(GH,GH_RESOLVED,GH_SHA256)
    r["pythonAfter"]=selected_python_observation()
    r["pythonRecordAfter"]=bounded_identity(EVID/"PYTHON-OBSERVATION.json",len(python_raw))
    r["pythonRecordExact"]={k:r["pythonRecordAfter"][k] for k in ("bytes","git","sha256")}==digest(python_raw)
    r["toolsPreserved"]=r["ghAfter"]==r["ghBefore"] and r["pythonAfter"]==r["pythonBefore"]
    r["auxiliaryDirectoriesEmpty"]=all(not any((ROOT/name).iterdir()) for name in ("tmp","evidence/paired-command-cases"))
    end_root=ROOT.lstat();r["rootIdentityAfter"]={"dev":end_root.st_dev,"inode":end_root.st_ino,"uid":end_root.st_uid,"gid":end_root.st_gid,"mode":oct(stat.S_IMODE(end_root.st_mode))}
    assert r["rootIdentityAfter"]==r["rootIdentity"],"creation-time root identity changed"
    for item in r["fetches"]:
     item["stdout"]=closed_log(FETCH/(item["git"]+".json"),LOG_LIMIT,r["wholeFamilyCurrentlyAbsent"])
     item["stderr"]=closed_log(FETCH/(item["git"]+".stderr"),STDERR_LIMIT,r["wholeFamilyCurrentlyAbsent"])
    checkpoint("terminal-before-receipt")
    r["terminalBudgetWithReceiptReservePassed"]=True
   except BaseException as exc:r["errors"].append("final custody: "+type(exc).__name__+": "+str(exc))
 finally:
  try:
   if lock_acquired:fcntl.flock(lockfd,fcntl.LOCK_UN);r["ownLockReleased"]=True
  except BaseException as exc:r["errors"].append("unlock: "+type(exc).__name__+": "+str(exc))
  finally:
   try:
    if lockfd is not None:os.close(lockfd);r["lockDescriptorClosed"]=True
   except BaseException as exc:r["errors"].append("close lock: "+type(exc).__name__+": "+str(exc))
 r["finished"]=now();r["elapsedSeconds"]=time.monotonic()-t0
 if r["elapsedSeconds"]>WHOLE_SECONDS:r["errors"].append("checked240s materialization budget exceeded during closure")
 r["knownProcessIdentities"]=[{"pid":pid,"startTicks":ticks,"last":v} for (pid,ticks),v in known.items()]
 r["controllerReturn"]="REQUIRES_INDEPENDENT_POSTFLIGHT"
 good=(len(r["files"])==12 and len(r["dependencies"])==len(DEPENDENCIES) and r.get("sourceFiles")==12 and r.get("sourceBytes")==652696 and r.get("sourceMembership12Exact") and r.get("all12BytesExact") and r.get("allWrittenSourceTuplesUnchanged") and r.get("dependenciesExact") and r.get("inputExact") and r.get("pythonRecordExact") and r.get("toolsPreserved") and r.get("auxiliaryDirectoriesEmpty") and r.get("terminalBudgetWithReceiptReservePassed") and r["wholeFamilyCurrentlyAbsent"] and r["ownLockAcquired"] and r["ownLockReleased"] and r["lockDescriptorClosed"] and not r["errors"] and all(x.get("status")=="EXACT_BLOB_READ_AND_FAMILY_RETURNED" and x["stdout"].get("capture")==x["stderr"].get("capture")=="COMPLETE_STABLE" for x in r["fetches"]))
 r["status"]="MATERIALIZED_EXACT12_PORTABLE32_NOT_RUN" if good else "MATERIALIZATION_FAILED_OR_CUSTODY_INCOMPLETE"
 body=(json.dumps(r,ensure_ascii=False,indent=2,sort_keys=True)+"\n").encode()
 if len(body)>RECEIPT_RESERVE or not receipt_parent_is_owned():
  print(json.dumps({"status":"RECEIPT_UNAVAILABLE_CUSTODY_INCOMPLETE","receiptBytes":len(body),"receiptWritten":False,"rootCreated":root_created,"controller":r["controller"],"knownProcessIdentityCount":len(known),"wholeFamilyCurrentlyAbsent":r["wholeFamilyCurrentlyAbsent"],"ownLockReleased":r["ownLockReleased"],"lockDescriptorClosed":r["lockDescriptorClosed"],"errors":r["errors"]},ensure_ascii=False));raise SystemExit(1)
 create(RESULT,body)
 print(json.dumps({"receiptPath":str(RESULT),"receiptIdentity":digest(body),"status":r["status"],"controller":r["controller"],"sourceFiles":r.get("sourceFiles"),"sourceBytes":r.get("sourceBytes"),"fetchedUniqueBlobs":len(r["fetches"]),"elapsedSeconds":r["elapsedSeconds"],"familyAbsent":r["wholeFamilyCurrentlyAbsent"],"maxSampledControllerAndFamilyRSSBytes":r["maxSampledControllerAndFamilyRSSBytes"],"maximumObservedAllocatedBytes":r["maximumObservedAllocatedBytes"],"errors":r["errors"]},ensure_ascii=False))
if r["status"]!="MATERIALIZED_EXACT12_PORTABLE32_NOT_RUN":raise SystemExit(1)
