# Frozen publication workflow overlap analysis

The existing full-PR guard found a real shared path: .github/workflows/build-ios26-unsigned-ipa.yml. This analysis preserves that finding and does not authorize publication or change the guard.

For the narrower publication interval c72fa to77a, all316 changed paths are under docs/runtime/linux. None overlaps either the840 Mini7b-to-b4f8 paths or the46 Mini41f0-to-b4f8 paths. The published c72fa workflow and root77a workflow are byte-identical, so the three performance-reporting arguments already existed in the published version.

The two owners' workflow additions are textually disjoint. Mini adds14 lines for conditional Node24.5 setup, an Expo contract-test command and a log artifact. Root adds3 performance-reporting lines in a distant section. The proposed private patch would add only Mini's14 lines and preserve every existing root byte. No merge, patch or workflow write was performed.

There is a separate fixture-version difference. Root has a10,882-byte Expo fixture; Mini41f0 andb4f8 share a14,180-byte version with two additional tests. A workflow-only addition would execute root's existing fixture and would not import those newer contracts. The imported audit helper and Swift source dependencies were not requalified. Copying the whole Mini workflow would also discard root's three performance arguments.

The saved183-control receipt binds39 inputs. None is changed by the316-path documentation increment, and neither this build workflow nor the Expo fixture belongs to those39. Historical pure-control evidence remains scoped; it provides no new Expo CI or whole-workflow acceptance. The original1935 dependency-inventory selector remains unchanged and was not run.

Root can assess the distinct documentation-publication scope without importing unrelated partial Mini code. The historical shared workflow still requires explicit owner coordination or a separately authorized integration decision. This source analysis does not silently turn the full-PR zero-overlap assertion into a pass.

All reads used fixed local Git objects or saved text. No remote query, fetch, test, runtime, audit rerun, root/owner edit, merge, capacity check or publication occurred. Raw source snapshots and reader history remain private; this directory contains safe conclusions, identities and scope evidence.
