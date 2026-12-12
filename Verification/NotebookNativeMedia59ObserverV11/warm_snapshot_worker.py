"""One owned process, fresh serial libproc requests, original three-second limit.

Only Python imports persist. Every request invokes the unchanged complete
collector with a new API adapter; no process graph, resource counter, or result
is reused. A timeout destroys and reaps this direct child before it is retryable.
"""

import json
import os
from pathlib import Path
import selectors
import socket
import struct
import subprocess
import sys
import threading
import time

REQUEST_LIMIT = 1024 * 1024
RESPONSE_LIMIT = 16 * 1024 * 1024
REQUEST_SECONDS = 3


class WorkerError(RuntimeError):
    pass


class WorkerDeadline(WorkerError):
    pass


def remaining(deadline):
    value = deadline - time.monotonic()
    if value <= 0:
        raise TimeoutError("original three-second snapshot request expired")
    return value


def receive_exact(connection, count, deadline):
    chunks = []
    while count:
        connection.settimeout(remaining(deadline))
        chunk = connection.recv(count)
        if not chunk:
            raise WorkerError("snapshot socket closed before a complete frame")
        chunks.append(chunk)
        count -= len(chunk)
    return b"".join(chunks)


def receive_frame(connection, limit, deadline):
    size = struct.unpack("!I", receive_exact(connection, 4, deadline))[0]
    if not 0 < size <= limit:
        raise WorkerError("snapshot frame size is outside its explicit bound")
    return json.loads(receive_exact(connection, size, deadline))


def send_frame(connection, value, limit, deadline, send_facts=None):
    encoding = time.monotonic() if send_facts is not None else None
    try:
        payload = json.dumps(value, separators=(",", ":")).encode("utf-8")
    finally:
        if send_facts is not None:
            send_facts["jsonEncodeSeconds"] = time.monotonic() - encoding
    if send_facts is not None:
        send_facts.update(payloadBytes=len(payload), frameBytes=len(payload) + 4,
                          payloadEncoded=True)
    if not 0 < len(payload) <= limit:
        raise WorkerError("snapshot frame size is outside its explicit bound")
    connection.settimeout(remaining(deadline))
    frame = struct.pack("!I", len(payload)) + payload
    if send_facts is not None:
        send_facts["sendAttempted"] = True
    sending = time.monotonic() if send_facts is not None else None
    try:
        connection.sendall(frame)
    finally:
        if send_facts is not None:
            send_facts["socketSendSeconds"] = time.monotonic() - sending
    if send_facts is not None:
        send_facts["sendCompleted"] = True
    remaining(deadline)


