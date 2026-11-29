# Initial MiniApps Shortcut disclosure

Source commit: 015b4e9fe1ece8bcae747838c58a47e42dc8a589
Parent: 093c5e34d007878f2e629a9343158bf75dd2c425
UI SHA-256: 401b09e4adf71d429ad70471690c06d2e627a27dec5b3efa240477c37f39a087.

The real selected action rows in two retained LongRunning Shortcuts AX trees and the independently retained Boolean Lists tree for each engine expose Expand. The original setup checked Show More and then waited for Input Type. This change preserves Show More and supplies an else-only Expand interaction at the three initial setup sites.

The fallback requires one foreground Shortcuts editor, one exact summary row carrying the actual published actionDisplayName, and that row's unique Action(enum), Input(textInput) and Expand buttons. It uses the actual full row label, including its literal two spaces before with. The truncated Action button value is not used as a complete title. The existing prior entity picker binds title plus package; this row does not independently expose package or generation.

The change affects Basic4, LR4 and Concurrency2 through their shared setup, plus Lists8 initial setup. Only the two LR Input Type failures and two Boolean Lists own trees are claimed as observed disclosure evidence. The other two LR termination/snapshot failures and the other six Lists media remain separately qualified. No native success is claimed.

All52 original test bodies, all755 original assertion/timing-match lines and218 original functions (52 tests plus166 other helpers) remain exact. Three existing helpers receive one else-only call each; one helper is added. The whole-file inverse recovers the actual093 preimage. No original waits, retries, deadlines or assertions were removed or extended. The later mode/parameter helpers, System10 and genuine old-to-current migration route remain unchanged.

The earlier two-capture observation candidate remains HOLD and uncommitted in its separate worktree; its insertions are not included here. Full original AX, original/candidate UI, inverse recipe and source preparation history remain in the immutable H packet identified by the manifests.

## Validation scope

Root independently approved source review8a97eb126c61225a2c68896c4cdbf91b65ed8a23bc1b57196a016fcdbd1945ae. This proof contains no test, compiler or native execution.

The accepted SDK396, Host99/141 and complete retained transitive/producer closures remain source-eligible because this UI path is outside those finite inputs. Their execution provenance remains actual SDK D and Host6b. No new SDK or Host pass is minted.

The actual portable CI796/794PASS+2originalSKIP belongs to093. All65 module bytes are unchanged, but a complete dynamic consumer closure was not proven. Fresh original CI remains pending on the final integrated source. Original whole52 Apple UI compilation and affected native acceptance also remain pending.
