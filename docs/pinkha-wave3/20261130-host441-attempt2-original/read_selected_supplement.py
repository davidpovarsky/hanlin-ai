#!/usr/bin/env python3
"""Same already-whole-qualified ZIP; six named original text roles only."""
from pathlib import Path
import hashlib
import json
import os
import shutil
import stat
import time
import zipfile

B = Path(__file__).resolve().parent
ARCHIVE = B / 'hanlin-host441-46464161362-attempt2-original.zip'
INDEX = B / 'intake.receipt.json'
INDEX_SHA = 'f3b732d98abc710100a145b52352244ab4491a536b3e77a416aa58c871d919f5'
SELECTED = (
    'runtime-host/host-metadata.json',
    'app-split-evidence/host-refresh/native-compiler-identities.original.json',
    'app-split-evidence/host-refresh/native-compiler-originals/ExpoUI.source-build-receipt.json',
    'app-split-evidence/host-refresh/native-compiler-originals/ExpoAsset.source-build-receipt.json',
    'app-split-evidence/host-refresh/native-nineteen-install.original.json',
    'app-split-evidence/prepared-native/native-artifacts.json',
)
START = time.monotonic()

def require(ok, message):
    if not ok:
        raise RuntimeError(message)

def memory():
    return next(int(s.split()[1]) * 1024 for s in Path('/proc/meminfo').read_text().splitlines()
                if s.startswith('MemAvailable:'))

def stable(s):
    return [s.st_dev, s.st_ino, s.st_mode, s.st_uid, s.st_gid, s.st_nlink,
            s.st_size, s.st_mtime_ns, s.st_ctime_ns]

def live():
    require(time.monotonic() - START <= 120, 'Original finite work bound')
    require(shutil.disk_usage(B).free >= 2 * 1024**3, 'Original live disk floor')
    require(memory() >= 512 * 1024**2, 'Original live memory floor')

raw_index = INDEX.read_bytes()
require(hashlib.sha256(raw_index).hexdigest() == INDEX_SHA, 'Whole authenticated index differs')
index = json.loads(raw_index)
require(index['status'] == 'PASS_COMPLETE_ORIGINAL_CUSTODY'
        and index['archive']['bytes'] == 234618057
        and index['archive']['sha256'] == 'c3d74f42f5cd110ffb083b73b5656a8b47c36b6997c869c9eab398a784f6ce8d',
        'Prior whole-custody identity differs')
rows = {row['path']: row for row in index['members']}
require(len(rows) == len(index['members']) == 449, 'Exact original membership differs')
names = SELECTED
require(all(name in rows and rows[name]['wholeCRCAndSHARead'] and
            0 < rows[name]['bytes'] <= 16 * 1024**2 for name in names), 'Named role absent')
total = sum(rows[name]['bytes'] for name in names)
require(index['retainedBytes'] + total <= 64 * 1024**2, 'Original combined retention cap')
initial = {'freeBytes': shutil.disk_usage(B).free, 'memoryAvailable': memory()}
require(initial['freeBytes'] >= 2 * 1024**3 + 128 * 1024**2 + 64 * 1024**2
        and initial['memoryAvailable'] >= 1536 * 1024**2, 'Original fresh admission failed')
before = ARCHIVE.lstat()
require(stat.S_ISREG(before.st_mode) and before.st_nlink == 1 and before.st_size == 234618057,
        'Exact retained ZIP metadata differs')
fd = os.open(ARCHIVE, os.O_RDONLY | os.O_NOFOLLOW)
retained = []
try:
    require(stable(os.fstat(fd)) == stable(before), 'ZIP changed before selected read')
    with os.fdopen(fd, 'rb', closefd=False) as f, zipfile.ZipFile(f) as z:
        for name in names:
            live()
            entry = z.getinfo(name)
            expected = rows[name]
            require(entry.file_size == expected['bytes'] and entry.CRC == expected['crc32']
                    and entry.compress_size == expected['compressedBytes']
                    and entry.header_offset == expected['headerOffset']
                    and entry.external_attr == expected['externalAttr'], 'Original central metadata differs')
            raw = z.read(entry)
            require(len(raw) == expected['bytes'] and hashlib.sha256(raw).hexdigest() == expected['sha256'],
                    'Selected original bytes differ')
            target = B / 'originals' / name
            target.parent.mkdir(parents=True, exist_ok=True)
            with target.open('xb') as out:
                out.write(raw)
                out.flush()
                os.fsync(out.fileno())
            require(target.read_bytes() == raw, 'Selected original readback differs')
            retained.append({**expected, 'localPath': str(target),
                             'gitBlob': hashlib.sha1(b'blob ' + str(len(raw)).encode() + b'\0' + raw).hexdigest()})
    require(stable(os.fstat(fd)) == stable(before), 'ZIP changed during selected read')
finally:
    os.close(fd)
require(stable(ARCHIVE.lstat()) == stable(before), 'ZIP pathname changed')
result = {'schema': 'host441-same-archive-selected-original-supplement-v1',
          'status': 'PASS_SELECTED_ORIGINAL_CUSTODY', 'wholeOriginalIndexSHA256': INDEX_SHA,
          'retained': retained, 'retainedBytes': total,
          'combinedRetainedBytes': index['retainedBytes'] + total,
          'wholeZIPRehashedAgain': False, 'githubDownloads': 0, 'networkReads': 0,
          'children': 0, 'tests': 0, 'initial': initial,
          'elapsedSeconds': time.monotonic() - START}
raw = (json.dumps(result, indent=2) + '\n').encode()
(B / 'selected-supplement.receipt.json').open('xb').write(raw)
print(json.dumps({'status': result['status'], 'retainedBytes': total,
                  'files': len(retained), 'receiptSHA256': hashlib.sha256(raw).hexdigest()}))
