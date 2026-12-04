# Original Studio resource build diagnostics

The immutable native component build on source 466faba failed before tests because “New folder” and “New Folder” generated the same Swift localization symbol. Commit fa408d4 changes only the default folder name's source lookup and catalog key to “Default folder name”; all 158 display translation objects, the real folder/action behavior, and all test bodies remain unchanged.

The corrected build advanced through that table, then failed on the original Shared Items keys “Remove from Shared Items” and “Remove from Shared Items?” in Localizable.xcstrings. That table and callsite belong to root FINAL05. No symbol generation was disabled, original dependency replaced, assertion weakened, App build restarted, or SDK producer dispatched.

A separate bounded diagnostic ran the actual Apple xcstringstool generate-symbols for all 33 original HanlinLocalization tables: 32 passed, and only Localizable.xcstrings failed. The corrected MiniAppsStudio table passed. This does not establish App compilation or execution of the prepared three test functions / 13 argument cases; those cases remain NOT_RUN in these two attempts.

RAW.json.gz.base64 contains 179 exact members. Decode base64, gunzip, and read members[].dataBase64; verify each row against RAW-MANIFEST.json. Both complete command/log/result records, all 350 before/after input rows per attempt, original source/helper/test bodies, all seven original localization Swift sources and all 33 tables, and all diagnostic outputs are included. The full reproducible 346-file Git archives remain at the recorded original Mac1 paths; their archive and individual Git blob/SHA256 identities are recorded instead of duplicating their binary image resources in this commit. GCP independently verified all 692 original Git file rows, every RAW member, and unchanged input manifests.

The original SDK source 3aeb0fd6fbe13fe101665626a38efb8191318c16 does not contain MiniAppsStudio.xcstrings. Its separately reported UI failure remains unclassified here until its original operator supplies the log.
