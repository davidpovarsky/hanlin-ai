# Canonical native media and inspection candidate

This is a reviewed, isolated source assembly on canonical
5cdf5342f26f1a2aee6daa3d893b61001ab15d57. It has not been compiled or run
natively and is not a product/source-pin adoption.

| Component | Immutable source |
| --- | --- |
| Two-file photo-policy correction | c0bc29f1fea9b345129c35a8a5c95e88754f67ab |
| Original configuration plus correction | ea6b8e166d2e65109abf5bf0bb221083b23ba7c7 |
| Admitted original media prerequisite | bb2ced27ca7f92c892569045b60ce1fbcdc023c5 |

The correction preserves canonical photoThumbnail, the existing inspection
surface, and gallery source/mount/renderer guards. Under bundledOnly,
thumbnails, local-preview gallery admission, and inspection use the exact
trusted bundledImages map. A missing inspection entry displays its alt text;
a retained image, preview resolver or HTTPS fallback cannot supply it.
Inherited media behavior remains unchanged.

The assembly adds only the original OpenUIRendererConfiguration.swift.
Canonical's preimage equals the original prerequisite's parent blob
0f4178f7c97e201b9c5c39a242993977b343fd5c; the configuration patch applies
cleanly and produces exact original blob
6717509d04bdd191375898e53fee493f0d50cada. Existing read/value Actions are
identical in both. No configuration replacement implementation was invented.

The full original prerequisite changes eight files. This assembly does not
cherry-pick that whole commit: other media/web production files, resources and
native tests still require producer-owned integration. In particular, it does
not qualify or activate bundled-only web rendering. Listener/React adoption
must retain the canonical generator and resource lineage.

Independent source review is GREEN for both components. Whitespace and exact
source/provenance checks passed. Compiler and native gates remain **NOT_RUN**;
tests, guards, pins and frozen original59 source6b were not changed, and its
evidence is not attributed to this candidate.

The adjacent [receipt](RECEIPT.json) records exact file blobs/hashes,
dependencies, review boundaries and required native coverage. Producer
acceptance and original UI/runtime tests are required before product adoption.
