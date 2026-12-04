import pathlib,subprocess,json,datetime
r=pathlib.Path(__file__).parent
results={'state':'running','componentOnly':True,'runs':[]}
(r/'results.json').write_text(json.dumps(results,indent=2))
for name,args in [
 ('original',['/usr/bin/xcrun','swift','test','--package-path',str(r),'--jobs','1','--filter','MiniAppAuthoringTransferTests']),
 ('creation',['/usr/bin/xcrun','swift','test','--package-path',str(r),'--skip-build','--filter','MiniAppCreationTransferTests'])]:
 started=datetime.datetime.now(datetime.timezone.utc).isoformat()
 with (r/(name+'.log')).open('w') as output:
  try:
   p=subprocess.run(args,stdout=output,stderr=subprocess.STDOUT,timeout=240)
   code=p.returncode
  except subprocess.TimeoutExpired:
   code=124
 results['runs'].append({'name':name,'command':args,'exit':code,'startedAt':started,'finishedAt':datetime.datetime.now(datetime.timezone.utc).isoformat()})
 (r/'results.json').write_text(json.dumps(results,indent=2))
 if code!=0:
  break
results['state']='finished'
(r/'results.json').write_text(json.dumps(results,indent=2))
