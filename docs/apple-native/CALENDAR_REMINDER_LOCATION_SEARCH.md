# Reminder location search correction

## Existing behavior and scope

The original shared `HanlinAppleCalendarService.search(_:)` fetched native
EventKit reminders, omitted `EKReminder.location` from its `HanlinSystemEvent`
projection, and applied a location filter to the reminder title and notes.
A reminder at the requested place could therefore be omitted, while a reminder
at another place could be returned solely because its title or notes mentioned
the requested place.

The existing typed EventKit operation snapshot already places the native
`reminder.location` in the original `HanlinSystemEvent.location` field. This
correction applies that same native field to the original chat/SDK search path.
It introduces no new data model, store, permission path or calendar UI.

The callback now calls an internal synchronous projection/filter helper in the
same original service. Location uses the native location field. Keyword remains
a separate title/notes filter, and date bounds remain the existing
`HanlinCalendarSearchRequest.matchesDate(_:)` behavior. Optional/empty request
normalization and the existing legacy priority-zero-to-nil projection remain
unchanged.

## Ownership and provenance

- Parent scope: Apple Personal/System task `1221037513886596`.
- Base source: `753be1944450c1ff9d0c1e849c98362f82bb4aca`.
- Equivalent public base: `40cac0f4b575b06a987263f3880df643e89365e6`.
- Isolated branch: `hanlin/completion-reminder-location-a88b616f`.
- Fresh 2026-12-04 06:28 UTC scan: 173 registered worktrees, 122 actual checkouts,
  no errors, no competing active file owner. The only older dirty CalendarService
  file was the explicitly stopped FINAL03 checkpoint, which is preserved.
- Original 149001 EventKit/Open delivery tasks `1220914203266726`,
  `1220914203976511` and `1220914427775365` are existing implementations and
  receipts. They are not recreated or marked incomplete by this correction.
- Notification settings already uses Apple's public notification-settings URL.
  That implementation is unchanged.

## Focused regression source

`HanlinAppleReminderLocationSearchTests` uses real in-memory `EKEventStore`,
`EKReminder` and `EKCalendar` objects through the exact helper invoked by the
original asynchronous fetch callback. It does not request authorization or fetch,
save, edit or delete user-store records.

Eight methods define thirteen case executions: native location-only matching and
the original typed DTO fields; title/notes false positives; independent keyword
and location requirements; original title/notes keyword behavior; nil/empty
request normalization; missing native location; case-insensitive substring
matching; and the existing date-bound intersection.

## Validation status

The native regression suite and original App acceptance remain **NOT_RUN** until
the original shared native queue admits and completes their focused run. Source
and diff verification are recorded separately in the evidence directory. Prior
Calendar 35 executed cases are not rerun as part of this new suite, and are not
represented as new passes for this correction. No permission UI, user-store
mutation, physical-device or release acceptance is claimed.

Canonical evidence directory:
`/mnt/development/projects/evidence/hanlin-completion-a88b616f/reminder-location`.
