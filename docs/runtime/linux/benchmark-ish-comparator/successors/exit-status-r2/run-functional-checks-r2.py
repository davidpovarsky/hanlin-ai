"""Bounded original iSH CLI host feasibility checks, not a benchmark suite."""
import datetime
import hashlib
import http.server
import json
import os
import pathlib
import signal
import subprocess
import threading
import time

ROOT = pathlib.Path('/Users/m1/builds/hanlin-linux-ish-comparator-ff770f81')
EVIDENCE = ROOT / 'evidence'
ISH = ROOT / 'build/ish'
ROOTFS = ROOT / 'runs/alpine-3.25.0'
RESULTS = []


def digest(path):
    return {'path': str(path.relative_to(ROOT)), 'bytes': path.stat().st_size,
            'sha256': hashlib.sha256(path.read_bytes()).hexdigest()}


def terminate(child):
    if child.poll() is None:
        os.killpg(child.pid, signal.SIGTERM)
        try:
            child.wait(timeout=3)
        except subprocess.TimeoutExpired:
            os.killpg(child.pid, signal.SIGKILL)
            child.wait()


def execute(name, argv, expected_code=0, contains=(), timeout=20, guest=True, cancel=False):
    prefix = ['/usr/bin/time', '-l', str(ISH), '-f', str(ROOTFS)] if guest and not cancel else []
    if guest and cancel:
        prefix = [str(ISH), '-f', str(ROOTFS)]
    argv = prefix + argv
    stdout_path = EVIDENCE / (name + '.stdout.log')
    stderr_path = EVIDENCE / (name + '.stderr.log')
    begun = time.monotonic()
    stamp = datetime.datetime.now(datetime.timezone.utc).isoformat()
    timed_out = False
    ready = None
    cancel_delay = None
    with stdout_path.open('xb') as stdout, stderr_path.open('xb') as stderr:
        child = subprocess.Popen(argv, cwd=ROOT, stdin=subprocess.DEVNULL, stdout=stdout,
                                 stderr=stderr, start_new_session=True)
        if cancel:
            deadline = time.monotonic() + 10
            while child.poll() is None and time.monotonic() < deadline:
                if b'HANLIN_CANCEL_READY' in stdout_path.read_bytes():
                    ready = True
                    cancel_start = time.monotonic()
                    terminate(child)
                    cancel_delay = time.monotonic() - cancel_start
                    break
                time.sleep(0.02)
            if ready is None:
                ready = False
                terminate(child)
            code = child.returncode
        else:
            try:
                code = child.wait(timeout=timeout)
            except subprocess.TimeoutExpired:
                timed_out = True
                terminate(child)
                code = child.returncode
    stdout_bytes = stdout_path.read_bytes()
    normalized = stdout_bytes.replace(b'\r\n', b'\n')
    assertions = {'exitCode': code == expected_code, 'completedBeforeTimeout': not timed_out}
    assertions.update({'stdoutContains:' + value: value.encode('utf-8') in normalized for value in contains})
    if cancel:
        assertions = {'observedGuestReady': ready is True, 'processTerminated': code is not None,
                      'noAfterCancelMarker': b'HANLIN_AFTER_CANCEL' not in stdout_bytes,
                      'terminationUnderThreeSeconds': cancel_delay is not None and cancel_delay < 3}
    receipt = {
        'name': name, 'argv': argv, 'startedAt': stamp, 'durationSeconds': time.monotonic() - begun,
        'exitCode': code, 'expectedExitCode': expected_code, 'timedOut': timed_out,
        'assertions': assertions, 'status': 'PASS' if all(assertions.values()) else 'FAIL',
        'stdout': digest(stdout_path), 'stderr': digest(stderr_path),
        'normalizedStdoutSHA256': hashlib.sha256(normalized).hexdigest(),
        'normalization': 'CRLF to LF only for textual assertions; raw streams retained',
        'measurementScope': 'One host CLI invocation including process startup; not repeated or device benchmark evidence',
    }
    if cancel:
        receipt['cancelSeconds'] = cancel_delay
        receipt['cancellationScope'] = 'Host SIGTERM to this isolated CLI process group; no Hanlin broker or physical-device acceptance'
    RESULTS.append(receipt)
    (EVIDENCE / (name + '.json')).write_text(json.dumps(receipt, indent=2) + '\n')
    (EVIDENCE / 'functional-results.json').write_text(json.dumps(RESULTS, indent=2) + '\n')
    print(json.dumps(receipt), flush=True)
    return receipt


