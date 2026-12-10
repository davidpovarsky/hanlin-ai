from pathlib import Path
import subprocess,sys,os,ast,json,hashlib,stat,shutil,datetime
root=Path(sys.argv[1]);repo=Path('/mnt/development/projects/worktrees/hanlin-native-artifact-libffi-3be487f3');rev='65901ab12e170d140b6317a71a238f6a464bf895';source=root/'source';source.mkdir()
script=repo/'Scripts/SDK/native_artifacts.py';assert hashlib.sha256(script.read_bytes()).hexdigest()=='2e608da621da4205e738d75bd9143ef1164183db85acf4220bdd099603cd6570'
inputs=next(ast.literal_eval(n.value) for n in ast.parse(script.read_text()).body if isinstance(n,ast.Assign) and any(isinstance(t,ast.Name) and t.id=='INPUTS' for t in n.targets))
catalog=json.loads((repo/'docs/native-artifacts.json').read_text());item=next(x for x in catalog['artifacts'] if x['target']=='Libffi')
names=[*inputs,'docs/native-artifacts.json']
tracked=subprocess.check_output(['git','ls-tree','-r','--name-only',rev,'--',item['installPath']],cwd=repo,text=True).splitlines()
names+=tracked;rows=[]
for name in names:
 b=subprocess.check_output(['git','show',rev+':'+name],cwd=repo);entry=subprocess.check_output(['git','ls-tree',rev,'--',name],cwd=repo).split()[0]
 p=source/name;p.parent.mkdir(parents=True,exist_ok=True);p.write_bytes(b);p.chmod(0o755 if entry==b'100755' else 0o644);rows.append({'path':name,'bytes':len(b),'sha256':hashlib.sha256(b).hexdigest(),'mode':oct(stat.S_IMODE(p.stat().st_mode)),'source':'Git '+rev})
p=source/'Scripts/SDK/native_artifacts.py';p.parent.mkdir(parents=True,exist_ok=True);p.write_bytes(script.read_bytes());p.chmod(0o755)
rows.append({'path':str(p.relative_to(source)),'bytes':p.stat().st_size,'sha256':hashlib.sha256(p.read_bytes()).hexdigest(),'mode':'0o755','source':'reviewed candidate01'})
# Match the real observed Mac scaffold directory permissions; preserve all files above.
dest=source/item['installPath']
for p in [dest,*(q for q in dest.rglob('*') if q.is_dir())]:p.chmod(0o755)
commands=[]
def run(argv,limit=10):
 q=subprocess.run(argv,cwd=source,capture_output=True,text=True,timeout=limit)
 index=len(commands);(root/f'{index:02d}.stdout').write_text(q.stdout);(root/f'{index:02d}.stderr').write_text(q.stderr)
 commands.append({'argv':argv,'exit':q.returncode,'stdout':q.stdout,'stderr':q.stderr})
 if q.returncode:raise RuntimeError('Command failed: '+str(argv)+': '+q.stderr)
 return q.stdout
run(['git','init','-b','fixture'])
run(['git','add','.'])
run(['git','-c','user.name=ChatGPT','-c','user.email=noreply@openai.com','commit','-m','Exact declared inputs and pristine tracked Libffi test fixture'])
fixture_revision=run(['git','rev-parse','HEAD']).strip()
archive=Path('/mnt/development/projects/evidence/hanlin-fullhost-response-native-3be487f3/libffi-original-verification01/cache')/(item['checksum']+'-'+item['archive'])
assert hashlib.sha256(archive.read_bytes()).hexdigest()==item['checksum'] and archive.stat().st_size==item['bytes']
cache=root/'cache';cache.mkdir();shutil.copyfile(archive,cache/archive.name)
cli=['/usr/bin/python3','Scripts/SDK/native_artifacts.py']
run(cli+['install','--catalog','docs/native-artifacts.json','--root','.', '--cache',str(cache),'--targets','Libffi','--without-host-support'])
verified=json.loads(run(cli+['verify-source','--catalog','docs/native-artifacts.json','--root','.','--targets','Libffi','--without-host-support']))
inventory=json.loads(run(cli+['inventory','--root','.']))
run(['git','diff','--exit-code','HEAD'])
after=[]
for row in rows:
 p=source/row['path'];actual={'path':row['path'],'bytes':p.stat().st_size,'sha256':hashlib.sha256(p.read_bytes()).hexdigest(),'mode':oct(stat.S_IMODE(p.stat().st_mode))}
 assert all(actual[k]==row[k] for k in ['path','bytes','sha256','mode']),row['path']
 after.append(actual)
receipt=source/'.hanlin-sdk/native-artifacts-installed.json';receipt_data=json.loads(receipt.read_text())
assert receipt_data['paths']=={item['installPath']:item['checksum']}
assert verified['selectedRecords']==['Libffi'] and verified['declaredPreparationInputs']==16 and verified['sourceCommit']==fixture_revision
assert 'Libffi' in inventory['availableTargets'] and len(inventory['missingTargets'])==14
result={'atUTC':datetime.datetime.now(datetime.timezone.utc).isoformat(),'scope':'ONE_REAL_PUBLISHED_LIBFFI_INSTALL_IN_DISPOSABLE_GCP_GIT_FIXTURE_NOT_MAC_S2','status':'PASS','originalSourceCommit':rev,'fixtureGitCommit':fixture_revision,'installerSHA256':hashlib.sha256(script.read_bytes()).hexdigest(),'catalogSHA256':hashlib.sha256((source/'docs/native-artifacts.json').read_bytes()).hexdigest(),'archiveSHA256':item['checksum'],'archiveBytes':item['bytes'],'before':rows,'after':after,'originalSourceFilesPreserved':True,'originalDeclaredInputs':16,'libraries':item['libraries'],'originalVerifySource':verified,'originalInventory':inventory,'receipt':receipt_data,'receiptSHA256':hashlib.sha256(receipt.read_bytes()).hexdigest(),'commands':commands,'macInstall':False,'nativeCompilation':False,'nativeRuntime':False}
(root/'REPORT.json').write_text(json.dumps(result,indent=2)+'\n')
print(json.dumps({'status':'PASS','scope':result['scope'],'reportSHA256':hashlib.sha256((root/'REPORT.json').read_bytes()).hexdigest(),'declaredInputs':16,'preservedSourceFiles':len(rows),'commands':len(commands),'archiveSHA256':item['checksum'],'archiveBytes':item['bytes'],'other14TargetsMissing':True}))
