import hashlib,pathlib,resource,runpy
p=pathlib.Path('/mnt/development/projects/evidence/hanlin-shortcuts-request-file-3be487f3/expo-publication-loader-source01/DRIVER-BASELINE.py')
assert hashlib.sha256(p.read_bytes()).hexdigest()=='ec8ab7ad54c2e47d802c615e9de5d3708c5f6d45019280dff42db6e9f8ac7d65'
resource.setrlimit(resource.RLIMIT_FSIZE,(8388608,8388608))
runpy.run_path(str(p),run_name='__main__')
