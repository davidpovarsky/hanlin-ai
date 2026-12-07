# Metadata custody attempt 02

This is evidence-only. The previously accepted metadata gate remains **7 methods / 10 expanded cases PASS** on source b05f13500f2ffe42e5523ab79457ae8664605041. No native tests or product builds were rerun for this custody operation.

## Observed result

One authorized attempt used the existing encrypted Development Archive helper after a different owner's successful provider recovery and transfer-window handoff. The exact retained 7,853,842-byte ZIP (SHA-256 bee5113ed1c85cda6461ec12c73ebfee4549b215fb3e0d3d0508c198c20bbf50) was uploaded once at 2026-12-07 22:35:43–22:35:53 UTC. The helper returned VERIFIED_OFFLOAD_OK, exit 0. A fresh download at 22:36:34–22:36:38 UTC returned VERIFIED_RESTORE_OK, exit 0, with identical bytes and hash. Process groups 51407 and 51551 were observed absent after their completion.

The downloaded ZIP was extracted once with the original macOS ditto metadata options. All 156 manifest payload files matched their original bytes, SHA-256, modes and symlink fields. The complete restored file set matched. Across all 206 tree entries, mode, UID/GID, flags, symlink target, extended attributes and ACL fields matched. The restored original XCTest executable matched SHA-256 869cb0a9fb2cc58b4ca8405722785eeed674ed3db670c4506e3afaeaae430297, and codesign --verify --strict of its existing bundle exited 0.

**Full metadata fidelity is false:** creation/subsecond timestamps differed for all 206 entries, and some directory/root modification timestamps differed at whole-second resolution after extraction. Those differences remain in the raw comparison. They were not rounded, rewritten or excluded from the full-fidelity result. Source artifacts and both earlier failure receipts remain retained.

## Evidence and limits

The compact proof contains 13 hash-verified raw payloads plus its manifest, including put/get logs, the full 206-entry metadata comparison, payload verification and custody inventory. Its SHA-256 is 1d6164c8a7da1b24aeacdc7444e5df9521918be171b0bdc356b64fb431416802 (27,887 bytes). The full archive remains at the original encrypted destination recorded in PUT_RESULT.json.

The first metadata observer could not call os.listxattr under the installed Xcode Python 3.9. That failure is retained. Reading the same restored tree with the installed xattr and ls tools completed the supported-field comparison; neither download nor extraction was repeated.

Attempt 01's 403 RATE_LIMIT_EXCEEDED and its local custody ZIP are preserved in the preceding archive evidence. Attempt 02 does not imply provider-wide reliability, timestamp fidelity, a new native result, or OpenUI Share acceptance. The 37 upper and 10 lower-state component cases remain NOT_RUN. No further archive retry or cleanup is requested.
