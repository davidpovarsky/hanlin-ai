# Metadata custody archive: blocked after one ordinary put

The native metadata acceptance remains **PASS: 7 methods / 10 expanded cases** on source `b05f13500f2ffe42e5523ab79457ae8664605041`. This archive receipt does not qualify the OpenUI renderer, lower state suite, Share Extension or Shortcuts.

The exact closed custody container is retained at `/Users/m1/builds/hanlin-openui-metadata-3be487f3/openui-metadata-b05-custody.zip`: 7,853,842 bytes, SHA-256 `bee5113ed1c85cda6461ec12c73ebfee4549b215fb3e0d3d0508c198c20bbf50`, 156 payload files. It contains source, resources, the original focused package, command receipts and the compiled products, with filesystem metadata preserved by the container.

The original encrypted Development Archive helper returned READY at 2026-12-07 21:36:38 UTC. One ordinary `archive-object.py put` was then attempted at 21:39:17 UTC and completed at 21:39:20 UTC with exit 2. The encrypted destination could not resolve its Google Drive root because the provider returned **403 RATE_LIMIT_EXCEEDED**. The helper's unmodified internal retry flags are visible in the raw log; the agent did not launch another put.

The owned archive process group 6183 is confirmed closed. No get, remote checksum verification or restore succeeded, and none is claimed. The local custody ZIP and original build products remain intact. Account configuration, provider quota, authentication and other agents' artifacts were not changed.

The four adjacent raw receipts were read back byte-for-byte from Mac1 and their SHA-256 values verified before publication. The compact test proof previously published in this directory remains unchanged. Its source manifest has 48 entries when the original Package.swift is counted: 44 Swift sources, 3 resources, and 1 original manifest. The native source count is 47, not 48.

Receipt scope: archive custody only. No new native tests were executed for this follow-up.
