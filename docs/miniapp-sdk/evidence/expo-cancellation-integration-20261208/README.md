# Expo action cancellation integration

The existing runtime action channel now uses an exact delivery identity and a bounded completion acknowledgement. A cancelled native invocation remains cancelled; its late response can retire the runtime slot without stopping the same service or completing a newer invocation. Generic next/complete and the legacy no-token failure boundary remain compatible. No queue, session, engine or catalog is duplicated.

Source commit cfeb6c757e50a5b23e320b42e764a44b68465642 is merged onto47e71e4036e9f50c10fe2d1b3365d8d671b91e54. All six source/test/documentation files match the reviewed original cut exactly; independent peers5fe20/3791/4cde are retained in the original Evidence directory. The existing TypeScript test execution remains10 top-level/26 Node outcomes including16 nested cases,23 leaf checks. Its executed TypeScript and Node test bytes are unchanged; no replay or native equivalence is claimed. All12 Swift methods and actual Expo adapter execution remain NOT_RUN.

The first dependent reachability audit correctly failed on the stale Expo adapter source hash. After updating the original SDK authority with the retained TypeScript6.0.2 compiler, both original authority and reachability generation/check commands passed. No gate, assertion or parser changed. The34 exact published evidence paths were added to the existing CI map, with no wildcard and no other field/order change. CI planning and native acceptance remain separate.

The sparse worktree merge omitted tracked physical files. Original Git restored the merged index into this root-owned worktree, preserving the index tree, all source bytes, sparse rules and every foreign worktree. Its diagnostic is retained.
