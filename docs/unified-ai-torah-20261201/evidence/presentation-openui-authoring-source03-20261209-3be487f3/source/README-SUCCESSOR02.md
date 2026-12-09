# OpenUI authoring copy protection — revision 02

## Status

SOURCE FROZEN; APPLE PATH-IDENTITY REVIEW PENDING. Do not treat this packet as accepted for publication.

The original OpenUI declaration is already public in Scripts/MiniApps/native-presentations.d.ts and consumed by the native Share presentation path. The original Node validator required every native presentation to declare a widget engine and rejected a valid OpenUI declaration. The original baseline demonstrates that refusal. Revision 01 added the bounded declaration/text-envelope branch, but independent review found that the original post-build copier could replace generated output. Revision 01 remains rejected, including its overall timed-out run.

Revision 02 keeps the original OpenUI declaration branch and adds a narrow copier guard. Its six selected Node methods passed in four natural invocations. Root then raised the remaining case-alias question for future metadata and retained-source paths on a case-insensitive filesystem. Those physical path semantics are not accepted by this packet. No Mac invocation or old collision reproduction was performed.

## Exact source

Authoring base: c45647429f16ad77da8a307c3bd3cd4af4678040.

Only these two original paths are authored:

- AI_HLY/Downstream/RuntimeCore/Node/Host/miniapp-authoring.mjs
- AI_HLY/Downstream/RuntimeCore/Node/Host/Tests/miniapp-authoring.test.mjs

Revision 02 source: 93d6387902dc06e4eeca420588f6b5d8a0da5196d7de9797e7867857be81b533, 101,964 bytes.
Revision 02 tests: 3f3af981b709a496a02ee9d7e598c19ec40310bce5e33f85850fe0591a787937, 51,582 bytes.
Full c456 patch: candidate-source02/PRODUCT.patch, SHA 3e9ea943d81bebaabee4ef640b25f1d43cb865d4d854c4069ba1cf9cd2028c96.
Revision 01 → 02 delta: candidate-source02/SUCCESSOR.patch, SHA 0609a52c88d58dbcd3dc2dd3576a16c9316a90af8509bf8eb17e5b0b5b4266a5.

Ten inverse groups reconstruct the complete revision 01 source exactly. Its previous two inverse groups then reconstruct the full c456 original. The complete 47,058-byte revision 01 test prefix, including all 27 original and four earlier new methods, remains unchanged. Four new methods add 12 authored scenarios. The full current file has 35 methods; the whole file was not run.

## Original mechanisms reused

The OpenUI branch accepts one appIntent declaration with an exact positive profile version, bounded valid raw profile/result keys, a contained normalized relative source path, and nonempty UTF-8 text. It rejects widget-only fields and leaves profile/catalog capability resolution and program interpretation to the native host. No renderer, catalog, TSX parser, Snippet adapter, runtime or native contract was changed.

The original retained-source writer now returns its actual destination alongside the same source hashes to its sole caller. The existing authoring and validation receipt paths are named once at that caller and passed to the original native-presentation copier before the later writes. This avoids a second inventory of generated Expo/NativeScript filenames.

For OpenUI files, the copier checks exact lexical overlap with those protected paths, lstat of actual ancestors and the destination, and existing regular-file bytes. Directory, link and non-directory ancestor conflicts are refused; only ENOENT means absence. An already identical regular file is left unchanged. Different existing bytes are refused. The same optional pre-write callback covers the final original NativeScript resource pass when OpenUI is present. Other copier callers retain their default behavior.

Root's remaining review question concerns the lexical comparison to future paths. The unchanged inside() helper uses path.relative; this does not establish filesystem case identity. Existing lstat checks protect existing aliases but are not evidence that future metadata aliases are covered. No native portability clearance is inferred from the GCP tests.

## Actual verification

All revision 02 runs used the original test file and Node --test name selection, unchanged 120-second child deadline, five-second TERM drain and five-second KILL drain. No successor run timed out or sent a signal.

| Directory | Scope | Reported methods | Actual outcome | Duration |
|---|---|---:|---|---:|
| successor02-affected01 | Original ScriptWidget retention; existing OpenUI build/revalidation | 2 | PASS | 11.019 s |
| successor02-generated02 | Four generated-file/directory/ancestor refusal scenarios | 1 | PASS | 13.369 s |
| successor02-preserved03 | Four retained-source/future-receipt refusal scenarios | 1 | PASS | 14.663 s |
| successor02-resources04 | Final resource refusal; three identical/sibling positive scenarios | 2 | PASS | 11.265 s |

The nine refusal scenarios and three positive scenarios are grouped assertions inside four new methods, not 12 reported Node tests. The two affected methods were rerun because the copier/retention call path changed. Earlier schema/profile/path tests were not replayed; their unchanged source bodies and earlier outcomes remain separately attributed to revision 01.

Original baseline: zero PASS / one FAIL, valid OpenUI rejected by the widget-only validator.
Revision 01 candidate01: overall 120-second timeout, five completed PASS plus one cancelled method; still a failed invocation. The two continuation runs each completed one previously unfinished/unstarted method. Seven unique selected methods completed across that predecessor's runs, but that source remains rejected.
Revision 02: six selected reported methods PASS across four natural invocations. This does not establish full-suite or native acceptance.

SUCCESSOR02-POST-PORTABLE-CUSTODY.json verifies all 304 materialized tracked inputs: 302 unchanged, only the two declared source/test paths changed. It also verifies the full patch/reversals, driver hashes, raw logs and both test prefixes. All four exact current PID/PGID pairs were absent in two observations; all new per-run tmp directories were empty. This is known-process evidence, not an all-descendant claim.

The original timed-out fixture candidate01/tmp/hanlin-authoring-vVhCIt remains in place. Its recorded lstat/file inventory is retained, with symlinks not traversed. Temporary directories are deliberately excluded from this immutable packet; no cleanup or physical reclaim is claimed.

## Toolchain and limits

The original fixture used its documented compiler override with actual TypeScript 5.9.3 and Node 24.22.0. This is not acceptance of the declared installed TypeScript 6.0.3/Node 24.5.0 environment. The borrowed compiler's source hash is exact and it was not chmodded, copied or otherwise altered.

The NativeScript package path was exercised with the original synthetic SDK/compiler fixture. Expo was validated through the original declaration branch; an actual Metro Expo build was not run. Native rendering, installed profile/capability resolution, native program limits, Swift, app/device execution and Snippet/TSX support remain NOT_RUN or outside scope. No concurrent-writer/race or universal filesystem-equivalence claim is made.

Source is the sole independent reviewer. Root owns integration/publication. This packet contains no commit, push, shared WCI modification, Mac call or native allocation.
