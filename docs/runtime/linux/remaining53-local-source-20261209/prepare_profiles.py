#!/usr/bin/env python3
"""Prepare53 fixed ordinary local inputs in seven bounded original UNIT6 profiles; source only."""
import ast
import datetime
import difflib
import hashlib
import json
from pathlib import Path
import re
import subprocess
import urllib.parse

WORK=Path('/Users/m1/builds/hanlin-linux-ci-controls-ff770f81')
HEAD='b8b14d4c57571406a65121ca63f596809ca3d45e'
PREFIX='docs/runtime/linux/remaining53-local-source-20261209'
BASE='8d0ae363524dfd3f16233b7bad224a4143b963a6'
BASE_PREFIX='docs/runtime/linux/musl-local-inputs-unit6-20261208'
BASE_SHA='6017fd1cffa47b46995cd72091972c97df38bda3f4cc6e5e14f940075c49d9eb'
REFERENCE='24aa7058009ff57c1d0363cb8846a91b1dff87ae'
RECIPES='docs/runtime/linux/apk-recipe-recovery-20261208/result/run/requests/'
OUTER_REF='e18bc0373c4f4316cf3165fa585e91613e584f52'
OUTER_PATH=BASE_PREFIX+'/execution/dispatch/dispatch.py'
OUTER_SHA='bc5487757e3d80cdab85af86409acbdcda890513d362f2d711dc18505e3df87e'
LEDGER_PATH='docs/runtime/linux/baselayout-icu-node-local-results-20261209/ledger-delta.json'
LEDGER_SHA='4ee7e2d3422be298d5dd266e5d05714fa2237fb7b68db836e2473173893789ec'
ORIGINAL='4dbcbe5d5768fdf8b0b5c0458aa2e01fc280e2d5'
ORIGINAL_PATH='docs/runtime/linux/apk-runtime-sbom-20261208/source-recovery-ledger/result/source-coverage.json'
ORIGINAL_SHA='daba8e818b02fe6f0e61bd12fbe91337372347451574bd7cd9a3637d6117349b'
AUTHOR_HISTORY=json.loads('[{"bytes": 486, "name": "generator-correction.json", "path": "/Users/m1/builds/hanlin-linux-remaining53-source-preparation-ff770f81/history/generator-correction.json", "sha256": "bbd90761a9557d381bccbb6b8f2d3629873eb2bae3451c3d0ba06ed0418f5938"}, {"bytes": 1014, "name": "generator-correction.patch", "path": "/Users/m1/builds/hanlin-linux-remaining53-source-preparation-ff770f81/history/generator-correction.patch", "sha256": "364e839854169968e8caadc32c66cdd45d13e4c7930a288550ad8d779e324b06"}, {"bytes": 427, "name": "generator-r1-result.json", "path": "/Users/m1/builds/hanlin-linux-remaining53-source-preparation-ff770f81/history/generator-r1-result.json", "sha256": "9c4fe684d0210425e74747fb2d1c69f424dcca86c4480f530dd689a8290b7534"}, {"bytes": 363, "name": "generator-r1-tool-result.json", "path": "/Users/m1/builds/hanlin-linux-remaining53-source-preparation-ff770f81/history/generator-r1-tool-result.json", "sha256": "06b28a00d25389e60120f97845fc0cfba6be026da223aa6d157775d0fb7acd7e"}, {"bytes": 26668, "name": "generator-r1.py", "path": "/Users/m1/builds/hanlin-linux-remaining53-source-preparation-ff770f81/history/generator-r1.py", "sha256": "31a6c5d2cba162b7e1d14325d257f78aabf74b3ccaa3500e8dc4a6731f08f03d"}, {"bytes": 26668, "name": "generator-r2.py", "path": "/Users/m1/builds/hanlin-linux-remaining53-source-preparation-ff770f81/history/generator-r2.py", "sha256": "c8d150bcd58b96870a01ee42f35a601cb205846a770e1f7bcbaf64b0b66c5503"}]')
CONFIG=json.loads('[{"allFixedLiteralNames": ["use-any-simdjson-version.patch"], "aports": "77a44f3806414a82f5ade93b4541a61572c4dccb", "authSHA": "83eaf87706440fa471da0cb14ec3eed80ead5622e24f18a576823b43ed0b77e0", "checksumCount": 2, "deferredNames": [], "excluded": [{"category": "ARCHIVE_DECLARATION", "filename": "ada-4.1.1.tar.gz", "sha512": "a755608c8f4be9116365ee73e1154139c5fd93e441310ace19a5974b2f7a6b9923206fa686f9a9a9c9759fbf2b5b726f08bd8bf8606cb076c7ba335672176538"}], "excludedTokens": ["https://github.com/ada-url/ada/archive/v$pkgver/ada-$pkgver.tar.gz"], "lexicalSHA": "b75a1105c4a467909d15a96747a66efd86bd99a1703c32e9bf511785b6c5baf5", "names": ["use-any-simdjson-version.patch"], "origin": "ada", "pkgnameDeclarations": null, "pkgrel": "0", "pkgver": "4.1.1", "profile": "ada", "rawSource": "source=\\"https://github.com/ada-url/ada/archive/v$pkgver/ada-$pkgver.tar.gz\\n\\tuse-any-simdjson-version.patch\\n\\t\\"", "recipeIndex": "01-ada-main", "recipeSHA": "6a70e926ebde3997b74980c24fdfacff86e5eb6ee08bd29d86b8fd1ef65353e9", "repository": "main", "requestSHA": "0e440cb20b61e3d5fc6c4cd52547dfbb81633643fd5f2d1f6b77a8d3a25d49af"}, {"allFixedLiteralNames": ["bashrc", "bash-noinfo.patch", "profile-bashrc.sh"], "aports": "052899da729dfcd14a202ddd63e5d5cc5e2fb533", "authSHA": "f522ad96d2eea990f1fa62a1ee8b7a7ad62aa54e83ed914aa8c810190067c40f", "checksumCount": 13, "deferredNames": [], "excluded": [{"category": "ARCHIVE_DECLARATION", "filename": "bash-5.3-1.tar.gz", "sha512": "426702c8b0fb9e0c9956259973ce5b657890fd47f4f807a64febf20077bb48d0b91474ed6e843d2ef277186b46c5fffa79b808da9b48d4ec027d5e2de1b28ed8"}, {"category": "APPENDED_UPSTREAM_PATCH", "filename": "bash53-001", "sha512": "66d0987f1a8951974c3a707a1980ef391a1f2a2938f0fa46adb77fcdcef6a3ca49e67182b9640ece3e59bb289e5b4a17eb870aa2a525a03e829a7be158d020a6"}, {"category": "APPENDED_UPSTREAM_PATCH", "filename": "bash53-002", "sha512": "05caea1c1f5a3d27f2aa351c24f324f9d544ded89db4183ae2872e0283dde62dd6166ca4e780304398935b4aa3fb4db77ecf57acd0f0e295d279ffe40b772158"}, {"category": "APPENDED_UPSTREAM_PATCH", "filename": "bash53-003", "sha512": "3d4004653cb3f2cba984e67b8e7ae54c19351e176b62bb415f88fdd482ae04be063dacf6303c8343ab6c8bf4f2388026c1742ac603a5cd5c330db22a4b76f4cb"}, {"category": "APPENDED_UPSTREAM_PATCH", "filename": "bash53-004", "sha512": "d3c7c83ae0742f2a4e1bc96e8fdb3f05c8c0a7e631d3473922ac245f83194925ae443e761269fa6a519298b1123ee4008bcbcdaf9180dff0a0df7fbe5e029bbb"}, {"category": "APPENDED_UPSTREAM_PATCH", "filename": "bash53-005", "sha512": "e81b43b084c1e9d59acd174d0792a93053780bdef61e7f4072d90b425d99a3fb7d35ef4c0ab79c4fb24bb6b38a8d9e99aad2fceac6efddf723a2cd123b32f0ea"}, {"category": "APPENDED_UPSTREAM_PATCH", "filename": "bash53-006", "sha512": "f7e303405571635e20c26507c46f9ae0a61ea1328fa0492f2eba2095d398f799e62c1dbf0c07b440c290244f2c54186691ef4aaa2d65f2de101f9888386e2391"}, {"category": "APPENDED_UPSTREAM_PATCH", "filename": "bash53-007", "sha512": "5f9419b34c759b92a29f25d97e5da3f02603b3138afc11523c7bd304139db0cd02ff82a093cf78a338a7f9d88cb50a880fa6a105be83f8ca85ea8ff7d5c5d80b"}, {"category": "APPENDED_UPSTREAM_PATCH", "filename": "bash53-008", "sha512": "094b7dc2abe6fc41c62494c6b69640fbd8c6bd93e7cde0618504bb8589fc51fec2fb1686b2729c37e430d336d93ec174233d78f23c82026aca49a240a00477c1"}, {"category": "APPENDED_UPSTREAM_PATCH", "filename": "bash53-009", "sha512": "07f37cee118e510ae58ea408f9d97b942017e1378532d4e3cd5a4d7405994ddadaba5d3ddb4bbda6b375760967faa51add7f46914ba919a27c14e7036f64f3be"}], "excludedTokens": ["$pkgname-$_myver-1.tar.gz::https://ftp.gnu.org/gnu/bash/bash-$_myver.tar.gz"], "lexicalSHA": "e927a6e79737536c9adedd866e5a505ad000a6e0170f6a2a117f0d2c97c00508", "names": ["bashrc", "bash-noinfo.patch", "profile-bashrc.sh"], "origin": "bash", "pkgnameDeclarations": null, "pkgrel": "2", "pkgver": "5.3.9", "profile": "bash", "rawSource": "source=\\"$pkgname-$_myver-1.tar.gz::https://ftp.gnu.org/gnu/bash/bash-$_myver.tar.gz\\n\\tbashrc\\n\\tbash-noinfo.patch\\n\\tprofile-bashrc.sh\\n\\t\\"", "recipeIndex": "05-bash-main", "recipeSHA": "12d7db1e062ad4e13c39f22bb0566d09d2c2bca90ed1368105dbac064c5717e1", "repository": "main", "requestSHA": "6ce2f8acc405e3093c044056291beb9cba5dad854c98483d04f3fee87307ebcc"}, {"allFixedLiteralNames": ["0001-posix_memalign.patch", "0002-gcc-poison-system-directories.patch", "0003-specs-turn-on-Wl-z-now-by-default.patch", "0004-Turn-on-D_FORTIFY_SOURCE-2-by-default-for-C-C-ObjC-O.patch", "0005-On-linux-targets-pass-as-needed-by-default-to-the-li.patch", "0006-Enable-Wformat-and-Wformat-security-by-default.patch", "0007-Enable-Wtrampolines-by-default.patch", "0008-gcc-disable-SSP-on-ffreestanding-nostdlib-and-nodefa.patch", "0009-gcc-params-set-default-ssp-buffer-size-to-4.patch", "0010-Ensure-that-msgfmt-doesn-t-encounter-problems-during.patch", "0011-Don-t-declare-asprintf-if-defined-as-a-macro.patch", "0012-libiberty-copy-PIC-objects-during-build-process.patch", "0013-libgcc_s.patch", "0014-nopie.patch", "0015-ada-fix-shared-linking.patch", "0016-build-fix-CXXFLAGS_FOR_BUILD-passing.patch", "0017-add-fortify-headers-paths.patch", "0018-Alpine-musl-package-provides-libssp_nonshared.a.-We-.patch", "0019-DP-Use-push-state-pop-state-for-gold-as-well-when-li.patch", "0020-aarch64-disable-multilib-support.patch", "0021-s390x-disable-multilib-support.patch", "0022-ppc64-le-disable-multilib-support.patch", "0023-x86_64-disable-multilib-support.patch", "0024-riscv-disable-multilib-support.patch", "0025-always-build-libgcc_eh.a.patch", "0026-ada-libgnarl-remove-use-of-glibc-specific-pthread_rw.patch", "0027-ada-libgnarl-use-posix_openpt-instead-of-glibc-speci.patch", "0028-ada-libgnarl-adaint-fix-sched.h-inclusion-for-musl.patch", "0029-configure-Add-enable-autolink-libatomic-use-in-LINK_.patch", "0030-configure-fix-detection-of-atomic-builtins-in-libato.patch", "0031-libstdc-do-not-throw-exceptions-for-non-C-locales-on.patch", "0032-gdc-unconditionally-link-libgphobos-against-libucont.patch", "0033-druntime-link-against-libucontext-on-all-platforms.patch", "0034-libgnat-time_t-is-always-64-bit-on-musl-libc.patch", "0035-libphobos-do-not-use-LFS64-symbols.patch", "0036-libgo-fix-lfs64-use.patch", "0037-loongarch-disable-multilib-support.patch", "0038-static-PIE-ensure-static-reaches-the-linker.patch", "0039-except-Don-t-use-the-cached-value-of-the-gcc_except_.patch", "0040-ada-libgnat-use-stub-symbolic-module-name-functions.patch", "0041-ada-libgnat-recognize-linux-musleabi-and-linux-muslg.patch", "0042-libsanitizer-struct_sock_fprog_sz.patch", "0043-libsanitizer-Fix-up-build-against-latest-kernel-head.patch", "0001-tree-object-size.cc-Fix-assert-constant-offset-in-ch.patch", "0001-LoongArch-Only-allow-valid-binary-op-when-optimize-c.patch"], "aports": "21530a8b7b00b34c648a6b3744d461f32203a885", "authSHA": "f284858c4d54987793f45cf7d07e1b7a810ff2f9777a8bd6e8354c4ab7cd36fe", "checksumCount": 46, "deferredNames": ["0031-libstdc-do-not-throw-exceptions-for-non-C-locales-on.patch", "0032-gdc-unconditionally-link-libgphobos-against-libucont.patch", "0033-druntime-link-against-libucontext-on-all-platforms.patch", "0034-libgnat-time_t-is-always-64-bit-on-musl-libc.patch", "0035-libphobos-do-not-use-LFS64-symbols.patch", "0036-libgo-fix-lfs64-use.patch", "0037-loongarch-disable-multilib-support.patch", "0038-static-PIE-ensure-static-reaches-the-linker.patch", "0039-except-Don-t-use-the-cached-value-of-the-gcc_except_.patch", "0040-ada-libgnat-use-stub-symbolic-module-name-functions.patch", "0041-ada-libgnat-recognize-linux-musleabi-and-linux-muslg.patch", "0042-libsanitizer-struct_sock_fprog_sz.patch", "0043-libsanitizer-Fix-up-build-against-latest-kernel-head.patch", "0001-tree-object-size.cc-Fix-assert-constant-offset-in-ch.patch", "0001-LoongArch-Only-allow-valid-binary-op-when-optimize-c.patch"], "excluded": [{"category": "ARCHIVE_DECLARATION", "filename": "gcc-15.2.0.tar.xz", "sha512": "89047a2e07bd9da265b507b516ed3635adb17491c7f4f67cf090f0bd5b3fc7f2ee6e4cc4008beef7ca884b6b71dffe2bb652b21f01a702e17b468cca2d10b2de"}], "excludedTokens": ["https://gcc.gnu.org/pub/gcc/releases/gcc-$_pkgbase/gcc-$_pkgbase.tar.xz", "0031-libstdc-do-not-throw-exceptions-for-non-C-locales-on.patch", "0032-gdc-unconditionally-link-libgphobos-against-libucont.patch", "0033-druntime-link-against-libucontext-on-all-platforms.patch", "0034-libgnat-time_t-is-always-64-bit-on-musl-libc.patch", "0035-libphobos-do-not-use-LFS64-symbols.patch", "0036-libgo-fix-lfs64-use.patch", "0037-loongarch-disable-multilib-support.patch", "0038-static-PIE-ensure-static-reaches-the-linker.patch", "0039-except-Don-t-use-the-cached-value-of-the-gcc_except_.patch", "0040-ada-libgnat-use-stub-symbolic-module-name-functions.patch", "0041-ada-libgnat-recognize-linux-musleabi-and-linux-muslg.patch", "0042-libsanitizer-struct_sock_fprog_sz.patch", "0043-libsanitizer-Fix-up-build-against-latest-kernel-head.patch", "0001-tree-object-size.cc-Fix-assert-constant-offset-in-ch.patch", "0001-LoongArch-Only-allow-valid-binary-op-when-optimize-c.patch"], "lexicalSHA": "a98a865fd85197122c29052d0ded8dca4aeadf6eebcbf7d6a1d6bd4fcf2390e1", "names": ["0001-posix_memalign.patch", "0002-gcc-poison-system-directories.patch", "0003-specs-turn-on-Wl-z-now-by-default.patch", "0004-Turn-on-D_FORTIFY_SOURCE-2-by-default-for-C-C-ObjC-O.patch", "0005-On-linux-targets-pass-as-needed-by-default-to-the-li.patch", "0006-Enable-Wformat-and-Wformat-security-by-default.patch", "0007-Enable-Wtrampolines-by-default.patch", "0008-gcc-disable-SSP-on-ffreestanding-nostdlib-and-nodefa.patch", "0009-gcc-params-set-default-ssp-buffer-size-to-4.patch", "0010-Ensure-that-msgfmt-doesn-t-encounter-problems-during.patch", "0011-Don-t-declare-asprintf-if-defined-as-a-macro.patch", "0012-libiberty-copy-PIC-objects-during-build-process.patch", "0013-libgcc_s.patch", "0014-nopie.patch", "0015-ada-fix-shared-linking.patch", "0016-build-fix-CXXFLAGS_FOR_BUILD-passing.patch", "0017-add-fortify-headers-paths.patch", "0018-Alpine-musl-package-provides-libssp_nonshared.a.-We-.patch", "0019-DP-Use-push-state-pop-state-for-gold-as-well-when-li.patch", "0020-aarch64-disable-multilib-support.patch", "0021-s390x-disable-multilib-support.patch", "0022-ppc64-le-disable-multilib-support.patch", "0023-x86_64-disable-multilib-support.patch", "0024-riscv-disable-multilib-support.patch", "0025-always-build-libgcc_eh.a.patch", "0026-ada-libgnarl-remove-use-of-glibc-specific-pthread_rw.patch", "0027-ada-libgnarl-use-posix_openpt-instead-of-glibc-speci.patch", "0028-ada-libgnarl-adaint-fix-sched.h-inclusion-for-musl.patch", "0029-configure-Add-enable-autolink-libatomic-use-in-LINK_.patch", "0030-configure-fix-detection-of-atomic-builtins-in-libato.patch"], "origin": "gcc", "pkgnameDeclarations": [{"endLine": 3, "interpretation": "LITERAL_ONLY_NO_SHELL_EVALUATION", "literalValueIfUnambiguous": "gcc", "name": "pkgname", "rawAssignmentOrFirstLine": "pkgname=gcc", "scopeAnalysis": "NOT_PERFORMED; occurrences are lexical, including any unindented function-local assignment", "simpleLexicalCaptureComplete": true, "startLine": 3}, {"endLine": 13, "interpretation": "COMPUTED_OR_UNRESOLVED_NOT_EVALUATED", "literalValueIfUnambiguous": null, "name": "pkgname", "rawAssignmentOrFirstLine": "pkgname=\\"$pkgname$_target\\"", "scopeAnalysis": "NOT_PERFORMED; occurrences are lexical, including any unindented function-local assignment", "simpleLexicalCaptureComplete": true, "startLine": 13}], "pkgrel": "9", "pkgver": "15.2.0", "profile": "gcc-01", "rawSource": "source=\\"https://gcc.gnu.org/pub/gcc/releases/gcc-$_pkgbase/gcc-$_pkgbase.tar.xz\\n\\t0001-posix_memalign.patch\\n\\t0002-gcc-poison-system-directories.patch\\n\\t0003-specs-turn-on-Wl-z-now-by-default.patch\\n\\t0004-Turn-on-D_FORTIFY_SOURCE-2-by-default-for-C-C-ObjC-O.patch\\n\\t0005-On-linux-targets-pass-as-needed-by-default-to-the-li.patch\\n\\t0006-Enable-Wformat-and-Wformat-security-by-default.patch\\n\\t0007-Enable-Wtrampolines-by-default.patch\\n\\t0008-gcc-disable-SSP-on-ffreestanding-nostdlib-and-nodefa.patch\\n\\t0009-gcc-params-set-default-ssp-buffer-size-to-4.patch\\n\\t0010-Ensure-that-msgfmt-doesn-t-encounter-problems-during.patch\\n\\t0011-Don-t-declare-asprintf-if-defined-as-a-macro.patch\\n\\t0012-libiberty-copy-PIC-objects-during-build-process.patch\\n\\t0013-libgcc_s.patch\\n\\t0014-nopie.patch\\n\\t0015-ada-fix-shared-linking.patch\\n\\t0016-build-fix-CXXFLAGS_FOR_BUILD-passing.patch\\n\\t0017-add-fortify-headers-paths.patch\\n\\t0018-Alpine-musl-package-provides-libssp_nonshared.a.-We-.patch\\n\\t0019-DP-Use-push-state-pop-state-for-gold-as-well-when-li.patch\\n\\t0020-aarch64-disable-multilib-support.patch\\n\\t0021-s390x-disable-multilib-support.patch\\n\\t0022-ppc64-le-disable-multilib-support.patch\\n\\t0023-x86_64-disable-multilib-support.patch\\n\\t0024-riscv-disable-multilib-support.patch\\n\\t0025-always-build-libgcc_eh.a.patch\\n\\t0026-ada-libgnarl-remove-use-of-glibc-specific-pthread_rw.patch\\n\\t0027-ada-libgnarl-use-posix_openpt-instead-of-glibc-speci.patch\\n\\t0028-ada-libgnarl-adaint-fix-sched.h-inclusion-for-musl.patch\\n\\t0029-configure-Add-enable-autolink-libatomic-use-in-LINK_.patch\\n\\t0030-configure-fix-detection-of-atomic-builtins-in-libato.patch\\n\\t0031-libstdc-do-not-throw-exceptions-for-non-C-locales-on.patch\\n\\t0032-gdc-unconditionally-link-libgphobos-against-libucont.patch\\n\\t0033-druntime-link-against-libucontext-on-all-platforms.patch\\n\\t0034-libgnat-time_t-is-always-64-bit-on-musl-libc.patch\\n\\t0035-libphobos-do-not-use-LFS64-symbols.patch\\n\\t0036-libgo-fix-lfs64-use.patch\\n\\t0037-loongarch-disable-multilib-support.patch\\n\\t0038-static-PIE-ensure-static-reaches-the-linker.patch\\n\\t0039-except-Don-t-use-the-cached-value-of-the-gcc_except_.patch\\n\\t0040-ada-libgnat-use-stub-symbolic-module-name-functions.patch\\n\\t0041-ada-libgnat-recognize-linux-musleabi-and-linux-muslg.patch\\n\\t0042-libsanitizer-struct_sock_fprog_sz.patch\\n\\t0043-libsanitizer-Fix-up-build-against-latest-kernel-head.patch\\n\\n\\t0001-tree-object-size.cc-Fix-assert-constant-offset-in-ch.patch\\n\\t0001-LoongArch-Only-allow-valid-binary-op-when-optimize-c.patch\\n\\t\\"", "recipeIndex": "12-gcc-main", "recipeSHA": "1a6fee3f636f265e2b978f672558a9abe24d1c4085ce8dde006b7cf0dd099680", "repository": "main", "requestSHA": "9b00f87575d38f41b9246e24e9a181a1753cf3768942603dcdb842ce2cb3f6cd"}, {"allFixedLiteralNames": ["0001-posix_memalign.patch", "0002-gcc-poison-system-directories.patch", "0003-specs-turn-on-Wl-z-now-by-default.patch", "0004-Turn-on-D_FORTIFY_SOURCE-2-by-default-for-C-C-ObjC-O.patch", "0005-On-linux-targets-pass-as-needed-by-default-to-the-li.patch", "0006-Enable-Wformat-and-Wformat-security-by-default.patch", "0007-Enable-Wtrampolines-by-default.patch", "0008-gcc-disable-SSP-on-ffreestanding-nostdlib-and-nodefa.patch", "0009-gcc-params-set-default-ssp-buffer-size-to-4.patch", "0010-Ensure-that-msgfmt-doesn-t-encounter-problems-during.patch", "0011-Don-t-declare-asprintf-if-defined-as-a-macro.patch", "0012-libiberty-copy-PIC-objects-during-build-process.patch", "0013-libgcc_s.patch", "0014-nopie.patch", "0015-ada-fix-shared-linking.patch", "0016-build-fix-CXXFLAGS_FOR_BUILD-passing.patch", "0017-add-fortify-headers-paths.patch", "0018-Alpine-musl-package-provides-libssp_nonshared.a.-We-.patch", "0019-DP-Use-push-state-pop-state-for-gold-as-well-when-li.patch", "0020-aarch64-disable-multilib-support.patch", "0021-s390x-disable-multilib-support.patch", "0022-ppc64-le-disable-multilib-support.patch", "0023-x86_64-disable-multilib-support.patch", "0024-riscv-disable-multilib-support.patch", "0025-always-build-libgcc_eh.a.patch", "0026-ada-libgnarl-remove-use-of-glibc-specific-pthread_rw.patch", "0027-ada-libgnarl-use-posix_openpt-instead-of-glibc-speci.patch", "0028-ada-libgnarl-adaint-fix-sched.h-inclusion-for-musl.patch", "0029-configure-Add-enable-autolink-libatomic-use-in-LINK_.patch", "0030-configure-fix-detection-of-atomic-builtins-in-libato.patch", "0031-libstdc-do-not-throw-exceptions-for-non-C-locales-on.patch", "0032-gdc-unconditionally-link-libgphobos-against-libucont.patch", "0033-druntime-link-against-libucontext-on-all-platforms.patch", "0034-libgnat-time_t-is-always-64-bit-on-musl-libc.patch", "0035-libphobos-do-not-use-LFS64-symbols.patch", "0036-libgo-fix-lfs64-use.patch", "0037-loongarch-disable-multilib-support.patch", "0038-static-PIE-ensure-static-reaches-the-linker.patch", "0039-except-Don-t-use-the-cached-value-of-the-gcc_except_.patch", "0040-ada-libgnat-use-stub-symbolic-module-name-functions.patch", "0041-ada-libgnat-recognize-linux-musleabi-and-linux-muslg.patch", "0042-libsanitizer-struct_sock_fprog_sz.patch", "0043-libsanitizer-Fix-up-build-against-latest-kernel-head.patch", "0001-tree-object-size.cc-Fix-assert-constant-offset-in-ch.patch", "0001-LoongArch-Only-allow-valid-binary-op-when-optimize-c.patch"], "aports": "21530a8b7b00b34c648a6b3744d461f32203a885", "authSHA": "f284858c4d54987793f45cf7d07e1b7a810ff2f9777a8bd6e8354c4ab7cd36fe", "checksumCount": 46, "deferredNames": ["0001-posix_memalign.patch", "0002-gcc-poison-system-directories.patch", "0003-specs-turn-on-Wl-z-now-by-default.patch", "0004-Turn-on-D_FORTIFY_SOURCE-2-by-default-for-C-C-ObjC-O.patch", "0005-On-linux-targets-pass-as-needed-by-default-to-the-li.patch", "0006-Enable-Wformat-and-Wformat-security-by-default.patch", "0007-Enable-Wtrampolines-by-default.patch", "0008-gcc-disable-SSP-on-ffreestanding-nostdlib-and-nodefa.patch", "0009-gcc-params-set-default-ssp-buffer-size-to-4.patch", "0010-Ensure-that-msgfmt-doesn-t-encounter-problems-during.patch", "0011-Don-t-declare-asprintf-if-defined-as-a-macro.patch", "0012-libiberty-copy-PIC-objects-during-build-process.patch", "0013-libgcc_s.patch", "0014-nopie.patch", "0015-ada-fix-shared-linking.patch", "0016-build-fix-CXXFLAGS_FOR_BUILD-passing.patch", "0017-add-fortify-headers-paths.patch", "0018-Alpine-musl-package-provides-libssp_nonshared.a.-We-.patch", "0019-DP-Use-push-state-pop-state-for-gold-as-well-when-li.patch", "0020-aarch64-disable-multilib-support.patch", "0021-s390x-disable-multilib-support.patch", "0022-ppc64-le-disable-multilib-support.patch", "0023-x86_64-disable-multilib-support.patch", "0024-riscv-disable-multilib-support.patch", "0025-always-build-libgcc_eh.a.patch", "0026-ada-libgnarl-remove-use-of-glibc-specific-pthread_rw.patch", "0027-ada-libgnarl-use-posix_openpt-instead-of-glibc-speci.patch", "0028-ada-libgnarl-adaint-fix-sched.h-inclusion-for-musl.patch", "0029-configure-Add-enable-autolink-libatomic-use-in-LINK_.patch", "0030-configure-fix-detection-of-atomic-builtins-in-libato.patch"], "excluded": [{"category": "ARCHIVE_DECLARATION", "filename": "gcc-15.2.0.tar.xz", "sha512": "89047a2e07bd9da265b507b516ed3635adb17491c7f4f67cf090f0bd5b3fc7f2ee6e4cc4008beef7ca884b6b71dffe2bb652b21f01a702e17b468cca2d10b2de"}], "excludedTokens": ["https://gcc.gnu.org/pub/gcc/releases/gcc-$_pkgbase/gcc-$_pkgbase.tar.xz", "0001-posix_memalign.patch", "0002-gcc-poison-system-directories.patch", "0003-specs-turn-on-Wl-z-now-by-default.patch", "0004-Turn-on-D_FORTIFY_SOURCE-2-by-default-for-C-C-ObjC-O.patch", "0005-On-linux-targets-pass-as-needed-by-default-to-the-li.patch", "0006-Enable-Wformat-and-Wformat-security-by-default.patch", "0007-Enable-Wtrampolines-by-default.patch", "0008-gcc-disable-SSP-on-ffreestanding-nostdlib-and-nodefa.patch", "0009-gcc-params-set-default-ssp-buffer-size-to-4.patch", "0010-Ensure-that-msgfmt-doesn-t-encounter-problems-during.patch", "0011-Don-t-declare-asprintf-if-defined-as-a-macro.patch", "0012-libiberty-copy-PIC-objects-during-build-process.patch", "0013-libgcc_s.patch", "0014-nopie.patch", "0015-ada-fix-shared-linking.patch", "0016-build-fix-CXXFLAGS_FOR_BUILD-passing.patch", "0017-add-fortify-headers-paths.patch", "0018-Alpine-musl-package-provides-libssp_nonshared.a.-We-.patch", "0019-DP-Use-push-state-pop-state-for-gold-as-well-when-li.patch", "0020-aarch64-disable-multilib-support.patch", "0021-s390x-disable-multilib-support.patch", "0022-ppc64-le-disable-multilib-support.patch", "0023-x86_64-disable-multilib-support.patch", "0024-riscv-disable-multilib-support.patch", "0025-always-build-libgcc_eh.a.patch", "0026-ada-libgnarl-remove-use-of-glibc-specific-pthread_rw.patch", "0027-ada-libgnarl-use-posix_openpt-instead-of-glibc-speci.patch", "0028-ada-libgnarl-adaint-fix-sched.h-inclusion-for-musl.patch", "0029-configure-Add-enable-autolink-libatomic-use-in-LINK_.patch", "0030-configure-fix-detection-of-atomic-builtins-in-libato.patch"], "lexicalSHA": "a98a865fd85197122c29052d0ded8dca4aeadf6eebcbf7d6a1d6bd4fcf2390e1", "names": ["0031-libstdc-do-not-throw-exceptions-for-non-C-locales-on.patch", "0032-gdc-unconditionally-link-libgphobos-against-libucont.patch", "0033-druntime-link-against-libucontext-on-all-platforms.patch", "0034-libgnat-time_t-is-always-64-bit-on-musl-libc.patch", "0035-libphobos-do-not-use-LFS64-symbols.patch", "0036-libgo-fix-lfs64-use.patch", "0037-loongarch-disable-multilib-support.patch", "0038-static-PIE-ensure-static-reaches-the-linker.patch", "0039-except-Don-t-use-the-cached-value-of-the-gcc_except_.patch", "0040-ada-libgnat-use-stub-symbolic-module-name-functions.patch", "0041-ada-libgnat-recognize-linux-musleabi-and-linux-muslg.patch", "0042-libsanitizer-struct_sock_fprog_sz.patch", "0043-libsanitizer-Fix-up-build-against-latest-kernel-head.patch", "0001-tree-object-size.cc-Fix-assert-constant-offset-in-ch.patch", "0001-LoongArch-Only-allow-valid-binary-op-when-optimize-c.patch"], "origin": "gcc", "pkgnameDeclarations": [{"endLine": 3, "interpretation": "LITERAL_ONLY_NO_SHELL_EVALUATION", "literalValueIfUnambiguous": "gcc", "name": "pkgname", "rawAssignmentOrFirstLine": "pkgname=gcc", "scopeAnalysis": "NOT_PERFORMED; occurrences are lexical, including any unindented function-local assignment", "simpleLexicalCaptureComplete": true, "startLine": 3}, {"endLine": 13, "interpretation": "COMPUTED_OR_UNRESOLVED_NOT_EVALUATED", "literalValueIfUnambiguous": null, "name": "pkgname", "rawAssignmentOrFirstLine": "pkgname=\\"$pkgname$_target\\"", "scopeAnalysis": "NOT_PERFORMED; occurrences are lexical, including any unindented function-local assignment", "simpleLexicalCaptureComplete": true, "startLine": 13}], "pkgrel": "9", "pkgver": "15.2.0", "profile": "gcc-02", "rawSource": "source=\\"https://gcc.gnu.org/pub/gcc/releases/gcc-$_pkgbase/gcc-$_pkgbase.tar.xz\\n\\t0001-posix_memalign.patch\\n\\t0002-gcc-poison-system-directories.patch\\n\\t0003-specs-turn-on-Wl-z-now-by-default.patch\\n\\t0004-Turn-on-D_FORTIFY_SOURCE-2-by-default-for-C-C-ObjC-O.patch\\n\\t0005-On-linux-targets-pass-as-needed-by-default-to-the-li.patch\\n\\t0006-Enable-Wformat-and-Wformat-security-by-default.patch\\n\\t0007-Enable-Wtrampolines-by-default.patch\\n\\t0008-gcc-disable-SSP-on-ffreestanding-nostdlib-and-nodefa.patch\\n\\t0009-gcc-params-set-default-ssp-buffer-size-to-4.patch\\n\\t0010-Ensure-that-msgfmt-doesn-t-encounter-problems-during.patch\\n\\t0011-Don-t-declare-asprintf-if-defined-as-a-macro.patch\\n\\t0012-libiberty-copy-PIC-objects-during-build-process.patch\\n\\t0013-libgcc_s.patch\\n\\t0014-nopie.patch\\n\\t0015-ada-fix-shared-linking.patch\\n\\t0016-build-fix-CXXFLAGS_FOR_BUILD-passing.patch\\n\\t0017-add-fortify-headers-paths.patch\\n\\t0018-Alpine-musl-package-provides-libssp_nonshared.a.-We-.patch\\n\\t0019-DP-Use-push-state-pop-state-for-gold-as-well-when-li.patch\\n\\t0020-aarch64-disable-multilib-support.patch\\n\\t0021-s390x-disable-multilib-support.patch\\n\\t0022-ppc64-le-disable-multilib-support.patch\\n\\t0023-x86_64-disable-multilib-support.patch\\n\\t0024-riscv-disable-multilib-support.patch\\n\\t0025-always-build-libgcc_eh.a.patch\\n\\t0026-ada-libgnarl-remove-use-of-glibc-specific-pthread_rw.patch\\n\\t0027-ada-libgnarl-use-posix_openpt-instead-of-glibc-speci.patch\\n\\t0028-ada-libgnarl-adaint-fix-sched.h-inclusion-for-musl.patch\\n\\t0029-configure-Add-enable-autolink-libatomic-use-in-LINK_.patch\\n\\t0030-configure-fix-detection-of-atomic-builtins-in-libato.patch\\n\\t0031-libstdc-do-not-throw-exceptions-for-non-C-locales-on.patch\\n\\t0032-gdc-unconditionally-link-libgphobos-against-libucont.patch\\n\\t0033-druntime-link-against-libucontext-on-all-platforms.patch\\n\\t0034-libgnat-time_t-is-always-64-bit-on-musl-libc.patch\\n\\t0035-libphobos-do-not-use-LFS64-symbols.patch\\n\\t0036-libgo-fix-lfs64-use.patch\\n\\t0037-loongarch-disable-multilib-support.patch\\n\\t0038-static-PIE-ensure-static-reaches-the-linker.patch\\n\\t0039-except-Don-t-use-the-cached-value-of-the-gcc_except_.patch\\n\\t0040-ada-libgnat-use-stub-symbolic-module-name-functions.patch\\n\\t0041-ada-libgnat-recognize-linux-musleabi-and-linux-muslg.patch\\n\\t0042-libsanitizer-struct_sock_fprog_sz.patch\\n\\t0043-libsanitizer-Fix-up-build-against-latest-kernel-head.patch\\n\\n\\t0001-tree-object-size.cc-Fix-assert-constant-offset-in-ch.patch\\n\\t0001-LoongArch-Only-allow-valid-binary-op-when-optimize-c.patch\\n\\t\\"", "recipeIndex": "12-gcc-main", "recipeSHA": "1a6fee3f636f265e2b978f672558a9abe24d1c4085ce8dde006b7cf0dd099680", "repository": "main", "requestSHA": "9b00f87575d38f41b9246e24e9a181a1753cf3768942603dcdb842ce2cb3f6cd"}, {"allFixedLiteralNames": ["git-daemon.initd", "git-daemon.confd"], "aports": "f2a107417b574d025cbde2a6631fbc54017d6a85", "authSHA": "dda96c877cb2a396ac317b39ab37c935be15af226d0d0c52d87444e59b61f344", "checksumCount": 3, "deferredNames": [], "excluded": [{"category": "ARCHIVE_DECLARATION", "filename": "git-2.56.1.tar.xz", "sha512": "61b657e0b852f4e0a6a84af77d1e296b60bd6308a75014fc49fc83fda17052143d05bb4bfb521b3aceca7aa32a2f3a98cee6b4852c8dcc7ae481645480671a4c"}], "excludedTokens": ["https://www.kernel.org/pub/software/scm/git/git-$pkgver.tar.xz"], "lexicalSHA": "0bcb69a9bec9c3538228a91767fe9f5c2b09b989c8d819f84f2408ba553a6fb4", "names": ["git-daemon.initd", "git-daemon.confd"], "origin": "git", "pkgnameDeclarations": null, "pkgrel": "0", "pkgver": "2.56.1", "profile": "git", "rawSource": "source=\\"https://www.kernel.org/pub/software/scm/git/git-$pkgver.tar.xz\\n\\tgit-daemon.initd\\n\\tgit-daemon.confd\\n\\t\\"", "recipeIndex": "13-git-main", "recipeSHA": "a15eca3af0e6ae396dbff7e3ba96374f1225d889a3e45c91c3742da5fe07fc02", "repository": "main", "requestSHA": "37f04a1b7c710baa72fcef37620d76fe7e4a6b01fd7af34ce314119f8f2bf940"}, {"allFixedLiteralNames": ["auxv.patch"], "aports": "50ad5d792191f346db948d0ca6614c561e3d3b4b", "authSHA": "7d2d850a8628488521253673ffebd7347e878c93f8ae3a01c45ea75165345c14", "checksumCount": 2, "deferredNames": [], "excluded": [{"category": "ARCHIVE_DECLARATION", "filename": "openssl-3.5.10.tar.gz", "sha512": "49493c3a39e46275140dba404d6f0130a5c9a55523284ac2982954fb4797eeb04ae5bccd01efc86f97444cff2416b3a1f684a664be8d7ca098455d9a741987dd"}], "excludedTokens": ["https://github.com/openssl/openssl/releases/download/openssl-$pkgver/openssl-$pkgver.tar.gz"], "lexicalSHA": "9ec93ba7d125bb2d9f31da267451bcc219a9079022e81994b4544f98e67b12ac", "names": ["auxv.patch"], "origin": "openssl", "pkgnameDeclarations": null, "pkgrel": "0", "pkgver": "3.5.10", "profile": "openssl", "rawSource": "source=\\"https://github.com/openssl/openssl/releases/download/openssl-$pkgver/openssl-$pkgver.tar.gz\\n\\tauxv.patch\\n\\t\\"", "recipeIndex": "27-openssl-main", "recipeSHA": "5f4d05b707bfbf6769d8973b6ba9b80a912898ae8897d941baddc3a94e28208c", "repository": "main", "requestSHA": "032743b729a3a207d901d438243c8496bc8884aee22acdb3c952a8f41e9abc81"}, {"allFixedLiteralNames": ["fix-32bit-multithread-tests_patch"], "aports": "feb6f46f38c5a25cb9b9cebb594733e9edea6be1", "authSHA": "c5be06578bbfe8b01ee1e7fd8b123fc851112e76570a831b067329b770e319fc", "checksumCount": 2, "deferredNames": [], "excluded": [{"category": "ARCHIVE_DECLARATION", "filename": "zstd-1.6.0.tar.gz", "sha512": "da2c039eae103c6c4d1be89601af5a097b46d1598d4b749fe10903b78c5eb797c820869eaa2ef4f4694e70d5f01a44621cd2a0a12050ef69b3e0e4b7e3fcc309"}], "excludedTokens": ["zstd-$pkgver.tar.gz::https://github.com/facebook/zstd/archive/v$pkgver.tar.gz"], "lexicalSHA": "6a45faf5059474212403713821fc858a6763c3cd64dc1b95be46c79938d88575", "names": ["fix-32bit-multithread-tests_patch"], "origin": "zstd", "pkgnameDeclarations": null, "pkgrel": "1", "pkgver": "1.6.0", "profile": "zstd", "rawSource": "source=\\"zstd-$pkgver.tar.gz::https://github.com/facebook/zstd/archive/v$pkgver.tar.gz\\n\\tfix-32bit-multithread-tests_patch\\n\\t\\"", "recipeIndex": "38-zstd-main", "recipeSHA": "418873670324cb2f912852991888a3b834d2cd3717050d9a861b1ce3ec9e28b4", "repository": "main", "requestSHA": "c63120e91d76f7edf7b8acf46c714915b75c01eccc45e821835d2c8eccb13224"}]')


