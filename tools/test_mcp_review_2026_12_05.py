#!/usr/bin/env python3
"""Self-test for the MCP server review of 2026-12-05 (`tools/shandalar_mcp.py`).

No Godot and no network: the fake door of `test_shandalar_mcp.py`. Run from
the repo root:
    python3 -m unittest discover -s tools -p 'test_*.py'

WHAT THIS HOLDS:

  * A SIGNAL AFTER THE INPUT CLOSED STILL STOPS THE CALL: a client closes
    the input, then sends SIGTERM to a server that lingers behind a Lab
    run; the Lab's child is stopped, and the server ends with 143. Ctrl-C
    (SIGINT) is the same request: the call is cancelled, the server ends
    with 130 and no traceback.
  * A CANCEL NAMES A REQUEST THAT IS QUEUED OR RUNNING: a queued call
    cancelled is skipped; a cancel for an id answered already or never
    seen is forgotten, so nothing is kept from it; `1` and `1.0` are one
    id.
  * A CANCELLED OPEN LEAVES NO GAME: `referee_join` cancelled while it
    waits for the table leaves no referee running out of the client's
    reach.
  * FINISHED GAMES LET GO: their boards and the menu's probe cache are
    dropped, and past 32 finished games the oldest leave the list.
  * `list_decks` does not walk the workspace's `runs/` and `games/`.
  * `referee_resume {game, text}` on a game open here remembers `text`.
  * WHAT A MODEL READS BEFORE IT DECIDES (the compact text and the brief):
    a LAN table's numbers are whole again (`20.0` was `life 20.0`, and the
    menu dropped every keyword); a creature in hand has its P/T and whole
    text; an attacker blocked by a blocker since gone is still blocked; a
    blocker names every attacker, a band its members; what the printed
    text does not say is said — haste (not sick), a granted keyword, a
    changed protection, landwalk, the rules flags, shields, a stolen
    card's owner; a non-basic land or one with counters is drawn with its
    text; the rules, the turn limit, the seats' names, poison and the
    effects on a player; the stack's target handles and texts; damage
    waiting to be dealt; the journal's step-only runs folded; what moved
    since the last decision.
"""

import io
import json
import os
import signal
import sys
import tempfile
import time
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import shandalar_mcp as mcp  # noqa: E402
from test_shandalar_mcp import FAKE_DOOR, Client  # noqa: E402

POSIX = os.name == "posix"


