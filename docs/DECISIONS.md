## 2026-12-27 · Device enrollment at the gateway
Protect private tool output and writes from a disconnected host or agent. Read the
authority's current enrollment via authenticated OAuth introspection before dispatch
and again before releasing a result. Forbid cached responses. A second local registry
or trusting the host's namespace would diverge after account or device revocation.
A write already delivered cannot safely be replayed or assumed undone.
