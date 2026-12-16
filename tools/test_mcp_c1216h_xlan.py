#!/usr/bin/env python3
"""Self-test for what the MCP player reads of a 1997 table's waiting things
(`tools/shandalar_mcp.py`; the bug campaign of 2026-12-16, hlan-1 and hlan-2).

No Godot and no network. Run from the repo root:
    python3 -m unittest discover -s tools -p 'test_mcp_c1216h_xlan.py'

The referee's view has carried them for a while; the MCP's compact text and
brief never said them, so a program at a 1997 table played blind to them.
WHAT THIS HOLDS:

  * A WAITING POTENTIAL DRAW (`presentation.players[seat].potential_draws`,
    public at both seats) is on its player's line and in the brief, and the
    referee's `draw` option is a line of its own under OPTIONS.
  * "CAN'T BE BLOCKED EXCEPT BY N OR MORE CREATURES" (`cur_min_blockers`,
    Goblin War Drums) is said on the attacker, once — not again when the
    card's own text says it.
  * A DELAYED EFFECT WAITING TO HAPPEN: a seat's own (`presentation
    .seat_effects`: Rukh Egg's token, a delayed trigger) under its player,
    and a permanent's end-of-turn destruction (its `effects` row, Stone
    Giant's throw) on its line; the brief carries every row.
  * A CAST PAID BY HAND: the mana it holds aside and the `spend` op that
    gives it back, when the referee offers them.
  * Anything else a referee sends there is ignored, never raised on.
"""

import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import shandalar_mcp as mcp  # noqa: E402
from test_mcp_review_2026_12_05 import card, decision, line_of  # noqa: E402

PLAYERS = [{"potential_draws": 0}, {"potential_draws": 0}]


def draw_step(mine: int = 1, theirs: int = 0, options: dict | None = None, **presentation) -> dict:
    rows = [{"potential_draws": mine, "damage_effects": []}, {"potential_draws": theirs, "damage_effects": []}]
    d = decision(presentation={"players": rows, **presentation}, step="DRAW",
                 hand=[card("c5", "Giant Growth", rules="Target creature gets +3/+3 until end of turn.")])
    if options is not None:
        d["options"] = options
    return d


class PotentialDrawTest(unittest.TestCase):
    def test_a_waiting_draw_is_said_on_its_players_line(self):
        text = mcp.compact_view(draw_step(1, 2))
        self.assertIn("| potential draws 1", line_of(text, "YOU"))
        self.assertIn("| potential draws 2", line_of(text, "OPPONENT"))
        none = mcp.compact_view(draw_step(0, 0))
        self.assertNotIn("potential draws", line_of(none, "YOU"))
        self.assertNotIn("potential draws", line_of(none, "OPPONENT"))

    def test_the_brief_counts_them(self):
        brief = mcp.brief_view(draw_step(1, 0)["view"], 0)
        self.assertEqual(brief["players"][0]["potential_draws"], 1)
        self.assertNotIn("potential_draws", brief["players"][1])

    def test_the_draw_is_an_option_line(self):
        options = {"mode": "priority", "pass": {"op": "pass"}, "draw": {"op": "draw", "waiting": 2}}
        text = mcp.compact_view(draw_step(2, 0, options))
        line = line_of(text, "draw:")
        self.assertIn('{"op":"draw"}', line)
        self.assertIn("2 potential draws", line)
        quiet = mcp.compact_view(draw_step(2, 0))
        self.assertEqual([l for l in quiet.splitlines() if l.strip().startswith("draw:")], [],
                         "no draw line without the referee's option")
        one = mcp.compact_view(draw_step(1, 0, {**options, "draw": {"op": "draw", "waiting": 1}}))
        self.assertIn("1 potential draw ", line_of(one, "draw:"))

    def test_junk_counts_are_ignored(self):
        for bad in (True, "2", -1, None, 2.5, [1]):
            d = draw_step(bad, bad)
            text = mcp.compact_view(d)
            self.assertNotIn("potential draws", line_of(text, "YOU"), repr(bad))
            self.assertNotIn("potential_draws", mcp.brief_view(d["view"], 0)["players"][0], repr(bad))
        d = draw_step(options={"mode": "priority", "pass": {"op": "pass"}, "draw": "yes"})
        self.assertIn("OPTIONS:", mcp.compact_view(d))


