import pathlib,hashlib,os
p=pathlib.Path("/mnt/development/projects/evidence/hanlin-fullhost-response-native-3be487f3/project-graph-remaining22-source01/RUN.py")
assert hashlib.sha256(p.read_bytes()).hexdigest()=="08e982e5255e692d7a571c710d09c94b0013855b4f1250d503dd01c40878e4e2"
os.execv("/usr/bin/python3",["/usr/bin/python3","-B",str(p)])
