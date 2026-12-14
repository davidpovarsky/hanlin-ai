# Explicit Refresh regression through the original UIKit host

## Scope and status

Test-only candidate on original SDK 3ef963d26b718128738a3d13817b4ca29a5dcf74 (including original recovery 13c52f06d3f121182b68a2f67cbfff36fa20ef94). No product implementation, consumer SDK pin, signing or release change. Two methods / three cases. UIKit compilation and runtime are NOT_RUN at source handoff.

The earlier Mac experiment 978325b is preserved separately: the original renderer, state and held commit reached the original .closed failure and rejected the old Save in both cases, then failed the native Refresh AX lookup. Its native pending-generation model case passed. It is 1 PASS / 2 FAIL, not a product or Refresh acceptance. A separate small AppKit control probe also exposed no SwiftUI button AX node despite an existing Aqua session; it does not prove the cause of the SDK fixture failure or the product button's correctness.

## Original host binding

The new test copies withHost and the two AX helper functions byte-exact from OpenUILocalPreviewTests.swift at the base above. That original suite already uses the same hanlin-openui-document-refresh identifier and accessibilityActivate action after its original WK delegate failure boundary. The host requires an actual UIWindowScene from UIApplication.shared.connectedScenes, restores the previous key window, and closes only its own window. No replacement app, manufactured scene or custom runtime is supplied.

The original OpenUIBlock still owns its original coordinator, bundled resources, message store and commit scope. The test captures the actual old state wire and holds either the original emitted state's acceptance or the original commit's real ACK. It does not manufacture a successful ACK. Assertions, the two 10-second observation deadlines and the original commit's 15-second policy remain unchanged. Refresh remains an explicit shipping-button activation; it is not treated as Save.

The historical package lane is identified by docs/composer-capabilities/evidence/sdk-ios-a3aae0b95/lane-plan.json: HanlinPresentationSDK-Package on a dedicated iOS Simulator, with HanlinChatUITests selectors. This identifies an existing package-test route, not current source/host compatibility or permission to copy historical validation-skip flags. Before native entry, bind the actual current package scheme and original test host, the exact source/lock/toolchain, current macro/plugin approval, a fresh resource fit and an isolated owned destination. No protected app release or SDK534 consumer build is needed to validate this component.

## Required observations

1. The original old Save must throw .closed when the document fails during its real held commit. No host persistence or action replay is admitted.
2. Explicit Refresh must mount a genuinely newer renderer generation from the original assets and restore only the state that reached the native owner. Replaying the exact old state wire must not overwrite the new confirmed state.
3. Native unacknowledged input remains visible through failure and load start; only the original new-generation boundary resets it, and old state/tree acknowledgements remain rejected.

Source hashes and exact copied helper bindings are in the adjacent JSON. The failed Mac runs, original GSD WebProcess crash and AppKit control probe remain distinct evidence.

## Native target membership prepared; generator gate still open

The repository already includes HanlinRichDocumentMountedInputTests in AI_HLYTests through Scripts/SDK/update_project.py. The checked-in app project binds that target to the original AI_Hanlin executable with TEST_HOST and BUNDLE_LOADER. This candidate adds only the new canonical recovery test file to the same source phase using two unused stable reference/build IDs; it creates no new target, host, scene, package, implementation or source copy. Every existing project object except that one source-file list is unchanged. Existing host configurations, package products, schemes and signatures are unchanged.

The matching generator addition follows the original mounted-input source-membership code. The checked-in project projection uses the generator's original insert_object/edit_object/replace_list helpers. Full update(package) parity is still required: the original --check on GCP stopped because Swift was unavailable; one original manifest interpretation on Apple stopped at its declared 1 GiB resource budget and produced no JSON. Neither attempt is a generator or native PASS. The failed receipts are preserved separately. Do not launch the app-hosted suite before this source gate, exact native source/host/lock binding, and fresh resource admission.
