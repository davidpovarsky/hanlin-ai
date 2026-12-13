# Original Morph presentation and retained workspace repair

Runtime source commits: 5444d546a9861d3208fd2fd18a8d0202e08096ca and
74014bc9a0e21620dd65c4350b65bf7625de4e51.

The original Release149203/e4147889 matrix actually executed all28cases:
10passed and18failed, with no skipped/missing cases. Three iPhone failures
showed the Morph panel remaining closed while host capability chips hid and
the keyboard resigned. Fifteen iPad failures showed a selected conversation
without a native editor; the mounted DynamicType probe returned editors[].
Those are actual defects. Internal SwiftUI cause is not claimed as proved.

The Morph candidate supplies immutable expansion/page values directly from
the original coordinator, retaining original Binding writes. The defaultnil
initializer parameter keeps existing SDK consumers source-compatible. No
draft, editor identity, glass geometry, namespace, animation or assertion
changes were made. The iPad candidate removes an unused competing
ChatRecords destination/path relay; typed guarded workspace routing remains.

Native compiler proof: all64original HanlinChatUI target sources emitted a
module on Xcode27.2/Swift6.4.2 for arm64 iOS27 simulator. Both the explicit
presentation and existing binding-only public consumer compile successfully.
This is NOT native UI acceptance. Original app tests remain required.

The first diagnostic invocation omitted original package-name source and
failed before module emission. Its receipt is retained. The corrected exact
package context passed. Each compiler group was confirmed empty; no runtime
test was executed by this proof. Read-only modules came from closed e414
custody, with pinned original C module headers and isolated output/cache.

Original UI evidence remains on Mac2:
/Users/m1/builds/hanlin-integration-release-7d404929/ui-release-149203-e4147889-attempt03
Original screenshots and raw xcresults have not been replaced. UI lab
branches remain separate. The next original full-app build and UI gate
must decide whether these candidates fix the observed defects.
