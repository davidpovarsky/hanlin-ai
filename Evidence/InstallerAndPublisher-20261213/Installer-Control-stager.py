import os,sys,json,pathlib,hashlib,stat,subprocess,time,datetime,signal,ctypes,fcntl,shutil,resource,base64,re
# Adapted accepted absent-only delivery wrapper; the original installer, Git fixture and Swift tests are not invoked here.
ROOT=pathlib.Path("/mnt/development/projects/worktrees/hanlin-appintents-install-two-uid999-3be487f3-01")
SRC=ROOT/"source";EVID=ROOT/"evidence";FETCH=EVID/"fetch";RESULT=EVID/"materialization.json"
GH=pathlib.Path("/usr/bin/gh");GH_RESOLVED="/usr/bin/gh";GH_SHA256="8b9e0e460b7373a42296b83d2683b12af7f2c6e0c7007d01252fc066acbf83cb"
RAM=268435456;NEW=67108864;ENTRY_RAM=10737418240;DISK_MARGIN=4294967296
WORK_SECONDS=8;WHOLE_SECONDS=240;LOG_LIMIT=8388608;STDERR_LIMIT=1048576;RECEIPT_RESERVE=8388608
INPUTS_TEXT=r'''{
  "schema": "hanlin-appintents-original-two-execution-inputs.v1",
  "status": "SOURCE_ONLY_INERT_PHYSICAL_BINDINGS_ORIGINAL_GIT_SWIFT_TWO_NOT_RUN",
  "repository": "davidpovarsky/hanlin-ai",
  "root": "/mnt/development/projects/worktrees/hanlin-appintents-install-two-uid999-3be487f3-01",
  "sourceBasis": {
    "baseCommit": "860264fc9331cd5cad4a6b785cb6c3d53f3d1dbc",
    "baseTree": "4cbd8683b8e8731693ca6e50e2a6e3f60f4f6ad0",
    "sourceOnlyTree": "eeafc8459b7d59d3b2490b29cd7ce6b11fb39948",
    "integratedCandidateCommit": null,
    "overlays": [
      {
        "path": "Scripts/SDK/install.py",
        "mode": "100644",
        "preimage": {
          "git": "57da54ad1bf5fbb3e61d50279861a0f3c290b872",
          "bytes": 28012,
          "sha256": "5af797117070e63f31e8e7bca8b451d2f7e0f902e0775b31d160060cd5125301"
        },
        "postimage": {
          "git": "591fc538e3718f4d13a7976aee41b5e5f20c2b44",
          "bytes": 28245,
          "sha256": "3b9a0fb22b96842b15a41e1dfae0caf1a3d3e6a944ce725112cf574945b8e6c7"
        }
      },
      {
        "path": "Scripts/SDK/tests/test_app_intents_install.py",
        "mode": "100644",
        "preimage": {
          "git": "640476d0e8d5946ce1ea2ec3f10a0bd65855a08b",
          "bytes": 6824,
          "sha256": "f1c9903bd3cb3786102c884c4651ee6d5a14840e6c41b04b4874feeb3b8b2ffc"
        },
        "postimage": {
          "git": "f768d453f4260ea36d813ab8ea3ff425549fc6e0",
          "bytes": 7715,
          "sha256": "46a602cc2dbac4bcb9a8d4fe0c265c3472f0024a518884dd8b30d60ef9c6bf8b"
        }
      }
    ],
    "sourceReceipt": "7124eb84ea16c9d541a104aace8973e20febd124",
    "sourceAuthor": "6f229c2265003f66af6a9505b028d999ba5d7d6e",
    "sourcePeer": "378be7ba9ad33ea12b502cdb0e832fa9a23459a7",
    "originalSevenFileClosure": "49fbf8133e7e475d1fc452ec065e98488c5fa428",
    "currentPathProof": "360849a00235e69761464c3b7fab101311caa4ed",
    "interpretation": "Exact actual860 source plus the two independently reviewed immutable candidate blobs. No claim that unmodified860 already contains those two postimages; no source-only tree object or receiving ref is created."
  },
  "sourceFiles": [
    {
      "path": "AI_HLY/AI_HLY.swift",
      "gitMode": "100644",
      "git": "60534af2366820d04daed2da519f5817274a570d",
      "bytes": 2548,
      "sha256": "322b51aeded35c63b248a8e981eb18a47d66dff4c6ddc65ff1a8519f18866365",
      "overlay": false
    },
    {
      "path": "AI_HLY/Downstream/SystemIntegrations/ChavrusaSystemIntegrations.swift",
      "gitMode": "100644",
      "git": "65456fe83ed004674507fda5387635e9cdd264d9",
      "bytes": 5565,
      "sha256": "814e75f97254f27e0b1d0b5f16d39e8a09a5b642dbd83b5fbbe6ff8978e995f0",
      "overlay": false
    },
    {
      "path": "Scripts/SDK/generate_app_intents_resources.py",
      "gitMode": "100644",
      "git": "3ee32a5a6f2fea36fe310db8f439da0916ea29fa",
      "bytes": 10559,
      "sha256": "ce9286ea625ccc654396d697a847cca76adedaee2024170f583faedaa80a31c6",
      "overlay": false
    },
    {
      "path": "Scripts/SDK/install.py",
      "gitMode": "100644",
      "git": "591fc538e3718f4d13a7976aee41b5e5f20c2b44",
      "bytes": 28245,
      "sha256": "3b9a0fb22b96842b15a41e1dfae0caf1a3d3e6a944ce725112cf574945b8e6c7",
      "overlay": true
    },
    {
      "path": "Scripts/SDK/native_artifacts.py",
      "gitMode": "100644",
      "git": "1452ae391816d1b35fe20818816bf3df87889cb6",
      "bytes": 57346,
      "sha256": "08b6e367c2deb42c460656c478af66283e375b18b9fd6d50a44a027e239c3fb2",
      "overlay": false
    },
    {
      "path": "Scripts/SDK/tests/test_app_intents_install.py",
      "gitMode": "100644",
      "git": "f768d453f4260ea36d813ab8ea3ff425549fc6e0",
      "bytes": 7715,
      "sha256": "46a602cc2dbac4bcb9a8d4fe0c265c3472f0024a518884dd8b30d60ef9c6bf8b",
      "overlay": true
    },
    {
      "path": "Scripts/SDK/tests/test_install.py",
      "gitMode": "100644",
      "git": "0ed534a534762aa3e216d42d69dd50b3b5f5ada6",
      "bytes": 22628,
      "sha256": "53a5880957da16c41ed37129aa3661c6b0cd1ddd3d12e5986e740a380f3a0cc1",
      "overlay": false
    }
  ],
  "sourceDirectories": [
    "",
    "AI_HLY",
    "AI_HLY/Downstream",
    "AI_HLY/Downstream/SystemIntegrations",
    "Scripts",
    "Scripts/SDK",
    "Scripts/SDK/tests"
  ],
  "totals": {
    "sourceFiles": 7,
    "sourceDirectoriesIncludingRoot": 7,
    "nonrootMembershipEntries": 13,
    "logicalBytes": 134606,
    "uniqueSourceBlobs": 7
  },
  "gitDelivery": {
    "path": "/usr/bin/gh",
    "resolved": "/usr/bin/gh",
    "bytes": 41373856,
    "sha256": "8b9e0e460b7373a42296b83d2683b12af7f2c6e0c7007d01252fc066acbf83cb",
    "actualIdentityReceipt": "aac822f2ddd9e44c04518d931a7f06a8ad453b45",
    "argvTemplate": [
      "/usr/bin/gh",
      "api",
      "repos/davidpovarsky/hanlin-ai/git/blobs/<exact-git>"
    ],
    "encoding": "GitHub base64, strict whole-body Git/SHA256/bytes verification",
    "authorization": "Existing authorized account/configuration read only; no credentials copied or auth/config writes."
  },
  "swift": {
    "toolRoot": "/mnt/development/projects/otz-maya-v2-6302672b/swift633-runtime02/expanded/swift-6.3.3-RELEASE-ubuntu24.04",
    "bin": "/mnt/development/projects/otz-maya-v2-6302672b/swift633-runtime02/expanded/swift-6.3.3-RELEASE-ubuntu24.04/usr/bin",
    "environmentSource": "1d862e14adbbbb5fa45ead318feb82cd3341a813",
    "readOnlyOwnerReceipt": "cd25ac11fe64d8de6f710f04edf19748a30203c5",
    "ownerRootClosure": "3bf279f679f0a9567d8e16daa6629ef9efdbc39e",
    "actualVersionFromAcceptedPrior": "Swift version 6.3.3 (swift-6.3.3-RELEASE)\nTarget: x86_64-unknown-linux-gnu\n",
    "selectedTools": [
      {
        "ctime_ns": "1797141358734383721",
        "dev": 2049,
        "inode": 4493734,
        "link": "swift-driver",
        "mode": "0o777",
        "mtime_ns": "1797141358734383721",
        "name": "swift",
        "path": "/mnt/development/projects/otz-maya-v2-6302672b/swift633-runtime02/expanded/swift-6.3.3-RELEASE-ubuntu24.04/usr/bin/swift",
        "resolved": "/mnt/development/projects/otz-maya-v2-6302672b/swift633-runtime02/expanded/swift-6.3.3-RELEASE-ubuntu24.04/usr/bin/swift-driver",
        "resolvedBytes": 36934880,
        "resolvedSHA256": "4cf63a7ca8a5ea0ffe881db4735f517eb1e11de6d420bb2e17d50a48318e2bea"
      },
      {
        "ctime_ns": "1797141358734383721",
        "dev": 2049,
        "inode": 4493771,
        "link": "swift-driver",
        "mode": "0o777",
        "mtime_ns": "1797141358734383721",
        "name": "swiftc",
        "path": "/mnt/development/projects/otz-maya-v2-6302672b/swift633-runtime02/expanded/swift-6.3.3-RELEASE-ubuntu24.04/usr/bin/swiftc",
        "resolved": "/mnt/development/projects/otz-maya-v2-6302672b/swift633-runtime02/expanded/swift-6.3.3-RELEASE-ubuntu24.04/usr/bin/swift-driver",
        "resolvedBytes": 36934880,
        "resolvedSHA256": "4cf63a7ca8a5ea0ffe881db4735f517eb1e11de6d420bb2e17d50a48318e2bea"
      },
      {
        "ctime_ns": "1797141324264469302",
        "dev": 2049,
        "inode": 4477567,
        "link": null,
        "mode": "0o755",
        "mtime_ns": "1782468278000000000",
        "name": "swift-driver",
        "path": "/mnt/development/projects/otz-maya-v2-6302672b/swift633-runtime02/expanded/swift-6.3.3-RELEASE-ubuntu24.04/usr/bin/swift-driver",
        "resolved": "/mnt/development/projects/otz-maya-v2-6302672b/swift633-runtime02/expanded/swift-6.3.3-RELEASE-ubuntu24.04/usr/bin/swift-driver",
        "resolvedBytes": 36934880,
        "resolvedSHA256": "4cf63a7ca8a5ea0ffe881db4735f517eb1e11de6d420bb2e17d50a48318e2bea"
      },
      {
        "ctime_ns": "1797141331275062045",
        "dev": 2049,
        "inode": 4477572,
        "link": null,
        "mode": "0o755",
        "mtime_ns": "1782463850000000000",
        "name": "swift-package",
        "path": "/mnt/development/projects/otz-maya-v2-6302672b/swift633-runtime02/expanded/swift-6.3.3-RELEASE-ubuntu24.04/usr/bin/swift-package",
        "resolved": "/mnt/development/projects/otz-maya-v2-6302672b/swift633-runtime02/expanded/swift-6.3.3-RELEASE-ubuntu24.04/usr/bin/swift-package",
        "resolvedBytes": 261872752,
        "resolvedSHA256": "1383375aab25d305f0a0f4caba4a1d9437fa4afe7b9d8c55ac5b0d5c6ceeeabc"
      },
      {
        "ctime_ns": "1797141327859773284",
        "dev": 2049,
        "inode": 4477569,
        "link": null,
        "mode": "0o755",
        "mtime_ns": "1782458768000000000",
        "name": "swift-frontend",
        "path": "/mnt/development/projects/otz-maya-v2-6302672b/swift633-runtime02/expanded/swift-6.3.3-RELEASE-ubuntu24.04/usr/bin/swift-frontend",
        "resolved": "/mnt/development/projects/otz-maya-v2-6302672b/swift633-runtime02/expanded/swift-6.3.3-RELEASE-ubuntu24.04/usr/bin/swift-frontend",
        "resolvedBytes": 210559312,
        "resolvedSHA256": "c5f39b9b571ec3772ab7da8b7023451a2fd0ba56062b7b56143e499c069d7d2d"
      }
    ],
    "freshToolReadRequired": true,
    "noToolchainCopyOrWrite": true,
    "normalSymlinksAllowed": [
      "swift -> swift-driver",
      "swiftc -> swift-driver"
    ],
    "cachePolicy": "Use new namespace-owned XDG cache/config, Swift and Clang module caches and TMPDIR; do not copy or reuse mutable old caches. Keep HOME unchanged.",
    "builtinScratch": "Genuine SwiftPM evaluates original reduced fixture manifests below the freshly owned HANLIN_SDK_TEST_ROOT; original .build/.swiftpm scratch and local Git/cache writes are accounted below that same new task root. The seven input files remain exact.",
    "knownReadBoundary": "SwiftPM may read unchanged HOME .netrc; Linux sandbox is pass-through; no OS-level network/write isolation claimed"
  },
  "gitTool": {
    "requestedByOriginalTests": "git",
    "receipt": "f1e06264423570d8e74ee1cc28fe05c4b0b6ed5c",
    "receiptBytes": 765,
    "receiptSHA256": "80bdcee42ac472c3ca59221020c75cfaa7ffa981782f9b789ad80fd49d6f2ebb",
    "selectedIdentity": {
      "path": "/usr/bin/git",
      "resolved": "/usr/bin/git",
      "dev": 2049,
      "inode": 64661,
      "uid": 0,
      "gid": 0,
      "mode": "0o755",
      "bytes": 4066232,
      "mtime_ns": "1796047321000000000",
      "ctime_ns": "1796191431160134337",
      "sha256": "2aec6b5c6b431d8d8dee3ef02158dc01547392f57c6255a27c6d77ecacd2308a"
    },
    "fullBinaryGit": "3deb4188297f4d88b44650dad42941651e6201f0",
    "binaryInvokedByObserver": false,
    "observedUTC": "2026-12-13T10:37:06.151021+00:00",
    "meaning": "Fresh Root stable full-body observation for forthcoming original installer fixture; not invented historical custody.",
    "freshBeforeAndAfterWholeIdentityRequired": true,
    "versionNotInvokedOrClaimed": true,
    "installedGitHelperDistribution": "Original Git may use its installed helper programs; this selection pins the Git driver and records its actual before/after identity, not every installed Git helper body."
  },
  "environmentRefusals": [
    "SWIFT_EXEC",
    "SWIFT_EXEC_MANIFEST",
    "SWIFTPM_CUSTOM_LIBS_DIR",
    "SWIFTPM_PD_LIBS",
    "SWIFTPM_BUILD_DIR",
    "SWIFTPM_TESTS_MODULECACHE",
    "SWIFTPM_MIRROR_CONFIG",
    "GIT_DIR",
    "GIT_WORK_TREE",
    "GIT_INDEX_FILE",
    "GIT_CONFIG",
    "GIT_CONFIG_COUNT",
    "GIT_CONFIG_GLOBAL",
    "GIT_CONFIG_SYSTEM",
    "PYTHONPATH",
    "GIT_EXEC_PATH",
    "GIT_TEMPLATE_DIR",
    "GIT_CONFIG_PARAMETERS",
    "GIT_COMMON_DIR",
    "GIT_OBJECT_DIRECTORY",
    "GIT_ALTERNATE_OBJECT_DIRECTORIES"
  ],
  "originalTest": {
    "argv": [
      "/usr/bin/python3",
      "-B",
      "-m",
      "unittest",
      "-v",
      "Scripts.SDK.tests.test_app_intents_install.AppIntentsHostResourceInstallTests"
    ],
    "cwd": "<root>/source",
    "class": "AppIntentsHostResourceInstallTests",
    "expectedMethodNamesInUnittestDefaultOrder": [
      "test_selected_widget_and_application_table_is_installed_and_updates_from_pin",
      "test_unselected_table_is_absent_and_stale_selected_projection_is_rejected"
    ],
    "declaredMethods": 2,
    "originalAssertionSites": 14,
    "newAssertionSites": 4,
    "importedParentMethodsNotSelected": 14,
    "selectedProductSubtests": [
      "HanlinWidgetUI",
      "HanlinApplication"
    ],
    "originalChildTimeoutSeconds": null,
    "childTimeoutMeaning": "Original fixture/installer child calls retain their absence of an internal timeout. The prospective outer controller observation is independent.",
    "realGit": true,
    "realSwift": true,
    "swiftToolsVersion": "6.2",
    "fixtureRootEnvironment": "HANLIN_SDK_TEST_ROOT",
    "fixtureRoot": "<root>/fixtures",
    "fixtureTemporaryPrefix": "hanlin-sdk-install-test-",
    "fixtureCache": "Each original temporary fixture passes its own root/cache to installer.install; no shared repository/source cache is substituted.",
    "cleanup": "Original addCleanup/TemporaryDirectory cleanup remains. Source input files and complete merged log are separately retained. Failure-time fixture residue is observed but not removed by the outer controller.",
    "rawLogAcceptance": "One original command return code is not a test PASS claim. Root must read the complete closed unittest log, confirm both exact selected methods and successful summary, no skips/errors/failures, and separately qualify process/custody return.",
    "optionalBaseline": "NOT_QUEUED_NOT_RUN; this packet stages and selects only the reviewed candidate."
  },
  "expectedWrites": {
    "source": "No writes or extra files within the seven-file source root; -B and PYTHONDONTWRITEBYTECODE preserve the staged input namespace.",
    "fixture": "Original local canonical Git repositories, SDK sparse checkouts, generated reduced manifests and AppIntents projections under <root>/fixtures.",
    "caches": "Fresh owned XDG cache/config, Swift and Clang module caches, TMPDIR below the same task root.",
    "evidence": "Exclusive phase lock/receipt and complete merged original unittest log.",
    "HOME": "Unchanged. Ordinary Git global/system configuration and SwiftPM .netrc reads are not an OS sandbox or network prohibition."
  },
  "proposedBounds": {
    "staging": {
      "RAMBytes": 268435456,
      "NEWBytes": 67108864,
      "entryRAMFloorBytes": 10737418240,
      "diskMarginBytes": 4294967296,
      "perGitFetchSeconds": 8,
      "checkedWholeSeconds": 240,
      "providerSeconds": 300,
      "stdoutBytes": 8388608,
      "stderrBytes": 1048576,
      "receiptReserveBytes": 8388608
    },
    "execution": {
      "sampledDescendantRAMBytes": 2147483648,
      "externalControllerAllowanceBytes": 268435456,
      "incrementalNEWBytes": 2147483648,
      "entryRAMFloorBytes": 10737418240,
      "diskMarginBytes": 4294967296,
      "outerCommandSeconds": 180,
      "prospectiveWholeSeconds": 400,
      "providerSeconds": 450,
      "mergedLogBytes": 16777216,
      "receiptReserveBytes": 8388608
    },
    "meanings": "Existing numerical controls are retained as prospective forecasts/checked observations, not measured two-test requirements, continuous kernel quotas or a hard whole deadline. Execution NEW is allocated(ROOT)-start_alloc plus final receipt reserve, separate from retained staging allocation.",
    "freshActualAdmission": null,
    "hardKernelQuota": false,
    "hardWholeDeadline": false,
    "sampledNotContinuous": true
  },
  "originalControlDonors": {
    "stager": "9828eced057aed2210243bc5edc1ab2e2db17e90",
    "stagerPeer": "98a9ec1241cdde8a844ae45bfacca6ef90ee5c35",
    "runner": "04da717bef82cb8463f5706b877b5ddaca3b4673",
    "runnerPeer": "72de1ac149cbdd2ec84a5fcc9f145ab67214f363",
    "originalSwiftProjectRunner": "2dbd3ce6986ec4ed1788ba4236acdc7d96533cae",
    "scope": "Only custody materialization/data/tool binding and the selected original command are adapted; no installer/test/manifest implementation is authored here."
  },
  "readiness": {
    "rootDevice": null,
    "rootInode": null,
    "materializationGit": null,
    "GitExecutableIdentity": {
      "historicalRootReceipt": "f1e06264423570d8e74ee1cc28fe05c4b0b6ed5c",
      "freshRuntimeObservation": null
    },
    "admission": null,
    "stage": "NOT_RUN",
    "candidateTwo": "NOT_RUN",
    "Swift": "NOT_RUN",
    "native": "NOT_RUN"
  }
}
'''
INPUTS_GIT="7bed7f7d64ccd8e5e39b5ea83db2815ae26a60eb";SOURCE_CLOSURE_GIT="49fbf8133e7e475d1fc452ec065e98488c5fa428"
DEPENDENCIES=json.loads(r'''[{"path":"evidence/SOURCE-CLOSURE.json","git":"49fbf8133e7e475d1fc452ec065e98488c5fa428","bytes":11065,"sha256":"4dc57de2d1b9a717a819e0cc713fdd002177f2cb965e92785d22c1fb2efa4e13"},{"path":"controllers/run_original_install_two.py","git":"c14ed05b318e5c8990dc85c3494d3e4dd8d23016","bytes":27219,"sha256":"9cc45290b02c7777c1194301a062390b2f836e2231963cf5072e510caf31fcb7"}]''')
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
assert inputs["root"]==str(ROOT) and inputs["sourceBasis"]["baseCommit"]=="860264fc9331cd5cad4a6b785cb6c3d53f3d1dbc"
assert inputs["sourceBasis"]["baseTree"]=="4cbd8683b8e8731693ca6e50e2a6e3f60f4f6ad0" and inputs["sourceBasis"]["sourceOnlyTree"]=="eeafc8459b7d59d3b2490b29cd7ce6b11fb39948"
assert len(inputs["sourceFiles"])==7 and sum(x["bytes"] for x in inputs["sourceFiles"])==134606
assert len({x["path"] for x in inputs["sourceFiles"]})==7 and all(x["gitMode"]=="100644" for x in inputs["sourceFiles"])
for item in inputs["sourceFiles"]:safe_relative(item["path"])
for item in DEPENDENCIES:safe_relative(item["path"])
assert set(inputs["sourceDirectories"])=={""}|{parent.as_posix() for item in inputs["sourceFiles"] for parent in pathlib.PurePosixPath(item["path"]).parents if parent.as_posix()!="."}
assert len(inputs["sourceDirectories"])==7
assert ROOT.parent.is_dir() and not ROOT.parent.is_symlink() and ROOT.parent.resolve()==ROOT.parent and os.access(ROOT.parent,os.W_OK|os.X_OK)
assert not ROOT.exists() and not ROOT.is_symlink(),"proposed root already exists; no overwrite or resume"
for parent in [ROOT.parent,*ROOT.parent.parents]:assert not os.path.lexists(parent/".git")
mem=int(next(x.split()[1] for x in pathlib.Path("/proc/meminfo").read_text().splitlines() if x.startswith("MemAvailable:")))*1024
free=shutil.disk_usage(ROOT.parent).free;assert mem>=ENTRY_RAM and free>=NEW+DISK_MARGIN
gh_before=executable_observation(GH,GH_RESOLVED,GH_SHA256,inputs["gitDelivery"]["bytes"])
assert not any(os.environ.get(x) for x in [*inputs["environmentRefusals"],"PYTHONOPTIMIZE"])
libc=ctypes.CDLL(None,use_errno=True);assert libc.prctl(36,1,0,0,0)==0
subreaper=ctypes.c_int(0);assert libc.prctl(37,ctypes.byref(subreaper),0,0,0)==0 and subreaper.value==1
proc=None;current=None;payload_cache={};lockfd=None;lock_acquired=False;root_created=False;t0=time.monotonic()
r={"schema":"hanlin-appintents-original-two7-materialization.v1","status":"IN_PROGRESS","started":now(),"uid":os.getuid(),"euid":os.geteuid(),"baseSourceCommit":inputs["sourceBasis"]["baseCommit"],"baseSourceTree":inputs["sourceBasis"]["baseTree"],"sourceOnlyTree":inputs["sourceBasis"]["sourceOnlyTree"],"integratedCandidateCommit":None,"sourceOverlays":inputs["sourceBasis"]["overlays"],"sourcePeer":inputs["sourceBasis"]["sourcePeer"],"inputsGit":INPUTS_GIT,"sourceClosureGit":SOURCE_CLOSURE_GIT,"controller":{**procrows()[OWN],"subreaper":True,"pythonOptimize":sys.flags.optimize,"pythonVersion":sys.version},"root":str(ROOT),"sourceRoot":str(SRC),"checkoutOrIndexClaim":False,"productProducerExecuted":False,"installerExecuted":False,"testsExecuted":False,"compilerExecuted":False,"HOMEReassigned":False,"explicitNetworkMaterialization":True,"originalCustodyDonor":"9828eced057aed2210243bc5edc1ab2e2db17e90","adaptedCustodyWrapper":True,"entry":{"memoryAvailableBytes":mem,"freeBytes":free},"limits":{"proposedRAMBytes":RAM,"proposedNEWBytes":NEW,"entryFloorBytes":ENTRY_RAM,"diskMarginBytes":DISK_MARGIN,"perExactFetchSeconds":WORK_SECONDS,"checkedWholeSeconds":WHOLE_SECONDS,"providerSeconds":300,"hardWholeDeadline":False,"hardKernelQuota":False,"sampledNotContinuousPeak":True,"stdoutLimitBytes":LOG_LIMIT,"stderrLimitBytes":STDERR_LIMIT,"receiptReserveBytes":RECEIPT_RESERVE},"ghBefore":gh_before,"files":[],"dependencies":[],"fetches":[],"errors":[],"resourceCheckpoints":[],"maximumObservedAllocatedBytes":0,"maxSampledControllerAndFamilyRSSBytes":0,"originalCompilerWritesAllowed":False,"partialFailurePolicy":"Retain all owned files/logs; no cleanup, overwrite, implicit retry or repair."}
try:
 ROOT.mkdir(mode=0o700);root_created=True;owned_directory(ROOT)
 birth=ROOT.lstat();r["rootIdentity"]={"dev":birth.st_dev,"inode":birth.st_ino,"uid":birth.st_uid,"gid":birth.st_gid,"mode":oct(stat.S_IMODE(birth.st_mode))}
 for name in ("source","evidence","controllers","tmp","fixtures","delivery-tmp","delivery-cache","cache","config","cache/xdg","config/xdg","cache/swift-modules","cache/clang-modules"):(ROOT/name).mkdir(mode=0o700)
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
    r["sourceMembership7Exact"]={x["path"]:x["kind"] for x in r["sourceInventory"]}==expected_members and all(x["uid"]==999 and not x["symlink"] and (x["kind"]!="file" or x["nlink"]==1) for x in r["sourceInventory"])
    r["all7BytesExact"]=all("capture" not in r["after"][x["path"]] and {k:r["after"][x["path"]][k] for k in ("bytes","git","sha256")}=={k:x[k] for k in ("bytes","git","sha256")} for x in inputs["sourceFiles"])
    r["allWrittenSourceTuplesUnchanged"]=all(r["after"][x["path"]]==x["actual"] for x in r["files"])
    r["dependenciesAfter"]={x["path"]:bounded_identity(ROOT/x["path"],x["bytes"]) for x in DEPENDENCIES}
    r["dependenciesExact"]=all("capture" not in r["dependenciesAfter"][x["path"]] and {k:r["dependenciesAfter"][x["path"]][k] for k in ("bytes","git","sha256")}=={k:x[k] for k in ("bytes","git","sha256")} for x in DEPENDENCIES)
    r["inputExact"]=bounded_identity(EVID/"EXECUTION-INPUTS.json",len(INPUTS_TEXT.encode()))["git"]==INPUTS_GIT
    r["ghAfter"]=executable_observation(GH,GH_RESOLVED,GH_SHA256)
    r["toolsPreserved"]=r["ghAfter"]==r["ghBefore"]
    r["auxiliaryDirectoriesEmpty"]=all(not any((ROOT/name).iterdir()) for name in ("tmp","fixtures","cache/xdg","config/xdg","cache/swift-modules","cache/clang-modules"))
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
 good=(len(r["files"])==7 and len(r["dependencies"])==len(DEPENDENCIES) and r.get("sourceFiles")==7 and r.get("sourceBytes")==134606 and r.get("sourceMembership7Exact") and r.get("all7BytesExact") and r.get("allWrittenSourceTuplesUnchanged") and r.get("dependenciesExact") and r.get("inputExact") and r.get("toolsPreserved") and r.get("auxiliaryDirectoriesEmpty") and r.get("terminalBudgetWithReceiptReservePassed") and r["wholeFamilyCurrentlyAbsent"] and r["ownLockAcquired"] and r["ownLockReleased"] and r["lockDescriptorClosed"] and not r["errors"] and all(x.get("status")=="EXACT_BLOB_READ_AND_FAMILY_RETURNED" and x["stdout"].get("capture")==x["stderr"].get("capture")=="COMPLETE_STABLE" for x in r["fetches"]))
 r["status"]="MATERIALIZED_EXACT7_ORIGINAL_TWO_NOT_RUN" if good else "MATERIALIZATION_FAILED_OR_CUSTODY_INCOMPLETE"
 body=(json.dumps(r,ensure_ascii=False,indent=2,sort_keys=True)+"\n").encode()
 if len(body)>RECEIPT_RESERVE or not receipt_parent_is_owned():
  print(json.dumps({"status":"RECEIPT_UNAVAILABLE_CUSTODY_INCOMPLETE","receiptBytes":len(body),"receiptWritten":False,"rootCreated":root_created,"controller":r["controller"],"knownProcessIdentityCount":len(known),"wholeFamilyCurrentlyAbsent":r["wholeFamilyCurrentlyAbsent"],"ownLockReleased":r["ownLockReleased"],"lockDescriptorClosed":r["lockDescriptorClosed"],"errors":r["errors"]},ensure_ascii=False));raise SystemExit(1)
 create(RESULT,body)
 print(json.dumps({"receiptPath":str(RESULT),"receiptIdentity":digest(body),"status":r["status"],"controller":r["controller"],"sourceFiles":r.get("sourceFiles"),"sourceBytes":r.get("sourceBytes"),"fetchedUniqueBlobs":len(r["fetches"]),"elapsedSeconds":r["elapsedSeconds"],"familyAbsent":r["wholeFamilyCurrentlyAbsent"],"maxSampledControllerAndFamilyRSSBytes":r["maxSampledControllerAndFamilyRSSBytes"],"maximumObservedAllocatedBytes":r["maximumObservedAllocatedBytes"],"errors":r["errors"]},ensure_ascii=False))
if r["status"]!="MATERIALIZED_EXACT7_ORIGINAL_TWO_NOT_RUN":raise SystemExit(1)
