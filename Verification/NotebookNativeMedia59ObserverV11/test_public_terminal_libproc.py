"""Fail-closed tests for the public terminal adapter; no native acceptance claim."""
import ctypes as C
import errno
from types import SimpleNamespace
import unittest
from unittest.mock import MagicMock, patch

import owned_rss_observer as observer


class TerminalAdapterTests(unittest.TestCase):
    def make_api(self, cls=observer.PublicTerminalLibproc):
        lib, libc = MagicMock(), MagicMock()
        with patch("ctypes.CDLL", side_effect=[lib, libc]), \
                patch.object(observer.sys, "platform", "darwin"), \
                patch.object(observer.os, "uname", return_value=SimpleNamespace(machine="arm64")):
            api = cls()
        fixture = dict(pid=2810, ppid=2809, pgid=2809, status=5,
                       startsec=100, startusec=123456)
        reads = []
        overrides = {}
        kernel_count = [0]

        def kernel(mib, count, pointer, size_pointer, new_pointer, new_length):
            reads.append(("sysctl", tuple(mib[:count]), C.cast(size_pointer, C.POINTER(C.c_size_t)).contents.value))
            self.assertIsNone(new_pointer)
            self.assertEqual(new_length, 0)
            kernel_count[0] += 1
            actual = dict(fixture)
            if kernel_count[0] > 1:
                actual.update(overrides.get("second", {}))
            raw = bytearray(648)
            # Independently qualified actual SDK offsetof/sizeof values.
            for key, offset, size, signed in [("pid",40,4,True),("ppid",560,4,True),
                                            ("pgid",564,4,True),("status",36,1,False),
                                            ("startsec",0,8,True),("startusec",8,4,True)]:
                raw[offset:offset+size] = actual[key].to_bytes(size,"little",signed=signed)
            C.memmove(pointer, bytes(raw), len(raw))
            C.cast(size_pointer, C.POINTER(C.c_size_t)).contents.value = overrides.get("kernel_size",648)
            C.set_errno(overrides.get("kernel_errno",0))
            return overrides.get("kernel_result",0)

        def read(pid, flavor, arg, pointer, size):
            reads.append((pid, flavor, arg, size))
            C.set_errno(0)
            if flavor == 4 and arg == 0:
                C.set_errno(overrides.get("task_errno", errno.ESRCH))
                return overrides.get("task_size", 0)
            if flavor == 13 and arg == 0:
                C.set_errno(overrides.get("short_errno", errno.ESRCH))
                return overrides.get("short_size", 0)
            raise AssertionError("unexpected public metadata call")

        lib.proc_pidinfo.side_effect = read
        libc.sysctl.side_effect = kernel
        return api, fixture, reads, overrides

    def test_two_fresh_terminal_reads_surround_original_live_esrch(self):
        api, fixture, reads, overrides = self.make_api()
        with patch("owned_rss_observer.command", side_effect=AssertionError("no child process")):
            row = observer.verify_old_zombie_census_pid(api, 2810, {5000}, 103)
        self.assertEqual(reads, [("sysctl", (1,14,1,2810),648), (2810, 4, 0, 96),
                                 (2810, 13, 0, 64), ("sysctl", (1,14,1,2810),648),
                                 (2810, 4, 0, 96)])
        self.assertEqual(row, dict(pid=2810, ppid=2809, pgid=2809, state="Z",
                                  rssBytes=0, birthEpoch=100.123456,
                                  birthIdentity="100:123456",
                                  terminalEvidence="public-KERN_PROC_PID-SZOMB-and-TASKINFO-zero-ESRCH"))

    def test_live_task_is_refused_even_if_its_resident_field_would_be_zero(self):
        api, fixture, reads, overrides = self.make_api()
        overrides.update(task_size=96, task_errno=0)
        with self.assertRaisesRegex(observer.MetadataTransition, "readable live task"):
            api.terminal_census_metadata(2810, 103)

    def test_incomplete_and_denied_reads_never_fall_back_to_ps_or_zero_usage(self):
        for changes in [dict(kernel_result=-1, kernel_errno=errno.EPERM),
                        dict(kernel_size=647), dict(kernel_size=649),
                        dict(kernel_result=-1, kernel_errno=0),
                        dict(task_size=0, task_errno=errno.EPERM),
                        dict(task_size=95), dict(task_size=0, task_errno=0)]:
            with self.subTest(changes=changes):
                api, fixture, reads, overrides = self.make_api()
                overrides.update(changes)
                with patch("owned_rss_observer.command", side_effect=AssertionError("no fallback")):
                    with self.assertRaises(observer.ObservationError):
                        api.terminal_census_metadata(2810, 103)

    def test_disappearance_is_a_transition_and_does_not_create_terminal_metadata(self):
        api, fixture, reads, overrides = self.make_api()
        for values in [dict(kernel_result=-1,kernel_errno=errno.ESRCH),dict(kernel_size=0)]:
            with self.subTest(values=values):
                api, fixture, reads, overrides = self.make_api()
                overrides.update(values)
                with self.assertRaisesRegex(observer.MetadataTransition, "disappeared"):
                    api.terminal_census_metadata(2810, 103)
                self.assertEqual(reads, [("sysctl", (1,14,1,2810),648)])

    def test_wrong_live_or_recent_identity_is_rejected_before_task_read(self):
        for changes, minimum in [(dict(pid=2811), 103), (dict(ppid=0), 103),
                                 (dict(pgid=0), 103), (dict(status=2), 103),
                                 (dict(startsec=0), 103), (dict(startusec=1000000), 103),
                                 ({}, 101.123456), ({}, 100.9)]:
            with self.subTest(changes=changes, minimum=minimum):
                api, fixture, reads, overrides = self.make_api()
                fixture.update(changes)
                with self.assertRaises(observer.ObservationError):
                    api.terminal_census_metadata(2810, minimum)
                self.assertEqual(len(reads), 1)

    def test_microsecond_reuse_or_parent_group_change_is_rejected(self):
        for change in [dict(startusec=123457), dict(ppid=2808), dict(pgid=2808)]:
            with self.subTest(change=change):
                api, fixture, reads, overrides = self.make_api()
                overrides["second"] = change
                with self.assertRaisesRegex(observer.MetadataTransition, "identity changed"):
                    observer.verify_old_zombie_census_pid(api, 2810, {5000}, 103)

    def test_real_traced_adapter_uses_public_terminal_path_without_scalar_child(self):
        api, fixture, reads, overrides = self.make_api(observer.TracedPublicLibproc)
        with patch("owned_rss_observer.emit_api_trace") as trace:
            with patch("owned_rss_observer.command", side_effect=AssertionError("no ps")):
                api.terminal_census_metadata(2810, 103)
        self.assertEqual([call.args for call in trace.call_args_list],
                         [("terminal_sysctl", "begin"), ("terminal_sysctl", "end")])
        self.assertEqual([call.kwargs for call in trace.call_args_list],
                         [dict(pid=2810), dict(pid=2810)])

    def test_unqualified_architecture_and_buffer_size_fail_closed(self):
        for system, machine in [("linux","arm64"),("darwin","x86_64")]:
            with self.subTest(system=system,machine=machine):
                with patch("ctypes.CDLL",side_effect=[MagicMock(),MagicMock()]), \
                        patch.object(observer.sys,"platform",system), \
                        patch.object(observer.os,"uname",return_value=SimpleNamespace(machine=machine)):
                    with self.assertRaisesRegex(observer.ObservationError,"qualified only"):
                        observer.PublicTerminalLibproc()
        for count in [0,647,649]:
            with self.subTest(count=count),self.assertRaises(observer.ObservationError):
                observer.parse_public_terminal_kinfo(bytes(count),2810,103)


if __name__ == "__main__":
    unittest.main(verbosity=2)
