# Table/Col metadata extension — source only

This cut adds descriptions for original react-ui 0.18.9 Table and child-only Col to the existing OpenUI metadata accessor. Both components already belong to the reviewed catalog/resource tuples and existing renderers. The existing gallery can now obtain the metadata that its design-reference callback requires; no gallery or Studio code changes.

Table has only its original columns child list. Col keeps required label and data, unconstrained canonical any data, and the original optional string/number/action display hint. Its label remains the accessibility label source. Local paging, search and sorting, cell evaluation, nested actions and host/profile authority retain their original owners.

The base is accepted local Tabs commit d78ad756534baa07a46c6b84e6f4c8f0922b96a2. All 18 previous definition bodies/order and four reviewed resource tuples remain exact. The original seven test methods/nine authored cases retain their assertions except the two necessary aggregate membership additions. Two appended methods contain seven authored cases: two catalog contracts and five JSON-data roundtrips. All nine methods/16 cases are NOT_RUN. The roundtrip test describes and encodes documentation data; it does not interpret wire messages or claim React/native scalar-normalization parity.

Only the two original metadata/test paths change. No renderer, profile, catalog registration, Studio, asset, package, A2UI packet or Mac control is edited. Independent source peer is assigned to /root/miniapps_share. Root owns integration and any later native gate.

SOURCE-CHECKS.json records actual literal reversals, retained source identities and git diff --check only. Setup diagnostics are preserved separately: an absent-ref return-code assumption and initial no-checkout files were resolved in the new owned worktree before any product edit. No baseline Swift failure or runtime pass is inferred.
