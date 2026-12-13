import os,sys,json,pathlib,hashlib,stat,subprocess,time,datetime,signal,ctypes,fcntl,shutil,resource,base64,re
# Adapted accepted absent-only custody wrapper. It copies nine closed original inputs and reads two exact Git bodies; no original method or producer is invoked.
ROOT=pathlib.Path("/mnt/development/projects/worktrees/hanlin-validator-publication-one-uid999-3be487f3-01")
SRC=ROOT/"source";EVID=ROOT/"evidence";FETCH=EVID/"fetch";RESULT=EVID/"materialization.json"
GH=pathlib.Path("/usr/bin/gh");GH_RESOLVED="/usr/bin/gh";GH_SHA256="8b9e0e460b7373a42296b83d2683b12af7f2c6e0c7007d01252fc066acbf83cb"
PYTHON=pathlib.Path("/usr/bin/python3")
RAM=268435456;NEW=16777216;ENTRY_RAM=1073741824;DISK_MARGIN=1073741824
WORK_SECONDS=8;WHOLE_SECONDS=35;LOG_LIMIT=1048576;STDERR_LIMIT=262144;RECEIPT_RESERVE=1048576
INPUTS_TEXT="{\n  \"schema\": \"hanlin-original-one-validator-inputs.v1\",\n  \"status\": \"SOURCE_ONLY_ORIGINAL_ONE_NOT_RUN\",\n  \"repository\": \"davidpovarsky/hanlin-ai\",\n  \"root\": \"/mnt/development/projects/worktrees/hanlin-validator-publication-one-uid999-3be487f3-01\",\n  \"sourceBasis\": {\n    \"closedOriginalTenCommit\": \"860264fc9331cd5cad4a6b785cb6c3d53f3d1dbc\",\n    \"closedOriginalTenTree\": \"4cbd8683b8e8731693ca6e50e2a6e3f60f4f6ad0\",\n    \"originalTenReceipt\": \"4209b05fbcda79499ec6f15f76a997c0799d398e\",\n    \"originalTenReturn\": \"98f483f299ce3166985adffb646a1eb076786d8d\",\n    \"originalFailedPeer\": \"e9d778bb5f8bfb10de31124cac0b39d89f771de0\",\n    \"frozenElevenFilePlan\": \"520686415e4bea88bb7e74bba22aec08aaaa3c87\",\n    \"lastQualifiedSourceReceiving\": \"979c6eefdd67157100e53a30a1a37e9e521b3d76\",\n    \"RootReportedEvidenceOnlySuccessor\": \"212387eac57f693ce7fa0007bb45ea12db3f8666\",\n    \"actualIntegratedCandidateCommit\": null,\n    \"overlays\": [\n      {\n        \"path\": \"Scripts/SDK/tests/test_system_extension_targets.py\",\n        \"preimage\": \"a1b9359d07bc299bd1100ae6eff1eb7f7aa99bc2\",\n        \"postimage\": \"c40ec3862b79c61d215af7c7f2c6a3435febc7f0\",\n        \"source\": \"0bdcbac542815a6bdc65ea6cb5d72601cfcbc7c9\",\n        \"peer\": \"1e206727dfbcfa5e2adb7985213fa4a3267bf7b7\"\n      }\n    ],\n    \"interpretation\": \"Fresh current605 branch/commit and eleven full scoped trees join all eleven repository paths. Only the corrected c40 fixture is a candidate overlay; publisher6a461 is current. This source-contract run is not Main/SQC semantic adoption or configured-host acceptance.\",\n    \"actualReceivingCommit\": \"60507b10d2c8205d8ec32a9753d908ebc37d618b\",\n    \"actualReceivingTree\": \"1656c2ead0c5fddac0d3c35ad671cb1edad2d46b\",\n    \"receivingRef\": \"refs/heads/proposal/rich-share-original-source-20261213-3be487f3\",\n    \"publisherNowCurrent\": {\n      \"path\": \"AI_HLY/Downstream/ScriptingPlatform/HanlinScriptingPlatform.swift\",\n      \"preimage\": \"ef2a06c445ea6c29ff3a0f8e56e1f4bf58b953c4\",\n      \"postimage\": \"6a461028a26706e67961a235f4c4cc7678762e39\",\n      \"source\": \"5e40f4eb5bc5f2bc606fdb86cb87e427b84e445b\",\n      \"peer\": \"d44e50f215e956e8f5870a1f2811c5e8aa2f72a2\",\n      \"inverse\": \"59c2cc1c8a7efcb66437b32552a80e76c5746531\"\n    }\n  },\n  \"sourceFiles\": [\n    {\n      \"path\": \"Scripts/SDK/tests/test_system_extension_targets.py\",\n      \"git\": \"c40ec3862b79c61d215af7c7f2c6a3435febc7f0\",\n      \"bytes\": 16446,\n      \"sha256\": \"41e55e161b793c9cc2916d485ada3080ffff465e06ab952a5b08e3cdba627aa5\",\n      \"gitMode\": \"100644\",\n      \"origin\": \"EXACT_REVIEWED_FIXTURE_GIT\"\n    },\n    {\n      \"path\": \"Scripts/SDK/update_project.py\",\n      \"git\": \"47db0d76467d53c62b8ba96d6d4decc3f5aeaf03\",\n      \"bytes\": 43612,\n      \"sha256\": \"c526b8a168a34d6ee0ee730ff64f373f97e0659f97952d3d9be0f5502dc2d56c\",\n      \"gitMode\": \"100644\",\n      \"origin\": \"EXACT_RETAINED_ORIGINAL_COPY\",\n      \"retained\": {\n        \"path\": \"/mnt/development/projects/worktrees/hanlin-share-validator-ten-uid999-3be487f3-01/source/Scripts/SDK/update_project.py\",\n        \"physical\": {\n          \"dev\": 2049,\n          \"inode\": 9024779,\n          \"uid\": 999,\n          \"gid\": 1003,\n          \"mode\": \"0o600\",\n          \"mtime_ns\": \"1797157817056179481\",\n          \"ctime_ns\": \"1797157817056179481\",\n          \"allocatedBytes\": 45056,\n          \"bytes\": 43612,\n          \"git\": \"47db0d76467d53c62b8ba96d6d4decc3f5aeaf03\",\n          \"sha256\": \"c526b8a168a34d6ee0ee730ff64f373f97e0659f97952d3d9be0f5502dc2d56c\"\n        }\n      }\n    },\n    {\n      \"path\": \"Scripts/ProductSplit/extension_inventory.py\",\n      \"git\": \"f13116eae553fe5bca6ed98bd12dbf8b6c0588d0\",\n      \"bytes\": 4427,\n      \"sha256\": \"020031dea84ec3e5b5f09e399807b9fc1ea594c5bc0b7053b1fcade17cf4e3b0\",\n      \"gitMode\": \"100644\",\n      \"origin\": \"EXACT_RETAINED_ORIGINAL_COPY\",\n      \"retained\": {\n        \"path\": \"/mnt/development/projects/worktrees/hanlin-share-validator-ten-uid999-3be487f3-01/source/Scripts/ProductSplit/extension_inventory.py\",\n        \"physical\": {\n          \"dev\": 2049,\n          \"inode\": 9024775,\n          \"uid\": 999,\n          \"gid\": 1003,\n          \"mode\": \"0o600\",\n          \"mtime_ns\": \"1797157816931670807\",\n          \"ctime_ns\": \"1797157816931670807\",\n          \"allocatedBytes\": 8192,\n          \"bytes\": 4427,\n          \"git\": \"f13116eae553fe5bca6ed98bd12dbf8b6c0588d0\",\n          \"sha256\": \"020031dea84ec3e5b5f09e399807b9fc1ea594c5bc0b7053b1fcade17cf4e3b0\"\n        }\n      }\n    },\n    {\n      \"path\": \"Scripts/CI/IntegrationValidation/project_graph.py\",\n      \"git\": \"4c9f175b12098eb488ec23968073a28d89072d9c\",\n      \"bytes\": 26577,\n      \"sha256\": \"220b74fb2a866067c6427ac085612d9baa47cf741fd687078bd7f0fce0c8dcb6\",\n      \"gitMode\": \"100644\",\n      \"origin\": \"EXACT_RETAINED_ORIGINAL_COPY\",\n      \"retained\": {\n        \"path\": \"/mnt/development/projects/worktrees/hanlin-share-validator-ten-uid999-3be487f3-01/source/Scripts/CI/IntegrationValidation/project_graph.py\",\n        \"physical\": {\n          \"dev\": 2049,\n          \"inode\": 9800386,\n          \"uid\": 999,\n          \"gid\": 1003,\n          \"mode\": \"0o600\",\n          \"mtime_ns\": \"1797157836476678104\",\n          \"ctime_ns\": \"1797157836476678104\",\n          \"allocatedBytes\": 28672,\n          \"bytes\": 26577,\n          \"git\": \"4c9f175b12098eb488ec23968073a28d89072d9c\",\n          \"sha256\": \"220b74fb2a866067c6427ac085612d9baa47cf741fd687078bd7f0fce0c8dcb6\"\n        }\n      }\n    },\n    {\n      \"path\": \"Scripts/ProductSplit/register_miniapps_bundle.py\",\n      \"git\": \"09596fadb119ee3374083d22373750d4ff62ed02\",\n      \"bytes\": 11848,\n      \"sha256\": \"7bb770d5e0dd30e1db9e1744a217ff66873c5a199a856e77a24b12ec1271e45a\",\n      \"gitMode\": \"100644\",\n      \"origin\": \"EXACT_RETAINED_ORIGINAL_COPY\",\n      \"retained\": {\n        \"path\": \"/mnt/development/projects/worktrees/hanlin-share-validator-ten-uid999-3be487f3-01/source/Scripts/ProductSplit/register_miniapps_bundle.py\",\n        \"physical\": {\n          \"dev\": 2049,\n          \"inode\": 9024823,\n          \"uid\": 999,\n          \"gid\": 1003,\n          \"mode\": \"0o600\",\n          \"mtime_ns\": \"1797157837688566442\",\n          \"ctime_ns\": \"1797157837688566442\",\n          \"allocatedBytes\": 12288,\n          \"bytes\": 11848,\n          \"git\": \"09596fadb119ee3374083d22373750d4ff62ed02\",\n          \"sha256\": \"7bb770d5e0dd30e1db9e1744a217ff66873c5a199a856e77a24b12ec1271e45a\"\n        }\n      }\n    },\n    {\n      \"path\": \"Scripts/ProductSplit/verify_targets.py\",\n      \"git\": \"d9d7092c8fc4ffc8b606d48218b232e6070a6b26\",\n      \"bytes\": 15726,\n      \"sha256\": \"8aeb6df89e6a161718740e4df2b3c04e43c0361ae5c6bdfb870440785f599a99\",\n      \"gitMode\": \"100644\",\n      \"origin\": \"EXACT_RETAINED_ORIGINAL_COPY\",\n      \"retained\": {\n        \"path\": \"/mnt/development/projects/worktrees/hanlin-share-validator-ten-uid999-3be487f3-01/source/Scripts/ProductSplit/verify_targets.py\",\n        \"physical\": {\n          \"dev\": 2049,\n          \"inode\": 9024825,\n          \"uid\": 999,\n          \"gid\": 1003,\n          \"mode\": \"0o600\",\n          \"mtime_ns\": \"1797157838856899338\",\n          \"ctime_ns\": \"1797157838856899338\",\n          \"allocatedBytes\": 16384,\n          \"bytes\": 15726,\n          \"git\": \"d9d7092c8fc4ffc8b606d48218b232e6070a6b26\",\n          \"sha256\": \"8aeb6df89e6a161718740e4df2b3c04e43c0361ae5c6bdfb870440785f599a99\"\n        }\n      }\n    },\n    {\n      \"path\": \"AI_HLY.xcodeproj/project.pbxproj\",\n      \"git\": \"f8b85a27b995bd8aebd2560f95725a25cd4195bc\",\n      \"bytes\": 292726,\n      \"sha256\": \"9df8ddf4419df71b8eef31e29fa399b907324c025cfdb5c8ec6791187c9687d8\",\n      \"gitMode\": \"100644\",\n      \"origin\": \"EXACT_RETAINED_ORIGINAL_COPY\",\n      \"retained\": {\n        \"path\": \"/mnt/development/projects/worktrees/hanlin-share-validator-ten-uid999-3be487f3-01/source/AI_HLY.xcodeproj/project.pbxproj\",\n        \"physical\": {\n          \"dev\": 2049,\n          \"inode\": 7712636,\n          \"uid\": 999,\n          \"gid\": 1003,\n          \"mode\": \"0o600\",\n          \"mtime_ns\": \"1797157782286049570\",\n          \"ctime_ns\": \"1797157782286049570\",\n          \"allocatedBytes\": 294912,\n          \"bytes\": 292726,\n          \"git\": \"f8b85a27b995bd8aebd2560f95725a25cd4195bc\",\n          \"sha256\": \"9df8ddf4419df71b8eef31e29fa399b907324c025cfdb5c8ec6791187c9687d8\"\n        }\n      }\n    },\n    {\n      \"path\": \"AI_HLY/Downstream/ScriptingPlatform/HanlinMiniAppSpotlightIndex.swift\",\n      \"git\": \"261f6dcda198282dacc02952277e949c5bf13fbd\",\n      \"bytes\": 18547,\n      \"sha256\": \"f2ca8b3b2452d1791fc407b21edb300a529f601f75be2401351d3bd2aed0b1a9\",\n      \"gitMode\": \"100644\",\n      \"origin\": \"EXACT_RETAINED_ORIGINAL_COPY\",\n      \"retained\": {\n        \"path\": \"/mnt/development/projects/worktrees/hanlin-share-validator-ten-uid999-3be487f3-01/source/AI_HLY/Downstream/ScriptingPlatform/HanlinMiniAppSpotlightIndex.swift\",\n        \"physical\": {\n          \"dev\": 2049,\n          \"inode\": 9800134,\n          \"uid\": 999,\n          \"gid\": 1003,\n          \"mode\": \"0o600\",\n          \"mtime_ns\": \"1797157805436266240\",\n          \"ctime_ns\": \"1797157805436266240\",\n          \"allocatedBytes\": 20480,\n          \"bytes\": 18547,\n          \"git\": \"261f6dcda198282dacc02952277e949c5bf13fbd\",\n          \"sha256\": \"f2ca8b3b2452d1791fc407b21edb300a529f601f75be2401351d3bd2aed0b1a9\"\n        }\n      }\n    },\n    {\n      \"path\": \"AI_HLY/Downstream/ScriptingPlatform/HanlinScriptingPlatform.swift\",\n      \"git\": \"6a461028a26706e67961a235f4c4cc7678762e39\",\n      \"bytes\": 187516,\n      \"sha256\": \"2cbdec05f34ffe5a9e7926eb5c3f9b7449f4902d720398f68f74bea739bdc942\",\n      \"gitMode\": \"100644\",\n      \"origin\": \"EXACT_CURRENT_SOURCE_GIT\"\n    },\n    {\n      \"path\": \"AI_HLY/Downstream/ScriptingPlatform/ScriptingPackageCenterViews.swift\",\n      \"git\": \"e4ca3e88a7de86e126f75a7dc43cd2ad91ed5de2\",\n      \"bytes\": 36357,\n      \"sha256\": \"7a1871d65cfd56da3a3dee56bdb620cb5ba0b77b4b613c5216b12e10e666dcff\",\n      \"gitMode\": \"100644\",\n      \"origin\": \"EXACT_RETAINED_ORIGINAL_COPY\",\n      \"retained\": {\n        \"path\": \"/mnt/development/projects/worktrees/hanlin-share-validator-ten-uid999-3be487f3-01/source/AI_HLY/Downstream/ScriptingPlatform/ScriptingPackageCenterViews.swift\",\n        \"physical\": {\n          \"dev\": 2049,\n          \"inode\": 9800148,\n          \"uid\": 999,\n          \"gid\": 1003,\n          \"mode\": \"0o600\",\n          \"mtime_ns\": \"1797157806054884624\",\n          \"ctime_ns\": \"1797157806054884624\",\n          \"allocatedBytes\": 36864,\n          \"bytes\": 36357,\n          \"git\": \"e4ca3e88a7de86e126f75a7dc43cd2ad91ed5de2\",\n          \"sha256\": \"7a1871d65cfd56da3a3dee56bdb620cb5ba0b77b4b613c5216b12e10e666dcff\"\n        }\n      }\n    },\n    {\n      \"path\": \"AI_HLY/Downstream/ScriptingPlatform/HanlinMiniAppSystemEntrypointsView.swift\",\n      \"git\": \"a08a9a77c57e9ce36bc8d88c407dc73448ce2d4a\",\n      \"bytes\": 10883,\n      \"sha256\": \"c1a226e995240acf6c200faf15d10cbcb391c0b702f6bc3e77bc25842494a83b\",\n      \"gitMode\": \"100644\",\n      \"origin\": \"EXACT_RETAINED_ORIGINAL_COPY\",\n      \"retained\": {\n        \"path\": \"/mnt/development/projects/worktrees/hanlin-share-validator-ten-uid999-3be487f3-01/source/AI_HLY/Downstream/ScriptingPlatform/HanlinMiniAppSystemEntrypointsView.swift\",\n        \"physical\": {\n          \"dev\": 2049,\n          \"inode\": 9800136,\n          \"uid\": 999,\n          \"gid\": 1003,\n          \"mode\": \"0o600\",\n          \"mtime_ns\": \"1797157805525178182\",\n          \"ctime_ns\": \"1797157805525178182\",\n          \"allocatedBytes\": 12288,\n          \"bytes\": 10883,\n          \"git\": \"a08a9a77c57e9ce36bc8d88c407dc73448ce2d4a\",\n          \"sha256\": \"c1a226e995240acf6c200faf15d10cbcb391c0b702f6bc3e77bc25842494a83b\"\n        }\n      }\n    }\n  ],\n  \"sourceDirectories\": [\n    \"\",\n    \"AI_HLY\",\n    \"AI_HLY.xcodeproj\",\n    \"AI_HLY/Downstream\",\n    \"AI_HLY/Downstream/ScriptingPlatform\",\n    \"Scripts\",\n    \"Scripts/CI\",\n    \"Scripts/CI/IntegrationValidation\",\n    \"Scripts/ProductSplit\",\n    \"Scripts/SDK\",\n    \"Scripts/SDK/tests\"\n  ],\n  \"totals\": {\n    \"files\": 11,\n    \"logicalBytes\": 664665,\n    \"sourceEntries\": 21,\n    \"retainedCopies\": 9,\n    \"retainedCopyBytes\": 460703,\n    \"gitBodies\": 2,\n    \"gitBytes\": 203962\n  },\n  \"retainedRoot\": {\n    \"path\": \"/mnt/development/projects/worktrees/hanlin-share-validator-ten-uid999-3be487f3-01\",\n    \"identity\": {\n      \"dev\": 2049,\n      \"inode\": 5330216,\n      \"uid\": 999,\n      \"gid\": 1003,\n      \"mode\": \"0o2700\"\n    },\n    \"sourceRoot\": \"/mnt/development/projects/worktrees/hanlin-share-validator-ten-uid999-3be487f3-01/source\"\n  },\n  \"gitDelivery\": {\n    \"path\": \"/usr/bin/gh\",\n    \"resolved\": \"/usr/bin/gh\",\n    \"bytes\": 41373856,\n    \"sha256\": \"8b9e0e460b7373a42296b83d2683b12af7f2c6e0c7007d01252fc066acbf83cb\",\n    \"actualIdentityReceipt\": \"aac822f2ddd9e44c04518d931a7f06a8ad453b45\",\n    \"argvTemplate\": [\n      \"/usr/bin/gh\",\n      \"api\",\n      \"repos/davidpovarsky/hanlin-ai/git/blobs/<exact-git>\"\n    ],\n    \"encoding\": \"GitHub base64, strict whole-body Git/SHA256/bytes verification\",\n    \"authorization\": \"Existing authorized account/configuration read only; no credentials copied or auth/config writes.\"\n  },\n  \"python\": {\n    \"requested\": \"/usr/bin/python3\",\n    \"minimumVersion\": [\n      3,\n      10\n    ],\n    \"identity\": null,\n    \"meaning\": \"First current full selected Python observation will be made by stager; the runner must recheck that same full identity. No inherited Swift/Git runtime authority is claimed.\"\n  },\n  \"environmentRefusals\": [\n    \"PYTHONPATH\",\n    \"PYTHONHOME\",\n    \"PYTHONOPTIMIZE\",\n    \"PYTHONPYCACHEPREFIX\"\n  ],\n  \"originalTest\": {\n    \"path\": \"Scripts/SDK/tests/test_system_extension_targets.py\",\n    \"git\": \"c40ec3862b79c61d215af7c7f2c6a3435febc7f0\",\n    \"module\": \"test_system_extension_targets\",\n    \"class\": \"SystemExtensionTargetsTests\",\n    \"method\": \"test_shared_publication_and_camera_ui_are_gated_to_standalone_miniapps\",\n    \"argv\": [\n      \"/usr/bin/python3\",\n      \"-B\",\n      \"-m\",\n      \"unittest\",\n      \"-v\",\n      \"test_system_extension_targets.SystemExtensionTargetsTests.test_shared_publication_and_camera_ui_are_gated_to_standalone_miniapps\"\n    ],\n    \"cwdRelative\": \"Scripts/SDK/tests\",\n    \"expectedMethodNames\": [\n      \"test_shared_publication_and_camera_ui_are_gated_to_standalone_miniapps\"\n    ],\n    \"wholeFixtureMethods\": 10,\n    \"wholeFixtureStaticAssertionSites\": 55,\n    \"selectedMethodStaticAssertionSites\": 13,\n    \"expectedTests\": 1,\n    \"expectedTerminal\": \"OK\",\n    \"expectedFailures\": 0,\n    \"expectedErrors\": 0,\n    \"expectedSkips\": 0,\n    \"originalInternalTimeoutSeconds\": null,\n    \"selectedPathSubprocessCalls\": 0,\n    \"selectedPathSwiftCalls\": 0,\n    \"selectedPathGitCalls\": 0,\n    \"selectedPathNetworkCalls\": 0,\n    \"declarativeSourceReadOnly\": true,\n    \"noNineMethodReplay\": true\n  },\n  \"proposedBounds\": {\n    \"RAMBytes\": 268435456,\n    \"ownedNamespaceBytes\": 16777216,\n    \"entryRAMFloorBytes\": 1073741824,\n    \"diskMarginBytes\": 1073741824,\n    \"perGitFetchSeconds\": 8,\n    \"stageWholeCheckedSeconds\": 35,\n    \"originalSelectedCommandSeconds\": 30,\n    \"executionWholeProspectiveSeconds\": 50,\n    \"providerSeconds\": 60,\n    \"rawGitStdoutCapBytes\": 1048576,\n    \"rawGitStderrCapBytes\": 262144,\n    \"mergedTestLogCapBytes\": 1048576,\n    \"receiptReserveAndCapBytes\": 1048576,\n    \"hardKernelQuota\": false,\n    \"hardWholeDeadline\": false,\n    \"meaning\": \"Separate proposed ordinary-Python source-contract scope. Root must freshly admit it; no installer/native gate is weakened or reused.\"\n  },\n  \"ownership\": {\n    \"Main\": \"Root reports exact-method fullRoot+A/B/C NO_OVERLAP, bd605 retained prefix.\",\n    \"SQC\": \"Exact semantic/adoption reply pending; not inferred.\",\n    \"isolatedExecution\": \"Root explicit user authority permits this isolated candidate test after control review and resource admission.\",\n    \"MainOrExternalWorktreeAccess\": false\n  },\n  \"priorOutcome\": \"Original ten remains FAILED9PASS1ERROR; any later selected one PASS is separate actual evidence.\",\n  \"readiness\": {\n    \"materialized\": false,\n    \"actualRootDevice\": null,\n    \"actualRootInode\": null,\n    \"materializationGit\": null,\n    \"currentReceivingJoin\": \"FRESH_CURRENT605_ELEVEN_PATH_SOURCE_JOIN_COMPLETE\",\n    \"testsExecuted\": false\n  }\n}\n"
INPUTS_GIT="4527b47002ff11fe080b2e4c148ca8ca8d5f14dd"
HISTORICAL_CLOSURE_GIT="520686415e4bea88bb7e74bba22aec08aaaa3c87"
EXECUTION_TEXT="import os,sys,json,pathlib,hashlib,stat,subprocess,time,datetime,signal,ctypes,fcntl,shutil,resource,re\nROOT=pathlib.Path(\"/mnt/development/projects/worktrees/hanlin-validator-publication-one-uid999-3be487f3-01\")\nSRC=ROOT/\"source\";EVID=ROOT/\"evidence\";PHASE=\"original-one-validator-01\";RESULT=EVID/(PHASE+\".json\")\nCOMMAND_CWD=SRC/\"Scripts/SDK/tests\"\nROOT_DEVICE=None;ROOT_INODE=None;MATERIALIZATION_GIT=None\nif not isinstance(ROOT_DEVICE,int) or not isinstance(ROOT_INODE,int) or not isinstance(MATERIALIZATION_GIT,str) or re.fullmatch(r\"[0-9a-f]{40}\",MATERIALIZATION_GIT) is None:raise SystemExit(\"UNBOUND_ORIGINAL_ONE_MATERIALIZATION_NOT_READY\")\nINPUTS_GIT=\"4527b47002ff11fe080b2e4c148ca8ca8d5f14dd\"\nPYTHON=pathlib.Path(\"/usr/bin/python3\")\nRAM=268435456;NEW=16777216;ENTRY_RAM=1073741824;DISK_MARGIN=1073741824\nWHOLE_SECONDS=50;LOG_LIMIT=1048576;RECEIPT_RESERVE=1048576\nOUTPUTS=()\ndef now():return datetime.datetime.now(datetime.timezone.utc).isoformat()\ndef digest(b):return {\"bytes\":len(b),\"git\":hashlib.sha1(b\"blob \"+str(len(b)).encode()+bytes([0])+b).hexdigest(),\"sha256\":hashlib.sha256(b).hexdigest()}\ndef filehash(p):\n h=hashlib.sha256()\n with p.open(\"rb\") as f:\n  for chunk in iter(lambda:f.read(1048576),b\"\"):h.update(chunk)\n return h.hexdigest()\ndef identity(p):\n s=p.lstat();assert stat.S_ISREG(s.st_mode) and not p.is_symlink()\n return {\"dev\":s.st_dev,\"inode\":s.st_ino,\"uid\":s.st_uid,\"gid\":s.st_gid,\"mode\":oct(stat.S_IMODE(s.st_mode)),\"mtime_ns\":str(s.st_mtime_ns),\"ctime_ns\":str(s.st_ctime_ns),\"allocatedBytes\":s.st_blocks*512,**digest(p.read_bytes())}\ndef bounded_identity(p,maximum_bytes):\n try:\n  s=p.lstat()\n  if not stat.S_ISREG(s.st_mode) or p.is_symlink() or s.st_size>maximum_bytes:\n   return {\"capture\":\"NONREGULAR_SYMLINK_OR_OVERSIZED_RETAINED\",\"bytes\":s.st_size,\"mode\":oct(stat.S_IMODE(s.st_mode)),\"uid\":s.st_uid,\"mtime_ns\":str(s.st_mtime_ns),\"ctime_ns\":str(s.st_ctime_ns)}\n  def stable_tuple(x):return (x.st_dev,x.st_ino,x.st_uid,x.st_gid,x.st_mode,x.st_size,x.st_mtime_ns,x.st_ctime_ns,x.st_blocks)\n  fd=os.open(p,os.O_RDONLY|os.O_NOFOLLOW)\n  with os.fdopen(fd,\"rb\") as f:\n   opened=os.fstat(f.fileno())\n   if stable_tuple(opened)!=stable_tuple(s):return {\"capture\":\"CHANGED_BEFORE_OPEN_RETAINED\"}\n   b=f.read(maximum_bytes+1);after_fd=os.fstat(f.fileno())\n  after_path=p.lstat()\n  if len(b)>maximum_bytes or len(b)!=s.st_size or stable_tuple(s)!=stable_tuple(after_fd) or stable_tuple(s)!=stable_tuple(after_path):\n   return {\"capture\":\"CHANGED_DURING_BOUNDED_READ_OR_OVERSIZED_RETAINED\",\"beforeBytes\":s.st_size,\"afterBytes\":after_path.st_size,\"capturedBytes\":len(b)}\n  return {\"dev\":s.st_dev,\"inode\":s.st_ino,\"uid\":s.st_uid,\"gid\":s.st_gid,\"mode\":oct(stat.S_IMODE(s.st_mode)),\"mtime_ns\":str(s.st_mtime_ns),\"ctime_ns\":str(s.st_ctime_ns),\"allocatedBytes\":s.st_blocks*512,**digest(b)}\n except (OSError,AssertionError) as exc:return {\"capture\":\"UNAVAILABLE\",\"error\":type(exc).__name__+\": \"+str(exc)}\ndef create(p,b):\n fd=os.open(p,os.O_WRONLY|os.O_CREAT|os.O_EXCL|os.O_NOFOLLOW,0o600)\n with os.fdopen(fd,\"wb\") as f:f.write(b);f.flush();os.fsync(f.fileno())\ndef allocated(root):\n total=0;seen=set()\n for parent,dirs,files in os.walk(root,followlinks=False):\n  for name in [\".\",*dirs,*files]:\n   p=pathlib.Path(parent) if name==\".\" else pathlib.Path(parent)/name\n   try:s=p.lstat()\n   except FileNotFoundError:continue\n   key=(s.st_dev,s.st_ino)\n   if key not in seen:total+=s.st_blocks*512;seen.add(key)\n return total\ndef procrows():\n out={}\n for p in pathlib.Path(\"/proc\").iterdir():\n  if not p.name.isdigit():continue\n  try:\n   if p.stat().st_uid!=999:continue\n   text=(p/\"stat\").read_text();right=text.rfind(\")\");a=text[right+2:].split()\n   pid=int(p.name);out[pid]={\"pid\":pid,\"state\":a[0],\"ppid\":int(a[1]),\"pgid\":int(a[2]),\"sid\":int(a[3]),\"startTicks\":int(a[19]),\"rssBytes\":int(a[21])*os.sysconf(\"SC_PAGE_SIZE\")}\n  except (FileNotFoundError,ProcessLookupError,PermissionError,ValueError,IndexError):continue\n return out\nOWN=os.getpid();known={}\ndef family():\n rows=procrows();ids={OWN}\n changed=True\n while changed:\n  changed=False\n  for pid,x in rows.items():\n   if x[\"ppid\"] in ids and pid not in ids:ids.add(pid);changed=True\n for pid,x in rows.items():\n  if (pid,x[\"startTicks\"]) in known:ids.add(pid)\n current=[rows[pid] for pid in ids if pid!=OWN and pid in rows]\n for x in current:known[(x[\"pid\"],x[\"startTicks\"])]=x.copy()\n return current\ndef reap_adopted(main_pid):\n for x in family():\n  if x[\"ppid\"]==OWN and x[\"pid\"]!=main_pid and x[\"state\"]==\"Z\":\n   try:os.waitpid(x[\"pid\"],os.WNOHANG)\n   except (ChildProcessError,ProcessLookupError):pass\ndef signal_owned(sig):\n rows=procrows()\n for x in family():\n  current=rows.get(x[\"pid\"])\n  if current and current[\"startTicks\"]==x[\"startTicks\"] and current[\"pid\"]!=OWN:\n   try:os.kill(current[\"pid\"],sig)\n   except ProcessLookupError:pass\ndef process_memory():\n return int(next(x.split()[1] for x in pathlib.Path(\"/proc/self/status\").read_text().splitlines() if x.startswith(\"VmRSS:\")))*1024\ndef executable_observation(path,expected_resolved,expected_sha,expected_bytes=None):\n p=pathlib.Path(path);rp=p.resolve();assert str(rp)==expected_resolved\n s=rp.stat();assert stat.S_ISREG(s.st_mode) and (expected_bytes is None or s.st_size==expected_bytes)\n sha=filehash(rp);e=rp.stat()\n first=(s.st_dev,s.st_ino,s.st_uid,s.st_gid,s.st_mode,s.st_size,s.st_mtime_ns,s.st_ctime_ns)\n second=(e.st_dev,e.st_ino,e.st_uid,e.st_gid,e.st_mode,e.st_size,e.st_mtime_ns,e.st_ctime_ns)\n assert first==second and str(p.resolve())==str(rp) and sha==expected_sha\n return {\"path\":str(p),\"resolved\":str(rp),\"dev\":s.st_dev,\"inode\":s.st_ino,\"uid\":s.st_uid,\"gid\":s.st_gid,\"mode\":oct(stat.S_IMODE(s.st_mode)),\"bytes\":s.st_size,\"mtime_ns\":str(s.st_mtime_ns),\"ctime_ns\":str(s.st_ctime_ns),\"sha256\":sha}\n\ndef read_owned_payload(path,maximum_bytes,expected=None,physical=None):\n s=path.lstat()\n assert stat.S_ISREG(s.st_mode) and not path.is_symlink() and s.st_uid==999 and s.st_nlink==1 and s.st_size<=maximum_bytes\n def same(x):return (x.st_dev,x.st_ino,x.st_uid,x.st_gid,x.st_mode,x.st_size,x.st_mtime_ns,x.st_ctime_ns,x.st_blocks,x.st_nlink)\n fd=os.open(path,os.O_RDONLY|os.O_NOFOLLOW)\n with os.fdopen(fd,\"rb\") as f:\n  assert same(os.fstat(f.fileno()))==same(s),\"retained payload changed before open\"\n  body=f.read(maximum_bytes+1);after_fd=os.fstat(f.fileno())\n assert len(body)==s.st_size and len(body)<=maximum_bytes and same(after_fd)==same(s) and same(path.lstat())==same(s),\"retained payload changed during read\"\n actual={\"dev\":s.st_dev,\"inode\":s.st_ino,\"uid\":s.st_uid,\"gid\":s.st_gid,\"mode\":oct(stat.S_IMODE(s.st_mode)),\"mtime_ns\":str(s.st_mtime_ns),\"ctime_ns\":str(s.st_ctime_ns),\"allocatedBytes\":s.st_blocks*512,**digest(body)}\n if expected is not None:assert {k:actual[k] for k in (\"bytes\",\"git\",\"sha256\")}=={k:expected[k] for k in (\"bytes\",\"git\",\"sha256\")},\"retained payload whole-body mismatch\"\n if physical is not None:assert actual==physical,\"retained payload physical identity changed\"\n return body,actual\ndef directory_identity(path):\n s=path.lstat();assert stat.S_ISDIR(s.st_mode) and not path.is_symlink() and path.resolve()==path and s.st_uid==999\n return {\"dev\":s.st_dev,\"inode\":s.st_ino,\"uid\":s.st_uid,\"gid\":s.st_gid,\"mode\":oct(stat.S_IMODE(s.st_mode))}\ndef source_inventory():\n rows=[]\n for parent,dirs,files in os.walk(SRC,followlinks=False):\n  for name in sorted(dirs+files):\n   assert len(rows)<512,\"selected source membership cap512\"\n   p=pathlib.Path(parent)/name;s=p.lstat()\n   rows.append({\"path\":p.relative_to(SRC).as_posix(),\"kind\":\"directory\" if stat.S_ISDIR(s.st_mode) else \"file\" if stat.S_ISREG(s.st_mode) else \"other\",\"uid\":s.st_uid,\"nlink\":s.st_nlink,\"symlink\":stat.S_ISLNK(s.st_mode)})\n return sorted(rows,key=lambda x:x[\"path\"])\ndef receipt_parent_is_owned():\n try:\n  if not root_created:return False\n  for path,key in ((ROOT,\"rootIdentity\"),(EVID,\"evidenceIdentity\")):\n   value=r.get(key)\n   if value is None:return False\n   observed=path.lstat()\n   if not stat.S_ISDIR(observed.st_mode) or path.is_symlink() or path.resolve()!=path:return False\n   if {\"dev\":observed.st_dev,\"inode\":observed.st_ino,\"uid\":observed.st_uid,\"gid\":observed.st_gid,\"mode\":oct(stat.S_IMODE(observed.st_mode))}!=value:return False\n  return True\n except OSError:return False\nif sys.flags.optimize!=0:raise SystemExit(\"normal nonoptimized Python required\")\nassert os.getuid()==os.geteuid()==999 and sys.version_info>=(3,10)\nassert pathlib.Path(sys.executable).resolve()==PYTHON.resolve() and os.access(PYTHON,os.X_OK)\nroot_identity=directory_identity(ROOT);evidence_identity=directory_identity(EVID)\nassert (root_identity[\"dev\"],root_identity[\"inode\"])==(ROOT_DEVICE,ROOT_INODE)\nassert not os.path.lexists(RESULT) and not os.path.lexists(EVID/(PHASE+\".lock\"))\niraw,input_identity=read_owned_payload(EVID/\"EXECUTION-INPUTS.json\",1048576)\nmraw,materialization_identity=read_owned_payload(EVID/\"materialization.json\",1048576)\nassert digest(iraw)[\"git\"]==INPUTS_GIT and digest(mraw)[\"git\"]==MATERIALIZATION_GIT\ninputs=json.loads(iraw);m=json.loads(mraw)\nassert inputs[\"root\"]==str(ROOT) and len(inputs[\"sourceFiles\"])==11 and len({x[\"path\"] for x in inputs[\"sourceFiles\"]})==11\nassert sum(x[\"bytes\"] for x in inputs[\"sourceFiles\"])==664665 and all(x[\"gitMode\"]==\"100644\" for x in inputs[\"sourceFiles\"])\nassert inputs[\"totals\"]=={\"files\":11,\"logicalBytes\":664665,\"sourceEntries\":21,\"retainedCopies\":9,\"retainedCopyBytes\":460703,\"gitBodies\":2,\"gitBytes\":203962}\nassert inputs[\"sourceBasis\"][\"actualReceivingCommit\"]==\"60507b10d2c8205d8ec32a9753d908ebc37d618b\" and inputs[\"sourceBasis\"][\"actualReceivingTree\"]==\"1656c2ead0c5fddac0d3c35ad671cb1edad2d46b\"\nassert m[\"status\"]==\"MATERIALIZED_EXACT11_ORIGINAL_ONE_NOT_RUN\" and m[\"sourceRoot\"]==str(SRC)\nassert m[\"inputsGit\"]==INPUTS_GIT and m[\"sourceBasis\"]==inputs[\"sourceBasis\"] and m[\"retainedCopiesExact\"] and m[\"gitBodiesExact\"]\nassert m[\"rootIdentity\"]==root_identity and m[\"evidenceIdentity\"]==evidence_identity\nassert len(m[\"files\"])==11 and {x[\"path\"] for x in m[\"files\"]}=={x[\"path\"] for x in inputs[\"sourceFiles\"]}\nfor row in m[\"files\"]:\n p=SRC/row[\"path\"];assert p.lstat().st_nlink==1\n for parent in [p.parent,*p.parent.parents]:\n  if parent==ROOT.parent:break\n  directory_identity(parent)\nbefore={x[\"path\"]:bounded_identity(SRC/x[\"path\"],x[\"actual\"][\"bytes\"]) for x in m[\"files\"]}\nassert all(before[x[\"path\"]]==x[\"actual\"] and before[x[\"path\"]][\"uid\"]==999 and before[x[\"path\"]][\"mode\"]==\"0o600\" for x in m[\"files\"])\nassert all({k:before[x[\"path\"]][k] for k in (\"bytes\",\"git\",\"sha256\")}=={k:x[k] for k in (\"bytes\",\"git\",\"sha256\")} for x in inputs[\"sourceFiles\"])\nassert before[\"Scripts/SDK/tests/test_system_extension_targets.py\"][\"git\"]==\"c40ec3862b79c61d215af7c7f2c6a3435febc7f0\"\nassert before[\"AI_HLY/Downstream/ScriptingPlatform/HanlinScriptingPlatform.swift\"][\"git\"]==\"6a461028a26706e67961a235f4c4cc7678762e39\"\nexpected_members={**{path:\"directory\" for path in inputs[\"sourceDirectories\"] if path},**{x[\"path\"]:\"file\" for x in inputs[\"sourceFiles\"]}}\nassert len(expected_members)==21\nsource_members_before=source_inventory()\nassert {x[\"path\"]:x[\"kind\"] for x in source_members_before}==expected_members and all(x[\"uid\"]==999 and not x[\"symlink\"] and (x[\"kind\"]!=\"file\" or x[\"nlink\"]==1) for x in source_members_before)\nfor parent in [SRC,*SRC.parents]:assert not os.path.lexists(parent/\".git\")\nfor key in inputs[\"environmentRefusals\"]:\n assert not os.environ.get(key),\"unqualified ambient override: \"+key\nenv=os.environ.copy()\nexplicit={\"TMPDIR\":str(ROOT/\"tmp\"),\"PYTHONDONTWRITEBYTECODE\":\"1\",\"PYTHONUTF8\":\"1\"}\nenv.update(explicit)\nassert env.get(\"HOME\")==os.environ.get(\"HOME\")\nassert m[\"pythonBefore\"]==m[\"pythonAfter\"]\npy=m[\"pythonBefore\"];assert py[\"path\"]==str(PYTHON)\npython_before=executable_observation(PYTHON,py[\"resolved\"],py[\"sha256\"],py[\"bytes\"])\nassert python_before==py,\"selected Python differs from actual materialization\"\nassert inputs[\"originalTest\"][\"argv\"]==[\"/usr/bin/python3\",\"-B\",\"-m\",\"unittest\",\"-v\",\"test_system_extension_targets.SystemExtensionTargetsTests.test_shared_publication_and_camera_ui_are_gated_to_standalone_miniapps\"] and inputs[\"originalTest\"][\"cwdRelative\"]==\"Scripts/SDK/tests\"\nassert inputs[\"originalTest\"][\"expectedMethodNames\"]==[\"test_shared_publication_and_camera_ui_are_gated_to_standalone_miniapps\"] and inputs[\"originalTest\"][\"expectedTests\"]==1\nmem=int(next(x.split()[1] for x in pathlib.Path(\"/proc/meminfo\").read_text().splitlines() if x.startswith(\"MemAvailable:\")))*1024\nfree=shutil.disk_usage(ROOT).free;start_alloc=allocated(ROOT)\nassert mem>=ENTRY_RAM and free>=NEW+DISK_MARGIN and start_alloc+RECEIPT_RESERVE<=NEW\ndirectory_identity(ROOT/\"tmp\");assert not any((ROOT/\"tmp\").iterdir()),\"private Python tmp is not empty\"\nassert not os.path.lexists(SRC/\".build\") and not os.path.lexists(SRC/\".swiftpm\")\nassert process_memory()<=RAM,\"controller RSS exceeds separately proposed budget\"\nlibc=ctypes.CDLL(None,use_errno=True)\nassert libc.prctl(36,1,0,0,0)==0,\"PR_SET_CHILD_SUBREAPER failed\"\nvalue=ctypes.c_int(0);assert libc.prctl(37,ctypes.byref(value),0,0,0)==0 and value.value==1\nlockfd=os.open(EVID/(PHASE+\".lock\"),os.O_CREAT|os.O_EXCL|os.O_RDWR|os.O_NOFOLLOW,0o600);fcntl.flock(lockfd,fcntl.LOCK_EX|fcntl.LOCK_NB)\nroot_created=True\nr={\"schema\":\"hanlin-original-one-validator-execution.v1\",\"phase\":PHASE,\"status\":\"IN_PROGRESS\",\"started\":now(),\"sourceBasis\":inputs[\"sourceBasis\"],\"actualProductReceivingCommit\":inputs[\"sourceBasis\"][\"actualReceivingCommit\"],\"correctedFixtureCandidateOnly\":True,\"sourceRoot\":str(SRC),\"rootIdentity\":root_identity,\"evidenceIdentity\":evidence_identity,\"materialization\":digest(mraw),\"inputRecord\":digest(iraw),\"explicitEnvironment\":explicit,\"HOMEUnmodified\":True,\"before\":before,\"expectedOriginalMethodNames\":inputs[\"originalTest\"][\"expectedMethodNames\"],\"testOutcome\":\"PENDING_FULL_RAW_UNITTEST_LOG_REVIEW\",\"automaticBaselineExecution\":False,\"ninePriorCasesReplayed\":False,\"retainedSourceRootsAccessedByExecution\":False,\"pythonBefore\":python_before,\"controller\":{**procrows()[OWN],\"subreaper\":True,\"pythonOptimize\":sys.flags.optimize,\"pythonVersion\":sys.version},\"entry\":{\"memoryAvailableBytes\":mem,\"freeBytes\":free,\"allocatedBytes\":start_alloc},\"forecast\":{\"RAMBytes\":RAM,\"aggregateOwnedBytes\":NEW,\"entryFloorBytes\":ENTRY_RAM,\"diskMarginBytes\":DISK_MARGIN},\"limits\":{\"prospectiveWholeSeconds\":WHOLE_SECONDS,\"hardWholeDeadline\":False,\"observedControllerAndFamilyRSSAbortBytes\":RAM,\"observedAggregateNamespaceAbortBytes\":NEW,\"kernelHardQuota\":False,\"sampledNotContinuousPeak\":True,\"sampledRSSIncludesController\":True,\"originalMethodInternalTimeoutSeconds\":None,\"newOuterCommandsSeconds\":[30],\"mergedLogCapBytes\":LOG_LIMIT,\"receiptReserveAndCapBytes\":RECEIPT_RESERVE},\"commands\":[],\"errors\":[],\"aborted\":False,\"maxSampledControllerAndFamilyRSSBytes\":0,\"maximumObservedAllocatedBytes\":start_alloc,\"knownReadBoundary\":\"Original Python source-contract method only. Genuine interpreter and standard library are used; normal startup is not an OS sandbox. No selected-method Swift/Git/network/AppGroup/source-write operation is reached. No other test method is selected.\"}\nproc=None;wall_start=time.monotonic()\ndef observe_source():\n return {p:bounded_identity(SRC/p,before[p][\"bytes\"]+1048576 if p in OUTPUTS else before[p][\"bytes\"]) for p in before}\ndef source_preserved(after):\n return all(after[p]==before[p] for p in before if p not in OUTPUTS)\ndef log_capture(p,closed):\n s=p.lstat()\n if not stat.S_ISREG(s.st_mode) or p.is_symlink() or s.st_size>LOG_LIMIT or not closed:\n  return {\"capture\":\"RETAINED_WITHOUT_FULL_CAPTURE\",\"bytes\":s.st_size}\n data=bounded_identity(p,LOG_LIMIT)\n return {\"capture\":\"COMPLETE_STABLE\" if \"git\" in data else \"INCOMPLETE_RETAINED\",**data}\ndef run_command(label,argv,seconds):\n global proc\n proc=None\n logpath=EVID/(PHASE+\"-\"+label+\".log\")\n command={\"label\":label,\"argv\":argv,\"cwd\":str(COMMAND_CWD),\"outerSeconds\":seconds,\"started\":now(),\"logPath\":str(logpath),\"returncode\":None}\n r[\"commands\"].append(command);t0=time.monotonic()\n fd=os.open(logpath,os.O_CREAT|os.O_EXCL|os.O_WRONLY|os.O_NOFOLLOW,0o600)\n with os.fdopen(fd,\"wb\",buffering=0) as log:\n  proc=subprocess.Popen(argv,cwd=COMMAND_CWD,env=env,stdout=log,stderr=subprocess.STDOUT,start_new_session=True)\n  command[\"directPID\"]=proc.pid;last_disk=0\n  while True:\n   members=family();rss=process_memory()+sum(x[\"rssBytes\"] for x in members)\n   r[\"maxSampledControllerAndFamilyRSSBytes\"]=max(r[\"maxSampledControllerAndFamilyRSSBytes\"],rss);elapsed=time.monotonic()-t0\n   if elapsed-last_disk>=2 or last_disk==0:\n    used=allocated(ROOT);last_disk=elapsed;r[\"maximumObservedAllocatedBytes\"]=max(r[\"maximumObservedAllocatedBytes\"],used)\n    if used+RECEIPT_RESERVE>NEW:raise RuntimeError(\"owned aggregate namespace plus receipt reserve exceeded\")\n   if rss>RAM:raise RuntimeError(\"owned controller plus descendant RSS observation exceeded\")\n   if logpath.stat().st_size>LOG_LIMIT:raise RuntimeError(\"merged log exceeds1MiB\")\n   if elapsed>seconds:raise TimeoutError(label+\" outer command limit exceeded\")\n   if time.monotonic()-wall_start>WHOLE_SECONDS-20:raise TimeoutError(\"prospective whole decision bound reached\")\n   rc=proc.poll();reap_adopted(proc.pid)\n   if rc is not None:command[\"returncode\"]=rc;break\n   time.sleep(.2)\n  drain_deadline=min(wall_start+WHOLE_SECONDS-15,time.monotonic()+5)\n  while time.monotonic()<drain_deadline:\n   reap_adopted(proc.pid)\n   if not family():break\n   time.sleep(.2)\n  samples=[]\n  for _ in range(2):\n   reap_adopted(proc.pid);members=family();samples.append({\"at\":now(),\"members\":members});time.sleep(.2)\n  command[\"returnSamples\"]=samples\n  if any(x[\"members\"] for x in samples) or family():raise RuntimeError(label+\" returned with remaining owned descendants\")\n  command[\"log\"]=log_capture(logpath,True);command[\"finished\"]=now();command[\"elapsedSeconds\"]=time.monotonic()-t0\n  if command[\"log\"].get(\"capture\")!=\"COMPLETE_STABLE\":raise RuntimeError(label+\" log custody incomplete\")\n  if command[\"returncode\"]!=0:raise RuntimeError(label+\" original command returned nonzero\")\n return command\ntry:\n run_command(\"original-one\",[\"/usr/bin/python3\",\"-B\",\"-m\",\"unittest\",\"-v\",\"test_system_extension_targets.SystemExtensionTargetsTests.test_shared_publication_and_camera_ui_are_gated_to_standalone_miniapps\"],30)\n checked=observe_source();r[\"afterCommand\"]=checked\n assert checked==before,\"original selected method modified a declared source identity\"\n current_members=source_inventory()\n assert all((SRC/p).lstat().st_nlink==1 for p in before) and current_members==source_members_before,\"original eleven-file namespace changed\"\n r[\"originalCommandPreservedAll11Identities\"]=True\n r[\"status\"]=\"ORIGINAL_ONE_COMMAND_RETURNED_ZERO_FINAL_CUSTODY_AND_LOG_REVIEW_PENDING\"\nexcept BaseException as exc:\n r[\"aborted\"]=True;r[\"errors\"].append(type(exc).__name__+\": \"+str(exc))\n if proc is not None:\n  signal_owned(signal.SIGTERM);stop=time.monotonic()+5\n  while time.monotonic()<stop:\n   proc.poll();reap_adopted(proc.pid)\n   if not family():break\n   time.sleep(.2)\n  if family():\n   signal_owned(signal.SIGKILL);stop=time.monotonic()+5\n   while time.monotonic()<stop:\n    proc.poll();reap_adopted(proc.pid)\n    if not family():break\n    time.sleep(.2)\n  try:r[\"lastDirectReturncode\"]=proc.wait(timeout=1)\n  except subprocess.TimeoutExpired:r[\"errors\"].append(\"direct child did not return\")\nfinally:\n def error(stage,exc):r[\"errors\"].append(stage+\": \"+type(exc).__name__+\": \"+str(exc))\n r[\"ownLockReleased\"]=False;r[\"lockDescriptorClosed\"]=False;r[\"wholeFamilyCurrentlyAbsent\"]=False\n try:\n  try:\n   samples=[]\n   for _ in range(2):\n    if proc is not None:reap_adopted(proc.pid)\n    samples.append({\"at\":now(),\"members\":family(),\"phase\":\"POST_COMMAND_OR_ABORT_CLEANUP\"});time.sleep(.2)\n   r[\"finalDescendantReturnSamples\"]=samples;r[\"remainingOwnedDescendants\"]=family()\n   r[\"wholeFamilyCurrentlyAbsent\"]=not r[\"remainingOwnedDescendants\"] and all(not x[\"members\"] for x in samples)\n   if not r[\"wholeFamilyCurrentlyAbsent\"]:r[\"errors\"].append(\"owned descendants not proven absent\")\n  except BaseException as exc:error(\"final process\",exc)\n  try:\n   r[\"after\"]=observe_source();r[\"all11OriginalInputsPreserved\"]=source_preserved(r[\"after\"]) and all((SRC/p).lstat().st_nlink==1 for p in before)\n   r[\"sourceInventoryAfter\"]=source_inventory();r[\"all21SourceEntriesPreserved\"]=r[\"sourceInventoryAfter\"]==source_members_before\n   if not r[\"all11OriginalInputsPreserved\"] or not r[\"all21SourceEntriesPreserved\"]:r[\"errors\"].append(\"original input or namespace custody incomplete\")\n   control_before={\"EXECUTION-INPUTS.json\":input_identity,\"materialization.json\":materialization_identity}\n   r[\"controlFilesAfter\"]={name:read_owned_payload(EVID/name,old[\"bytes\"],physical=old)[1] for name,old in control_before.items()}\n   r[\"controlFilesPreserved\"]=r[\"controlFilesAfter\"]==control_before\n   tmp_entries=sorted(p.name for p in (ROOT/\"tmp\").iterdir());assert len(tmp_entries)<=32,\"bounded private tmp observation exceeded\"\n   r[\"tmpEntriesAfter\"]=tmp_entries;r[\"tmpEmptyAfter\"]=not tmp_entries\n   if tmp_entries:r[\"errors\"].append(\"unexpected selected-method temporary output retained\")\n   r[\"residueDeletedByController\"]=False;r[\"finalOutputs\"]={}\n  except BaseException as exc:error(\"final bounded source\",exc)\n  try:\n   r[\"pythonAfter\"]=executable_observation(PYTHON,python_before[\"resolved\"],python_before[\"sha256\"],python_before[\"bytes\"])\n   r[\"selectedPythonPreserved\"]=r[\"pythonAfter\"]==python_before\n   if not r[\"selectedPythonPreserved\"]:r[\"errors\"].append(\"selected Python identity changed\")\n  except BaseException as exc:error(\"final tool\",exc)\n  try:\n   for command in r[\"commands\"]:\n    command[\"finalLog\"]=log_capture(pathlib.Path(command[\"logPath\"]),r[\"wholeFamilyCurrentlyAbsent\"])\n    if command[\"finalLog\"].get(\"capture\")!=\"COMPLETE_STABLE\":r[\"errors\"].append(\"final log not fully captured:\"+command[\"label\"])\n   r[\"allocatedBytesBeforeReceipt\"]=allocated(ROOT);r[\"childrenMaximumRSSKiB\"]=resource.getrusage(resource.RUSAGE_CHILDREN).ru_maxrss\n   r[\"receiptAllocationReserveBytes\"]=RECEIPT_RESERVE\n   if r[\"allocatedBytesBeforeReceipt\"]+RECEIPT_RESERVE>NEW:r[\"errors\"].append(\"terminal aggregate namespace plus1MiB receipt reserve exceeds16MiB bound\")\n   final_rss=process_memory()+sum(x[\"rssBytes\"] for x in family());r[\"maxSampledControllerAndFamilyRSSBytes\"]=max(r[\"maxSampledControllerAndFamilyRSSBytes\"],final_rss)\n   if final_rss>RAM:r[\"errors\"].append(\"final controller plus family RSS exceeds256MiB\")\n  except BaseException as exc:error(\"final log/resources\",exc)\n finally:\n  try:fcntl.flock(lockfd,fcntl.LOCK_UN);r[\"ownLockReleased\"]=True\n  except BaseException as exc:error(\"unlock\",exc)\n  finally:\n   try:os.close(lockfd);r[\"lockDescriptorClosed\"]=True\n   except BaseException as exc:error(\"close lock\",exc)\n r[\"knownProcessIdentities\"]=[{\"pid\":pid,\"startTicks\":ticks,\"last\":v} for (pid,ticks),v in known.items()]\n r[\"finished\"]=now();r[\"elapsedSeconds\"]=time.monotonic()-wall_start;r[\"controllerReturn\"]=\"REQUIRES_INDEPENDENT_POSTFLIGHT\"\n passed=not r[\"aborted\"] and not r[\"errors\"] and len(r[\"commands\"])==1 and all(x[\"returncode\"]==0 for x in r[\"commands\"]) and r.get(\"originalCommandPreservedAll11Identities\") and r[\"wholeFamilyCurrentlyAbsent\"] and r.get(\"all11OriginalInputsPreserved\") and r.get(\"all21SourceEntriesPreserved\") and r.get(\"controlFilesPreserved\") and r.get(\"selectedPythonPreserved\") and r.get(\"tmpEmptyAfter\") and r[\"ownLockReleased\"] and r[\"lockDescriptorClosed\"] and receipt_parent_is_owned()\n r[\"status\"]=\"ORIGINAL_ONE_COMMAND_AND_CUSTODY_COMPLETE_UNITTEST_LOG_REVIEW_PENDING\" if passed else \"ORIGINAL_ONE_COMMAND_FAILED_OR_CUSTODY_INCOMPLETE\"\n body=(json.dumps(r,ensure_ascii=False,indent=2,sort_keys=True)+\"\\n\").encode()\n if len(body)>RECEIPT_RESERVE or not receipt_parent_is_owned():\n  print(json.dumps({\"status\":\"FAILED_RECEIPT_SIZE_OR_NAMESPACE_CUSTODY_NOT_WRITTEN\",\"receiptPath\":str(RESULT),\"fullRecordIdentity\":digest(body),\"completeReceiptSaved\":False,\"sourceRoot\":str(SRC),\"controller\":r[\"controller\"],\"knownIdentityCount\":len(r[\"knownProcessIdentities\"]),\"wholeFamilyCurrentlyAbsent\":r[\"wholeFamilyCurrentlyAbsent\"],\"ownLockReleased\":r[\"ownLockReleased\"],\"lockDescriptorClosed\":r[\"lockDescriptorClosed\"],\"allocatedBytesBeforeReceipt\":r.get(\"allocatedBytesBeforeReceipt\"),\"originalSourcesOutputsAndLogsRetained\":True,\"noPASSOrCapacityReturn\":True},ensure_ascii=False))\n  raise SystemExit(1)\n create(RESULT,body)\n print(json.dumps({\"receiptPath\":str(RESULT),\"receiptIdentity\":digest(body),\"status\":r[\"status\"],\"commands\":[{\"label\":x[\"label\"],\"returncode\":x[\"returncode\"],\"elapsedSeconds\":x.get(\"elapsedSeconds\"),\"log\":x.get(\"finalLog\")} for x in r[\"commands\"]],\"outputs\":r.get(\"finalOutputs\"),\"elapsedSeconds\":r[\"elapsedSeconds\"],\"maxSampledControllerAndFamilyRSSBytes\":r[\"maxSampledControllerAndFamilyRSSBytes\"],\"allocatedBytesBeforeReceipt\":r.get(\"allocatedBytesBeforeReceipt\"),\"errors\":r[\"errors\"]},ensure_ascii=False))\nif not passed:raise SystemExit(1)\n"
DEPENDENCIES=[{"path":"controllers/run_original_validator_one.py","git":"96299c853ce0fa7391c60c960a0f72fd4559832e","bytes":24926,"sha256":"89cc29e6d562525f07012371d756fbf316565a0e8204e20c656c72490d6c82f1"}]
EMBEDDED={"controllers/run_original_validator_one.py":EXECUTION_TEXT.encode("utf-8")}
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
 if elapsed>WHOLE_SECONDS:raise TimeoutError("checked35s materialization budget exceeded")
 if used+RECEIPT_RESERVE>NEW:raise RuntimeError("complete namespace plus receipt reserve exceeds16MiB")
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
   if time.monotonic()-t0>WHOLE_SECONDS:raise TimeoutError("checked35s materialization budget reached")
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
def read_retained(expected):
 assert expected["origin"]=="EXACT_RETAINED_ORIGINAL_COPY"
 oldroot=pathlib.Path(inputs["retainedRoot"]["path"]);oldsource=pathlib.Path(inputs["retainedRoot"]["sourceRoot"])
 assert oldsource==oldroot/"source" and directory_identity(oldroot)==inputs["retainedRoot"]["identity"]
 path=pathlib.Path(expected["retained"]["path"]);assert path==oldsource/expected["path"]
 parents={}
 for parent in [path.parent,*path.parent.parents]:
  if parent==oldroot.parent:break
  parents[str(parent)]=directory_identity(parent)
 assert str(oldroot) in parents
 body,actual=read_owned_payload(path,expected["bytes"],expected,expected["retained"]["physical"])
 assert directory_identity(oldroot)==inputs["retainedRoot"]["identity"]
 assert all(directory_identity(pathlib.Path(path))==value for path,value in parents.items()),"retained source parent changed during bounded read"
 return body,actual,parents
