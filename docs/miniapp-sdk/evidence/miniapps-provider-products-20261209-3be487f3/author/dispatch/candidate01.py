import pathlib,hashlib,os
p=pathlib.Path("/mnt/development/projects/evidence/hanlin-fullhost-response-native-3be487f3/miniapps-provider-product-projection-source01/driver-source01/RUN.py")
assert hashlib.sha256(p.read_bytes()).hexdigest()=="4002156666527dcc814e7b7a4dc093d87ed0301e8e86971fb66ecde9cdbe6f8c"
os.execve("/usr/bin/python3",["/usr/bin/python3","-B",str(p),"candidate01"],dict(os.environ))
