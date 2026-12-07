#!/usr/bin/env python3
"""Self-test for the MCP server's smoothness fixes of 2026-12-07 (campaign
1207s, the hunter's smoothai findings 2-5; `tools/shandalar_mcp.py`).

No Godot and no network: the fake door of `test_shandalar_mcp.py`, a
scratch profile. Run from the repo root:
    python3 -m unittest discover -s tools -p 'test_c1207s_*.py'

WHAT THIS HOLDS:

  * IDLE IS THE CLIENT'S SILENCE: a pipe game is not closed as idle while
    the call naming it waits in the server's queue behind a long Lab run,
    nor when the client plays on after the Lab's answer — the server's own
    work never counts as the client's silence; a game left alone is still
    closed.
  * A LINE OR A BATCH TOO LARGE ANSWERS THE IDS IT CARRIES: an over-long
    line's id, read from its start, a batch's every id — the same errors,
    none of it run.
  * THE ANSWERS THAT CANNOT CHANGE ARE KEPT: `packs` and `cards` start the
    engine once and are given again byte for byte, until a card zip (beside
    the game, in the profile, in a chosen card folder, in a folder a `packs`
    answer named), the profile's settings or a checkout's code changes; a
    refusal is never kept; the kept text is bounded; `cards` says to pass
    several names in one call.
  * `jobs` says that more than 4 threads in one process is slower.
"""

import io
import json
import os
import sys
import threading
import time
import unittest
from pathlib import Path
from unittest import mock

sys.path.insert(0, str(Path(__file__).resolve().parent))
import shandalar_mcp as mcp  # noqa: E402
from test_mcp_review_2026_12_05 import Home  # noqa: E402


def lines_of(raw: io.BytesIO) -> list:
    return [json.loads(line) for line in raw.getvalue().decode().splitlines() if line.strip()]


def serve_lines(server: mcp.Server, *lines: bytes) -> list:
    """`serve` over the given input bytes; the answers, in order."""
    raw = io.BytesIO()
    sink = io.TextIOWrapper(raw, encoding="utf-8", write_through=True)
    server.serve(io.BytesIO(b"".join(lines)), sink)
    return lines_of(raw)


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

    def _pump(self, out_r: int) -> None:
        with os.fdopen(out_r, "r", encoding="utf-8") as stream:
            for line in stream:
                with self.cond:
                    self.answers.append(json.loads(line))
                    self.cond.notify_all()

    def call(self, ident, name: str, arguments: dict) -> None:
        os.write(self.write_end, json.dumps({"jsonrpc": "2.0", "id": ident, "method": "tools/call",
                                             "params": {"name": name, "arguments": arguments}}).encode() + b"\n")

    def wait_id(self, ident, timeout: float = 30):
        deadline = time.monotonic() + timeout
        with self.cond:
            while True:
                for answer in self.answers:
                    if isinstance(answer, dict) and answer.get("id") == ident:
                        return answer
                left = deadline - time.monotonic()
                if left <= 0:
                    return None
                self.cond.wait(left)

    def close(self) -> None:
        os.close(self.write_end)
        self.runner.join(20)
        self.sink.close()
        self.source.close()


def payload(answer: dict) -> dict:
    return answer["result"]["structuredContent"]


# --- idle --------------------------------------------------------------------

