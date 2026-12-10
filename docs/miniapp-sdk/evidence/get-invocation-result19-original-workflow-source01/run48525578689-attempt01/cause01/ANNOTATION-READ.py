import datetime,hashlib,json,resource,subprocess,time
argv=['/usr/bin/sudo','-n','-u','ubuntu','/usr/bin/gh','api','repos/davidpovarsky/hanlin-ai/check-runs/149079338079/annotations']
started=datetime.datetime.now(datetime.timezone.utc).isoformat()
t=time.monotonic()
p=subprocess.run(argv,capture_output=True,timeout=20)
out=p.stdout
err=p.stderr
print(json.dumps({'argv':argv,'startedAtUTC':started,'finishedAtUTC':datetime.datetime.now(datetime.timezone.utc).isoformat(),'elapsedSeconds':time.monotonic()-t,'returncode':p.returncode,'stdoutBytes':len(out),'stdoutSHA256':hashlib.sha256(out).hexdigest(),'stdout':out.decode('utf-8'),'stderrBytes':len(err),'stderrSHA256':hashlib.sha256(err).hexdigest(),'stderr':err.decode('utf-8'),'childMaxRSSKiB':resource.getrusage(resource.RUSAGE_CHILDREN).ru_maxrss},ensure_ascii=False,separators=(',',':')))
