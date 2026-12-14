import os,sys,json,pathlib,hashlib,stat,subprocess,time,datetime,signal,ctypes,fcntl,shutil,resource,base64,re
# Adapted accepted absent-only delivery wrapper; no installer, wire producer or original fixture is invoked here.
ROOT=pathlib.Path("/mnt/development/projects/worktrees/hanlin-sdk-consumer-first-insertion-uid999-3be487f3-01")
SRC=ROOT/"source";SDK=ROOT/"sdk";EVID=ROOT/"evidence";FETCH=EVID/"fetch";RESULT=EVID/"materialization.json";PHASE="consumer-materialization-01"
GH=pathlib.Path("/usr/bin/gh");GH_RESOLVED="/usr/bin/gh";GH_SHA256="8b9e0e460b7373a42296b83d2683b12af7f2c6e0c7007d01252fc066acbf83cb"
RAM=268435456;NEW=16777216;OS_RESERVE=2147483648
WORK_SECONDS=8;WHOLE_SECONDS=240;LOG_LIMIT=8388608;STDERR_LIMIT=1048576;RECEIPT_RESERVE=8388608
RUNTIME_ADMISSION_TEXT="{\"phase\":\"consumer-materialization-01\",\"root\":\"/mnt/development/projects/worktrees/hanlin-sdk-consumer-first-insertion-uid999-3be487f3-01\",\"sourceCommit\":\"85d524c2ac297c19f0abe03bec764d4ec928e12a\",\"inputsGit\":\"3d2fd1e79f27c40e711c735f91f2fdc007431502\",\"observedAtUTC\":\"2026-12-14T07:54:33.094408+00:00\",\"authority\":\"Root agent-d14b8a6f85cc47e1a22c53d1d47477a3 completed named review b7c65d4600e3199209ce5678e021327dcba3bcce; fresh original39f4 readiness raw 66d90ae23f56ce88590120f84f81c89fb4cd6b62. Fleet and EXTRA allowances are retained Root conservative assumptions, not peer acknowledgment or guaranteed peaks. Main0/0 is authenticated msg-0ff01f1cabe6419f840a1f86a2161e41. No allocation release.\",\"namedPeerReviewComplete\":true,\"ownRAMBytes\":268435456,\"ownNEWBytes\":16777216,\"osRAMReserveBytes\":2147483648,\"osDiskReserveBytes\":2147483648,\"ordinaryRAMMarginBytes\":536870912,\"ordinaryDiskMarginBytes\":134217728,\"peers\":[{\"name\":\"Hanlin Main A, Root, B and C standing GCP allocations\",\"ramBytes\":0,\"newBytes\":0,\"authority\":\"Authenticated original inbox msg-0ff01f1cabe6419f840a1f86a2161e41 from agent-2ce29d90badc4a2c8c90b62fdf24379f, created1797233463; explicit standing allocations0/0, not global idle. Transient metadata stays in ordinary margins.\"},{\"name\":\"Fleet active task-9518 / Wave5B and unresolved migration planning allowance\",\"ramBytes\":3221225472,\"newBytes\":3221225472,\"authority\":\"Root retained conservative planning assumption, NOT a Fleet-authenticated forecast or upper bound. Original Fleet task1221440469347633/story1221457892337412 reports active work. Old allowance remains; no release or zeroing. Current owner clarification requested in story1221457843931601.\"},{\"name\":\"Additional shared GCP activity including historically observed SQC or unattributed workloads\",\"ramBytes\":2147483648,\"newBytes\":2147483648,\"authority\":\"Additional Root conservative planning allowance beyond Fleet, OS and ordinary margins. No assertion these workloads are absent, no owner-declared upper bound, no prior reserve released.\"},{\"name\":\"Current internal Source, Presentation and Share lanes\",\"ramBytes\":0,\"newBytes\":0,\"authority\":\"Root coordination of real agents14daa35a/ba2fd4f1/9c293c1c: current work is connector/source review only; no persistent GCP process or stage assigned. Root is sole host executor. Completed07:45 Expo observer provider0 and three own child groups returned; it is not an active worker.\"}]}"
if not isinstance(RUNTIME_ADMISSION_TEXT,str):raise SystemExit("UNBOUND_FRESH_CONSUMER_STAGE_ADMISSION_NOT_READY")
INPUTS_TEXT=r'''{
  "schema": "hanlin-sdk-first-consumer-original-execution-inputs.v1",
  "status": "SOURCE_ONLY_ORIGINAL_INSTALLER_WIRE_AND_EIGHT_TESTS_NOT_RUN",
  "root": "/mnt/development/projects/worktrees/hanlin-sdk-consumer-first-insertion-uid999-3be487f3-01",
  "repository": "davidpovarsky/hanlin-ai",
  "sourceBasis": {
    "baseCommit": "85d524c2ac297c19f0abe03bec764d4ec928e12a",
    "baseTree": "3395dd9c409d37594d7eafeb2cb72075ca43d952",
    "sourceKind": "ISOLATED_SOURCE_COMPOSITION_ON_RECEIVING_COMMIT",
    "consumerSource": {
      "git": "8ceb9e7405872a6c78cc42025602f200faf81cb1",
      "bytes": 29460,
      "sha256": "94acf88a94ada7509567038e6c4e26dc040f4abe45cd885e54ec6c9e6d3a15fa"
    },
    "consumerAuthor": {
      "git": "0573dbce3f6830362d51d0f627807a95ea28b2fe",
      "bytes": 10030,
      "sha256": "6a6269204a98c773534c062392d4d52021140e398af589f7b2aadd0c8b6743b6"
    },
    "consumerInput": {
      "git": "4a2a600a6d010bf4a961c0de7c16524f245f8f25",
      "bytes": 23524,
      "sha256": "4ff7b37a1237ada2fa63c0d8eb0d238c3c831057dd656d38e727843883782a14"
    },
    "sdkCommit": "6f3f6cd0a4ce92a7694e714c9dc8045354a1880d",
    "noCheckoutOrIndexClaim": true,
    "consumerSourceAndAuthorRole": "ORIGINAL_COMPOSITION_DONORS; current consumerInput is the complete current row authority"
  },
  "consumerInput": {
    "git": "4a2a600a6d010bf4a961c0de7c16524f245f8f25",
    "bytes": 23524,
    "sha256": "4ff7b37a1237ada2fa63c0d8eb0d238c3c831057dd656d38e727843883782a14"
  },
  "wireOperator": {
    "git": "a757473fbf253c96fe8e6be87b3fa88285ca2ed1",
    "bytes": 12667,
    "sha256": "1cfe96df047c8ebb3c9e575221897ce035470c8c726936deb8284c68a5ce0fb0"
  },
  "sourceFiles": [
    {
      "path": "source/AI_HLY.xcodeproj/project.pbxproj",
      "group": "source",
      "repository": "davidpovarsky/hanlin-ai",
      "gitMode": "100644",
      "git": "f8b85a27b995bd8aebd2560f95725a25cd4195bc",
      "bytes": 292726,
      "sha256": "9df8ddf4419df71b8eef31e29fa399b907324c025cfdb5c8ec6791187c9687d8",
      "role": "SOLE_PBX_PREIMAGE",
      "originalPath": "AI_HLY.xcodeproj/project.pbxproj"
    },
    {
      "path": "source/AI_HLY/Downstream/ScriptingPlatform/HanlinNotificationApplicationDelegate.swift",
      "group": "source",
      "repository": "davidpovarsky/hanlin-ai",
      "gitMode": "100644",
      "git": "77161c5855c7699f01be76246ecc31f372874fdf",
      "bytes": 9234,
      "sha256": "f36fbed680c79d73c7bcadfceb9a626dac6f205ccbc79dc36a6ef3b1c1af1e26",
      "role": "SCOPED_ORIGINAL_COMPOSITION",
      "originalPath": "AI_HLY/Downstream/ScriptingPlatform/HanlinNotificationApplicationDelegate.swift"
    },
    {
      "path": "source/HanlinMiniAppsApp/en.lproj/InfoPlist.strings",
      "group": "source",
      "repository": "davidpovarsky/hanlin-ai",
      "gitMode": "100644",
      "git": "5a6538cf1de4b8bf05ed0916c11b232b84bc8e65",
      "bytes": 158,
      "sha256": "607017e1d35bd727098964cdf1975e460b23843ce7a162e7489784944d67a6f5",
      "role": "EXACT_ORIGINAL_BODY",
      "originalPath": "HanlinMiniAppsApp/en.lproj/InfoPlist.strings"
    },
    {
      "path": "source/HanlinMiniAppsApp/HanlinMiniApps.entitlements",
      "group": "source",
      "repository": "davidpovarsky/hanlin-ai",
      "gitMode": "100644",
      "git": "a242e2d4ef1639de4544e5dcc383e2e1e2b941b6",
      "bytes": 1250,
      "sha256": "3b41191835437afb791dd7d9bfc9287e2051c059ef8c2c368377e8063f31292e",
      "role": "CURRENT_UNCHANGED",
      "originalPath": "HanlinMiniAppsApp/HanlinMiniApps.entitlements"
    },
    {
      "path": "source/HanlinMiniAppsApp/he.lproj/InfoPlist.strings",
      "group": "source",
      "repository": "davidpovarsky/hanlin-ai",
      "gitMode": "100644",
      "git": "f34d8222ede697a9f604916e945edfc08c67fcde",
      "bytes": 221,
      "sha256": "771254f6874417b4c159f683c95ee1d95356c64e651eace474a5aceef066f144",
      "role": "EXACT_ORIGINAL_BODY",
      "originalPath": "HanlinMiniAppsApp/he.lproj/InfoPlist.strings"
    },
    {
      "path": "source/HanlinMiniAppsApp/he.lproj/Localizable.strings",
      "group": "source",
      "repository": "davidpovarsky/hanlin-ai",
      "gitMode": "100644",
      "git": "5d9bcec12e80c5d566b3dfd134d1d7a7f64a02a0",
      "bytes": 4086,
      "sha256": "54cf14936f7c221b47218c6597c063edf306db552d1c70dea89b7163b9bbcc0f",
      "role": "EXACT_ORIGINAL_BODY",
      "originalPath": "HanlinMiniAppsApp/he.lproj/Localizable.strings"
    },
    {
      "path": "source/HanlinMiniAppsApp/Info.plist",
      "group": "source",
      "repository": "davidpovarsky/hanlin-ai",
      "gitMode": "100644",
      "git": "9848c27081d2125812637da26fd585bb0dd68872",
      "bytes": 5823,
      "sha256": "c5b224586798e10740561a18ed312ad1f4296f9b693db761bb69b64357a8f634",
      "role": "EXACT_ORIGINAL_BODY",
      "originalPath": "HanlinMiniAppsApp/Info.plist"
    },
    {
      "path": "source/HanlinMiniAppsApp/MiniAppsShortcutsNotificationPolicy.swift",
      "group": "source",
      "repository": "davidpovarsky/hanlin-ai",
      "gitMode": "100644",
      "git": "78589a648f9bb47e4537b2c429f4e509b825b6c6",
      "bytes": 545,
      "sha256": "48a1e88e3dbfff6bd32c3d908fa2f0184c47ae8269db35ff3c5bcb8d482a06ef",
      "role": "EXACT_ORIGINAL_BODY",
      "originalPath": "HanlinMiniAppsApp/MiniAppsShortcutsNotificationPolicy.swift"
    },
    {
      "path": "source/Package.swift",
      "group": "source",
      "repository": "davidpovarsky/hanlin-ai",
      "gitMode": "100644",
      "git": "6db48c23d6799f833f97e76697d43a293d283052",
      "bytes": 105651,
      "sha256": "0acf36dd3ff3256df319a3143f61d4e83303cb6daa7c85f7f95a10a28586a200",
      "role": "CURRENT_UNCHANGED",
      "originalPath": "Package.swift"
    },
    {
      "path": "source/Scripts/CI/IntegrationValidation/project_graph.py",
      "group": "source",
      "repository": "davidpovarsky/hanlin-ai",
      "gitMode": "100644",
      "git": "ac1b665311ccfa391be78204a59c4b32d230ac6c",
      "bytes": 27478,
      "sha256": "3eee7fff804cb8cf6b51b5636a4388eae8759f11d314d109d8808378c0b513ef",
      "role": "CURRENT_UNCHANGED",
      "originalPath": "Scripts/CI/IntegrationValidation/project_graph.py"
    },
    {
      "path": "source/Scripts/ProductSplit/extension_inventory.py",
      "group": "source",
      "repository": "davidpovarsky/hanlin-ai",
      "gitMode": "100644",
      "git": "f13116eae553fe5bca6ed98bd12dbf8b6c0588d0",
      "bytes": 4427,
      "sha256": "020031dea84ec3e5b5f09e399807b9fc1ea594c5bc0b7053b1fcade17cf4e3b0",
      "role": "CURRENT_UNCHANGED",
      "originalPath": "Scripts/ProductSplit/extension_inventory.py"
    },
    {
      "path": "source/Scripts/SDK/miniapps_shortcuts.json",
      "group": "source",
      "repository": "davidpovarsky/hanlin-ai",
      "gitMode": "100644",
      "git": "ed4cdb8314e037a2506f681dca15bb123a977ba0",
      "bytes": 447,
      "sha256": "6651738d426232840796e661b70c3e6c31220d4a18852d955e83df536857bc26",
      "role": "SCOPED_ORIGINAL_COMPOSITION",
      "originalPath": "Scripts/SDK/miniapps_shortcuts.json"
    },
    {
      "path": "source/Scripts/SDK/tests/test_shortcuts_sdk_host.py",
      "group": "source",
      "repository": "davidpovarsky/hanlin-ai",
      "gitMode": "100644",
      "git": "e7f4948eddd49dad4b507735e1ac9ea7fde47006",
      "bytes": 6795,
      "sha256": "52b0c61b58c9d03363821a34caa29f2c5b9a945f99c4a762cd7a62573dfb18db",
      "role": "EXACT_ORIGINAL_BODY",
      "originalPath": "Scripts/SDK/tests/test_shortcuts_sdk_host.py"
    },
    {
      "path": "source/Scripts/SDK/update_project.py",
      "group": "source",
      "repository": "davidpovarsky/hanlin-ai",
      "gitMode": "100644",
      "git": "45a4a7e51be5a2430050935e0458bd89c4842641",
      "bytes": 47991,
      "sha256": "b969dca4c5a86d6bb99327458e5d0c0467b225460e45d19806b256114eada28d",
      "role": "SCOPED_ORIGINAL_COMPOSITION",
      "originalPath": "Scripts/SDK/update_project.py"
    },
    {
      "path": "sdk/HostIntegration/install.py",
      "group": "sdk",
      "repository": "davidpovarsky/iTorahShortcutsKit",
      "gitMode": "100644",
      "git": "d96dacfba0cbf2ff84b079a5cf5985a73bb4e4f4",
      "bytes": 2119,
      "sha256": "216574cc16d5be613a5c68bb843fcd29a297a9315d3b28aba43bfc592e4b536d",
      "role": "EXACT_ORIGINAL_SDK_INPUT",
      "originalPath": "HostIntegration/install.py"
    },
    {
      "path": "sdk/HostIntegration/Devices.swift.template",
      "group": "sdk",
      "repository": "davidpovarsky/iTorahShortcutsKit",
      "gitMode": "100644",
      "git": "1b3c5eca205824b52f02c450ff603a97637eaad5",
      "bytes": 4875,
      "sha256": "1906855f5d5f089d49b5414c096a56a4845309e9ea4bb498463b473797e43a89",
      "role": "EXACT_ORIGINAL_SDK_INPUT",
      "originalPath": "HostIntegration/Devices.swift.template"
    },
    {
      "path": "sdk/HostIntegration/Diagnostics.swift.template",
      "group": "sdk",
      "repository": "davidpovarsky/iTorahShortcutsKit",
      "gitMode": "100644",
      "git": "1d20fda04d3596b18c25be45f8069b10683cc21b",
      "bytes": 1101,
      "sha256": "75ab859fbac405174c77819a2d3f4b28051bad1920b95b5e5f7ccee349dcaca1",
      "role": "EXACT_ORIGINAL_SDK_INPUT",
      "originalPath": "HostIntegration/Diagnostics.swift.template"
    },
    {
      "path": "sdk/HostIntegration/HostBindings.swift.template",
      "group": "sdk",
      "repository": "davidpovarsky/iTorahShortcutsKit",
      "gitMode": "100644",
      "git": "25025c00e20403f24e8d0545288a55b9f120735d",
      "bytes": 28571,
      "sha256": "c7e97a487dbdfa57d93b01497dfdf13b9714e700bdbd9076f1e145e8a1678dc7",
      "role": "EXACT_ORIGINAL_SDK_INPUT",
      "originalPath": "HostIntegration/HostBindings.swift.template"
    },
    {
      "path": "sdk/HostIntegration/NativeData.swift.template",
      "group": "sdk",
      "repository": "davidpovarsky/iTorahShortcutsKit",
      "gitMode": "100644",
      "git": "fefc7fc2c7cd539f70d5710d8d8d46c83e1c2c76",
      "bytes": 5026,
      "sha256": "fc523611d9f3bea13248f7b667a557653bfd63da991c79b84fc7c621ac0a372b",
      "role": "EXACT_ORIGINAL_SDK_INPUT",
      "originalPath": "HostIntegration/NativeData.swift.template"
    },
    {
      "path": "sdk/HostIntegration/Pickers.swift.template",
      "group": "sdk",
      "repository": "davidpovarsky/iTorahShortcutsKit",
      "gitMode": "100644",
      "git": "a6fd096d7c9ef132394c3c496ac69518cd7e0e39",
      "bytes": 9559,
      "sha256": "113973d3f892f7f0e0a108d87167881d8f5ca260289f31f8a699929c7f7efb4c",
      "role": "EXACT_ORIGINAL_SDK_INPUT",
      "originalPath": "HostIntegration/Pickers.swift.template"
    },
    {
      "path": "sdk/HostIntegration/Spotlight.swift.template",
      "group": "sdk",
      "repository": "davidpovarsky/iTorahShortcutsKit",
      "gitMode": "100644",
      "git": "b615aa027c35f19877b67538a5359dadfd768a5c",
      "bytes": 1185,
      "sha256": "a680792ed1c96f57dd89a5395b21daa2de3a1532de0a44066dd09f8078cbd712",
      "role": "EXACT_ORIGINAL_SDK_INPUT",
      "originalPath": "HostIntegration/Spotlight.swift.template"
    }
  ],
  "postInstallerFiles": [
    {
      "path": "source/AI_HLY.xcodeproj/project.pbxproj",
      "group": "source",
      "repository": "davidpovarsky/hanlin-ai",
      "gitMode": "100644",
      "git": "f8b85a27b995bd8aebd2560f95725a25cd4195bc",
      "bytes": 292726,
      "sha256": "9df8ddf4419df71b8eef31e29fa399b907324c025cfdb5c8ec6791187c9687d8",
      "role": "SOLE_PBX_PREIMAGE",
      "originalPath": "AI_HLY.xcodeproj/project.pbxproj"
    },
    {
      "path": "source/AI_HLY/Downstream/ScriptingPlatform/HanlinNotificationApplicationDelegate.swift",
      "group": "source",
      "repository": "davidpovarsky/hanlin-ai",
      "gitMode": "100644",
      "git": "77161c5855c7699f01be76246ecc31f372874fdf",
      "bytes": 9234,
      "sha256": "f36fbed680c79d73c7bcadfceb9a626dac6f205ccbc79dc36a6ef3b1c1af1e26",
      "role": "SCOPED_ORIGINAL_COMPOSITION",
      "originalPath": "AI_HLY/Downstream/ScriptingPlatform/HanlinNotificationApplicationDelegate.swift"
    },
    {
      "path": "source/HanlinMiniAppsApp/en.lproj/InfoPlist.strings",
      "group": "source",
      "repository": "davidpovarsky/hanlin-ai",
      "gitMode": "100644",
      "git": "5a6538cf1de4b8bf05ed0916c11b232b84bc8e65",
      "bytes": 158,
      "sha256": "607017e1d35bd727098964cdf1975e460b23843ce7a162e7489784944d67a6f5",
      "role": "EXACT_ORIGINAL_BODY",
      "originalPath": "HanlinMiniAppsApp/en.lproj/InfoPlist.strings"
    },
    {
      "path": "source/HanlinMiniAppsApp/HanlinMiniApps.entitlements",
      "group": "source",
      "repository": "davidpovarsky/hanlin-ai",
      "gitMode": "100644",
      "git": "a242e2d4ef1639de4544e5dcc383e2e1e2b941b6",
      "bytes": 1250,
      "sha256": "3b41191835437afb791dd7d9bfc9287e2051c059ef8c2c368377e8063f31292e",
      "role": "CURRENT_UNCHANGED",
      "originalPath": "HanlinMiniAppsApp/HanlinMiniApps.entitlements"
    },
    {
      "path": "source/HanlinMiniAppsApp/he.lproj/InfoPlist.strings",
      "group": "source",
      "repository": "davidpovarsky/hanlin-ai",
      "gitMode": "100644",
      "git": "f34d8222ede697a9f604916e945edfc08c67fcde",
      "bytes": 221,
      "sha256": "771254f6874417b4c159f683c95ee1d95356c64e651eace474a5aceef066f144",
      "role": "EXACT_ORIGINAL_BODY",
      "originalPath": "HanlinMiniAppsApp/he.lproj/InfoPlist.strings"
    },
    {
      "path": "source/HanlinMiniAppsApp/he.lproj/Localizable.strings",
      "group": "source",
      "repository": "davidpovarsky/hanlin-ai",
      "gitMode": "100644",
      "git": "5d9bcec12e80c5d566b3dfd134d1d7a7f64a02a0",
      "bytes": 4086,
      "sha256": "54cf14936f7c221b47218c6597c063edf306db552d1c70dea89b7163b9bbcc0f",
      "role": "EXACT_ORIGINAL_BODY",
      "originalPath": "HanlinMiniAppsApp/he.lproj/Localizable.strings"
    },
    {
      "path": "source/HanlinMiniAppsApp/Info.plist",
      "group": "source",
      "repository": "davidpovarsky/hanlin-ai",
      "gitMode": "100644",
      "git": "9848c27081d2125812637da26fd585bb0dd68872",
      "bytes": 5823,
      "sha256": "c5b224586798e10740561a18ed312ad1f4296f9b693db761bb69b64357a8f634",
      "role": "EXACT_ORIGINAL_BODY",
      "originalPath": "HanlinMiniAppsApp/Info.plist"
    },
    {
      "path": "source/HanlinMiniAppsApp/MiniAppsShortcutsNotificationPolicy.swift",
      "group": "source",
      "repository": "davidpovarsky/hanlin-ai",
      "gitMode": "100644",
      "git": "78589a648f9bb47e4537b2c429f4e509b825b6c6",
      "bytes": 545,
      "sha256": "48a1e88e3dbfff6bd32c3d908fa2f0184c47ae8269db35ff3c5bcb8d482a06ef",
      "role": "EXACT_ORIGINAL_BODY",
      "originalPath": "HanlinMiniAppsApp/MiniAppsShortcutsNotificationPolicy.swift"
    },
    {
      "path": "source/HanlinMiniAppsApp/ShortcutsSDK/Devices.swift",
      "group": "source",
      "repository": "davidpovarsky/hanlin-ai",
      "gitMode": "100644",
      "git": "1b3c5eca205824b52f02c450ff603a97637eaad5",
      "bytes": 4875,
      "sha256": "1906855f5d5f089d49b5414c096a56a4845309e9ea4bb498463b473797e43a89",
      "role": "ORIGINAL_INSTALLER_OUTPUT",
      "originalPath": "HanlinMiniAppsApp/ShortcutsSDK/Devices.swift"
    },
    {
      "path": "source/HanlinMiniAppsApp/ShortcutsSDK/Diagnostics.swift",
      "group": "source",
      "repository": "davidpovarsky/hanlin-ai",
      "gitMode": "100644",
      "git": "1d20fda04d3596b18c25be45f8069b10683cc21b",
      "bytes": 1101,
      "sha256": "75ab859fbac405174c77819a2d3f4b28051bad1920b95b5e5f7ccee349dcaca1",
      "role": "ORIGINAL_INSTALLER_OUTPUT",
      "originalPath": "HanlinMiniAppsApp/ShortcutsSDK/Diagnostics.swift"
    },
    {
      "path": "source/HanlinMiniAppsApp/ShortcutsSDK/HostBindings.swift",
      "group": "source",
      "repository": "davidpovarsky/hanlin-ai",
      "gitMode": "100644",
      "git": "25025c00e20403f24e8d0545288a55b9f120735d",
      "bytes": 28571,
      "sha256": "c7e97a487dbdfa57d93b01497dfdf13b9714e700bdbd9076f1e145e8a1678dc7",
      "role": "ORIGINAL_INSTALLER_OUTPUT",
      "originalPath": "HanlinMiniAppsApp/ShortcutsSDK/HostBindings.swift"
    },
    {
      "path": "source/HanlinMiniAppsApp/ShortcutsSDK/NativeData.swift",
      "group": "source",
      "repository": "davidpovarsky/hanlin-ai",
      "gitMode": "100644",
      "git": "fefc7fc2c7cd539f70d5710d8d8d46c83e1c2c76",
      "bytes": 5026,
      "sha256": "fc523611d9f3bea13248f7b667a557653bfd63da991c79b84fc7c621ac0a372b",
      "role": "ORIGINAL_INSTALLER_OUTPUT",
      "originalPath": "HanlinMiniAppsApp/ShortcutsSDK/NativeData.swift"
    },
    {
      "path": "source/HanlinMiniAppsApp/ShortcutsSDK/Pickers.swift",
      "group": "source",
      "repository": "davidpovarsky/hanlin-ai",
      "gitMode": "100644",
      "git": "a6fd096d7c9ef132394c3c496ac69518cd7e0e39",
      "bytes": 9559,
      "sha256": "113973d3f892f7f0e0a108d87167881d8f5ca260289f31f8a699929c7f7efb4c",
      "role": "ORIGINAL_INSTALLER_OUTPUT",
      "originalPath": "HanlinMiniAppsApp/ShortcutsSDK/Pickers.swift"
    },
    {
      "path": "source/HanlinMiniAppsApp/ShortcutsSDK/Spotlight.swift",
      "group": "source",
      "repository": "davidpovarsky/hanlin-ai",
      "gitMode": "100644",
      "git": "b615aa027c35f19877b67538a5359dadfd768a5c",
      "bytes": 1185,
      "sha256": "a680792ed1c96f57dd89a5395b21daa2de3a1532de0a44066dd09f8078cbd712",
      "role": "ORIGINAL_INSTALLER_OUTPUT",
      "originalPath": "HanlinMiniAppsApp/ShortcutsSDK/Spotlight.swift"
    },
    {
      "path": "source/Package.swift",
      "group": "source",
      "repository": "davidpovarsky/hanlin-ai",
      "gitMode": "100644",
      "git": "6db48c23d6799f833f97e76697d43a293d283052",
      "bytes": 105651,
      "sha256": "0acf36dd3ff3256df319a3143f61d4e83303cb6daa7c85f7f95a10a28586a200",
      "role": "CURRENT_UNCHANGED",
      "originalPath": "Package.swift"
    },
    {
      "path": "source/Scripts/CI/IntegrationValidation/project_graph.py",
      "group": "source",
      "repository": "davidpovarsky/hanlin-ai",
      "gitMode": "100644",
      "git": "ac1b665311ccfa391be78204a59c4b32d230ac6c",
      "bytes": 27478,
      "sha256": "3eee7fff804cb8cf6b51b5636a4388eae8759f11d314d109d8808378c0b513ef",
      "role": "CURRENT_UNCHANGED",
      "originalPath": "Scripts/CI/IntegrationValidation/project_graph.py"
    },
    {
      "path": "source/Scripts/ProductSplit/extension_inventory.py",
      "group": "source",
      "repository": "davidpovarsky/hanlin-ai",
      "gitMode": "100644",
      "git": "f13116eae553fe5bca6ed98bd12dbf8b6c0588d0",
      "bytes": 4427,
      "sha256": "020031dea84ec3e5b5f09e399807b9fc1ea594c5bc0b7053b1fcade17cf4e3b0",
      "role": "CURRENT_UNCHANGED",
      "originalPath": "Scripts/ProductSplit/extension_inventory.py"
    },
    {
      "path": "source/Scripts/SDK/miniapps_shortcuts.json",
      "group": "source",
      "repository": "davidpovarsky/hanlin-ai",
      "gitMode": "100644",
      "git": "ed4cdb8314e037a2506f681dca15bb123a977ba0",
      "bytes": 447,
      "sha256": "6651738d426232840796e661b70c3e6c31220d4a18852d955e83df536857bc26",
      "role": "SCOPED_ORIGINAL_COMPOSITION",
      "originalPath": "Scripts/SDK/miniapps_shortcuts.json"
    },
    {
      "path": "source/Scripts/SDK/tests/test_shortcuts_sdk_host.py",
      "group": "source",
      "repository": "davidpovarsky/hanlin-ai",
      "gitMode": "100644",
      "git": "e7f4948eddd49dad4b507735e1ac9ea7fde47006",
      "bytes": 6795,
      "sha256": "52b0c61b58c9d03363821a34caa29f2c5b9a945f99c4a762cd7a62573dfb18db",
      "role": "EXACT_ORIGINAL_BODY",
      "originalPath": "Scripts/SDK/tests/test_shortcuts_sdk_host.py"
    },
    {
      "path": "source/Scripts/SDK/update_project.py",
      "group": "source",
      "repository": "davidpovarsky/hanlin-ai",
      "gitMode": "100644",
      "git": "45a4a7e51be5a2430050935e0458bd89c4842641",
      "bytes": 47991,
      "sha256": "b969dca4c5a86d6bb99327458e5d0c0467b225460e45d19806b256114eada28d",
      "role": "SCOPED_ORIGINAL_COMPOSITION",
      "originalPath": "Scripts/SDK/update_project.py"
    },
    {
      "path": "sdk/HostIntegration/install.py",
      "group": "sdk",
      "repository": "davidpovarsky/iTorahShortcutsKit",
      "gitMode": "100644",
      "git": "d96dacfba0cbf2ff84b079a5cf5985a73bb4e4f4",
      "bytes": 2119,
      "sha256": "216574cc16d5be613a5c68bb843fcd29a297a9315d3b28aba43bfc592e4b536d",
      "role": "EXACT_ORIGINAL_SDK_INPUT",
      "originalPath": "HostIntegration/install.py"
    },
    {
      "path": "sdk/HostIntegration/Devices.swift.template",
      "group": "sdk",
      "repository": "davidpovarsky/iTorahShortcutsKit",
      "gitMode": "100644",
      "git": "1b3c5eca205824b52f02c450ff603a97637eaad5",
      "bytes": 4875,
      "sha256": "1906855f5d5f089d49b5414c096a56a4845309e9ea4bb498463b473797e43a89",
      "role": "EXACT_ORIGINAL_SDK_INPUT",
      "originalPath": "HostIntegration/Devices.swift.template"
    },
    {
      "path": "sdk/HostIntegration/Diagnostics.swift.template",
      "group": "sdk",
      "repository": "davidpovarsky/iTorahShortcutsKit",
      "gitMode": "100644",
      "git": "1d20fda04d3596b18c25be45f8069b10683cc21b",
      "bytes": 1101,
      "sha256": "75ab859fbac405174c77819a2d3f4b28051bad1920b95b5e5f7ccee349dcaca1",
      "role": "EXACT_ORIGINAL_SDK_INPUT",
      "originalPath": "HostIntegration/Diagnostics.swift.template"
    },
    {
      "path": "sdk/HostIntegration/HostBindings.swift.template",
      "group": "sdk",
      "repository": "davidpovarsky/iTorahShortcutsKit",
      "gitMode": "100644",
      "git": "25025c00e20403f24e8d0545288a55b9f120735d",
      "bytes": 28571,
      "sha256": "c7e97a487dbdfa57d93b01497dfdf13b9714e700bdbd9076f1e145e8a1678dc7",
      "role": "EXACT_ORIGINAL_SDK_INPUT",
      "originalPath": "HostIntegration/HostBindings.swift.template"
    },
    {
      "path": "sdk/HostIntegration/NativeData.swift.template",
      "group": "sdk",
      "repository": "davidpovarsky/iTorahShortcutsKit",
      "gitMode": "100644",
      "git": "fefc7fc2c7cd539f70d5710d8d8d46c83e1c2c76",
      "bytes": 5026,
      "sha256": "fc523611d9f3bea13248f7b667a557653bfd63da991c79b84fc7c621ac0a372b",
      "role": "EXACT_ORIGINAL_SDK_INPUT",
      "originalPath": "HostIntegration/NativeData.swift.template"
    },
    {
      "path": "sdk/HostIntegration/Pickers.swift.template",
      "group": "sdk",
      "repository": "davidpovarsky/iTorahShortcutsKit",
      "gitMode": "100644",
      "git": "a6fd096d7c9ef132394c3c496ac69518cd7e0e39",
      "bytes": 9559,
      "sha256": "113973d3f892f7f0e0a108d87167881d8f5ca260289f31f8a699929c7f7efb4c",
      "role": "EXACT_ORIGINAL_SDK_INPUT",
      "originalPath": "HostIntegration/Pickers.swift.template"
    },
    {
      "path": "sdk/HostIntegration/Spotlight.swift.template",
      "group": "sdk",
      "repository": "davidpovarsky/iTorahShortcutsKit",
      "gitMode": "100644",
      "git": "b615aa027c35f19877b67538a5359dadfd768a5c",
      "bytes": 1185,
      "sha256": "a680792ed1c96f57dd89a5395b21daa2de3a1532de0a44066dd09f8078cbd712",
      "role": "EXACT_ORIGINAL_SDK_INPUT",
      "originalPath": "HostIntegration/Spotlight.swift.template"
    }
  ],
  "installerOutputs": [
    {
      "path": "source/HanlinMiniAppsApp/ShortcutsSDK/Devices.swift",
      "group": "source",
      "repository": "davidpovarsky/hanlin-ai",
      "gitMode": "100644",
      "git": "1b3c5eca205824b52f02c450ff603a97637eaad5",
      "bytes": 4875,
      "sha256": "1906855f5d5f089d49b5414c096a56a4845309e9ea4bb498463b473797e43a89",
      "role": "ORIGINAL_INSTALLER_OUTPUT",
      "originalPath": "HanlinMiniAppsApp/ShortcutsSDK/Devices.swift"
    },
    {
      "path": "source/HanlinMiniAppsApp/ShortcutsSDK/Diagnostics.swift",
      "group": "source",
      "repository": "davidpovarsky/hanlin-ai",
      "gitMode": "100644",
      "git": "1d20fda04d3596b18c25be45f8069b10683cc21b",
      "bytes": 1101,
      "sha256": "75ab859fbac405174c77819a2d3f4b28051bad1920b95b5e5f7ccee349dcaca1",
      "role": "ORIGINAL_INSTALLER_OUTPUT",
      "originalPath": "HanlinMiniAppsApp/ShortcutsSDK/Diagnostics.swift"
    },
    {
      "path": "source/HanlinMiniAppsApp/ShortcutsSDK/HostBindings.swift",
      "group": "source",
      "repository": "davidpovarsky/hanlin-ai",
      "gitMode": "100644",
      "git": "25025c00e20403f24e8d0545288a55b9f120735d",
      "bytes": 28571,
      "sha256": "c7e97a487dbdfa57d93b01497dfdf13b9714e700bdbd9076f1e145e8a1678dc7",
      "role": "ORIGINAL_INSTALLER_OUTPUT",
      "originalPath": "HanlinMiniAppsApp/ShortcutsSDK/HostBindings.swift"
    },
    {
      "path": "source/HanlinMiniAppsApp/ShortcutsSDK/NativeData.swift",
      "group": "source",
      "repository": "davidpovarsky/hanlin-ai",
      "gitMode": "100644",
      "git": "fefc7fc2c7cd539f70d5710d8d8d46c83e1c2c76",
      "bytes": 5026,
      "sha256": "fc523611d9f3bea13248f7b667a557653bfd63da991c79b84fc7c621ac0a372b",
      "role": "ORIGINAL_INSTALLER_OUTPUT",
      "originalPath": "HanlinMiniAppsApp/ShortcutsSDK/NativeData.swift"
    },
    {
      "path": "source/HanlinMiniAppsApp/ShortcutsSDK/Pickers.swift",
      "group": "source",
      "repository": "davidpovarsky/hanlin-ai",
      "gitMode": "100644",
      "git": "a6fd096d7c9ef132394c3c496ac69518cd7e0e39",
      "bytes": 9559,
      "sha256": "113973d3f892f7f0e0a108d87167881d8f5ca260289f31f8a699929c7f7efb4c",
      "role": "ORIGINAL_INSTALLER_OUTPUT",
      "originalPath": "HanlinMiniAppsApp/ShortcutsSDK/Pickers.swift"
    },
    {
      "path": "source/HanlinMiniAppsApp/ShortcutsSDK/Spotlight.swift",
      "group": "source",
      "repository": "davidpovarsky/hanlin-ai",
      "gitMode": "100644",
      "git": "b615aa027c35f19877b67538a5359dadfd768a5c",
      "bytes": 1185,
      "sha256": "a680792ed1c96f57dd89a5395b21daa2de3a1532de0a44066dd09f8078cbd712",
      "role": "ORIGINAL_INSTALLER_OUTPUT",
      "originalPath": "HanlinMiniAppsApp/ShortcutsSDK/Spotlight.swift"
    }
  ],
  "sourceDirectories": [
    "",
    "AI_HLY",
    "AI_HLY.xcodeproj",
    "AI_HLY/Downstream",
    "AI_HLY/Downstream/ScriptingPlatform",
    "HanlinMiniAppsApp",
    "HanlinMiniAppsApp/en.lproj",
    "HanlinMiniAppsApp/he.lproj",
    "Scripts",
    "Scripts/CI",
    "Scripts/CI/IntegrationValidation",
    "Scripts/ProductSplit",
    "Scripts/SDK",
    "Scripts/SDK/tests"
  ],
  "sdkDirectories": [
    "",
    "HostIntegration"
  ],
  "postInstallerSourceDirectories": [
    "",
    "AI_HLY",
    "AI_HLY.xcodeproj",
    "AI_HLY/Downstream",
    "AI_HLY/Downstream/ScriptingPlatform",
    "HanlinMiniAppsApp",
    "HanlinMiniAppsApp/ShortcutsSDK",
    "HanlinMiniAppsApp/en.lproj",
    "HanlinMiniAppsApp/he.lproj",
    "Scripts",
    "Scripts/CI",
    "Scripts/CI/IntegrationValidation",
    "Scripts/ProductSplit",
    "Scripts/SDK",
    "Scripts/SDK/tests"
  ],
  "totals": {
    "initialFiles": 21,
    "initialHanlinFiles": 14,
    "initialSDKFiles": 7,
    "initialBytes": 559268,
    "postInstallerFiles": 27,
    "postInstallerHanlinFiles": 20,
    "postInstallerSDKFiles": 7,
    "postInstallerBytes": 609585,
    "generatedFiles": 6,
    "generatedBytes": 50317
  },
  "gitDelivery": {
    "path": "/usr/bin/gh",
    "resolved": "/usr/bin/gh",
    "bytes": 41373856,
    "sha256": "8b9e0e460b7373a42296b83d2683b12af7f2c6e0c7007d01252fc066acbf83cb",
    "actualIdentityReceipt": "aac822f2ddd9e44c04518d931a7f06a8ad453b45",
    "authorization": "Existing authorized GitHub account/configuration only; no credentials/configuration copied or changed.",
    "repositoryWhitelist": [
      "davidpovarsky/hanlin-ai",
      "davidpovarsky/iTorahShortcutsKit"
    ],
    "sourceBodyReads": "Twenty-one initial physical input bodies. Six expected output identities are aliases of the exact staged SDK templates; do not create their Hanlin destinations before the original installer."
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
    "precision": "Raw dae98 observation is unchanged historical interpreter/link and common worktree-parent authority only. Its plannedRoot/rootExists/capacity refer to the old portable32 root and are not claimed for this new namespace. New root absence, selected tool whole identity and fresh admission are checked by the future controls.",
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
    "__PYVENV_LAUNCHER__"
  ],
  "explicitEnvironment": {
    "TMPDIR": "ROOT/tmp",
    "PYTHONDONTWRITEBYTECODE": "1",
    "PYTHONNOUSERSITE": "1",
    "PYTHONUTF8": "1",
    "HOME": "UNCHANGED"
  },
  "commands": [
    {
      "label": "installer01",
      "argv": [
        "/usr/bin/python3",
        "-B",
        "/mnt/development/projects/worktrees/hanlin-sdk-consumer-first-insertion-uid999-3be487f3-01/sdk/HostIntegration/install.py",
        "/mnt/development/projects/worktrees/hanlin-sdk-consumer-first-insertion-uid999-3be487f3-01/source/HanlinMiniAppsApp/ShortcutsSDK",
        "--modules",
        "bridge",
        "pickers",
        "data",
        "devices",
        "spotlight",
        "diagnostics"
      ],
      "outerSeconds": 20
    },
    {
      "label": "generation01",
      "argv": [
        "/usr/bin/python3",
        "-B",
        "/mnt/development/projects/worktrees/hanlin-sdk-consumer-first-insertion-uid999-3be487f3-01/evidence/generation01/APPLY-FIRST-INSERTION.py"
      ],
      "outerSeconds": 60
    },
    {
      "label": "tests01",
      "argv": [
        "/usr/bin/python3",
        "-B",
        "Scripts/SDK/tests/test_shortcuts_sdk_host.py",
        "-v"
      ],
      "outerSeconds": 60
    }
  ],
  "originalMethodNames": [
    "test_compile_opt_in_has_one_executable_owner",
    "test_existing_extension_and_signing_inventory_is_preserved",
    "test_hanlin_keeps_its_original_snippet_and_share_owners",
    "test_immutable_pin_and_generator_idempotency",
    "test_moving_ref_is_rejected",
    "test_original_sdk_links_only_into_miniapps",
    "test_pin_update_preserves_every_other_graph_object",
    "test_storage_namespace_uses_existing_entitled_group"
  ],
  "originalMethodCount": 8,
  "originalAssertionSites": 26,
  "originalCommands": {
    "historicalCommands": "0a07101a751a5680b2b5a7187e006c144d6c5e67",
    "historicalMacController": "ca04d88ec7835b79e1f3a0e003ad384725701b57",
    "unchangedDurations": [
      20,
      60,
      60
    ],
    "venueChange": "Only selected qualified original /usr/bin/python3 and fresh paths; no Mac admission, host identity or historical installed-state assumptions transferred."
  },
  "expectedEffects": {
    "stage": "Fresh absent-only root with fourteen Hanlin files and seven SDK files; original six destination files and their ShortcutsSDK directory absent.",
    "installer": "Unchanged d96d installer creates the six exact output bodies under source/HanlinMiniAppsApp/ShortcutsSDK. All21 initial physical file identities stay exact.",
    "baseline": "Create the exact f320 schema only from actual post-installer source20 and evidence directory tuples; no expected physical values or product hashes substituted for observations.",
    "operator": "Create a separate three-literal bound f320 file after baseline, with whole reverse to the preserved template, and invoke its original direct wire function. Exact five added/five modified PBX objects; all other graph and raw-object spans preserved.",
    "fixture": "Run the unchanged direct eight-method module once only after a successful exact producer receipt; original TemporaryDirectory config cases remain below owned TMPDIR.",
    "final": "Six actual installed files plus a single PBX output; all other26 final input bodies remain exact, sdk7 immutable, source20 complete, controls/logs/partial residues retained.",
    "foreignRoots": "No read, mutation, cleanup or grant to portable32, original installer-two, historical Mac or Main roots.",
    "providerWideValidateGraph": "EXCLUDED_OWNER_UNKNOWN",
    "nativeExecution": false,
    "automaticRetry": false,
    "automaticRollback": false
  },
  "proposedBounds": {
    "stage": {
      "combinedRAMBytes": 268435456,
      "wholeNamespaceBytes": 16777216,
      "receiptReserveBytes": 8388608,
      "stdoutBytes": 8388608,
      "stderrBytes": 1048576,
      "perFetchSeconds": 8,
      "checkedWholeSeconds": 240,
      "providerSeconds": 300
    },
    "execution": {
      "descendantRAMBytes": 201326592,
      "controllerAllowanceBytes": 67108864,
      "totalRAMForecastBytes": 268435456,
      "wholeNamespaceBytes": 16777216,
      "receiptReserveBytes": 8388608,
      "mergedLogBytes": 4194304,
      "originalPhaseSeconds": [
        20,
        60,
        60
      ],
      "prospectiveWholeSeconds": 165,
      "providerSeconds": 240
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
      "notAReservation": true
    },
    "precision": "Root explicitly approved these prospective pure-Python caps. They replace portable32's512+128MiB/64MiB and historical Mac/installer admission; no silent policy inheritance. Full root allocation includes staged inputs, exact fetch logs, bound control, baseline, producer receipt, command logs and final receipt. Sampled RSS and prospective decision deadline are not kernel quotas; fresh Root named-ledger fit remains mandatory."
  },
  "controlDonors": {
    "portableStager": {
      "git": "23f4fd94c81ee4f9a77d8f80ebe81de384e65dcb",
      "bytes": 55728,
      "sha256": "bcc7a0a2598eb62df9eeb86349c5f5efcd76edceafd194752f596d109d0a53b1"
    },
    "portableRunner": {
      "git": "64bf07c3c5084fe0f601c7c0d5a3dc982b4dc7f5",
      "bytes": 32647,
      "sha256": "ec6bf1af9fec7aaa0118dc10313eca3f9bffde9a13739ca2b1b8d2c714a8b3f6"
    },
    "originalInstallerStager": {
      "git": "9aed34f31527ca353046f92ea0a702576b077806",
      "bytes": 41641,
      "sha256": "b8594a8e22a3e2e823a0186fb2e70dff37055964689bbf0c7e0fc9a1c4aa826b"
    },
    "originalInstallerRunner": {
      "git": "c14ed05b318e5c8990dc85c3494d3e4dd8d23016",
      "bytes": 27219,
      "sha256": "9cc45290b02c7777c1194301a062390b2f836e2231963cf5072e510caf31fcb7"
    },
    "historicalMacController": {
      "git": "ca04d88ec7835b79e1f3a0e003ad384725701b57",
      "bytes": 10092,
      "sha256": "4a8a2a42553da8b046e3d72e3aad6b147c4bbe5b67e30ce3c73d183d621f2aa4"
    },
    "historicalCommands": {
      "git": "0a07101a751a5680b2b5a7187e006c144d6c5e67",
      "bytes": 1527,
      "sha256": "03b2b14be9f82c00700c37dc3133fedc4cc1f6711f99e818d16056caaaeaeec1"
    }
  },
  "readiness": {
    "stageAdmission": null,
    "rootDevice": null,
    "rootInode": null,
    "materializationGit": null,
    "executionAdmission": null,
    "postInstallerBaseline": null,
    "boundWireOperator": null,
    "actualPBX": null,
    "actualEightTestResult": null,
    "independentReturn": null
  }
}
'''
INPUTS_GIT="3d2fd1e79f27c40e711c735f91f2fdc007431502";CONSUMER_INPUT_GIT="4a2a600a6d010bf4a961c0de7c16524f245f8f25"
DEPENDENCIES=json.loads(r'''[{"path":"evidence/FIRST-INSERTION-INPUTS.json","git":"4a2a600a6d010bf4a961c0de7c16524f245f8f25","bytes":23524,"sha256":"4ff7b37a1237ada2fa63c0d8eb0d238c3c831057dd656d38e727843883782a14"},{"path":"controllers/APPLY-FIRST-INSERTION-TEMPLATE.py","git":"a757473fbf253c96fe8e6be87b3fa88285ca2ed1","bytes":12667,"sha256":"1cfe96df047c8ebb3c9e575221897ce035470c8c726936deb8284c68a5ce0fb0"},{"path":"controllers/run_original_consumer.py","git":"37a270910f5e619ee65b6eee617ac2aed218efc7","bytes":42960,"sha256":"1b64a0dc15b5efc9e4f16c069dbdbbd1ef0746c922af6768d10fa8ef03ad043c"}]''')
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
def source_inventory(base=SRC):
 rows=[]
 for parent,dirs,files in os.walk(base,followlinks=False):
  for name in sorted(dirs+files):
   assert len(rows)<512,"selected source membership cap512"
   p=pathlib.Path(parent)/name;s=p.lstat()
   rows.append({"path":p.relative_to(base).as_posix(),"kind":"directory" if stat.S_ISDIR(s.st_mode) else "file" if stat.S_ISREG(s.st_mode) else "other","uid":s.st_uid,"nlink":s.st_nlink,"symlink":stat.S_ISLNK(s.st_mode)})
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
 repository=expected.get("repository","davidpovarsky/hanlin-ai")
 assert repository in ("davidpovarsky/hanlin-ai","davidpovarsky/iTorahShortcutsKit"),"only the two original repositories"
 if sha in payload_cache:
  body=payload_cache[sha];assert digest(body)=={k:expected[k] for k in ("bytes","git","sha256")}
  return body
 checkpoint("before-fetch-"+sha)
 assert not family(),"owned descendant remains before exact blob read"
 assert executable_observation(GH,GH_RESOLVED,GH_SHA256)==gh_before,"gh binary changed"
 stdout=FETCH/(sha+".json");stderr=FETCH/(sha+".stderr")
 assert not stdout.exists() and not stdout.is_symlink() and not stderr.exists() and not stderr.is_symlink()
 proc=None;current={"git":sha,"argv":[str(GH),"api","repos/"+repository+"/git/blobs/"+sha],"started":now(),"returncode":None,"status":"IN_PROGRESS"}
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
assert inputs["schema"]=="hanlin-sdk-first-consumer-original-execution-inputs.v1"
assert inputs["root"]==str(ROOT) and inputs["sourceBasis"]["baseCommit"]=="85d524c2ac297c19f0abe03bec764d4ec928e12a"
assert inputs["sourceBasis"]["baseTree"]=="3395dd9c409d37594d7eafeb2cb72075ca43d952"
assert inputs["sourceBasis"]["sourceKind"]=="ISOLATED_SOURCE_COMPOSITION_ON_RECEIVING_COMMIT"
assert len(inputs["sourceFiles"])==21 and sum(x["bytes"] for x in inputs["sourceFiles"])==559268
assert len(inputs["postInstallerFiles"])==27 and sum(x["bytes"] for x in inputs["postInstallerFiles"])==609585
assert len({x["path"] for x in inputs["sourceFiles"]})==21 and all(x["gitMode"]=="100644" for x in inputs["postInstallerFiles"])
assert len(inputs["installerOutputs"])==6 and sum(x["bytes"] for x in inputs["installerOutputs"])==50317
assert {x["path"] for x in inputs["postInstallerFiles"]}=={x["path"] for x in inputs["sourceFiles"]}|{x["path"] for x in inputs["installerOutputs"]}
for item in inputs["postInstallerFiles"]:
 safe_relative(item["path"]);safe_relative(item["originalPath"])
 assert item["group"] in ("source","sdk") and item["path"]==item["group"]+"/"+item["originalPath"]
 assert item["repository"]==("davidpovarsky/hanlin-ai" if item["group"]=="source" else "davidpovarsky/iTorahShortcutsKit")
