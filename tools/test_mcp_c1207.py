#!/usr/bin/env python3
"""Self-test for the MCP server's fixes of the bug campaign of 2026-12-07
(`tools/shandalar_mcp.py`, its door scripts, AGENTS.md and the play guide).

No Godot and no network: the fake door of `test_shandalar_mcp.py`, and a
fake Godot for the door scripts. Run from the repo root:
    python3 -m unittest discover -s tools -p 'test_*.py'

WHAT THIS HOLDS:

  * THE SERVER'S END STOPS WHAT IT STARTED: SIGHUP (a closed terminal) is
    SIGTERM's twin — the Lab's child is stopped, the server ends with 129;
    a client that died (both pipes closed) has its call cancelled and its
    queued calls dropped instead of answered into nothing; a client that
    closed its input but still reads is answered in full. The signal
    handler only sets a flag — it returns at once even while the reader
    holds the queue's lock — and an idle server ends on SIGTERM, one whose
    input closed ends by itself (the lead's M9).
  * A PIPE GAME IS NOT LEFT FOR EVER: at most four are open at once (the
    fifth is refused, naming the open ones and `referee_stop`), one no call
    touched for the idle time is closed, and a game `referee_stop` ended is
    released and trimmed like a finished one.
  * THE WIRE HAS SIZES: a line past MAX_LINE_BYTES is a -32700 and the next
    line is read; a batch past MAX_BATCH is a -32600; a `tools/call`,
    `resources/read` or `initialize` without an id is dropped, never run.
  * A LOST KEYWORD IS SAID: printed keywords are read off the text's own
    keyword lines; one the permanent no longer has is `loses ...` in the
    compact text and `lost` in the brief.
  * THE ENGINE'S LOG GOES TO THE WORKSPACE: the door's verbs and the games
    carry SHANDALAR_LOG_FILE, and the door scripts hand it to Godot's
    `--log-file` (unset, the line is as it was).
  * THE CONTRACT: AGENTS.md's argument lists name every argument a referee
    tool takes; the instructions and the guide say to end a game with
    `referee_stop`; the guide says what the brackets cover.
"""

import contextlib
import io
import json
import os
import queue
import re
import shutil
import signal
import subprocess
import sys
import tempfile
import threading
import time
import unittest
from pathlib import Path
from unittest import mock

sys.path.insert(0, str(Path(__file__).resolve().parent))
import shandalar_mcp as mcp  # noqa: E402
from test_shandalar_mcp import FAKE_DOOR, ROOT, SERVER  # noqa: E402
from test_mcp_review_2026_12_05 import Home, card, decision, line_of  # noqa: E402

POSIX = os.name == "posix"


def lines_of(raw: io.BytesIO) -> list:
    return [json.loads(line) for line in raw.getvalue().decode().splitlines() if line.strip()]


def serve_lines(server: mcp.Server, *lines: bytes) -> list:
    """`serve` over the given input bytes; the answers, in order."""
    raw = io.BytesIO()
    sink = io.TextIOWrapper(raw, encoding="utf-8", write_through=True)
    server.serve(io.BytesIO(b"".join(lines)), sink)
    return lines_of(raw)


def ping(ident, pad: int = 0) -> bytes:
    message = {"jsonrpc": "2.0", "id": ident, "method": "ping"}
    if pad:
        message["params"] = {"pad": "x" * pad}
    return json.dumps(message, separators=(",", ":")).encode()


# --- the server's end ----------------------------------------------------------

