# Exact dependency advisory lookup — 2026-12-08

**The lookup returned 32 distinct advisory IDs for exact Go module/compiler versions. Security acceptance remains false.** This is package/version evidence; it does not mean 32 demonstrated exploits in Hanlin.

The retained [query inputs and raw responses](security-advisory-20261208/) bind 39 exact queries to the original producer go.mod/go.sum and the authenticated Alpine rootfs package inventory. The queries comprise 24 root Go module versions, three distinct bootstrap module versions, Go stdlib and toolchain 1.26.8, and ten Alpine source-package/version pairs covering the 16 installed packages.

The public OSV batch endpoint returned one page at 11:40:35–11:40:37 UTC. Per-advisory details, HTTP metadata, hashes, aliases, version intervals, platform/symbol fields and query payloads are retained. Method references: [OSV batch API](https://google.github.io/osv.dev/post-v1-querybatch/) and [official OSV schema](https://ossf.github.io/osv-schema/).

## Distinct evidence levels

| Layer | Observation | Scope |
| --- | --- | --- |
| Root/bootstrap module lookup | x/mod 0.31.0 and bootstrap 0.27.0 match two IDs; x/net 0.57.0 matches seven IDs | Dependency/source presence; target selection and call behavior separate |
| Standard library | Go 1.26.8 matches 15 IDs | Affected-platform and function analysis needed |
| Build toolchain | Go 1.26.8 matches 13 IDs | Compiler/build-path threats are not automatically shipped runtime threats |
| Actual original macOS R5 binary | 16 unique IDs: 11 function-symbol, one package-only, four module-only | [Independent pinned govulncheck analysis](security-reachability-20261208/README.md); binary was inspected, not reexecuted |
| Alpine 3.25 through OSV | Ten queries have no matches, but v3.25 is absent from the retained OSV ecosystem index | Coverage is not established; no clean-rootfs claim |

The Go row counts overlap: shared advisories cover standard-library and x/net copies. Their sum is not a unique-vulnerability count. The pinned scanner emitted 841 finding messages, representing 16 unique IDs rather than 841 separate vulnerabilities. Binary symbol presence cannot prove caller reachability or exploitation. Its affected semantics were compared offline with the newer retained OSV records; the original database timestamps remain recorded.

## Fix versions and disposition

The [per-advisory mapping](security-reachability-20261208/advisory-version-mapping.json) records the actual fixed-version endpoints in the retained upstream advisory intervals. The affected Go 1.26 series endpoints span 1.26.9, 1.26.10 and 1.26.11; x/net spans 0.60.0 and 0.62.0; the two x/mod records identify 0.40.0. These values describe each advisory's interval, not an untested compatibility recommendation for upgrading the original producer.

The reproduction continues to identify its original Go 1.26.8 pin. A remediated candidate must have its own reviewed source/dependency changes, original-maintenance update PR, producer execution and regressions. A newer analysis toolchain was used only to build the scanner; it did not repair the examined runtime.

Kernel configuration/fork, native C/C++ libraries, all build packages, other Apple slices, complete source call graphs and Hanlin integration remain unassessed by this lookup. Official Alpine vendor coverage is being assessed independently because the OSV index does not supply it. The later 0802 release must also receive a version-bound disposition; old R5 results cannot be silently reassigned to it.

No gate was marked complete and no production routing, permission, framework or release configuration changed as a result of these observations.