def git(*args):
    return subprocess.check_output(['git',*args],cwd=WORK,timeout=15)

def sha(data):
    return hashlib.sha256(data).hexdigest()

def enc(data):
    return (json.dumps(data,indent=2,sort_keys=True)+'\n').encode()

def blob(commit,path,expected,maximum=256*1024):
    identity=commit+':'+path
    assert git('cat-file','-t',identity).strip()==b'blob'
    size=int(git('cat-file','-s',identity))
    assert 0<=size<=maximum
    data=git('cat-file','blob',identity)
    assert len(data)==size and sha(data)==expected
    oid=git('rev-parse',identity).decode().strip()
    assert hashlib.sha1(b'blob '+str(size).encode()+b'\0'+data).hexdigest()==oid
    return data,{'gitCommit':commit,'path':path,'bytes':size,'sha256':sha(data),'gitBlobID':oid}

def once(text,old,new):
    assert text.count(old)==1,(old,text.count(old))
    return text.replace(old,new)

def definitions(text):
    lines=text.splitlines(keepends=True)
    return {n.name:{'ast':ast.dump(n,include_attributes=False),
                    'text':''.join(lines[n.lineno-1:n.end_lineno])}
            for n in ast.parse(text).body if isinstance(n,(ast.FunctionDef,ast.AsyncFunctionDef,ast.ClassDef))}

