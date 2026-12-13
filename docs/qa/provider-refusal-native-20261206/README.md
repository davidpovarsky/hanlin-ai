# Original provider refusal native qualification

The original macOS ChatCore component gate now qualifies 39 unique invocations across 16 methods. The first run actually executed all 39: 36 passed and three option-serialization fixtures failed. Its original failed wrapper, log and exact36-pass qualification remain unchanged. Only the three failed parameter values were executed again after a test-only deterministic JSON-key-order correction, and all three passed.

The production change preserves nonempty provider refusal as a distinct terminal result, retains prior content/reasoning/usage, and prevents refused output from turning into empty retries or later tool completion. Source and test reviews are included. All 16 original option assertions remain; only two test-side JSON comparisons sort object keys.

The exact source impact proof retains the other 15 methods/helpers, all 7 production files, 69 native input files, focused manifest and original dependency pins byte-for-byte. Every method/argument identity is recorded in QUALIFICATION.json. The original partial failure has not been rewritten as a passing single run.

This is a local macOS component acceptance using original engine/SDK contracts and fixture transport. It does not claim iOS runtime, full app/UI/TestFlight acceptance, a live provider or account request, or an explanation of a historical NVIDIA incident.
