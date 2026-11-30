#!/usr/bin/env python3
"""Stream the same authenticated complete ZIP after bounded copy retention stopped.

The original 64MiB retention refusal remains literal. This distinct reader creates
no additional extracted originals: it reads/CRC/SHA-checks every bounded member
and rejoins only the already retained originals to their exact archive bytes.
The complete packed original is durably preserved; no network, project import,
subprocess, archive execution or test is performed.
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
ARCHIVE = B / "hanlin-companion-46417764890-original.zip"
EXPECTED_BYTES = 243800365
EXPECTED_SHA = "5dd789ce145541622e758b3a39259b161952f8fa597686d81e663ee434c55fa0"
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
            causal = [e for e in entries if e.filename.endswith('/composition-paired.receipt.json')]
            require(len(causal) == 1 and 0 < causal[0].file_size <= 16 * 1024**2, 'Unique bounded original causal receipt absent')
            ordered = causal + [e for e in entries if e is not causal[0]]
            records, retained, total = [], [], 0
            for e in ordered:
                live()
                target = B / 'originals' / e.filename
                keep = target.exists()
                target_before = target.lstat() if keep else None
                if keep:
                    require(not e.is_dir() and e.file_size <= 16 * 1024**2 and
                            PurePosixPath(e.filename).suffix.lower() in
                            ('.json', '.jsonl', '.log', '.txt', '.py', '.swift', '.yml', '.yaml', '.sh', '.rsp', '.plist'),
                            'Previously retained role is outside original finite selection')
                    require(stat.S_ISREG(target_before.st_mode) and target_before.st_nlink == 1 and
                            target_before.st_size == e.file_size, 'Existing original type or length differs')
                    require(total + e.file_size <= RETAIN_CAP, 'Selected originals exceed 64MiB retention')
                sha, count = hashlib.sha256(), 0
                with z.open(e) as member:
                    while block := member.read(512 * 1024):
                        live()
                        count += len(block)
                        require(count <= e.file_size, 'Member expansion exceeds central metadata')
                        sha.update(block)
                require(count == e.file_size, 'Original member short read')
                row = {'path': e.filename, 'bytes': e.file_size, 'compressedBytes': e.compress_size,
                       'sha256': sha.hexdigest(), 'crc32': e.CRC, 'compression': e.compress_type,
                       'headerOffset': e.header_offset, 'externalAttr': e.external_attr,
                       'directory': e.is_dir(), 'wholeCRCAndSHARead': True}
                records.append(row)
                if keep:
                    original_fd = os.open(target, os.O_RDONLY | os.O_NOFOLLOW)
                    try:
                        require(stable(os.fstat(original_fd)) == stable(target_before),
                                'Existing original changed before stable whole read')
                        original_sha = hashlib.sha256()
                        original_git = hashlib.sha1(b'blob ' + str(e.file_size).encode() + b'\0')
                        read_bytes = 0
                        with os.fdopen(original_fd, 'rb', closefd=False) as original:
                            while block := original.read(512 * 1024):
                                live(); read_bytes += len(block)
                                require(read_bytes <= e.file_size, 'Existing original grew')
                                original_sha.update(block); original_git.update(block)
                        require(read_bytes == e.file_size and original_sha.hexdigest() == row['sha256'],
                                'Existing original is not whole-identical to its ZIP member')
                        require(stable(os.fstat(original_fd)) == stable(target_before),
                                'Existing original changed during stable whole read')
                    finally:
                        os.close(original_fd)
                    require(stable(target.lstat()) == stable(target_before), 'Original pathname changed')
                    retained.append({**row, 'gitBlob': original_git.hexdigest(),
                                     'metadata': stable(target_before), 'localPath': str(target)})
                    total += e.file_size
            physical = []
            for target in (B / 'originals').rglob('*'):
                live()
                if target.is_dir():
                    require(not target.is_symlink(), 'Original directory is a symlink')
                    continue
                require(not target.is_symlink(), 'Original leaf is a symlink')
                physical.append(target.relative_to(B / 'originals').as_posix())
                require(len(physical) <= 4096, 'Original retained membership bound')
            require(sorted(physical) == sorted(row['path'] for row in retained),
                    'Existing originals contain a role outside the authenticated ZIP')
        require(stable(os.fstat(fd)) == stable(before), 'Original ZIP changed during read')
finally:
    os.close(fd)
require(stable(ARCHIVE.lstat()) == stable(before), 'Original ZIP pathname changed')
receipt = {'schema': 'hanlin-companion-local-original-intake-v1', 'status': 'PASS_COMPLETE_ZIP_STREAM_VERIFICATION_AND_RETAINED_ORIGINAL_JOIN',
           'runID': 46417764890, 'jobID': 141844736902, 'artifactID': 15379873820,
           'sourceCommit': '19a2914573ae281f2cb41510abd78e4543d63734',
           'archive': {'path': str(ARCHIVE), 'bytes': EXPECTED_BYTES, 'sha256': EXPECTED_SHA,
                       'metadata': stable(before)},
           'members': sorted(records, key=lambda r:r['path']), 'retained': retained,
           'expandedBytes': expanded, 'retainedBytes': total, 'newExtractedOriginalBytes': 0,
           'priorIntake': {'status': 'FAILED_ORIGINAL_64MIB_RETENTION_BOUND', 'exitCode': 1,
               'readerGitBlob': 'd7c4b86c73649c5495b068c919d63d8fc8bcd82e'},
           'durableOriginal': {'libraryFileID': 'libfile_fde3_f-eb1461aa0d3481918e1e7587cec6bb19_d52b211aea588191a4774fdc87e8f421',
               'fileID': 'file_00000000d2988212b096bfba4095ca7e', 'version': 0},
           'initial': initial,
           'final': {'freeBytes': shutil.disk_usage(B).free, 'memoryAvailable': memory()},
           'elapsedSeconds': time.monotonic() - START, 'tests': 0, 'children': 0,
           'networkReadsByReader': 0, 'githubDownloads': 1,
           'qualification': 'All bounded original members CRC/SHA-read; existing retained roles joined. No additional originals extracted. Original workflow and prior reader failures remain unchanged.'}
raw = (json.dumps(receipt, indent=2) + '\n').encode()
require(len(raw) <= 2 * 1024**2, 'Finite derived receipt metadata bound')
write(B / 'stream-verification.receipt.json', raw)
print(json.dumps({'status': receipt['status'], 'members': len(records), 'expandedBytes': expanded,
                  'retainedFiles': len(retained), 'retainedBytes': total, 'receipt': identity(raw),
                  'elapsedSeconds': receipt['elapsedSeconds']}), flush=True)
