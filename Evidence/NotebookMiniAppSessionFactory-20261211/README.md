# Original MiniApp presentation-session factory

Status: source proposal. Ten focused native cases are **NOT_RUN**. Producer cross-review and original Apple execution remain required before product integration. This branch is not a release or a full MiniApps acceptance claim.

## Problem and change

External MiniApp scenes previously constructed a new unconfigured `HanlinScriptingPlatform`. Those instances owned another store actor and could register or drain the global foreground continuation, while an ordinary connected provider could share presentation state. The original platform now creates a presentation session from its configured composition owner. Existing provider and external-session construction use that factory.

The composition owner retains the original `HanlinAtomicScriptStore`, published observable installed catalog, current application services, extension-store recovery, notification ingress, durable executor, and foreground continuation. Explicit queue and publication operations route through that owner. A child catalog restore reads the original store without binding global grants, persisting notification events, publishing extensions, or draining pending actions. Current owner service replacement or revocation remains visible to the child.

Each presentation retains its own activity, import state, controllers, runtime sessions, callback bindings, and launch admission. No new runtime, storage implementation, queue, executor, or provider bridge is added. NativeScript, Expo, JavaScriptCore, and compiled Swift presentation continue through their original launch paths.

Store-operation accounting, product-transfer activity, and the original native fresh-process boundary are shared with the owner. A weak child registry applies the complete original local transfer-idle predicate to every live presentation, including preview-ready imports after their asynchronous work ends. The original global entrypoint, pending-disposal, and JavaScriptCore storage checkpoint checks remain in place.

Existing disable, uninstall, and rollback operations invoke the original dismissal for the owner and each live child displaying the same installed package, before the same single original store mutation. Other package IDs are excluded. Install/update had no original dismissal site and retains its existing behavior; launch-local cleanup and cancellation/generation barriers are unchanged.

## Focused original acceptance

`ORIGINAL-TEN-CASE-SELECTION.json` names all ten exact Swift Testing selectors in the existing `AI_HLYTests/HanlinScriptingPlatformCompositionTests` suite. Use the original `AI_HLY` Debug scheme and `AI_Hanlin.app` test host with its existing `HANLIN_UNIT_TEST_HOST=1` environment. Build the changed source through the normal original managed Apple path, then execute the ten selected cases with the same qualified products.

The cases cover configured services and revocation, owner-only publication, exact store identity and balanced operations, real preview lifetime and weak release, shared catalog observation and actual install/disable/enable mutations, durable foreground queue ownership, actual pending notification persistence and expiry receipts, preservation of the original foreground continuation, independent callback/admission state, and two live original Expo presentations closing after package disable.

The import and runtime cases require `HostServicesProbe.bundle/ExpoSwiftUIProbeA.hanlinExpo` from the original `Scripts/Expo/build-probe.mjs` Metro preparation. Reuse an original artifact only with input/hash proof. Missing fixture bytes fail the existing required-resource assertion; there is no substitute program. The native teardown case requires distinct original runtime/controller instances and actual Hermes `hostServicesEcho` replies before disable, then original runtime shutdown and late-action rejection. It preserves the existing 60-second reply bound and has a 240-second test limit.

No Swift compiler is available on the development host. Source review and `git diff --check` are the completed checks; no compilation or native pass is inferred. Actual other-package live-runtime independence, the separate original CrossApp callback suite, mounted MiniApps, and full product acceptance remain separate requirements.

## Source and recovery

The base is `047b54c15cda38ba85f1850792b3b1f1a624468b`. `SOURCE-MANIFEST.json` binds the three production files and one test file. The current `c67f58355e63eb28428c6443ee2bb1e2a116081c` cancellation guard and existing CrossApp tests remain intact. Package pins, project/scheme definitions, original paired acceptance plans, and producer worktrees are unchanged.

Root and independent source-review receipts record their conditions. Historical drafts and their superseding findings are preserved under the owned development evidence path recorded in the manifest. No Mac resource reservation, product merge, or release authority accompanies this proposal.
