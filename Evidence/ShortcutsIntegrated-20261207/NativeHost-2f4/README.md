# Native SDK and Hanlin notification adapter qualification

Consumer: `825a6e4532e41de296a2c872706809f760d7aa2f`. SDK: `2f4d762e0270e3b8766777cceb8ced527080e0d0`. All qualified source bytes match this committed consumer.

Original SDK two-module iOS27 build: EXECUTED_PASS (20.426s). Actual six generated host files plus primitive-only adapter: EXECUTED_PASS (6.051s, Swift6/C++20, zero diagnostics). The SDK original manifest retains swiftLanguageModes [.v5]; no language setting was changed.

Native Package.swift dump: EXECUTED_PASS (1.311s), 129 targets,58 products,27 dependencies; JSON SHA256 209d867346c9820b562fa0077200680f2e8355417115a8b73107744d369db2ac.

Full shared delegate and full app: NOT_RUN; original Hanlin application dependency closure was inspected but not compiled. Simulator, UI, physical device and release: NOT_RUN. Cold notification association acceptance remains OPEN independently of this compiler gate.

Native receipts/logs/source hashes: native-receipts/. Source binding: consumer-binding.json. Dependency admission: delegate-closure-admission.json. Native retained workspace: /Users/m1/builds/shortcuts-host-policy-2f4-3be487f3. Incremental native output126966948bytes, cachegrowth0, freeafter27142414336bytes.

Small metadata correction: the original runner description says swiftLanguageVersions; the actual source manifest and command used swiftLanguageModes [.v5]. Receipt records this wording correction without modifying frozen sources or rerunning valid qualification.

Encrypted archive upload was not reattempted after the independently preserved GoogleDrive403 failures; local native evidence remains pinned and this compact evidence is copied with SHA256 verification to GCP.
