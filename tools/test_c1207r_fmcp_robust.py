#!/usr/bin/env python3
"""Self-test for the MCP server's robustness fixes of 2026-12-07 (campaign
1207r, the hunter's robthreads findings T1, T2 and T4; `tools/shandalar_mcp.py`
and the MCP contract in AGENTS.md).

No Godot and no network: the fake door of `test_shandalar_mcp.py`, a
scratch folder. Run from the repo root:
    python3 -m unittest discover -s tools -p 'test_c1207r_fmcp_*.py'

WHAT THIS HOLDS:

  * AN ID PAST A DOUBLE IS NO ID (T1): a request whose id reads as
    infinity (`1e400`) or `NaN` is `-32600` `Invalid Request` with
    `id: null` — a `ping`, a call, a batch member alike — and every line
    the server writes is strict JSON (no `Infinity`, no `NaN`); such an
    id is never counted as queued nor cancelled.
  * A CLIENT WHOSE END IS CLOSED IS GONE, ON EVERY SYSTEM (T2): an answer,
    a progress note or a ping's answer that cannot be written (a broken
    pipe; Windows' EINVAL) cancels the call in flight and drops every
    call queued, and nothing read after it is run — where `client_gone`
    cannot ask (Windows) as where it can. Another write error is still
    the caller's to report. Every `timeout` has a maximum, a day.
  * THE QUEUE HAS A SIZE (T4): past `MAX_BACKLOG` messages or
    `MAX_BACKLOG_BYTES` of lines waiting behind the call in flight, a new
    request is answered at once with `-32000` and its id (a batch's ids in
    one array, a ping among them answered as ever); a lone ping and a
    cancel still act; once the queue drains, requests are queued again.
  * THE CONTRACT SAYS IT: AGENTS.md names the day, the busy answer and the
    broken pipe.
"""

import contextlib
import errno
import io
import json
import os
import re
import sys
import threading
import time
import unittest
from pathlib import Path
from unittest import mock

sys.path.insert(0, str(Path(__file__).resolve().parent))
import shandalar_mcp as mcp  # noqa: E402
from test_shandalar_mcp import ROOT  # noqa: E402
from test_mcp_review_2026_12_05 import Home  # noqa: E402

POSIX = os.name == "posix"


def strict(line: str):
    """A line read as strict JSON: `Infinity`, `-Infinity` and `NaN` refused."""
    def refuse(constant):
        raise ValueError(f"not JSON: {constant}")
    return json.loads(line, parse_constant=refuse)


def serve_strict(server: mcp.Server, *lines: bytes) -> list:
    """`serve` over the given input bytes; the answers, each read as strict JSON."""
    raw = io.BytesIO()
    sink = io.TextIOWrapper(raw, encoding="utf-8", write_through=True)
    server.serve(io.BytesIO(b"".join(lines)), sink)
    return [strict(line) for line in raw.getvalue().decode().splitlines() if line.strip()]


def dead_sink():
    """A real pipe whose reading end is closed: the client is gone."""
    read_end, write_end = os.pipe()
    os.close(read_end)
    return os.fdopen(write_end, "w", encoding="utf-8")


def close_quietly(stream) -> None:
    """Close a stream whose reader is gone: its last flush fails."""
    try:
        stream.close()
    except OSError:
        pass


def call_line(ident, name: str, arguments: dict, meta: dict | None = None) -> bytes:
    params: dict = {"name": name, "arguments": arguments}
    if meta:
        params["_meta"] = meta
    return json.dumps({"jsonrpc": "2.0", "id": ident, "method": "tools/call", "params": params}).encode() + b"\n"


def line(message) -> bytes:
    return json.dumps(message).encode() + b"\n"


