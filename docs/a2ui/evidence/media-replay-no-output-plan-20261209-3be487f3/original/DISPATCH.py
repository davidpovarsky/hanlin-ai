import pathlib,hashlib,os,json
D=pathlib.Path("/mnt/development/projects/evidence/hanlin-fullhost-response-native-3be487f3/presentation-media-taskworkspace-pending-source01/no-output-plan01")
p=D/"RUN.py";assert hashlib.sha256(p.read_bytes()).hexdigest()=="498c0eeb6a2baf78327a58ed674602bc38081085864fbf4ab91ea00e86126f81"
b=D/"DRIVER-BINDING02.json";assert hashlib.sha256(b.read_bytes()).hexdigest()=="5fba8cecf688ddc1f2f9594fe4f45f097b2028759dd9147191bb0b40a8a833cb"
assert not (D/"execution01").exists()
os.execv("/usr/bin/python3",["/usr/bin/python3","-B",str(p)])
