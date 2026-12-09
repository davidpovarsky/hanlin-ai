# MediaReplay pending TaskWorkspace retirement

The fixture now rejects only its current uncommitted TaskWorkspace operation when the user hides or disables the workspace, or when the outer fixture disappears. It reuses the existing operation ID and reject(CancellationError()) path. The result owner, mode, snapshot and canonical SDK/Kit are unchanged. An acknowledged commit clears pending before resuming success, so later retirement preserves that success.

The two new mounted UI methods cover pending Hide/remount and pending Disable/re-enable. All 16 original method bodies and assertions remain byte-exact. The original producer's WORKSPACE_CASES tuple adds only the same two names, preserving the original 12 media + 4 workspace order and every producer function. Its exact membership guard now describes 12 + 6 = 18 authored methods.

All 18 native UI methods are NOT_RUN. The original producer is also NOT_RUN at this commit. Root separately authorized a possible no-output portable plan only after exact input materialization and allocation admission; no such outcome is claimed here. Outer departure, compact viewport behavior, and delivery of an independently captured stale callback remain unqualified.

This compact publication retains the current patch, whole-file inverses, fixture policy, test ledger, current/prior peer and integration hold, Root acceptance, and raw authoring diagnostics. It references the unchanged full author cohorts by their exact manifests rather than duplicating them:
- Prior two-file cohort: H/presentation-media-taskworkspace-pending-source01/immutable01, manifest5ea8dc5d.
- Current three-file addendum: H/presentation-media-taskworkspace-pending-source01/producer-addendum02/immutable02, manifest3cbb7c05.
- H is /mnt/development/projects/evidence/hanlin-fullhost-response-native-3be487f3.

The producer-membership hold is resolved in source by the 140-byte tuple addition and peer1aab882d. Native acceptance remains separate. The threaded-lstat verification refusal and the first freeze's access-time comparison failure remain preserved; neither was a product/producer test failure. Current source uses physical mode0664 and normal Git mode100644.

Base is exact0ea778e8f98f528e87e0bb901826d1c5b2a3a496. Publication is local only; Root owns integration and public refs. CI manual-validation routing is a separate source task and is not changed by this commit.
