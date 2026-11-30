def completed_host_policy(value):
    """Bind the one failed441 run's successful original199 command, never its aggregate."""
    refresh = host_refresh_policy(value)
    selected = value["preparationEvidenceReuse"]["completedHostReuse"]
    require(selected["schema"] == "hanlin-original-host441-reuse-v1"
            and selected["origin"] == {
                "repository": "davidpovarsky/hanlin-ai", "runID": "46464161362", "runAttempt": "2",
                "jobID": 142022329360, "workflowID": 419196373,
                "sourceCommit": "441b0cb4ca01e4bbd4db477cb5ca9e68a514f868",
                "sourceTree": "07ef07fb106c7f17ecdccf4c70ba9c7dcc8c4c51",
                "parent": "48a0f040c6fa9c63c6c81946dee8586da55b3339",
                "overall": "FAIL", "host": "EXECUTED_PASS", "paired": "NOT_RUN"}
            and selected["artifact"]["id"] == 15402863731
            and selected["artifact"]["name"] == "app-split-46464161362"
            and selected["artifact"]["bytes"] == 234618057
            and selected["artifact"]["sha256"] ==
                "c3d74f42f5cd110ffb083b73b5656a8b47c36b6997c869c9eab398a784f6ce8d"
            and selected["hostArchive"] == {
                "bytes": 81951109,
                "sha256": "a443719925fc6089eb9b81b5d338d3d2cbb07e21b688032b41d7a1eb4a214cf7"}
            and selected["sourceInputCount"] == 151 and selected["sdkSourceInputCount"] == 404
            and selected["sourceInputSHA256"] ==
                "51929eda52d31bce18601044f8311e8247bc1e3623e67b19c8d9f7d2aed2fdbb"
            and selected["sdkInputSHA256"] ==
                "0e93d8c8de9a684e9d3e65abf471b48616ece3c1193369a8f40a616d78807363"
            and selected["counts"] == refresh["counts"] == {"host": 191, "lifecycle": 7, "relocatedCLI": 1}
            and selected["transport"] == {
                "apiGETs": 4, "maximumTokenFreeStorageRedirects": 1, "maximumHTTPRequests": 5,
                "ownerCalls": 1, "childCommands": 0, "seconds": 600,
                "metadataBytes": 1048576, "packedBytes": 268435456,
                "expandedBytes": 536870912, "memberBytes": 134217728,
                "retainedBytes": 134217728},
            "Only the exact closed441 Host originals and finite transport are admissible")
    names = {
        "app-split-evidence/composition-restore.receipt.json",
        "app-split-evidence/composition-restore-current-original-host191.command.json",
        "app-split-evidence/composition-restore-current-original-host191.log",
        "app-split-evidence/composition-restore-current-original-host191.descendants.jsonl",
        "app-split-evidence/composition-restore-original-host-refreshed-complete-native-export.command.json",
        "app-split-evidence/composition-restore-original-host-refreshed-complete-native-export.log",
        "app-split-evidence/host-test-evidence.json", "app-split-evidence/host-tests-current.log",
        "app-split-evidence/package-lifecycle.log", "app-split-evidence/miniapp-cli-relocation.log",
        "app-split-evidence/sdk-mini-composition-workflow-outcomes.json",
        "runtime-host/RuntimeHostResources.zip", "runtime-host/host-metadata.json",
        "runtime-host/runtime-host.sha256",
    }
    require(set(selected["originalMemberPins"]) == names
            and {key: selected["originalMemberPins"]["runtime-host/RuntimeHostResources.zip"][key]
                 for key in ("bytes", "sha256")} == selected["hostArchive"]
            and selected["artifact"]["inventory"]["members"] == 449
            and selected["artifact"]["inventory"]["uncompressedBytes"] == 272477227
            and set(selected["packedDocumentPins"]) ==
                set(value["generatedEffectiveInputs"]["preparedDocumentationPaths"]),
            "The complete origin and finite selected original roles changed")
    return selected


