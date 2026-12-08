# Read-only projection attempts

These are metadata-reader iterations, separate from the six historical native compatibility attempts. No guest, package, signature, download, full-index scan or binary-payload read was performed by any projection iteration.

- Reader r1 failed before output creation because matching manifest entries by basename encountered both full original vendor patches and later selected excerpts. The precise correction restricts matching to original declared paths (`<name>`, `inputs/<name>`, `patches/<name>`). No patch contents were read. The existing archive is included in the44 represented input names.
- Reader r2 failed before output creation because five closed catalog records omit the optional `providerPriority` field. The correction treats absence as absent (`None`) and still requires equality to the original DB header; it does not choose a provider, rank a package or relax any identity.
- Reader r3 created the projection successfully. The final script equals its retained r3 script. The raw failures, source versions and invocations remain unchanged.

The native R6 success, existing signatures, private payload hashes and all prior native failures are inherited evidence and were not replayed or relabeled.
