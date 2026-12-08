import pathlib,sys,os,json,hashlib,datetime,time,traceback,importlib.util
sys.dont_write_bytecode=True
root=pathlib.Path("/Users/m1/builds/hanlin-rich-state-7e906-3be487f3/native-reuse-attempt01")
scope=root/"observer-readonly02"
candidate=scope/"owned_workers.py"
expected="4004d7845ef7843e49508d8286088bb6633852a55c35be1fa720df2f59574b73"
assert hashlib.sha256(candidate.read_bytes()).hexdigest()==expected
out=scope/"RESULT.json";assert not out.exists()
original=root/"controller-lookup02/owned_workers.py"
assert hashlib.sha256(original.read_bytes()).hexdigest()=="a76808abb1c4b418d4aef4336b28239a49e46b7633e1c1d090c98a503e76212d"
spec=importlib.util.spec_from_file_location("read_only_candidate",candidate)
m=importlib.util.module_from_spec(spec);spec.loader.exec_module(m)
started=time.clock_gettime(time.CLOCK_MONOTONIC)
record={"startedAtUTC":datetime.datetime.now(datetime.timezone.utc).isoformat(),
"scope":"One actual read-only public-ps observation. This diagnostic caller PID is explicitly selected to exercise both real queries; it is not a compiler or an owned-worker cleanup test.",
"candidateSHA256":expected,"diagnosticCallerPID":os.getpid(),"diagnosticCallerUID":os.getuid(),
"originalControlApplied":False,"nativeCompilerInvocations":0,"native19CasesExecuted":0,"deviceActions":0,
"controlUnitEvidenceSHA256":"bb78b13ff56c4b18dd893938e696c048fa2071c255943be36299962112182a03",
"sourcePeerReviewSHA256":"01f80685a5cdb00129de25602f68fc4b668d20ea6367c0cb502b18f5a8450b5b"}
try:
    rows=m.read_rows(known_pids=(os.getpid(),))
    caller=[r for r in rows if r["pid"]==os.getpid()]
    assert len(caller)==1 and caller[0]["uid"]==os.getuid() and caller[0]["command"]
    record.update(status="READ_ONLY_OS_OBSERVATION_RETURNED",returnedIdentityRows=len(rows),
                  returnedRowsWithArguments=sum(bool(r["command"]) for r in rows),callerIdentity=caller[0],
                  observedOwnCompilerMatches=[r for r in rows if m.owned_output(r,root)])
except BaseException as exc:
    record.update(status="READ_ONLY_OS_OBSERVATION_FAILED",errorType=type(exc).__name__,
                  error=str(exc),traceback=traceback.format_exc())
record["observationSeconds"]=time.clock_gettime(time.CLOCK_MONOTONIC)-started
record["originalControlSHA256After"]=hashlib.sha256(original.read_bytes()).hexdigest()
record["candidateSHA256After"]=hashlib.sha256(candidate.read_bytes()).hexdigest()
if record["originalControlSHA256After"]!="a76808abb1c4b418d4aef4336b28239a49e46b7633e1c1d090c98a503e76212d" or record["candidateSHA256After"]!=expected:
    record.update(status="READ_ONLY_OS_OBSERVATION_FAILED",errorType="SourceFenceMismatch",error="Observer or original control changed during observation")
record["finishedAtUTC"]=datetime.datetime.now(datetime.timezone.utc).isoformat()
b=(json.dumps(record,indent=2)+"\n").encode();out.write_bytes(b)
print(json.dumps({"path":str(out),"sha256":hashlib.sha256(b).hexdigest(),"record":record}))
sys.exit(0 if record["status"]=="READ_ONLY_OS_OBSERVATION_RETURNED" else 1)
