# Lower19 packaging02 source correction

Status: source review accepted by the independent Source reviewer; no native phase, staging, code signing, simulator or test run is represented by this packet.

Packaging01 actually failed with Xcode exit 65 because the original resource copier confined output to xcode-derived; the new signed output directory was correctly rejected. The complete failure proof remains in commit 2b30389. The successor changes only that helper's single allowed output parent inside a separate fixture. Its assertion remains intact.

The complete fixture has 175 unchanged payloads relative to the reviewed packaging02 proposal, including all 159 original source rows at 7e906. This evidence packet carries their exact manifests, the only changed helper, original YAML/resource map, and Git source provenance. The complete source fixture remains at the absolute proposal path recorded in PLAN; no production source is replaced or sliced.

Independent review found a further controller gap: project existence did not establish that build consumed the exact successful generation output. The successor reuses the original reviewed Share generation-to-build fences. Generation is separately authorized and requires absent output. Its receipt records the exact three original project files with mode/size/SHA and actual owner/source/run/closure. Build requires an explicitly accepted actual receipt SHA, run UUID and matching inventory, then checks the same files before and after the build. No future receipt or output hash is fabricated.

Both phase flags are false. The original 30s XcodeGen and 180s build commands, jobs 2, arm64/signing flags, independent guardian, observer, source/cache/resource predicates and all five helpers are unchanged. A final bounded original resource sample is retained before strict scope acceptance.

Six focused source guard methods passed using actual guard AST functions, three retained original generated project files, and explicitly synthetic unit receipt fixtures in temporary GCP directories. These tests demonstrate rejection of changed PBX, extra/link files, replaced receipts and invalid run/closure outcomes. They do not execute a controller, Apple tool, simulator or any of the 19 original Swift cases. The 16 observer/classifier cases were not replayed. The first source-check connector 32603 and absent-output reconciliation remain recorded.

The previous finding receipt 20c09 and independent successor review f80f216e are preserved exactly. Actual XcodeGen intake, signed product/resource verification, new xctestrun and hosted XCTest support, and a separate owned app/CoreSimulator lifecycle gate remain open. The 19 original runtime cases remain NOT_RUN.

Publication setup: an initial code-mode string-literal syntax error occurred before any tool dispatch or mutation. The corrected materialization starts only after the original clean HEAD and absent output prefix are asserted.
