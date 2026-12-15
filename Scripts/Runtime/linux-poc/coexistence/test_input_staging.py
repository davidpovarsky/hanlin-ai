import importlib.util
from pathlib import Path
import tempfile
import unittest
from unittest import mock
import zipfile
import stat

spec = importlib.util.spec_from_file_location('coexistence', Path(__file__).with_name('run_coexistence.py'))
probe = importlib.util.module_from_spec(spec)
spec.loader.exec_module(probe)


class InputStagingTests(unittest.TestCase):
    def test_prepare_refusal_does_not_write_to_an_existing_workspace(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            argv = ["probe", "--phase", "prepare", "--workspace", directory]
            for option in ("repository", "conversation", "node-archive", "host-archive",
                           "rootfs", "swipterm-archives"):
                argv.extend(["--" + option, "fixture"])
            with mock.patch("sys.argv", argv), self.assertRaises(FileExistsError):
                probe.main()
            self.assertEqual(list(root.iterdir()), [])

    def test_failure_after_creation_retains_a_local_receipt(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory) / "new"
            argv = ["probe", "--phase", "prepare", "--workspace", str(root)]
            for option in ("repository", "conversation", "node-archive", "host-archive",
                           "rootfs", "swipterm-archives"):
                argv.extend(["--" + option, "fixture"])
            with mock.patch("sys.argv", argv), mock.patch.object(
                    probe.shutil, "disk_usage", side_effect=OSError("disk unavailable")
            ), self.assertRaises(OSError):
                probe.main()
            self.assertTrue((root / "receipts/prepare-failure.json").is_file())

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

    def test_source_growth_during_preflight_hash_has_a_bounded_read(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            source, target = root / 'source', root / 'copy'
            source.write_bytes(b'original')
            expected = probe.sha(source)
            maximum = source.stat().st_size
            original_open = Path.open
            observed = {'read': 0}

            class GrowingReader:
                def __enter__(self):
                    with original_open(source, 'ab') as output:
                        output.write(b'x' * 64)
                    self.stream = original_open(source, 'rb')
                    return self

                def read(self, count):
                    data = self.stream.read(count)
                    observed['read'] += len(data)
                    return data

                def __exit__(self, *args):
                    self.stream.close()

            def opened(path, mode='r', *args, **kwargs):
                if path == source and mode == 'rb':
                    return GrowingReader()
                return original_open(path, mode, *args, **kwargs)

            with mock.patch.object(Path, 'open', opened):
                with self.assertRaises(ValueError):
                    probe.checked_copy(source, target, expected, maximum)
            self.assertLessEqual(observed['read'], maximum + 1)
            self.assertFalse(target.exists())

    def test_source_growth_after_hash_never_writes_past_the_copy_budget(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            source, target = root / 'source', root / 'copy'
            source.write_bytes(b'original')
            expected = probe.sha(source)
            maximum = source.stat().st_size
            original_open = Path.open
            observed = {'sourceOpens': 0, 'written': 0}

            class ObservedWriter:
                def __enter__(self):
                    self.stream = original_open(target, 'xb')
                    return self

                def write(self, data):
                    observed['written'] += len(data)
                    return self.stream.write(data)

                def __exit__(self, *args):
                    self.stream.close()

            def opened(path, mode='r', *args, **kwargs):
                if path == source and mode == 'rb':
                    observed['sourceOpens'] += 1
                    if observed['sourceOpens'] == 2:
                        with original_open(source, 'ab') as output:
                            output.write(b'x' * 64)
                if path == target and mode == 'xb':
                    return ObservedWriter()
                return original_open(path, mode, *args, **kwargs)

            with mock.patch.object(Path, 'open', opened):
                with self.assertRaises(ValueError):
                    probe.checked_copy(source, target, expected, maximum)
            self.assertLessEqual(observed['written'], maximum)
            self.assertFalse(target.exists())

    def test_interrupted_copy_removes_only_its_created_target(self):
        for failure in (OSError, KeyboardInterrupt):
            with self.subTest(failure=failure.__name__), tempfile.TemporaryDirectory() as directory:
                root = Path(directory)
                source, target = root / 'source', root / 'copy'
                source.write_bytes(b'original')
                expected = probe.sha(source)
                original_open = Path.open

                class InterruptedWriter:
                    def __enter__(self):
                        self.stream = original_open(target, 'xb')
                        return self

                    def write(self, data):
                        self.stream.write(data[:2])
                        raise failure('controlled copy interruption')

                    def __exit__(self, *args):
                        self.stream.close()

                def opened(path, mode='r', *args, **kwargs):
                    if path == target and mode == 'xb':
                        return InterruptedWriter()
                    return original_open(path, mode, *args, **kwargs)

                with mock.patch.object(Path, 'open', opened):
                    with self.assertRaises(failure):
                        probe.checked_copy(source, target, expected, 100)
                self.assertFalse(target.exists())
                self.assertEqual(source.read_bytes(), b'original')

    def test_source_identity_change_after_copy_removes_the_rejected_target(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            source, target = root / 'source', root / 'copy'
            source.write_bytes(b'original')
            expected = probe.sha(source)
            original_open = Path.open

            class ChangingWriter:
                def __enter__(self):
                    self.stream = original_open(target, 'xb')
                    return self

                def write(self, data):
                    return self.stream.write(data)

                def __exit__(self, *args):
                    self.stream.close()
                    with original_open(source, 'wb') as output:
                        output.write(b'changed!')

            def opened(path, mode='r', *args, **kwargs):
                if path == target and mode == 'xb':
                    return ChangingWriter()
                return original_open(path, mode, *args, **kwargs)

            with mock.patch.object(Path, 'open', opened):
                with self.assertRaises(ValueError):
                    probe.checked_copy(source, target, expected, 100)
            self.assertFalse(target.exists())
            self.assertEqual(source.read_bytes(), b'changed!')


if __name__ == '__main__':
    unittest.main()