class WarmSnapshotWorker:
    def __init__(self, request_seconds=REQUEST_SECONDS):
        if type(request_seconds) is not int or request_seconds not in (3, 5):
            raise WorkerError("snapshot request budget must be explicit 3 or 5 seconds")
        self.request_seconds = request_seconds
        self.owner_pid = os.getpid()
        self.process = None
        self.connection = None
        self.sequence = 0
        self.token = None
        self.guard = threading.Lock()
        self.head = bytearray()
        self.tail = bytearray()
        self.completed = 0
        self.diagnostic_drain_seconds = 0
        self.diagnostic_read_calls = 0
        self.diagnostic_deadline_exits = 0
        self.diagnostic_capture_may_be_incomplete = False
        self.receive_facts = {}
        self.send_facts = {}

    def launch_argv(self, descriptor):
        argv = [sys.executable, str(Path(__file__).resolve()), "--serve",
                str(descriptor), str(self.owner_pid), self.token]
        return argv + ([str(self.request_seconds)] if self.request_seconds != REQUEST_SECONDS else [])

    def start(self):
        if self.process is not None:
            if self.process.poll() is not None:
                raise WorkerError("owned snapshot worker exited unexpectedly")
            return
        parent, child = socket.socketpair()
        self.token = os.urandom(16).hex()
        self.sequence = 0
        try:
            self.process = subprocess.Popen(
                self.launch_argv(child.fileno()), pass_fds=(child.fileno(),),
                stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL,
                stderr=subprocess.PIPE, close_fds=True,
                env=dict(os.environ, LC_ALL="C", LANG="C", TZ="UTC"))
            os.set_blocking(self.process.stderr.fileno(), False)
            self.connection = parent
        except BaseException:
            parent.close()
            if self.process is not None:
                self.close()
            raise
        finally:
            child.close()

    def capture_stderr(self, deadline):
        if self.process is None or self.process.stderr is None:
            return
        started = time.monotonic()
        try:
            # Diagnostics retain their original work bound and share the request's
            # absolute deadline. Missing diagnostics never become a resource sample.
            for _ in range(max(0, 64 - self.diagnostic_read_calls)):
                if time.monotonic() >= deadline:
                    self.diagnostic_deadline_exits += 1
                    self.diagnostic_capture_may_be_incomplete = True
                    break
                try:
                    chunk = os.read(self.process.stderr.fileno(), 4096)
                except BlockingIOError:
                    break
                if not chunk:
                    break
                self.diagnostic_read_calls += 1
                if len(self.head) < 8192:
                    self.head.extend(chunk[:8192 - len(self.head)])
                self.tail.extend(chunk)
                del self.tail[:-262144]
            else:
                self.diagnostic_capture_may_be_incomplete = True
                self.receive_facts["diagnosticReadBudgetExhausted"] = True
        finally:
            self.diagnostic_drain_seconds += time.monotonic() - started

    def receive(self, deadline):
        data = bytearray()
        expected = None
        self.connection.setblocking(False)
        with selectors.DefaultSelector() as selector:
            selector.register(self.connection, selectors.EVENT_READ, "socket")
            if self.diagnostic_read_calls < 64:
                selector.register(self.process.stderr, selectors.EVENT_READ, "stderr")
            while True:
                waiting = time.monotonic()
                events = selector.select(remaining(deadline))
                self.receive_facts["selectorCalls"] += 1
                self.receive_facts["selectorWaitSeconds"] += time.monotonic() - waiting
                if not events:
                    raise TimeoutError("original three-second snapshot request expired")
                # A complete resource frame has priority over optional diagnostics.
                for key, _ in sorted(events, key=lambda event: event[0].data != "socket"):
                    remaining(deadline)
                    if key.data == "stderr":
                        self.capture_stderr(deadline)
                        if self.diagnostic_read_calls >= 64:
                            selector.unregister(self.process.stderr)
                        remaining(deadline)
                        continue
                    try:
                        chunk = self.connection.recv(65536)
                    except BlockingIOError:
                        continue
                    if not chunk:
                        raise WorkerError("owned snapshot worker closed an incomplete response")
                    self.receive_facts["socketReadCalls"] += 1
                    data.extend(chunk)
                    self.receive_facts["responseBytesReceived"] = len(data)
                    if expected is None and len(data) >= 4:
                        expected = struct.unpack("!I", data[:4])[0]
                        if not 0 < expected <= RESPONSE_LIMIT:
                            raise WorkerError("snapshot response exceeds its bound")
                        self.receive_facts["responseExpectedBytes"] = expected
                    if expected is not None and len(data) >= expected + 4:
                        if len(data) != expected + 4:
                            raise WorkerError("unsolicited trailing snapshot response")
                        self.receive_facts["responseFullyReceived"] = True
                        remaining(deadline)
                        decoding = time.monotonic()
                        try:
                            result = json.loads(data[4:])
                        finally:
                            self.receive_facts["jsonDecodeSeconds"] += time.monotonic() - decoding
                        # Full frame/deadline/identity validation must not wait for
                        # optional debug bytes; the exact error tail is in the frame.
                        remaining(deadline)
                        return result

    def request(self, request, *, absolute_deadline=None):
        if os.getpid() != self.owner_pid or not self.guard.acquire(False):
            raise WorkerError("snapshot worker requires its original serial caller")
        started = time.monotonic()
        started_epoch = time.time()
        deadline = started + self.request_seconds
        effective_seconds = self.request_seconds
        deadline_capped = False
        child_pid = None
        stages = []
        stage_name = "prior_drain"
        stage_started = started
        self.diagnostic_drain_seconds = 0
        self.diagnostic_read_calls = 0
        self.diagnostic_deadline_exits = 0
        self.diagnostic_capture_may_be_incomplete = False
        self.send_facts = dict(
            payloadBytes=0, frameBytes=0, jsonEncodeSeconds=0, socketSendSeconds=0,
            payloadEncoded=False, sendAttempted=False, sendCompleted=False)
        self.receive_facts = dict(
            responseBytesReceived=0, responseExpectedBytes=None, socketReadCalls=0,
            selectorCalls=0, selectorWaitSeconds=0, jsonDecodeSeconds=0,
            responseFullyReceived=False, diagnosticReadBudgetExhausted=False)

        def stage(name):
            nonlocal stage_name, stage_started
            now = time.monotonic()
            stages.append(dict(stage=stage_name, startedSeconds=stage_started - started,
                               elapsedSeconds=now - stage_started))
            stage_name, stage_started = name, now

        try:
            if absolute_deadline is not None:
                if (self.request_seconds != 5
                        or type(absolute_deadline) not in (int, float)
                        or not 0 < absolute_deadline < float("inf")):
                    raise WorkerError("absolute retry cap requires a finite operational-five deadline")
                # The caller supplies its existing absolute LIVE deadline. It can
                # only shorten this request, including startup and frame work.
                deadline = min(deadline, absolute_deadline)
                effective_seconds = max(0, deadline - started)
                deadline_capped = True
                remaining(deadline)
            # A previous completed response was sent after all of its trace writes.
            # Its optional residual diagnostics share this request's existing clock.
            if self.process is not None:
                self.capture_stderr(deadline)
            remaining(deadline)
            self.head.clear()
            self.tail.clear()
            stage("worker_start")
            self.start()
            child_pid = self.process.pid
            self.sequence += 1
            sequence = self.sequence
            stage("send")
            send_frame(self.connection,
                       dict(token=self.token, sequence=sequence, request=request),
                       REQUEST_LIMIT, deadline, self.send_facts)
            stage("receive")
            response = self.receive(deadline)
            stage("validate")
            if (not isinstance(response, dict)
                    or set(response) != {"token", "sequence", "pid", "result"}
                    or response["token"] != self.token
                    or type(response["sequence"]) is not int
                    or response["sequence"] != sequence
                    or type(response["pid"]) is not int
                    or response["pid"] != child_pid
                    or not isinstance(response["result"], dict)):
                raise WorkerError("snapshot response identity does not match its fresh request")
            remaining(deadline)
            self.completed += 1
            result = response["result"]
            result["snapshotTransport"] = dict(
                mode="warm-serial", workerPID=child_pid, requestSequence=sequence,
                requestSeconds=time.monotonic() - started,
                deadlineSeconds=effective_seconds, reusedSnapshot=False,
                receiveFacts=dict(self.receive_facts), sendFacts=dict(self.send_facts),
                diagnosticDrainSeconds=self.diagnostic_drain_seconds,
                diagnosticReadCalls=self.diagnostic_read_calls,
                diagnosticCaptureMayBeIncomplete=self.diagnostic_capture_may_be_incomplete)
            if deadline_capped:
                result["snapshotTransport"].update(
                    absoluteDeadlineCap=True, requestProfileSeconds=self.request_seconds)
            return result
        except BaseException as error:
            failed = time.monotonic()
            failure_stage = stage_name
            timed_out = isinstance(error, (TimeoutError, socket.timeout))
            if (timed_out and str(error) == "original three-second snapshot request expired"):
                # Keep the typed cause and default-three text. A shortened
                # caller deadline must not be described as a whole five seconds.
                if deadline_capped:
                    error.args = ("caller-capped snapshot request expired",)
                elif self.request_seconds == 5:
                    error.args = ("operational five-second snapshot request expired",)
            stage("cleanup")
            custody_closed = False
            try:
                # Close the exact owned child before any optional final diagnostics.
                # An expired deadline cannot delay its kill/reap with a pipe drain.
                self.close(deadline)
                custody_closed = True
            except BaseException as closing_error:
                failure = WorkerError("snapshot child custody was not closed: %r" % closing_error)
            else:
                failure = (WorkerDeadline if timed_out else WorkerError)(str(error))
            stage("complete")
            failure.stderr_head = bytes(self.head)
            failure.stderr_tail = bytes(self.tail)
            failure.worker_pid = child_pid
            failure.sequence = self.sequence
            diagnostics = dict(
                schema=1, requestDeadlineSeconds=effective_seconds,
                requestStartedEpoch=started_epoch, requestSequence=self.sequence,
                failureStage=failure_stage,
                failureAfterSeconds=failed - started,
                requestElapsedSeconds=time.monotonic() - started,
                diagnosticDrainSeconds=self.diagnostic_drain_seconds,
                diagnosticReadCalls=self.diagnostic_read_calls,
                diagnosticDeadlineExits=self.diagnostic_deadline_exits,
                diagnosticCaptureMayBeIncomplete=self.diagnostic_capture_may_be_incomplete,
                custody="CLOSED" if custody_closed else "UNCLOSED",
                outcome="DEADLINE" if timed_out else "ERROR",
                stages=stages, receiveFacts=dict(self.receive_facts),
                sendFacts=dict(self.send_facts))
            if deadline_capped:
                diagnostics.update(absoluteDeadlineCap=True,
                                   requestProfileSeconds=self.request_seconds)
            if child_pid is not None:
                diagnostics["workerPID"] = child_pid
            failure.parent_request_diagnostics = diagnostics
            raise failure from error
        finally:
            self.guard.release()

    def close(self, deadline=None):
        if os.getpid() != self.owner_pid:
            raise WorkerError("foreign process cannot close snapshot custody")
        if self.connection is not None:
            self.connection.close()
            self.connection = None
        if self.process is not None:
            # Popen owns this exact direct child and polls before signalling.
            # No process group, discovered PID, simulator, or foreign child is killed.
            if self.process.poll() is None:
                self.process.kill()
            self.process.wait(timeout=1)
            # There is no new diagnostic budget during failure or ordinary close.
            if deadline is not None:
                self.capture_stderr(deadline)
            self.process.stderr.close()
            self.process = None


