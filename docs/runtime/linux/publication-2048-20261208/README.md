# Publication and independent readback at20:48 UTC

One normal fast-forward push and one PR body edit completed at20:47:17–20:47:23 UTC on8 December2026. A separate authenticated readback at20:48:08 confirmed PR48 draft/open, head and remote ref202fb176545125edf45f8ff2a39b67f21ebcef9f, App160 baseb597867b63772a6bf8e691348466bafaf7fbe5b6 and exact bodySHA256c4c18b061a000fe9af04195c2ffa6bf98779c2a28e12eb1010991f056942cbdd. No repeat write, merge, signing or other-owner ref mutation occurred.

The pre-publication audit covers319 new/changed documentation files and12249305 bytes since d5a4d784. All are UTF-8/NUL-free, no path was deleted, and the private ancestor is absent. The three CI source objects remain unchanged. Inventory continuity uses its actual c164f23c execution baseline, not the older publication baseline.

An initial local preparation assertion used the wrong baseline for dependency-shaped evidence filenames. It stopped before any body file or publication write: the R6 retained Package.swift had legitimately been added after d5a4d784 and was already included in the later1925-manifest inventory. Its source and derived root failure observation are retained under preparation-history. The corrected audit explicitly records that one path and verifies that no selected basename changed after the executed inventory. No CI, inventory or runtime was retried.

The audit and prepared/terminal fields preserve their original point-in-time states. execution/readback.json is the completed publication proof. The terminal notification is a JSON serialization of the structured tool return, not a transport-byte claim. Further source-recovery work continues independently with all G0/G1/G6 gates open.