for item in DEPENDENCIES:safe_relative(item["path"])
assert len([x for x in inputs["sourceFiles"] if x["group"]=="source"])==14 and len([x for x in inputs["sourceFiles"] if x["group"]=="sdk"])==7
for group,key in (("source","sourceDirectories"),("sdk","sdkDirectories")):
 assert set(inputs[key])=={""}|{parent.as_posix() for item in inputs["sourceFiles"] if item["group"]==group for parent in pathlib.PurePosixPath(item["originalPath"]).parents if parent.as_posix()!="."}
assert "HanlinMiniAppsApp/ShortcutsSDK" not in inputs["sourceDirectories"]
assert len(DEPENDENCIES)==3 and {x["path"] for x in DEPENDENCIES}=={"evidence/FIRST-INSERTION-INPUTS.json","controllers/APPLY-FIRST-INSERTION-TEMPLATE.py","controllers/run_original_consumer.py"}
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
r={"schema":"hanlin-sdk-consumer-exact21-materialization.v1","phase":PHASE,"status":"IN_PROGRESS","started":now(),"uid":os.getuid(),"euid":os.geteuid(),
 "baseSourceCommit":inputs["sourceBasis"]["baseCommit"],"baseSourceTree":inputs["sourceBasis"]["baseTree"],"sourceKind":inputs["sourceBasis"]["sourceKind"],
 "sourceReceipt":inputs["sourceBasis"]["consumerSource"],"sdkCommit":inputs["sourceBasis"]["sdkCommit"],"inputsGit":INPUTS_GIT,"consumerInputGit":CONSUMER_INPUT_GIT,
 "controller":{**procrows()[OWN],"subreaper":True,"pythonOptimize":sys.flags.optimize,"pythonVersion":sys.version},"root":str(ROOT),"sourceRoot":str(SRC),"sdkRoot":str(SDK),
 "checkoutOrIndexClaim":False,"productProducerExecuted":False,"testsExecuted":False,"compilerExecuted":False,"HOMEReassigned":False,"explicitNetworkMaterialization":True,
 "originalCustodyDonor":"9aed34f31527ca353046f92ea0a702576b077806","immediateCustodyDonor":"23f4fd94c81ee4f9a77d8f80ebe81de384e65dcb",
 "adaptedCustodyWrapper":True,"admission":admission,"entry":{"memoryAvailableBytes":mem,"freeBytes":free},
 "limits":{"proposedCombinedRAMBytes":RAM,"proposedWholeNamespaceBytes":NEW,"requiredRAMBytes":required_ram,"requiredDiskBytes":required_disk,"diskMarginBytes":DISK_MARGIN,"perExactFetchSeconds":WORK_SECONDS,"checkedWholeSeconds":WHOLE_SECONDS,"providerSeconds":300,"hardWholeDeadline":False,"hardKernelQuota":False,"sampledNotContinuousPeak":True,"stdoutLimitBytes":LOG_LIMIT,"stderrLimitBytes":STDERR_LIMIT,"receiptReserveBytes":RECEIPT_RESERVE},
 "ghBefore":gh_before,"pythonBefore":python_before,"pythonObservationRecord":digest(python_raw),
 "files":[],"dependencies":[],"fetches":[],"errors":[],"resourceCheckpoints":[],"maximumObservedAllocatedBytes":0,"maxSampledControllerAndFamilyRSSBytes":0,
 "logicalInputAuthorities":27,"initialPhysicalFilesExpected":21,"expectedInstallerOutputIdentities":inputs["installerOutputs"],"actualInstallerOutputs":None,"actualPBX":None,"actualEightTests":None,
 "originalCompilerWritesAllowed":False,"partialFailurePolicy":"Retain all owned files/logs; no cleanup, overwrite, implicit retry or repair."}
