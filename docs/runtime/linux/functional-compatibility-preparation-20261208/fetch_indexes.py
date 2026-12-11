#!/usr/bin/env python3
"""Retrieve and authenticate only the two authorized official APK index files.

This is a metadata collector. It cannot fetch APK payloads, solve dependencies,
install packages, or execute guest code.
"""
import datetime
import hashlib
import io
import json
import os
from pathlib import Path
import subprocess
import tarfile
import zlib

ROOT = Path('/Users/m1/builds/hanlin-linux-compatibility-inputs-ff770f81')
ROOTFS = Path('/Users/m1/builds/hanlin-linux-native-0804-ff770f81/functional/alpine-minirootfs-3.25.0-aarch64.tar.gz')
ROOTFS_SHA = 'd5b86450b26f7c28fd3a9384615e5b7054d1fb16addcabd8444478598dfb7672'
MAX_HTTP = 8 * 1024 * 1024
MAX_PLAIN = 64 * 1024 * 1024


def now():
    return datetime.datetime.now(datetime.timezone.utc).isoformat()


def sha(data):
    return hashlib.sha256(data).hexdigest()


def save(path, data):
    with path.open('xb') as stream:
        stream.write(data)


def save_json(path, value):
    save(path, (json.dumps(value, indent=2, sort_keys=True) + '\n').encode())


def identity(path):
    data = path.read_bytes()
    return {'path': str(path), 'bytes': len(data), 'sha256': sha(data)}


def entries(data):
    with tarfile.open(fileobj=io.BytesIO(data), mode='r:') as archive:
        members = archive.getmembers()
        if not 1 <= len(members) <= 16:
            raise ValueError('unexpected index tar member count')
        result = {}
        for member in members:
            if not member.isfile() or member.name in result or member.size > MAX_PLAIN:
                raise ValueError('unexpected index member type, size, or duplicate')
            content = archive.extractfile(member).read()
            if len(content) != member.size:
                raise ValueError('truncated member')
            result[member.name] = content
        return result