def string_normalized(text):
    tree=ast.parse(text)
    for node in ast.walk(tree):
        if isinstance(node,ast.Constant) and isinstance(node.value,str):
            node.value='<string literal>'
    return ast.dump(tree,include_attributes=False)

assert git('rev-parse','HEAD').decode().strip()==HEAD
assert not git('status','--porcelain').strip()
target=WORK/PREFIX
assert not target.exists()
baseline_raw,baseline_id=blob(BASE,BASE_PREFIX+'/collect_support.py',BASE_SHA)
baseline=baseline_raw.decode()
spec_raw,_=blob(BASE,BASE_PREFIX+'/specification.json','44ef15c95cc84c0838e826d0b79d42b9833fc5e7bf24fe92d40a50acc3442da6')
base_spec=json.loads(spec_raw)
outer_raw,outer_id=blob(OUTER_REF,OUTER_PATH,OUTER_SHA)
ledger_raw,ledger_id=blob(HEAD,LEDGER_PATH,LEDGER_SHA)
ledger=json.loads(ledger_raw)
assert ledger['literalChecksumRowAccountingOnly']['withReferencedCustodyAfter']==148
assert ledger['literalChecksumRowAccountingOnly']['total']==266
# Reconstruct only saved row identities. No old source/archive payload is opened.
original_raw,original_id=blob(ORIGINAL,ORIGINAL_PATH,ORIGINAL_SHA,2*1024*1024)
original=json.loads(original_raw)
groups={g['originPackage']:g for g in original['originGroups']}
assert len(groups)==40 and original['counts']['literalChecksumRows']==266
all_rows={(g['originPackage'],r['filename'],r['declaredSHA512']):r for g in original['originGroups'] for r in g['literalChecksumRows']}
assert len(all_rows)==266
custodied={key for key,row in all_rows.items() if row['custody']!='NOT_ESTABLISHED_IN_REFERENCED_RECOVERY_EVIDENCE'}
assert len(custodied)==original['counts']['literalChecksumRowsWithReferencedCustody']==76
chain=[];record=ledger;ref=ledger_id
for depth in range(10):
    rows=record.get('rows')
    if rows is None:
        rows=[record]
    normalized=[]
    for row in rows:
        origin=row.get('originPackage',record.get('originPackage'))
        filename=row.get('declaredFilename',row.get('filename'))
        key=(origin,filename,row['declaredSHA512'])
        assert key in all_rows
        normalized.append(key)
    assert len(normalized)==len(set(normalized))
    account=record['literalChecksumRowAccountingOnly']
    assert account['total']==266 and account['withReferencedCustodyAfter']-account['withReferencedCustodyBefore']==len(normalized)
    chain.append({'reference':ref,'accounting':account,'rows':[{'origin':o,'filename':n,'declaredSHA512':s} for o,n,s in normalized]})
    previous=record.get('precedingAdditiveDelta')
    if previous is None:
        break
    data,ref=blob(previous['gitCommit'],previous['path'],previous['sha256'],2*1024*1024)
    assert len(data)==previous['bytes']
    record=json.loads(data)
