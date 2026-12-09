# RadialChart metadata source handoff

This change exposes the already implemented RadialChart through the existing OpenUI metadata route. The descriptor follows the pinned @openuidev/react-ui 0.18.9 schema: required labels:string[] and values:number[]. It adds no children, binding, action, variant, height or validation restriction.

The 22 existing definitions and their order, four resource tuples, original child-only list and renderer/gallery/Studio behavior remain intact. The original test file retains all 11 prior methods / 22 authored cases. One original/torah contract method adds two cases: the current total is **12 methods / 24 authored cases, all NOT_RUN**. Static source checks and independent source review do not establish Swift compilation or native parity.

Authoring base: 1ce285f3b9e18c9387588aba888b5ca21c0882d2.
Frozen source manifest: b1155ee7c634e63bec8f4b0f9e67e4656920791a9df0ac84ed79dad03751530d.
Independent Source review: c3b452c8e650fc67bc5cd5aa0ea2765a9dc0e946dabae5cd4d1369ea9a9eb742.

FrozenSource/ retains all 21 frozen payloads and their manifest. Peer/ retains the seven review payloads, manifest and transfer receipt. The author’s initial annotation-counter diagnostic and reviewer’s child-list selector diagnostic/addendum are retained unchanged. FROZEN-TRANSFER.json preserves the original author custody receipt. SOURCE-COPY-MAP.json identifies every copied source and byte/mode binding, including the two pre-existing product paths.

Only the two original metadata/test paths change outside this evidence directory. Physical source modes remain 0664; Git records non-executable 100644. This is one local source commit for root integration. It does not update public refs, root WCI, accepted Radar sources or the frozen A2UI packet/controllers. No test, generator or Mac action ran during publication.