class IdleTest(Home):
    LAB = {"deck_a": "a.deck", "deck_b": "b.deck", "out": "ws/slow", "extra_args": ["--sleep", "3"]}

    def wire(self) -> Wire:
        server = mcp.Server(self.door, self.workspace)
        self.addCleanup(server.shutdown)
        server.pipe_idle = 2.0            # 30 minutes, scaled: a 3 s Lab is a 45-minute one
        server.idle_sweep = 0.1
        wire = Wire(server)
        self.addCleanup(wire.close)
        wire.call(1, "referee_start", {"deck_a": "a.deck", "deck_b": "b.deck", "text": "json"})
        started = wire.wait_id(1)
        self.assertIsNotNone(started)
        return wire

    def act(self, wire: Wire, ident: int) -> dict:
        answer = wire.wait_id(ident)
        self.assertIsNotNone(answer, "the act is answered")
        return payload(answer)

    def test_a_call_queued_behind_a_long_lab_finds_its_game_open(self):
        wire = self.wire()
        wire.call(2, "lab", self.LAB)
        time.sleep(0.3)
        wire.call(3, "referee_act", {"game": "g1", "action": "default"})   # waits in the queue
        self.assertIsNotNone(wire.wait_id(2), "the Lab is answered")
        acted = self.act(wire, 3)
        self.assertNotIn("error", acted, acted)
        self.assertIsNone(wire.server.games["g1"].error)

    def test_a_call_after_a_long_lab_finds_its_game_open(self):
        wire = self.wire()
        wire.call(2, "lab", self.LAB)
        self.assertIsNotNone(wire.wait_id(2), "the Lab is answered")
        wire.call(3, "referee_act", {"game": "g1", "action": "default"})
        acted = self.act(wire, 3)
        self.assertNotIn("error", acted, acted)
        self.assertIsNone(wire.server.games["g1"].error)

    def test_the_clients_own_silence_still_closes_a_game(self):
        wire = self.wire()
        wire.call(2, "lab", {**self.LAB, "extra_args": ["--sleep", "1"]})
        self.assertIsNotNone(wire.wait_id(2))
        deadline = time.monotonic() + 20
        game = wire.server.games["g1"]
        while game.error is None and time.monotonic() < deadline:
            time.sleep(0.1)
        self.assertEqual((game.error or {}).get("kind"), "idle", "silence after the Lab counts")
        self.assertIn("no call touched it", game.error["message"])

    def test_the_idle_clock_counts_waiting_not_working(self):
        server = mcp.Server(self.door, self.workspace)
        self.addCleanup(server.shutdown)

        class Clock:
            touched = 0.0
        quiet, named, fresh = Clock(), Clock(), Clock()
        server.games = {"g1": quiet, "g2": named, "g3": fresh}
        self.addCleanup(server.games.clear)
        now = time.monotonic()
        quiet.touched = now - 10
        named.touched = now - 10
        server.touch_named([{"jsonrpc": "2.0", "id": 1, "method": "tools/call",
                             "params": {"name": "referee_view", "arguments": {"game": "g2"}}},
                            {"jsonrpc": "2.0", "id": 2, "method": "resources/read",
                             "params": {"arguments": {"game": "g1"}}}])
        self.assertGreaterEqual(named.touched, now, "a game a queued call names is touched")
        self.assertEqual(quiet.touched, now - 10, "only a tools/call names a game")
        started = time.monotonic()
        time.sleep(0.2)
        fresh.touched = during = time.monotonic()        # touched during the call
        server.credit_busy(started)
        self.assertGreaterEqual(quiet.touched, now - 10 + 0.2, "the call's time is not the client's silence")
        self.assertLess(quiet.touched, time.monotonic())
        self.assertEqual(fresh.touched, during, "a game the call touched is left as it is")


# --- the wire ------------------------------------------------------------------

def message(ident, pad: int = 0, first: bool = True) -> bytes:
    body = {"jsonrpc": "2.0", "method": "tools/call",
            "params": {"name": "write_deck", "arguments": {"name": "x", "cards": ["1 Island"] * pad}}}
    if first:
        body = {"jsonrpc": "2.0", "id": ident, **body}
    elif ident is not None:
        body["id"] = ident
    return json.dumps(body).encode()


