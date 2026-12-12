import os,sys,json,socket,subprocess,datetime
assert os.getuid()==999 and socket.gethostname()=="development-server"
EXPECTED=json.loads("{\"candidate\":{\"arm\":\"candidate\",\"branch\":\"fix/coherent-widget-runtime-20261211-3be487f3\",\"sha\":\"3657b16492ab3309b52c689d56a984369c449c11\"}}")
items=json.loads(sys.argv[1])
assert items==[EXPECTED["candidate"]]
for item in items:
 assert item==EXPECTED[item["arm"]]
 request={"ref":item["branch"],"inputs":{"composer_validation_only":"false","composer_expected_sha":"","nativescript_metadata_validation_only":"false","runtime_job_foundation_only":"false","markdown_renderer_validation_only":"false","code_fence_webkit_validation_only":"false","diagnostics_capture_validation_only":"false","scripting_package_test_filter":"","testflight_upload":"false","testflight_existing_build_number":"","testflight_audience_source_build":"","runtime_bundle_only":"false","runtime_bundle_artifact_run_id":"","runtime_publish_release":"false","runtime_reuse_artifacts_run_id":"","phase1_validation_only":"false","fast_validation_only":"false","nativescript_poc_only":"false","force_clean_build":"false","measure_warm_rebuild":"false","simulator_e2e_only":"false","full_validation":"false","compare_base_sha":"","target_validation_group":"a2ui_media_replay_ui","exact_test_selector":"testTaskWorkspaceUsesInstalledCatalogAndOriginalModeBinding,testTaskWorkspaceWaitsForTypedAcknowledgmentAndReportsFailure,testTaskWorkspaceDisableUnmountAndRetirementKeepOriginalAuthority,testTaskWorkspaceRejectsUnknownSourcesInvalidModesAndHistoryActions,testTaskWorkspacePendingHideCancelsAndRemountKeepsTheOwner,testTaskWorkspacePendingDisableCancelsAndReenableAcceptsANewAction"}}
 start=datetime.datetime.now(datetime.timezone.utc).isoformat()
 p=subprocess.run(["/usr/bin/gh","api","--method","POST","repos/davidpovarsky/hanlin-ai/actions/workflows/310046367/dispatches","--input","-"],input=json.dumps(request),text=True,capture_output=True,timeout=15)
 print(json.dumps({"arm":item["arm"],"branch":item["branch"],"exactHeadReadBefore":item["sha"],"workflow":310046367,"inputs":request["inputs"],"startedUTC":start,"finishedUTC":datetime.datetime.now(datetime.timezone.utc).isoformat(),"returncode":p.returncode,"stdout":p.stdout[:2000],"stderr":p.stderr[:2000],"dispatchAccepted":p.returncode==0,"resultPassed":False}),flush=True)
 if p.returncode:sys.exit(p.returncode)
