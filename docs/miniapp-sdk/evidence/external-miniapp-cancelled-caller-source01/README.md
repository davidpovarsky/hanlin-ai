# Current bound MiniApp caller cancellation

This source-only cut adds a cancellation admission check to the original HanlinExternalMiniAppSession. It is based on ac1f71d3f0941c2b833245877288389b8966695d and changes exactly two existing paths.

The product delta is one 37-byte line, after the complete original generation and exact request-ID validation in requireCurrentLoad. A pre-cancelled bound caller throws CancellationError before callback work. The nil-origin direct/UI routes, durable terminal rules, runtime delegation and committed source-open acknowledgment remain unchanged. No post-commit check is added.

The existing CrossAppInvocationTests class gains one method with seven authored variants: six operation names and native completion. Each uses the original real mailbox fixture, a current bound callback tuple, and a MainActor child cancelled before its first callback. It checks no attachment, pending-request, receipt or source-open mutation and then exercises a legitimate same-generation retry. All 19 old methods and helpers are byte-exact; both whole-file inverse records recover the fixed originals.

## Evidence and execution limits

SOURCE-CHECKS.json describes static byte/source inspection, not a compiler or runtime result. SOURCE-READSET.json links fixed original Git objects without duplicating source trees. CONTRACT.json and TEST-PLAN.json retain the supported behavior and the native gates. The canonical ownership claim is Asana comment 1221384681743836 on task 1220374076182161.

All 20 candidate XCTest methods are NOT_RUN. The new method contains seven loop variants; it is not seven separately executed XCTest methods. Existing HanlinMiniApps scheme/target registration is authentic, but the paired workflow's explicit selection does not automatically run the new method. No Linux/stripped module is claimed to qualify UIKit/app-hosted or physical iPad behavior.

No product execution, compiler, test, generator, GCP/Mac/SSH action, controller, new engine, Git ref/commit/branch mutation, or prepared Apple input change occurred. Root owns integration and any later native admission. These objects are unreferenced Git blobs until Root anchors them; the proposed evidence prefix is docs/miniapp-sdk/evidence/external-miniapp-cancelled-caller-source01.
