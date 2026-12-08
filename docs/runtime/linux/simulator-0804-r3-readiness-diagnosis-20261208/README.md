# Simulator0804 R3 retained readiness diagnosis

This additive assessment reads only the frozen R3 readiness/device receipts and the exact dispatcher/shared-launcher source. The actual first outcome remains unchanged at `1cedbe7cebc5ad95303f53b5c95ce3073c6a81d0`. No live device, process, job, cache, service, helper, test, documentation or HTTP operation was performed.

The termination condition is established: the frozen dispatcher allowed 120 seconds for its one original `simctl bootstatus <owned UDID> -b` call; the launcher recorded `timed_out=true` and exit −9. Its source handles TimeoutExpired by killing and reaping that owned command group. The shared resource watchdog recorded no stop reason and closed normally. This supports deadline enforcement as the reason the command was stopped. It does not establish why migration took longer than the limit.

The retained bootstatus output first reported booting, then nonterminal data migration. Its final progress reason names `com.apple.addressbook.migrator (AddressBookLegacy.migrator)`, with migration elapsed 01:56. Exact transitions/counts are preserved in analysis.json. These messages do not prove an engine crash, plugin deadlock, corruption, permission problem or an eventual successful boot. The canonical Swipterm test entry point and guest checks were never reached.

The selected iPhone 17/iOS 27.0 runtime and model were the frozen prior-fixture choices. The dispatcher required availability and a newly created absent-before name/UDID. Cleanup used that same owned identity. Device-inventory state and bootstatus readiness are distinct; an inventory Booted value cannot substitute for the failed readiness gate or an XCTest result. No alternate runtime or other existing device was selected.

No source correction, longer readiness bound, reset, erase, restart, entitlement change or R4 operation is included. The retained evidence does not establish an underlying CoreSimulator root cause. Root owns any separately scoped next decision. Current 0804 Simulator, physical-device, product, security, distribution and G0/G1 acceptance remain unestablished.
