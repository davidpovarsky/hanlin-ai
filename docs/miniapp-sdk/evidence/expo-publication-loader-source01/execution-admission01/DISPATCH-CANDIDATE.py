import hashlib,pathlib,resource,runpy
p=pathlib.Path('/mnt/development/projects/evidence/hanlin-shortcuts-request-file-3be487f3/expo-publication-loader-source01/DRIVER-CANDIDATE.py')
assert hashlib.sha256(p.read_bytes()).hexdigest()=='dbc357c5a1b79e81b085fb7124c9a15584d5112e1168bdc3ff7dace15db1b853'
resource.setrlimit(resource.RLIMIT_FSIZE,(8388608,8388608))
runpy.run_path(str(p),run_name='__main__')
