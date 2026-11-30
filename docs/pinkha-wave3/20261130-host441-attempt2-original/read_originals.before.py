#!/usr/bin/env python3
"""One local whole-ZIP authentication and bounded original-evidence custody.

The file was downloaded once by the connector and materialized from that same
file reference. This reader performs no network, subprocess, import of project
code, archive execution or test. Binary archives stay in the complete original.
"""
import hashlib
import json
import os
from pathlib import Path, PurePosixPath
import shutil
import stat
import time
import zipfile

B = Path(__file__).resolve().parent
ARCHIVE = B / "hanlin-companion-46432367634-attempt2-original.zip"
EXPECTED_BYTES = 234571203
EXPECTED_SHA = "0fbf3a0c565adfcf9a00992cb47d8716e1ee9a2fd679746acc44eb9c910a44c4"
PACKED_CAP = 256 * 1024**2
EXPANDED_CAP = 512 * 1024**2
MEMBER_CAP = 256 * 1024**2
RETAIN_CAP = 64 * 1024**2
START = time.monotonic()

def require(ok, message):
    if not ok:
        raise RuntimeError(message)

def memory():
    return next(int(s.split()[1]) * 1024 for s in Path('/proc/meminfo').read_text().splitlines()
                if s.startswith('MemAvailable:'))

def live():
    require(time.monotonic() - START <= 120, 'Original finite 120-second work bound')
    require(shutil.disk_usage(B).free >= 2 * 1024**3, 'Unchanged local 2GiB live disk floor')
    require(memory() >= 512 * 1024**2, 'Original 512MiB live memory floor')

def stable(s):
    return [s.st_dev, s.st_ino, s.st_mode, s.st_uid, s.st_gid, s.st_nlink,
            s.st_size, s.st_mtime_ns, s.st_ctime_ns]

def identity(raw):
    return {'bytes': len(raw), 'sha256': hashlib.sha256(raw).hexdigest(),
            'gitBlob': hashlib.sha1(b'blob ' + str(len(raw)).encode() + b'\0' + raw).hexdigest()}

def write(path, raw):
    path.parent.mkdir(parents=True, exist_ok=True)
    with path.open('xb') as f:
        f.write(raw)
        f.flush()
        os.fsync(f.fileno())
    require(path.read_bytes() == raw, 'Original whole readback differs')

initial = {'freeBytes': shutil.disk_usage(B).free, 'memoryAvailable': memory()}
require(initial['freeBytes'] >= 2 * 1024**3 + 128 * 1024**2 + RETAIN_CAP,
        'Fresh local admission failed')
require(initial['memoryAvailable'] >= 1536 * 1024**2, 'Original 1536MiB fresh memory floor')
before = ARCHIVE.lstat()
require(stat.S_ISREG(before.st_mode) and before.st_nlink == 1 and
        before.st_size == EXPECTED_BYTES <= PACKED_CAP, 'Exact original archive type/size differs')
