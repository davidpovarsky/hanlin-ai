"""Bounded supplemental comparison of the original retained 0804 frameworks.

Successor to the frozen ar/sections functions in
docs/runtime/linux/integration-validation/compare-framework-macho-sections.py
(SHA256 658e4d43fc5a61caef9fa9f627bf96f647f458fd30e3f06ff3aa1ef2295fb79f)
and the frozen source-native-0804 compare-local-0804.py wrapper
(SHA256 94a2c261253449fdb46905101e974d49d831b763be35b5a5fc87cb4bd130346a).

The decoding layout and original bounds are retained. Section matching now uses
unique (segment, section) identities and reports every layout addition/removal.
Nothing is normalized. This program reads artifacts; it executes no artifact,
compiler, engine, subprocess, network request or upload. Import has no writes.
"""
import argparse
from contextlib import ExitStack
import datetime
import hashlib
import json
import os
from pathlib import Path
import stat
import struct
import time
import zipfile

PARSER_ORIGIN_SHA256 = '658e4d43fc5a61caef9fa9f627bf96f647f458fd30e3f06ff3aa1ef2295fb79f'
WRAPPER_ORIGIN_SHA256 = '94a2c261253449fdb46905101e974d49d831b763be35b5a5fc87cb4bd130346a'
MAX_CONTAINER = 512 * 1024 * 1024
MAX_AR = 64 * 1024 * 1024
MAX_MEMBERS = 4096
MAX_SECTIONS = 4096
MAX_REPORT = 16 * 1024 * 1024
PLATFORMS = ('macos-arm64', 'ios-arm64', 'ios-arm64-simulator')
LIBRARIES = ('LibSwipterm', 'LibSwiptermKernel')
ZERO_FILL_KINDS = (1, 12, 18)
# Exact BSD ar metadata names observed in the retained original six slices.
# This is a name allowlist, not an unknown-object format exemption.
RAW_METADATA_NAMES = frozenset(('__.SYMDEF', '__.SYMDEF SORTED'))


class FormatError(ValueError):
    pass


class AmbiguousSections(FormatError):
    pass


def require(condition, message):
    if not condition:
        raise FormatError(message)


def digest(data):
    return hashlib.sha256(data).hexdigest()


def ar(data):
    """Original BSD ar decoding, with explicit failures even under python -O."""
    require(len(data) <= MAX_AR and data[:8] == b'!<arch>\n', 'invalid/oversized ar header')
    offset, result = 8, []
    while offset < len(data):
        require(len(result) < MAX_MEMBERS and offset + 60 <= len(data), 'ar member/header bound')
        header = data[offset:offset + 60]
        require(header[-2:] == b'`\n', 'invalid ar member trailer')
        try:
            size = int(header[48:58])
            name = header[:16].decode('ascii').strip()
        except (ValueError, UnicodeError) as error:
            raise FormatError('invalid ar name/size') from error
        offset += 60
        require(0 <= size <= len(data) - offset, 'ar member payload outside archive')
        payload = data[offset:offset + size]
        if name.startswith('#1/'):
            try:
                name_size = int(name[3:])
                require(0 <= name_size <= min(size, 4096), 'ar extended name outside member')
                name = payload[:name_size].rstrip(b'\0').decode('utf-8')
            except (ValueError, UnicodeError) as error:
                raise FormatError('invalid ar extended name') from error
            payload = payload[name_size:]
        result.append((name, payload))
        offset += size + size % 2
    require(offset == len(data), 'ar padding/length mismatch')
    return result


