# Finite original capture and physical qualification

Status: SOURCE-ONLY SUPPLEMENT. No host invocation, grant, allocation, successful runtime closure or caller ACK is created by this document.

The nine source files, MANIFEST and PLAN at 8abe8c6cc403a2f8f54aafc48d4f87aa74643d03 remain unchanged. Root's separately supplied REVIEW reports source-only acceptance. Its separate grammar receipt covers those nine files only. These two supplemental callers have their own review and grammar evidence.

## Exact original machinery

Original source: 22e44627f0cd6b8ea0bd72e5c59f3daf0bfed3e3.

- Scripts/CI/SimulatorAcceptance/scaleway_release.py: 48,490 bytes, SHA256 b5f114648483c8651e25733632204f0f652176cf0ae5cc11234583174ccf708a, Git 9ab6904821d09502fa2220e8a382396ccf355941.
- Scripts/CI/SimulatorAcceptance/execution.py: 16,944 bytes, SHA256 5f3f616d9a468a97f3b1dcc74f124b4d33abe8ade23ab705b82ac6eebee7d146, Git f8f2e0c523fdb7e0a7165255ce935d3c1f888124.

The actual signatures are capture_process(argv, output, label, env=None, timeout=RELEASE_WINDOW_SECONDS) and finish_owned(process, first_signal=signal.SIGTERM, grace=10). No cwd or cleanup-budget keyword is accepted by capture_process. Cwd belongs to the enclosing Sentinel request. Environment overrides are passed using env.

Capture creates exclusive stdout/stderr files, starts a new session and saves the actual process record in finally. Its process-JSON writer alone is not a once guard; each caller exclusively creates a new output directory and pre-refuses all three label paths. Natural completion starts SIGTERM finalization; timeout/interruption is preserved and starts SIGKILL. Original finish_owned observes only that group, uses the original10-second grace and, if still present, another10 seconds after forced kill. Permission failure or unresolved group state is not emptiness.

## Request inputs and namespaces

Use the separately retained RESTORE-SENTINEL-REQUEST-TEMPLATE.json and UI-SENTINEL-REQUEST-TEMPLATE.json, respectively. They are two distinct prospective requests, never one combined automatic workflow.

Both use the actual sentinel_script_run interface, Mac2 link_6b11909bc164819188351f827bd80d81 / host_a7a5c99a2800101b, interpreter bash, cwd /Users/m1/builds/hanlin-miniapps-release-8c41bf36, background true, cleanup false and sudo false. The bash script execs /opt/homebrew/opt/python@3.12/bin/python3.12 -B with the literal reviewed Python body in a quoted heredoc. No shell interpolation of source or request data is used.

Environment overrides are exactly DEVELOPER_DIR=/Applications/Xcode_27.2.app/Contents/Developer, GIT_OPTIONAL_LOCKS=0 and PYTHONDONTWRITEBYTECODE=1. Other original environment values are inherited but are not printed.

RESTORE arguments are the actual RESTORE-BINDING SHA256 and actual RESTORE-COORDINATION SHA256. The exact producer argv comes from the frozen PLAN.commandTemplates.restore with only those two substitutions. Its output directory is:
  /Users/m1/builds/hanlin-miniapps-release-8c41bf36/evidence/mini8403-products13-restored-current-actual-closure01
The producer exclusively creates its separate mini8403-products13-restored-current-runtime01.

UI arguments are the actual CONSUMER-BINDING SHA256, ACTUAL-PHASE-BINDING SHA256 and fully expanded installed runtime SHA256. The caller authenticates the actual runtime plan, phase, restored authority and executable bytes. The template digest is not the executable digest. The producer argv is exactly:
  /opt/homebrew/opt/python@3.12/bin/python3.12
  /Users/m1/builds/hanlin-miniapps-release-8c41bf36/run-original-mini8403-ui-restored-current.py
Its separate proposed output directory is:
  /Users/m1/builds/hanlin-miniapps-release-8c41bf36/evidence/mini8403-original-ui12-restored-current-actual-closure01
The installed plan may already exist in the new UI runtime root; state.json and CONSUMER-ENTRY.json must not.

