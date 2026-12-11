# Original 0804 hosted source build: current-run evidence

## Terminal outcome observed at 14:37:45 UTC, December 8, 2026

Both original Linux producers succeeded and their current-run containers, outputs and complete original producer source archives were authenticated. The hosted Apple stage ended after 15 minutes without acquiring a runner. The GitHub run is **FAILURE**; the native job is **CANCELLED with runner ID 0 and zero steps**. **The full source build is not accepted by this run.**

Run [48077466209](https://github.com/davidpovarsky/hanlin-ai/actions/runs/48077466209), attempt 1, uses controller `08eb5e7c245fa31dfc2050c16def565f97a31599`, profile `original-0804`, original producer `3e36254af48c34214e739f5b5a0c09ae220a49ca`, and source tree `12ca369dac7053cf02a4e3cf8c4b7869a688b09f`. All evidence here belongs to this run; CI3 execution receipts are not reused.

| Stage | Exact job | Observed result |
| --- | --- | --- |
| Guest | 147516155180 | SUCCESS, 14:06:14–14:07:14 UTC |
| Kernel | 147516154482 | SUCCESS, 14:06:14–14:19:05 UTC |
| Hosted Apple | 147525048601 | CANCELLED, 14:19:06–14:34:06 UTC; runner ID 0, zero steps |

The queued job's `started_at` field does not establish any Mac execution. GitHub's retained failure annotation says the job was not acquired by a hosted runner after multiple attempts, and its notice identifies macOS arm64 capacity constraints. There is no native artifact. The native log endpoint returned HTTP 404, retained as an acquisition result. No cancellation, redispatch, local native execution or archive upload was performed by this evidence lane.

## Authenticated containers

| Artifact | Bytes | SHA256 |
| --- | ---: | --- |
| Guest 16175291350 | 23,399,716 | `525cf5cc543b2c718741ae5a5148ea083bd3739ccb199b717c1b453cb9912c33` |
| Kernel 16177276171 | 293,750,145 | `708aec8f419f611abfb251028a19323a949a4a1940791fc4bd7735b2183cce33` |

Each container was downloaded exactly once, bounded by its declared size, then checked against GitHub API metadata before and after acquisition. All 69 guest and 72 kernel file members were streamed to CRC-checked EOF and hashed; extraction rejected unsafe paths, symlinks, duplicate or case-colliding names, encryption and excessive sizes.

The original existing `swipterm-source-poc.py` authentication functions verified both exact run/attempt/profile receipts, every stage payload and the producer source archives against an isolated read-only copy of the exact original Git tree. Its helper SHA256 is `4dd661bfe4d607292e0ed1be481858d9bdc8e9cd34eaaa9dcf4783dfb8267acc`. Both stages retained all 24 original root Go module sources. The full kernel source archive is also preserved: 246,552,417 bytes, SHA256 `9feaf1f81298daae14ac9008fdab8a6ee64d19c01e076805e7bc3508821d9159`.

The actual Linux image is `ubuntu24-arm64` / `20261129.199.1`, running `Linux-7.0.0-1020-azure-aarch64-with-glibc2.39`. Actual compiler/package versions are in each 41,561-byte toolchain log, SHA256 `c3f7f781cf61dcd675f89626dca570c79f3fb7558b8b8cb0bc35dd266608dfb0`. These mutable hosted image and apt inputs do not establish a hermetic build.

## Raw evidence

See [terminal-summary.json](terminal-summary.json), the earlier unchanged [linux-stage-checkpoint.json](linux-stage-checkpoint.json), [checkpoint-text-manifest.json](checkpoint-text-manifest.json), and `raw/`. Complete original artifact containers and extracted sources remain pinned at `/Users/m1/builds/hanlin-linux-ci-0804-ff770f81/artifacts`.

Raw GitHub job logs were retrieved with `gh api --allow-escape-sequences` directly into files. Two earlier CLI syntax rejections are retained separately: this flag belongs to `gh api`, not `gh run view`; they did not execute or retry a CI job. No raw terminal escape sequences were rendered.

Native executable retention, the six Arm generated tables and their authenticated inputs, four distinct bootstrap module sources, actual native toolchain/SDK, and framework comparisons are unavailable from this hosted run because its Apple stage never executed. No older receipt fills those gaps. A separately authorized local continuation must have its own executor, source, input and output receipts; it cannot turn this GitHub run into a success. Licensing, physical devices, both Hanlin consumers and distribution remain unaccepted.

Raw evidence bytes are preserved, including original carriage returns, trailing whitespace and upstream license formatting. Every staged raw Git blob was checked against the file SHA256 and original byte count; no whitespace cleanup or normalization was applied.
