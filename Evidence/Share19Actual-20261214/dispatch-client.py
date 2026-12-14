import os,json,socket,subprocess,datetime
import base64,hashlib,re,sys

# NEW thin API-client adaptation of SDK blob2542c9e; not recovered dispatcher278b6c5.
# Root binds exactly this line after source review and genuine publication.
BINDING = {"profile":"share17","expectedHead":"b4a8a2490f9ddb64a6cb2d7a1e6f14ab4a15d9a8","reviewedWorkflowGit":"bac69803ede916a5d1883881bf35a85412dd58e4"}
PROFILES = {
    "sdk_build_only": {"repository":"davidpovarsky/iTorahShortcutsKit","workflowID":450835152,"path":".github/workflows/validate-actions-lab.yml","ref":"main","inputs":{"run_runtime":False,"reuse_retained_products":False}},
    "sdk_reuse_only": {"repository":"davidpovarsky/iTorahShortcutsKit","workflowID":450835152,"path":".github/workflows/validate-actions-lab.yml","ref":"main","inputs":{"run_runtime":True,"reuse_retained_products":True}},
    "share17": {"repository":"davidpovarsky/hanlin-ai","workflowID":310046367,"path":".github/workflows/build-ios26-unsigned-ipa.yml","ref":"proposal/original-miniapp-audit-20261213-3be487f3","inputs":{"target_validation_group":"original_miniapp_audit","exact_test_selector":"HanlinMiniAppSharePortable17","testflight_upload":False}}
}
def now():
    return datetime.datetime.now(datetime.timezone.utc).isoformat()
def require(value,message):
    if not value:
        raise RuntimeError(message)
receipt = {"schema":"shortcuts-new-thin-workflow-api-client.v1","startedUTC":now(),"binding":BINDING,"calls":[],"postLaunchAttempted":False,"postProcessesStarted":0,"automaticRetry":False,"status":"NOT_ENTERED","productTestAcceptance":False}
def api(method,endpoint,body=None):
    argv = ["/usr/bin/gh","api","--hostname","github.com","--method",method,endpoint]
    if body is not None:
        argv += ["--input","-"]
    row = {"method":method,"endpoint":endpoint,"startedUTC":now(),"timeoutSeconds":15,"pid":None,"returnCode":None,"timedOut":False,"childReturned":False}
    receipt["calls"].append(row)
    if method == "POST":
        require(not receipt["postLaunchAttempted"],"second POST prohibited")
        receipt["postLaunchAttempted"] = True
    process = subprocess.Popen(argv,stdin=subprocess.PIPE if body is not None else subprocess.DEVNULL,stdout=subprocess.PIPE,stderr=subprocess.PIPE)
    row["pid"] = process.pid
    if method == "POST":
        receipt["postProcessesStarted"] += 1
    try:
        stdout,stderr = process.communicate(body,timeout=15)
    except subprocess.TimeoutExpired:
        row["timedOut"] = True
        try:
            process.kill()
        except ProcessLookupError:
            pass
        try:
            stdout,stderr = process.communicate(timeout=2)
        except subprocess.TimeoutExpired:
            row["finishedUTC"] = now()
            row["returnCode"] = process.poll()
            row["childReturned"] = row["returnCode"] is not None
            raise RuntimeError("API child return unresolved after timeout; no retry")
    row.update({"finishedUTC":now(),"returnCode":process.returncode,"childReturned":process.returncode is not None,"stdoutBytes":len(stdout),"stdoutSHA256":hashlib.sha256(stdout).hexdigest(),"stderr":stderr.decode("utf-8",errors="replace")})
    if method == "POST" or process.returncode != 0 or row["timedOut"]:
        row["stdout"] = stdout.decode("utf-8",errors="replace")
    require(not row["timedOut"],"API timeout; POST outcome may be unknown; no retry")
    require(process.returncode == 0,"API child failed; no retry")
    return stdout