else:
    raise AssertionError('saved additive chain exceeds fixed bound')
assert len(chain)==9
for entry in reversed(chain):
    account=entry['accounting']
    assert account['withReferencedCustodyBefore']==len(custodied)
    for row in entry['rows']:
        key=(row['origin'],row['filename'],row['declaredSHA512'])
        assert key not in custodied
        assert all_rows[key]['custody']=='NOT_ESTABLISHED_IN_REFERENCED_RECOVERY_EVIDENCE'
        custodied.add(key)
    assert account['withReferencedCustodyAfter']==len(custodied)
assert len(custodied)==148 and len(all_rows)-len(custodied)==118
# Bind the actually closed prior-result peer, original hard request ceiling, and saved classification.
peer_path=Path('/Users/m1/builds/hanlin-linux-baselayout-icu-node-result-review-ff770f81/closed/baselayout-icu-node-result-review.json')
peer_raw=peer_path.read_bytes()
assert len(peer_raw)==17259 and sha(peer_raw)=='71b484789a314f28b67129b3a8414104d96e991712232e5cfdaa984eb415aa2f'
peer=json.loads(peer_raw)
assert peer['disposition']=='ALL_31_ORIGINAL_LOCAL_INPUT_RECORDS_CONSISTENT'
peer_manifest_path=peer_path.parent/'manifest.json';peer_manifest_raw=peer_manifest_path.read_bytes()
assert len(peer_manifest_raw)==2361 and sha(peer_manifest_raw)=='57141ebe4baa05e31d8246bf4803e217f027d78477ca891143f2a304ecbb7798'
peer_reference={'reviewer':'/root/quality_upstream','reviewedResultCommit':HEAD,'report':{'path':str(peer_path),'bytes':len(peer_raw),'sha256':sha(peer_raw)},'manifest':{'path':str(peer_manifest_path),'bytes':len(peer_manifest_raw),'sha256':sha(peer_manifest_raw)},'disposition':peer['disposition'],'bundleRecopied':False,'newProfileApprovalClaimed':False}
ceiling_raw,ceiling_ref=blob('0c3a0c42bc825216b8e31d8e82030d9dcd9fb2d7','docs/runtime/linux/busybox-support-unit2-20261208/collect_support.py','3b852f8217528f157f383b3537ca27d2a6a78f9690a264026fe396d81e4204d4')
ceiling_assignments=[n for n in ast.parse(ceiling_raw).body if isinstance(n,ast.Assign) and any(isinstance(t,ast.Name) and t.id=='MAX_REQUESTS' for t in n.targets)]
assert len(ceiling_assignments)==1 and ast.literal_eval(ceiling_assignments[0].value)==30
assert "require(number <= MAX_REQUESTS, 'Request count cap')" in ceiling_raw.decode()
classification_path=Path('/Users/m1/builds/hanlin-linux-remaining149-classification-ff770f81/classification.json')
classification_raw=classification_path.read_bytes()
assert len(classification_raw)==147692 and sha(classification_raw)=='f2d7feb9f65dd2e1a40469309d2100ea319e0e6e830500f44e93952f3f17a266'
classification=json.loads(classification_raw)
classification_rows={(r['originPackage'],r['filename'],r['declaredSHA512']):r for r in classification['unresolvedRows']}
assert len(classification_rows)==149 and classification['counts']['withReferencedCustody']==117
classified_fixed={k for k,r in classification_rows.items() if r['category']=='FIXED_LITERAL_LOCAL_INPUT'}
assert len(classified_fixed)==84 and len(classified_fixed-custodied)==53
prior_source_commit='d30e9ee98b56263bf6fdc29b8bd4020cae36b6d6'
prior_source_prefix='docs/runtime/linux/baselayout-icu-node-local-source-20261209'
prior_preparation_raw,prior_preparation_ref=blob(prior_source_commit,prior_source_prefix+'/preparation.json','7175b3df8d4bc18add0acd84726c90f73ce563652d5e6623c5281957fa56f465')
prior_preparation=json.loads(prior_preparation_raw)
prior_history_refs=[]
for history in prior_preparation['authoringHistory']:
    old_raw,old_ref=blob(prior_source_commit,prior_source_prefix+'/authoring-history/'+history['name'],history['sha256'])
    assert len(old_raw)==history['bytes'];prior_history_refs.append(old_ref)