def sections(data):
    """Decode the same little-endian Mach-O64 section format as the original."""
    if data[:4] != b'\xcf\xfa\xed\xfe':
        return None
    require(len(data) >= 32, 'truncated Mach-O64 header')
    header = struct.unpack_from('<8I', data)
    ncmds, sizeofcmds = header[4], header[5]
    require(ncmds <= 4096 and sizeofcmds <= len(data) - 32, 'Mach-O load-command bound')
    offset, rows = 32, []
    for _ in range(ncmds):
        require(offset + 8 <= 32 + sizeofcmds, 'truncated Mach-O load command')
        cmd, size = struct.unpack_from('<II', data, offset)
        require(size >= 8 and offset + size <= 32 + sizeofcmds, 'Mach-O load-command extent')
        if cmd == 0x19:
            require(size >= 72, 'truncated LC_SEGMENT_64')
            count = struct.unpack_from('<I', data, offset + 64)[0]
            require(72 + 80 * count <= size and len(rows) + count <= MAX_SECTIONS, 'Mach-O section-table bound')
            for index in range(count):
                section_offset = offset + 72 + index * 80
                values = struct.unpack_from('<16s16sQQIIIIIIII', data, section_offset)
                try:
                    name = values[0].rstrip(b'\0').decode('utf-8')
                    segment = values[1].rstrip(b'\0').decode('utf-8')
                except UnicodeError as error:
                    raise FormatError('invalid Mach-O section identity') from error
                length, start, flags = values[3], values[4], values[8]
                kind = flags & 0xff
                if kind in ZERO_FILL_KINDS:
                    payload_digest = None
                else:
                    require(start + length <= len(data), 'Mach-O section payload outside object')
                    payload_digest = digest(data[start:start + length])
                relocation_offset, relocation_count = values[6], values[7]
                require(relocation_offset + relocation_count * 8 <= len(data), 'Mach-O relocations outside object')
                rows.append({
                    'segment': segment, 'section': name, 'size': length, 'sha256': payload_digest,
                    'relocationsSHA256': digest(data[relocation_offset:relocation_offset + relocation_count * 8]),
                    'relocationCount': relocation_count,
                    'ordinal': len(rows) + 1, 'address': values[2], 'fileOffset': start,
                    'alignment': values[5], 'relocationOffset': relocation_offset,
                    'flags': flags, 'kind': kind, 'reserved': list(values[9:12]),
                    'sectionHeaderSHA256': digest(data[section_offset:section_offset + 80]),
                    'filePayloadPresent': kind not in ZERO_FILL_KINDS,
                })
        offset += size
    require(offset == 32 + sizeofcmds, 'Mach-O command-size mismatch')
    return rows


def keyed_sections(rows, side):
    result = {}
    for row in rows:
        key = row['segment'], row['section']
        if key in result:
            raise AmbiguousSections('%s duplicate section identity %r' % (side, key))
        result[key] = row
    return result


def compare_sections(baseline, local):
    left, right = keyed_sections(baseline, 'baseline'), keyed_sections(local, 'local')
    left_order, right_order = list(left), list(right)
    common = []
    for key in sorted(left.keys() & right.keys()):
        a, b = left[key], right[key]
        common.append({
            'baseline': a, 'local': b,
            'payloadChanged': a['sha256'] != b['sha256'] or a['filePayloadPresent'] != b['filePayloadPresent'],
            'sizeChanged': a['size'] != b['size'],
            'relocationsChanged': (a['relocationsSHA256'], a['relocationCount']) != (b['relocationsSHA256'], b['relocationCount']),
            'metadataChanged': [name for name in ('ordinal', 'address', 'fileOffset', 'alignment',
                'relocationOffset', 'flags', 'kind', 'reserved', 'sectionHeaderSHA256') if a[name] != b[name]],
        })
    added = [row for key, row in right.items() if key not in left]
    removed = [row for key, row in left.items() if key not in right]
    return {
        'matching': 'unique (segment, section); no byte or relocation normalization',
        'baselineSectionCount': len(baseline), 'localSectionCount': len(local),
        'baselineOrder': [list(key) for key in left_order], 'localOrder': [list(key) for key in right_order],
        'sameSectionOrder': left_order == right_order,
        'addedLocalSections': added, 'removedLocalSections': removed,
        'commonSections': common,
        'sectionRecordsIdentical': baseline == local,
        'semanticRelocationEquivalenceClaim': False,
    }


