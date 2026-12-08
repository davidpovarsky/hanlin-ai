import pathlib,hashlib,json,os,sys
runner=pathlib.Path('/Users/m1/builds/hanlin-linux-source-0804-ff770f81/docs/runtime/linux/security-source-0804-20261208/run-source-review.py')
spec=pathlib.Path('/Users/m1/builds/hanlin-linux-source-reachability-0804-ff770f81/spec-r1.json')
assert hashlib.sha256(runner.read_bytes()).hexdigest()=='5dbe2abdb58bdf19b53c0657279ca9e580294b71eb7bc7994bada731d5051d79'
assert hashlib.sha256(spec.read_bytes()).hexdigest()=='3dfb87d9b6920ee15644a65d4186fea7a31a62eccc4b0a8bb49e6a9bc447c377'
os.execv(sys.executable,[sys.executable,str(runner),'--spec',str(spec)])
