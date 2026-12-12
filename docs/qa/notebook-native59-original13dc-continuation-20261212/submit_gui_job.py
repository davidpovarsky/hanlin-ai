from pathlib import Path
import json,plistlib,re,subprocess,sys
d=Path(__file__).parent/'GUI'
d.mkdir(exist_ok=True)
name=sys.argv[1]
assert re.fullmatch(r'[a-z0-9-]+',name)
q=d/(name+'.plist')
assert not q.exists()
label='com.notebook.qa.1e6.'+name
q.write_bytes(plistlib.dumps({'Label':label,'ProgramArguments':sys.argv[2:],'RunAtLoad':True,'StandardErrorPath':str(d/(name+'.stderr')),'StandardOutPath':str(d/(name+'.stdout'))}))
subprocess.run(['/bin/launchctl','bootstrap','gui/501',str(q)],check=True)
print(label)
