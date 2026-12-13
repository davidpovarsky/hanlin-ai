# Original Share draft presentation — six native cases

The additive public `HanlinConversationPresentation.appendSharedBatch` seam in source `14f750a104e20658b2750aa642705698b956b3e8` passed all six newly authored cases on the original full Hanlin App unit host. The native owner integrated that exact two-file leaf into source `89228dfce2a7591949f6a91cb40b17d36ec3fd7b`; both changed blobs are byte-identical. Eight original context, registry, composer bridge/draft, App Group store and contract dependencies were independently qualified against the preceding unit source. The separate NSItemProvider cancellation foundation is not required by this direct-batch closure.

## Behavior exercised

- A real App Group batch appends to the latest native editor draft and preserves existing files, without sending.
- Replacing the native mount token for the same conversation rejects the stale continuation, discards only its prepared copy and permits a later explicit retry.
- Reaching the original five-file limit during preparation preserves the current draft and discards the new prepared copy.
- Actual task cancellation after preparation discards only that operation's owned copy.
- An unmounted presentation cannot prepare or send a real batch.
- Another SwiftData row object with the same conversation identifier cannot receive the selected content.

The implementation forwards to the original `prepareSharedDraft` and `discardPreparedSharedDraft` APIs, original composer bindings and existing App Group store. It validates conversation, row ownership, mount token, cancellation and capacity before applying content. It does not introduce a second intake queue, copier, engine, history store or send path.

## Native evidence

The original Xcode 27.2 (27B52) Debug build-for-testing completed, followed by only these six singleton invocations. The unchanged strict native result verifier accepted exactly six methods and six invocations with zero errors. All owned process groups closed and the one owned simulator shut down successfully. The receipt and complete raw test-result JSON are preserved here with SHA-256 bindings in `NATIVE-RESULT.json`.

The 179 previous component invocations, 11 Ask invocations and 9 separate Share cancellation cases were not executed again. The build's larger test membership is compile membership, not an additional runtime count. The production source is published separately from the current frozen release candidate 758052ca.

## Remaining product acceptance

This proves the public presentation forwarding seam on the original native App unit host. It does not establish a complete Share extension chat surface, real extension-process engine/account/history integration, EN/HE iPhone/iPad interface acceptance or device behavior. Those broader requirements remain open on Asana task 1221196545910356. No TestFlight or whole-feature completion is claimed by this proof.