@unittest.skipUnless(POSIX, "signals and pipes as POSIX has them")
class LifetimeTest(Home):
    def raw_server(self) -> subprocess.Popen:
        """A server on pipes of the test's own (no reader thread), past
        `initialize`."""
        proc = subprocess.Popen([sys.executable, str(SERVER), "--door", str(self.door), "--workspace",
                                 str(self.workspace)], stdin=subprocess.PIPE, stdout=subprocess.PIPE,
                                stderr=subprocess.PIPE, text=True, bufsize=1, encoding="utf-8", cwd=str(ROOT))
        self.addCleanup(self._reap, proc)
        proc.stdin.write(json.dumps({"jsonrpc": "2.0", "id": 1, "method": "initialize", "params": {}}) + "\n")
        proc.stdin.flush()
        self.assertIn('"id": 1', proc.stdout.readline())
        return proc

    @staticmethod
    def _reap(proc: subprocess.Popen) -> None:
        if proc.poll() is None:
            proc.kill()
        proc.wait()
        for pipe in (proc.stdin, proc.stdout, proc.stderr):
            try:
                pipe.close()
            except (OSError, ValueError):
                pass

    def send(self, proc: subprocess.Popen, ident, name: str, arguments: dict) -> None:
        proc.stdin.write(json.dumps({"jsonrpc": "2.0", "id": ident, "method": "tools/call",
                                     "params": {"name": name, "arguments": arguments}}) + "\n")
        proc.stdin.flush()

    def wait_for_child(self) -> int:
        pid_file = self.home / "sleeping.pid"
        deadline = time.time() + 20
        while not pid_file.is_file() and time.time() < deadline:
            time.sleep(0.05)
        self.assertTrue(pid_file.is_file(), "the slow door never started")
        return int(pid_file.read_text())

    def lab_calls(self) -> int:
        log = self.home / "calls.log"
        rows = [json.loads(line) for line in log.read_text().splitlines()] if log.is_file() else []
        return sum(1 for row in rows if row[:1] == ["lab"])

    def test_sighup_stops_the_lab_child_and_ends_the_server(self):
        client = self.client()
        _ident, child = self.slow_lab(client)
        client.proc.send_signal(signal.SIGHUP)        # the terminal closed
        self.assertEqual(client.proc.wait(timeout=20), 128 + signal.SIGHUP)
        self.assert_gone(child)

    def test_a_dead_client_has_its_calls_cancelled(self):
        proc = self.raw_server()
        slow = {"deck_a": "a.deck", "deck_b": "b.deck", "out": "ws/slow", "extra_args": ["--sleep", "60"]}
        self.send(proc, 2, "lab", slow)
        child = self.wait_for_child()
        self.send(proc, 3, "lab", {**slow, "out": "ws/queued"})   # waits behind it
        started = time.time()
        proc.stdout.close()          # the client is gone: both its ends close
        proc.stdin.close()
        self.assert_gone(child, within=15)
        proc.wait(timeout=20)
        self.assertLess(time.time() - started, 20, "the server did not run the call to its end")
        self.assertEqual(self.lab_calls(), 1, "the queued call never started an engine")
        self.assertIn("the client is gone", proc.stderr.read())

    def test_a_client_that_closed_its_input_but_reads_is_answered(self):
        proc = self.raw_server()
        self.send(proc, 2, "lab", {"deck_a": "a.deck", "deck_b": "b.deck", "out": "ws/quick",
                                   "extra_args": ["--sleep", "1"]})
        proc.stdin.write(json.dumps({"jsonrpc": "2.0", "id": 3, "method": "tools/list"}) + "\n")
        proc.stdin.close()
        answers = [json.loads(proc.stdout.readline()) for _ in range(2)]
        self.assertEqual(sorted(a["id"] for a in answers), [2, 3])
        self.assertFalse(answers[0].get("result", {}).get("isError"), answers[0])
        self.assertEqual(proc.wait(timeout=20), 0)

    def test_sigterm_ends_an_idle_server(self):
        proc = self.raw_server()
        started = time.time()
        proc.send_signal(signal.SIGTERM)
        self.assertEqual(proc.wait(timeout=10), 128 + signal.SIGTERM)
        self.assertLess(time.time() - started, 5)
        self.assertNotIn("Traceback", proc.stderr.read())

    def test_an_idle_server_whose_input_closed_ends_by_itself(self):
        proc = self.raw_server()
        proc.stdin.close()
        self.assertEqual(proc.wait(timeout=10), 0)

    def test_two_signals_after_the_input_closed_still_end_it(self):
        client = self.client()
        _ident, child = self.slow_lab(client)
        client.proc.stdin.close()
        time.sleep(0.3)
        client.proc.send_signal(signal.SIGTERM)
        client.proc.send_signal(signal.SIGTERM)
        self.assertEqual(client.proc.wait(timeout=20), 128 + signal.SIGTERM)
        self.assert_gone(child)