if sys.flags.optimize!=0:raise SystemExit("normal nonoptimized Python required")
assert os.getuid()==os.geteuid()==999 and sys.version_info>=(3,10)
assert pathlib.Path(sys.executable).resolve()==PYTHON.resolve() and os.access(PYTHON,os.X_OK)
inputs=json.loads(INPUTS_TEXT);assert digest(INPUTS_TEXT.encode())["git"]==INPUTS_GIT
assert inputs["root"]==str(ROOT) and inputs["sourceBasis"]["actualReceivingCommit"]=="60507b10d2c8205d8ec32a9753d908ebc37d618b"
assert inputs["sourceBasis"]["actualReceivingTree"]=="1656c2ead0c5fddac0d3c35ad671cb1edad2d46b"
assert inputs["totals"]=={"files":11,"logicalBytes":664665,"sourceEntries":21,"retainedCopies":9,"retainedCopyBytes":460703,"gitBodies":2,"gitBytes":203962}
assert len(inputs["sourceFiles"])==11 and sum(x["bytes"] for x in inputs["sourceFiles"])==664665
assert len({x["path"] for x in inputs["sourceFiles"]})==11 and all(x["gitMode"]=="100644" for x in inputs["sourceFiles"])
copies=[x for x in inputs["sourceFiles"] if x["origin"]=="EXACT_RETAINED_ORIGINAL_COPY"]
gitrows=[x for x in inputs["sourceFiles"] if x["origin"] in ("EXACT_REVIEWED_FIXTURE_GIT","EXACT_CURRENT_SOURCE_GIT")]
assert len(copies)==9 and sum(x["bytes"] for x in copies)==460703
assert len(gitrows)==2 and sum(x["bytes"] for x in gitrows)==203962
assert {x["git"] for x in gitrows}=={"c40ec3862b79c61d215af7c7f2c6a3435febc7f0","6a461028a26706e67961a235f4c4cc7678762e39"}
for item in inputs["sourceFiles"]:safe_relative(item["path"])
for item in DEPENDENCIES:
 safe_relative(item["path"]);assert digest(EMBEDDED[item["path"]])=={k:item[k] for k in ("bytes","git","sha256")}
