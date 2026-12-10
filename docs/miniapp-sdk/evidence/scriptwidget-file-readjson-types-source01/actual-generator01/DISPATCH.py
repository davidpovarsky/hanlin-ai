import os,pathlib,hashlib,sys
p=pathlib.Path('/mnt/development/projects/evidence/hanlin-fullhost-response-native-3be487f3/scriptwidget-file-readjson-types-source01/DriverSource/RUN.py')
assert hashlib.sha256(p.read_bytes()).hexdigest()=='b46b9b8757ef4b919bb0963605a48de0ef335e39649ff299da4085cb7363a765'
os.execv(sys.executable,[sys.executable,str(p),'generator'])
