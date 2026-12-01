# AlarmKit shared native service

## Delivered source

The native implementation is HanlinAppleAlarmService in HanlinScriptDeviceServices. The original Widget runtime retains owner IDs, grants, indexes and durable mutation receipts while delegating every AlarmKit call to this service. Alarm-specific count, duration and date-horizon caps have been removed. The AppIntent adapter and host broker are integrated by the main workstream.

The capability catalog contains eleven exact operation contracts: authorization status/request, list/get, fixed or weekly schedule, countdown timer, pause/resume/stop/cancel and snooze. Source exposure and native verification remain separate facts. New native tests have been written; compilation, simulator tests and device execution must be recorded against the integrated commit by the Mac build owner.

## Wire and SDK contract

The existing apple.invoke command uses operation IDs under alarms. and passes family parameters into HanlinAlarmOperationRequest. Scheduling requires a stable UUID and refuses to replace an existing alarm silently. A caller can explicitly cancel and schedule again; this two-step edit is not atomic.

A fixed schedule uses {kind: "fixed", fixedDate: "<zoned RFC3339 timestamp>"}. A relative schedule uses {kind: "relative", hour: 7, minute: 30, weekdays: ["monday"]}. Empty or omitted weekdays mean a single next occurrence; a nonempty unique array repeats weekly in the device’s civil time zone.

Positive finite duration values map directly to native countdown durations. No alarm-count, duration or future-date ceiling is invented. Native maximumLimitReached, authorization failures and state-transition errors remain authoritative.

Native list/get results contain ID, state, schedule and countdown durations. AlarmKit does not return submitted title or UI metadata in its Alarm query. Those belong in the existing host/widget receipt history; this service creates no parallel history store.

Mutation receipts use HanlinAppleMutationReceipt with acceptedBySystem. This acknowledges a successful native API return, not visible alert delivery. Readback failure after a successful write produces a verification warning. The UUID must be reconciled before retrying a failed or cancelled asynchronous schedule.

## System presentation

HanlinAppleAlarmMetadata is a public AlarmMetadata type with title and localeIdentifier. The existing host Widget Extension must include ActivityConfiguration<AlarmAttributes<HanlinAppleAlarmMetadata>> for countdown presentation. Apple explicitly requires the matching widget; otherwise countdown alarms can be dismissed or fail to alert.

The UI workstream integrates that configuration into the original Widget SDK and bundles. The service constructs native alert/countdown/paused presentations with Hebrew or English defaults and caller-defined titles/tint. It uses the current public alert initializer, not the obsolete stopButton property. Native snooze is a post-alert countdown. Custom secondary AppIntents are not claimed without a real host action.

Custom sound filenames follow ActivityKit’s app-bundle or Library/Sounds contract. This service does not claim access to system Clock alarms or fabricate a Clock deep link.

## Verification required

Focused tests cover malformed/null payloads, exact operation fields, no arbitrary duration/date caps, absolute versus civil schedules, native weekday/schedule conversion, and cancellation/invalid input before manager access or permission prompts. They do not assert that an alarm rang.

The release gate must exercise authorization allowed/denied, fixed and recurring alarms, short/long countdowns, pause/resume/stop/snooze/cancel, concurrent same-ID writes, process/background changes, and actual lock-screen/Dynamic Island UI. The host must provide NSAlarmKitUsageDescription and its matching widget.

The shared legacy Widget mutation ledger’s existing 128-entry/64 KiB format and 2.5-second acknowledgment box are not changed in this Alarm adapter consolidation. These affect several legacy services and need a coordinated shared-runtime change. The unified typed API does not inherit those limits.

## Official references

- [AlarmManager](https://developer.apple.com/documentation/alarmkit/alarmmanager)
- [Official AlarmKit sample](https://developer.apple.com/documentation/alarmkit/scheduling-an-alarm-with-alarmkit)
- [AlarmPresentation](https://developer.apple.com/documentation/alarmkit/alarmpresentation)
- [AlertSound.named](https://developer.apple.com/documentation/activitykit/alertconfiguration/alertsound/named(_:))

The installed iPhoneOS27.0 AlarmKit Swift interface was inspected on the authorized Scaleway Mac before implementation. Builds remain centralized there.
