# Callback-capable conflicting completion selector

The original App regression now sends its conflicting completion through `session.complete(HanlinValue)`, whose original default enables return to the source app. The prior `perform("miniapps.complete")` route deliberately suppresses that callback. All conflict, persisted-byte and callback-failure assertions are retained.

Only the whole original Swift source syntax was parsed on Xcode 27.0. The App regression remains **NOT_RUN**. Original c3ebfdf package RED/GREEN and syntax receipts remain immutable and refer to their recorded bytes; no package tests were repeated.