for historical in AUTHOR_HISTORY:
    historical_path=Path(historical['path']);assert historical_path.is_file() and not historical_path.is_symlink()
    historical_bytes=historical_path.read_bytes()
    assert len(historical_bytes)==historical['bytes'] and sha(historical_bytes)==historical['sha256']

base_defs=definitions(baseline)
assert len(base_defs)==20
files={};profiles=[];outer_map=[];scopes=[];reference_count=0

for c in CONFIG:
    origin=c['origin'];profile=c['profile'];count=len(c['names'])
    assert count=={'ada':1,'bash':3,'gcc-01':30,'gcc-02':15,'git':2,'openssl':1,'zstd':1}[profile]
    assert 1<=count<=30
    assert c['repository']=='main'
    prefix=PREFIX+'/'+profile
    output='/Users/m1/builds/hanlin-linux-'+profile+'-local-inputs-ff770f81-r1'
    outer_output='/Users/m1/builds/hanlin-linux-'+profile+'-local-inputs-dispatch-ff770f81'
    assert not Path(output).exists() and not Path(output).is_symlink()
    assert not Path(outer_output).exists() and not Path(outer_output).is_symlink()
    loaded={};references=[];identities={}
    for name,key in [('APKBUILD','recipeSHA'),('lexical-declarations.json','lexicalSHA'),
                     ('authenticated-source.json','authSHA'),('request.json','requestSHA')]:
        raw,identity=blob(REFERENCE,RECIPES+c['recipeIndex']+'/'+name,c[key])
        identities[name]=identity;references.append(identity)
        loaded[name]=raw.decode() if name=='APKBUILD' else json.loads(raw)
    group=groups[origin];references.append(original_id)
    assert group['aportsCommitDeclared']==c['aports']
    assert group['exactRecipe']['sha256']==c['recipeSHA']
    recipe=loaded['APKBUILD'];decl=loaded['lexical-declarations.json']['declarations']
    auth=loaded['authenticated-source.json'];request=loaded['request.json']
    assert auth['ref']==auth['commit_id']==c['aports']
    assert auth['file_path']==c['repository']+'/'+origin+'/APKBUILD'
    assert auth['content_sha256']==auth['decodedSHA256']==c['recipeSHA']
    assert auth['blob_id']==auth['computedGitBlob']==identities['APKBUILD']['gitBlobID']
    assert auth['size']==auth['decodedBytes']==len(recipe.encode())
    recipe_url='https://gitlab.alpinelinux.org/api/v4/projects/alpine%2Faports/repository/files/'+urllib.parse.quote(auth['file_path'],safe='')+'?ref='+c['aports']
    assert request['url']==recipe_url and request['expectedPath']==auth['file_path']
    assert request['expectedAportsCommit']==c['aports'] and request['method']=='GET'
    if origin=='gcc':
        pkgname_declarations=[d for d in decl if d['name']=='pkgname']
        assert pkgname_declarations==c['pkgnameDeclarations']
        assert [d['rawAssignmentOrFirstLine'] for d in pkgname_declarations]==['pkgname=gcc','pkgname="$pkgname$_target"']
        assert [d['literalValueIfUnambiguous'] for d in pkgname_declarations]==['gcc',None]
        assert all(d['rawAssignmentOrFirstLine'] in recipe for d in pkgname_declarations)
        identity_pairs=[('pkgver',c['pkgver']),('pkgrel',c['pkgrel'])]
    else:
        assert c['pkgnameDeclarations'] is None
        identity_pairs=[('pkgname',origin),('pkgver',c['pkgver']),('pkgrel',c['pkgrel'])]
    for key,value in identity_pairs:
        assert [d['literalValueIfUnambiguous'] for d in decl if d['name']==key]==[value]
    source_decl=[d for d in decl if d['name']=='source']
    assert len(source_decl)==1 and source_decl[0]['simpleLexicalCaptureComplete']
    raw_source=source_decl[0]['rawAssignmentOrFirstLine']
    assert raw_source in recipe
    assert raw_source==c['rawSource'] and raw_source.startswith('source="') and raw_source.endswith('"')
    # Preparation-only literal projection of the already captured declaration.
    # The runtime validator below uses whole-declaration equality and a fixed list.
    initial_tokens=[line.strip() for line in raw_source[len('source="'):-1].splitlines() if line.strip()]
    assert [token for token in initial_tokens if token in c['names']]==c['names']
    assert [token for token in initial_tokens if token not in c['names']]==c['excludedTokens']
    assert len(initial_tokens)==len(c['names'])+len(c['excludedTokens'])
    assert [t for t in initial_tokens if t in c['allFixedLiteralNames']]==c['allFixedLiteralNames']
    assert set(c['names']).isdisjoint(c['deferredNames'])
    assert set(c['names'])|set(c['deferredNames'])==set(c['allFixedLiteralNames'])
    assert all(re.fullmatch(r'[A-Za-z0-9_.+-]+',name) and '/' not in name and '..' not in name for name in c['names'])
    pairs=re.findall(r'(?m)^([0-9a-f]{128})  ([^\s]+)\s*$',recipe)
    checksums={name:value for value,name in pairs}
    assert len(pairs)==len(checksums)==c['checksumCount']
    assert set(checksums)==set(c['names'])|set(c['deferredNames'])|{x['filename'] for x in c['excluded']}
    sums=[d for d in decl if d['name']=='sha512sums']
    assert len(sums)==1 and sums[0]['interpretation']=='LITERAL_ONLY_NO_SHELL_EVALUATION'
    assert re.findall(r'(?m)^([0-9a-f]{128})  ([^\s]+)\s*$',sums[0]['literalValueIfUnambiguous'])==pairs
    assert decl==group['rawRecipeDeclarations']
    assert group['exactRecipe']['gitBlob']==identities['APKBUILD']['gitBlobID']
    ledger_checksums={r['filename']:r['declaredSHA512'] for r in group['literalChecksumRows']}
    assert ledger_checksums==checksums and len(group['literalChecksumRows'])==len(checksums)
    for name in c['names']:
        key=(origin,name,checksums[name])
        assert key in all_rows and key not in custodied
        assert all_rows[key]['custody']=='NOT_ESTABLISHED_IN_REFERENCED_RECOVERY_EVIDENCE'
        assert classification_rows[key]['category']=='FIXED_LITERAL_LOCAL_INPUT'
    for deferred in c['deferredNames']:
        key=(origin,deferred,checksums[deferred]);assert key in all_rows and key not in custodied
        assert classification_rows[key]['category']=='FIXED_LITERAL_LOCAL_INPUT'
    for excluded in c['excluded']:
        assert checksums[excluded['filename']]==excluded['sha512']
        assert (origin,excluded['filename'],excluded['sha512']) in all_rows
        assert (origin,excluded['filename'],excluded['sha512']) not in custodied
    # Excluded remote/archive/variable tokens remain uninterpreted and unrequested.
    source=baseline
    constants={'LEXICAL_PATH':identities['lexical-declarations.json']['path'],'LEXICAL_SHA':c['lexicalSHA'],
      'AUTHENTICATION_PATH':identities['authenticated-source.json']['path'],'AUTHENTICATION_SHA':c['authSHA'],
      'RECIPE_PATH':identities['APKBUILD']['path'],'RECIPE_SHA':c['recipeSHA'],
      'RECIPE_BLOB':identities['APKBUILD']['gitBlobID'],'APORTS_COMMIT':c['aports'],'PREFIX':prefix}
    for key,value in constants.items():
        pattern=r'(?m)^'+key+r' = [^\n]+$'
        assert len(re.findall(pattern,source))==1
        source=re.sub(pattern,lambda m:key+' = '+repr(value),source)
    source=once(source,
      '"""One bounded exact-recipe musl local-input custody operation; never applies or executes source inputs."""',
      '"""One bounded exact-recipe '+origin+' local-input custody operation; never applies or executes source inputs."""')
    source=once(source,"OUTPUT = Path('/Users/m1/builds/hanlin-linux-musl-local-inputs-ff770f81-r1')",'OUTPUT = Path('+repr(output)+')')
    source=once(source,'MAX_REQUESTS = 14','MAX_REQUESTS = '+str(count))
    start=source.index('ALLOWED_FILES = frozenset((');end=source.index('\n))',start)+3
    source=source[:start]+'ALLOWED_FILES = frozenset((\n'+''.join('    '+repr(name)+',\n' for name in c['names'])+'))'+source[end:]
    purpose='exact-'+profile+'-local-input-custody-profile'
    source=once(source,"'exact-musl-local-input-custody-unit6'",repr(purpose))
    source=source.replace("'main/musl/","'"+c['repository']+"/"+origin+"/")
    if origin=='gcc':
        original_identity_block = """    for name, expected in (('pkgname', 'musl'), ('pkgver', '1.2.6'), ('pkgrel', '7')):
        values = [d['literalValueIfUnambiguous'] for d in declarations if d['name'] == name]
        require(values == [expected], 'Exact retained literal package identity')"""
        exact_identity_block = (
          "    pkgname_declarations = [d for d in declarations if d['name'] == 'pkgname']\n"
          '    require(pkgname_declarations == '+repr(c['pkgnameDeclarations'])+',\n'
          "            'Both exact original GCC pkgname declarations; no conditional evaluation or ignored declaration')\n"
          "    require(all(d['rawAssignmentOrFirstLine'] in recipe.decode('utf-8') for d in pkgname_declarations),\n"
          "            'Both declared GCC pkgname statements must be present in the retained original recipe')\n"
          '    for name, expected in '+repr((('pkgver',c['pkgver']),('pkgrel',c['pkgrel'])))+':\n'
          "        values = [d['literalValueIfUnambiguous'] for d in declarations if d['name'] == name]\n"
          "        require(values == [expected], 'Exact retained literal package identity')")
        source=once(source,original_identity_block,exact_identity_block)
    else:
        source=once(source,"(('pkgname', 'musl'), ('pkgver', '1.2.6'), ('pkgrel', '7'))",
          repr((('pkgname',origin),('pkgver',c['pkgver']),('pkgrel',c['pkgrel']))))
    original_declaration_block = """    lines = raw_source.splitlines()
    require(lines[0] == 'source="https://musl.libc.org/releases/musl-$pkgver.tar.gz'
            and lines[-1].strip() == '"', 'Original literal declaration boundaries')
    source_names = [line.strip() for line in lines[1:-1] if line.strip()]"""
    specialized_declaration_block = (
      '    require(raw_source == '+repr(c['rawSource'])+',\n'
      "            'Exact complete initial declaration including excluded tokens; no evaluation')\n"
      '    source_names = '+repr(c['names']))
    source=once(source,original_declaration_block,specialized_declaration_block)
    source=once(source,"'Exact14 declared local names; no source URL or shell evaluation'",
      repr('Exact '+str(count)+' declared initial local names; no source URL or shell evaluation'))
    excluded=[x['filename'] for x in c['excluded']]+c['deferredNames']
    source=once(source,"require(len(checksums) == 15 and set(checksums) == ALLOWED_FILES | {'musl-1.2.6.tar.gz'},",
      'require(len(checksums) == '+str(c['checksumCount'])+' and set(checksums) == ALLOWED_FILES | {'+', '.join(repr(x) for x in excluded)+'},')
    source=once(source,"'Exact original15 checksum rows; archive is excluded from this unit'",
      repr('Exact original '+str(c['checksumCount'])+' checksum rows; fixed excluded declarations cannot be requested'))
    excluded_identifiers=sorted(set(excluded)|set(c['excludedTokens']))
    source=once(source,
      "    require(spec['inputs'] == expected_inputs, 'Exact frozen14-input scope, recipe order and original SHA512')",
      '    excluded_inputs = frozenset('+repr(tuple(excluded_identifiers))+')\n'
      "    require(all(row['filename'] not in excluded_inputs for row in spec['inputs']),\n"
      "            'Excluded remote/archive/variable tokens or checksum names cannot be requested')\n"
      "    require(spec['inputs'] == expected_inputs, "+repr('Exact frozen '+str(count)+'-input scope, original literal order and SHA512')+")")
    source=once(source,"limits = {'maximum_requests': 14,","limits = {'maximum_requests': "+str(count)+",")
    source=once(source,"row = {'origin': 'musl',","row = {'origin': "+repr(origin)+",")
    source=once(source,"'Exact14-file completion required'",repr('Exact '+str(count)+'-file completion required'))
    assert source.count('ALL_14_EXACT_RECIPE_SUPPORT_CONTENTS_AUTHENTICATED')==2
    source=source.replace('ALL_14_EXACT_RECIPE_SUPPORT_CONTENTS_AUTHENTICATED','ALL_'+str(count)+'_EXACT_RECIPE_SUPPORT_CONTENTS_AUTHENTICATED')
    defs=definitions(source)
    assert set(defs)==set(base_defs)
    changed=[name for name in defs if defs[name]['ast']!=base_defs[name]['ast']]
    assert changed==['validate_spec','run']
    unchanged=[name for name in defs if name not in changed]
    assert len(unchanged)==18 and all(defs[name]['text']==base_defs[name]['text'] for name in unchanged)
    assert string_normalized(defs['run']['text'])==string_normalized(base_defs['run']['text'])
    validator_tree=ast.parse(defs['validate_spec']['text'])
    fixed_names=[n.value for n in ast.walk(validator_tree) if isinstance(n,ast.Assign) and
                 any(isinstance(t,ast.Name) and t.id=='source_names' for t in n.targets)]
    assert len(fixed_names)==1 and isinstance(fixed_names[0],ast.List)
    assert [n.value for n in fixed_names[0].elts if isinstance(n,ast.Constant)]==c['names']
    raw_equalities=[n for n in ast.walk(validator_tree) if isinstance(n,ast.Compare) and
                    isinstance(n.left,ast.Name) and n.left.id=='raw_source' and
                    len(n.ops)==1 and isinstance(n.ops[0],ast.Eq)]
    assert len(raw_equalities)==1 and len(raw_equalities[0].comparators)==1
    assert raw_equalities[0].comparators[0].value==c['rawSource']
    assert string_normalized(defs['validate_spec']['text'])!=string_normalized(base_defs['validate_spec']['text'])
    request_sites=[n for n in ast.walk(ast.parse(defs['run']['text'])) if isinstance(n,ast.Call) and isinstance(n.func,ast.Name) and n.func.id=='request_once']
    assert len(request_sites)==1
    assert len(source.encode())<256*1024
    if origin=='gcc':
        assert repr(c['pkgnameDeclarations']) in defs['validate_spec']['text']
        assert "'main/gcc/APKBUILD'" in defs['validate_spec']['text']
        assert "'main/gcc/'" in defs['validate_spec']['text']
    excluded_assignments=[n.value for n in ast.walk(validator_tree) if isinstance(n,ast.Assign) and
                          any(isinstance(t,ast.Name) and t.id=='excluded_inputs' for t in n.targets)]
    assert len(excluded_assignments)==1 and isinstance(excluded_assignments[0],ast.Call)
    assert excluded_assignments[0].func.id=='frozenset'
    assert [n.value for n in excluded_assignments[0].args[0].elts]==excluded_identifiers
    assert set(excluded_identifiers).isdisjoint(c['names'])
    assert [ast.dump(n,include_attributes=False) for n in ast.parse(source).body if isinstance(n,(ast.Import,ast.ImportFrom))]==[
      ast.dump(n,include_attributes=False) for n in ast.parse(baseline).body if isinstance(n,(ast.Import,ast.ImportFrom))]
    source_raw=source.encode();collector_sha=sha(source_raw)
    limits=dict(base_spec['limits']);limits['maximum_requests']=count
    rows=[{'filename':name,'path':c['repository']+'/'+origin+'/'+name,
      'url':'https://gitlab.alpinelinux.org/api/v4/projects/alpine%2Faports/repository/files/'+urllib.parse.quote(c['repository']+'/'+origin+'/'+name,safe='')+'?ref='+c['aports'],
      'expectedSHA512FromExactRecipe':checksums[name],'expectedBytes':None,'expectedSHA256':None,'status':'NOT_REQUESTED'} for name in c['names']]
    spec={'schema':1,'purpose':purpose,'collector_sha256':collector_sha,'output_root':output,'limits':limits,'inputs':rows}
    spec_raw=enc(spec)
    delta=''.join(difflib.unified_diff(baseline.splitlines(keepends=True),source.splitlines(keepends=True),
      fromfile=BASE+':'+BASE_PREFIX+'/collect_support.py',tofile=prefix+'/collect_support.py'))
    scope={'schema':1,'status':'PREPARED_NOT_REQUESTED','profile':profile,'originPackage':origin,
      'installedPackagesInClosedLedger':group['packages'],
      'exactRecipe':identities['APKBUILD'],'aportsRevision':c['aports'],'rawInitialSourceDeclaration':raw_source,
      'sourceDeclarationLines':{'start':source_decl[0]['startLine'],'end':source_decl[0]['endLine']},
      'selectedLiteralLocalInputs':rows,'selectedLocalInputCount':count,'originalChecksumRowCount':len(pairs),
      'allOriginalChecksumRows':[{'filename':name,'declaredSHA512':value} for value,name in pairs],
      'literalSelectionProof':{'initialTokens':initial_tokens,'selectedFixedNames':c['names'],
        'excludedRawTokens':c['excludedTokens'],'selectedTokensInExactOriginalOrder':True,
        'runtimeSelection':'Fixed literal names only, guarded by whole raw-declaration equality; no runtime parser or dynamic source selection.'},
      'excludedDeclaredInputs':[{'filename':x['filename'],'declaredSHA512':x['sha512'],
        'classification':x['category'],'referencedCustodyEstablished':False,
        'sourceTokenExpansionPerformed':False,'archivePayloadOpened':False,
        'requestPrepared':False} for x in c['excluded']],
      'excludedAppendedUpstreamPatches':[x for x in c['excluded'] if x['category']=='APPENDED_UPSTREAM_PATCH'],
      'deferredFixedInputsInOtherProfile':[{'filename':n,'declaredSHA512':checksums[n],'originPackage':origin,'classification':'DEFERRED_TO_OTHER_FIXED_PROFILE','requestedByThisProfile':False} for n in c['deferredNames']],
      'exactPkgnameDeclarations':c['pkgnameDeclarations'],'conditionalPkgnameEvaluated':False,
      'stoppedAWKVulnerabilityReproducerExcluded':True,
      'rawControlFlowHintsNotEvaluated':group['controlFlowLexicalHintsNotEvaluated'],
      'countsAreFilenameClassificationsOnly':True,'patchFilenameCount':sum(x.endswith('.patch') for x in c['names']),
      'otherSupportFilenameCount':sum(not x.endswith('.patch') for x in c['names']),
      'networkRequests':0,'testsExecuted':0,'sourceExecuted':False,'archivePayloadOperations':0,
      'sourceOrPatchBehaviorAnalyzed':False,'conditionalRecipeScopeEvaluated':False,
      'noticeInventoryComplete':False,'completeCorrespondingSource':False,
      'limits':['Literal checksum custody is not target-selected build-input or complete corresponding-source proof.',
        'No source, shell, patch, control flow, build or security behavior is evaluated or executed.',
        'Received original text headers/notices stay byte-exact; checksum custody is not redistribution approval.']}
    reuse={'schema':1,'baseline':baseline_id,'collectorSHA256':collector_sha,
      'definitionsUnchangedInASTAndBytes':unchanged,'changedDefinitions':changed,'allImportsUnchanged':True,
      'runControlStructureUnchangedExceptStringLiterals':True,
      'changeScope':'Fixed identities, whole raw initial-declaration equality, fixed selected-name list, explicit excluded-token rejection, allowlists, counts, paths and labels. validate_spec has a declared structural specialization; run changes string literals only.',
      'entireValidatorLiteralOnlyASTClaimed':False,
      'validatorSpecialization':{'completeRawDeclarationBytes':len(raw_source.encode()),
        'completeRawDeclarationSHA256':sha(raw_source.encode()),'selectedFixedNames':c['names'],
        'excludedFixedTokenAndChecksumIdentifiers':excluded_identifiers,
        'wholeDeclarationEqualityRequired':True,'fixedLiteralListRequired':True,
        'explicitExcludedTokenGuardRequired':True,'noRuntimeParserOrDynamicSourceSelection':True,
        'bothExactGCCPkgnameDeclarationsRequired':origin=='gcc','declaredPkgnameStatements':c['pkgnameDeclarations'],
        'fixedAPIOrigin':c['repository']+'/'+origin,'deferredFixedNamesCannotBeRequestedByThisProfile':c['deferredNames']},
      'originalGlobalRequestCeiling':30,'profileRequestCount':count,'ancillaryHTTPRequestsInSource':0,'soleRunRequestOnceCallSite':1,
      'authenticationTransportPredecodeBoundsAndDeadlinesUnchanged':True,
      'networkRequests':0,'collectorImports':0,'collectorCalls':0,'testsExecuted':0}
    refs_doc={'schema':1,'documents':references,
      'collectorRechecks':['APKBUILD','lexical-declarations.json','authenticated-source.json'],
      'preparationAlsoCompared':['request.json','original source ledger row identities','saved nine-delta cumulative custody chain and closed actual31 peer'],
      'scope':'Immutable retained Git text only; no source download, archive payload read or recipe evaluation.'}
    plan={'schema':1,'profile':profile,'originPackage':origin,'state':'FROZEN_SOURCE_PENDING_INDEPENDENT_REVIEW_AND_ROOT_DISPATCH',
      'owner':'/root/mac2_inventory','conversationID':'conv-ff770f81be75451e8b0afb40f1d7e7da',
      'sourceBase':HEAD,'collectorSHA256':collector_sha,'specificationSHA256':sha(spec_raw),
      'collectorDeltaSHA256':sha(delta.encode()),'reuseBaseline':baseline_id,'originalOuterBaseline':outer_id,
      'recipeReferenceCommit':REFERENCE,'recipeSHA256':c['recipeSHA'],'aportsRevision':c['aports'],
      'inputCount':count,'inputs':rows,'limits':limits,'outputRoot':output,'outerRoot':outer_output,
      'expectedDownloadedByteSizes':None,'ownedStorageBytes':limits['maximum_owned_bytes'],
      'minimumHostFreeBytes':limits['minimum_host_free_bytes'],'declaredLimitsAreCapsNotPredictedMeasurements':True,
      'noLoadIdleOrOtherJobGate':True,
      'transport':'Original sequential HTTPS GitLab file API at the exact immutable revision; no redirects, proxies, credentials, retries or alternates.',
      'qualification':'Require API ref/commit/path/base64/content SHA256/Git-blob and exact original recipe SHA512 before each row qualifies.',
      'failureDisposition':'Stop first access/rate/hash/path/size/format/deadline failure; no retry, remaining row or subsequent profile.',
      'dispatch':'Root binds a clean reviewed HEAD/spec/review into the original UNIT6 outer by identity/path strings only; nice19, credential-free allowlist,600s child,570s work plus30s closure.',
      'originalOuterConcreteBinding':'PENDING_NEW_SOURCE_FREEZE_AND_NEW_ATTRIBUTED_PEER_REVIEW',
      'cleanupScope':'Original HTTP context and owned evidence closure; unchanged outer manages only its own child on timeout.',
      'originalSourceAndResultFreezesChanged':False,'rootOwnsReplicationAndPublication':True,
      'sourceOrPatchEvaluation':False,'patchApplication':False,'archiveRequests':0,'archiveParsing':False,
      'sourceShellEvaluation':False,'securityBehaviorTests':False,'vulnerabilityReproduction':False,
      'testsExecuted':0,'requestsMadeDuringPreparation':0,'nativeBuildsOrGuestExecutions':0,'signatureOperations':0,
      'G0Approved':False,'legalClearance':False,'securityClearance':False,'completeCorrespondingSource':False,
      'productAcceptance':False,'distributionAllowed':False,
      'excludedDeclaredInputs':scope['excludedDeclaredInputs'],'deferredFixedInputsInOtherProfile':scope['deferredFixedInputsInOtherProfile'],
      'priorActualResultPeer':peer_reference,'maximumOriginalRequestCeiling':30,'ancillaryRequests':0,
      'stoppedAWKVulnerabilityReproducerExcluded':True,
      'unresolvedAfterPotentialCustody':['Target-selected source/build/toolchain obligations and complete notices remain unproven.',
        'Corresponding-source distribution and legal/product acceptance remain open.']}
    sub=profile+'/'
    for name,data in [('collect_support.py',source_raw),('specification.json',spec_raw),
      ('collector-delta.patch',delta.encode()),('reference-bindings.json',enc(refs_doc)),
      ('source-scope.json',enc(scope)),('reuse-analysis.json',enc(reuse)),('plan.json',enc(plan))]:
        files[sub+name]=data
    profiles.append({'profile':profile,'originPackage':origin,'collectorSHA256':collector_sha,'specificationSHA256':sha(spec_raw),
      'planSHA256':sha(files[sub+'plan.json']),'inputCount':count,'outputRoot':output,'outerRoot':outer_output,
      'aportsRevision':c['aports'],'recipeSHA256':c['recipeSHA']})
    outer_map.append({'profile':profile,'originPackage':origin,'sourcePath':prefix+'/collect_support.py','specPath':prefix+'/specification.json',
      'expectedSource':collector_sha,'expectedSpec':sha(spec_raw),'expectedHead':None,'reviewPath':None,
      'expectedReview':None,'outputRoot':output,'outerRoot':outer_output,
      'identityBindingStatus':'PENDING_NEW_FROZEN_HEAD_AND_NEW_ATTRIBUTED_REVIEW',
      'originalControlASTMustRemainUnchanged':True,'oldReviewMustNotBeRelabeled':True})
    scopes.append(scope);reference_count+=len(references)