assert len(DEPENDENCIES)==1 and len(EMBEDDED)==1
assert set(inputs["sourceDirectories"])=={""}|{parent.as_posix() for item in inputs["sourceFiles"] for parent in pathlib.PurePosixPath(item["path"]).parents if parent.as_posix()!="."}
assert len(inputs["sourceDirectories"])==11
assert ROOT.parent.is_dir() and not ROOT.parent.is_symlink() and ROOT.parent.resolve()==ROOT.parent and os.access(ROOT.parent,os.W_OK|os.X_OK)
assert not ROOT.exists() and not ROOT.is_symlink(),"proposed root already exists; no overwrite or resume"
for parent in [ROOT.parent,*ROOT.parent.parents]:assert not os.path.lexists(parent/".git")
retained_root=pathlib.Path(inputs["retainedRoot"]["path"]);assert retained_root!=ROOT and retained_root.parent==ROOT.parent
retained_root_before=directory_identity(retained_root);assert retained_root_before==inputs["retainedRoot"]["identity"]
mem=int(next(x.split()[1] for x in pathlib.Path("/proc/meminfo").read_text().splitlines() if x.startswith("MemAvailable:")))*1024
free=shutil.disk_usage(ROOT.parent).free;assert mem>=ENTRY_RAM and free>=NEW+DISK_MARGIN
gh_before=executable_observation(GH,GH_RESOLVED,GH_SHA256,inputs["gitDelivery"]["bytes"])
assert not any(os.environ.get(x) for x in inputs["environmentRefusals"])
python_resolved=PYTHON.resolve();python_stat=python_resolved.stat()
assert stat.S_ISREG(python_stat.st_mode) and python_stat.st_size<=33554432,"selected Python binary is not within the bounded read expectation"
python_before=executable_observation(PYTHON,str(python_resolved),filehash(python_resolved),python_stat.st_size)
assert process_memory()<=RAM,"controller RSS exceeds separately proposed budget"
libc=ctypes.CDLL(None,use_errno=True);assert libc.prctl(36,1,0,0,0)==0
subreaper=ctypes.c_int(0);assert libc.prctl(37,ctypes.byref(subreaper),0,0,0)==0 and subreaper.value==1
proc=None;current=None;payload_cache={};lockfd=None;lock_acquired=False;root_created=False;t0=time.monotonic()
r={"schema":"hanlin-original-one-validator-materialization.v1","status":"IN_PROGRESS","started":now(),"uid":os.getuid(),"euid":os.geteuid(),"sourceBasis":inputs["sourceBasis"],"actualProductReceivingCommit":inputs["sourceBasis"]["actualReceivingCommit"],"correctedFixtureCandidateOnly":True,"inputsGit":INPUTS_GIT,"historicalElevenClosureGit":HISTORICAL_CLOSURE_GIT,"controller":{**procrows()[OWN],"subreaper":True,"pythonOptimize":sys.flags.optimize,"pythonVersion":sys.version},"root":str(ROOT),"sourceRoot":str(SRC),"checkoutOrIndexClaim":False,"productProducerExecuted":False,"testsExecuted":False,"compilerExecuted":False,"HOMEReassigned":False,"explicitNetworkMaterialization":True,"plannedExactSourceGitReads":2,"plannedRetainedCopies":9,"originalCustodyDonor":"9aed34f31527ca353046f92ea0a702576b077806","adaptedCustodyWrapper":True,"entry":{"memoryAvailableBytes":mem,"freeBytes":free},"limits":{"proposedRAMBytes":RAM,"proposedAggregateOwnedBytes":NEW,"entryFloorBytes":ENTRY_RAM,"diskMarginBytes":DISK_MARGIN,"perExactFetchSeconds":WORK_SECONDS,"checkedWholeSeconds":WHOLE_SECONDS,"providerSeconds":60,"hardWholeDeadline":False,"hardKernelQuota":False,"sampledNotContinuousPeak":True,"sampledRSSIncludesController":True,"stdoutLimitBytes":LOG_LIMIT,"stderrLimitBytes":STDERR_LIMIT,"receiptReserveBytes":RECEIPT_RESERVE},"ghBefore":gh_before,"pythonBefore":python_before,"retainedRootIdentityBefore":retained_root_before,"retainedCopiesBefore":{},"files":[],"dependencies":[],"fetches":[],"errors":[],"resourceCheckpoints":[],"maximumObservedAllocatedBytes":0,"maxSampledControllerAndFamilyRSSBytes":0,"retainedSourceWriteOperationsInController":False,"partialFailurePolicy":"Retain all owned files/logs; no cleanup, overwrite, implicit retry or repair."}
try:
 ROOT.mkdir(mode=0o700);root_created=True;owned_directory(ROOT)
 birth=ROOT.lstat();r["rootIdentity"]={"dev":birth.st_dev,"inode":birth.st_ino,"uid":birth.st_uid,"gid":birth.st_gid,"mode":oct(stat.S_IMODE(birth.st_mode))}
 for name in ("source","evidence","controllers","tmp","delivery-tmp","delivery-cache"):(ROOT/name).mkdir(mode=0o700)
 evidence_birth=EVID.lstat();r["evidenceIdentity"]={"dev":evidence_birth.st_dev,"inode":evidence_birth.st_ino,"uid":evidence_birth.st_uid,"gid":evidence_birth.st_gid,"mode":oct(stat.S_IMODE(evidence_birth.st_mode))}
 FETCH.mkdir(mode=0o700)
 for rel in sorted((x for x in inputs["sourceDirectories"] if x),key=lambda x:(x.count("/"),x)):
  p=SRC/rel;p.mkdir(mode=0o700);owned_directory(p)
 create(EVID/"EXECUTION-INPUTS.json",INPUTS_TEXT.encode())
 lockfd=os.open(EVID/"materialization.lock",os.O_CREAT|os.O_EXCL|os.O_RDWR|os.O_NOFOLLOW,0o600)
 fcntl.flock(lockfd,fcntl.LOCK_EX|fcntl.LOCK_NB);lock_acquired=True
 env=os.environ.copy();env.update({"TMPDIR":str(ROOT/"delivery-tmp"),"XDG_CACHE_HOME":str(ROOT/"delivery-cache"),"GH_PROMPT_DISABLED":"1","GH_HOST":"github.com","NO_COLOR":"1"})
 # Existing gh authentication/configuration is read through the current account; no credentials are copied or rewritten.
 r["explicitEnvironment"]={k:env[k] for k in ("TMPDIR","XDG_CACHE_HOME","GH_PROMPT_DISABLED","GH_HOST","NO_COLOR")}
 for expected in DEPENDENCIES:
  body=EMBEDDED[expected["path"]];assert digest(body)=={k:expected[k] for k in ("bytes","git","sha256")}
  p=ROOT/expected["path"];create(p,body)
  actual=bounded_identity(p,expected["bytes"]);assert "capture" not in actual and {k:actual[k] for k in ("bytes","git","sha256")}=={k:expected[k] for k in ("bytes","git","sha256")}
  r["dependencies"].append({"path":expected["path"],"origin":"EXACT_EMBEDDED_INERT_CONTROLLER","actual":actual})
 for expected in inputs["sourceFiles"]:
  checkpoint("before-source-"+expected["path"])
  if expected["origin"]=="EXACT_RETAINED_ORIGINAL_COPY":
   body,retained_identity,retained_parents=read_retained(expected)
   r["retainedCopiesBefore"][expected["path"]]={"actual":retained_identity,"parents":retained_parents}
  else:
   assert expected["origin"] in ("EXACT_REVIEWED_FIXTURE_GIT","EXACT_CURRENT_SOURCE_GIT")
   body=read_blob(expected)
  p=SRC/expected["path"];create(p,body)
  actual=bounded_identity(p,expected["bytes"]);assert "capture" not in actual and actual["uid"]==999 and actual["mode"]=="0o600" and p.lstat().st_nlink==1
  assert {k:actual[k] for k in ("bytes","git","sha256")}=={k:expected[k] for k in ("bytes","git","sha256")}
  r["files"].append({"path":expected["path"],"expectedGitMode":expected["gitMode"],"origin":expected["origin"],"actual":actual})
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
    r["sourceMembership11Exact"]={x["path"]:x["kind"] for x in r["sourceInventory"]}==expected_members and len(expected_members)==21 and all(x["uid"]==999 and not x["symlink"] and (x["kind"]!="file" or x["nlink"]==1) for x in r["sourceInventory"])
    r["all11BytesExact"]=all("capture" not in r["after"][x["path"]] and {k:r["after"][x["path"]][k] for k in ("bytes","git","sha256")}=={k:x[k] for k in ("bytes","git","sha256")} for x in inputs["sourceFiles"])
    r["allWrittenSourceTuplesUnchanged"]=all(r["after"][x["path"]]==x["actual"] for x in r["files"])
    r["dependenciesAfter"]={x["path"]:bounded_identity(ROOT/x["path"],x["bytes"]) for x in DEPENDENCIES}
    r["dependenciesExact"]=all("capture" not in r["dependenciesAfter"][x["path"]] and {k:r["dependenciesAfter"][x["path"]][k] for k in ("bytes","git","sha256")}=={k:x[k] for k in ("bytes","git","sha256")} for x in DEPENDENCIES) and all(r["dependenciesAfter"][x["path"]]==x["actual"] for x in r["dependencies"])
    r["inputExact"]=bounded_identity(EVID/"EXECUTION-INPUTS.json",len(INPUTS_TEXT.encode()))["git"]==INPUTS_GIT
    r["retainedCopiesAfter"]={}
    for expected in copies:
     retained_body,retained_actual,retained_parents=read_retained(expected)
     r["retainedCopiesAfter"][expected["path"]]={"actual":retained_actual,"parents":retained_parents}
    r["retainedRootIdentityAfter"]=directory_identity(retained_root)
    r["retainedCopiesExact"]=len(r["retainedCopiesBefore"])==9 and r["retainedCopiesAfter"]==r["retainedCopiesBefore"] and r["retainedRootIdentityAfter"]==retained_root_before
    r["gitBodiesExact"]=len(r["fetches"])==2 and {x["git"] for x in r["fetches"]}=={x["git"] for x in gitrows} and all(x.get("payloadIdentity")=={k:next(e for e in gitrows if e["git"]==x["git"])[k] for k in ("bytes","git","sha256")} for x in r["fetches"])
    r["ghAfter"]=executable_observation(GH,GH_RESOLVED,GH_SHA256)
    r["pythonAfter"]=executable_observation(PYTHON,python_before["resolved"],python_before["sha256"],python_before["bytes"])
    r["toolsPreserved"]=r["ghAfter"]==r["ghBefore"] and r["pythonAfter"]==r["pythonBefore"]
    r["auxiliaryDirectoriesEmpty"]=not any((ROOT/"tmp").iterdir())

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
 if r["elapsedSeconds"]>WHOLE_SECONDS:r["errors"].append("checked35s materialization budget exceeded during closure")
 r["knownProcessIdentities"]=[{"pid":pid,"startTicks":ticks,"last":v} for (pid,ticks),v in known.items()]
 r["controllerReturn"]="REQUIRES_INDEPENDENT_POSTFLIGHT"
 good=(len(r["files"])==11 and len(r["dependencies"])==len(DEPENDENCIES) and r.get("sourceFiles")==11 and r.get("sourceBytes")==664665 and r.get("sourceMembership11Exact") and r.get("all11BytesExact") and r.get("allWrittenSourceTuplesUnchanged") and r.get("dependenciesExact") and r.get("inputExact") and r.get("retainedCopiesExact") and r.get("gitBodiesExact") and r.get("toolsPreserved") and r.get("auxiliaryDirectoriesEmpty") and r.get("terminalBudgetWithReceiptReservePassed") and r["wholeFamilyCurrentlyAbsent"] and r["ownLockAcquired"] and r["ownLockReleased"] and r["lockDescriptorClosed"] and not r["errors"] and all(x.get("status")=="EXACT_BLOB_READ_AND_FAMILY_RETURNED" and x["stdout"].get("capture")==x["stderr"].get("capture")=="COMPLETE_STABLE" for x in r["fetches"]))
 r["status"]="MATERIALIZED_EXACT11_ORIGINAL_ONE_NOT_RUN" if good else "MATERIALIZATION_FAILED_OR_CUSTODY_INCOMPLETE"

 body=(json.dumps(r,ensure_ascii=False,indent=2,sort_keys=True)+"\n").encode()
 if len(body)>RECEIPT_RESERVE or not receipt_parent_is_owned():
  print(json.dumps({"status":"RECEIPT_UNAVAILABLE_CUSTODY_INCOMPLETE","receiptBytes":len(body),"receiptWritten":False,"rootCreated":root_created,"controller":r["controller"],"knownProcessIdentityCount":len(known),"wholeFamilyCurrentlyAbsent":r["wholeFamilyCurrentlyAbsent"],"ownLockReleased":r["ownLockReleased"],"lockDescriptorClosed":r["lockDescriptorClosed"],"errors":r["errors"]},ensure_ascii=False));raise SystemExit(1)
 create(RESULT,body)
 print(json.dumps({"receiptPath":str(RESULT),"receiptIdentity":digest(body),"status":r["status"],"controller":r["controller"],"sourceFiles":r.get("sourceFiles"),"sourceBytes":r.get("sourceBytes"),"fetchedUniqueBlobs":len(r["fetches"]),"elapsedSeconds":r["elapsedSeconds"],"familyAbsent":r["wholeFamilyCurrentlyAbsent"],"maxSampledControllerAndFamilyRSSBytes":r["maxSampledControllerAndFamilyRSSBytes"],"maximumObservedAllocatedBytes":r["maximumObservedAllocatedBytes"],"errors":r["errors"]},ensure_ascii=False))
if r["status"]!="MATERIALIZED_EXACT11_ORIGINAL_ONE_NOT_RUN":raise SystemExit(1)