class Wire:
    """A server serving on a pipe, its answers collected as they come."""

    def __init__(self, server: mcp.Server):
        self.server = server
        read_end, self.write_end = os.pipe()
        out_r, out_w = os.pipe()
        self.source = os.fdopen(read_end, "rb")
        self.sink = os.fdopen(out_w, "w", encoding="utf-8", buffering=1)
        self.answers: list = []
        self.cond = threading.Condition()
        self.runner = threading.Thread(target=server.serve, args=(self.source, self.sink), daemon=True)
        self.runner.start()
        self.pump = threading.Thread(target=self._pump, args=(out_r,), daemon=True)
        self.pump.start()
        self.closed = False

    def _pump(self, out_r: int) -> None:
        with os.fdopen(out_r, "r", encoding="utf-8") as stream:
            for text in stream:
                with self.cond:
                    self.answers.append(strict(text))
                    self.cond.notify_all()

    def send(self, data: bytes) -> None:
        os.write(self.write_end, data)

    def _found(self, ident):
        for answer in self.answers:
            rows = answer if isinstance(answer, list) else [answer]
            for row in rows:
                if isinstance(row, dict) and "id" in row and row.get("id") == ident:
                    return row
        return None

    def wait_id(self, ident, timeout: float = 30):
        deadline = time.monotonic() + timeout
        with self.cond:
            while True:
                found = self._found(ident)
                if found is not None:
                    return found
                left = deadline - time.monotonic()
                if left <= 0:
                    return None
                self.cond.wait(left)

    def wait_batch(self, timeout: float = 30) -> list | None:
        deadline = time.monotonic() + timeout
        with self.cond:
            while True:
                for answer in self.answers:
                    if isinstance(answer, list):
                        return answer
                left = deadline - time.monotonic()
                if left <= 0:
                    return None
                self.cond.wait(left)

    def close(self) -> None:
        if self.closed:
            return
        self.closed = True
        os.close(self.write_end)
        self.runner.join(30)
        self.sink.close()
        self.source.close()


class Case(Home):
    SLOW = {"deck_a": "a.deck", "deck_b": "b.deck", "out": "ws/slow", "extra_args": ["--sleep", "60"]}

    def server(self) -> mcp.Server:
        server = mcp.Server(self.door, self.workspace)
        self.addCleanup(server.shutdown)
        return server

    def lab_calls(self) -> int:
        log = self.home / "calls.log"
        rows = [json.loads(text) for text in log.read_text().splitlines()] if log.is_file() else []
        return sum(1 for row in rows if row[:1] == ["lab"])

    def wait_child(self) -> int:
        pid_file = self.home / "sleeping.pid"
        deadline = time.time() + 20
        while not pid_file.is_file() and time.time() < deadline:
            time.sleep(0.05)
        self.assertTrue(pid_file.is_file(), "the slow door never started")
        return int(pid_file.read_text())


# --- T1: an id past a double ----------------------------------------------------

class NonFiniteIdTest(Case):
    def test_a_non_finite_id_is_an_invalid_request_answered_as_json(self):
        answers = serve_strict(self.server(),
                               b'{"jsonrpc":"2.0","id":1e400,"method":"ping"}\n',
                               b'{"jsonrpc":"2.0","id":NaN,"method":"ping"}\n',
                               b'{"jsonrpc":"2.0","id":-1e400,"method":"tools/list"}\n',
                               b'{"jsonrpc":"2.0","id":Infinity,"method":"tools/call","params":{"name":"status"}}\n',
                               b'[{"jsonrpc":"2.0","id":1e400,"method":"ping"},{"jsonrpc":"2.0","id":8,"method":"ping"}]\n',
                               b'{"jsonrpc":"2.0","method":"notifications/cancelled","params":{"requestId":1e400}}\n',
                               b'{"jsonrpc":"2.0","id":7,"method":"ping"}\n')
        singles = [a for a in answers if isinstance(a, dict)]
        batches = [a for a in answers if isinstance(a, list)]
        self.assertEqual(len(singles), 5, answers)
        refused = [a for a in singles if a.get("id") is None]
        self.assertEqual(len(refused), 4, answers)
        for answer in refused:
            self.assertEqual(answer["error"]["code"], -32600, answer)
            self.assertEqual(answer["error"]["message"], "Invalid Request")
        self.assertIn({"jsonrpc": "2.0", "id": 7, "result": {}}, singles)
        self.assertEqual(len(batches), 1, answers)
        self.assertEqual(batches[0][0]["id"], None)
        self.assertEqual(batches[0][0]["error"]["code"], -32600)
        self.assertEqual(batches[0][1], {"jsonrpc": "2.0", "id": 8, "result": {}})

    def test_a_non_finite_id_is_never_counted_nor_cancelled(self):
        for value in (float("inf"), float("-inf"), float("nan")):
            self.assertIsNone(mcp.request_key(value), value)
        self.assertEqual(mcp.request_key(1.0), mcp.request_key(1))
        server = self.server()
        server.work = mcp.queue.Queue()
        server._enqueue(server.work, {"jsonrpc": "2.0", "id": float("inf"), "method": "tools/list"})
        self.assertEqual(server.queued, {})

    def test_an_unwritable_answer_for_such_an_id_is_json(self):
        server = self.server()
        raw = io.BytesIO()
        sink = io.TextIOWrapper(raw, encoding="utf-8", write_through=True)
        with contextlib.redirect_stderr(io.StringIO()):
            server._unanswerable(sink, {"jsonrpc": "2.0", "id": float("nan"), "method": "tools/list"},
                                 RuntimeError("no"))
        for text in raw.getvalue().decode().splitlines():
            strict(text)