def join_completed_host_preparation_source(current, historical, value, head):
    selected = completed_host_policy(value)
    previous = current["completedHostPredecessor"]
    require({key: previous[key] for key in ("commit", "tree", "parent")} == {
                "commit": selected["origin"]["sourceCommit"],
                "tree": selected["origin"]["sourceTree"], "parent": selected["origin"]["parent"]}
            and "completedHostPredecessor" not in previous,
            "The actual failed441 source must remain a distinct complete predecessor")
    join_host_refresh_preparation_source(previous, historical, value, previous["commit"])
    require(set(current) == set(previous) | {"completedHostPredecessor"}
            and current["commit"] == head and current["commit"] != previous["commit"]
            and re.fullmatch(r"[0-9a-f]{40}", current["tree"])
            and current["parent"] == previous["commit"],
            "Completed Host adoption requires the exact direct441 child")
    for key in set(previous) - {"commit", "tree", "parent"}:
        require(current[key] == previous[key], "An original source lineage field changed: " + key)


def completed_host_root():
    evidence = physical(Path(os.environ["SPLIT_EVIDENCE"]))
    require(evidence == ROOT / "build/app-split-evidence", "Fixed current evidence root required")
    return physical(evidence / "host441-original-46464161362-2")


def completed_host_original(name, selected):
    require(name in selected["originalMemberPins"], "Undeclared completed Host original")
    return physical(completed_host_root() / "originals" / name)