An actual original-owner/Root grant must bind the complete final outer request and real substitutions before either tool call. Source/grammar approval is not that grant. No new namespace is asserted currently present or absent by this recipe.

## Finite limits and actual dispatch

Restoration alone requests 512 MiB NEW, 1 GiB RSS, 600 seconds work, 60 seconds cleanup and a660-second enclosing tool limit. It includes this caller and all restoration children in that single allocation. The UI consumer has its separate5GiB NEW/4GiB RSS and3300/240/3600 limits; none transfers to restoration.

Each caller debits metadata preparation from its work interval and passes the positive floor of the remaining600 or3300 seconds to the unchanged helper. It does not extend the original per-command bounds or pass cleanup seconds as a fictitious helper argument. The enclosing Sentinel timeout is660 or3600. The cleanup allowance is a separate upper envelope for actual process finalization and originally authorized owner cleanup, not additional test/clone work.

A hard transport timeout does not establish physical closure. If the outer controller disappears, a nested session is unaccounted for, or cleanup cannot be established within the real allowance, record UNKNOWN, retain effects and owner/resource responsibility, and stop. Do not silently extend time, rerun, delete partial Products, or enter another phase. Any later recovery/observation needs a concrete original-owner disposition; it cannot borrow the consumed allowance.

The original workspace lock and original source/device/cache ownership remain. Existing UI46's full8GiB NEW/6GiB RSS stays charged until its actual owner returns it. A canonical owner may explicitly admit a real concurrent fit; this source recipe neither assumes a global wait nor grants such a fit. M does not probe, reserve or dispatch.

## Submission, terminal return and caller ACK

1. Freeze the exact final request and once marker before the real call. Retain its full returned provider, including any error. Do not repeat a request after an ambiguous result.
2. Because background=true, the first script_run return/job ID is SUBMISSION ONLY. It is not an execution-completion return, writer release or post-release ACK.
3. The existing owner tracks that exact returned job. The actual notification interfaces are notifications_check({link_id}) and notifications_get({link_id, job_id}); use only the real returned job ID. Preserve the complete actual terminal result/provider and actual controller/process identities. Do not infer identities or completion from a planned filename or expected exit.
4. A natural terminal result, the original capture receipt and saved state are separate inputs. The caller's print(actual) happens inside the outer process and is not an external ACK.
5. Qualify the entire newly entered process scope below. Only then may the responsible writer issue a truthful explicit release. Save success or stopped/unknown facts without inventing pending0 or unknownEffects0.
6. After the actual terminal completion-return boundary and qualified release are genuinely observed, a separate caller boundary may record POST-RELEASE-CALLER-ACK. It must bind the actual terminal job/result, controller/outer-closure evidence, closure and state references, actual owner and observed boundary. Neither small caller writes it.

No notification acknowledgment/clearing or unrelated job query is required by this protocol.

## Physical closure must cover the real entered scope

Maintain separate evidence for these levels; an internal aggregate flag is never substituted for them:

- Enclosing original controller: the actual Sentinel job and terminal result, actual controller/process family and original owner's physical-closure evidence.
- Captured restoration or UI process: exact saved process record, argv, real owned PGID, actual terminal observation and owned_group_status CONFIRMED_EMPTY; no timeout/interruption for success.
- Every actual child started in a separate session: its saved command/process identity, raw receipt and streams, and actual termination observation. Runtime command() uses start_new_session=True, so outer runtime-group emptiness does not cover these children.
- Every entered nested producer: complete source-bound state/result plus all its original child receipts and streams, not only allCommandGroupsClosed/allOwnGroupsClosed.
- Original utilities outside the lists: account for their reached authenticated helper paths. Direct unchanged_source check_output calls inherit the runtime group, but that fact must not be generalized to unrelated imported helper implementations. Original owner/controller evidence must cover helper work or leave a specific unknown.

Original observe_owned_group(group, fallback_timeout=2) is a read-only actual observation of the specified group. Reuse genuine saved finish_owned observations and the enclosing original owner/controller evidence. If a concrete uncertainty needs a new observation, only the currently entered actual groups/family and a separately included finite owner scope may be examined. Do not probe historical already-closed PIDs, invent a replacement process registry, or infer absence from an empty recorded list.