# --- T2: a client whose end is closed ---------------------------------------------

@unittest.skipUnless(POSIX, "a pipe with a closed reading end, as POSIX has it")
class LostClientTest(Case):
    def serve_dead(self, *lines: bytes, windows: bool = True, within: float = 25) -> tuple[float, str]:
        """`serve` into a client that is gone; `windows`: `client_gone`
        answers as on Windows (it cannot ask). The seconds it took, and
        stderr."""
        server = self.server()
        sink = dead_sink()
        self.addCleanup(close_quietly, sink)
        notes = io.StringIO()
        started = time.monotonic()
        patch = mock.patch.object(mcp, "client_gone", lambda _sink: False) if windows else contextlib.nullcontext()
        with patch, contextlib.redirect_stderr(notes):
            runner = threading.Thread(target=server.serve, args=(io.BytesIO(b"".join(lines)), sink), daemon=True)
            runner.start()
            runner.join(within)
        self.assertFalse(runner.is_alive(), "the server never ended")
        self.server_seen = server
        return time.monotonic() - started, notes.getvalue()

    def lab(self, ident, out: str, sleep: float, meta: dict | None = None) -> bytes:
        return call_line(ident, "lab", {"deck_a": "a.deck", "deck_b": "b.deck", "out": out,
                                        "extra_args": ["--sleep", str(sleep)]}, meta)

    def test_queued_calls_are_dropped_when_an_answer_cannot_be_written(self):
        took, notes = self.serve_dead(self.lab(1, "ws/r1", 1), self.lab(2, "ws/r2", 1), self.lab(3, "ws/r3", 1))
        self.assertEqual(self.lab_calls(), 1, "only the call in flight started an engine")
        self.assertLess(took, 2.8, "the queued calls were not run")
        self.assertIn("the client is gone", notes)
        self.assertTrue(self.server_seen.client_lost)

    def test_the_call_in_flight_stops_when_its_progress_cannot_be_written(self):
        took, notes = self.serve_dead(self.lab(1, "ws/r1", 30, {"progressToken": "p"}))
        self.assertLess(took, 15, "the Lab ran on for a client that is gone")
        self.assertIn("the client is gone", notes)
        pid_file = self.home / "sleeping.pid"
        if pid_file.is_file():
            self.assert_gone(int(pid_file.read_text()))

    def test_nothing_read_after_the_client_is_gone_is_run(self):
        ping = b'{"jsonrpc":"2.0","id":1,"method":"ping"}\n'
        _took, notes = self.serve_dead(ping, self.lab(2, "ws/r2", 1))
        self.assertEqual(self.lab_calls(), 0, "no engine started for a client that is gone")
        self.assertIn("the client is gone", notes)

    def test_posix_still_cancels_at_the_end_of_input(self):
        took, _notes = self.serve_dead(self.lab(1, "ws/r1", 1), self.lab(2, "ws/r2", 1), windows=False)
        self.assertLessEqual(self.lab_calls(), 1)
        self.assertLess(took, 2.8)