class SignalHandlerTest(Home):
    def test_the_handler_only_sets_a_flag_even_while_the_queue_is_locked(self):
        server = mcp.Server(self.door, self.workspace)
        self.addCleanup(server.shutdown)
        server.work = queue.Queue()
        server.work.put({"jsonrpc": "2.0", "id": 5, "method": "ping"})
        with server.work.mutex:              # the reader inside a put()
            handler = threading.Thread(target=server.on_signal, args=(signal.SIGTERM, None), daemon=True)
            handler.start()
            handler.join(2)
            self.assertFalse(handler.is_alive(), "the handler waited on the queue's lock")
        self.assertEqual(server.signalled, signal.SIGTERM)
        self.assertFalse(server.stopping, "the reader thread does the cancelling, not the handler")
        self.assertEqual(server.work.qsize(), 1, "the queue is untouched")

    def test_it_wakes_only_a_reader_waiting_in_its_read(self):
        server = mcp.Server(self.door, self.workspace)
        self.addCleanup(server.shutdown)
        server.reading = True
        with self.assertRaises(mcp.Interrupted):
            server.on_signal(signal.SIGHUP, None)
        server.reading = False
        server.on_signal(signal.SIGTERM, None)  # between reads: a flag only
        self.assertEqual(server.signalled, signal.SIGHUP, "the first signal's number stays")
        server.reading = True
        server.draining = True                   # winding down: the drain loop looks, no raise
        server.on_signal(signal.SIGTERM, None)
        self.assertFalse(server.stopping)

    def test_a_signal_before_the_next_read_ends_the_reading(self):
        server = mcp.Server(self.door, self.workspace)
        self.addCleanup(server.shutdown)
        server.signalled = signal.SIGTERM
        answers = serve_lines(server, ping(1) + b"\n")
        self.assertEqual(answers, [], "nothing read after the signal")


# --- the games -----------------------------------------------------------------

class PipeGamesTest(Home):
    def server(self) -> mcp.Server:
        server = mcp.Server(self.door, self.workspace)
        self.addCleanup(server.shutdown)
        return server

    def start(self, server: mcp.Server) -> str:
        return server.call("referee_start", {"deck_a": "a.deck", "deck_b": "b.deck", "text": "json"})["game"]

    def test_a_fifth_pipe_game_is_refused_until_one_is_stopped(self):
        server = self.server()
        opened = [self.start(server) for _ in range(mcp.MAX_PIPE_GAMES)]
        with self.assertRaises(mcp.ToolError) as caught:
            self.start(server)
        envelope = caught.exception.envelope
        self.assertEqual(envelope["kind"], "game")
        self.assertEqual(envelope["games"], opened)
        self.assertEqual(envelope["limit"], mcp.MAX_PIPE_GAMES)
        self.assertIn("referee_stop", envelope["message"])
        for ident in opened:
            self.assertIn(ident, envelope["message"])
        server.call("referee_stop", {"game": opened[1]})
        self.assertTrue(self.start(server))

    def test_a_pipe_game_left_alone_is_closed(self):
        server = self.server()
        ident = self.start(server)
        game = server.games[ident]
        server.pipe_idle = 0.3
        server.close_idle(force=True)
        self.assertIsNone(game.error, "touched a moment ago")
        time.sleep(0.5)
        server.close_idle(force=True)
        self.assertEqual(game.error["kind"], "idle")
        self.assertIn("no call touched it", game.error["message"])
        self.assertTrue(game.closed)
        self.assertIsNotNone(game.proc.wait(timeout=10), "its referee ended")
        self.assertIsNone(game.last_brief, "released")
        status = server.call("status", {})
        self.assertEqual([g["error"]["kind"] for g in status["games"]], ["idle"])

    def test_the_worker_closes_an_idle_game_while_no_call_comes(self):
        server = self.server()
        server.pipe_idle = 0.5
        server.idle_sweep = 0.1
        read_end, write_end = os.pipe()
        raw = io.BytesIO()
        sink = io.TextIOWrapper(raw, encoding="utf-8", write_through=True)
        with os.fdopen(read_end, "rb") as source:
            runner = threading.Thread(target=server.serve, args=(source, sink), daemon=True)
            runner.start()
            os.write(write_end, json.dumps({"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {
                "name": "referee_start", "arguments": {"deck_a": "a.deck", "deck_b": "b.deck"}}}).encode() + b"\n")
            deadline = time.time() + 20
            while "g1" not in server.games and time.time() < deadline:
                time.sleep(0.05)
            game = server.games["g1"]
            while game.error is None and time.time() < deadline:
                time.sleep(0.1)
            os.close(write_end)
            runner.join(20)
        self.assertEqual((game.error or {}).get("kind"), "idle")

    def test_a_stopped_game_lets_go_and_leaves_status(self):
        server = self.server()
        with mock.patch.object(mcp.Server, "FINISHED_KEPT", 3):
            for _ in range(5):
                ident = self.start(server)
                server.call("referee_act", {"game": ident, "action": "default"})
                stopped = server.call("referee_stop", {"game": ident})
                self.assertEqual(stopped["game"], ident, "the answer is the stopped game's")
            game = server.games[ident]
            self.assertIsNone(game.last_brief)
            self.assertIsNone(game.shown_record)
            self.assertEqual(sorted(server.games), ["g3", "g4", "g5"], "the oldest stopped games left")


