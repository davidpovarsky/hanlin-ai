# Original system network information

## Requirement and scope

APPLE04 (Asana1221037366220771, under1221037595047730) requires current public network state as part of system/hardware information. The native request is implemented as an additive extension of the original HanlinAppleSystemService. Existing system information, Notification descriptors, global registration, Host authority, runtime adapters and the original system tool are unchanged in this leaf.

Branch: hanlin/completion-network-information-a88b616f.
Base:72f6b79ba1cbe6ecd94cee9ce04546230e08a473.
Scope: five new contract/service/family-catalog/test/documentation paths.
Actual invocation: ChatGPT subagent /root/apple_personal, conversation conv-a88b616fc8b44157b09563ec9f370992.

## Public contract

Operation ID: system.network_information; family: system.

    let request = try HanlinAppleNetworkInformationRequest.decode(#"{"timeoutSeconds":5}"#)
    let path = try await HanlinAppleSystemService.networkInformation(request)

The request accepts only timeoutSeconds (default 5, finite, greater than 0, at most 30). The JSON envelope is limited to 65536 UTF-8 bytes before Data allocation. Direct Codable decoding also rejects unknown/null/invalid fields. There is no serialized endpoint, interface selection, native path, cache, permission or authority.

HanlinAppleCapabilityCatalog.networkInformation exposes the original descriptor for registration by the existing catalog owner. The original typeScriptDeclarations(for:) emitter generates its public request/response contract. A descriptor does not establish Host availability or grant a capability.

## Native behavior

Each call owns one real NWPathMonitor and a serial callback queue. The service waits for its first actual update. It does not read the monitor's initial currentPath, infer an offline state, or run a connectivity probe.

The immutable result retains the native status, a reason only for unsatisfied paths, cost/constraint flags, IP-family/DNS support, available-interface identity/type/order and separate native usesInterfaceType results. A satisfied path does not prove Internet or server reachability. Interface names are operating-system identifiers, not SSIDs. The result contains no addresses, endpoints, gateways or credentials.

The installed public SDK adds isUltraConstrained and linkQuality in version 26; those optional fields are emitted only when available. Their values are copied, not derived; native unknown is preserved. Other future enum cases map to an explicit unknown value.

The callback API is retained deliberately for one terminal observation with explicit cleanup ordering. It is public and non-deprecated in the installed SDK. A checked Mutex protects continuation installation and terminal selection, following the existing Motion implementation. First value, timeout and caller cancellation converge on one owned serial queue. Cleanup removes the handler and cancels the native monitor before publishing the terminal outcome; an early cancel cannot resume an as-yet-uninstalled waiter ahead of cleanup. The bounded deadline task is cancelled and joined before returning. A late callback cannot change the result. No shared observer, monitor registry, permission engine, connection engine or alternate system service is created.

Invalid requests, cancellation, timeout and unsupported platforms remain errors; none becomes a fabricated network-status result.

## Verification

Only new HanlinAppleNetworkTests are selected against the full original four-module native closure. The new suite covers strict requests, UTF-8 bounds, public native enum mappings, actual NWPath conversion, actual callback cleanup, concurrent separate native calls, cancellation before installation, and first-terminal-outcome races. Explicit terminal-gate tests are distinct from actual network observations. The native converter fixture uses Network.framework's public AsyncSequence, not replacement types.

Native exports include the original descriptor, a real current native observation, separately labelled schema-only availability/reason fixtures, declarations from the existing generator, and strict positive/negative TypeScript examples. Schema validation and the two installed original Expo/NativeScript compilers run on those exact native-emitted artifacts. No JavaScript bridge, Internet probe, full App, permissions UI or physical iOS acceptance is implied.

Frozen source `30ae2640f48ff3aee86cc77f64b22655ebcfd960` passed the following distinct gates on 4 December 2026:

| Gate | Actual result | Evidence |
| --- | --- | --- |
| Original macOS Network suite | 16 methods / 53 executions PASS | `native-run-30ae/NATIVE-RESULT-01.json` |
| Native-emitted JSON schemas | 2 schemas; 7 valid and 18 invalid fixtures PASS | `native-run-30ae/CROSS-RUNTIME-30AE-01.json` |
| Original Expo and NativeScript TypeScript compilers | Both strict checks PASS, including 8 negative assertions; compiler and fixture hashes unchanged | Same cross-runtime receipt |
| Original generic iOS 27 arm64 build-for-testing | 211 source/harness files verified; build PASS; 0 runtime tests | `ios-run-30ae/BFT-RESULT-03.json` |

The native result receipt SHA-256 is `e92da9383ad1e18b20811f2ad3281d1e8e6f74c1a53966d0b8c0809ae4ee930d`.
The cross-runtime receipt SHA-256 is `5b371136c06ab702e5ae9301db3022a42293d7891ec2730d782e51645c3f35e4`.
The iOS result receipt SHA-256 is `22600b51825021e773f1fca75280ebf2eb8b0c0b8de27bc90bf7a9a84c4dd755`.
All paths are relative to the original `hanlin-completion-a88b616f/network-information` evidence directory.

The iOS gate required a narrowly corrected preparation runner. Its first attempt incorrectly treated the original manager's shared dependency depot as an exclusive workspace; a later exact-hash guard caught a transcription error. Both stopped before native spawn, executed zero tests, and remain preserved. The qualified runner follows the unchanged original manager's shared-depot and exclusive-workspace policy. No source, native assertion, compiler or manager was changed. Both completed native phases released their owned locks; no simulator was used.

Old System, Motion, Weather and other service suites were not selected. Central registration, Host/Tool presentation, JavaScript bridge execution, mounted App/UI and physical iOS acceptance remain separate gates. The actual macOS callback observation is not a claim of Internet or service reachability.

## Sources verified on 4 December 2026

Installed iPhoneOS 27 Network.swiftinterface:
SHA256 55e58fc0f709d0c404c6ff60481b4ac1ad3b24c13d2a68543123ac29b5102eb7.
NWPath and NWInterface are Sendable values; NWPathMonitor is Sendable and provides the native callback/start/cancel API and AsyncSequence.

- https://developer.apple.com/documentation/network/nwpathmonitor
- https://developer.apple.com/documentation/network/nwpathmonitor/pathupdatehandler
- https://developer.apple.com/documentation/network/nwpathmonitor/cancel()
- https://developer.apple.com/documentation/network/nwpath
- https://developer.apple.com/documentation/network/nwinterface

Read-only ownership proof: personal-next-hardware/NETWORK-OWNERSHIP-01.json, SHA256 377e8cb842489e0017994d6b0b3f895cea4db491f8e48349a647cee7dbaa2843; 1,588 refs / 1,157 heads, 471 unique source blobs, no competing native implementation, and five paths absent in refs and actual physical worktrees. The preserved stopped FINAL03 Notification edit in the old +System file is excluded.