def compare_ar(library, platform, baseline, local):
    result = {'library': library, 'platform': platform, 'status': 'COMPARED',
        'baselineARSHA256': digest(baseline), 'localARSHA256': digest(local),
        'wholeARIdentical': baseline == local, 'members': []}
    try:
        left, right = ar(baseline), ar(local)
        require([name for name, _ in left] == [name for name, _ in right],
                'archive member count/name/order differs; no positional equivalence inferred')
        for index, ((name, a), (_, b)) in enumerate(zip(left, right)):
            row = {'index': index, 'name': name, 'baselineBytes': len(a), 'localBytes': len(b),
                'payloadIdentical': a == b, 'baselinePayloadSHA256': digest(a), 'localPayloadSHA256': digest(b)}
            try:
                sa, sb = sections(a), sections(b)
                if sa is None or sb is None:
                    row.update(baselineMachO64=sa is not None, localMachO64=sb is not None)
                    if sa is None and sb is None and name in RAW_METADATA_NAMES:
                        row.update(kind='RAW_BYTES_ONLY', metadataKind='BSD_AR_SYMBOL_INDEX')
                    else:
                        row.update(kind='UNSUPPORTED_OBJECT_FORMAT', status='PARSER_OR_FORMAT_LIMITATION',
                            error=('one-sided Mach-O64 member format' if (sa is None) != (sb is None)
                                   else 'unknown member format outside the explicit BSD ar metadata allowlist'))
                        result['status'] = 'LIMITED'
                else:
                    row.update(kind='MACHO64', baselineSections=sa, localSections=sb)
                    row['sectionComparison'] = compare_sections(sa, sb)
            except (FormatError, struct.error) as error:
                row.update(status='AMBIGUOUS_SECTION_IDENTITY' if isinstance(error, AmbiguousSections) else 'PARSER_OR_FORMAT_LIMITATION',
                           error=type(error).__name__ + ': ' + str(error))
                result['status'] = 'LIMITED'
            result['members'].append(row)
    except (FormatError, struct.error) as error:
        result.update(status='LIMITED', error=type(error).__name__ + ': ' + str(error))
    return result


def summary(row):
    differences = []
    layout_objects = []
    metadata_objects = []
    for member in row['members']:
        comparison = member.get('sectionComparison')
        if not comparison:
            continue
        if not comparison['sameSectionOrder']:
            layout_objects.append(member['name'])
        if any(change['metadataChanged'] for change in comparison['commonSections']):
            metadata_objects.append(member['name'])
        for side, field in (('only-local', 'addedLocalSections'), ('only-baseline', 'removedLocalSections')):
            for item in comparison[field]:
                differences.append({'member': member['name'], 'segment': item['segment'],
                    'section': item['section'], 'difference': side, 'size': item['size']})
        for change in comparison['commonSections']:
            if change['payloadChanged'] or change['sizeChanged'] or change['relocationsChanged']:
                differences.append({'member': member['name'], 'segment': change['baseline']['segment'],
                    'section': change['baseline']['section'], 'difference': 'common-section-bytes-or-relocations',
                    'payloadChanged': change['payloadChanged'], 'sizeChanged': change['sizeChanged'],
                    'relocationsChanged': change['relocationsChanged']})
    return {'library': row['library'], 'platform': row['platform'], 'status': row['status'],
        'wholeARIdentical': row['wholeARIdentical'], 'membersCompared': len(row['members']),
        'memberPayloadDifferences': [member['name'] for member in row['members'] if not member['payloadIdentical']],
        'sectionLayoutDifferentMembers': layout_objects,
        'sectionMetadataDifferentMembers': metadata_objects,
        'nonDWARFSectionDifferences': [item for item in differences if item['segment'] != '__DWARF'],
        'allSectionDifferences': differences,
        'limitations': [{'member': member['name'], 'status': member['status'], 'error': member['error']}
                       for member in row['members'] if 'error' in member],
        'error': row.get('error')}


def json_object(data):
    def unique(pairs):
        value = {}
        for key, item in pairs:
            require(key not in value, 'duplicate JSON key')
            value[key] = item
        return value
    return json.loads(data.decode('utf-8'), object_pairs_hook=unique,
                      parse_constant=lambda value: (_ for _ in ()).throw(FormatError('nonfinite JSON value')))


