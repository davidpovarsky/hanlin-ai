# Original MiniApps workflow: frozen native input binding

The original MiniApps workflow now accepts the explicit sdk_native_locked_inputs boolean in both existing entrypoints. Its default remains false. The locked route calls the unchanged original SDK verifier before native preparation, after native preparation, and against the full prepared catalog. It records the committed upstream resolution without invoking the latest-upstream resolver. All existing preparation, native selectors, signing, publisher, cache, timeout, and proof-reuse rules remain unchanged.

This fixes a demonstrated source-identity mismatch. Original run 47237753102 resolved 20 source changes, leaving a 21-path Git diff and changing four of the 16 native recipe inputs. Its actual artifact and source patch are retained in the compact proof, with original artifact custody and a byte-level join. That failed aggregate run is not a successful native publisher source.

Six source-routing controls executed the two real shell blocks through command-recording spies. The original workflow produced four failures and one missing-input error; the new workflow passed all six controls. These controls exercise routing, unchanged defaults, and propagation of the original verifier's refusal. They do not execute the original verifier, exporter, native compiler, installer, publisher, or application. Existing verifier tests were not repeated.

SOURCE-CONTROLS.tar.xz preserves the exact original workflow, candidate patch, test harness, raw RED/GREEN logs, command traces, and original execution metadata. VALIDATION.json binds all source identities and hashes. ORIGINAL-SOURCE-DRIFT-JOIN.json and the compact original artifact preserve the real resolver-drift evidence.

The sole original operator still owns the next hosted producer. Dispatch must wait for the coherent frozen successor source and use sdk_native_locked_inputs=true. No workflow was dispatched by this source change. Native preparation, published catalog, installed source, binary import, full application, and distribution remain separate actual gates.
