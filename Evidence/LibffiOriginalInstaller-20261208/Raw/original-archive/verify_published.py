import sys, pathlib, importlib.util, json, hashlib, subprocess, stat, datetime
repo=pathlib.Path('/mnt/development/projects/worktrees/hanlin-native-artifact-libffi-3be487f3')
out=pathlib.Path(sys.argv[1]); original=repo/'Scripts/SDK/native_artifacts.py'
assert hashlib.sha256(original.read_bytes()).hexdigest()=='fad044e7a60c72a40c59795a83b4394dc163715122282054c8713c29265d9e3b'
spec=importlib.util.spec_from_file_location('original_native_artifacts',original); n=importlib.util.module_from_spec(spec);spec.loader.exec_module(n)
catalog=n.load_catalog(repo/'docs/native-artifacts.json');item=next(i for i in catalog['artifacts'] if i['target']=='Libffi')
archive=n.download(item,out/'cache');dest=out/'unpacked';dest.mkdir()
n.extract_verified(archive,item['checksum'],dest,item['root']);n.verify_framework_identity(dest/item['root'],item)
tree=subprocess.check_output(['git','ls-tree','-r','-z','65901ab12e170d140b6317a71a238f6a464bf895','--',item['installPath']],cwd=repo)
rows=[]
for raw in tree.split(b'\0'):
 if not raw:continue
 meta,name=raw.split(b'\t',1);mode,kind,oid=meta.split();path=name.decode();expected=subprocess.check_output(['git','cat-file','blob',oid.decode()],cwd=repo)
 p=dest/item['root']/pathlib.PurePosixPath(path).relative_to(item['installPath']);actual=p.read_bytes()
 rows.append({'path':path,'gitBlob':oid.decode(),'gitMode':mode.decode(),'archiveMode':oct(stat.S_IMODE(p.lstat().st_mode)),'symlink':p.is_symlink(),'expectedSHA256':hashlib.sha256(expected).hexdigest(),'actualSHA256':hashlib.sha256(actual).hexdigest(),'bytesMatch':actual==expected,'modeMatch':stat.S_IMODE(p.lstat().st_mode)==(0o755 if mode==b'100755' else 0o644)})
report={'atUTC':datetime.datetime.now(datetime.timezone.utc).isoformat(),'scope':'ORIGINAL_PUBLISHED_ARCHIVE_READ_ONLY_GCP_EXTRACTION_NO_INSTALL','sourceCommit':'65901ab12e170d140b6317a71a238f6a464bf895','archive':str(archive),'archiveBytes':archive.stat().st_size,'archiveSHA256':n.digest(archive),'originalInstallerSHA256':n.digest(original),'catalogSHA256':n.digest(repo/'docs/native-artifacts.json'),'nativeSlicesVerified':item['libraries'],'trackedFiles':rows,'allTrackedPreserved':all(x['bytesMatch'] and x['modeMatch'] and not x['symlink'] for x in rows)}
(out/'ARCHIVE-VERIFICATION.json').write_text(json.dumps(report,indent=2)+'\n');print(json.dumps(report));sys.exit(0 if report['allTrackedPreserved'] else 2)