assert [p['profile'] for p in profiles]==['ada','bash','gcc-01','gcc-02','git','openssl','zstd']
assert [p['inputCount'] for p in profiles]==[1,3,30,15,2,1,1]
assert sum(p['inputCount'] for p in profiles)==53 and max(p['inputCount'] for p in profiles)<=30
selected_rows=[{'origin':s['originPackage'],'profile':s['profile'],'filename':r['filename'],
 'declaredSHA512':r['expectedSHA512FromExactRecipe'],'alreadyReferenced':False} for s in scopes for r in s['selectedLiteralLocalInputs']]
selected_ids={(r['origin'],r['filename'],r['declaredSHA512']) for r in selected_rows}
assert len(selected_rows)==len(selected_ids)==53 and selected_ids==classified_fixed-custodied
assert selected_ids.isdisjoint(custodied) and len(selected_ids|custodied)==201
gcc_scopes=[s for s in scopes if s['originPackage']=='gcc'];assert len(gcc_scopes)==2
gcc_sets=[{r['filename'] for r in s['selectedLiteralLocalInputs']} for s in gcc_scopes]
assert [len(x) for x in gcc_sets]==[30,15] and gcc_sets[0].isdisjoint(gcc_sets[1])
gcc_cfg=[c for c in CONFIG if c['origin']=='gcc']
assert [r['filename'] for s in gcc_scopes for r in s['selectedLiteralLocalInputs']]==gcc_cfg[0]['allFixedLiteralNames']
assert set(gcc_cfg[0]['deferredNames'])==gcc_sets[1] and set(gcc_cfg[1]['deferredNames'])==gcc_sets[0]
assert gcc_cfg[0]['rawSource']==gcc_cfg[1]['rawSource'] and gcc_cfg[0]['pkgnameDeclarations']==gcc_cfg[1]['pkgnameDeclarations']
excluded_by_id={}
for s in scopes:
    for x in s['excludedDeclaredInputs']:
        row={'originPackage':s['originPackage'],**x};key=(s['originPackage'],x['filename'],x['declaredSHA512'])
        if key in excluded_by_id:assert excluded_by_id[key]==row
        excluded_by_id[key]=row
