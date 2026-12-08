# Outer admission03 — signed process identity and evidence retention

Status: SOURCE ONLY; no controller, Swift, resolver, build, test or simulator launched.

Actual outer02 job_78dbd7a9d1df exited1 in0.14s at the isdigit assertion, before native launch. Its inventory helper exited0 in0.0405s, stdout181125bytes SHA9879b8e279036a0d09da780d5bad8601ed09463e960a7f5b57be825dc3b01b1f. The original raw stdout was not saved before the assertion and is not reconstructed.
A separately labelled fresh read-only diagnostic at2026-12-08T02:00:57.687296+00:00 observed PID320/UID-2/PGID320/comm/usr/sbin/distnoted. Integer parsing succeeds; UID-2 is not accepted by str.isdigit. Actual diagnostic helper PID58956 exited0 and its own group returned ESRCH. FRESH-INVENTORY-DIAGNOSIS.json SHA44f8b00a644aa6051a10c517f758a6066232e157a2bd1f1cf9ee7dd6084899d6 retains this distinction.
Mac proof acd50b393f43a5c7414cc45aaeb8527a44da7eb6ad1e81a7315dff78a8409ac8 at02:04:25 confirms all native/controller launch/result paths absent and original ded3 controller unchanged.

This successor changes only:
1. Single-use evidence namespace outer-admission03.
2. Save the actual comm inventory before any field parsing, and save targeted identity detail before parsing it.
3. Normalize PID/UID/PGID through int. Require PID>0 and PGID>=0; UID remains a signed integer.
4. Count UID501 numerically and compare normalized PID/UID/PGID consistently across inventory and targeted details.

The one global comm inventory, <=48 targeted argv/start records, all original3s read helper bounds, >=330 global and UID501 free slots, native controller ded3af704779d5ade43db64270bc8c88aa04d9a85fc399a18235e23bd1cdff41,30s guardian, source61d240,128MiB cap, paired pressure/RAM/disk/swap predicates,14GiB peer +4GiB OS forecast and owned-child cleanup are unchanged.
No foreign process is signalled. Missing selected details never prove peer closure. The original launch/cleanup suffix beginning argv= is byte-identical.
Outer01 and02 failures remain preserved. This proposal requires explicit root admission for one agent01 only. appextensions01 remains separately unadmitted; there is no automatic retry or fallback.
AST validation and a pure integer-parsing example are source checks, not native acceptance.