def restore_completed_host_originals():
    """Four explicit API GETs, one optional token-free storage hop; no child or test."""
    import urllib.error
    import urllib.parse
    import urllib.request

    value, cfg = configuration()
    selected = completed_host_policy(value)
    origin, pin, bounds = selected["origin"], selected["artifact"], selected["transport"]
    require(os.environ.get("GITHUB_REPOSITORY") == origin["repository"],
            "Only the existing same-repository workflow credential may read the original")
    token = os.environ.get("GH_TOKEN")
    require(isinstance(token, str) and token and "\n" not in token and "\r" not in token,
            "The normal same-repository workflow token is absent")
    require(shutil.disk_usage(ROOT).free >= 1024**3 + bounds["packedBytes"] + bounds["retainedBytes"],
            "Original live floor plus the complete bounded transport retention must fit before custody")
    root = completed_host_root()
    require(not root.exists(), "Completed Host original custody must be fresh")
    root.mkdir(mode=0o700)
    private = physical(Path(os.environ["RUNNER_TEMP"]).resolve() /
        ("hanlin-preparation-adoption-" + os.environ["GITHUB_RUN_ID"] + "-" + os.environ["GITHUB_RUN_ATTEMPT"]))
    require(private.is_dir() and private.stat().st_uid == os.geteuid()
            and private.stat().st_dev == ROOT.stat().st_dev, "The original owned preparation root is absent")
    archive_path = physical(private / "completed-host441.original.zip")
    require(not archive_path.exists(), "Completed Host artifact must not be downloaded twice")
    started = time.monotonic()
    deadline = started + bounds["seconds"]
    requests, api_gets, redirects = [], 0, 0
    result = {"schema": "hanlin-host441-original-transport-v1", "status": "RUNNING",
        "origin": origin, "httpRequests": requests, "apiGETs": 0, "storageRedirects": 0,
        "childCommands": 0, "testsExecuted": 0, "failure": None}

    def current():
        live()
        require(time.monotonic() < deadline, "Completed Host transport deadline expired")

    class NoRedirect(urllib.request.HTTPRedirectHandler):
        def redirect_request(self, request, response, code, message, headers, location):
            return None

    opener = urllib.request.build_opener(urllib.request.ProxyHandler({}), NoRedirect())

    def request(url, *, api, role):
        nonlocal api_gets
        current()
        parsed = urllib.parse.urlsplit(url)
        require(parsed.scheme == "https" and parsed.port in (None, 443)
                and parsed.username is None and parsed.password is None and not parsed.fragment,
                "Original transport endpoint identity differs")
        if api:
            require(parsed.hostname == "api.github.com"
                    and parsed.path.startswith("/repos/" + origin["repository"] + "/actions/"),
                    "Only the exact same-repository Actions endpoint is allowed")
            api_gets += 1
            require(api_gets <= 4, "Original API request budget exceeded")
        else:
            require(parsed.hostname is not None
                    and (re.fullmatch(r"[a-z0-9-]+\.blob\.core\.windows\.net", parsed.hostname)
                         or parsed.hostname == "results-receiver.actions.githubusercontent.com"),
                    "Unexpected Actions artifact storage host")
        require(len(requests) < bounds["maximumHTTPRequests"], "Transport HTTP request bound exceeded")
        headers = {"User-Agent": "hanlin-original-host441-custody", "Accept": "application/vnd.github+json"}
        if api:
            headers["Authorization"] = "Bearer " + token
            headers["X-GitHub-Api-Version"] = "2022-11-28"
        else:
            headers["Accept"] = "application/octet-stream"
        observation = {"role": role, "method": "GET", "host": parsed.hostname,
            "apiPath": parsed.path + ("?" + parsed.query if parsed.query else "") if api else None,
            "authorizationSent": api, "status": None}
        requests.append(observation)
        try:
            response = opener.open(urllib.request.Request(url, headers=headers, method="GET"),
                                   timeout=max(0.1, min(60, deadline - time.monotonic())))
        except urllib.error.HTTPError as error:
            response = error
        except Exception as error:
            observation["errorType"] = type(error).__name__
            raise ValueError("Original transport request failed; see bounded status record") from None
        observation["status"] = response.status
        return response, observation

    def retain_response(response, observation, destination, maximum, expected=None):
        current()
        require(response.status == 200, "Original transport response is not HTTP200")
        length = response.headers.get("Content-Length")
        if length is not None:
            require(length.isdecimal() and int(length) <= maximum
                    and (expected is None or int(length) == expected["bytes"]),
                    "Original response length differs")
        require(not destination.exists(), "Create-only original response already exists")
        count, digest = 0, hashlib.sha256()
        with destination.open("xb") as output:
            os.fchmod(output.fileno(), 0o600)
            while True:
                current()
                block = response.read(min(1024**2, maximum - count + 1))
                if not block:
                    break
                count += len(block)
                require(count <= maximum, "Original response body exceeds its bound")
                output.write(block)
                digest.update(block)
            output.flush()
            os.fsync(output.fileno())
        reference = {"bytes": count, "sha256": digest.hexdigest()}
        require((length is None or count == int(length))
                and (expected is None or reference == expected), "Whole original response differs")
        observation["original"] = ref(destination, maximum)
        return observation["original"]

    try:
        base = "https://api.github.com/repos/" + origin["repository"] + "/actions/"
        roles = (("run", "runs/" + origin["runID"]),
                 ("jobs", "runs/" + origin["runID"] + "/attempts/2/jobs?per_page=100"),
                 ("artifact", "artifacts/" + str(pin["id"])))
        originals = {}
        for role, suffix in roles:
            response, observation = request(base + suffix, api=True, role=role)
            with response:
                originals[role] = retain_response(response, observation, root / (role + ".original.json"),
                                                   bounds["metadataBytes"])
        run, jobs, artifact = [json.loads(checked(originals[name]["path"], originals[name], bounds["metadataBytes"]))
                               for name in ("run", "jobs", "artifact")]
        picked = [row for row in jobs["jobs"] if row["id"] == origin["jobID"]]
        require(run["id"] == int(origin["runID"]) and run["run_attempt"] == 2
                and run["workflow_id"] == origin["workflowID"] and run["head_sha"] == origin["sourceCommit"]
                and run["head_repository"]["full_name"] == origin["repository"]
                and run["status"] == "completed" and run["conclusion"] == "failure"
                and jobs["total_count"] == len(jobs["jobs"]) and len(picked) == 1
                and picked[0]["run_id"] == int(origin["runID"]) and picked[0]["run_attempt"] == 2
                and picked[0]["head_sha"] == origin["sourceCommit"] and picked[0]["runner_id"] > 0
                and picked[0]["status"] == "completed" and picked[0]["conclusion"] == "failure",
                "Literal failed441 attempt2/job must remain the successful Host origin")
        require(artifact["id"] == pin["id"] and artifact["name"] == pin["name"]
                and artifact["size_in_bytes"] == pin["bytes"] and artifact["expired"] is False
                and artifact["digest"] == "sha256:" + pin["sha256"]
                and artifact["workflow_run"]["id"] == int(origin["runID"])
                and artifact["workflow_run"]["head_sha"] == origin["sourceCommit"],
                "Exact original441 artifact identity differs")
        response, observation = request(base + "artifacts/" + str(pin["id"]) + "/zip", api=True, role="zip")
        if response.status == 302:
            with response:
                location = response.headers.get("Location")
                require(isinstance(location, str) and location, "Original artifact redirect is absent")
            redirects += 1
            require(redirects <= bounds["maximumTokenFreeStorageRedirects"], "Artifact redirect bound exceeded")
            response, observation = request(location, api=False, role="zip-storage")
        with response:
            archive_ref = retain_response(response, observation, archive_path, bounds["packedBytes"],
                {key: pin[key] for key in ("bytes", "sha256")})
        before = stable(archive_path.stat())
        inventory, retained, expanded, retained_bytes, seen, folded = [], [], 0, 0, set(), set()
        with zipfile.ZipFile(archive_path) as archive:
            infos = archive.infolist()
            require(len(infos) == 449, "Original441 complete ZIP membership differs")
            for item in infos:
                current()
                name, mode = item.filename, item.external_attr >> 16
                path = PurePosixPath(name)
                require(name and not path.is_absolute() and "\\" not in name
                        and str(path) == name.rstrip("/")
                        and all(part not in ("", ".", "..") for part in name.rstrip("/").split("/"))
                        and name not in seen and name.casefold() not in folded and not item.flag_bits & 1
                        and stat.S_IFMT(mode) in (0, stat.S_IFREG, stat.S_IFDIR)
                        and 0 <= item.file_size <= bounds["memberBytes"]
                        and (not item.is_dir() or item.file_size == 0), "Original441 ZIP member refused")
                seen.add(name); folded.add(name.casefold()); expanded += item.file_size
                require(expanded <= bounds["expandedBytes"], "Original441 expanded byte limit exceeded")
                digest, count = hashlib.sha256(), 0
                destination = None
                if name in selected["originalMemberPins"]:
                    destination = completed_host_original(name, selected)
                    destination.parent.mkdir(parents=True, exist_ok=True)
                    require(not destination.exists(), "Original441 selected member already exists")
                output = destination.open("xb") if destination is not None else None
                try:
                    if output is not None:
                        os.fchmod(output.fileno(), 0o644)
                    with archive.open(item) as member:
                        while True:
                            current()
                            block = member.read(1024**2)
                            if not block:
                                break
                            count += len(block)
                            require(count <= item.file_size, "Original441 member grew")
                            digest.update(block)
                            if output is not None:
                                retained_bytes += len(block)
                                require(retained_bytes <= bounds["retainedBytes"], "Original441 retention limit exceeded")
                                output.write(block)
                    require(count == item.file_size, "Original441 member is truncated")
                    if output is not None:
                        output.flush(); os.fsync(output.fileno())
                finally:
                    if output is not None:
                        output.close()
                row = {"path": name, "bytes": count, "compressedBytes": item.compress_size,
                    "sha256": digest.hexdigest(), "crc32": item.CRC, "compression": item.compress_type,
                    "headerOffset": item.header_offset, "externalAttr": item.external_attr,
                    "directory": item.is_dir(), "wholeCRCAndSHARead": True}
                inventory.append(row)
                if destination is not None:
                    expected = selected["originalMemberPins"][name]
                    require({key: row[key] for key in ("bytes", "sha256")} ==
                            {key: expected[key] for key in ("bytes", "sha256")}, "Original441 selected body differs")
                    retained.append({"member": name, "original": ref(destination)})
        require(stable(archive_path.stat()) == before and expanded == 272477227
                and hashlib.sha256(json.dumps(inventory, sort_keys=True, separators=(",", ":")).encode()).hexdigest() ==
                    pin["inventory"]["sha256"]
                and {row["member"] for row in retained} == set(selected["originalMemberPins"])
                and api_gets == 4 and len(requests) == api_gets + redirects,
                "Complete original441 custody or explicit request accounting differs")
        result.update(status="PASS_COMPLETE_ORIGINAL441_CUSTODY", originalArchive=archive_ref,
            metadata=originals, members=inventory, retained=retained,
            expandedBytes=expanded, retainedBytes=retained_bytes)
    except BaseException as error:
        result["status"] = "FAIL"
        result["failure"] = {"type": type(error).__name__, "message": str(error)}
        raise
    finally:
        result.update(apiGETs=api_gets, storageRedirects=redirects,
                      elapsedSeconds=time.monotonic() - started)
        receipt = dump(root / "transport.receipt.json", result)
        print(json.dumps({"status": result["status"], "receipt": receipt}, sort_keys=True), flush=True)