class MinBlockersTest(unittest.TestCase):
    def test_the_count_is_said_on_the_attacker(self):
        self.assertEqual(mcp.flag_words({"cur_min_blockers": 2}), ["can't be blocked except by two or more creatures"])
        self.assertEqual(mcp.flag_words({"cur_min_blockers": 3}), ["can't be blocked except by three or more creatures"])
        self.assertEqual(mcp.flag_words({"cur_min_blockers": 12}), ["can't be blocked except by 12 or more creatures"])
        for quiet in (1, 0, True, "2", None, 2.5):
            self.assertEqual(mcp.flag_words({"cur_min_blockers": quiet}), [], repr(quiet))
        orc = card("c9", "Goblin Raider", creature=True, power=2, toughness=2, rules="")
        rows = [{"id": "c9", "flags": {"cur_min_blockers": 2}}]
        text = mcp.compact_view(decision(theirs=[orc], presentation={"cards": rows}))
        self.assertIn("can't be blocked except by two or more creatures", line_of(text, "Goblin Raider c9"))
        brief = mcp.brief_view(decision(theirs=[dict(orc)], presentation={"cards": rows})["view"], 0)
        self.assertIn("can't be blocked except by two or more creatures", brief["players"][1]["battlefield"][0]["flags"])

    def test_a_card_whose_text_says_it_is_not_told_twice(self):
        printed = "Charging Beast can't be blocked except by two or more creatures."
        beast = card("c4", "Charging Beast", creature=True, power=3, toughness=3, rules=printed)
        text = mcp.compact_view(decision(theirs=[beast], presentation={"cards": [{"id": "c4", "flags": {"cur_min_blockers": 2}}]}))
        self.assertEqual(line_of(text, "Charging Beast c4").count("can't be blocked except by two or more"), 1)


class WaitingEffectsTest(unittest.TestCase):
    SEAT_EFFECTS = [[["Rukh Egg", "Put a Bird token into play at end of turn.", "Rukh Egg"]],
                    [["Berserk", "At the beginning of the next end step, destroy Grizzly Bears if it attacked this turn.",
                      "Berserk"], ["Effect", "Return the creature to its owner's hand at end of turn.", ""]]]

    def test_a_seats_delayed_effects_are_under_its_player(self):
        text = mcp.compact_view(decision(presentation={"seat_effects": self.SEAT_EFFECTS}))
        mine = line_of(text, "waiting effects:")
        self.assertEqual(mine, "  waiting effects: Rukh Egg: Put a Bird token into play at end of turn.")
        lines = text.splitlines()
        theirs = [l for l in lines if l.startswith("  waiting effects:")]
        self.assertEqual(len(theirs), 2, text)
        self.assertIn("Berserk: At the beginning of the next end step, destroy Grizzly Bears", theirs[1])
        self.assertIn("; Effect: Return the creature", theirs[1])
        self.assertLess(lines.index(theirs[0]), lines.index(line_of(text, "OPPONENT")), "yours under YOU")
        self.assertGreater(lines.index(theirs[1]), lines.index(line_of(text, "OPPONENT")), "theirs under OPPONENT")

    def test_the_brief_carries_them(self):
        brief = mcp.brief_view(decision(presentation={"seat_effects": self.SEAT_EFFECTS})["view"], 0)
        self.assertEqual(brief["players"][0]["waiting_effects"], ["Rukh Egg: Put a Bird token into play at end of turn."])
        self.assertEqual(len(brief["players"][1]["waiting_effects"]), 2)
        quiet = mcp.brief_view(decision(presentation={"seat_effects": [[], []]})["view"], 0)
        self.assertNotIn("waiting_effects", quiet["players"][0])

    def test_a_permanents_end_of_turn_destruction_is_on_its_line(self):
        bears = card("c7", "Grizzly Bears", creature=True, power=5, toughness=5, effects=[
            ["Death Effect", "Grizzly Bears is destroyed at end of turn.", "Stone Giant"],
            ["PowerUp Effect", "Grizzly Bears gains +3/+3 until end of turn.", "Giant Growth"]])
        text = mcp.compact_view(decision(mine=[bears]))
        line = line_of(text, "Grizzly Bears c7")
        self.assertIn("Grizzly Bears is destroyed at end of turn (Stone Giant)", line)
        brief = mcp.brief_view(decision(mine=[dict(bears)])["view"], 0)
        self.assertEqual(brief["players"][0]["battlefield"][0]["effects"], [
            "Death Effect: Grizzly Bears is destroyed at end of turn. (Stone Giant)",
            "PowerUp Effect: Grizzly Bears gains +3/+3 until end of turn. (Giant Growth)"])

    def test_the_delta_says_what_moved(self):
        before = mcp.brief_view(draw_step(1, 0)["view"], 0)
        now_d = draw_step(0, 0, seat_effects=self.SEAT_EFFECTS)
        now = mcp.brief_view(now_d["view"], 0)
        delta = mcp.delta_view(before, now)
        mine = [p for p in delta.get("players", []) if p.get("seat") == 0][0]
        self.assertEqual((mine.get("potential_draws"), mine.get("potential_draws_was")), (0, 1))
        self.assertEqual(mine.get("waiting_effects"), ["Rukh Egg: Put a Bird token into play at end of turn."])

    def test_junk_rows_are_ignored(self):
        for bad in (None, "x", [None, None], [["only a title"]], [[1, 2, 3]], [[["a", 5, "b"]], []], {"0": []}):
            d = decision(presentation={"seat_effects": bad}, mine=[card("c1", "Grizzly Bears", creature=True, effects=bad)])
            text = mcp.compact_view(d)
            self.assertNotIn("waiting effects", text, repr(bad))
            self.assertNotIn("effects", mcp.brief_view(d["view"], 0)["players"][0]["battlefield"][0], repr(bad))


