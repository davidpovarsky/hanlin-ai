import datetime
import hashlib
import json
import os
import pathlib
import re
import resource
import signal
import subprocess
import sys
import time

ROOT = pathlib.Path('/Users/m1/builds/hanlin-linux-ish-comparator-ff770f81')
EVIDENCE = ROOT / 'evidence'
PREFIX = ROOT / 'tools'
ENV = os.environ.copy()
ENV.update({
    'PATH': str(PREFIX / 'bin') + ':/usr/bin:/bin:/usr/sbin:/sbin',
    'PYTHONPATH': str(PREFIX / 'python'),
    'PKG_CONFIG_LIBDIR': str(PREFIX / 'lib/pkgconfig'),
    'PKG_CONFIG_PATH': str(PREFIX / 'lib/pkgconfig'),
    'ZIG_GLOBAL_CACHE_DIR': str(ROOT / 'zig-cache'),
    'ZIG_LOCAL_CACHE_DIR': str(ROOT / 'zig-local-cache'),
})
RESULTS = []


def run(name, argv, cwd=ROOT, timeout=120):
    started = datetime.datetime.now(datetime.timezone.utc).isoformat()
    begin = time.monotonic()
    with (EVIDENCE / (name + '.stdout.log')).open('wb') as out, (EVIDENCE / (name + '.stderr.log')).open('wb') as err:
        process = subprocess.Popen(argv, cwd=cwd, env=ENV, stdout=out, stderr=err, start_new_session=True)
        try:
            code = process.wait(timeout=timeout)
            timed_out = False
        except subprocess.TimeoutExpired:
            os.killpg(process.pid, signal.SIGTERM)
            try:
                process.wait(timeout=5)
            except subprocess.TimeoutExpired:
                os.killpg(process.pid, signal.SIGKILL)
                process.wait()
            code = 124
            timed_out = True
    receipt = {
        'name': name, 'argv': [str(x) for x in argv], 'cwd': str(cwd),
        'startedAt': started, 'durationSeconds': time.monotonic() - begin,
        'exitCode': code, 'timedOut': timed_out,
        'stdout': name + '.stdout.log', 'stderr': name + '.stderr.log',
    }
    for label in ['stdout', 'stderr']:
        data = (EVIDENCE / receipt[label]).read_bytes()
        receipt[label + 'SHA256'] = hashlib.sha256(data).hexdigest()
        receipt[label + 'Bytes'] = len(data)
    RESULTS.append(receipt)
    (EVIDENCE / (name + '.json')).write_text(json.dumps(receipt, indent=2) + '\n')
    (EVIDENCE / 'build-stages.json').write_text(json.dumps(RESULTS, indent=2) + '\n')
    print(json.dumps(receipt), flush=True)
    if code != 0:
        raise RuntimeError(name + ' failed with exit ' + str(code))


def main():
    run('tool-zig-version', [str(PREFIX / 'bin/zig'), 'version'], timeout=10)
    run('tool-lld-version', [str(PREFIX / 'bin/ld.lld'), '--version'], timeout=10)
    run('tool-ninja-version', [str(PREFIX / 'bin/ninja'), '--version'], timeout=10)
    run('tool-meson-version', ['/usr/bin/python3', '-m', 'mesonbuild.mesonmain', '--version'], timeout=10)

    pkg_source = ROOT / 'tool-src/pkgconf-3.0.11'
    run('pkgconf-configure', ['./configure', '--prefix=' + str(PREFIX), '--disable-shared', '--enable-static'], pkg_source)
    run('pkgconf-build', ['/usr/bin/make', '-j2'], pkg_source)
    run('pkgconf-install', ['/usr/bin/make', 'install'], pkg_source)
    alias = PREFIX / 'bin/pkg-config'
    if not alias.exists():
        alias.symlink_to(PREFIX / 'bin/pkgconf')

    archive_source = ROOT / 'tool-src/libarchive-3.8.11'
    run('libarchive-configure', [
        './configure', '--prefix=' + str(PREFIX), '--enable-shared', '--disable-static',
        '--disable-bsdtar', '--disable-bsdcat', '--disable-bsdcpio', '--disable-bsdunzip',
        '--disable-acl', '--disable-xattr', '--without-lzma', '--without-zstd',
        '--without-lz4', '--without-bz2lib', '--without-libb2', '--without-openssl',
        '--without-nettle', '--without-mbedtls', '--without-cng', '--without-xml2',
        '--without-expat', '--without-iconv',
    ], archive_source)
    run('libarchive-build', ['/usr/bin/make', '-j2'], archive_source, timeout=180)
    run('libarchive-install', ['/usr/bin/make', 'install'], archive_source)

    sdk = subprocess.check_output(['/usr/bin/xcrun', '--show-sdk-path'], text=True).strip()
    header = pathlib.Path(sdk) / 'usr/include/sqlite3.h'
    version = re.search(r'#define SQLITE_VERSION\s+"([^"]+)"', header.read_text()).group(1)
    pc = PREFIX / 'lib/pkgconfig/sqlite3.pc'
    pc.parent.mkdir(parents=True, exist_ok=True)
    # SDK configuration only. This uses Apple's existing SQLite header and library.
    pc.write_text('Name: SQLite\nDescription: Apple macOS SDK SQLite\nVersion: ' + version + '\nLibs: -lsqlite3\nCflags:\n')
    (EVIDENCE / 'sqlite-sdk.json').write_text(json.dumps({
        'sdk': sdk, 'header': str(header), 'headerSHA256': hashlib.sha256(header.read_bytes()).hexdigest(),
        'version': version, 'library': str(pathlib.Path(sdk) / 'usr/lib/libsqlite3.tbd'),
        'pcPath': str(pc), 'pcSHA256': hashlib.sha256(pc.read_bytes()).hexdigest(),
    }, indent=2) + '\n')
    run('dependency-query', [str(PREFIX / 'bin/pkg-config'), '--modversion', 'sqlite3', 'libarchive'], timeout=10)
    run('ish-configure', [
        '/usr/bin/python3', '-m', 'mesonbuild.mesonmain', 'setup', str(ROOT / 'build'), str(ROOT / 'source'),
        '--buildtype=release', '-Dguest_arch=arm64', '-Djit=false', '-Dkernel=ish', '-Dengine=asbestos',
    ], timeout=90)
    run('ish-build', ['/usr/bin/time', '-l', str(PREFIX / 'bin/ninja'), '-C', str(ROOT / 'build'), '-j2', 'ish', 'tools/fakefsify'], timeout=240)
    binaries = []
    for rel in ['build/ish', 'build/tools/fakefsify', 'build/vdso/arm64/libvdso.so.elf']:
        path = ROOT / rel
        binaries.append({'path': rel, 'bytes': path.stat().st_size, 'sha256': hashlib.sha256(path.read_bytes()).hexdigest()})
    (EVIDENCE / 'build-binaries.json').write_text(json.dumps(binaries, indent=2) + '\n')
    run('ish-source-clean', ['/usr/bin/git', '-C', str(ROOT / 'source'), 'status', '--porcelain'], timeout=10)
    print('BUILD_COMPLETE original unmodified upstream source, ARM64 interpreter, JIT disabled', flush=True)


if __name__ == '__main__':
    try:
        main()
    except Exception as exc:
        (EVIDENCE / 'build-blocker.json').write_text(json.dumps({'error': str(exc), 'lastStage': RESULTS[-1] if RESULTS else None}, indent=2) + '\n')
        raise