def main():
    ROOT.mkdir(exist_ok=False)
    save(ROOT / 'fetch_indexes.py', Path(__file__).read_bytes())
    save_json(ROOT / '.storage-pin', {'owner': '/root/upstream_gate', 'conversation_id': 'conv-ff770f81be75451e8b0afb40f1d7e7da', 'scope': 'read-only package metadata; no APK payload or guest runtime'})
    raw_root = ROOTFS.read_bytes()
    if sha(raw_root) != ROOTFS_SHA:
        raise ValueError('rootfs identity mismatch')
    keys = {}
    with tarfile.open(fileobj=io.BytesIO(raw_root), mode='r:gz') as archive:
        for member in archive.getmembers():
            name = member.name.lstrip('./')
            if name.startswith('etc/apk/keys/') and member.isfile():
                base = name.rsplit('/', 1)[1]
                if base in keys or member.size > 4096:
                    raise ValueError('unexpected trusted key')
                keys[base] = archive.extractfile(member).read()
    keydir = ROOT / 'trusted-rootfs-keys'
    keydir.mkdir()
    for name, content in sorted(keys.items()):
        save(keydir / name, content)
    env = {'PATH': '/usr/bin:/bin', 'LANG': 'C', 'LC_ALL': 'C'}
    if os.environ.get('HOME'):
        env['HOME'] = os.environ['HOME']
    results = []
    for repository in ('community', 'main'):
        folder = ROOT / repository
        folder.mkdir()
        url = 'https://dl-cdn.alpinelinux.org/alpine/v3.25/' + repository + '/aarch64/APKINDEX.tar.gz'
        target = folder / 'APKINDEX.tar.gz'
        headers = folder / 'http.headers'
        command = ['/usr/bin/curl', '--disable', '--fail', '--silent', '--show-error', '--location', '--max-redirs', '3', '--proto', '=https', '--proto-redir', '=https', '--connect-timeout', '10', '--max-time', '25', '--max-filesize', str(MAX_HTTP), '--dump-header', str(headers), '--output', str(target), '--write-out', '%{http_code}\n%{url_effective}\n%{size_download}\n', url]
        start = now()
        result = subprocess.run(command, env=env, capture_output=True, timeout=30)
        save(folder / 'curl.stdout', result.stdout)
        save(folder / 'curl.stderr', result.stderr)
        download = {'startedUTC': start, 'finishedUTC': now(), 'argv': command, 'exitCode': result.returncode, 'httpStatus': result.stdout.decode(errors='replace').splitlines()[0] if result.stdout else None, 'url': url, 'singleAttempt': True, 'payloadType': 'APKINDEX only', 'environmentNames': sorted(env)}
        if target.is_file():
            download['file'] = identity(target)
        if headers.is_file():
            download['headers'] = identity(headers)
        save_json(folder / 'download.json', download)
        if result.returncode or download['httpStatus'] != '200':
            raise ValueError('index retrieval failed; no automatic retry')
        raw = target.read_bytes()
        if not 0 < len(raw) <= MAX_HTTP:
            raise ValueError('index download exceeds size bound')
        parts = []
        offset = 0
        while offset < len(raw):
            if len(parts) == 2:
                raise ValueError('unexpected extra gzip member')
            decoder = zlib.decompressobj(31)
            plain = decoder.decompress(raw[offset:], MAX_PLAIN + 1)
            if len(plain) > MAX_PLAIN or not decoder.eof or decoder.unconsumed_tail:
                raise ValueError('index expansion bound or malformed gzip')
            size = len(raw) - offset - len(decoder.unused_data)
            if size <= 0:
                raise ValueError('empty gzip member')
            parts.append((raw[offset:offset + size], plain, offset))
            offset += size
        if len(parts) != 2:
            raise ValueError('expected signature and index gzip members')
        sig_entries = entries(parts[0][1])
        if len(sig_entries) != 1:
            raise ValueError('expected one original RSA signature')
        signature_name, signature = next(iter(sig_entries.items()))
        prefix = '.SIGN.RSA.'
        if not signature_name.startswith(prefix):
            raise ValueError('unrecognized index signature algorithm')
        key_name = signature_name[len(prefix):]
        if key_name not in keys:
            raise ValueError('signing key absent from authenticated rootfs')
        signed = folder / 'index.signed.gz'
        sigfile = folder / 'index.signature'
        save(signed, parts[1][0])
        save(sigfile, signature)
        verify = ['/usr/bin/openssl', 'dgst', '-sha1', '-verify', str(keydir / key_name), '-signature', str(sigfile), str(signed)]
        checked = subprocess.run(verify, env=env, capture_output=True, timeout=8)
        save(folder / 'verify.stdout', checked.stdout)
        save(folder / 'verify.stderr', checked.stderr)
        auth = {'timeUTC': now(), 'argv': verify, 'exitCode': checked.returncode, 'stdout': checked.stdout.decode(errors='replace'), 'stderr': checked.stderr.decode(errors='replace'), 'signatureAlgorithm': 'RSA-PKCS1-v1_5/SHA1 as original .SIGN.RSA', 'signedScope': 'exact compressed index gzip member, excluding original signature member', 'trustedKeySource': identity(ROOTFS), 'index': identity(target), 'key': identity(keydir / key_name), 'signature': identity(sigfile), 'signedMember': identity(signed), 'gzipMembers': [{'offset': offset, 'compressedBytes': len(compressed), 'uncompressedBytesIncludingTarHeaders': len(plain), 'sha256': sha(compressed)} for compressed, plain, offset in parts]}
        save_json(folder / 'authentication.json', auth)
        if checked.returncode != 0 or checked.stdout.strip() != b'Verified OK':
            raise ValueError('index signature not verified')
        payload = entries(parts[1][1])
        if set(payload) != {'APKINDEX', 'DESCRIPTION'}:
            raise ValueError('unexpected authenticated index members')
        save(folder / 'APKINDEX', payload['APKINDEX'])
        save(folder / 'DESCRIPTION', payload['DESCRIPTION'])
        result = {'repository': repository, 'url': url, 'startedUTC': start, 'authenticatedUTC': auth['timeUTC'], 'index': identity(target), 'authentication': identity(folder / 'authentication.json'), 'plainIndex': identity(folder / 'APKINDEX'), 'description': payload['DESCRIPTION'].decode().strip(), 'keySha256': auth['key']['sha256'], 'status': 'AUTHENTICATED_METADATA_ONLY'}
        results.append(result)
        print(json.dumps(result), flush=True)
    save_json(ROOT / 'summary.json', {'schema': 1, 'status': 'AUTHENTICATED_METADATA_ONLY', 'timeUTC': now(), 'indexes': results, 'packagePayloadDownloads': 0, 'packageInstallations': 0, 'guestInvocations': 0, 'nativeBuilds': 0, 'scope': 'Two original repository metadata snapshots, acquired sequentially; timestamp and description retained, not an atomic upstream repository snapshot.'})
    print(json.dumps({'summary': identity(ROOT / 'summary.json')}), flush=True)


if __name__ == '__main__':
    main()
