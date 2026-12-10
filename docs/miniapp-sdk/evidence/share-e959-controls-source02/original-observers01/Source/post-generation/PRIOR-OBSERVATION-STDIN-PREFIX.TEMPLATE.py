# Data-only proof injection before the exact reviewed operational source.
# No file, process, manager, probe or native operation occurs in this prefix.
import sys as _bound_sys, base64 as _bound_base64, hashlib as _bound_hashlib
_bound_proof_base64 = None
_bound_proof_sha256 = None
_bound_proof_bytes = None
_bound_proof_limit = 1048576
assert isinstance(_bound_proof_base64, str) and isinstance(_bound_proof_sha256, str)
assert type(_bound_proof_bytes) is int and 0 < _bound_proof_bytes <= _bound_proof_limit
assert len(_bound_proof_base64) <= 4*((_bound_proof_limit+2)//3)
_bound_proof_raw = _bound_base64.b64decode(_bound_proof_base64, validate=True)
assert len(_bound_proof_raw) == _bound_proof_bytes
assert _bound_hashlib.sha256(_bound_proof_raw).hexdigest() == _bound_proof_sha256
assert _bound_sys.argv.count('--proofs-sha256') == 1
_bound_proof_index = _bound_sys.argv.index('--proofs-sha256')
assert _bound_proof_index + 1 < len(_bound_sys.argv)
assert _bound_sys.argv[_bound_proof_index + 1] == _bound_proof_sha256
del _bound_sys.argv[_bound_proof_index:_bound_proof_index + 2]
assert '--prior-observation-base64' not in _bound_sys.argv
_bound_sys.argv.extend(['--prior-observation-base64', _bound_proof_base64])
del _bound_proof_raw
