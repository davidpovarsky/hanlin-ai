import importlib.util
from pathlib import Path
import tempfile
import unittest
import zipfile
import stat

spec = importlib.util.spec_from_file_location('coexistence', Path(__file__).with_name('run_coexistence.py'))
probe = importlib.util.module_from_spec(spec)
spec.loader.exec_module(probe)


class InputStagingTests(unittest.TestCase):
    def test_qualified_regular_archive_preserves_exact_bytes_and_mode(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            archive = root / 'original.zip'
            with zipfile.ZipFile(archive, 'w') as z:
                item = zipfile.ZipInfo('Original/tool')
                item.external_attr = (stat.S_IFREG | 0o755) << 16
                z.writestr(item, b'original source bytes')
            result = probe.extract_regular_zip(archive, root / 'owned', 'Original')
            self.assertEqual((root / 'owned/Original/tool').read_bytes(), b'original source bytes')
            self.assertEqual((root / 'owned/Original/tool').stat().st_mode & 0o777, 0o755)
            self.assertEqual(result['members'], 1)

    def test_traversal_symlink_and_foreign_root_fail_before_extraction(self):
        for name, mode, expected_root in [('../outside', stat.S_IFREG, None),
                                          ('Original/link', stat.S_IFLNK, 'Original'),
                                          ('Other/file', stat.S_IFREG, 'Original')]:
            with self.subTest(name=name), tempfile.TemporaryDirectory() as directory:
                root = Path(directory)
                with zipfile.ZipFile(root / 'bad.zip', 'w') as z:
                    item = zipfile.ZipInfo(name)
                    item.external_attr = (mode | 0o644) << 16
                    z.writestr(item, b'payload')
                with self.assertRaises(ValueError):
                    probe.extract_regular_zip(root / 'bad.zip', root / 'owned', expected_root)
                self.assertFalse((root / 'owned').exists())

    def test_copy_requires_exact_hash_and_never_overwrites(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            source, destination = root / 'source', root / 'destination'
            source.write_bytes(b'original')
            with self.assertRaises(ValueError):
                probe.checked_copy(source, destination, '0' * 64, 100)
            self.assertFalse(destination.exists())
            probe.checked_copy(source, destination, probe.sha(source), 100)
            with self.assertRaises(FileExistsError):
                probe.checked_copy(source, destination, probe.sha(source), 100)
            self.assertEqual(destination.read_bytes(), source.read_bytes())

    def test_copy_refuses_symlink_and_oversized_original(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            source = root / 'source'
            source.write_bytes(b'original')
            alias = root / 'alias'
            alias.symlink_to(source)
            with self.assertRaises(ValueError):
                probe.checked_copy(alias, root / 'copy', probe.sha(source), 100)
            with self.assertRaises(ValueError):
                probe.checked_copy(source, root / 'copy', probe.sha(source), 2)
            self.assertFalse((root / 'copy').exists())


if __name__ == '__main__':
    unittest.main()
