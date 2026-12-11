# Native09 socket deadline classification

The actual 09 retry used a Python 3.9 socket timeout while transmitting its 25,970-byte frame. Python made `socket.timeout` an alias of built-in `TimeoutError` only in 3.10. The original worker classified only the built-in type, so that timeout was reported as a generic worker error. Official reference: https://docs.python.org/3/whatsnew/3.10.html#socket

This one-line change recognizes both documented types. It does not alter the 3 s request clock, 8 s freshness clock, one timeout retry, four metadata attempts, exact owned child cleanup, token/sequence validation, process identity, census, resource measurements, or native59 test cases. An ordinary permission, broken pipe, or other OS error remains fatal.

The new regression reproduced the actual type distinction through the original send seam: baseline one expected error and one pass; after the fix all seven selected new/affected tests actually passed. The regression shares original fixture helpers without inheriting duplicate test methods. Its two assertion bodies are identical to baseline. The real subprocess tests prove original timeout and child custody behavior; the type-compatible injected fault is not represented as a Darwin performance test.

This fixes classification only. Actual09 already consumed its one permitted retry, so the full native59 run would still abort. First collector timeout and cold retry socket transport latency remain under investigation. No native acceptance or automatic rerun is authorized by these results.