# --- the wire ------------------------------------------------------------------

class WireTest(Home):
    def server(self) -> mcp.Server:
        server = mcp.Server(self.door, self.workspace)
        self.addCleanup(server.shutdown)
        return server

    def test_a_line_past_the_limit_is_refused_and_the_next_is_read(self):
        limit = 2000
        exact = ping(3, 1)
        exact = ping(3, 1 + limit - len(exact) - 1)          # with its newline, exactly the limit
        self.assertEqual(len(exact) + 1, limit)
        with mock.patch.object(mcp, "MAX_LINE_BYTES", limit):
            answers = serve_lines(self.server(), ping(1, 3 * limit) + b"\n", ping(2) + b"\n", exact + b"\n",
                                  ping(4, 3 * limit))       # the last one long, with no newline at all
        self.assertEqual(len(answers), 4, answers)
        self.assertEqual(answers[0]["error"]["code"], -32700)
        # The id its start carries is answered (smoothness campaign 1207s,
        # tools/test_c1207s_mcp_smooth.py): a client matching by id waits
        # for no answer that never comes.
        self.assertEqual(answers[0]["id"], 1)
        self.assertIn(f"longer than {limit} bytes", answers[0]["error"]["data"])
        self.assertEqual([a.get("id") for a in answers[1:3]], [2, 3])
        self.assertEqual(answers[3]["error"]["code"], -32700)
        self.assertEqual(answers[3]["id"], 4)

    def test_a_batch_past_the_cap_is_refused_whole(self):
        batch = [{"jsonrpc": "2.0", "id": i, "method": "ping"} for i in range(mcp.MAX_BATCH + 1)]
        answers = serve_lines(self.server(), json.dumps(batch).encode() + b"\n",
                              json.dumps(batch[:mcp.MAX_BATCH]).encode() + b"\n")
        # Every member's id is answered with the refusal, in one array
        # (smoothness campaign 1207s); none of it is run.
        self.assertEqual([a["id"] for a in answers[0]], list(range(mcp.MAX_BATCH + 1)))
        for answer in answers[0]:
            self.assertEqual(answer["error"]["code"], -32600)
            self.assertIn(f"at most {mcp.MAX_BATCH}", answer["error"]["data"])
        self.assertEqual(len(answers[1]), mcp.MAX_BATCH, "a batch at the cap is answered")

    def test_a_request_without_an_id_is_dropped_not_run(self):
        server = self.server()
        lab = {"name": "lab", "arguments": {"deck_a": "a.deck", "deck_b": "b.deck", "out": "ws/x",
                                            "extra_args": ["--sleep", "30"]}}
        notes = io.StringIO()
        started = time.time()
        with contextlib.redirect_stderr(notes):
            answers = serve_lines(server, *[json.dumps(m).encode() + b"\n" for m in (
                {"jsonrpc": "2.0", "method": "tools/call", "params": lab},
                {"jsonrpc": "2.0", "method": "resources/read", "params": {"uri": "shandalar://contract"}},
                {"jsonrpc": "2.0", "method": "initialize", "params": {}},
                [{"jsonrpc": "2.0", "method": "tools/call", "params": lab}, {"jsonrpc": "2.0", "id": 8, "method": "ping"}],
                {"jsonrpc": "2.0", "id": 9, "method": "ping"})])
        self.assertLess(time.time() - started, 10, "nothing waited behind a Lab run")
        # (the lone ping is the reader's own, so it may come first)
        self.assertCountEqual(answers, [[{"jsonrpc": "2.0", "id": 8, "result": {}}],
                                        {"jsonrpc": "2.0", "id": 9, "result": {}}])
        self.assertFalse((self.home / "calls.log").is_file() and "lab" in (self.home / "calls.log").read_text(),
                         "no Lab was started")
        self.assertEqual(notes.getvalue().count("without an id was dropped"), 4, notes.getvalue())


# --- what a model reads ----------------------------------------------------------

