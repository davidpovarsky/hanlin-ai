# Real system Share UI acceptance — 7 December 2026

## Proven result

Three real iOS system Share checks passed against the original Hanlin source at `eb540223bd32aa56838462f04043d565c819df49`. The actual system activity controller opened the original MiniApp Share extension, the original Expo native renderer processed interaction, and the original durable invocation receipt governed result retrieval.

| Gate | Observed result | Exact evidence |
| --- | --- | --- |
| Confirm interactive output | PASS: Count 0 → 1 → 2, Done became available only after an acknowledged result; actual host callback completed=true; exact-ID Get returned count=2 and the next host calculation produced 20 | execution01, 1 test, 30.888 s; UUID C75C29CB-54E8-4303-85BB-EB0A25329F63 |
| Cancel after interaction | PASS: actual native Cancel after Count 1; original receipt/native state cancelled; receipt observed before activity chooser dismissal; Get throws CancellationError | execution02, 28.819 s; UUID 6BC45DA8-947A-4195-8FFC-11A0C951DDEC |
| Ordinary JSON | PASS: original Share Inbox UI and Done; no invocation; exact 45 input bytes preserved with original filename and SHA256 | execution02, 52.615 s; batch 589EC9F7-3104-43AE-BDC9-E46B3923FA6C |

The simulator was the owned device `1BD85C21-37D8-42FB-85A8-369C6D01FE63`, iOS 27.2 build 24B8117. Xcode 27.2 / Swift 6.4.2 compiled the real source closure. All 534 Hanlin source/resource/test manifest entries match the original native 104 source cut; 153 production Swift files belong to the fresh modular targets. This report does not apply prior test counts to another candidate.

## System result forwarding and exact identity

The confirmation callback had actual activity type `com.itorah.shortcuts.kit.actionslab.hanlinshare`, `completed=true`, and **returnedItemCount=0**. The original extension called the supported `completeRequest(returningItems:)` path. This observed system host did not deliver those items to its activity completion handler.

The fixture consequently called the actual original `HanlinGetInvocationResultIntent.perform()` with the exact invocation UUID. It obtained `MiniApp Result.json`:

```json
{"count":2,"inputText":"שלום from system Share","invocationID":"C75C29CB-54E8-4303-85BB-EB0A25329F63","seed":41}
```

The next host step used the returned count to calculate 20. The Get call was an **in-process invocation of the original intent in the test host**. It is not evidence of a complete Apple Shortcuts workflow or out-of-process AppIntentsTesting dispatch.

The successful receipt SHA256 is `9fbb24a7cf72d65d43a352c986eb03039f739d69caea0fb9f7de09ba05b6cb8f`. Raw host output and original receipt/native presentation bytes are retained in the evidence.

## Cancellation order

Apple's Share extension cancellation returned to the system activity chooser. The test separately dismissed the observed `PopoverDismissRegion` to finish the activity. These are distinct events.

For UUID `6BC45DA8-947A-4195-8FFC-11A0C951DDEC`, a qualification-only observer read the **original** terminal receipt 2.378 seconds before the host callback. It created no replacement receipt or result store. The original receipt bytes before and after the callback are identical: SHA256 `bf8e6244480c0fdb3bdf31cc9d0eed3c2fabc1304f33e2646d0df0e9bbd88cef`. Native presentation state also has `terminal=cancelled`. Get could not expose the unconfirmed Count 1 as success.

## Ordinary Share preservation

The system shared 45 bytes named `ordinary-8F655432-1977-4B25-9BBF-C2A1626287FB.json`. The original committed Share Inbox batch and a later direct read of its owned file both retain SHA256 `366b7148df1d50de70b1942c5dee11f83920974695cb68c6c9bda8f7ccb7da4a`:

```json
{"note":"ordinary JSON preserved","count":73}
```

No invocation receipt was created for this ordinary item. Subsequent MiniApp qualification did not replace its retained bytes.

## Fixture scope and attribution

The host derives from the original iTorahShortcutsKit ActionsLab at `4d47d0b76e799155680adabc4b7d537f32ddcaeb`, using the original installer, XcodeGen project structure and SDK products. ActionsLab did not previously include a UIActivityViewController launcher; the thin launcher and UI tests are explicitly nonshipping qualification code. The extension principal wrapper subclasses the original HanlinMiniAppShareViewController and supplies only host configuration.

An initial fixture embedded both the original SDK ComposeShare and Hanlin Share. iOS grouped them under ActionsLab and sometimes selected iTorah Compose. Those diagnostic failures remain preserved. The successful, separately named variant embeds only the original Hanlin Share services extension; ComposeShare source and target were retained unchanged. SDK ComposeAction and Spotlight remain embedded. No production selection mechanism was changed to make the fixture pass.

An existing accessibility issue made the parent native-presentation identifier propagate to the Choose value child. The baseline UI test used the observed unique button label and kept state/output assertions. The separate original accessibility fix still requires its own later candidate hierarchy check.

Execution01's 429 candidate files are preserved under `execution01/FrozenProducts`; all hashes match. Execution02 has a separate candidate manifest after adding the read-only receipt observer. Each run verifies its candidate bytes were unchanged during testing.

## Actual Apple Shortcuts boundaries

The real com.apple.shortcuts application was launched. The actual editor's search displayed the original **Prepare MiniApp Share** action. The system metadata contains the original AppIntent packages. The live shortcut editor discovery result is preserved in the mixed fixture execution03.

The actual Shortcuts Share → interactive MiniApp → exact Get → next action chain, a foreground-state assertion with Shortcuts as host, an actual interactive Snippet, physical iPhone/iPad checks and release signing are **NOT_RUN in this report**.

## Separate terminal-race investigation

A later, separate deterministic system-context fixture reproduced a real baseline defect: an original succeeded receipt existed before late cancellation, yet the host callback completed=false. Root's base-controller fix 7ef4ae52 is being qualified independently.

The same probe found another original executor defect: a real NSCocoaErrorDomain 512 from native cancellation persistence was lost when task-group cancellation won the race, leaving a cancelled receipt. The original handler-result actor retained only successful outcomes. Root owns the narrow executor repair. These failures remain open here; the three normal UI gates above are not a claim that every lifecycle scenario passes.

## Durable evidence

- `acceptance.json`: exact run results, host records, before/after receipt checks, retained input and verified archive receipts.
- `proof-compact.tar.gz`: 388,479 bytes, SHA256 `921a8faffa635c3f8fb90d758b14e5a34e563561a27d4421713476eed01c545f`; contains source fixture, recipes, candidate/source manifests, complete text logs and result summaries.
- Full .xcresults and their attachments, including preserved diagnostic failures, are in the existing encrypted Development Archive:
  `dev_archive_crypt:evidence/iTorahShortcutsKit/conv-3be487f3-system-share/system-share-normal-proof-preserved.tar.gz`.
- Full archive: 172,316,708 bytes, SHA256 `367abe87a321b3727dc32d454bd1e327b87f52faa966b3509a09eb784a85c8ae`. The original archive helper returned VERIFIED_OFFLOAD_OK and VERIFIED_RESTORE_OK.
- The pax archive preserves ACLs/xattrs. Restore to a fresh owned directory verified 5,290 filesystem nodes, byte hashes, modes, ownership, timestamps and the xattr inventory with zero mismatches. Local originals were retained.

No shipping Hanlin build, merge, distribution or physical-device acceptance is claimed by this evidence commit.