The runtime saves a child PID after spawning it. An interruption in that gap, or before state is first written, can leave incomplete identity evidence. Missing state, child receipt or group coverage is FAILURE/UNKNOWN. A known empty outer group cannot erase that unknown. Success is possible only when every actually reached scope is accounted for; otherwise preserve the specific missing input and stop before any authority or successor dispatch.

## Restoration result qualification

Read the complete actual restore.process.json, restore.stdout.log, restore.stderr.log and runtime STATE.json. The parsed complete stdout must equal the complete STATE object. Verify actual stream hashes and paths from the process receipt; legitimate0-byte stderr requires the exact empty SHA256 and actual readback.

Require exact frozen argv/source/tree/producer/owner/grant inputs; state status RESTORED_CURRENT_PRODUCTS_FIXED_AD0F; no error, activeCommand or unsettledCaptures; both closed aggregate fields joined to the actual nested receipts; exact original lock and exclusive missing destination evidence; unchanged original clone source/function; actual zero data-copy fallback; unchanged historical boundary plus the new closed boundary.

Read and pin all three saved complete manifests: preserved-before, restored-current and preserved-after. Each must remain6,977,823 bytes/ad0f88452bef01bd61374943237f457b0a39d17093f8456582f748b406856450. Keep original source/build/custody/cache and all forbidden-effect counters unchanged.

Use the already reviewed RECEIPT-CONTRACT.md and boundary module for CLOSURE and RESTORED-CURRENT-AUTHORITY fields. The new actual closure must additionally retain the terminal job/controller and whole-scope coverage above. Only actual original-owner/Root issuance after the separate caller ACK can create the restoration authority.

## UI result qualification

Read the complete actual ui.process.json, ui.stdout.log, ui.stderr.log and the independently saved lower-case state.json. UI stdout is exactly the four-key object:
  {"status": state["status"], "error": state.get("error"),
   "summary": state.get("summary"), "evidence": str(UI_ROOT)}
Compare that projection; do not compare UI stdout with the whole state or with restoration/verifier stdout.

For successful UI acceptance require actual outer/runtime exit0, state P0_EXECUTED_PASS, no error or owned-command timeout, exact actual grant/phase/expanded runtime/plan/source/owner, and real strict selected-execution evidence for the original12 names: passed12, failed0, skipped0, expectedFailures0, xcodebuild and selected-execution exits0.

The UI state has owner, source, device and selection; it has no top-level tree field. Bind the tree through the authenticated runtime plan, phase and source packet. Bind its producerSHA256 to the fully expanded installed runtime, and its restoredCurrentAuthority, successorGrant and successorSource to their actual authenticated inputs. Build/custody SHA fields are populated after the mandatory Products gate, so missing fields on a failed startup must remain an incomplete result rather than a fabricated schema mismatch or successful gate.

Retain all actual command logs, hashes, command/group identities and termination observations. Do not add an every-command-exit0 rule: attachments export is deliberately optional. Preserve any optional export failure honestly while all recorded groups still must close.

Required nested proof includes the new verifier STATE, its six original process receipts/twelve streams and both fixed manifests; both runtime-preboot/runtime-postboot admission STATE objects and complete stages/raw streams; fixture-provider-stage and fixture-provider-verify RESULT objects with original command receipts and exact23 fixture/provider/physical inventory evidence. Preserve the verifier contract: stdout is STATE minus stages. Preserve the admission and fixture return projections from their original code.

Require the actual initial Shutdown-before-boot evidence and final simulatorCleanup status SHUTDOWN_CONFIRMED for the exact plan UDID/name/runtime, with stateAfter Shutdown and saved actual device-command logs. Use those receipts rather than rerunning simctl or tests as part of qualification.

Final source/cache witnesses and the complete actual Products gate are required, including both fixed ad0f manifests and the new actual restored boundary. The old descriptor/closure remains historical. No successful restoration, source review, grammar check or vacuous group flag supplies UI acceptance.

On any incomplete startup, timeout, missing nested group, mismatched source/receipt or unavailable terminal provider, record the actual failure and unknown physical scope. Retain partial result bundles and genuine individual test results. Do not create an acceptance receipt, rewrite historical UI17, fabricate an ACK or automatically restore/rebuild/retry.
