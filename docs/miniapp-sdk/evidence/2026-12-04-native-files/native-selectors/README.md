# Original native Host files regression selectors

Five tests were added to the existing serialized `HanlinUnifiedHostServicesTests` suite. Every original test body is retained byte-for-byte; only an explicit Foundation import and the following tests/helpers are added.

| Original hosted selector | Actual behavior required |
| --- | --- |
| `nativeFileWireRoundTripsAcrossExpoWithoutAnExtraGrantGate` | Real NS callback adapter and Expo adapter share the same original broker. Test all four areas, missing vs empty data, every byte value, actual on-disk location, list and delete. Empty declared capabilities retain the owner's existing all/direct-access policy. |
| `nativeFileWireKeepsInstalledIdentityAcrossConcurrentProviders` | Concurrent providers share an app ID but have distinct installed package IDs. Forged identity/scope fields in JSON cannot redirect writes. Each real store returns its own bytes. |
| `nativeFileWireRejectsInvalidPayloadWithoutChangingStoredBytes` | Traversal, an absolute path within the test's owned namespace, an empty path, invalid area/base64, a missing field and malformed JSON fail; prior bytes remain intact. |
| `invalidatedNativeFileSessionRejectsNewWorkWithoutWriting` | The real NS session invalidation rejects a new file operation and the actual broker observes no file. |
| `cancelledSharedFileWireDoesNotPublishBytes` | An actually cancelled Swift task enters the real broker and throws CancellationError before publishing bytes. |

These use real source adapters, broker, file service and unique package namespaces. The callback-to-async wrapper only awaits the original adapter result; it does not substitute a provider, store, authority or engine. Cleanup is restricted to fresh UUID package roots proven absent before the test. A one-minute test limit bounds missing callback failures. The tests exercise native Host APIs; even a future pass does not imply a NativeScript JavaScript VM or an installed MiniApp ran.

## Status and original gate

The tests are authored **NOT_RUN**: no native parse, typecheck, compilation or execution is claimed here. This Linux source environment has no Swift compiler. The actual full App lane remains owned by FINAL04/PRO03. Its existing Hermes build issue must not be hidden by replacing the broker/context/Apple/runtime dependencies with stubs. The existing Platform-only component graph does not contain a validated whole App broker/adapter closure.

A whole-file Apple syntax check is a useful distinct gate when coordinated, and the exact hosted selectors should run against the real affected App product once available. No alternate full App/native build, SDK producer or frozen source change was started for these tests.
