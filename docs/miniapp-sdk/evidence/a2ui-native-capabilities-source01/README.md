# A2UI capabilities from the existing native catalog

This source-only proposal changes the public HanlinA2UICatalogConfiguration.rendererCapabilitiesJSON boundary to use the catalog implementations already supplied to the original native Surface. On macOS that list omits the Hanlin Media catalog. The original schema catalogs, Basic/Media wire admission, live/history Session behavior and deliberate legacy admission test remain unchanged.

Exactly three files change: one existing public serializer method, two expected-ID expressions in its original App test, and one appended method in the original TaskWorkspace package suite. The existing temporary Session wrapper is replaced with the same single original MessageProcessor, using its catalog initializer, capability serializer and disposal. No new catalog, renderer, parser, JSON filter, listener or runtime is introduced.

CONTRACT.json explains the default action-handler and validation differences, their source-only dependency analysis, and the remaining scope. CALLER-CENSUS.json retains the actual immutable-ac1 Git search: production advertising calls the public configuration API; the Session serializer is internal. READSET.json binds the original native builders, schema erasure and full upstream capability call graph. SOURCE.patch and WHOLE-SOURCE-INVERSES.json preserve all three exact preimages.

TEST-PLAN.json uses the original package runner and keeps its unconditional generic iOS Simulator build explicit. All compilation, tests and rendering remain NOT_RUN. The new test's inline-schema equality is an assertion to execute, not an observed result. The original App admission method is byte-exact. The current App's separate Media guidance prose and the still-open rich-Snippet projection are not repaired or accepted by this change.

The exact capability ownership request is pending. These objects are an isolated source proposal for Root and independent review; there is no new branch, reference update, checkout or execution authority.
