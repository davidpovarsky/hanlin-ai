import datetime,json,os,pathlib,resource,signal,time
ROOT=pathlib.Path("/mnt/development/projects/evidence/shortcuts-host48938887904-metadata-3be487f3-01")
PID=1611315
def timeout(signum,frame):
 raise TimeoutError("bounded readonly refusal closure exceeded10s")
def absent(call,identity):
 try:call(identity,0)
 except ProcessLookupError:return True
 except PermissionError:return False
 return False
signal.signal(signal.SIGALRM,timeout);signal.alarm(10)
assert os.getuid()==999
observations=[]
for index in range(2):
 observations.append({"observedAtUTC":datetime.datetime.now(datetime.timezone.utc).isoformat(),"pid":PID,"pgid":PID,"pidAbsent":absent(os.kill,PID),"pgidAbsent":absent(os.killpg,PID),"rootAbsent":not os.path.lexists(ROOT)})
 if index==0:time.sleep(0.4)
r={"schemaVersion":1,"kind":"CURRENT_HOST_METADATA_COLLECTOR_ENTRY_REFUSAL_READONLY_CLOSURE","collectorJob":"job_e5b78368e2f9","collectorSourceGit":"660c2c259d79b38a4eeec9645a7a12f8859bbf5c","collectorInputGit":"cc4f77ee4de0d53816eab4a3590adae4d7a39bf1","uid":os.getuid(),"root":str(ROOT),"observations":observations,"allKnownPidAndGroupAbsentTwice":all(x["pidAbsent"] and x["pgidAbsent"] for x in observations),"rootAbsentTwice":all(x["rootAbsent"] for x in observations),"childCreatedByCollector":False,"childAttribution":"complete original output and exact entry-failure source path; no child PID was created or recorded","targetMutation":False,"artifactGet":False,"metadataRecovery":False,"observerClosureClaim":False,"globalDescendantClosureClaim":False,"observerPeakRSSBytes":resource.getrusage(resource.RUSAGE_SELF).ru_maxrss*1024}
signal.alarm(0)
print(json.dumps(r),flush=True)
assert r["allKnownPidAndGroupAbsentTwice"] and r["rootAbsentTwice"]