excluded_rows=list(excluded_by_id.values())
assert len(excluded_rows)==15
assert sum(x['classification']=='ARCHIVE_DECLARATION' for x in excluded_rows)==6
assert sum(x['classification']=='APPENDED_UPSTREAM_PATCH' for x in excluded_rows)==9
assert set(excluded_by_id).isdisjoint(selected_ids|custodied)
batch={'schema':1,'status':'SOURCE_PREPARED_ACTUAL_NOT_RUN','profilesInRootDecisionOrder':profiles,
 'rootAloneDispatchesEachOriginalOuter':True,'newBatchRunnerOrScheduler':False,'serialOnly':True,
 'stopAfterFirstNonAcceptingOrUnknownOutcome':True,'maximumProfiles':7,'maximumTotalRequestsIfAllPredecessorsPass':53,
 'maximumOriginalRequestsPerProfile':30,'ancillaryRequestsPerProfile':0,
 'limitsPerProfile':{k:v for k,v in base_spec['limits'].items() if k!='maximum_requests'},
 'maximumOwnRetainedStorageBytesAcrossProfiles':7*64*1024**2,'proposedBatchFreeSpaceEnvelopeBytes':8*64*1024**2,
 'envelopeMeaning':'448 MiB maximum own outputs plus original64 MiB margin;512 MiB proposed total, no live capacity authorization.',
 'maximumTotalCollectorTimeSecondsIfAllProfilesPass':4200,'eachOuterOriginalTimeoutSeconds':600,
 'eachSentinelProposedTimeoutSeconds':660,'outerTerminationGraceSeconds':10,'outerKillGraceSeconds':5,
 'sizesAreProposedCapsNotObservedDownloads':True,
 'currentReviewedCoverage':{'reference':ledger_id,'priorResultPeer':peer_reference,'withReferencedCustody':148,'withoutReferencedCustody':118,'total':266},
 'newRowsAfterPreparation':0,'maximumPotentialAdditionalRowsOnlyAfterActualVerifiedCustody':53,
 'hypotheticalCoverageIfAllSelectedRowsLaterQualify':201,'hypotheticalMissingRowsAfter':65,
 'excludedDeclaredInputs':excluded_rows,'excludedDeclaredInputCounts':{'totalDistinct':15,'archives':6,'appendedUpstreamPatches':9},
 'gccDeferredRowsAreOtherProfileInputsNotGlobalExclusions':True,
 'gccSubsetProof':{'firstProfile':'gcc-01','firstCount':30,'secondProfile':'gcc-02','secondCount':15,
   'deterministicOriginalDeclarationOrder':True,'intersection':[],'unionCount':45,
   'bothCompleteOriginalDeclarationAndChecksumSetBound':True,'bothRawPkgnameDeclarationsBound':True,
   'fixedAPIOrigin':'main/gcc','conditionalPkgnameEvaluated':False,'ancillaryRequests':0},
 'uncollectedArchiveFilenameHintsRemain':32,'stoppedAWKVulnerabilityReproducerExcluded':True,
 'fixedInitialLocalInputsQualified':True,'sourceAppendLoopEvaluated':False,
 'collectorBaseline':baseline_id,'originalRequestCeilingSource':ceiling_ref,'originalOuterBaseline':outer_id,
 'sourcePreparationRequests':0,'testsExecuted':0,'collectorImportsOrExecutions':0,'archivePayloadOperations':0,
 'priorFrozenSourceOrResultFilesChanged':False,'G0Approved':False,'legalClearance':False,
 'securityClearance':False,'completeCorrespondingSource':False,'productAcceptance':False,'distributionAllowed':False}
