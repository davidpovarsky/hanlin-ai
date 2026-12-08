import concurrent.futures, datetime, hashlib, json, os, pathlib, shutil, subprocess, time
root=pathlib.Path("/Users/m1/builds/hanlin-linux-source-0804-ff770f81")
out=root/"docs/runtime/linux/official-producer-0804-20261208"
out.mkdir(parents=True,exist_ok=True)
status=subprocess.run(["git","status","--porcelain"],cwd=root,text=True,capture_output=True,timeout=10)
print(json.dumps({"controllerHead":subprocess.check_output(["git","rev-parse","HEAD"],cwd=root,text=True,timeout=10).strip(),"statusBefore":status.stdout,"gh":shutil.which("gh")}))
env=os.environ.copy()
for key in ("GH_DEBUG","GIT_TRACE","GIT_CURL_VERBOSE","GIT_TRACE_CURL","GH_HTTP_DEBUG"):
    env.pop(key,None)
items=[
("release-job", "/repos/swipt-automation/SwiptermKit/actions/jobs/147472243817"),
("attestations-libswipterm","/repos/swipt-automation/SwiptermKit/attestations/sha256:696058db22d4052f45a321d1fd4cdb937f4539b414ef519f2e9b09d4167a61e8"),
("attestations-kernel","/repos/swipt-automation/SwiptermKit/attestations/sha256:b257c5e38fc9f3b4650fcdaede7ef918ab527837d01e2dd4d1153e166cec104b")]
def one(item):
    name,endpoint=item
    began=datetime.datetime.now(datetime.timezone.utc).isoformat()
    cmd=[shutil.which("gh") or "gh","api","--include","-H","Accept: application/vnd.github+json","-H","X-GitHub-Api-Version: 2026-03-10",endpoint]
    try:
        p=subprocess.run(cmd,env=env,capture_output=True,timeout=20)
        data={"name":name,"endpoint":endpoint,"startedAt":began,"finishedAt":datetime.datetime.now(datetime.timezone.utc).isoformat(),"exitCode":p.returncode,
         "stdoutBytes":len(p.stdout),"stdoutSha256":hashlib.sha256(p.stdout).hexdigest(),"stderrBytes":len(p.stderr),"stderrSha256":hashlib.sha256(p.stderr).hexdigest(),
         "authentication":"existing gh CLI authentication; no token value queried or retained"}
        (out/(name+".http")).write_bytes(p.stdout)
        (out/(name+".stderr")).write_bytes(p.stderr)
        (out/(name+"-request.json")).write_text(json.dumps(data,indent=2)+"\n")
        # only HTTP status and parsed body on this bounded public-repository metadata request
        raw=p.stdout.decode("utf-8",errors="replace")
        body=raw.split("\r\n\r\n",1)[-1] if "\r\n\r\n" in raw else raw.split("\n\n",1)[-1]
        try: payload=json.loads(body)
        except Exception: payload={"unparsedPrefix":body[:400]}
        if name=="release-job" and "id" in payload:
            view={k:payload.get(k) for k in ["id","run_id","run_attempt","head_sha","status","conclusion","started_at","completed_at","name","labels","runner_id","runner_name","runner_group_id","runner_group_name","html_url"]}
        else: view=payload
        return {**data,"statusLine":raw.splitlines()[0] if raw else "", "body":view,"stderr":p.stderr.decode("utf-8",errors="replace")[:1000]}
    except subprocess.TimeoutExpired:
        return {"name":name,"endpoint":endpoint,"startedAt":began,"status":"TIMEOUT_20_SECONDS"}
with concurrent.futures.ThreadPoolExecutor(max_workers=3) as pool:
    results=list(pool.map(one,items))
(out/"api-collection.json").write_text(json.dumps(results,indent=2)+"\n")
print(json.dumps(results))