exit_code = 1
try:
    require(__debug__,"optimized Python is not admitted")
    assert os.getuid()==999 and socket.gethostname()=="development-server"
    require(len(sys.argv)==1,"no command-line arguments accepted")
    require(not os.environ.get("GH_DEBUG"),"GH_DEBUG must be unset to avoid verbose authentication output")
    require(isinstance(BINDING,dict) and set(BINDING)=={"profile","expectedHead","reviewedWorkflowGit"},"unbound or invalid binding")
    require(isinstance(BINDING["profile"],str) and BINDING["profile"] in PROFILES,"unknown closed profile")
    for key in ("expectedHead","reviewedWorkflowGit"):
        require(isinstance(BINDING[key],str) and re.fullmatch(r"[0-9a-f]{40}",BINDING[key]) is not None,"invalid fixed Git identity")
    profile = PROFILES[BINDING["profile"]]
    receipt["request"] = dict(profile,expectedHead=BINDING["expectedHead"],reviewedWorkflowGit=BINDING["reviewedWorkflowGit"])
    prefix = "repos/" + profile["repository"]
    workflow = json.loads(api("GET",prefix+"/actions/workflows/"+str(profile["workflowID"])))
    require(workflow.get("id")==profile["workflowID"] and workflow.get("path")==profile["path"] and workflow.get("state")=="active","workflow identity/state mismatch")
    receipt["workflow"] = {key:workflow.get(key) for key in ("id","path","state")}
    content = json.loads(api("GET",prefix+"/contents/"+profile["path"]+"?ref="+BINDING["expectedHead"]))
    require(content.get("type")=="file" and content.get("path")==profile["path"] and content.get("encoding")=="base64" and content.get("sha")==BINDING["reviewedWorkflowGit"],"workflow contents metadata mismatch")
    raw = base64.b64decode("".join(content["content"].split()),validate=True)
    git = hashlib.sha1(b"blob "+str(len(raw)).encode("ascii")+b"\0"+raw).hexdigest()
    require(git==BINDING["reviewedWorkflowGit"] and content.get("size")==len(raw),"complete workflow byte identity mismatch")
    receipt["workflowBytes"] = {"git":git,"bytes":len(raw),"sha256":hashlib.sha256(raw).hexdigest(),"readAtCommit":BINDING["expectedHead"]}
    ref = json.loads(api("GET",prefix+"/git/ref/heads/"+profile["ref"]))
    require(ref.get("ref")=="refs/heads/"+profile["ref"] and ref.get("object",{}).get("type")=="commit" and ref["object"]["sha"]==BINDING["expectedHead"],"publication head moved or mismatched")
    receipt["headImmediatelyBeforePOST"] = {"ref":ref["ref"],"sha":ref["object"]["sha"],"verifiedUTC":now()}
    request = {"ref":profile["ref"],"inputs":profile["inputs"]}
    body = json.dumps(request,separators=(",",":")).encode("utf-8")
    receipt["requestBody"] = request
    receipt["requestBodySHA256"] = hashlib.sha256(body).hexdigest()
    response = api("POST",prefix+"/actions/workflows/"+str(profile["workflowID"])+"/dispatches",body)
    receipt["status"] = "REQUEST_ACCEPTED_RUN_RESULT_NOT_OBSERVED"
    receipt["response"] = None
    if response.strip():
        try:
            receipt["response"] = json.loads(response)
        except (ValueError,UnicodeDecodeError):
            receipt["responseParse"] = "UNPARSED_RESPONSE_RETAINED_IN_POST_STDOUT"
    exit_code = 0
except Exception as exc:
    receipt["error"] = type(exc).__name__ + ": " + str(exc)
    receipt["status"] = "POST_OUTCOME_UNQUALIFIED_NO_RETRY" if receipt["postProcessesStarted"] else "REFUSED_BEFORE_POST"
finally:
    receipt["finishedUTC"] = now()
    receipt["exitCode"] = exit_code
    print(json.dumps(receipt,ensure_ascii=True),flush=True)
raise SystemExit(exit_code)
