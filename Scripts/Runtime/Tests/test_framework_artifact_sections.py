"""Focused byte-format controls; all archives are tiny synthetic fixtures.

These tests never open the closed original framework containers and execute no
artifact, compiler, guest runtime, network request or upload.
"""
from contextlib import ExitStack
import copy
import hashlib
import json
from pathlib import Path
import struct
import sys
import tempfile
import unittest
import warnings
import zipfile

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import compare_framework_artifact_sections as comparison


def macho(items):
    """Construct independently specified Mach-O64 headers and byte payloads."""
    command_size = 72 + 80 * len(items)
    body = bytearray()
    rows = []
    for item in items:
        segment, name, payload = item[:3]
        flags = item[3] if len(item) > 3 else 0
        relocations = item[4] if len(item) > 4 else b''
        zero_fill = flags & 255 in (1, 12, 18)
        length = payload if zero_fill else len(payload)
        offset = 0 if zero_fill else 32 + command_size + len(body)
        if not zero_fill:
            body.extend(payload)
        rows.append([segment, name, length, offset, flags, relocations])
    headers = []
    for segment, name, length, offset, flags, relocations in rows:
        relocation_offset = 32 + command_size + len(body) if relocations else 0
        body.extend(relocations)
        headers.append(struct.pack('<16s16sQQIIIIIIII', name.encode(), segment.encode(), 0, length,
            offset, 0, relocation_offset, len(relocations) // 8, flags, 0, 0, 0))
    header = struct.pack('<8I', 0xfeedfacf, 0x0100000c, 0, 1, 1, command_size, 0, 0)
    segment = struct.pack('<II16sQQQQiiII', 0x19, command_size, b'', 0, 0, 0, 0, 7, 7, len(items), 0)
    return header + segment + b''.join(headers) + body


def archive(members):
    result = bytearray(b'!<arch>\n')
    for name, payload in members:
        encoded_name = name.encode()
        payload = encoded_name + payload
        header = ('#1/' + str(len(encoded_name))).ljust(16) + '0'.ljust(12) + '0'.ljust(6) + '0'.ljust(6)
        header += '100644'.ljust(8) + str(len(payload)).ljust(10) + '`\n'
        result.extend(header.encode() + payload + (b'\n' if len(payload) % 2 else b''))
    return bytes(result)


def member_comparison(left, right, name='000005.o'):
    return comparison.compare_ar('LibSwipterm', 'macos-arm64', archive([(name, left)]), archive([(name, right)]))


class SectionIdentityControls(unittest.TestCase):
    def test_added_cstring_and_changed_classname_remain_explicit_differences(self):
        left = macho([('__TEXT', '__text', b'code'), ('__TEXT', '__objc_classname', b'A\0\1\0B\0')])
        right = macho([('__TEXT', '__text', b'code'), ('__TEXT', '__objc_classname', b'A\0B\0'),
                       ('__TEXT', '__cstring', b'\1\0', 2)])
        result = member_comparison(left, right)
        self.assertEqual(result['status'], 'COMPARED')
        row = result['members'][0]['sectionComparison']
        self.assertEqual([(x['segment'], x['section'], x['size']) for x in row['addedLocalSections']],
                         [('__TEXT', '__cstring', 2)])
        self.assertEqual(row['removedLocalSections'], [])
        self.assertFalse(row['sameSectionOrder'])
        self.assertFalse(row['sectionRecordsIdentical'])
        changed = next(x for x in row['commonSections'] if x['baseline']['section'] == '__objc_classname')
        self.assertTrue(changed['payloadChanged'])
        self.assertTrue(changed['sizeChanged'])
        self.assertEqual(result['members'][0]['baselinePayloadSHA256'], hashlib.sha256(left).hexdigest())
        self.assertEqual(result['members'][0]['localPayloadSHA256'], hashlib.sha256(right).hexdigest())

    def test_removed_section_is_reported_without_intersection_only_equality(self):
        left = macho([('__TEXT', '__text', b'code'), ('__TEXT', '__cstring', b'x\0', 2)])
        right = macho([('__TEXT', '__text', b'code')])
        row = member_comparison(left, right)['members'][0]['sectionComparison']
        self.assertEqual([x['section'] for x in row['removedLocalSections']], ['__cstring'])
        self.assertEqual(row['addedLocalSections'], [])
        self.assertFalse(row['sectionRecordsIdentical'])

    def test_reordering_matches_by_identity_and_preserves_original_ordinals(self):
        values = [('__TEXT', '__text', b'code'), ('__DATA', '__data', b'data')]
        row = member_comparison(macho(values), macho(values[::-1]))['members'][0]['sectionComparison']
        self.assertFalse(row['sameSectionOrder'])
        self.assertFalse(row['sectionRecordsIdentical'])
        self.assertEqual(row['addedLocalSections'], [])
        self.assertTrue(all(not x['payloadChanged'] for x in row['commonSections']))
        self.assertTrue(all(x['baseline']['ordinal'] != x['local']['ordinal'] for x in row['commonSections']))

    def test_duplicate_identity_is_ambiguous_even_when_both_objects_match(self):
        value = macho([('__TEXT', '__text', b'A'), ('__TEXT', '__text', b'B')])
        result = member_comparison(value, value)
        self.assertEqual(result['status'], 'LIMITED')
        self.assertEqual(result['members'][0]['status'], 'AMBIGUOUS_SECTION_IDENTITY')
        self.assertNotIn('sectionComparison', result['members'][0])
        self.assertEqual(len(result['members'][0]['baselineSections']), 2)

    def test_duplicate_identity_on_only_one_side_is_ambiguous(self):
        left = macho([('__TEXT', '__text', b'A')])
        right = macho([('__TEXT', '__text', b'A'), ('__TEXT', '__text', b'B')])
        self.assertEqual(member_comparison(left, right)['members'][0]['status'], 'AMBIGUOUS_SECTION_IDENTITY')

    def test_raw_relocations_are_not_normalized_when_section_contents_match(self):
        left = macho([('__TEXT', '__text', b'code', 0, bytes.fromhex('0000000001000000'))])
        right = macho([('__TEXT', '__text', b'code', 0, bytes.fromhex('0000000002000000'))])
        row = member_comparison(left, right)['members'][0]['sectionComparison']
        self.assertTrue(row['commonSections'][0]['relocationsChanged'])
        self.assertFalse(row['semanticRelocationEquivalenceClaim'])
        self.assertNotEqual(row['commonSections'][0]['baseline']['relocationsSHA256'],
                            row['commonSections'][0]['local']['relocationsSHA256'])

    def test_section_flags_and_header_changes_are_visible_with_same_payload(self):
        left = macho([('__TEXT', '__text', b'code', 0)])
        right = macho([('__TEXT', '__text', b'code', 0x80000400)])
        result = member_comparison(left, right)
        row = result['members'][0]['sectionComparison']
        self.assertFalse(row['sectionRecordsIdentical'])
        self.assertFalse(row['commonSections'][0]['payloadChanged'])
        self.assertIn('flags', row['commonSections'][0]['metadataChanged'])
        self.assertIn('sectionHeaderSHA256', row['commonSections'][0]['metadataChanged'])
        self.assertEqual(comparison.summary(result)['sectionMetadataDifferentMembers'], ['000005.o'])

    def test_kernel_code_unwind_and_relocation_differences_are_preserved(self):
        left = macho([('__TEXT', '__text', b'old', 0, b'\0' * 8), ('__LD', '__compact_unwind', b'12345678')])
        right = macho([('__TEXT', '__text', b'new-code', 0, b'\1' * 8), ('__LD', '__compact_unwind', b'abcdefgh')])
        result = member_comparison(left, right, 'runtime.c.o')
        changes = comparison.summary(result)['nonDWARFSectionDifferences']
        self.assertEqual({(x['segment'], x['section']) for x in changes},
                         {('__TEXT', '__text'), ('__LD', '__compact_unwind')})
        text = next(x for x in changes if x['section'] == '__text')
        self.assertTrue(text['payloadChanged'] and text['sizeChanged'] and text['relocationsChanged'])

    def test_non_macho_members_are_only_compared_as_raw_bytes(self):
        result = member_comparison(b'old-symbol-table', b'new-symbol-table', '__.SYMDEF')
        row = result['members'][0]
        self.assertEqual(row['kind'], 'RAW_BYTES_ONLY')
        self.assertFalse(row['payloadIdentical'])
        self.assertNotIn('sectionComparison', row)

    def test_archive_member_order_mismatch_is_not_silently_rematched(self):
        a = archive([('a', b'1'), ('b', b'2')]); b = archive([('b', b'2'), ('a', b'1')])
        result = comparison.compare_ar('test', 'test', a, b)
        self.assertEqual(result['status'], 'LIMITED')
        self.assertIn('member count/name/order differs', result['error'])


class ObjectFormatControls(unittest.TestCase):
    def test_unknown_magic_preserves_raw_hashes_and_marks_slice_limited(self):
        for name in ('unknown.o', '__.SYMDEF.fake', '__.SYMDEF_64'):
            for left, right in ((b'unknown-format', b'unknown-format'), (b'\x7fELFold', b'\x7fELFnew')):
                with self.subTest(name=name, left=left, right=right):
                    result = member_comparison(left, right, name)
                    row = result['members'][0]
                    self.assertEqual(result['status'], 'LIMITED')
                    self.assertEqual(row['kind'], 'UNSUPPORTED_OBJECT_FORMAT')
                    self.assertFalse(row['baselineMachO64'])
                    self.assertFalse(row['localMachO64'])
                    self.assertEqual(row['baselinePayloadSHA256'], hashlib.sha256(left).hexdigest())
                    self.assertEqual(row['localPayloadSHA256'], hashlib.sha256(right).hexdigest())
                    self.assertEqual(row['payloadIdentical'], left == right)
                    self.assertNotIn('sectionComparison', row)
                    self.assertEqual(comparison.summary(result)['limitations'][0]['member'], name)

    def test_one_sided_macho_is_unsupported_even_under_metadata_name(self):
        valid = macho([('__TEXT', '__text', b'code')])
        for name in ('one-sided.o', '__.SYMDEF', '__.SYMDEF SORTED'):
            for left, right in ((valid, b'unknown'), (b'unknown', valid)):
                with self.subTest(name=name, left_is_macho=left == valid):
                    result = member_comparison(left, right, name)
                    row = result['members'][0]
                    self.assertEqual(result['status'], 'LIMITED')
                    self.assertEqual(row['kind'], 'UNSUPPORTED_OBJECT_FORMAT')
                    self.assertEqual(row['baselineMachO64'], left == valid)
                    self.assertEqual(row['localMachO64'], right == valid)
                    self.assertEqual(row['baselinePayloadSHA256'], hashlib.sha256(left).hexdigest())
                    self.assertEqual(row['localPayloadSHA256'], hashlib.sha256(right).hexdigest())
                    self.assertIn('one-sided', row['error'])
                    self.assertNotIn('sectionComparison', row)

    def test_only_observed_symbol_metadata_names_retain_raw_comparison(self):
        self.assertEqual(comparison.RAW_METADATA_NAMES, frozenset(('__.SYMDEF', '__.SYMDEF SORTED')))
        for name in comparison.RAW_METADATA_NAMES:
            for left, right in ((b'index', b'index'), (b'old-index', b'new-index')):
                with self.subTest(name=name, identical=left == right):
                    result = member_comparison(left, right, name)
                    row = result['members'][0]
                    self.assertEqual(result['status'], 'COMPARED')
                    self.assertEqual(row['kind'], 'RAW_BYTES_ONLY')
                    self.assertEqual(row['metadataKind'], 'BSD_AR_SYMBOL_INDEX')
                    self.assertEqual(row['payloadIdentical'], left == right)
                    self.assertEqual(row['baselinePayloadSHA256'], hashlib.sha256(left).hexdigest())
                    self.assertEqual(row['localPayloadSHA256'], hashlib.sha256(right).hexdigest())
                    self.assertNotIn('sectionComparison', row)
                    self.assertEqual(comparison.summary(result)['limitations'], [])


class BoundsControls(unittest.TestCase):
    def test_truncated_ar_header_payload_padding_and_extended_name_rejected(self):
        valid = archive([('a', b'xx')])
        cases = [valid[:20], valid[:-3], valid[:-1]]
        bad_name = bytearray(valid); bad_name[8:24] = b'#1/4096'.ljust(16); cases.append(bytes(bad_name))
        for data in cases:
            with self.subTest(length=len(data)), self.assertRaises(comparison.FormatError):
                comparison.ar(data)

    def test_macho_header_command_and_section_bounds_remain_fail_closed(self):
        valid = macho([('__TEXT', '__text', b'code')])
        cases = [valid[:16]]
        for offset, value in [(16, 4097), (20, len(valid)), (36, 7), (96, 2),
                              (32 + 72 + 48, len(valid) + 1), (32 + 72 + 56, len(valid) + 8)]:
            data = bytearray(valid); struct.pack_into('<I', data, offset, value); cases.append(bytes(data))
        for data in cases:
            with self.subTest(header=data[:32].hex()), self.assertRaises(comparison.FormatError):
                comparison.sections(data)

    def test_malformed_recognized_object_remains_limited_not_compared(self):
        value = b'\xcf\xfa\xed\xfe' + b'\0' * 8
        result = member_comparison(value, value)
        self.assertEqual(result['status'], 'LIMITED')
        self.assertEqual(result['members'][0]['status'], 'PARSER_OR_FORMAT_LIMITATION')

    def test_original_zero_fill_types_keep_no_file_payload_and_retain_size(self):
        for kind in (1, 12, 18):
            with self.subTest(kind=kind):
                row = comparison.sections(macho([('__DATA', '__bss', 64, kind)]))[0]
                self.assertIsNone(row['sha256'])
                self.assertFalse(row['filePayloadPresent'])
                self.assertEqual(row['size'], 64)

    def test_duplicate_or_nonfinite_json_cannot_supply_provenance(self):
        for raw in (b'{"sha256":"a","sha256":"b"}', b'{"size":NaN}'):
            with self.subTest(raw=raw), self.assertRaises(comparison.FormatError):
                comparison.json_object(raw)


class SyntheticContainerControls(unittest.TestCase):
    def fixtures(self, root):
        refs = []
        for library in comparison.LIBRARIES:
            for side in ('published0804', 'local'):
                path = root / (library + '-' + side + '.zip')
                obj = macho([('__TEXT', '__text', b'code')])
                if side == 'local':
                    obj = macho([('__TEXT', '__text', b'code'), ('__TEXT', '__cstring', b'\1\0', 2)])
                with zipfile.ZipFile(path, 'w') as bundle:
                    for platform in comparison.PLATFORMS:
                        member = library + '.xcframework/' + platform + '/' + library + '.framework/'
                        member += ('Versions/A/' if platform == 'macos-arm64' else '') + library
                        bundle.writestr(member, archive([('synthetic.o', obj)]))
                data = path.read_bytes()
                refs.append({'kind': side, 'library': library, 'path': str(path.resolve()),
                             'sizeBytes': len(data), 'sha256': hashlib.sha256(data).hexdigest()})
        return {'inputs': {'archives': refs}}

    def test_all_six_synthetic_slices_compare_and_inputs_remain_unchanged(self):
        with tempfile.TemporaryDirectory() as temp:
            prior = self.fixtures(Path(temp))
            before = {x['path']: Path(x['path']).read_bytes() for x in prior['inputs']['archives']}
            result = comparison.compare_retained(prior)
            self.assertEqual(len(result), 6)
            self.assertTrue(all(x['status'] == 'COMPARED' for x in result))
            self.assertTrue(all(x['members'][0]['sectionComparison']['addedLocalSections'] for x in result))
            self.assertTrue(all(Path(name).read_bytes() == data for name, data in before.items()))

    def test_archive_hash_mismatch_rejected_before_comparison(self):
        with tempfile.TemporaryDirectory() as temp:
            prior = self.fixtures(Path(temp)); prior['inputs']['archives'][0]['sha256'] = '0' * 64
            with self.assertRaisesRegex(comparison.FormatError, 'SHA256 mismatch'):
                comparison.compare_retained(prior)

    def test_duplicate_zip_member_is_rejected(self):
        with tempfile.TemporaryDirectory() as temp:
            path = Path(temp).resolve() / 'duplicate.zip'
            with warnings.catch_warnings():
                warnings.simplefilter('ignore', UserWarning)
                with zipfile.ZipFile(path, 'w') as bundle:
                    bundle.writestr('same', b'A'); bundle.writestr('same', b'B')
            data = path.read_bytes(); ref = {'path': str(path), 'sizeBytes': len(data), 'sha256': hashlib.sha256(data).hexdigest()}
            with ExitStack() as stack, self.assertRaisesRegex(comparison.FormatError, 'duplicate ZIP'):
                comparison.open_verified_archive(stack, ref)

    def test_symlink_container_path_is_rejected(self):
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp).resolve(); prior = self.fixtures(root)
            ref = copy.deepcopy(prior['inputs']['archives'][0]); link = root / 'redirect.zip'
            link.symlink_to(ref['path']); ref['path'] = str(link)
            with ExitStack() as stack, self.assertRaisesRegex(comparison.FormatError, 'canonical'):
                comparison.open_verified_archive(stack, ref)

    def test_input_mutation_during_read_is_detected(self):
        with tempfile.TemporaryDirectory() as temp:
            prior = self.fixtures(Path(temp)); calls = [0]
            target = Path(prior['inputs']['archives'][0]['path'])
            def mutate():
                calls[0] += 1
                if calls[0] == 3:
                    with target.open('ab') as file: file.write(b'changed-owned-synthetic-fixture')
            with self.assertRaisesRegex(comparison.FormatError, 'changed during inspection'):
                comparison.compare_retained(prior, mutate)

    def test_budget_failure_retains_only_completed_synthetic_rows(self):
        with tempfile.TemporaryDirectory() as temp:
            prior = self.fixtures(Path(temp)); calls = [0]; rows = []
            def stop():
                calls[0] += 1
                if calls[0] == 3:
                    raise comparison.FormatError('controlled budget expiry')
            with self.assertRaisesRegex(comparison.FormatError, 'budget expiry'):
                comparison.compare_retained(prior, stop, rows)
            self.assertEqual(len(rows), 1)


if __name__ == '__main__':
    unittest.main()