def read_bound(path, limit, expected=None):
    path = Path(path)
    require(path.is_absolute() and path.resolve() == path and not path.is_symlink(), 'input must be a canonical regular path')
    with path.open('rb') as stream:
        info = os.fstat(stream.fileno())
        require(stat.S_ISREG(info.st_mode) and info.st_size <= limit, 'input file/size bound')
        data = stream.read(limit + 1)
    require(len(data) == info.st_size and len(data) <= limit, 'input changed or exceeds bound')
    if expected is not None:
        require(digest(data) == expected, 'input SHA256 mismatch')
    return data


def open_verified_archive(stack, reference):
    path = Path(reference['path'])
    require(path.is_absolute() and path.resolve() == path and not path.is_symlink(), 'archive path must be canonical')
    require(type(reference['sizeBytes']) is int and 0 < reference['sizeBytes'] <= MAX_CONTAINER, 'archive size bound')
    descriptor = os.open(path, os.O_RDONLY | getattr(os, 'O_NOFOLLOW', 0))
    stream = stack.enter_context(os.fdopen(descriptor, 'rb'))
    info = os.fstat(stream.fileno())
    require(stat.S_ISREG(info.st_mode) and info.st_size == reference['sizeBytes'], 'archive size/type mismatch')
    hashed = hashlib.sha256()
    count = 0
    while True:
        block = stream.read(1024 * 1024)
        if not block:
            break
        count += len(block)
        require(count <= MAX_CONTAINER, 'archive grew beyond bound')
        hashed.update(block)
    require(count == reference['sizeBytes'] and hashed.hexdigest() == reference['sha256'], 'archive SHA256 mismatch')
    stream.seek(0)
    bundle = stack.enter_context(zipfile.ZipFile(stream))
    entries = bundle.infolist()
    require(len(entries) <= 512 and sum(item.file_size for item in entries) <= MAX_CONTAINER, 'ZIP expanded/member bound')
    require(len({item.filename for item in entries}) == len(entries), 'duplicate ZIP member name')
    return bundle, stream, (info.st_dev, info.st_ino, info.st_size, info.st_mtime_ns, info.st_ctime_ns)