try:
 ROOT.mkdir(mode=0o700);root_created=True;owned_directory(ROOT)
 birth=ROOT.lstat();r["rootIdentity"]={"dev":birth.st_dev,"inode":birth.st_ino,"uid":birth.st_uid,"gid":birth.st_gid,"mode":oct(stat.S_IMODE(birth.st_mode))}
 for name in ("source","sdk","evidence","controllers","tmp","delivery-tmp","delivery-cache","evidence/generation01"):(ROOT/name).mkdir(mode=0o700)
 evidence_birth=EVID.lstat();r["evidenceIdentity"]={"dev":evidence_birth.st_dev,"inode":evidence_birth.st_ino,"uid":evidence_birth.st_uid,"gid":evidence_birth.st_gid,"mode":oct(stat.S_IMODE(evidence_birth.st_mode))}
 FETCH.mkdir(mode=0o700)
 for base,key in ((SRC,"sourceDirectories"),(SDK,"sdkDirectories")):
  for rel in sorted((x for x in inputs[key] if x),key=lambda x:(x.count("/"),x)):
   p=base/rel;p.mkdir(mode=0o700);owned_directory(p)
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
  body=read_blob(expected);p=ROOT/expected["path"];create(p,body)
  actual=bounded_identity(p,expected["bytes"]);assert "capture" not in actual and actual["uid"]==999 and actual["mode"]=="0o600"
  assert {k:actual[k] for k in ("bytes","git","sha256")}=={k:expected[k] for k in ("bytes","git","sha256")}
  r["files"].append({"path":expected["path"],"expectedGitMode":expected["gitMode"],"role":expected["role"],"repository":expected["repository"],"actual":actual})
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
    r["after"]={x["path"]:bounded_identity(ROOT/x["path"],x["bytes"]) for x in inputs["sourceFiles"]}
    r["sourceFiles"]=sum("capture" not in x for x in r["after"].values());r["sourceBytes"]=sum(x.get("bytes",0) for x in r["after"].values() if "capture" not in x)
    r["sourceInventory"]=[{**row,"path":"source/"+row["path"]} for row in source_inventory()]+[{**row,"path":"sdk/"+row["path"]} for row in source_inventory(SDK)]
    expected_members={**{"source/"+path:"directory" for path in inputs["sourceDirectories"] if path},**{"sdk/"+path:"directory" for path in inputs["sdkDirectories"] if path},**{x["path"]:"file" for x in inputs["sourceFiles"]}}
    r["sourceMembership21Exact"]={x["path"]:x["kind"] for x in r["sourceInventory"]}==expected_members and all(x["uid"]==999 and not x["symlink"] and (x["kind"]!="file" or x["nlink"]==1) for x in r["sourceInventory"])
    r["all21BytesExact"]=all("capture" not in r["after"][x["path"]] and {k:r["after"][x["path"]][k] for k in ("bytes","git","sha256")}=={k:x[k] for k in ("bytes","git","sha256")} for x in inputs["sourceFiles"])
    r["sixGeneratedDestinationsAbsent"]=not os.path.lexists(SRC/"HanlinMiniAppsApp/ShortcutsSDK") and all(not os.path.lexists(ROOT/x["path"]) for x in inputs["installerOutputs"])
    r["allWrittenSourceTuplesUnchanged"]=all(r["after"][x["path"]]==x["actual"] for x in r["files"])
    r["dependenciesAfter"]={x["path"]:bounded_identity(ROOT/x["path"],x["bytes"]) for x in DEPENDENCIES}
    r["dependenciesExact"]=all("capture" not in r["dependenciesAfter"][x["path"]] and {k:r["dependenciesAfter"][x["path"]][k] for k in ("bytes","git","sha256")}=={k:x[k] for k in ("bytes","git","sha256")} for x in DEPENDENCIES)
    r["inputExact"]=bounded_identity(EVID/"EXECUTION-INPUTS.json",len(INPUTS_TEXT.encode()))["git"]==INPUTS_GIT
    r["ghAfter"]=executable_observation(GH,GH_RESOLVED,GH_SHA256)
    r["pythonAfter"]=selected_python_observation()
    r["pythonRecordAfter"]=bounded_identity(EVID/"PYTHON-OBSERVATION.json",len(python_raw))
    r["pythonRecordExact"]={k:r["pythonRecordAfter"][k] for k in ("bytes","git","sha256")}==digest(python_raw)
    r["toolsPreserved"]=r["ghAfter"]==r["ghBefore"] and r["pythonAfter"]==r["pythonBefore"]
    r["auxiliaryDirectoriesEmpty"]=all(not any((ROOT/name).iterdir()) for name in ("tmp","evidence/generation01"))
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
 good=(len(r["files"])==21 and len(r["dependencies"])==len(DEPENDENCIES) and r.get("sourceFiles")==21 and r.get("sourceBytes")==559268 and r.get("sourceMembership21Exact") and r.get("all21BytesExact") and r.get("sixGeneratedDestinationsAbsent") and r.get("allWrittenSourceTuplesUnchanged") and r.get("dependenciesExact") and r.get("inputExact") and r.get("pythonRecordExact") and r.get("toolsPreserved") and r.get("auxiliaryDirectoriesEmpty") and r.get("terminalBudgetWithReceiptReservePassed") and r["wholeFamilyCurrentlyAbsent"] and r["ownLockAcquired"] and r["ownLockReleased"] and r["lockDescriptorClosed"] and not r["errors"] and all(x.get("status")=="EXACT_BLOB_READ_AND_FAMILY_RETURNED" and x["stdout"].get("capture")==x["stderr"].get("capture")=="COMPLETE_STABLE" for x in r["fetches"]))
 r["status"]="MATERIALIZED_EXACT21_CONSUMER_ORIGINAL_PRODUCERS_NOT_RUN" if good else "MATERIALIZATION_FAILED_OR_CUSTODY_INCOMPLETE"
 body=(json.dumps(r,ensure_ascii=False,indent=2,sort_keys=True)+"\n").encode()
 if len(body)>RECEIPT_RESERVE or not receipt_parent_is_owned():
  print(json.dumps({"status":"RECEIPT_UNAVAILABLE_CUSTODY_INCOMPLETE","receiptBytes":len(body),"receiptWritten":False,"rootCreated":root_created,"controller":r["controller"],"knownProcessIdentityCount":len(known),"wholeFamilyCurrentlyAbsent":r["wholeFamilyCurrentlyAbsent"],"ownLockReleased":r["ownLockReleased"],"lockDescriptorClosed":r["lockDescriptorClosed"],"errors":r["errors"]},ensure_ascii=False));raise SystemExit(1)
 create(RESULT,body)
 print(json.dumps({"receiptPath":str(RESULT),"receiptIdentity":digest(body),"status":r["status"],"controller":r["controller"],"sourceFiles":r.get("sourceFiles"),"sourceBytes":r.get("sourceBytes"),"fetchedUniqueBlobs":len(r["fetches"]),"elapsedSeconds":r["elapsedSeconds"],"familyAbsent":r["wholeFamilyCurrentlyAbsent"],"maxSampledControllerAndFamilyRSSBytes":r["maxSampledControllerAndFamilyRSSBytes"],"maximumObservedAllocatedBytes":r["maximumObservedAllocatedBytes"],"errors":r["errors"]},ensure_ascii=False))
if r["status"]!="MATERIALIZED_EXACT21_CONSUMER_ORIGINAL_PRODUCERS_NOT_RUN":raise SystemExit(1)
