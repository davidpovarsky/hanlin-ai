# Controller cleanup fault checks

These are portable Linux Python process-control tests only. They do not count as Swift, AppIntents, system UI or product acceptance.

The control-flow fragment was read directly from native-routing-controller02.py (SHA85e3df44728749b9f1d652dbe5c6687fc05a28ce11f07aa5e7949ab71e31692c), from its started=time.time declaration through the end of the producer's finally cleanup. Only probe clock constants were shortened; production still uses240seconds.

Each case created a real isolated Python producer sleeping20seconds in a new process group. The diagnostic-timeout case used a real additional Python sleep process with subprocess.run(timeout=0.05), causing the actual TimeoutExpired path. The producer-timeout case used a0.2second deadline. The receipt-write case created an actual directory at RUNNING.json before the producer began so the original receipt write raised IsADirectoryError. The exact injected faults, producer PID, exit status, observer-drained flag and absent process group are retained in each RECONCILIATION.json. Each asserted a nonzero real producer exit, observer closure, absent group and the matching failure reason. No product source or product test assertion was changed.
