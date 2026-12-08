# Independent pre-execution review corrections

These corrections follow the read-only review by /root/quality_upstream of proposal9ddd2787ba3d44c125b6605688e036793a3b6888. No VMM build or guest boot has occurred.

1. The expected read-only write failure now redirects stderr before attempting the read-only open. This prevents the expected shell diagnostic from invalidating the exact PTY-output check. The original canonical native workload is unchanged.
2. Loopback receipts explicitly bind only fixture port38465 TCP/UDP forwarding to false. They state network_confinement_proven=false. No all-port forwarding or outbound-network confinement is inferred.
3. Cleanup guards the leader's poll/getpgid/signal race. Leader disappearance does not skip separately observed descendants in other sessions. Matching owned ancestry is frozen before a final snapshot, and a bounded post-SIGKILL PID/start-identity recheck records remaining identities. Persistent remnants fail cleanup. No unmatched process is eligible for a signal.
4. The original full two-asset spec, published manifest, public release metadata and both ZIP container hashes remain mandatory. The unchanged existing consumed-identity helper receives a documented LibSwipterm-only extraction projection for this SwiptermKit-only consumer. An unused framework need not be extracted by SwiftPM. Native-kernel absence still requires actual binary/link-map/symbol proof; missing extraction never substitutes for that proof.
5. The shared guarded_invoke helper accepts optional limits only when they tighten allocation/RSS caps or increase the free-space reserve. Its default VMM budget is unchanged. This permits another caller to reuse the same reviewed process ownership code with stricter caps without creating another watchdog.

## Actual validation

30 affected pure controls executed and passed at15:30:44UTC:25 receipt controls and5 cleanup/limit controls. The new cleanup race and persistent-child controls mock process tables/signals; they perform no host process signalling or guest execution. Raw stdout/stderr and source hashes are retained in review-corrections-controls.json.

Five prior OwnershipControls passes are REUSED_VERIFIED_PASS from9ddd2787ba3d44c125b6605688e036793a3b6888. The test class, synthetic process fixture, ancestry helper and original invoke implementation have byte-equivalent ASTs; their hashes and original raw result are retained. They are not reported as freshly rerun. Total distinct controls:35. These controls are not engine, product, security, device or distribution acceptance.

The original input-authentication and dry-run receipts remain immutable. The private input closure rehashes13 owned files and sets them read-only. No shared source/rootfs/framework files were changed. The launcher hook, default native Package.swift and canonical native main.swift are unchanged by this corrective commit.