def completed_host_admission(value, cfg, current_source, *, write):
    """Join genuine original199 execution to current151/404 bytes and unchanged runtime."""
    selected = completed_host_policy(value)
    origin = selected["origin"]
    root = completed_host_root()
    custody = json.loads(checked(root / "transport.receipt.json", ref(root / "transport.receipt.json")))
    require(custody["status"] == "PASS_COMPLETE_ORIGINAL441_CUSTODY" and custody["origin"] == origin
            and custody["apiGETs"] == 4 and custody["storageRedirects"] in (0, 1)
            and len(custody["httpRequests"]) == 4 + custody["storageRedirects"]
            and custody["childCommands"] == custody["testsExecuted"] == 0,
            "Completed Host original transport is not closed successful custody")
    for name, pin in selected["originalMemberPins"].items():
        checked(completed_host_original(name, selected), pin)

    def held(name):
        return completed_host_original("app-split-evidence/" + name, selected)

    receipt = json.loads(held("composition-restore.receipt.json").read_bytes())
    commands = receipt["commands"]
    require(receipt["status"] == "FAIL" and receipt["phase"] == "restore"
            and len(commands) == receipt["directOwnerCalls"] == receipt["totalDirectOwnerCalls"] == 42
            and receipt["maximumDirectOwnerCalls"] == 60 and receipt["originalPerOwnerCallCap"] == 80
            and receipt["allKnownGroupsClosed"] is True and receipt["witnessedDescendantsClosed"] is True
            and receipt["unobservedDescendantClosureClaimed"] is False
            and all(row["closed"] is True and row["signals"] == [] for row in commands)
            and all(row["exitCode"] == 0 for row in commands[:-1]) and commands[-1]["exitCode"] == 1,
            "Literal failed441 aggregate and all42 original closed commands must remain exact")
    command = json.loads(held("composition-restore-current-original-host191.command.json").read_bytes())
    failure = json.loads(held("composition-restore-original-host-refreshed-complete-native-export.command.json").read_bytes())
    require(commands[-2] == command and commands[-1] == failure
            and command["argv"] == ["bash", "Scripts/Runtime/prepare-runtime-host-sdk-mini-composition.sh"]
            and command["timeoutSeconds"] == 3600 and command["exitCode"] == 0
            and command["closed"] is True and command["signals"] == []
            and command["descendantClosure"]["closed"] is True
            and command["descendantClosure"]["failures"] == []
            and command["descendantClosure"]["traceDescriptorClosed"] is True,
            "Genuine original Host199 command or witnessed closure differs")
    accounting = command["descendantClosure"]["processRecordAccounting"]
    require(accounting == {"closedPIDsReprobedForAccounting": False, "closedRecordsEvicted": False,
                "cumulativeLimit": 2048, "retainedOwned": 102, "retainedProvisional": 0,
                "retainedTotal": 102, "unclosedLimit": 512, "unclosedOwned": 0,
                "unclosedTotal": 0, "unresolvedProvisional": 0}
            and command["descendantClosure"]["unadmittedObservations"] == []
            and all(row["closed"] is True and row["signals"] == []
                    for row in command["descendantClosure"]["processes"]),
            "Original Host process accounting and positive closure changed")
    checked(held("composition-restore-current-original-host191.log"), command["original"])
    checked(held("composition-restore-original-host-refreshed-complete-native-export.log"), failure["original"])
    require(held("composition-restore-original-host-refreshed-complete-native-export.log").read_bytes() ==
                b"Hanlin native artifacts: NativeScript launcher has not received Hanlin's original wrapper\n",
            "The actual original exporter refusal must remain literal")
    reader = load_module(ROOT / "Scripts/Runtime/host_test_proof_sdk_mini.py", "original_completed_host441_reader")
    executed = json.loads(held("host-test-evidence.json").read_bytes())
    metadata_path = ROOT / "build/runtime-host/host-metadata.json"
    metadata = json.loads(checked(metadata_path, selected["originalMemberPins"]["runtime-host/host-metadata.json"]))
    original_binding = executed["currentSourceBinding"]
    current = reader.current_binding()
    require(executed["schemaVersion"] == 2 and executed["status"] == metadata["hostTests"] == "EXECUTED_PASS"
            and executed["cohort"] == "sdk-mini-191-v1" and executed["executedCurrentHostTests"] is True
            and reader.validators() == executed["validatorSources"]
            and {key: original_binding[key] for key in ("sourceCommit", "sourceTree", "runID", "runAttempt")} ==
                {key: origin[key] for key in ("sourceCommit", "sourceTree", "runID", "runAttempt")}
            and current["sourceCommit"] == current_source["commit"] == os.environ["GITHUB_SHA"]
            and current["sourceTree"] == current_source["tree"]
            and current["sourceInputs"] == original_binding["sourceInputs"]
            and current["inputSHA256"] == original_binding["inputSHA256"] == selected["sourceInputSHA256"]
            and len(current["sourceInputs"]) == 151,
            "All151 original source/test/fixture/lock/validator inputs must match the current materialized Git source")
    actual_runtime = reader.runtime()
    require(actual_runtime == executed["runtime"], "Current Host runtime differs from the genuine441 execution")
    for key, name, count in (("host", "host-tests-current.log", 191),
                             ("lifecycle", "package-lifecycle.log", 7),
                             ("relocatedCLI", "miniapp-cli-relocation.log", 1)):
        raw = checked(held(name), executed["currentLogs"][name])
        require(reader.summary(raw.decode(), count) == executed["results"][key],
                "Original Host case names/order/counts changed")
    require(metadata["tests"] == metadata["jitlessArchiveSmoke"] == "passed"
            and metadata["hostTestEvidence"] == {
                "path": "build/app-split-evidence/host-test-evidence.json",
                **{key: selected["originalMemberPins"]["app-split-evidence/host-test-evidence.json"][key]
                   for key in ("bytes", "sha256")}}, "Literal original Host metadata pointer changed")
    archive, shipping = ROOT / "build/runtime-host/RuntimeHostResources.zip", ROOT / "AI_HLY/RuntimeHostResources.zip"
    checked(archive, selected["hostArchive"]); checked(shipping, selected["hostArchive"])
    require(metadata["archiveSha256"] == selected["hostArchive"]["sha256"], "Original packed archive identity differs")
    policy = load_module(ROOT / "Scripts/Runtime/runtime_host_archive.py", "original_completed_host441_archive")
    fingerprint = policy.input_hash(ROOT / reader.HOST, json.dumps(actual_runtime["node"]))
    require(fingerprint == metadata["sourceInputsHash"]
            and not policy.validate_archive(archive, ROOT / reader.HOST, check_sources=True),
            "The unchanged original Host/archive/current404 source validator refused reuse")
    generated = {}
    with zipfile.ZipFile(archive) as packed:
        require(len(packed.namelist()) == len(set(packed.namelist())) == 28821,
                "Original packed Host member inventory differs")
        body = packed.read("MiniAppSDK/miniapp-sdk.json")
        require({"bytes": len(body), "sha256": hashlib.sha256(body).hexdigest()} == selected["sdkManifest"],
                "The whole original SDK manifest changed")
        sdk = json.loads(body)
        rows = {row["path"]: row["sha256"] for row in sdk["sourceInputs"]}
        require(len(rows) == len(sdk["sourceInputs"]) == 404
                and hashlib.sha256(json.dumps(sdk["sourceInputs"], ensure_ascii=False,
                    separators=(",", ":")).encode()).hexdigest() == sdk["inputSHA256"] == selected["sdkInputSHA256"],
                "Complete original404 SDK source inventory changed")
        for name, checksum in rows.items():
            require(whole(ROOT / name, 8 * 1024**2)["sha256"] == checksum,
                    "Current physical SDK fingerprint input differs: " + name)
        for name, pin in selected["packedDocumentPins"].items():
            raw = checked(ROOT / name, pin, 8 * 1024**2)
            require(raw == packed.read("MiniAppSDK/" + name)
                    and hashlib.sha256(raw).hexdigest() == rows[name]
                    and ("100755" if (ROOT / name).stat().st_mode & 0o111 else "100644") == pin["mode"],
                    "Whole original generated document or mode changed")
            generated[name] = {key: pin[key] for key in IDENTITY_KEYS}
    inventory = json.loads((ROOT / "docs/miniapp-sdk/source-inventory.json").read_bytes())
    require(inventory["sourceCommit"] == origin["sourceCommit"],
            "Reused generated documentation must keep its genuine441 source attribution")
    sdk_path = root / "miniapp-sdk.original.json"
    if write:
        create(sdk_path, body)
    checked(sdk_path, selected["sdkManifest"], 16 * 1024**2)
    return {"status": "REUSED_VERIFIED_COMPLETED_HOST441_PASS", "origin": origin,
        "preparationOrigin": cfg["origin"], "originalOverallStatus": "FAIL",
        "originalHostStatus": "EXECUTED_PASS", "currentSourceCommit": current["sourceCommit"],
        "currentSourceTree": current["sourceTree"], "currentRunID": os.environ["GITHUB_RUN_ID"],
        "currentRunAttempt": os.environ["GITHUB_RUN_ATTEMPT"], "currentSourceBinding": current,
        "originalSourceBinding": original_binding, "runtime": actual_runtime,
        "counts": {key: row["counts"] for key, row in executed["results"].items()},
        "executedCurrentHostTests": False, "sourceInputSHA256": current["inputSHA256"],
        "currentArchive": ref(archive), "sourceInputsHash": fingerprint,
        "packedArchiveValidation": "EXECUTED_PASS", "packedJitless": "REUSED_VERIFIED_PASS",
        "originalCommand": ref(held("composition-restore-current-original-host191.command.json")),
        "originalLog": ref(held("composition-restore-current-original-host191.log")),
        "originalEvidence": ref(held("host-test-evidence.json")), "originalMetadata": ref(metadata_path),
        "originalSDKManifest": ref(sdk_path, 16 * 1024**2), "sdkInputCount": 404,
        "sdkInputSHA256": selected["sdkInputSHA256"], "preparedDocumentOutputs": generated,
        "originalFailedPreparation": ref(held("composition-restore.receipt.json")),
        "originalFailureLog": ref(held("composition-restore-original-host-refreshed-complete-native-export.log")),
        "originalCustody": ref(root / "transport.receipt.json"),
        "historicalEvidenceRewritten": False, "automaticTestFallback": False,
        "nativeFrameworkCompilation": False, "currentAppABIOrDeviceAcceptance": "NOT_RUN"}


