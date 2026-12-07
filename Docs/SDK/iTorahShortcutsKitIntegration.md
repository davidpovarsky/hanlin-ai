# iTorahShortcutsKit in the MiniApps host

The MiniApps executable opts into the original independent iTorahShortcutsKit and
iTorahShortcutsActions products. The dependency is pinned in
`Scripts/SDK/miniapps_shortcuts.json` and wired by the original
`Scripts/SDK/update_project.py`. It is not added to HanlinSDK's package manifest,
HanlinApplication, or any extension target.

## Host bindings and storage

The six checked-in binding files are exact outputs of the upstream
`HostIntegration/install.py` for bridge, pickers, data, devices, spotlight and
diagnostics. AppIntents metadata is compiled in the native app target. The
Hanlin MiniApps Run Action, installed catalog, command queue and result store
remain the owners of MiniApp invocation.

Hanlin's native presentation executor/view and original Share Inbox remain the
owners of Snippet and Share/Compose presentation. The standalone SDK's optional
Snippet and Compose host bindings are therefore not installed into this host.

The SDK uses the already entitled group `group.com.itorah.chavrusachat`, with
the separate namespace `com.itorah.hanlinminiapps.shortcuts.v1`. The original
`HanlinMiniApps/v1` storage is unchanged. No new entitlement or storage engine
is introduced. The existing notification delegate consults the SDK's original
Bridge presentation policy for recognized Bridge requests. All unrelated
notification handling and previous-delegate forwarding remain in place.
This import is enabled only by the MiniApps target's explicit compiler flag.

The connected-devices action retains the original public-API-only collector
and its snapshot identities. Its Bluetooth usage text is localized in English
and Hebrew. Device results and battery values still depend on the OS and
accessible accessories.

## Refreshing the pinned source

Use a clean checkout at the exact revision in the manifest. Run its original
installer with the manifest's modules and generatedDirectory. Preserve
host-local code: the upstream installer refuses to replace non-generated files.
The Hebrew Localizable.strings file is the original SDK resource; merge future
host translations rather than replacing a non-SDK catalog. Update the immutable
revision and regenerate the original Xcode graph. The repository's root package
dependency closure must remain independent of this app-only integration.

## Acceptance

Portable tests: `python3 -m unittest discover -s Scripts/SDK/tests -p test_shortcuts_sdk_host.py -v`.
They check exact dependency ownership, immutable pinning, idempotency,
unrelated graph preservation on pin updates, storage/entitlement consistency,
and the existing 2-app / 11-extension inventory.

Native host metadata compilation, full Xcode package resolution, simulator
Shortcuts execution, hardware Bluetooth/notifications, and end-to-end Snippet
and Share result delivery require their own receipts. A source graph test is
not evidence of those gates. Consult the acceptance evidence for actual status.