def original_result(request):
    import owned_rss_observer as observer
    observer.reset_api_trace(wire_interval_seconds=0.05)
    observer._CHILD_STAGE_MEMORY.clear()
    observer._CHILD_STAGE_COUNTS.update(attempted=0, dropped=0)
    observer.emit_child_stage("imports-ready")
    try:
        api = observer.TracedPublicLibproc()
        observer.emit_child_stage("collector-entry")
        value = observer.collect_public_snapshot(request, api=api)
        return dict(state="OK", value=value,
                    apiTraceTransport=observer.api_trace_transport_status(observer._API_TRACE_TRANSPORT))
    except observer.MetadataTransition as error:
        state, message = "RETRY", str(error)
        metadata_failure = observer.public_metadata_failure_from_error(error)
    except BaseException as error:
        state, message = "ABORT", repr(error)
        metadata_failure = observer.public_metadata_failure_from_error(error)
    return dict(state=state, error=message,
                publicMetadataFailure=metadata_failure,
                apiTraceTail=observer.sanitized_api_trace(observer._API_TRACE_TAIL),
                apiTraceTransport=observer.api_trace_transport_status(observer._API_TRACE_TRANSPORT),
                childStages=observer.sanitized_child_stages(observer._CHILD_STAGE_MEMORY),
                childStageTransport=observer.api_trace_transport_status(observer._CHILD_STAGE_COUNTS))