ANGEL = "Flying\nVigilance (Attacking doesn't cause this creature to tap.)"


class LostKeywordTest(unittest.TestCase):
    def test_printed_keywords_are_read_off_the_keyword_lines(self):
        read = mcp.printed_keywords
        self.assertEqual(read(ANGEL)["keywords"], ["flying", "vigilance"])
        self.assertEqual(read("Reach (This creature can block creatures with flying.)")["keywords"], ["reach"])
        self.assertEqual(read("{R}: This creature gains flying until end of turn.")["keywords"], [])
        both = read("Flying, protection from black and from red")
        self.assertEqual((both["keywords"], both["protection"]), (["flying"], ["black", "red"]))
        self.assertEqual(read("First strike; swampwalk (This creature can't be blocked...)")["landwalk"],
                         ["swampwalk"])
        self.assertEqual(read("Trample; rampage 2 (Whenever this creature becomes blocked...)")["keywords"],
                         ["trample"])
        self.assertEqual(read("")["keywords"], [])

    def angel(self, keywords) -> str:
        view = decision(theirs=[card("c9", "Serra Angel", creature=True, power=4, toughness=4,
                                     rules=ANGEL, keywords=keywords)])
        return line_of(mcp.compact_view(view), "Serra Angel c9")

    def test_a_lost_keyword_is_said_in_the_text(self):
        self.assertNotIn("loses", self.angel([0, 2]), "printed and live: nothing to say")
        self.assertIn("Serra Angel c9 4/4 [loses flying]", self.angel([2]))
        self.assertIn("[loses flying, vigilance]", self.angel([]))
        spider = decision(mine=[card("c1", "Giant Spider", creature=True, power=2, toughness=4,
                                     rules="Reach (This creature can block creatures with flying.)", keywords=[1])])
        self.assertNotIn("loses", line_of(mcp.compact_view(spider), "Giant Spider c1"),
                         "flying in a sentence is no printed keyword")

    def test_lost_protection_and_landwalk_are_said(self):
        view = decision(mine=[card("c1", "White Knight", creature=True, power=2, toughness=2, keywords=[6],
                                   rules="First strike\nProtection from black", protection=0),
                              card("c2", "Bog Wraith", creature=True, power=3, toughness=3, keywords=[],
                                   rules="Swampwalk", landwalk=[]),
                              card("c3", "Black Knight", creature=True, power=2, toughness=2, keywords=[6],
                                   rules="First strike\nProtection from white", protection=1),
                              card("c4", "Changed Knight", creature=True, power=2, toughness=2, keywords=[6],
                                   rules="First strike\nProtection from black", protection=8,
                                   text_effects=[{"kind": "color_word"}])])
        text = mcp.compact_view(view)
        self.assertIn("[loses protection from black]", line_of(text, "White Knight c1"))
        self.assertIn("[loses swampwalk]", line_of(text, "Bog Wraith c2"))
        self.assertNotIn("loses", line_of(text, "Black Knight c3"))
        self.assertNotIn("loses", line_of(text, "Changed Knight c4"), "a changed text is said as changed")

    def test_the_brief_says_it_on_the_battlefield_only(self):
        lost = card("c9", "Serra Angel", creature=True, power=4, toughness=4, rules=ANGEL, keywords=[2])
        view = decision(mine=[lost], hand=[card("c5", "Serra Angel", creature=True, power=4, toughness=4,
                                                 rules=ANGEL, keywords=[])])["view"]
        view["players"][1]["phased_out"] = [card("c7", "Serra Angel", creature=True, power=4, toughness=4,
                                                 rules=ANGEL, keywords=[], owner=1, controller=1)]
        brief = mcp.brief_view(view, 0)
        self.assertEqual(brief["players"][0]["battlefield"][0]["lost"], ["flying"])
        self.assertNotIn("lost", brief["hand"][0])
        self.assertNotIn("lost", brief["players"][1]["phased_out"][0])
        masked = dict(lost, masked=True)
        self.assertEqual(mcp.lost_words(masked), [])
        self.assertEqual(mcp.lost_words({"rules": ANGEL}), [], "no live keywords in the view: nothing said")


# --- the engine's log -------------------------------------------------------------

