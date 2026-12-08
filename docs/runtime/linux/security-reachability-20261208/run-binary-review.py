#!/usr/bin/env python3
"""One bounded audit of a closed POC executable; never executes that executable."""
import base64
import datetime
import hashlib
import json
import os
from pathlib import Path, PurePosixPath
import signal
import stat
import subprocess
import sys
import tarfile
import time
import urllib.request
import zipfile

DOCS = Path(__file__).resolve().parent
WORK = Path('/Users/m1/builds/hanlin-linux-security-analysis-ff770f81')
GO_VERSION = 'go1.27.4'
GO_NAME = 'go1.27.4.darwin-arm64.tar.gz'
GO_BYTES = 68231011
GO_SHA = '91a44a2b8a716600ad94a4f143e156116620db8828086a6e3602291be9bd0bb4'
SCANNER_VERSION = 'v1.10.0'
SCANNER_COMMIT = 'ef4cb2f7cae47fe3e21fc596455f694951867b29'
POC_ZIP = Path('/Users/m1/builds/hanlin-linux-poc-ff770f81/restored-canonical-poc-414127e4b.zip')
POC_ZIP_SHA = '22569f11eedce5ecd607a69763d99e2871c847d6b8ede364b6685e989fe8cb22'
POC_MEMBER = 'closed-canonical-poc-414127e4b/bin/HanlinLinuxUpstreamPOC'
POC_BYTES = 34875528
POC_SHA = 'f73afd202aef70099c6f6dc18f90058ed0e75dfe5529a680cbb0083093ef563a'
ADVISORIES = Path('/Users/m1/builds/hanlin-linux-admission-ff770f81/docs/runtime/linux/security-advisory-20261208')


def now():
    return datetime.datetime.now(datetime.timezone.utc).isoformat()


def write(name, data):
    (DOCS / name).write_text(json.dumps(data, indent=2, sort_keys=True) + '\n')


def digest(path, maximum=2 * 1024 * 1024 * 1024):
    info = path.lstat()
    if not stat.S_ISREG(info.st_mode) or info.st_size <= 0 or info.st_size > maximum:
        raise ValueError('Unbounded or nonregular analysis input: ' + str(path))
    value = hashlib.sha256()
    with path.open('rb') as stream:
        while chunk := stream.read(1024 * 1024):
            value.update(chunk)
    return {'sizeBytes': info.st_size, 'sha256': value.hexdigest()}


def invoke(name, command, environment, timeout, required=True):
    started = now()
    begin = time.monotonic()
    with (DOCS / (name + '.stdout')).open('wb') as stdout, (DOCS / (name + '.stderr')).open('wb') as stderr:
        timed = ['/usr/bin/time', '-l', '-o', str(DOCS / (name + '.time')),
                 '/usr/bin/nice', '-n', '10', *[str(arg) for arg in command]]
        proc = subprocess.Popen(timed, cwd=WORK, env=environment, stdout=stdout,
                                stderr=stderr, start_new_session=True)
        timed_out = False
        try:
            code = proc.wait(timeout=timeout)
        except subprocess.TimeoutExpired:
            timed_out = True
            os.killpg(proc.pid, signal.SIGTERM)
            try:
                code = proc.wait(timeout=5)
            except subprocess.TimeoutExpired:
                os.killpg(proc.pid, signal.SIGKILL)
                code = proc.wait(timeout=5)
    receipt = {'command': [str(arg) for arg in command], 'startedAtUTC': started,
               'finishedAtUTC': now(), 'durationSeconds': time.monotonic() - begin,
               'returnCode': code, 'timedOut': timed_out, 'nice': 10,
               'compilerParallelism': 2, 'artifacts': {}}
    for extension in ('.stdout', '.stderr', '.time'):
        path = DOCS / (name + extension)
        if path.stat().st_size > 32 * 1024 * 1024:
            raise ValueError('Analysis command exceeded raw evidence budget')
        receipt['artifacts'][path.name] = {'sizeBytes': path.stat().st_size,
                                           'sha256': hashlib.sha256(path.read_bytes()).hexdigest()}
    write(name + '.json', receipt)
    if required and (code != 0 or timed_out):
        raise RuntimeError('Audit operation failed: ' + name)
    return receipt