def serve(descriptor, parent_pid, token, compute=original_result, request_seconds=REQUEST_SECONDS):
    if type(request_seconds) is not int or request_seconds not in (3, 5):
        raise WorkerError("snapshot server budget must be explicit 3 or 5 seconds")
    if parent_pid <= 1 or len(token) != 32 or os.getppid() != parent_pid:
        raise WorkerError("snapshot server is not bound to its direct parent")
    sequence = 0
    with socket.socket(fileno=descriptor) as connection:
        while True:
            message = receive_frame(connection, REQUEST_LIMIT, time.monotonic() + 8)
            if (os.getppid() != parent_pid or not isinstance(message, dict)
                    or set(message) != {"token", "sequence", "request"}
                    or message["token"] != token
                    or type(message["sequence"]) is not int
                    or message["sequence"] != sequence + 1
                    or not isinstance(message["request"], dict)):
                raise WorkerError("stale, foreign, or malformed snapshot request")
            sequence += 1
            # The parent starts the explicitly selected clock before dispatch;
            # this local bound cannot extend that stricter outer deadline.
            deadline = time.monotonic() + request_seconds
            result = compute(message["request"])
            send_frame(connection, dict(token=token, sequence=sequence,
                                       pid=os.getpid(), result=result),
                       RESPONSE_LIMIT, deadline)


if __name__ == "__main__":
    if (len(sys.argv) not in (5, 6) or sys.argv[1] != "--serve"
            or (len(sys.argv) == 6 and sys.argv[5] != "5")):
        raise SystemExit("exact owned snapshot server invocation required")
    serve(int(sys.argv[2]), int(sys.argv[3]), sys.argv[4],
          request_seconds=5 if len(sys.argv) == 6 else REQUEST_SECONDS)
