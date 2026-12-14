> Historical pre-execution checkpoint. The completed single run and independent raw-result review are recorded in [the actual pairing result](../pairing-integration-0804-20261208/README.md). Frozen runtime source/spec hashes below remain unchanged.

# Current pairing fixture preparation

The corrected source, frozen specification and 19 focused controls are described in [REVIEW_CORRECTIONS.md](REVIEW_CORRECTIONS.md). No Swift build, socket bind or guest execution has occurred. The initial checkpoint below is retained as historical preparation context.

# Initial pairing mode source review checkpoint (aab2edad6)

**Code prepared; no Swift compilation, native runtime, socket fixture, or network connection has run.**

This source checkpoint adds only the explicit pairing-network branch and fixture implementation to the existing canonical main.swift, plus pairing_driver.py and its pure receipt/specification controls. The earlier canonical main.swift content is byte-exact after removing the added branch/mode. run_poc.py remains unchanged because the VMM lane owns its pending invocation hook.

The driver reuses the pending reviewed vmm_driver.guarded_invoke(command, work, env, timeout, stem, limits=...) watchdog. The draft cap-key names must be reconciled with that helper's final reviewed contract before a frozen execution specification is created. This checkpoint is not executable acceptance, an authorization to dispatch, or a fallback watchdog.

## Launcher handoff requirements

After the reviewed VMM successor is integrated, add a --pairing-spec path option to the existing run_poc.py CLI. Its early dispatch must return pairing_driver.run(args, source) and reject combinations with VMM, rehearsal, candidate, soak or other phase options. The historical default package pin and canonical workload dispatch remain unchanged.

The final frozen specification must bind the actual hashes of main.swift, pairing_driver.py, run_poc.py and the reviewed vmm_driver.py, together with any extra shared controller dependency that helper requires. Root will review that code/spec/resource ownership before the one consumer build and two runtime processes.

## Completed read-only qualification

At 2026-12-08T15:32:38Z the new read-only input verifier matched the original local0804 producer receipt, source profile, package/consumer manifests, all24 original compiled source files, both original local archive hashes, all27+18 actual framework file/symlink bytes and the existing Alpine rootfs. No extra compiled source or framework files were found. See readonly-input-qualification.json and readonly-qualification-outcome.json.

The fixture oracle's first12 pure controls passed in ChatGPT scratch (tool chunk20c2fe, unittest0.005s); they open no sockets and invoke no engine. That draft run preceded the subsequent archive duplicate-member guard tightening. A final source-bound control receipt will be retained when the shared watchdog keys and launcher are fixed. This checkpoint does not label those12 controls as native or network evidence.

## Original network prerequisites

The original Guest/swiptermd startup includes network_setup in setup_guest. Its original network.c configures guest eth0,100.115.92.2 and the original gateway in the guest network namespace. The POC mode relies on that original setup; it does not configure a host network interface or replace the upstream network stack.

The authenticated rootfs archive contains BusyBox applet links for nc,od,printf,sleep andcat. Actual helper behavior remains subject to the forthcoming finite functional run. The driver binds only owned127.0.0.1 sockets; bind failure prevents the guest fixture phase.
