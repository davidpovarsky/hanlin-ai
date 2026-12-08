import subprocess,os,time,signal,errno,json,hashlib,base64,datetime
argv=['/Applications/Xcode_27.2.app/Contents/Developer/usr/bin/xcodebuild','-help']
env=dict(os.environ);env['DEVELOPER_DIR']='/Applications/Xcode_27.2.app/Contents/Developer'
t=time.monotonic();start=datetime.datetime.now(datetime.timezone.utc).isoformat()
child=None;out=b'';err=b'';signals=[];failure=None
def group_state():
 try:os.killpg(child.pid,0);return 'PRESENT'
 except OSError as e:return 'ABSENT_ESRCH' if e.errno==errno.ESRCH else 'INDETERMINATE_'+str(e.errno)
try:
 child=subprocess.Popen(argv,cwd='/tmp',env=env,stdin=subprocess.DEVNULL,stdout=subprocess.PIPE,stderr=subprocess.PIPE,start_new_session=True)
 out,err=child.communicate(timeout=8)
except subprocess.TimeoutExpired as e:
 failure='PUBLIC_HELP_TIMEOUT_8S';out=e.stdout or b'';err=e.stderr or b''
finally:
 if child is not None:
  child.poll()
  if group_state()=='PRESENT':
   os.killpg(child.pid,signal.SIGTERM);signals.append('SIGTERM_OWN_HELP_GROUP')
   try:out,err=child.communicate(timeout=0.5)
   except subprocess.TimeoutExpired:
    if group_state()=='PRESENT':os.killpg(child.pid,signal.SIGKILL);signals.append('SIGKILL_OWN_HELP_GROUP')
    try:out,err=child.communicate(timeout=1)
    except subprocess.TimeoutExpired:failure=(failure or '')+';OWN_HELP_NOT_DRAINED'
  child.poll()
record={'scope':'One public installed xcodebuild -help metadata query only','argv':argv,'uid':os.getuid(),'startedUTC':start,'seconds':time.monotonic()-t,'pid':child.pid if child else None,'returncode':child.returncode if child else None,'groupState':group_state() if child else None,'signals':signals,'failure':failure,'stdoutBytes':len(out),'stdoutSHA256':hashlib.sha256(out).hexdigest(),'stdoutBase64':base64.b64encode(out).decode(),'stderrBytes':len(err),'stderrSHA256':hashlib.sha256(err).hexdigest(),'stderrBase64':base64.b64encode(err).decode(),'resolve':False,'productBuild':False,'tests':False}
print(json.dumps(record))
