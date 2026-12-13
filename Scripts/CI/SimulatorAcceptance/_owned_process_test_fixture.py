"""Private synthetic process boundary fixture; it never creates or signals a process."""
import contextlib
import signal
import subprocess
from unittest import mock

import execution


# Explicitly synthetic complete five-column ps output. UID -2 is valid on Darwin.
# No row belongs to the modeled owned PGID; this is not a native observation.
SIGNED_UID_PROCESS_TABLE = """1 0 1 0 Ss
20 1 20 -2 S
31 1 31 501 S
44 1 44 501 Z
55 1 55 0 S
"""


class OwnedGroupModel:
    """Only Python state. Every OS process/signal entry used by the candidate is replaced."""
    def __init__(self, *, timeout=False, interrupted=False, denied=False, table=None):
        self.pid = 24059
        self.present = True
        self.clock = 0.0
        self.signals = []
        self.denied = denied
        self.table = table
        self.timeout = timeout
        self.interrupted = interrupted
        self.communications = 0
        self.process = mock.Mock(pid=self.pid, returncode=None if timeout or interrupted else 0)
        self.process.poll.side_effect = lambda: self.process.returncode
        self.process.wait.side_effect = self.wait
        self.process.communicate.side_effect = self.communicate

    def wait(self, timeout):
        if self.interrupted:
            raise KeyboardInterrupt("controlled interruption")
        if self.timeout:
            raise subprocess.TimeoutExpired(["synthetic-control"], timeout)
        return self.process.returncode

    def communicate(self, timeout):
        self.communications += 1
        if self.interrupted:
            raise KeyboardInterrupt("controlled interruption")
        if self.timeout and self.communications == 1:
            raise subprocess.TimeoutExpired(["synthetic-control"], timeout)
        return "retained diagnostic\n", "retained stderr\n"

    def getpgid(self, pid):
        assert pid == self.pid
        if self.process.returncode is not None:
            raise ProcessLookupError()
        return self.pid

    def killpg(self, group, sig):
        assert group == self.pid, "No signal authority outside the owned group"
        if sig:
            self.signals.append(int(sig))
        if self.denied:
            raise PermissionError("controlled denied observation")
        if not self.present:
            raise ProcessLookupError()
        if sig == signal.SIGKILL:
            self.present = False
            if self.process.returncode is None:
                self.process.returncode = -signal.SIGKILL
        # The modeled surviving descendant deliberately ignores TERM and INT.

    def sleep(self, seconds):
        self.clock += seconds

    @contextlib.contextmanager
    def installed(self):
        with contextlib.ExitStack() as stack:
            stack.enter_context(mock.patch.object(execution.os, "getpgid", side_effect=self.getpgid))
            stack.enter_context(mock.patch.object(execution.os, "killpg", side_effect=self.killpg))
            stack.enter_context(mock.patch.object(execution, "_observe_darwin_group",
                return_value={"state": "UNRESOLVED", "error": "Synthetic unavailable native observer"}))
            stack.enter_context(mock.patch.object(execution.time, "monotonic", side_effect=lambda: self.clock))
            stack.enter_context(mock.patch.object(execution.time, "sleep", side_effect=self.sleep))
            self.popen = stack.enter_context(mock.patch.object(execution.subprocess, "Popen", return_value=self.process))
            if self.table is None:
                self.ps = stack.enter_context(mock.patch.object(execution.subprocess, "run", side_effect=AssertionError("Unexpected live or process-table command")))
            else:
                self.ps = stack.enter_context(mock.patch.object(execution.subprocess, "run",
                    return_value=subprocess.CompletedProcess(["synthetic-retained-ps"], 0, self.table, "")))
            yield self