def main():
    resume_download = sys.argv[1:] == ['--resume-verified-download']
    if resume_download:
        previous = json.loads((DOCS / 'execution-before-root-directory-fix.json').read_text())
        if previous.get('error') != 'Unsafe analysis Go archive member: go' or not (WORK / '.storage-pin').is_file():
            raise ValueError('Resume requires the exact retained failed archive-validation receipt')
    else:
        WORK.mkdir(exist_ok=False)
        (WORK / '.storage-pin').write_text('owner=/root/quality_upstream\nconversation=conv-ff770f81be75451e8b0afb40f1d7e7da\npurpose=isolated binary vulnerability analysis, no POC execution\n')
    receipt = {'schemaVersion': 1, 'status': 'RUNNING', 'startedAtUTC': now(),
               'securityAcceptance': False, 'distributionAllowed': False,
               'pocExecuted': False, 'producerPinsChanged': False,
               'scope': 'Pinned official govulncheck binary symbol inspection of the exact closed R5 POC executable; no source call graph or exploit claim',
               'concurrentWork': 'Mac1 soak PID3342 owned by /root/upstream_gate; analysis command windows retained separately',
               'originalProducerGoVersion': 'go1.26.8', 'analysisGoVersion': GO_VERSION,
               'scannerVersion': SCANNER_VERSION, 'scannerCommit': SCANNER_COMMIT}
    environment = dict(os.environ)
    environment.update(GOTOOLCHAIN='local', GOMAXPROCS='2', GOFLAGS='-p=2',
                       GOTELEMETRY='off', GOWORK='off', GOSUMDB='sum.golang.org',
                       GOPROXY='https://proxy.golang.org', GOPATH=str(WORK / 'gopath'),
                       GOMODCACHE=str(WORK / 'modules'), GOCACHE=str(WORK / 'go-build'),
                       GOBIN=str(WORK / 'bin'), XDG_CACHE_HOME=str(WORK / 'cache'))
    try:
        receipt['originalAdvisoryInputs'] = digest(ADVISORIES / 'inputs.json', 1024 * 1024)
        receipt['originalAdvisorySummary'] = digest(ADVISORIES / 'summary.json', 1024 * 1024)
        original = json.loads((ADVISORIES / 'summary.json').read_text())
        receipt['originalAdvisoryCount'] = original['uniqueAdvisories']
        with urllib.request.urlopen('https://go.dev/dl/?mode=json', timeout=20) as response:
            payload = response.read(1024 * 1024 + 1)
            if len(payload) > 1024 * 1024:
                raise ValueError('Official Go download manifest exceeds budget')
        (DOCS / 'official-go-downloads.json').write_bytes(payload)
        version = next(row for row in json.loads(payload) if row['version'] == GO_VERSION and row['stable'])
        artifact = next(row for row in version['files'] if row['filename'] == GO_NAME)
        if artifact['sha256'] != GO_SHA or artifact['size'] != GO_BYTES:
            raise ValueError('Official analysis toolchain artifact changed')
        archive = WORK / GO_NAME
        if not resume_download:
            invoke('download-analysis-go', ['curl', '--fail', '--location', '--proto', '=https',
                '--proto-redir', '=https', '--tlsv1.2', '--max-time', '120', '--max-filesize',
                str(GO_BYTES), '--output', archive, 'https://go.dev/dl/' + GO_NAME], environment, 130)
        if digest(archive, GO_BYTES) != {'sizeBytes': GO_BYTES, 'sha256': GO_SHA}:
            raise ValueError('Analysis Go download did not match its official hash/size')
        receipt['analysisGoArchive'] = digest(archive, GO_BYTES)
        receipt['reusedVerifiedAnalysisDownload'] = resume_download
        destination = WORK / 'toolchain'
        destination.mkdir(exist_ok=resume_download)
        if any(destination.iterdir()):
            raise ValueError('Analysis toolchain destination must be empty')
        with tarfile.open(archive, 'r:gz') as package:
            members = package.getmembers()
            if len(members) > 30000 or sum(row.size for row in members) > 1024 * 1024 * 1024:
                raise ValueError('Analysis Go archive exceeds extraction budget')
            for row in members:
                path = PurePosixPath(row.name)
                if row.name == 'go' and row.isdir():
                    continue
                if (path.is_absolute() or '..' in path.parts or not row.name.startswith('go/') or
                        not (row.isdir() or row.isfile())):
                    raise ValueError('Unsafe analysis Go archive member: ' + row.name)
            package.extractall(destination, members=members)
        go = destination / 'go/bin/go'
        environment.update(GOROOT=str(destination / 'go'), PATH=str(go.parent) + os.pathsep + environment['PATH'])
        receipt['analysisGoExecutable'] = digest(go, 128 * 1024 * 1024)
        invoke('analysis-go-version', [go, 'version'], environment, 20)
        if GO_VERSION not in (DOCS / 'analysis-go-version.stdout').read_text():
            raise ValueError('Unexpected installed analysis toolchain identity')
        invoke('scanner-source-download', [go, 'mod', 'download', '-json', 'golang.org/x/vuln@' + SCANNER_VERSION], environment, 120)
        module = json.loads((DOCS / 'scanner-source-download.stdout').read_text())
        if module.get('Error') or module.get('Version') != SCANNER_VERSION or module.get('Origin', {}).get('Hash') != SCANNER_COMMIT:
            raise ValueError('Scanner module origin does not match the reviewed official source commit')
        receipt['scannerModule'] = {'path': module['Path'], 'version': module['Version'],
                                    'goSum': module['Sum'], 'goModSum': module['GoModSum'],
                                    'origin': module['Origin'], 'zip': digest(Path(module['Zip']), 64 * 1024 * 1024)}
        invoke('compile-govulncheck', [go, 'install', 'golang.org/x/vuln/cmd/govulncheck@' + SCANNER_VERSION], environment, 300)
        scanner = WORK / 'bin/govulncheck'
        receipt['scannerExecutable'] = digest(scanner, 128 * 1024 * 1024)
        invoke('scanner-build-info', [go, 'version', '-m', scanner], environment, 20)
        invoke('scanner-version', [scanner, '-version'], environment, 30)
        if digest(POC_ZIP)['sha256'] != POC_ZIP_SHA:
            raise ValueError('Closed canonical R5 archive identity changed')
        binary = WORK / 'HanlinLinuxUpstreamPOC'
        with zipfile.ZipFile(POC_ZIP) as archive:
            info = archive.getinfo(POC_MEMBER)
            if info.file_size != POC_BYTES:
                raise ValueError('Closed canonical R5 executable size changed')
            with archive.open(info) as source, binary.open('xb') as output:
                while chunk := source.read(1024 * 1024):
                    output.write(chunk)
        observed = digest(binary, POC_BYTES)
        if observed != {'sizeBytes': POC_BYTES, 'sha256': POC_SHA}:
            raise ValueError('Closed canonical R5 executable hash changed')
        receipt['pocExecutable'] = observed
        receipt['pocArchive'] = {'path': str(POC_ZIP), 'sha256': POC_ZIP_SHA, 'member': POC_MEMBER}
        invoke('poc-file-type', ['file', binary], environment, 20)
        receipt['goBuildInfoResult'] = invoke('poc-go-build-info', [go, 'version', '-m', binary], environment, 30, required=False)
        result = invoke('govulncheck-binary', [scanner, '-mode=binary', '-format=json', binary], environment, 120, required=False)
        receipt['scanResult'] = result
        if digest(binary, POC_BYTES) != observed:
            raise ValueError('Inspected executable changed during analysis')
        receipt['status'] = 'SCAN_COMPLETED_REQUIRES_FINDING_REVIEW' if result['returnCode'] == 0 and not result['timedOut'] else 'BINARY_ANALYSIS_FAILED'
        receipt['limitation'] = 'JSON exit zero is not vulnerability clearance. Binary mode cannot prove call reachability; any module-only fallback must remain explicit. This audit does not assess the guest kernel/rootfs, C/C++, Apple SDK, product permission boundaries or physical devices.'
    except Exception as error:
        receipt.update(status='AUDIT_FAILED', error=str(error))
    finally:
        receipt['finishedAtUTC'] = now()
        write('execution.json', receipt)
    print(json.dumps(receipt, indent=2))
    return 0 if receipt['status'] == 'SCAN_COMPLETED_REQUIRES_FINDING_REVIEW' else 1


if __name__ == '__main__':
    raise SystemExit(main())