class WireTest(Home):
    def server(self) -> mcp.Server:
        server = mcp.Server(self.door, self.workspace)
        self.addCleanup(server.shutdown)
        return server

    def test_an_over_long_line_answers_the_id_at_its_start(self):
        limit = 2000
        with mock.patch.object(mcp, "MAX_LINE_BYTES", limit), mock.patch.object(mcp, "LINE_HEAD_BYTES", 500):
            answers = serve_lines(self.server(), message(7, 400) + b"\n", message("seven", 400) + b"\n",
                                  message(8, 400, first=False) + b"\n", message(None, 400, first=False) + b"\n",
                                  json.dumps({"jsonrpc": "2.0", "id": 9, "method": "ping"}).encode() + b"\n")
        self.assertEqual([a["id"] for a in answers], [7, "seven", None, None, 9],
                         "an id after the long part is not read, nor is one that is absent")
        for answer in answers[:4]:
            self.assertEqual(answer["error"]["code"], -32700)
            self.assertIn(f"longer than {limit} bytes", answer["error"]["data"])
        self.assertFalse((self.workspace / "x.deck").exists(), "the request itself is not run")

    def test_the_id_is_read_from_the_lines_start_only(self):
        cases = [('{"jsonrpc":"2.0","id":7,"params":{"a":"', (True, 7)),
                 ('{"id": "abc" , "params": {"id": 5}}', (True, "abc")),
                 ('{"params":{"id":5},"id":12,', (True, 12)),
                 ('{"params":{"id":5},"id":12', (False, None)),       # cut inside the number
                 ('{"params":{"id":5},', (False, None)),              # an id only inside params
                 ('[{"id":1}]', (False, None)),                       # a batch: no single id
                 ('{"id":true,', (False, None)), ('{"id":null,', (False, None)),
                 ('{"id":{"a":1},', (False, None)), ('{"id":1e999,', (False, None)),
                 ('{"a":"x\\"y","id":3.5}', (True, 3.5)), ('{"id":"\\q",', (False, None)),
                 (b'{"id":"\xc3\xa9","p":"\xc3', (True, "é")), (b"\xff{", (False, None)), ("", (False, None))]
        for head, expected in cases:
            with self.subTest(head=head):
                self.assertEqual(mcp.head_id(head), expected)

    def test_a_batch_past_the_cap_answers_every_id_it_carries(self):
        batch = [{"jsonrpc": "2.0", "id": i, "method": "ping"} for i in range(mcp.MAX_BATCH)]
        batch += [{"jsonrpc": "2.0", "method": "notifications/initialized"},
                  {"jsonrpc": "2.0", "id": "last", "method": "tools/call",
                   "params": {"name": "write_deck", "arguments": {"name": "x", "cards": ["1 Island"]}}},
                  {"jsonrpc": "2.0", "id": True, "method": "ping"}, "not a message"]
        notes = [{"jsonrpc": "2.0", "method": "notifications/initialized"}] * (mcp.MAX_BATCH + 1)
        answers = serve_lines(self.server(), json.dumps(batch).encode() + b"\n", json.dumps(notes).encode() + b"\n")
        self.assertEqual([a["id"] for a in answers[0]], list(range(mcp.MAX_BATCH)) + ["last"])
        for answer in answers[0]:
            self.assertEqual(answer["error"]["code"], -32600)
            self.assertIn(f"at most {mcp.MAX_BATCH}", answer["error"]["data"])
        self.assertFalse((self.workspace / "x.deck").exists(), "none of it is run")
        self.assertIsNone(answers[1]["id"], "a batch with no id has one answer, as before")
        self.assertEqual(answers[1]["error"]["code"], -32600)


# --- the answers kept ------------------------------------------------------------