files['batch-plan.json']=enc(batch)
files['outer-preparation.json']=enc({'schema':1,'status':'PREPARED_IDENTITY_MAP_NOT_EXECUTABLE_DISPATCH',
 'baseline':outer_id,'profiles':outer_map,'deferredReason':'No new source peer or execution identity exists yet; root alone may bind the original outer after the new source review.',
 'perProfileOriginalOuterCopyMustBeReviewedBeforeRootDispatch':True,'outputOrOuterDirectoriesCreated':False,
 'newExecutor':False,'networkRequests':0})
files['cumulative-custody-binding.json']=enc({'schema':1,'originalLedger':original_id,
 'savedAdditiveChainNewestFirst':chain,'custodiedRowsBefore':148,'missingRowsBefore':118,'total':266,
 'previousReviewedResultPeer':peer_reference,'allCumulativeRowIdentitiesDistinctAndInOriginalLedger':True,
 'selectedRows':selected_rows,'selectedRowsAreOriginalUnresolvedAndNotPreviouslyCollectedInReferencedChain':True,
 'separateArchivedObjectCountNotReinterpretedAsSourceRows':True,'archiveObjectsReopened':0,'priorLedgerOrPayloadChanged':False})
files['classification-reference.json']=enc({'schema':1,'status':'HISTORICAL_SAVED_DECLARATION_CLASSIFICATION_ONLY',
 'classification':{'path':str(classification_path),'bytes':len(classification_raw),'sha256':sha(classification_raw)},
 'historical117Unresolved':149,'historicalFixedLiteralRows':84,'alreadyClosedAndReviewedNext31':31,
 'remainingFixedLiteralSelectedNow':53,'currentReferencedCustody':148,'newActualCustodyRows':0,
 'freshMetadataFetched':False,'currentProfilesDoNotDependOnPrivateClassificationAtRuntime':True})
files['previous-result-peer-reference.json']=enc(peer_reference)
files['original-request-ceiling-reference.json']=enc({'schema':1,'reference':ceiling_ref,'MAX_REQUESTS':30,
 'originalRequestOnceGuardUnchanged':"require(number <= MAX_REQUESTS, 'Request count cap')",
 'singleGCC45ProfileRejected':True,'authorizedDeterministicAlternative':[30,15],
 'noAncillaryHTTPRequestCodeIntroduced':True,'limitsChangedToAccommodate45':False,
 'countsByProfile':{p['profile']:p['inputCount'] for p in profiles},'requestsMade':0})
files['prior-authoring-history-reference.json']=enc({'schema':1,'preparation':prior_preparation_ref,
 'originalHistory':prior_history_refs,'firstOriginalAttemptStoppedBeforeWrites':prior_preparation['firstAuthoringAttemptStoppedBeforeSourceWrites'],
 'originalCorrection':prior_preparation['authoringPredicateCorrection'],'currentAttemptRelabeledAsOriginalFailure':False,
 'originalFailureOrCorrectionFilesChanged':False,'collectorReplayed':False})
files['authoring-history-reference.json']=enc({'schema':1,'scope':'Current local source-generator parse failure/correction only; no collector or operation replay.','files':AUTHOR_HISTORY,'privateHistoryPayloadsRecopied':False,'priorAuthoringHistoryRemainsSeparate':True})
files['prepare_profiles.py']=Path(__file__).read_bytes()
files['README.md']=b'''# Next53 original fixed local source inputs

Source preparation only: no collector import, request, archive operation, source evaluation, patch application, test or native work. The previous31 result is frozen at b8b14d4c and independently closed by peer71b484. Its148 referenced rows remain unchanged; this preparation adds zero custody.

| Root serial order | Fixed original origin | Profile | Inputs |
|---|---|---|---:|
|1|ada|ada|1|
|2|bash|bash|3|
|3|gcc|gcc-01|30|
|4|gcc|gcc-02|15|
|5|git|git|2|
|6|openssl|openssl|1|
|7|zstd|zstd|1|

The proposed single45-request GCC profile was stopped because the original UNIT2 hard request ceiling is30. The two explicit GCC profiles select the first30 and final15 literal names in the original declaration order. Their union is exactly45 and their intersection is empty. Each validates the complete original declaration and checksum set, and rejects the complementary names from its own input allowlist. Those complementary names are deferred to the other fixed profile, not credited twice or counted as global exclusions.

GCC also has two raw pkgname declarations: pkgname=gcc and pkgname="$pkgname$_target". Both exact lexical records and both raw statements are required. The computed assignment is not evaluated, interpreted or silently discarded. Each profile uses the separately pinned main/gcc API path and immutable aports identity. This is a narrow structural validator specialization, not a claim that the entire validator differs only in literals or that recipe conditionals have been resolved.

All18 original helper/class definitions and imports remain byte/AST equal to UNIT6. The run control AST is unchanged except fixed labels. Its sole request_once call processes the fixed input list; no ancillary HTTP request is introduced. Per-profile request ceilings are at most the original30, with the unchanged20-second request,570-second work plus30-second closure,600-second outer and proposed660-second Sentinel limits. Existing byte/storage caps remain1 MiB decoded per file,2 MiB response per file,8 MiB aggregate decoded,16 MiB aggregate response and64 MiB owned storage. Seven profiles propose448 MiB owned outputs plus64 MiB margin,512 MiB total. This is no current capacity authorization, guarantee or operation dispatch.

The full original266-row ledger and nine prior additive deltas reconstruct148 distinct referenced rows. All53 selected keys are original unresolved fixed local declarations, absent from that full set and distinct across these profiles. Only later successful verified custody could yield201 of266 and65 unresolved. The separate32 archive filename hints remain unchanged. Six original archives and Bash's nine appended upstream patch checksum rows remain explicitly excluded. No append loop, source URL, variable or shell expression is evaluated, and the stopped AWK reproducer lane is excluded entirely.

The original authoring predicate failure and correction remain at their canonical previous references without relabelling. Current private author metadata is separate. The closed prior-result peer is bound by exact existing report/manifest hashes without copying its bundle or using it as approval for these new profiles. New source review, exact original outer binding and root authorization are still required before any actual operation.

Original source headers, notices and attribution would remain byte-exact. Custody does not establish target-selected build obligations, complete notices, complete corresponding source, source-to-binary correspondence, legal/security clearance or redistribution permission. All product/distribution/legal/security/completeness gates remain false.
'''
files['preparation.json']=enc({'schema':1,'finishedAtUTC':datetime.datetime.now(datetime.timezone.utc).isoformat(),
 'baseHead':HEAD,'profiles':profiles,'sourceOnly':True,'networkRequests':0,'testsExecuted':0,
 'collectorImportsOrCalls':0,'archivePayloadOperations':0,'retainedReferenceCount':reference_count,
 'newFunctionDefinitions':0,'perProfileUnchangedDefinitions':18,'perProfileChangedDefinitions':['validate_spec','run'],
 'validatorStructuralSpecializationDeclared':True,'GCCBothRawPkgnameRecordsExplicit':True,
 'onlyRunASTIsStringLiteralOnly':True,'currentAuthorAttempt':1,'currentAuthoringHistory':AUTHOR_HISTORY,
 'previousAuthoringHistory':prior_history_refs,'previousFailureReattributedToCurrentAttempt':False,
 'priorActualResultPeer':peer_reference,'sourceOnlyAuthoringScriptSHA256':sha(files['prepare_profiles.py']),
 'outerIdentityMapPendingNewReview':True,'priorFilesChanged':False})
manifest={'schema':1,'purpose':'Source-only53 fixed ordinary local rows with original request ceiling preserved',
 'files':[{'path':p,'bytes':len(b),'sha256':sha(b)} for p,b in sorted(files.items())],
 'sourceBase':HEAD,'actualRequests':0,'collectorExecuted':False,'testsExecuted':0,'archivePayloadOperations':0}
files['manifest.json']=enc(manifest)
assert sum(len(b) for b in files.values())<2*1024*1024
target.mkdir(parents=True,exist_ok=False)
for rel,data in sorted(files.items()):
    path=target/rel;path.parent.mkdir(parents=True,exist_ok=True)
    with path.open('xb') as stream:stream.write(data)
print(json.dumps({'status':'SOURCE_PREPARATION_ONLY','baseHead':HEAD,'prefix':PREFIX,'fileCount':len(files),
 'totalBytes':sum(len(b) for b in files.values()),'profiles':profiles,
 'manifestSHA256':sha(files['manifest.json']),'batchPlanSHA256':sha(files['batch-plan.json']),
 'outerPreparationSHA256':sha(files['outer-preparation.json']),
 'sourceReviewedCustodyRows':148,'hypotheticalAfterAllActualVerified':201,'newActualRows':0,
 'networkRequests':0,'testsExecuted':0,'collectorImportsOrCalls':0,'archivePayloadOperations':0},sort_keys=True))
