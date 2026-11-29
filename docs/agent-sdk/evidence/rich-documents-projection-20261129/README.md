# Original Hanlin rich-document fallback projection evidence

Baseline: published original SDK c25904047894839275792e01c722d5b27cfadce4, preserving host baseline 018981a3af55f4e524c3c3886003991eb243e7c3.

The focused Mac harness compiles the exact original HanlinPresentationKit sources and runs the original SDK tests. It does not claim full application or WebKit runtime verification. The selected source hashes are recorded in projection-source-manifest.json and verified against this commit's source files.

## Results

- 12/12 Swift tests passed in the final incremental run.
- 12/12 original portable Node helper tests passed, including reopening the actual Swift-produced projected document.
- Full source and state remain intact when only the human-readable fallback must be shortened to meet the 128 KiB total JSON bound.
- Repeated state changes and reopen replace the generated suffix, preserve the human summary, and omit technical field IDs.
- Multibyte boundary validation, disclosure-state byte budgets, and original host identity restrictions are covered.
- The original upstream OpenUI runtime's existing 11/11 authoring/action tests passed for the preceding c259 tree; the renderer and template programs are unchanged by this projection delta.
- The proof workspace occupied 420364 KiB, including its existing pinned Node dependencies and native incremental build. Its source/cache owner remained /root/hanlin_rich_content.

An initial added test fixture had a missing closing array bracket; it was corrected before the final green run. That failed attempt's diagnostic and result are retained alongside the final logs. It did not fail production SDK compilation.

## Consumer verification boundary

The root and host owners separately compile the actual iOS and macOS consumers, exercise persisted controls in their native UI, and own TestFlight delivery. These focused transport/projection tests do not substitute for those application gates.
