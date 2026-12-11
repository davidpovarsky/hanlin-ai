# Projection schema

`hanlin.apk-runtime-evidence-projection/1` is a custom evidence schema. It does not claim SPDX or CycloneDX conformance.

| Field | Meaning |
|---|---|
| `components` | Exactly 56 actual APK identities; component IDs are local evidence identifiers. |
| `rawInstalledPackageHeader` | All package-header keys/values before the first file-inventory `F:` line, preserved as arrays of original strings. |
| `declaredLicenseExpression` | Vendor `L:` value, verbatim; no normalization or legal interpretation. |
| `declarations` | Raw and tokenized depends/provides/install-if/replaces, plus raw priority. No dependency edges/provider decisions are reconstructed. |
| `apkControlChecksum` | Actual installed `C:Q1` value; separate from whole-APK SHA256. |
| `artifactProvenance.archiveSHA256` | Later captured whole-file identity for 40 downloads; `null` for 16 individually uncaptured embedded APKs. |
| `archiveBytesDeclared` / `installedBytesDeclared` | APK metadata values, not measured storage. |
| `installedSizeFieldPresentInActualQuery` | Whether the original query serialized the numeric field; omission is permitted only when the DB/catalog value is zero. |
| `authenticatedIndexRecordSHA256Inherited` | Frozen catalog record identity, not a new full-index parse or signature check; for rootfs entries it binds the initial DB record. |
| `originGroups` | Exact declared origin+aports-commit grouping, with affected names and scoped retention gaps. |
| `retainedSourceCoverage` | Referenced recipe/source retention evidence for two origins; it does not certify complete corresponding source. |
| `ownedWorkloadInputsOutsideAPKInventory` | Two authored npm/pip input groups, not Alpine APK components or third-party registry dependency closure. |
| `historicalReceiptTreatment` | Preserves the earlier NOT_DOWNLOADED solver receipt and separately cites later actual hashes. |
| `acceptance` | All broader legal, security, G0, device, product and distribution flags remain false. |

`null` means the stated evidence was not captured or not reconstructed. Status text explicitly identifies which; no missing hash is synthesized. Input identities are SHA256 of text evidence compared byte-for-byte to the frozen Git object. Binary identities and successful original signature/runtime results are inherited from already-closed receipts, not revalidated here.