class WriteErrorTest(Case):
    class Failing:
        def __init__(self, number: int):
            self.number = number

        def write(self, _text):
            raise OSError(self.number, os.strerror(self.number))

        def flush(self):
            pass

    def test_windows_einval_is_a_client_gone(self):
        server = self.server()
        server.work = mcp.queue.Queue()
        server.work.put({"jsonrpc": "2.0", "id": 9, "method": "tools/list"})
        with contextlib.redirect_stderr(io.StringIO()) as notes:
            server.emit(self.Failing(errno.EINVAL), {"jsonrpc": "2.0", "id": 1, "result": {}})
            server.emit(self.Failing(errno.EINVAL), {"jsonrpc": "2.0", "id": 2, "result": {}})
        self.assertTrue(server.client_lost)
        self.assertTrue(server.is_cancelled(), "the call in flight is cancelled")
        self.assertEqual(server.work.qsize(), 0, "the queue is dropped")
        self.assertEqual(notes.getvalue().count("the client is gone"), 1, "said once")

    def test_broken_pipe_is_a_client_gone(self):
        server = self.server()
        with contextlib.redirect_stderr(io.StringIO()):
            server.emit(self.Failing(errno.EPIPE), {"jsonrpc": "2.0", "id": 1, "result": {}})
        self.assertTrue(server.client_lost)

    def test_another_write_error_is_still_raised(self):
        server = self.server()
        with self.assertRaises(OSError):
            server.emit(self.Failing(errno.ENOSPC), {"jsonrpc": "2.0", "id": 1, "result": {}})
        self.assertFalse(server.client_lost)
        self.assertFalse(server.is_cancelled())


class TimeoutBoundTest(Case):
    def test_every_timeout_has_a_day_as_its_maximum(self):
        self.assertEqual(mcp.MAX_TIMEOUT, 86400)
        timed = 0
        for tool in self.server().listing():
            spec = tool["inputSchema"]["properties"].get("timeout")
            if spec is None:
                continue
            timed += 1
            self.assertEqual(spec.get("maximum"), mcp.MAX_TIMEOUT, tool["name"])
            self.assertEqual(spec.get("exclusiveMinimum"), 0, tool["name"])
            self.assertIn("at most 86400 seconds (a day)", spec["description"], tool["name"])
            self.assertEqual(spec["description"].count("at most 86400"), 1, tool["name"])
        self.assertGreaterEqual(timed, 10)

    def test_a_timeout_past_a_day_is_refused_before_any_engine(self):
        server = self.server()
        for name, arguments in (("referee_wait", {"game": "g9", "timeout": 1e300}),
                                ("lab", {"deck_a": "a.deck", "deck_b": "b.deck", "out": "ws/x", "timeout": 86401})):
            with self.assertRaises(mcp.ToolError) as caught:
                server.call(name, arguments)
            self.assertEqual(caught.exception.envelope.get("flag"), "timeout", name)
            self.assertIn("outside its allowed range", caught.exception.envelope["message"])
        self.assertEqual(self.lab_calls(), 0)
        with self.assertRaises(mcp.ToolError) as caught:
            server.call("referee_wait", {"game": "g9", "timeout": 86400})
        self.assertNotEqual(caught.exception.envelope.get("flag"), "timeout", "a day is allowed")


# --- T4: the queue has a size ------------------------------------------------------

