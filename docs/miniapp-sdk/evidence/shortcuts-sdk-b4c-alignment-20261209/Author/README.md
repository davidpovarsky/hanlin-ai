# Hanlin latest SDK pin alignment

The owned source branch starts at exact publicCI-only child b4f82c2e981882056aa0c1df8a41323673d33480. Only the canonical MiniApps dependency manifest and the PBX produced by the original wire_miniapps_shortcuts function changed. The source revision is now b4c9891f9f941096a31b653615ef2a66c69a4a8d. The sole graph change is the existing remote package object's revision; both full files reverse exactly by restoring the old revision.

The original unchanged test file ran once via /usr/bin/python3 -B Scripts/SDK/tests/test_shortcuts_sdk_host.py -v with a60-second cap. Actual result:8 methods PASS, no failures/errors/skips,0.296 seconds reported by unittest and0.5364231229759753 seconds outer. Raw stdout/stderr, exact pre-run source hashes, actual result and unique-case ledger are retained. No baseline replay or broader test run occurred.

All six generated Swift bindings remain byte-exact. All ten materialized app/package locks and every tracked Package.resolved index entry remain unchanged. Compose and snippets stay excluded under Hanlin's original ownership contract. No Swift compiler, native resolver, Mac operation, new resolved lock, commit or push occurred.

Frozen A2UI04 has one immutable837 input affected by this proposed new source: AI_HLY.xcodeproj/project.pbxproj. No authored14 body changes. The canonical pin manifest and six bindings are outside that vector; its app lock stays exact. Existing A2UI/S3/Q06 archives/controllers are unchanged. Future use requires separate root-reviewed exact source bindings, with original resource limits.

The worktree intentionally remains uncommitted with exactly two modified paths and a clean index. Initial author baseline mode checking wrongly treated Git100644 as physical0644; the actual fresh shared-host checkout mode0664 is recorded before/after, with no chmod. This setup diagnostic is preserved separately from the successful original generator and test results. Evidence copies use0644 and do not backfill physical or historical modes.