def main():
    (ROOT / 'runs').mkdir(exist_ok=True)
    converted = execute('rootfs-import', [str(ROOT / 'build/tools/fakefsify'),
        str(ROOT / 'downloads/alpine-minirootfs-3.25.0-aarch64.tar.gz'), str(ROOTFS)],
        timeout=60, guest=False)
    if converted['status'] != 'PASS':
        return
    identity = execute('guest-identity', ['/bin/sh', '-c',
        "printf 'HANLIN_ISH_READY\\n'; uname -m; cat /etc/alpine-release"],
        contains=('HANLIN_ISH_READY\n', 'aarch64\n', '3.25.0\n'))
    if identity['status'] != 'PASS':
        return
    execute('guest-unicode-pipes-files', ['/bin/sh', '-c',
        "set -e; printf 'שלום Hanlin\\n' > /tmp/hanlin-utf8.txt; cat /tmp/hanlin-utf8.txt; "
        "printf 'a\\nb\\n' | wc -l; cp /tmp/hanlin-utf8.txt /tmp/hanlin-copy.txt; "
        "cmp /tmp/hanlin-utf8.txt /tmp/hanlin-copy.txt; printf 'FILE_PIPE_OK\\n'"],
        contains=('שלום Hanlin\n', '2\n', 'FILE_PIPE_OK\n'))
    execute('guest-persistence-fresh-process', ['/bin/sh', '-c',
        "set -e; cat /tmp/hanlin-copy.txt; test -s /tmp/hanlin-utf8.txt"], contains=('שלום Hanlin\n',))
    execute('guest-shell-arithmetic-process', ['/bin/sh', '-c',
        'sum=0; i=0; while [ "$i" -lt 1000 ]; do sum=$((sum+i)); i=$((i+1)); done; '
        'printf "SUM=%s\\n" "$sum"; (printf "CHILD_OK\\n") & wait'],
        contains=('SUM=499500\n', 'CHILD_OK\n'))
    exit_result = execute('guest-exit-error', ['/bin/sh', '-c',
        "printf 'EXPECTED_GUEST_ERROR\\n' >&2; exit 7"], expected_code=7)
    error_present = b'EXPECTED_GUEST_ERROR' in (EVIDENCE / 'guest-exit-error.stderr.log').read_bytes()
    exit_result['assertions']['stderrContainsExpectedError'] = error_present
    exit_result['status'] = 'PASS' if all(exit_result['assertions'].values()) else 'FAIL'
    (EVIDENCE / 'guest-exit-error.json').write_text(json.dumps(exit_result, indent=2) + '\n')

    body = b'HANLIN_ISH_LOOPBACK_OK\n'
    class Handler(http.server.BaseHTTPRequestHandler):
        def do_GET(self):
            self.send_response(200)
            self.send_header('Content-Length', str(len(body)))
            self.end_headers()
            self.wfile.write(body)
        def log_message(self, *args):
            pass
    server = http.server.HTTPServer(('127.0.0.1', 0), Handler)
    thread = threading.Thread(target=server.serve_forever, daemon=True)
    thread.start()
    try:
        execute('guest-host-loopback-http', ['/bin/busybox', 'wget', '-q', '-O', '-',
            'http://127.0.0.1:' + str(server.server_port) + '/fixture'], contains=(body.decode(),))
    finally:
        server.shutdown()
        server.server_close()
        thread.join(timeout=2)
    execute('guest-host-process-cancel', ['/bin/sh', '-c',
        "printf 'HANLIN_CANCEL_READY\\n'; sleep 30; printf 'HANLIN_AFTER_CANCEL\\n'"], cancel=True)
    (EVIDENCE / 'functional-results.json').write_text(json.dumps(RESULTS, indent=2) + '\n')


if __name__ == '__main__':
    main()
    summary = {
        'scope': 'Original iSH ARM64 CLI on macOS27; JIT disabled; isolated feasibility only',
        'sourceSHA': '0fd17a135e78b7a0cf08a4f5831217bbb76ed22f',
        'rootfsSHA256': 'd5b86450b26f7c28fd3a9384615e5b7054d1fb16addcabd8444478598dfb7672',
        'pass': sum(item['status'] == 'PASS' for item in RESULTS),
        'fail': sum(item['status'] == 'FAIL' for item in RESULTS),
        'countsIncludeRootfsImport': True,
        'expectedChecks': 8,
        'status': 'PASS' if len(RESULTS) == 8 and all(item['status'] == 'PASS' for item in RESULTS) else 'INCOMPLETE_OR_FAILED',
        'physicalAcceptance': 'NOT_RUN', 'HanlinIntegration': 'NOT_RUN',
        'performanceComparison': 'NOT_ESTABLISHED', 'eligibleToChangeRouting': False,
        'results': [item['name'] for item in RESULTS],
    }
    (EVIDENCE / 'functional-summary.json').write_text(json.dumps(summary, indent=2) + '\n')
    print(json.dumps(summary), flush=True)
    raise SystemExit(0 if summary['status'] == 'PASS' else 1)
