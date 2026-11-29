# NativeScript lifecycle visibility: observation proposal only

## Decision

The retained run establishes an observation gap before Home cleanup. It does not establish a NativeScript scrolling, keyboard-routing, layout, enabled-state, or ActivityKit defect. Prepare completed and its identity was admitted. The actual Start A control then failed the original visibility predicate after six recorded ScrollView swipes; Start A was not tapped.

## Exact insertion point and sequence

Only the original `try reveal(query.element, in: viewports.element, message: "The actual lifecycle control is not visible.")` statement inside `activityLifecycleOperation` would be enclosed in `do/catch`. The existing shared `reveal` implementation, unique-button query, unique-viewport requirement, later tap, operation timestamps, checkpoint, response, and READY/ordinal assertion stay exact.

On that caught error, make at most one call to the existing `capture(mini, label)` before rethrowing the same error. The label binds the original operation ordinal. Start the capture only if the existing original case deadline has not expired; otherwise retain a skipped observation. Add one finite scalar record with operation, ordinal, target identifier, attachment label, request/return intervals and the deadline result. The record must not describe the prior owner PID as freshly observed. The exact same error then reaches the unchanged outer catch and Home/orientation cleanup.

There is no new activation, swipe, tap, keyboard dismissal, geometry query, polling, await, retry, sleep, timeout, or successful-path capture. No request is made to the fixture, renderer or ActivityKit. The proposed Swift sequence is retained separately for review, unapplied and uncompiled.

## Observation truthfulness

The existing capture requests the application's full accessibility description only when its observed state is foreground; otherwise it records the observed state string. It then captures the actual screen PNG. These are sequential observations, not an atomic AX/image snapshot. A newly requested hierarchy can still be unavailable or stale; later review must inspect its actual PID, geometry and capture interval. The original helper's file writes are best effort, so a returned string means only that the call returned a text value, not that every artifact was durably written. Native attachments and actual collected files remain the evidence.

A deadline gate bounds eligibility to request the observation. The synchronous operating-system capture itself is not independently cancellable by this proposal and may consume remaining original case time; the original XCTest allowance remains in force. A stopped or unreturned capture gets no completion claim. The ordinary outer failure record/defer remains responsible for final persistence. No new progress file or acceptance criterion is introduced.

## Preservation and impact

The source change would be confined to one existing helper in AI_HLYUITests/HanlinEntrypointSystemSurfaceUITests.swift at f6394cd095d9b95c0c4014100623c55fc0c4dd95. All 52 test definitions, the two lifecycle test bodies, original 420-second case/deadline, 600-second runner cap, six-swipe loop, button/viewport cardinality checks, enabled/hittable tap guard, UUID check, READY/ordinal response and all later activity-ID/system-view oracles stay unchanged.

The helper is called by the Expo and NativeScript lifecycle pilots for prepare/start/update/end and their List reconciliation helper. The proposed failure observation therefore applies to those two pilots only. Original System10, Shortcuts, Lists, migration, widget State and other UI paths do not call this helper. The shared capture and reveal helpers remain untouched.

This proposal changes no production/fixture/SDK/Host source. A future implemented candidate must receive actual whole-file inverse and all-original-test/helper preservation checks, then root review and the original whole-UI compiler gate. This read-only diagnosis provides no new compiler or native acceptance, and authorizes no rerun.
