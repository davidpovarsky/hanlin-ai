"""One focused owned-output control; no subprocess, Git, Xcode or simulator."""
from pathlib import Path
import contextlib
import hashlib
import json
import os
import stat
import sys
import tempfile
import types
import unittest
from unittest import mock

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / 'Scripts/ProductSplit'))
import paired_descriptor_products as subject


@contextlib.contextmanager
def owned_directory(per_child_link_count=0):
    with tempfile.TemporaryDirectory(prefix='descriptor-owned-output-') as temporary:
        base = Path(temporary)
        output = base / 'owned'
        output.mkdir(mode=0o750)
        native = output.lstat()
        real_identity = subject.stable_identity

        def profiled_identity(value):
            result = real_identity(value)
            if (value.st_dev, value.st_ino) == (native.st_dev, native.st_ino):
                # This is an explicitly modeled filesystem field, not an APFS
                # observation or a claim about the failed hosted directory.
                result[5] += per_child_link_count * len(list(output.iterdir()))
            return result

        with mock.patch.object(subject, 'stable_identity', side_effect=profiled_identity):
            route = subject.Routes.__new__(subject.Routes)
            route.output = output
            route.output_identity = subject.stable_identity(output.lstat())
            route.output_children = {}
            route.records = {}
            route.written = 0
            route.blocked = False
            route.limits = dict(subject.LIMITS)
            route.phase_deadline = None
            route.clock = types.SimpleNamespace(remaining=lambda: 1200)
            yield route, base


class OutputDirectoryControl(unittest.TestCase):
    def test_owned_write_progression_and_foreign_directory_rejection(self):
        for link_profile in (0, 1):
            with self.subTest(positiveLinkProfile=link_profile), owned_directory(link_profile) as (route, _):
                first = route.write('before-build.json.gz', {'stage': 'before'})
                second = route.write('after-miniapps-build.json.gz', {'stage': 'after'})
                facts = []
                for name, record in route.records.items():
                    sidecar = Path(record['directoryTransition']['path'])
                    raw = sidecar.read_bytes()
                    self.assertEqual(hashlib.sha256(raw).hexdigest(), record['directoryTransition']['sha256'])
                    fact = json.loads(raw)
                    self.assertEqual(fact['addedChildren'], [name, name + '.directory-transition.json'])
                    self.assertEqual(fact['beforeIdentity'][:5], fact['afterIdentity'][:5])
                    self.assertEqual(fact['observedLinkCountDelta'], 2 * link_profile)
                    self.assertEqual(fact['output']['sha256'], record['sha256'])
                    facts.append(fact)
                self.assertEqual(facts[0]['afterIdentity'], facts[1]['beforeIdentity'])
                self.assertEqual(facts[-1]['afterIdentity'], route.output_identity)
                self.assertEqual(route.output_identity, subject.stable_identity(route.output.lstat()))
                self.assertEqual(set(route.output_children), set(p.name for p in route.output.iterdir()))
                self.assertEqual(len(route.output_children), 4)
                self.assertFalse(route.blocked)

        for change in ('foreign', 'replaced', 'symlink', 'mode', 'child_bytes', 'directory_clock'):
            with self.subTest(reject=change), owned_directory() as (route, base):
                route.write('first.json', {'stage': 1})
                baseline = list(route.output_identity)
                if change == 'foreign':
                    (route.output / 'foreign').write_bytes(b'not owned')
                elif change in ('replaced', 'symlink'):
                    displaced = base / 'displaced'
                    route.output.rename(displaced)
                    if change == 'replaced':
                        route.output.mkdir(mode=0o750)
                    else:
                        route.output.symlink_to(displaced, target_is_directory=True)
                elif change == 'mode':
                    route.output.chmod(0o700)
                elif change == 'child_bytes':
                    (route.output / 'first.json').write_bytes(b'foreign replacement bytes')
                else:
                    st = route.output.lstat()
                    os.utime(route.output, ns=(st.st_atime_ns, st.st_mtime_ns + 1000000000))
                with self.assertRaises((RuntimeError, OSError)):
                    route.write('second.json', {'stage': 2})
                self.assertEqual(route.output_identity, baseline)
                self.assertFalse((route.output / 'second.json').exists())

        for field in (3, 4, 5):
            with self.subTest(unexplainedNativeField=field), owned_directory() as (route, _):
                route.write('first.json', {'stage': 1})
                baseline = list(route.output_identity)
                native_key = tuple(baseline[:2])
                previous = subject.stable_identity

                def changed(value):
                    result = previous(value)
                    if tuple(result[:2]) == native_key:
                        result[field] += 1
                    return result

                with mock.patch.object(subject, 'stable_identity', side_effect=changed):
                    with self.assertRaisesRegex(RuntimeError, 'owned evidence directory changed'):
                        route.write('second.json', {'stage': 2})
                self.assertEqual(route.output_identity, baseline)
                self.assertFalse((route.output / 'second.json').exists())

        with self.subTest(foreignDuringOwnedCreate=True), owned_directory() as (route, _):
            route.write('first.json', {'stage': 1})
            baseline = list(route.output_identity)
            original_open = os.open

            def injected_open(path, flags, mode=0o777, *, dir_fd=None):
                fd = original_open(path, flags, mode, dir_fd=dir_fd)
                if path == 'second.json' and flags & os.O_CREAT:
                    other = original_open('foreign', os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o600, dir_fd=dir_fd)
                    os.close(other)
                return fd

            with mock.patch.object(subject.os, 'open', side_effect=injected_open):
                with self.assertRaisesRegex(RuntimeError, 'foreign evidence child'):
                    route.write('second.json', {'stage': 2})
            self.assertTrue(route.blocked)
            self.assertEqual(route.output_identity, baseline)
            self.assertTrue((route.output / 'second.json').exists())
            self.assertNotIn('second.json', route.records)
            self.assertFalse((route.output / 'second.json.directory-transition.json').exists())


if __name__ == '__main__':
    unittest.main(verbosity=2)