class SpendTest(unittest.TestCase):
    def test_a_cast_paid_by_hand_says_what_waits_aside(self):
        options = {"mode": "priority", "announcement": {"name": "Hill Giant", "kind": "spell", "slots": []},
                   "autopay": {"op": "autopay"}, "cancel": {"op": "cancel"},
                   "submit": {"op": "submit", "targets": "...", "hand": "optional; true chooses ..."},
                   "spend": {"op": "spend", "aside": [{"color": 4, "mana": "B", "count": 1},
                                                      {"color": 32, "mana": "C", "count": 2}]}}
        d = decision()
        d["options"] = options
        text = mcp.compact_view(d)
        line = line_of(text, "give back mana set aside:")
        self.assertIn("B1 C2", line)
        self.assertIn('{"op":"spend","color":4,"count":1}', line)
        self.assertIn('{"op":"spend","color":32,"count":2}', line)
        self.assertIn('"hand":true', line_of(text, "choose the mana yourself:"))
        # An older referee says neither: no line for it.
        del options["spend"]
        options["submit"] = {"op": "submit", "targets": "..."}
        plain = mcp.compact_view(d)
        self.assertNotIn("give back mana", plain)
        self.assertNotIn("choose the mana yourself", plain)


class HonestAdviceTest(unittest.TestCase):
    """Every op and optional key the compact text tells a model to send is
    one the real referee takes (DeckLab/referee.gd `DUEL_OPS` and
    `OPTIONAL_KEYS`, read as text — no Godot): the advice cannot run ahead
    of the pipe, nor the pipe drop an op the advice names."""

    REFEREE = Path(__file__).resolve().parent.parent / "DeckLab" / "referee.gd"

    def referee_lists(self) -> tuple[set, dict]:
        import re
        source = self.REFEREE.read_text(encoding="utf-8")
        ops = re.search(r"^const DUEL_OPS := \[(.*?)\]", source, re.S | re.M)
        optional = re.search(r"^const OPTIONAL_KEYS := \{(.*?)\}$", source, re.M)
        self.assertTrue(ops and optional, "the referee's lists are where this test reads them")
        keys = {op: re.findall(r'"(\w+)"', words)
                for op, words in re.findall(r'"(\w+)": \[([^\]]*)\]', optional.group(1))}
        return set(re.findall(r'"(\w+)"', ops.group(1))), keys

    def test_every_op_the_text_names_is_the_referees(self):
        ops, optional = self.referee_lists()
        self.assertTrue({"draw", "spend", "mana_mark"} <= ops)
        self.assertIn("hand", optional.get("submit", []))
        texts = [mcp.compact_view(draw_step(2, 0, {"mode": "priority", "pass": {"op": "pass"},
                                                   "draw": {"op": "draw", "waiting": 2}}))]
        d = decision()
        d["options"] = {"mode": "priority", "announcement": {"name": "Hill Giant", "slots": []},
                        "submit": {"op": "submit", "hand": "..."},
                        "spend": {"op": "spend", "aside": [{"color": 4, "mana": "B", "count": 1}]}}
        texts.append(mcp.compact_view(d))
        import re
        named = set()
        for text in texts:
            named |= set(re.findall(r'"op":"(\w+)"', text))
            for op, body in re.findall(r'\{"op":"(\w+)"((?:,"\w+":[^,}]*)*)', text):
                for key in re.findall(r',"(\w+)":', body):
                    if key in ("hand", "color") and op in optional:
                        self.assertIn(key, optional[op], f"{op} may carry {key}")
        self.assertTrue({"draw", "spend", "submit", "pass", "concede"} <= named, named)
        self.assertEqual(named - ops, set(), "ops the text names that the referee refuses")


if __name__ == "__main__":
    unittest.main()
