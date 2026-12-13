# Location retention corrections — 13 December 2026

This change corrects five existing source collectors: Zstd for GCP and Mac, XZ for GCP and Mac, and the nghttp2 Location diagnostic. The ordinary nghttp2 archive collector and the workflow are unchanged.

A single admitted-size Location value was persisted before the original refusal or redirect decision. The corrected collectors retain its ordered SHA-256, length, field count and decision, while recording explicit raw-value omission. The nghttp2 diagnostic now truthfully records that a complete value was not retained. Its diagnostic policy and each affected collector digest are updated to the actual successor bytes.

The twelve canonical files are new successor versions in this commit. The immutable baseline `8433f1b055cbd29bc059db518d6a0635e82e89b3`, every original runtime/source reference, historical receipt and original workflow binding remain unchanged. The current workflow does not select any of these affected profiles. This is a demonstrated retained-output defect, not a claim of actual hosted disclosure.

## Verification

The existing baseline and corrected `collect()` definitions were invoked with synthetic transport and the original JSON writer. Nine methods cover32 scenarios. The baseline produced exactly five targeted privacy failures; all other guard methods passed. The corrected candidate passed all nine methods and32 scenarios, with zero failures/errors/skips. Paired request, failure, body-read, response-close and timer behavior matched.

This campaign did **not** execute `main()`, the reference authenticator, real HTTP, codec or archive inspection. Main and the remaining source definitions were compared without execution. The independently reviewed source changes preserve the complete original HTTP/redirect/checksum/size/storage/time gates. No successful control was repeated for publication.

The retained outer execution evidence records terminal completion, child reaping and no signals. Full source and raw synthetic evidence are retained in `source-and-synthetic-evidence.zip` (834619 bytes, SHA-256 `4c6a8c8682e9a4f1c1fc6507743083f295ce562739379494600b3087a70b594f`). Its517 entries include all source variants and the exact evidence inventory. Each entry was compared byte for byte after packaging.

Independent review: `79e4fe99877eedcb94c61230cc33d29365d621e11df4831b19a79c3c5998fad6`. Accepted source manifest: `374522450bc8c11ae579e10e0ab26e4b0cdea0f636fb275d9cb2203042294ca2`. The only difference from the executed candidate is two reviewed README qualifications; the eleven other publication bodies are exactly those tested.

## Acceptance boundary

SOURCE review and the scoped synthetic regression campaign pass. Any future acquisition requires a genuine new source, plan, outer and profile binding plus current resource/privacy admission. No runtime or workflow binding is created here. No BUILD, native product, physical device, TestFlight, source custody, licensing or distribution acceptance is inferred. Custody remains243/266; G0/G1/G6 remain open.

Guy authored the five-collector change. Avner independently reviewed it. Matan owns this guarded publication. Brotli has a separate additive, reviewed successor at `../brotli-location-retention-fix-20261213/`.