@unittest.skipUnless(POSIX, "the fake door's slow Lab")
class BacklogTest(Case):
    def wire(self) -> Wire:
        wire = Wire(self.server())
        self.addCleanup(wire.close)
        return wire

    def busy_lab(self, wire: Wire) -> None:
        wire.send(call_line(0, "lab", self.SLOW))
        self.wait_child()

    def cancel(self, wire: Wire, ident) -> None:
        wire.send(line({"jsonrpc": "2.0", "method": "notifications/cancelled", "params": {"requestId": ident}}))

    def test_past_the_count_a_request_is_answered_busy_at_once(self):
        wire = self.wire()
        with mock.patch.object(mcp, "MAX_BACKLOG", 4):
            self.busy_lab(wire)
            for ident in range(1, 7):
                wire.send(line({"jsonrpc": "2.0", "id": ident, "method": "tools/list"}))
            for ident in (5, 6):
                busy = wire.wait_id(ident, 10)
                self.assertIsNotNone(busy, f"id {ident} was answered at once")
                self.assertEqual(busy["error"]["code"], -32000)
                self.assertEqual(busy["error"]["message"], "Server busy")
                self.assertIn("at most 4 messages", busy["error"]["data"])
                self.assertIn("4 messages are waiting", busy["error"]["data"])
            wire.send(line({"jsonrpc": "2.0", "id": 7, "method": "ping"}))
            self.assertEqual(wire.wait_id(7, 10), {"jsonrpc": "2.0", "id": 7, "result": {}}, "a ping still answers")
            wire.send(line([{"jsonrpc": "2.0", "id": 8, "method": "tools/list"},
                            {"jsonrpc": "2.0", "id": 9, "method": "ping"},
                            {"jsonrpc": "2.0", "method": "notifications/cancelled", "params": {"requestId": 2}}]))
            batch = wire.wait_batch(10)
            self.assertIsNotNone(batch, "the batch was answered at once")
            self.assertEqual(batch[0]["id"], 8)
            self.assertEqual(batch[0]["error"]["code"], -32000)
            self.assertEqual(batch[1], {"jsonrpc": "2.0", "id": 9, "result": {}})
            self.assertEqual(len(batch), 2)
            self.assertIsNone(wire._found(0))
            self.cancel(wire, 0)                     # the Lab stops: the queue is answered
            for ident in (1, 3, 4):
                answer = wire.wait_id(ident)
                self.assertIsNotNone(answer, ident)
                self.assertIn("tools", answer["result"], ident)
            wire.send(line({"jsonrpc": "2.0", "id": 10, "method": "tools/list"}))
            again = wire.wait_id(10)
            self.assertIn("result", again, "queued again once the queue drained")
            wire.close()
        self.assertIsNone(wire._found(2), "the cancel in the refused batch acted")
        self.assertIsNone(wire._found(0), "the cancelled Lab is not answered")
        self.assertEqual((wire.server.backlog_count, wire.server.backlog_bytes), (0, 0))
        self.assertEqual(wire.server.backlog, {})

    def test_past_the_bytes_a_request_is_answered_busy(self):
        wire = self.wire()
        pad = "x" * 40_000
        with mock.patch.object(mcp, "MAX_BACKLOG_BYTES", 100_000):
            self.busy_lab(wire)
            for ident in (1, 2, 3):
                wire.send(line({"jsonrpc": "2.0", "id": ident, "method": "tools/list", "params": {"pad": pad}}))
            busy = wire.wait_id(3, 10)
            self.assertIsNotNone(busy)
            self.assertEqual(busy["error"]["code"], -32000)
            self.assertIn("100000 bytes", busy["error"]["data"])
            self.cancel(wire, 0)
            for ident in (1, 2):
                self.assertIn("result", wire.wait_id(ident), ident)
            wire.close()
        self.assertEqual(wire.server.backlog_count, 0)

    def test_the_default_bound_is_256_messages(self):
        self.assertEqual(mcp.MAX_BACKLOG, 256)
        self.assertEqual(mcp.MAX_BACKLOG_BYTES, 64 * 1024 * 1024)
        wire = self.wire()
        self.busy_lab(wire)
        wire.send(b"".join(line({"jsonrpc": "2.0", "id": i, "method": "no/such"}) for i in range(1, 301)))
        last = wire.wait_id(300, 15)
        self.assertIsNotNone(last)
        self.assertEqual(last["error"]["code"], -32000)
        self.assertIsNone(wire._found(256), "the 256th waits")
        self.assertEqual(wire._found(257)["error"]["code"], -32000)
        self.cancel(wire, 0)
        self.assertEqual(wire.wait_id(256)["error"]["code"], -32601, "the queued ones are answered")
        wire.close()


# --- the contract -------------------------------------------------------------------

class ContractTest(unittest.TestCase):
    def test_agents_md_says_the_bounds(self):
        page = re.sub(r"\s+", " ", (ROOT / "AGENTS.md").read_text(encoding="utf-8"))
        self.assertIn("at most 86400 seconds (a day)", page)
        self.assertIn("`-32000` `Server busy`", page)
        self.assertIn("**256** messages", page)
        self.assertIn("**64 MiB**", page)
        self.assertIn("broken pipe", page)


if __name__ == "__main__":
    unittest.main()