class Home(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory(prefix="mcp-review-")
        self.addCleanup(self.temp.cleanup)
        self.home = Path(self.temp.name).resolve()
        self.door = self.home / "shandalar.sh"
        self.door.write_text(FAKE_DOOR, encoding="utf-8")
        self.door.chmod(0o755)
        (self.home / "AGENTS.md").write_text("# The contract\n", encoding="utf-8")
        self.workspace = self.home / "ws"

    def client(self) -> Client:
        client = Client(self.door, self.workspace)
        self.addCleanup(client.close)
        client.ask("initialize", {"protocolVersion": mcp.LATEST_PROTOCOL})
        return client

    def slow_lab(self, client: Client) -> tuple[int, int]:
        """A Lab call that sleeps a minute in the fake door: its id, and
        the pid of the door's child."""
        pid_file = self.home / "sleeping.pid"
        pid_file.unlink(missing_ok=True)
        ident = client.next_id
        client.next_id += 1
        client.raw(json.dumps({"jsonrpc": "2.0", "id": ident, "method": "tools/call", "params": {
            "name": "lab", "arguments": {"deck_a": "a.deck", "deck_b": "b.deck", "out": "ws/slow",
                                         "extra_args": ["--sleep", "60"]}}}))
        deadline = time.time() + 20
        while not pid_file.is_file() and time.time() < deadline:
            time.sleep(0.05)
        self.assertTrue(pid_file.is_file(), "the slow door never started")
        return ident, int(pid_file.read_text())

    def assert_gone(self, pid: int, within: float = 15) -> None:
        deadline = time.time() + within
        while time.time() < deadline:
            try:
                os.kill(pid, 0)
            except ProcessLookupError:
                return
            time.sleep(0.1)
        try:
            os.kill(pid, signal.SIGKILL)
        except ProcessLookupError:
            pass
        self.fail(f"the door child {pid} outlived the call")


@unittest.skipUnless(POSIX, "signals as POSIX sends them")
class ShutdownTest(Home):
    def test_sigterm_after_the_input_closed_stops_the_lab_child(self):
        client = self.client()
        _ident, child = self.slow_lab(client)
        client.proc.stdin.close()              # the client closes its input...
        time.sleep(0.5)
        client.proc.send_signal(signal.SIGTERM)   # ...and, as the server lingers, SIGTERM
        self.assertEqual(client.proc.wait(timeout=20), 128 + signal.SIGTERM)
        self.assert_gone(child)

    def test_ctrl_c_cancels_the_call_and_ends_quietly(self):
        client = self.client()
        _ident, child = self.slow_lab(client)
        client.proc.send_signal(signal.SIGINT)
        self.assertEqual(client.proc.wait(timeout=20), 128 + signal.SIGINT)
        self.assert_gone(child)
        self.assertNotIn("Traceback", client.proc.stderr.read())


class CancelTest(Home):
    def test_one_and_one_point_zero_are_one_id(self):
        self.assertEqual(mcp.request_key(1), mcp.request_key(1.0))
        self.assertNotEqual(mcp.request_key(1), mcp.request_key("1"))
        self.assertEqual(mcp.request_key(2.5), "2.5")
        for none in (None, True, False, {"a": 1}, [1]):
            self.assertIsNone(mcp.request_key(none), none)

    def test_a_cancel_for_an_id_nothing_waits_on_is_forgotten(self):
        server = mcp.Server(self.door, self.workspace)
        self.addCleanup(server.shutdown)
        for target in (99, "late", 3.0):
            self.assertTrue(server._urgent({"jsonrpc": "2.0", "method": "notifications/cancelled",
                                            "params": {"requestId": target}}, io.StringIO()))
        self.assertEqual(server.cancelled_ids, set(), "nothing kept from a cancel that names nothing")

    @unittest.skipUnless(POSIX, "the fake door's sleeping child")
    def test_a_queued_call_cancelled_is_skipped(self):
        client = self.client()
        running, child = self.slow_lab(client)
        queued = client.next_id
        client.next_id += 1
        client.raw(json.dumps({"jsonrpc": "2.0", "id": queued, "method": "tools/list"}))
        # The queued one by another spelling of its id, then the running one.
        client.notify("notifications/cancelled", {"requestId": float(queued)})
        client.notify("notifications/cancelled", {"requestId": running})
        self.assert_gone(child)
        answer = client.ask("ping", timeout=10)
        self.assertEqual(answer["result"], {})
        self.assertFalse(client.has_line(0.5), "neither cancelled call is answered")

    def test_a_cancel_inside_a_batch_acts_at_once(self):
        server = mcp.Server(self.door, self.workspace)
        self.addCleanup(server.shutdown)
        raw = io.BytesIO()
        sink = io.TextIOWrapper(raw, encoding="utf-8", write_through=True)
        batch = [{"jsonrpc": "2.0", "id": 1, "method": "tools/list"},
                 {"jsonrpc": "2.0", "method": "notifications/cancelled", "params": {"requestId": 1}},
                 {"jsonrpc": "2.0", "id": 2, "method": "ping"}]
        server.serve(io.BytesIO((json.dumps(batch) + "\n").encode()), sink)
        lines = [json.loads(line) for line in raw.getvalue().decode().splitlines() if line.strip()]
        self.assertEqual(len(lines), 1, lines)
        self.assertEqual([one["id"] for one in lines[0]], [2], "1 cancelled, the ping answered in its batch")
        self.assertEqual(server.queued, {})
        self.assertEqual(server.cancelled_ids, set())

    def test_a_cancelled_open_leaves_no_game_running(self):
        client = self.client()
        ident = client.next_id
        client.next_id += 1
        client.raw(json.dumps({"jsonrpc": "2.0", "id": ident, "method": "tools/call", "params": {
            "name": "referee_join", "arguments": {"invitation": "sglan1:x", "deck": "a.deck", "wait": 77,
                                                  "keep": False, "timeout": 30}}}))
        time.sleep(0.8)
        client.notify("notifications/cancelled", {"requestId": ident})
        time.sleep(0.5)
        status = client.payload("status", {})
        self.assertEqual([g for g in status.get("games", []) if g.get("running")], [], status.get("games"))


class FinishedGamesTest(unittest.TestCase):
    class Stub:
        def __init__(self, finished: bool):
            self.closed = finished
            self.result = {"winner": 0} if finished else None
            self.error = None

    def test_old_finished_games_leave_the_list(self):
        server = mcp.Server.__new__(mcp.Server)
        server.games = {f"g{i}": self.Stub(i < 40) for i in range(45)}
        server.drop_finished()
        kept = list(server.games)
        self.assertEqual(len([k for k in kept if server.games[k].closed]), mcp.Server.FINISHED_KEPT)
        self.assertEqual(kept[0], "g8", "the oldest finished games leave first")
        self.assertTrue(all(f"g{i}" in server.games for i in range(40, 45)), "running games stay")

    def test_a_finished_game_lets_its_boards_and_probes_go(self):
        driver = type("Driver", (), {})()
        driver._probes = {("base", "k"): {"x": 1}}
        game = self.Stub(True)
        game.last_brief = game.delta_base = game.shown_record = {"big": True}
        game.passed_journal = ["line"]
        game.memory = {"decide": driver}
        game.pending = {"n": 4}
        mcp.Game.release(game)
        self.assertIsNone(game.last_brief)
        self.assertIsNone(game.delta_base)
        self.assertIsNone(game.shown_record)
        self.assertEqual(game.passed_journal, [])
        self.assertEqual(driver._probes, {})
        self.assertEqual(game.pending, {"n": 4}, "the last decision stays for status")


class ListDecksTest(Home):
    def test_the_workspace_runs_and_games_are_not_walked(self):
        server = mcp.Server(self.door, self.workspace)
        self.addCleanup(server.shutdown)
        for name in ("mine.deck", "runs/lab-1/copied.deck", "games/g1.deck", "sub/runs/kept.deck"):
            path = self.workspace / name
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_text("4 Lightning Bolt\n", encoding="utf-8")
        found = server.call("list_decks", {"folder": "workspace"})
        files = sorted(Path(row["file"]).as_posix().split("ws/")[-1] for row in found["decks"])
        self.assertEqual(files, ["mine.deck", "sub/runs/kept.deck"])


class ResumeTextTest(Home):
    def test_resume_text_on_an_open_game_is_remembered(self):
        client = self.client()
        start = client.call("referee_start", {"deck_a": "a.deck", "deck_b": "b.deck"})
        game = start["structuredContent"]["game"]
        self.assertFalse(start["content"][0]["text"].startswith("{"), "compact text to begin with")
        resumed = client.call("referee_resume", {"game": game, "text": "json", "timeout": 5})
        self.assertTrue(resumed["content"][0]["text"].startswith("{"), resumed["content"][0]["text"][:80])
        waited = client.call("referee_wait", {"game": game, "timeout": 5})
        self.assertTrue(waited["content"][0]["text"].startswith("{"), "remembered for the game")
        client.call("referee_stop", {"game": game})


# --- what a model reads before it decides ------------------------------------

def card(ident: str, name: str, **more) -> dict:
    row = {"id": ident, "name": name, "rules": "", "keywords": []}
    row.update(more)
    return row


def decision(mine=(), theirs=(), hand=(), presentation=None, seat=0, **more) -> dict:
    """Seat 0's view; each side owns and controls its cards unless a card
    says otherwise (a stolen one)."""
    for side, rows in ((0, mine), (1, theirs), (0, hand)):
        for row in rows:
            row.setdefault("owner", side)
            row.setdefault("controller", side)
    view = {"turn": 5, "step": "MAIN1", "active": 0, "actor": 0, "stack": [], "winner": -1, "hand": list(hand),
            "players": [{"seat": 0, "deck_name": "A", "life": 20, "hand_count": len(hand), "library_count": 30,
                         "battlefield": list(mine), "graveyard": [], "exile": []},
                        {"seat": 1, "deck_name": "B", "life": 20, "hand_count": 5, "library_count": 30,
                         "battlefield": list(theirs), "graveyard": [], "exile": []}],
            "journal": [], "presentation": presentation or {}}
    view.update(more)
    return {"n": 3, "seat": seat, "mode": "priority", "options": {"pass": {"op": "pass"}}, "view": view}


def line_of(text: str, start: str) -> str:
    found = [line for line in text.splitlines() if line.strip().startswith(start)]
    assert found, f"no line starts {start!r} in:\n{text}"
    return found[0]


class StateTextTest(unittest.TestCase):
    def test_a_lan_tables_numbers_read_whole(self):
        line = '{"type":"decision","n":4.0,"seat":1.0,"turn":6.0,"step":"MAIN1","mode":"priority","options":{},' \
               '"view":{"turn":6.0,"step":"MAIN1","active":1.0,"players":[{"seat":1.0,"life":18.0,"hand_count":5.0,' \
               '"library_count":30.0,"battlefield":[{"id":"c1","name":"Serra Angel","creature":true,"power":4.0,' \
               '"toughness":4.0,"keywords":[0.0,2.0],"rules":"Flying, vigilance"}]}],"half":0.5}}'
        record = mcp.referee_json(line)
        self.assertEqual(record["view"]["players"][0]["life"], 18)
        self.assertIsInstance(record["view"]["players"][0]["life"], int)
        self.assertEqual(record["view"]["half"], 0.5, "a fraction stays")
        angel = record["view"]["players"][0]["battlefield"][0]
        self.assertEqual(mcp.decision_menu.keyword_words(angel), ["flying", "vigilance"], "the menu keeps the keywords")
        text = mcp.compact_view(record)
        self.assertIn("TURN 6 MAIN1", text)
        self.assertIn("life 18 |", text)
        self.assertIn("Serra Angel c1 4/4", text)

    def test_a_creature_in_hand_has_its_pt_and_whole_text(self):
        long_text = "When this enters, " + "draw a card and " * 20 + "gain 1 life."
        text = mcp.compact_view(decision(hand=[card("c5", "Serra Angel", creature=True, power=4, toughness=4,
                                                    rules="Flying, vigilance"),
                                               card("c6", "Long One", creature=True, power=1, toughness=1, rules=long_text)],
                                         presentation={"cards": [{"id": "c5", "castable": True,
                                                                  "abilities": [{"kind": "spell", "cost": "{3}{W}{W}"}]}]}))
        self.assertIn("  Serra Angel c5 {3}{W}{W} 4/4 — CASTABLE | Flying, vigilance", text)
        self.assertIn(long_text, text, "a card in hand is shown whole")

    def test_combat_says_who_blocks_whom(self):
        presentation = {"blocked": ["c1", "c2"], "blocks": [["c9", "c2"], ["c8", "c3"], ["c8", "c4"], ["c7", ""]],
                        "bands": [["c3", "c4"]]}
        text = mcp.compact_view(decision(
            mine=[card(f"c{i}", f"Knight {i}", creature=True, power=2, toughness=2, attacking=True) for i in (1, 2, 3, 4)],
            theirs=[card("c9", "Wall", creature=True, power=0, toughness=4, blocking="c2"),
                    card("c8", "Giant", creature=True, power=4, toughness=4, blocking="c3"),
                    card("c7", "Bear", creature=True, power=2, toughness=2, blocking="c5")],
            presentation=presentation))
        self.assertIn("Knight 1 c1 2/2 [attacking, blocked (its blocker is gone)]", text)
        self.assertIn("Knight 2 c2 2/2 [attacking, blocked by Wall c9]", text)
        self.assertIn("[attacking in a band with Knight 4 c4, blocked by Giant c8]", line_of(text, "Knight 3 c3"))
        self.assertIn("[blocking Knight 3 c3, Knight 4 c4]", line_of(text, "Giant c8"))
        self.assertIn("[blocking (its attacker is gone)]", line_of(text, "Bear c7"))

    def test_what_the_printed_text_does_not_say_is_said(self):
        mine = [card("c1", "Savannah Lions", creature=True, power=2, toughness=1, sick=True, keywords=[3]),
                card("c2", "Gnome", creature=True, power=1, toughness=1, sick=True),
                card("c3", "White Knight", creature=True, power=2, toughness=2, protection=8,
                     rules="First strike; Protection from black", text_effects=[{"kind": "color_word"}]),
                card("c4", "Bog Rat", creature=True, power=1, toughness=1, landwalk=["Swamp"], keywords=[0]),
                card("c5", "War Mammoth", creature=True, power=3, toughness=3, rules="Trample", keywords=[4],
                     regeneration=2, prevention=2, shield="Healing Salve")]
        theirs = [card("c9", "Serra Angel", creature=True, power=4, toughness=4, owner=0, controller=1,
                       rules="Flying, vigilance", keywords=[0, 2])]
        presentation = {"cards": [{"id": "c2", "flags": {"cur_cant_attack": True, "cur_attacks_as_if_hasty": True}}],
                        "doomed": ["c5"]}
        text = mcp.compact_view(decision(mine=mine, theirs=theirs, presentation=presentation))
        self.assertIn("Savannah Lions c1 2/1 [has haste]", text, "haste: not sick")
        self.assertIn("Gnome c2 1/1 [can't attack]", text, "attacks as if it had haste; can't attack")
        self.assertIn("[text changed; protection from red]", line_of(text, "White Knight c3"))
        self.assertIn("[has flying; swampwalk]", line_of(text, "Bog Rat c4"))
        self.assertIn("[destroyed unless regenerated; regeneration shield x2; prevents the next 2 damage (Healing Salve)]",
                      line_of(text, "War Mammoth c5"))
        self.assertIn("Serra Angel c9 4/4 [owned by you] — Flying, vigilance", text, "keywords its text says, not again")

    def test_a_land_with_more_to_say_is_drawn_with_it(self):
        mine = [card("c1", "Plains", land=True, tapped=True), card("c2", "Bottomless Vault", land=True,
                                                                   counters={"storage": 3}, rules="Storage land."),
                card("c3", "Forest", land=True, counters={"ice": 1}),
                card("c4", "Maze of Ith", land=True, rules="{T}: Untap target attacking creature.")]
        text = mcp.compact_view(decision(mine=mine))
        self.assertIn("  lands: Plains c1 (tapped)", text)
        self.assertIn("Bottomless Vault c2 [storage x3] — Storage land.", text)
        self.assertIn("Forest c3 [ice x1]", text)
        self.assertIn("Maze of Ith c4 — {T}: Untap target attacking creature.", text)

    def test_the_rules_the_names_poison_and_effects(self):
        presentation = {"rules": {"mana_burn": True, "pool_empties_on_attack": True, "modern_legend_rule": False},
                        "players": [{"poison": 0, "damage_effects": []},
                                    {"poison": 3, "damage_effects": ["Prevent the next 3 damage; this turn"]}]}
        context = {"names": {0: "Agent", 1: "Wizard"}, "rules": "modern_mana_burn", "turns": 200}
        text = mcp.compact_view(decision(presentation=presentation, first=1, turn=1), context)
        self.assertIn("| the opponent plays first", text.splitlines()[0])
        self.assertEqual(line_of(text, "RULES:"), "RULES: modern_mana_burn — mana burn; mana pools empty at each "
                         "phase's end (1997); 1997 legend rule | the game ends with no winner after turn 200")
        self.assertTrue(line_of(text, "YOU").startswith("YOU — Agent (seat 0, A):"))
        self.assertIn("| poison 3", line_of(text, "OPPONENT — Wizard"))
        self.assertIn("  effects: Prevent the next 3 damage; this turn", text)
        self.assertNotIn("RULES:", mcp.compact_view(decision()), "no rules said, no line")

    def test_the_stack_and_the_damage_waiting(self):
        presentation = {"chain": [{"face": {"rules": "Lightning Bolt deals 3 damage to any target."},
                                   "refs": [{"kind": "card", "id": "c4"}]},
                                  {"face": {"rules": "Counter target spell."}, "refs": []}],
                        "packets": [{"source": "c9", "target": {"kind": "player", "id": 0}, "amount": 3, "combat": True}]}
        stack = [{"name": "Lightning Bolt", "controller": 1, "details": "Spell", "targets": ["White Knight — yours"]},
                 {"name": "Counterspell", "controller": 0, "details": "Spell", "targets": []}]
        text = mcp.compact_view(decision(theirs=[card("c9", "Giant", creature=True, power=3, toughness=3)],
                                         presentation=presentation, stack=stack))
        self.assertIn("  1. Counterspell (yours) — Spell | Counter target spell.", text)
        self.assertIn("  2. Lightning Bolt (opponent's) — Spell -> White Knight — yours [c4] | "
                      "Lightning Bolt deals 3 damage to any target.", text)
        self.assertIn("  3 from Giant c9 to you (combat)", text)

    def test_the_journal_folds_its_step_lines(self):
        journal = ["Turn 1 — Wizard — Untap.", "Turn 1 — Wizard — Upkeep.", "Turn 1 — Wizard — Draw.",
                   "Wizard plays Plains.", "Turn 1 — Wizard — Combat Begin.", "Turn 1 — Wizard — End.",
                   "Turn 2 — Agent — Untap.", {"text": "Agent draws a card."}]
        self.assertEqual(mcp.journal_lines(journal), [
            "Turn 1 — Wizard — Untap, Upkeep, Draw.", "Wizard plays Plains.",
            "Turn 1 — Wizard — Combat Begin, End.", "Turn 2 — Agent — Untap.", "Agent draws a card."])

    def test_what_moved_since_the_last_decision(self):
        before = decision(mine=[card("c1", "Grizzly Bears", creature=True, power=2, toughness=2)])
        now = decision(theirs=[card("c9", "Giant", creature=True, power=3, toughness=3)])
        now["view"]["players"][0]["life"] = 17
        now["view"]["players"][0]["graveyard"] = [{"name": "Grizzly Bears"}]
        delta = mcp.delta_view(mcp.brief_view(before["view"], 0), mcp.brief_view(now["view"], 0))
        text = mcp.compact_view(now, {"delta": delta})
        self.assertIn("SINCE YOUR LAST DECISION:", text)
        self.assertIn("  you: life 20 -> 17; left the battlefield: Grizzly Bears (c1); to the graveyard: Grizzly Bears", text)
        self.assertIn("  the opponent: arrived: Giant c9", text)
        self.assertNotIn("SINCE", mcp.compact_view(now, {"delta": {**delta, "baseline": True}}))

    def test_the_brief_says_it_in_words_too(self):
        view = decision(mine=[card("c3", "White Knight", creature=True, power=2, toughness=2, protection=8,
                                   rules="First strike", keywords=[6, 3])],
                        theirs=[card("c9", "Serra Angel", creature=True, power=4, toughness=4, owner=0, controller=1)],
                        presentation={"cards": [{"id": "c3", "flags": {"cur_must_be_blocked": True}}],
                                      "players": [{"poison": 2, "damage_effects": ["Fog"]}, {}]})["view"]
        view["players"][0].update(mana=2, mana_colors=[1, 0, 0, 1, 0, 0])
        brief = mcp.brief_view(view, 0)
        knight = brief["players"][0]["battlefield"][0]
        self.assertEqual(knight["protection_from"], ["red"])
        self.assertEqual(knight["granted"], ["haste"])
        self.assertEqual(knight["flags"], ["must be blocked"])
        self.assertEqual(brief["players"][1]["battlefield"][0]["owner"], 0)
        self.assertEqual(brief["players"][0]["mana_colors"], [1, 0, 0, 1, 0, 0])
        self.assertEqual(brief["players"][0]["poison"], 2)
        self.assertEqual(brief["players"][0]["effects"], ["Fog"])


if __name__ == "__main__":
    unittest.main()
