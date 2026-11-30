#!/usr/bin/env python3
"""Retain seven exact source/provenance members of the already-custodied Host ZIP."""
from pathlib import Path, PurePosixPath
import hashlib
import io
import json
import os
import shutil
import stat
import time
import zipfile

B = Path(__file__).resolve().parent
ARCHIVE = B / 'hanlin-host441-46464161362-attempt2-original.zip'
INNER = 'runtime-host/RuntimeHostResources.zip'
INNER_BYTES = 81951109
INNER_SHA = 'a443719925fc6089eb9b81b5d338d3d2cbb07e21b688032b41d7a1eb4a214cf7'
NAMES = ('MiniAppSDK/miniapp-sdk.json', 'package.json', 'package-lock.json',
         'MiniAppSDK/docs/miniapp-sdk/MANIFEST_REFERENCE.md',
         'MiniAppSDK/docs/miniapp-sdk/source-inventory.json',
         'MiniAppSDK/docs/miniapp-sdk/extension-reachability.json',
         'MiniAppSDK/docs/miniapp-sdk/extension-reachability.md')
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
    require(time.monotonic() - START <= 120, 'Unchanged finite work bound')
    require(shutil.disk_usage(B).free >= 2 * 1024**3, 'Unchanged live disk floor')
    require(memory() >= 512 * 1024**2, 'Unchanged live memory floor')

def meta(raw):
    return {'bytes': len(raw), 'sha256': hashlib.sha256(raw).hexdigest(),
            'gitBlob': hashlib.sha1(b'blob ' + str(len(raw)).encode() + b'\0' + raw).hexdigest()}

raw = (B / 'intake.receipt.json').read_bytes()
require(hashlib.sha256(raw).hexdigest() == 'f3b732d98abc710100a145b52352244ab4491a536b3e77a416aa58c871d919f5',
        'Whole original index differs')
index = json.loads(raw)
row = next(r for r in index['members'] if r['path'] == INNER)
require(row['bytes'] == INNER_BYTES and row['sha256'] == INNER_SHA and row['wholeCRCAndSHARead'],
        'Authentic packed Host identity differs')
raw = (B / 'selected-supplement.receipt.json').read_bytes()
require(hashlib.sha256(raw).hexdigest() == '2cf936fc6d0acc7abe840eaef5d42a9ede15790b5c143a58a0971be438b9bafe',
        'Existing retained-roles accounting differs')
already = json.loads(raw)['combinedRetainedBytes']
initial = {'freeBytes': shutil.disk_usage(B).free, 'memoryAvailable': memory()}
require(initial['freeBytes'] >= 2 * 1024**3 + 128 * 1024**2 + 64 * 1024**2
        and initial['memoryAvailable'] >= 1536 * 1024**2, 'Original fresh admission failed')
before = ARCHIVE.lstat()
require(stat.S_ISREG(before.st_mode) and before.st_nlink == 1 and before.st_size == 234618057,
        'Same original ZIP metadata differs')
fd = os.open(ARCHIVE, os.O_RDONLY | os.O_NOFOLLOW)
retained = []
try:
    require(stable(os.fstat(fd)) == stable(before), 'ZIP changed before read')
    with os.fdopen(fd, 'rb', closefd=False) as f, zipfile.ZipFile(f) as outer:
        entry = outer.getinfo(INNER)
        require(entry.file_size == INNER_BYTES and entry.CRC == row['crc32']
                and entry.header_offset == row['headerOffset'], 'Original inner member metadata differs')
        packed = outer.read(entry)
    require(len(packed) == INNER_BYTES and hashlib.sha256(packed).hexdigest() == INNER_SHA,
            'Whole original Host archive differs')
    live()
    with zipfile.ZipFile(io.BytesIO(packed)) as z:
        entries = z.infolist()
        require(len(entries) == 28821, 'Observed exact inner membership differs')
        seen, folded = set(), set()
        for e in entries:
            p = PurePosixPath(e.filename)
            require(not p.is_absolute() and '..' not in p.parts and '\\' not in e.filename
                    and '\0' not in e.filename and e.filename not in seen
                    and e.filename.casefold() not in folded and not e.flag_bits & 1,
                    'Unsafe/ambiguous original inner inventory')
            seen.add(e.filename)
            folded.add(e.filename.casefold())
        selected = [z.getinfo(n) for n in NAMES]
        require(all(not e.is_dir() and 0 < e.file_size <= 16 * 1024**2 for e in selected),
                'Original per-role retention bound')
        total = sum(e.file_size for e in selected)
        require(already + total <= 64 * 1024**2, 'Original combined retention bound')
        for e in selected:
            live()
            raw = z.read(e)
            require(len(raw) == e.file_size, 'Selected inner member short read')
            target = B / 'packed-host-originals' / e.filename
            target.parent.mkdir(parents=True, exist_ok=True)
            with target.open('xb') as out:
                out.write(raw)
                out.flush()
                os.fsync(out.fileno())
            require(target.read_bytes() == raw, 'Original retained member changed')
            retained.append({'path': e.filename, **meta(raw), 'crc32': e.CRC,
                             'mode': e.external_attr >> 16, 'localPath': str(target)})
    require(stable(os.fstat(fd)) == stable(before), 'ZIP changed during read')
finally:
    os.close(fd)
require(stable(ARCHIVE.lstat()) == stable(before), 'ZIP pathname changed')
manifest = json.loads((B / 'packed-host-originals/MiniAppSDK/miniapp-sdk.json').read_bytes())
inputs = manifest['sourceInputs']
encoded = json.dumps(inputs, ensure_ascii=False, separators=(',', ':')).encode()
require(len(inputs) == 404 and len({r['path'] for r in inputs}) == 404
        and hashlib.sha256(encoded).hexdigest() == manifest['inputSHA256']
        == '0e93d8c8de9a684e9d3e65abf471b48616ece3c1193369a8f40a616d78807363',
        'Original complete SDK404 fingerprint differs')
result = {'schema': 'host441-packed-source-original-custody-v1', 'status': 'PASS_SELECTED_PACKED_ORIGINALS',
          'parentArchive': row, 'selected': retained, 'retainedBytes': total,
          'combinedRetainedBytes': already + total, 'innerInventoryMembers': len(entries),
          'wholeInnerArchiveSHA256': INNER_SHA, 'wholeInnerMemberCRCClaimed': False,
          'sourceInputs': len(inputs), 'sdkInputSHA256': manifest['inputSHA256'],
          'initial': initial, 'elapsedSeconds': time.monotonic() - START,
          'network': 0, 'children': 0, 'tests': 0, 'outerWholeZIPReplay': False}
raw = (json.dumps(result, indent=2) + '\n').encode()
(B / 'packed-source-custody.receipt.json').open('xb').write(raw)
print(json.dumps({'status': result['status'], 'sourceInputs': len(inputs), 'retainedBytes': total,
                  'combinedRetainedBytes': result['combinedRetainedBytes'], 'receipt': meta(raw)}))
