# Legacy reminder write location correction

## Problem and original execution path

The original `write(_ HanlinCalendarWriteRequest)` reminder path accepted
`request.location`, but did not pass it into its native reminder save and did
not include location in the returned `HanlinSystemEvent`. The separate typed
CalendarOperations create/update implementation already supported native
location and is unchanged.

This successor to the location-search correction passes the explicit legacy
request location into the same native record before its original store save.
The returned receipt reads location from the actual native reminder returned
after that save, rather than echoing a possibly different request value.

## Preserved API and native engine

The existing public `saveReminder` declaration, argument order, defaults and
`String` return type remain unchanged for current SDK callers. That method and
the legacy writer delegate to one private `saveReminderRecord` implementation
containing the original validation, authorization, exact record/list lookup and
single `store.save(reminder, commit: true)` call.

An internal native field-configuration helper retains the previous assignments
and adds the supplied location. A nil location leaves an existing native record's
location untouched, preserving the old SDK update semantics. Explicit empty and
Unicode values are passed to the native property. The original legacy receipt
fields remain unchanged except for the previously missing native location.

No separate EventKit store, permission flow, public API model, typed CRUD
implementation or Calendar UI is introduced.

## Focused native regression source

Five methods define seven cases using real in-memory `EKEventStore` and
`EKReminder` objects. They check explicit location values (ordinary, empty and
Hebrew), native field/receipt projection, nil-location preservation for existing
SDK update behavior, native-record versus input-echo receipts, omitted location,
and preservation of the original date, note, priority and alarm assignments.

These cases exercise native pre-save configuration and receipt projection.
They do not request authorization, fetch user records, save to a store or remove
records. They are not a claim of live store-write or original App acceptance.

## Ownership, base and status

- Apple Personal/System task: `1221037513886596`.
- Base source: `b5d19d20fc2047b195be0fd4f03acc3750f0562b`.
- Equivalent public base: `e94f4f92af6e366a2c2952e11fc903caa29a33a6`.
- Branch: `hanlin/completion-reminder-write-a88b616f`.
- 2026-12-04 06:45 UTC ownership scan: 179 registered worktrees,
  128 checked checkouts, no errors, no competing active scoped owner/process.
  The explicitly stopped FINAL03 dirty checkpoint remains preserved.
- Original Calendar35 cases are not rerun for this scope.
- Native regression and original App gates remain **NOT_RUN** pending the
  original shared native queue. Source, native, App and release statuses are
  recorded separately. No additional native build is dispatched by staging.

Evidence:
`/mnt/development/projects/evidence/hanlin-completion-a88b616f/reminder-write`.
