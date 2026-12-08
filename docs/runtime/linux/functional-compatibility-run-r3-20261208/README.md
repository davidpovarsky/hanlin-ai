# Ordinary compatibility r3 — original query field-scope failure retained

The authorized r3 operation ran once,18:25:37.636–18:26:11.777UTC. The consumer built successfully in22.031s, the original0804 native runtime booted with JIT disabled, all exact help commands passed, and original apk update plus the frozen signed-index identity gate passed.

Original apk query --world returned1 after1.539s, with20,559 bytes of JSON stdout and empty stderr. The JSON contains56 records:16 installed rows have status, while40 new rows omit it. The wrapper correctly rejected this non-help nonzero result. Strict add simulation, payload download, installation and seven-tool fixtures did not run. No retry occurred.

Exact original apk_query.h defines status as an installed-only field. Original query.c returns1 when a requested installed-only field applies to a non-installed package, then propagates that serializer status while completing the JSON array. Our discovery requested status for both installed and new packages. This diagnoses a harness field-scope assumption; it does not make the failed query an admitted solution, establish package incompatibility, or authorize relaxing non-help exit checks. Numeric zero omission was already supported and requires no unrelated fix.

The runtime exited normally with1; the watchdog recorded no resource-stop reason and closed its sampling thread. The final read-only process snapshot confirms all15 distinct observed PIDs absent;68 denotes repeated identity observations. A separate post-failure original-input verification matches proof14be98be. The historical success-path inputs-after receipt remains absent.

The private ZIP preserves the actual binary, frozen source, raw query and all command/admission/resource receipts, captured signed-index bytes, and exact source diagnosis. Public Git includes text/source/metadata only. Prior r1 and r2 failures remain immutable. No external archive write occurred; root owns that lane. Any narrow successor requires its own source review and root execution authorization.
