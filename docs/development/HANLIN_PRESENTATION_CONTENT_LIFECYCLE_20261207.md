# Hanlin native presentation content lifecycle — 2026-12-07

Base: fe9941064395ae87d0946dfcf1211b076981f896.
Owner: conv-c301f03200624144b2dfbfffdd80bc58 / root.

## Defect and change

An inactive native inspector may evaluate its content closure. The original presentation modifier built the host chat while closed, allowing its onAppear to load credentials and open model settings over unrelated Lorvex workspace views. The native host acceptance captured that modal even though the AI launcher remained closed.

The original SDK now mounts chat content only for the active or outgoing presentation mode. Outgoing content remains mounted until the native dismissal callback, preserving transition animations and sheet/inspector handoffs. No host conversation, account, renderer or task engine is duplicated or replaced.

## Focused evidence

- The original eleven policy tests plus three lifecycle regressions passed: 14 tests, zero failures.
- The tests use byte-identical original module/test sources in a dependency-free validation package; SHA-256 inputs and commands are recorded in .native-validation/content-lifecycle-c301f032/result.json.
- All three actual iOS presentation source files passed Swift typechecking against installed iPhoneSimulator27.0 SDK at the app's iOS27 deployment target.
- An initial standalone command incorrectly targeted iOS26 and failed on unchanged iOS27 upstream presentationPlacement APIs. The original log is retained separately; no source change was made to hide it.
- Real GSD and Lorvex native host acceptance remains required on the resulting pin. Unit/state results do not substitute for device UI acceptance.

Evidence job: job_964a32fedae2 (policy tests); corrected iOS27 typecheck is recorded alongside it.