def compare_retained(prior, check_budget=lambda: None, rows=None):
    references = prior['inputs']['archives']
    require(isinstance(references, list) and len(references) == 4, 'exact two-library/two-side input set required')
    indexed = {}
    for ref in references:
        key = ref['kind'], ref['library']
        require(key not in indexed, 'duplicate archive input identity')
        indexed[key] = ref
    require(set(indexed) == {(side, lib) for side in ('local', 'published0804') for lib in LIBRARIES}, 'wrong archive input set')
    if rows is None:
        rows = []
    for library in LIBRARIES:
        check_budget()
        with ExitStack() as stack:
            opened = {side: open_verified_archive(stack, indexed[(side, library)]) for side in ('published0804', 'local')}
            for platform in PLATFORMS:
                check_budget()
                member = library + '.xcframework/' + platform + '/' + library + '.framework/'
                member += ('Versions/A/' if platform == 'macos-arm64' else '') + library
                inputs = {}
                for side, (bundle, _, _) in opened.items():
                    info = bundle.getinfo(member)
                    require(not info.is_dir() and info.file_size <= MAX_AR, 'framework archive member bound')
                    require(stat.S_IFMT(info.external_attr >> 16) != stat.S_IFLNK, 'framework archive member is a symlink')
                    inputs[side] = bundle.read(member)  # CRC verified by ZipFile at EOF.
                    require(len(inputs[side]) == info.file_size, 'framework member size changed')
                rows.append(compare_ar(library, platform, inputs['published0804'], inputs['local']))
            for side, (_, stream, initial) in opened.items():
                info = os.fstat(stream.fileno())
                require((info.st_dev, info.st_ino, info.st_size, info.st_mtime_ns, info.st_ctime_ns) == initial,
                        'archive changed during inspection')
                stream.seek(0)
                hashed = hashlib.sha256()
                for _ in range(MAX_CONTAINER // (1024 * 1024) + 1):
                    block = stream.read(1024 * 1024)
                    if not block:
                        break
                    hashed.update(block)
                require(hashed.hexdigest() == indexed[(side, library)]['sha256'], 'archive hash changed during inspection')
    check_budget()
    return rows


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--prior-report', type=Path, required=True)
    parser.add_argument('--prior-report-sha256', required=True)
    parser.add_argument('--output-dir', type=Path, required=True)
    parser.add_argument('--maximum-seconds', type=int, default=120)
    args = parser.parse_args()
    require(1 <= args.maximum_seconds <= 180, 'analysis time bound must be1..180 seconds')
    started = time.monotonic()
    def budget():
        require(time.monotonic() - started <= args.maximum_seconds, 'analysis time budget exceeded')
    prior_bytes = read_bound(args.prior_report, 2 * 1024 * 1024, args.prior_report_sha256)
    prior = json_object(prior_bytes)
    require(prior.get('sourceRevision') == '3e36254af48c34214e739f5b5a0c09ae220a49ca' and
            prior.get('localRunID') == 'hanlin-local-0804-ff770f81-20261208-02' and
            prior.get('originRunID') == 48077466209 and prior.get('originAttempt') == 1,
            'not the closed original0804 source campaign')
    destination = args.output_dir.expanduser().absolute()
    require(destination.resolve() == destination and not destination.exists(), 'new owned output directory required')
    destination.mkdir()
    result = {'schema': 1, 'status': 'FAILED', 'priorReportSHA256': digest(prior_bytes),
        'priorStatusUnchanged': prior.get('status'), 'originalReportRewritten': False,
        'sourceRevision': prior['sourceRevision'], 'localRunID': prior['localRunID'],
        'originRunID': prior['originRunID'], 'originAttempt': prior['originAttempt'],
        'comparatorSHA256': digest(Path(__file__).read_bytes()),
        'derivation': {'originalParserSHA256': PARSER_ORIGIN_SHA256, 'originalWrapperSHA256': WRAPPER_ORIGIN_SHA256},
        'inputArchives': prior['inputs']['archives'], 'semanticEquivalenceClaim': False,
        'reproducibilityEstablished': False, 'securityAccepted': False, 'distributionAllowed': False,
        'artifactExecution': False, 'rawBytesNormalized': False, 'maximumSeconds': args.maximum_seconds}
    exit_code = 2
    try:
        result['details'] = []
        compare_retained(prior, budget, result['details'])
        result['summary'] = [summary(row) for row in result['details']]
        result['status'] = 'COMPLETE' if all(row['status'] == 'COMPARED' for row in result['details']) else 'LIMITED'
        require(read_bound(args.prior_report, 2 * 1024 * 1024) == prior_bytes, 'original report changed during analysis')
        exit_code = 0 if result['status'] == 'COMPLETE' else 2
    except (FormatError, OSError, ValueError, KeyError, zipfile.BadZipFile) as error:
        result.update(status='FAILED', error=type(error).__name__ + ': ' + str(error))
    finally:
        if 'details' in result:
            result['summary'] = [summary(row) for row in result['details']]
        result.update(completedAt=datetime.datetime.now(datetime.timezone.utc).isoformat(),
                      durationSeconds=time.monotonic() - started)
        encoded = (json.dumps(result, indent=2, sort_keys=True, allow_nan=False) + '\n').encode()
        require(len(encoded) <= MAX_REPORT, 'analysis report size bound exceeded')
        with (destination / 'comparison.json').open('xb') as output:
            output.write(encoded)
        print(json.dumps({'status': result['status'], 'report': str(destination / 'comparison.json'),
            'bytes': len(encoded), 'sha256': digest(encoded), 'semanticEquivalenceClaim': False}))
    return exit_code


if __name__ == '__main__':
    raise SystemExit(main())
