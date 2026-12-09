import pathlib,json,hashlib,subprocess,datetime,sys,os,time,importlib.util
W=pathlib.Path('/mnt/development/projects/worktrees/hanlin-shortcuts-sdk-ingress-3be487f3');E=pathlib.Path('/mnt/development/projects/evidence/hanlin-fullhost-response-native-3be487f3/combined-radar-integration01')
C='bf19614c6929aab47ded99d29e50d984379b45d6';BASE='724dfc83ec2b4212ee3152fe1b60621bba46fe85';sys.dont_write_bytecode=True
def save(name,j):
 p=E/name;b=(json.dumps(j,ensure_ascii=False,indent=2)+'\n').encode()
 with p.open('xb') as f:f.write(b)
 return {'path':str(p),'bytes':len(b),'sha256':hashlib.sha256(b).hexdigest()}
assert subprocess.check_output(['git','-C',str(W),'rev-parse','HEAD'],text=True).strip()==C
os.chdir(W);sys.path.insert(0,str(W/'Scripts/CI'))
spec=importlib.util.spec_from_file_location('radar_original_ci_planner',W/'Scripts/CI/plan_affected_validation.py');m=importlib.util.module_from_spec(spec);spec.loader.exec_module(m)
mapping=json.loads((W/'Scripts/CI/affected-validation-map.json').read_bytes());changed=subprocess.check_output(['git','diff','--name-only',BASE,C],text=True).splitlines();proof=sorted(p for p in changed if p.startswith('Evidence/RadarMetadata-20261209/'))
def plan(paths):return m.plan_affected_validation(mapping_config=mapping,changed_files=paths,base_sha=BASE,head_sha=C,event_name='pull_request',base_sha_method='explicit-root-owned-integration')
pp=plan(proof);assert pp['affected_components']=={} and pp['selected_groups']=={} and sorted(pp['no_impact_files'])==proof and len(proof)==45
mp=plan(['Scripts/CI/affected-validation-map.json']);assert set(mp['affected_components'])=={'ci_router'} and set(mp['selected_groups'])=={'ci_router'}
unknown='Evidence/RadarMetadata-20261209/not-listed-future-evidence.json';failure=None
try:plan([unknown])
except Exception as ex:
 failure={'type':type(ex).__name__,'message':str(ex)}
 assert unknown in str(ex) and any(s in str(ex).lower() for s in ['unmapped','unclassified','unknown','no ci mapping','no validation','not mapped','not covered']),failure
assert failure is not None
full=plan(changed)
print(json.dumps(save('CI-MAP-GUARDS.json',{'atUTC':datetime.datetime.now(datetime.timezone.utc).isoformat(),'scope':'Original planner API configuration checks at exact merge commit; planning is not test/native execution','head':C,'base':BASE,'proofOnly':pp,'mapOnly':mp,'unknownSibling':unknown,'unknownRejection':failure,'fullChangedPathPlan':full})))
env=dict(os.environ);env['PYTHONDONTWRITEBYTECODE']='1'
commands=[
 ('reachability-check',['/usr/bin/python3','-B','Scripts/Audit/audit_miniapp_reachability.py','--check'],W,60),
 ('original-focused-ci',['/usr/bin/python3','-B','-m','unittest','-v','test_affected_validation.AffectedValidationPlannerTests.test_unknown_widget_archive_still_fails_closed','test_affected_validation.AffectedValidationPlannerTests.test_unknown_path_fails_planner_without_full_fallback','test_affected_validation.TestDependencyLedgerTests.test_ledger_fails_closed_on_unknown_suite','test_affected_validation.TestDependencyLedgerTests.test_consumed_docs_not_treated_as_no_impact'],W/'Scripts/CI/Tests',60)
]
results=[]
for label,argv,cwd,limit in commands:
 start=datetime.datetime.now(datetime.timezone.utc).isoformat();clock=time.monotonic();r=subprocess.run(argv,cwd=cwd,env=env,capture_output=True,timeout=limit);elapsed=time.monotonic()-clock
 for stream,data in [('stdout',r.stdout),('stderr',r.stderr)]:
  with (E/(label+'.'+stream+'.log')).open('xb') as f:f.write(data)
 result={'label':label,'argv':argv,'cwd':str(cwd),'sourceCommit':C,'startedUTC':start,'finishedUTC':datetime.datetime.now(datetime.timezone.utc).isoformat(),'exit':r.returncode,'elapsedSeconds':elapsed,'timeoutSeconds':limit,'stdoutSHA256':hashlib.sha256(r.stdout).hexdigest(),'stderrSHA256':hashlib.sha256(r.stderr).hexdigest(),'stdout':r.stdout.decode(errors='replace'),'stderr':r.stderr.decode(errors='replace'),'closureScope':'Synchronous subprocess completion only; no independent kernel PID/PGID/global-host closure claim','SwiftAndNative':'NOT_RUN'}
 results.append(result);print(json.dumps(save(label+'.RESULT.json',result)|{'exit':r.returncode,'elapsedSeconds':elapsed,'output':result['stdout'],'stderr':result['stderr'][:2500]}))
 if r.returncode!=0:raise SystemExit(r.returncode)
print(json.dumps(save('TARGETED-VALIDATION.json',{'head':C,'atUTC':datetime.datetime.now(datetime.timezone.utc).isoformat(),'results':results,'originalBroad835':'Historical exact ed143/724df source; not reclassified as a fresh whole-candidate run','Swift':'NOT_RUN','native':'NOT_RUN'})))
