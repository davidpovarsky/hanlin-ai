# Memory05 — preserve current context in the original formatter

The non-OpenAI path created stable instructions and current-turn context as
separate system messages, then discarded every system message after the first.
This removed the current memory/time block before provider conversion.

Source fix: `17d78fa5525f9c7008288e77b0575197f11dde23`.
Baseline: `5f11585ded1d283ba953f196a969fc7ddfe3d2d1`.

The formatter now retains the number of system blocks it generated in this
invocation. A leading explicit system message and a call with no generated system
blocks retain the prior single-system policy. Later historical system messages
cannot consume the extra generated slots. OpenAI developer-role behavior and
verbatim content stay unchanged.

## Impact and validation

Only `APIManager.buildFormattedMessages` changed in product source.
The original `HanlinSystemPromptSections.swift` remains byte-identical.
No retrieval engine, persistence store, credentials, provider request, UI,
permission contract or dependency was changed.

The new runner copies the complete production formatter, without translating or
rewriting its body, into the synthetic offline fixture. It also compiles the
complete original prompt-section source. The surrounding model, attachment and
retrieval types are explicit fixtures; unexpected attachment operations throw.
This closes a gap in the existing section/conversion tests, which never invoked
the formatting stage that removed the second system block.

Run on the verified replacement Mac1, Apple M4 / 32 GiB, Xcode 27.0 (27A266a),
Apple Swift 6.4, arm64 macOS 27.2, using Swift language mode 6:

```sh
python3 Scripts/Tests/run_prompt_formatter_tests.py \
  --output <new-output-directory> \
  --source-sha 17d78fa5525f9c7008288e77b0575197f11dde23

```

| Scope | Baseline | Fixed source |
| --- | --- | --- |
| Complete formatter + original prompt sections | Compiled | Compiled |
| New formatter cases | 6 failed, 6 passed | 12 EXECUTED_PASS |
| Reused accepted tests | 0 | 0 |
| Provider/model calls | NOT_RUN | NOT_RUN |
| Memory retrieval and SwiftData | NOT_RUN | NOT_RUN |
| Full app, simulator, physical UI | NOT_RUN | NOT_RUN |

The twelve cases cover default/custom prompts, changing current context with
stable cache prefix, exclusion of later historical systems, an explicit leading
system, empty and single-section prompts, OpenAI/developer behavior,
case-insensitive provider identity, an unknown provider, Unicode/whitespace,
and information/error/search role handling.

`baseline/` and `fixed/` contain the original compiler log,
test-process log and receipt. Receipts include exact input SHA-256 hashes,
extracted function and generated harness hashes, commands, toolchain, platform,
exit codes and every case's status. The same harness and prompt-section bytes
were used before and after the product change.

This is focused source evidence. Memory05 end-to-end acceptance, provider cache
behavior, Memory01–11 completion and Native UI acceptance remain open.
