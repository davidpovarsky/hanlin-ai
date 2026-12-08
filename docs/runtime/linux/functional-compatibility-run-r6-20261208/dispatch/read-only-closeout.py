import datetime
import hashlib
import json
import pathlib
import subprocess
import sys

S=pathlib.Path('/Users/m1/builds/hanlin-linux-compatibility-source-ff770f81')
W=pathlib.Path('/Users/m1/builds/hanlin-linux-compatibility-0804-ff770f81-r6')
D=pathlib.Path('/Users/m1/builds/hanlin-linux-compatibility-dispatch-ff770f81-r6')
def sha(data):return hashlib.sha256(data).hexdigest()
def save(name,value):
    p=D/name;assert not p.exists()
    p.write_text(json.dumps(value,indent=2,sort_keys=True)+'\n')
terminal=json.loads((D/'terminal.json').read_bytes())
assert terminal['returncode'] in (0,1) and not terminal['supervisorTimeout']
collector=D/'read-only-closeout.py'
assert not collector.exists()
collector.write_bytes(pathlib.Path(__file__).read_bytes())
identities=[];references={};metrics={}
for phase in ('build','runtime'):
    stem='compatibility-'+phase
    rows_path=W/'receipts'/(stem+'-resources.jsonl')
    rows=[json.loads(line) for line in rows_path.read_text().splitlines()]
    summary=json.loads((W/'receipts'/(stem+'-resource-summary.json')).read_bytes())
    assert len(rows)==summary['samples'] and sha(rows_path.read_bytes())==summary['samples_sha256']
    assert summary['thread_closed']
    for index,row in enumerate(rows):
        for item in row.get('owned_processes',[]):
            identities.append({'source':stem+'-resources.jsonl:'+str(index+1),'identity':item})
    if summary.get('owned_identity'):
        identities.append({'source':stem+'-resource-summary.json:owned_identity','identity':summary['owned_identity']})
    for key,item in summary.get('known_descendants',{}).items():
        identities.append({'source':stem+'-resource-summary.json:known_descendants:'+key,'identity':item})
    running=json.loads((W/'receipts'/(stem+'-running.json')).read_bytes())
    references[stem+'-running.json']=running['owned_pid']
    pressure=[row['memory_pressure']['free_percent'] for row in rows
        if isinstance(row.get('memory_pressure'),dict) and type(row['memory_pressure'].get('free_percent')) is int]
    metrics[phase]={'samples':len(rows),'reason':summary['reason'],'thread_closed':summary['thread_closed'],
        'maximum_owned_rss_bytes':max(row['group_rss_bytes'] for row in rows if 'group_rss_bytes' in row),
        'maximum_owned_allocated_bytes':max(row['owned_allocated_bytes'] for row in rows if 'owned_allocated_bytes' in row),
        'minimum_free_disk_bytes':min(row['free_disk_bytes'] for row in rows if 'free_disk_bytes' in row),
        'minimum_memory_free_percent':min(pressure) if pressure else None,'memory_pressure_observations':len(pressure),
        'samples_without_memory_pressure':len(rows)-len(pressure)}
references['owned-controller.json']=json.loads((D/'owned-controller.json').read_bytes())['pid']
pids=sorted({item['identity']['pid'] for item in identities}|set(references.values()))
command=['/bin/ps','-p',','.join(map(str,pids)),'-o','pid=,ppid=,pgid=,lstart=,command=']
p=subprocess.run(command,capture_output=True,text=True,timeout=15)
assert p.returncode in (0,1) and not p.stderr
remaining=[line.strip() for line in p.stdout.splitlines() if line.strip()]
cleanup={'schema':1,'atUTC':datetime.datetime.now(datetime.timezone.utc).isoformat(),
    'method':'One read-only ps snapshot of only previously observed owned PIDs; no signals sent',
    'psCommand':command,'psReturncode':p.returncode,'pids':pids,'distinctObservedPIDs':len(pids),
    'observedIdentityRecords':len(identities),'identityRecords':identities,
    'additionalLeaderAndControllerReferences':references,'remainingRows':remaining,
    'allObservedOwnedPIDsAbsent':not remaining,'resourceMetrics':metrics}
save('process-absence.json',cleanup)
assert not remaining
before=json.loads((W/'receipts/inputs-before.json').read_bytes())
after_path=W/'receipts/inputs-after.json'
if after_path.exists():
    after=json.loads(after_path.read_bytes());assert after==before
    input_receipt={'scope':'Read-only binding of actual controller success-path after receipt to before',
        'observedAtUTC':datetime.datetime.now(datetime.timezone.utc).isoformat(),
        'beforeSHA256':sha((W/'receipts/inputs-before.json').read_bytes()),
        'successPathAfterSHA256':sha(after_path.read_bytes()),'unchanged':True,'proof':after}
else:
    sys.dont_write_bytecode=True;sys.path.insert(0,str(S/'Scripts/Runtime/linux-poc'))
    import compatibility_driver
    started=datetime.datetime.now(datetime.timezone.utc).isoformat()
    after=compatibility_driver.original.verify_original_inputs();assert after==before
    input_receipt={'scope':'Separate read-only verification after terminal failure; historical success-path after remains absent',
        'startedAtUTC':started,'endedAtUTC':datetime.datetime.now(datetime.timezone.utc).isoformat(),
        'beforeSHA256':sha((W/'receipts/inputs-before.json').read_bytes()),'unchanged':True,'proof':after}
proof=(json.dumps(after,indent=2,sort_keys=True)+'\n').encode()
assert sha(proof)=='14be98be3cd150752e5284af403e2c79fd8a663bf66a6d3e458c37fd06d81930'
input_receipt['proofSHA256']=sha(proof);save('closeout-original-inputs.json',input_receipt)
binary=W/'build/out/Products/Release/HanlinLinuxUpstreamPOC'
print(json.dumps({'cleanupSHA256':sha((D/'process-absence.json').read_bytes()),'distinctPIDs':len(pids),
    'identityRecords':len(identities),'allAbsent':True,'metrics':metrics,
    'inputCloseoutSHA256':sha((D/'closeout-original-inputs.json').read_bytes()),'originalProofSHA256':sha(proof),
    'successPathAfterExists':after_path.exists(),'binaryBytes':binary.stat().st_size,'binarySHA256':sha(binary.read_bytes())},sort_keys=True))
