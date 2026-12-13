# Original Share Inbox preparation lifetime intake

This change consumes the existing Core M8 implementation, published at `7db56795b8c89a4407303bf1cd3084e1e094c55d`, on the current PR76 parent `632e3d079014489c51518fee56d28adb51ced342`.

Only `ChavrusaShareInboxView.swift` changes. It retains package preparation in the existing View, requests cancellation when the View disappears, admits only one package preparation before scheduling, and keeps cleanup owned by the task. The existing Inbox/coordinator remains the producer and cleanup owner. Ordinary sharing, the positive selection delivery, sheet dismissal, reviewed markers and receipt operations remain unchanged.

`ORIGINAL-COMPONENT.json` preserves the full original publication/source/semantic-review custody. `PEER.json` is the independent current receiving review. `ROOT.json` verifies the original three patch hunks, exact forward/reverse bytes, twelve complete original tree bodies and the current receiving composition. Existing Snippet and Audit source/evidence are preserved.

Validation is SOURCE_ONLY. Swift compilation, mounted UI, Shortcuts and physical-device execution remain NOT_RUN for this component. Cancellation is cooperative; post-delivery races and physical termination are not established. No Main or release adoption is claimed.