class KeptAnswerTest(Home):
    def setUp(self):
        super().setUp()
        self.data = self.home / "data"
        env = {"XDG_DATA_HOME": str(self.data), "HOME": str(self.home / "nohome"),
               "APPDATA": str(self.data), "GODOT": str(self.home / "nogodot")}
        patcher = mock.patch.dict(os.environ, env)
        patcher.start()
        self.addCleanup(patcher.stop)
        for name in [n for n in os.environ if n.startswith("SHANDALAR_PACK_")] + ["GODOT_EDITOR_CUSTOM_FEATURES"]:
            os.environ.pop(name, None)
        self.profile = mcp.profile_dirs(self.home)[0]

    def server(self) -> mcp.Server:
        server = mcp.Server(self.door, self.workspace)
        self.addCleanup(server.shutdown)
        return server

    def calls(self, verb: str) -> int:
        log = self.home / "calls.log"
        rows = [json.loads(line) for line in log.read_text().splitlines()] if log.is_file() else []
        return sum(1 for row in rows if row[:1] == [verb])

    def wire_text(self, server: mcp.Server, name: str, arguments: dict) -> str:
        """The whole `tools/call` answer as the client reads it."""
        return mcp.wire_text(server.handle({"jsonrpc": "2.0", "id": 1, "method": "tools/call",
                                            "params": {"name": name, "arguments": arguments}}))

    def test_packs_and_cards_start_the_engine_once_and_answer_byte_for_byte(self):
        server = self.server()
        first = self.wire_text(server, "packs", {})
        self.assertEqual(self.wire_text(server, "packs", {}), first)
        self.assertEqual(self.calls("packs"), 1, "one engine start for two answers")
        bolt = self.wire_text(server, "cards", {"names": ["Lightning Bolt", "Teferi's Imp"]})
        self.assertEqual(self.wire_text(server, "cards", {"names": ["Lightning Bolt", "Teferi's Imp"]}), bolt)
        self.assertEqual(self.calls("cards"), 1)
        self.wire_text(server, "cards", {"names": ["Teferi's Imp", "Lightning Bolt"]})
        self.wire_text(server, "cards", {"names": ["Teferi's Imp"], "packs": "none"})
        none = json.loads(self.wire_text(server, "cards", {"names": ["Teferi's Imp"], "packs": "none"}))
        self.assertFalse(none["result"]["structuredContent"]["cards"][0]["known"], "each asking keeps its own")
        self.assertEqual(self.calls("cards"), 3, "another order and other packs are other answers")
        again = server.call("cards", {"names": ["Lightning Bolt", "Teferi's Imp"]})
        again["cards"].clear()
        self.assertEqual(self.wire_text(server, "cards", {"names": ["Lightning Bolt", "Teferi's Imp"]}), bolt,
                         "an answer given out is the caller's to change")

    def changes(self, server: mcp.Server, change) -> int:
        """The door's `cards` starts for one more call after [change]."""
        server.call("cards", {"names": ["Lightning Bolt"]})          # made, or kept
        before = self.calls("cards")
        server.call("cards", {"names": ["Lightning Bolt"]})
        self.assertEqual(self.calls("cards"), before, "kept")
        change()
        server.call("cards", {"names": ["Lightning Bolt"]})
        return self.calls("cards") - before

    def test_a_zip_beside_the_game_or_in_the_profile_drops_them(self):
        server = self.server()
        (self.home / "Pack-8-Mirage-Block.zip").write_bytes(b"zip")
        self.assertEqual(self.changes(server, lambda: (self.home / "Pack-8-Mirage-Block.zip").write_bytes(b"zip!")), 1)
        folder = self.profile / "cardpacks"
        folder.mkdir(parents=True)
        self.assertEqual(self.changes(server, lambda: (folder / "Pack-9-Tempest-Block.zip").write_bytes(b"z")), 1)
        self.assertEqual(self.changes(server, lambda: (folder / "Pack-9-Tempest-Block.zip").unlink()), 1)
        self.assertIn(self.home.parent / "shandalar-packs", server.pack_places()[1], "a checkout's sibling too")
        self.assertEqual(self.changes(server, lambda: (folder / "notes.txt").write_text("x")), 0,
                         "a file that is no zip changes nothing")

    def test_the_settings_and_the_folder_they_choose_drop_them(self):
        server = self.server()
        self.profile.mkdir(parents=True)
        settings = self.profile / "settings.cfg"
        settings.write_text("[options]\nenabled_card_packs=[]\n", encoding="utf-8")
        self.assertEqual(self.changes(server, lambda: settings.write_text(
            "[options]\nenabled_card_packs=[\"pack-8\"]\n", encoding="utf-8")), 1)
        chosen = self.home / "my packs"
        chosen.mkdir()
        settings.write_text("[options]\ncardpacks_folder=\"%s\"\n" % chosen, encoding="utf-8")
        self.assertEqual(self.changes(server, lambda: (chosen / "Pack-8-Mirage-Block.zip").write_bytes(b"z")), 1)
        inside = self.profile / "elsewhere"
        inside.mkdir()
        settings.write_text("[options]\ncardpacks_folder=\"user://elsewhere\"\n", encoding="utf-8")
        self.assertEqual(self.changes(server, lambda: (inside / "Pack-8-Mirage-Block.zip").write_bytes(b"z")), 1)
        self.assertEqual(mcp.chosen_cardpacks(settings, self.profile), inside)

    def test_a_folder_a_packs_answer_names_is_watched(self):
        far = self.home / "far away"
        far.mkdir()
        self.door.write_text(mcp_door_naming(far / "Pack-1-DotP-complete.zip"), encoding="utf-8")
        server = self.server()
        server.call("packs", {})
        server.call("packs", {})
        self.assertEqual(self.calls("packs"), 1, "learning the folder costs no second start")
        (far / "Pack-1-DotP-complete.zip").write_bytes(b"z")
        server.call("packs", {})
        self.assertEqual(self.calls("packs"), 2)

    def test_a_checkouts_code_drops_them(self):
        (self.home / "project.godot").write_text("config/name=\"Shandalar\"\n", encoding="utf-8")
        (self.home / "cards").mkdir()
        script = self.home / "cards" / "lightning_bolt.gd"
        script.write_text("# Lightning Bolt\n", encoding="utf-8")
        server = self.server()
        self.assertEqual(self.changes(server, lambda: script.write_text("# Lightning Bolt, deals 3\n",
                                                                         encoding="utf-8")), 1)
        self.assertEqual(self.changes(server, lambda: (self.home / "cards" / "shock.gd").write_text("#\n")), 1)

    def test_a_refusal_is_never_kept(self):
        server = self.server()
        with mock.patch.object(server, "run", return_value=mcp.subprocess.CompletedProcess([], 0, "not json", "")):
            with self.assertRaises(mcp.ToolError):
                server.call("packs", {})
        self.assertEqual(server.answers, {})
        server.call("packs", {})
        self.assertEqual(self.calls("packs"), 1)

    def test_the_text_kept_is_bounded(self):
        server = self.server()
        with mock.patch.object(mcp, "ANSWER_KEPT_MAX", 10):
            server.call("packs", {})
            server.call("packs", {})
        self.assertEqual(self.calls("packs"), 2, "an answer over the size is not kept")
        server.call("cards", {"names": ["A"]})
        one = server.answers_bytes                      # the asking and the answer
        with mock.patch.object(mcp, "ANSWERS_KEPT_BYTES", one * 2 + 1):
            for name in ("B", "C"):
                server.call("cards", {"names": [name]})
            self.assertLessEqual(server.answers_bytes, one * 2 + 1)
            self.assertEqual(len(server.answers), 2, "the oldest left")
        self.assertNotIn(json.dumps(["cards", None, ["A"]]), server.answers)
        self.assertEqual(server.answers_bytes, sum(len(key) + len(text) for key, text in server.answers.items()))

    @unittest.skipUnless(sys.platform.startswith("linux"), "Linux's own rule")
    def test_the_profile_is_found_as_godot_finds_it(self):
        with mock.patch.dict(os.environ, {"XDG_DATA_HOME": "relative/data", "GODOT_EDITOR_CUSTOM_FEATURES": "a,shandalar_test"}):
            dirs = mcp.profile_dirs(Path("/game"))
        home = Path(os.environ["HOME"])
        self.assertEqual(dirs, [home / ".local/share/godot/app_userdata/Shandalar",
                                home / ".local/share/godot/app_userdata/Shandalar Integration Tests",
                                Path("/game/portable/godot/app_userdata/Shandalar"),
                                Path("/game/portable/godot/app_userdata/Shandalar Integration Tests")],
                         "a relative XDG_DATA_HOME is ignored, as Godot ignores it")
        self.assertEqual(self.profile, self.data / "godot" / "app_userdata" / "Shandalar")


def mcp_door_naming(path: Path) -> str:
    """The fake door, its `packs` answer naming [path]."""
    from test_shandalar_mcp import FAKE_DOOR
    return FAKE_DOOR.replace('"enabled": False, "cards": 373}]})',
                             '"enabled": False, "cards": 373, "path": %r}]})' % str(path), 1)


# --- the descriptions --------------------------------------------------------------

class DescriptionTest(Home):
    def test_cards_and_jobs_say_what_costs_time(self):
        server = mcp.Server(self.door, self.workspace)
        self.addCleanup(server.shutdown)
        tools = {tool["name"]: tool for tool in server.listing()}
        self.assertIn("Pass every name you need in one call", tools["cards"]["description"])
        jobs = tools["lab"]["inputSchema"]["properties"]["jobs"]["description"]
        self.assertIn("more than 4 is slower in one process", jobs)
        self.assertIn("`procs`", jobs)


if __name__ == "__main__":
    unittest.main()