class EngineLogTest(Home):
    def test_every_engine_start_logs_under_the_workspace(self):
        self.door.write_text(FAKE_DOOR.replace(
            "args = sys.argv[1:]",
            'args = sys.argv[1:]\n(here / "env.log").open("a").write(json.dumps([sys.argv[1:2], '
            'os.environ.get("SHANDALAR_LOG_FILE")]) + "\\n")', 1), encoding="utf-8")
        server = mcp.Server(self.door, self.workspace)
        self.addCleanup(server.shutdown)
        server.version()
        server.call("packs", {})
        game = server.call("referee_start", {"deck_a": "a.deck", "deck_b": "b.deck"})["game"]
        server.call("referee_stop", {"game": game})
        rows = [json.loads(line) for line in (self.home / "env.log").read_text().splitlines()]
        logged = {tuple(verb)[0] if verb else "": log for verb, log in rows}
        self.assertIsNone(logged["-V"], "the version starts no engine")
        self.assertEqual(logged["packs"], str(self.workspace / "logs" / "packs.log"))
        self.assertEqual(logged["referee"], str(self.workspace / "logs" / "referee.log"))
        self.assertTrue((self.workspace / "logs").is_dir())

    @unittest.skipUnless(POSIX and shutil.which("bash") and shutil.which("timeout"), "the shell door")
    def test_the_door_scripts_hand_the_file_to_godot(self):
        fake = self.home / "fake godot"
        fake.write_text("#!/usr/bin/env python3\nimport json, os, sys\n"
                        "open(os.environ['FAKE_GODOT_LINES'], 'a').write(json.dumps(sys.argv[1:]) + '\\n')\n",
                        encoding="utf-8")
        fake.chmod(0o755)
        lines = self.home / "godot.lines"
        log = self.home / "a log" / "engine.log"
        env = {**os.environ, "GODOT": str(fake), "FAKE_GODOT_LINES": str(lines), "SHANDALAR_NO_BANNER": "1"}
        env.pop(mcp.LOG_ENV, None)
        for verb in ("referee", "lab"):
            for wanted in (True, False):
                with self.subTest(verb=verb, log=wanted):
                    lines.unlink(missing_ok=True)
                    run_env = {**env, mcp.LOG_ENV: str(log)} if wanted else env
                    done = subprocess.run([str(ROOT / "shandalar.sh"), verb, "--deck-a", "x.deck"],
                                          env=run_env, capture_output=True, text=True, timeout=120)
                    self.assertEqual(done.returncode, 0, done.stderr)
                    starts = [json.loads(line) for line in lines.read_text().splitlines()]
                    self.assertTrue(starts)
                    for argv in starts:
                        if wanted:
                            at = argv.index("--log-file")
                            self.assertEqual(argv[at + 1], str(log))
                            stop = argv.index("--") if "--" in argv else len(argv)
                            self.assertLess(at, stop, "an engine switch, before the user's")
                        else:
                            self.assertNotIn("--log-file", argv)


# --- the contract ------------------------------------------------------------------

class ContractTest(Home):
    SIGNATURES = ("referee_start", "referee_join", "referee_host", "referee_act", "referee_cast",
                  "referee_play_land", "referee_autoplay", "referee_resume", "referee_menu", "referee_pick")

    def test_the_argument_lists_name_every_argument(self):
        server = mcp.Server(self.door, self.workspace)
        self.addCleanup(server.shutdown)
        takes = {tool["name"]: set(tool["inputSchema"]["properties"]) for tool in server.listing()}
        page = re.sub(r"\s+", " ", (ROOT / "AGENTS.md").read_text(encoding="utf-8"))
        lists: dict = {}
        for found in re.finditer(r"`(\w+) \{([^}`]*)\}`", page):
            words = {w.strip() for w in re.split(r"[,|]", found.group(2)) if w.strip()}
            lists.setdefault(found.group(1), []).append(words)
        for name in self.SIGNATURES:
            with self.subTest(tool=name):
                self.assertIn(takes[name], lists.get(name, []),
                              f"no list of {name}'s arguments is whole: {lists.get(name)} vs {sorted(takes[name])}")

    def test_the_instructions_and_the_guide_say_to_end_a_game(self):
        guide = (ROOT / mcp.PLAY_GUIDE).read_text(encoding="utf-8")
        self.assertIn("End a game you leave with `referee_stop`", mcp.INSTRUCTIONS)
        self.assertIn("End a game you leave with `referee_stop`", guide)
        self.assertIn("`loses flying`", guide, "the brackets say a lost keyword")
        self.assertIn("not in the brackets", guide, "and the guide says what they do not cover")


if __name__ == "__main__":
    unittest.main()
