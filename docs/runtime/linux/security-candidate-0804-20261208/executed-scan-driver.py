import pathlib, subprocess, json, hashlib, gzip, datetime, time, os, shutil, sys
w = pathlib.Path('/Users/m1/builds/hanlin-linux-admission-ff770f81')
d = w/'docs/runtime/linux/security-candidate-0804-20261208'
d.mkdir(exist_ok=False)
owned = pathlib.Path('/Users/m1/builds/hanlin-linux-security-0804-ff770f81')
owned.mkdir(exist_ok=False)
(owned/'.storage-pin').write_text('Owned0804 static analysis; retain until archive and owner release.\n')
(d/'transport-preparation-error.txt').write_text(sys.argv[1])
src = pathlib.Path('/Users/m1/builds/hanlin-linux-rollback-ff770f81/native/packages/candidate/build/out/Products/Release/HanlinLinuxUpstreamPOC')
def sha(p):
    return hashlib.sha256(p.read_bytes()).hexdigest()
expected = '31a00e9df8a1fee8b842acebdd2709930d4d3d0b10420211f7b750560470f75b'
assert sha(src) == expected
binary = owned/'HanlinLinuxUpstreamPOC'
shutil.copy2(src, binary)
assert sha(binary) == expected
scanner = pathlib.Path('/Users/m1/builds/hanlin-linux-security-analysis-ff770f81/bin/govulncheck')
go = pathlib.Path('/Users/m1/builds/hanlin-linux-security-analysis-ff770f81/toolchain/go/bin/go')
assert sha(scanner) == 'b121fa7427827d022ae17df1968891a3afb165096fab99992c979ecea2a5cc15'
assert sha(go) == 'd4f87582b3289f95d5913feeda16a0682e6ec9ac37b48a600b32b00fb58b1b81'
env = {k:v for k,v in os.environ.items() if k in ['HOME','USER','LOGNAME','LANG','LC_ALL','TMPDIR','PATH']}
env.update({'GOMAXPROCS':'2','XDG_CACHE_HOME':str(owned/'cache'),'GOTOOLCHAIN':'local'})
commands = [('go-build-info',[str(go),'version','-m',str(binary)]),
            ('govulncheck-binary',[str(scanner),'-mode=binary','-format=json',str(binary)])]
rows = []
outputs = {}
for name, cmd in commands:
    started = datetime.datetime.now(datetime.timezone.utc).isoformat()
    tick = time.monotonic()
    rawpath = owned/(name+'.stdout')
    errpath = owned/(name+'.stderr')
    with rawpath.open('wb') as out, errpath.open('wb') as err:
        proc = subprocess.run(['/usr/bin/nice','-n','10',*cmd],env=env,stdout=out,stderr=err,timeout=22)
    assert rawpath.stat().st_size <= 16*1024*1024 and errpath.stat().st_size <= 1024*1024
    out, err = rawpath.read_bytes(), errpath.read_bytes()
    row = {'command':cmd,'nice':10,'startedAtUTC':started,
           'finishedAtUTC':datetime.datetime.now(datetime.timezone.utc).isoformat(),
           'elapsedSeconds':time.monotonic()-tick,'exit':proc.returncode,
           'stdoutSHA256':hashlib.sha256(out).hexdigest(),'stdoutBytes':len(out),
           'stderrSHA256':hashlib.sha256(err).hexdigest()}
    (d/(name+'.json')).write_text(json.dumps(row,indent=2)+'\n')
    (d/(name+'.stderr')).write_bytes(err)
    if name == 'govulncheck-binary':
        (d/(name+'.stdout.gz')).write_bytes(gzip.compress(out,mtime=0))
    else:
        (d/(name+'.stdout')).write_bytes(out)
    outputs[name] = out
    rows.append(row)
    assert proc.returncode == 0, (name,proc.returncode,err.decode()[-2000:])
text = outputs['govulncheck-binary'].decode()
at = 0
dec = json.JSONDecoder()
findings, configuration = [], []
while at < len(text):
    while at < len(text) and text[at].isspace():
        at += 1
    if at == len(text):
        break
    obj,at = dec.raw_decode(text,at)
    if 'finding' in obj:
        findings.append(obj['finding'])
    if 'config' in obj:
        configuration.append(obj['config'])
rank = {}
for finding in findings:
    trace = finding.get('trace',[])
    if any(t.get('function') for t in trace):
        level = 3
    elif any(t.get('package') for t in trace):
        level = 2
    else:
        level = 1
    rank[finding['osv']] = max(rank.get(finding['osv'],0),level)
strong = {name:sorted(k for k,v in rank.items() if v==level)
          for name,level in [('functionSymbol',3),('package',2),('moduleVersion',1)]}
assert sha(binary) == expected and sha(src) == expected
info = outputs['go-build-info'].decode()
assert 'go1.26.8' in info and 'v0.9.7-0.20261208115507-8bea429fe24d' in info
assessment = {'schemaVersion':1,'status':'ACTUAL_BINARY_SCAN_COMPLETED_FINDINGS_PRESENT' if findings else 'ACTUAL_BINARY_SCAN_COMPLETED_NO_REPORTED_FINDINGS',
 'candidateRevision':'12384d711b95fce50da5ec43acba78e3be45c0b6',
 'producerRevision':'3e36254af48c34214e739f5b5a0c09ae220a49ca',
 'binary':{'sizeBytes':binary.stat().st_size,'sha256':expected},
 'scanner':{'sizeBytes':scanner.stat().st_size,'sha256':sha(scanner)},
 'scannerVersion':'v1.10.0','scannerRebuilt':False,'pocExecutedByThisScan':False,
 'configuration':configuration,'findingMessages':len(findings),'uniqueIDs':len(rank),
 'strongestEvidence':strong,'sourceCallReachabilityEstablished':False,
 'securityAcceptance':False,'distributionAllowed':False,'commands':rows,
 'rawOutputSHA256':hashlib.sha256(outputs['govulncheck-binary']).hexdigest(),
 'previousTransportSyntaxFailureBeforeAnyExecution':True}
(d/'assessment.json').write_text(json.dumps(assessment,indent=2)+'\n')
print(json.dumps(assessment))
