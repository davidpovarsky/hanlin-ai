# Dedicated Expo publication loader regression

The sole product delta is one 87-byte resolver line mapping ./apple-services to the real ./apple-services.ts through the original next() hook. All 3,397 original test bytes, every publication and legacy assertion, and the production facade remain unchanged.

The original command is /opt/nodejs/bin/node --test Packages/HanlinExpoUI/tests/host-services-publication.test.mjs from the isolated repository root, using retained Node24.22.0 and its built-in TypeScript loader. The original Expo and base64 test hooks remain unchanged. No Apple stub, npm dependency installation, package change or new harness was added.

The unchanged baseline produced one file-level failure and zero passes: ERR_MODULE_NOT_FOUND before assertion registration. After the resolver insertion, the same dedicated command passed its one original named test, exercising prepared publication and the separate positional legacy transport. The candidate's module-type warning is retained. The earlier30-outcome suite was not replayed or combined into this count.

Both raw logs/results/provider terminals and separate paired known-PID/PGID/input custody are exact copies. Both recorded groups were absent twice and all29 identities matched each frozen source vector. The baseline remains failed; provider exit0 does not override its Node exit1.

Generator, Apple/native publication, rendering, persistence, UI and device acceptance remain NOT_RUN. Source cohort checks are membership only. Root owns integration/public push.

COPY-MAP.json names each original source. MANIFEST.json covers every payload except itself. The immutable base is985c6e15a7d370ca88bc6f1822d080862cefdd0e. The later donor commit is recorded separately to avoid self-reference.