fd = os.open(ARCHIVE, os.O_RDONLY | os.O_NOFOLLOW)
try:
    require(stable(os.fstat(fd)) == stable(before), 'Original ZIP changed before read')
    with os.fdopen(fd, 'rb', closefd=False) as f:
        sha = hashlib.sha256()
        while block := f.read(1024 * 1024):
            live()
            sha.update(block)
        require(sha.hexdigest() == EXPECTED_SHA, 'Complete original ZIP SHA differs')
        f.seek(0)
        with zipfile.ZipFile(f) as z:
            entries = z.infolist()
            require(0 < len(entries) <= 4096, 'Finite ZIP membership bound')
            names, folded, expanded = set(), set(), 0
            for e in entries:
                p = PurePosixPath(e.filename)
                require(not p.is_absolute() and str(p) == e.filename.rstrip('/') and
                        '..' not in p.parts and '\\' not in e.filename and '\0' not in e.filename,
                        'Unsafe original member path')
                require(e.filename not in names and e.filename.casefold() not in folded,
                        'Duplicate/case-alias original ZIP member')
                names.add(e.filename); folded.add(e.filename.casefold())
                require(not e.flag_bits & 1 and e.compress_type in (0, 8) and
                        0 <= e.file_size <= MEMBER_CAP, 'Original ZIP mode/encryption/size bound')
                expanded += e.file_size
                require(expanded <= EXPANDED_CAP, 'Original ZIP expanded total exceeds bound')
            causal = [e for e in entries if e.filename == 'app-split-evidence/composition-restore.receipt.json']
            require(len(causal) == 1 and 0 < causal[0].file_size <= 16 * 1024**2, 'Unique bounded original causal receipt absent')
            ordered = causal + [e for e in entries if e is not causal[0]]
            records, retained, total = [], [], 0
            for e in ordered:
                live()
                keep = (not e.is_dir() and PurePosixPath(e.filename).parent == PurePosixPath('app-split-evidence') and e.file_size <= 16 * 1024**2 and
                        PurePosixPath(e.filename).suffix.lower() in
                        ('.json', '.jsonl', '.log', '.txt', '.py', '.swift', '.yml', '.yaml', '.sh', '.rsp', '.plist'))
                if keep:
                    require(total + e.file_size <= RETAIN_CAP, 'Selected originals exceed 64MiB retention')
                sha, parts, count = hashlib.sha256(), [], 0
                with z.open(e) as member:
                    while block := member.read(512 * 1024):
                        live()
                        count += len(block)
                        require(count <= e.file_size, 'Member expansion exceeds central metadata')
                        sha.update(block)
                        if keep:
                            parts.append(block)
                require(count == e.file_size, 'Original member short read')
                row = {'path': e.filename, 'bytes': e.file_size, 'compressedBytes': e.compress_size,
                       'sha256': sha.hexdigest(), 'crc32': e.CRC, 'compression': e.compress_type,
                       'headerOffset': e.header_offset, 'externalAttr': e.external_attr,
                       'directory': e.is_dir(), 'wholeCRCAndSHARead': True}
                records.append(row)
                if keep:
                    raw = b''.join(parts)
                    target = B / 'originals' / e.filename
                    write(target, raw)
                    retained.append({**row, **identity(raw), 'localPath': str(target)})
                    total += len(raw)
                    if e is causal[0]:
                        require(len(raw) == 108264 and hashlib.sha256(raw).hexdigest() ==
                                '40c5620789050b63f3ce64cd013fdd2925576912b393a8b962e54a176cd46aa2',
                                'Whole current causal receipt differs from original job log')
                        value = json.loads(raw)
                        print(json.dumps({'causalReceipt': str(target), 'keys': list(value),
                              'status': value.get('status'), 'failure': value.get('failure'),
                              'error': value.get('error'), 'errors': value.get('errors'),
                              'lastCommands': [{k:c.get(k) for k in
                                  ('argv', 'exitCode', 'closed', 'failure', 'original', 'log')}
                                  for c in value.get('commands', [])[-3:]]}), flush=True)
        require(stable(os.fstat(fd)) == stable(before), 'Original ZIP changed during read')
finally:
    os.close(fd)
require(stable(ARCHIVE.lstat()) == stable(before), 'Original ZIP pathname changed')
receipt = {'schema': 'hanlin-companion-local-original-intake-v1', 'status': 'PASS_COMPLETE_ORIGINAL_CUSTODY',
           'runID': 46432367634, 'runAttempt': 2, 'jobID': 141926850489, 'artifactID': 15391341694,
           'sourceCommit': '48a0f040c6fa9c63c6c81946dee8586da55b3339',
           'archive': {'path': str(ARCHIVE), 'bytes': EXPECTED_BYTES, 'sha256': EXPECTED_SHA,
                       'metadata': stable(before)},
           'members': sorted(records, key=lambda r:r['path']), 'retained': retained,
           'expandedBytes': expanded, 'retainedBytes': total, 'initial': initial,
           'final': {'freeBytes': shutil.disk_usage(B).free, 'memoryAvailable': memory()},
           'elapsedSeconds': time.monotonic() - START, 'tests': 0, 'children': 0,
           'networkReadsByReader': 0, 'githubDownloads': 1,
           'selectedRolePolicy': 'Only top-level app-split-evidence text/source roles, <=16MiB each and <=64MiB total; every other member is CRC/SHA streamed but remains only in the whole original ZIP.',
           'qualification': 'Archive/source custody only; original workflow failure and original attempt1 queue cancellation stay unchanged.'}
raw = (json.dumps(receipt, indent=2) + '\n').encode()
write(B / 'intake.receipt.json', raw)
print(json.dumps({'status': receipt['status'], 'members': len(records), 'expandedBytes': expanded,
                  'retainedFiles': len(retained), 'retainedBytes': total, 'receipt': identity(raw),
                  'elapsedSeconds': receipt['elapsedSeconds']}), flush=True)
