#!/usr/bin/env python3
"""Self-test for the MCP player's reading of its own face-down card
(`tools/shandalar_mcp.py`; LAN protocol 39, the follow-up of 2026-12-15).

No Godot and no network. Run from the repo root:
    python3 -m unittest discover -s tools -p 'test_mcp_c1215b_look.py'

The referee names a face-down permanent only in the view of the seat that
controls it: the card's row carries `look`, the card's name, beside the
nameless `name` both seats get (CR 708.5: you may look at face-down
permanents you control). The MCP player read `name` alone, so its own
masked Serra Angel was `Face-down creature c7` everywhere. WHAT THIS HOLDS:

  * the compact text and the brief name the seat's own masked card
    (`Serra Angel (face down) c7`, `look` in the brief), and the other
    seat's stays `Face-down creature`;
  * a `look` is read only off a masked row and only as text — anything
    else from the referee is ignored, never raised on;
  * a target named by the card's own name finds the masked card.
"""

import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import shandalar_mcp as mcp  # noqa: E402
from test_mcp_review_2026_12_05 import card, decision, line_of  # noqa: E402


def masked(ident: str, **more) -> dict:
    return card(ident, "Face-down creature", creature=True, power=2, toughness=2, masked=True, **more)


class LookTest(unittest.TestCase):
    def test_the_seats_own_masked_card_is_named(self):
        mine = masked("c7", look="Serra Angel")
        theirs = masked("c9")
        self.assertEqual(mcp.look_name(mine), "Serra Angel")
        self.assertEqual(mcp.look_name(theirs), "")
        self.assertEqual(mcp._named(mine), "Serra Angel (face down) c7")
        self.assertEqual(mcp._named(theirs), "Face-down creature c9")
        text = mcp.compact_view(decision(mine=[mine], theirs=[theirs]))
        own = line_of(text, "Serra Angel (face down) c7")
        self.assertIn("2/2", own)
        self.assertNotIn("[face-down", own, "the name says it once")
        self.assertIn("[face-down", line_of(text, "Face-down creature c9"))
        self.assertNotIn("Serra Angel", line_of(text, "Face-down creature c9"))

    def test_the_brief_carries_the_look(self):
        view = decision(mine=[masked("c7", look="Serra Angel")], theirs=[masked("c9")])["view"]
        brief = mcp.brief_view(view, 0)
        own = brief["players"][0]["battlefield"][0]
        self.assertEqual((own["name"], own["look"]), ("Face-down creature", "Serra Angel"))
        self.assertNotIn("look", brief["players"][1]["battlefield"][0])

    def test_a_look_is_read_only_off_a_masked_row_and_only_as_text(self):
        open_card = card("c1", "Grizzly Bears", creature=True, power=2, toughness=2, look="Serra Angel")
        self.assertEqual(mcp.look_name(open_card), "", "an open card has its own name")
        self.assertEqual(mcp._named(open_card), "Grizzly Bears c1")
        for bad in (7, True, None, "", ["Serra Angel"], {"name": "Serra Angel"}):
            row = masked("c7", look=bad)
            self.assertEqual(mcp.look_name(row), "", repr(bad))
            self.assertEqual(mcp._named(row), "Face-down creature c7", repr(bad))
        self.assertEqual(mcp._named(None, "c3"), "? c3")

    def test_a_target_named_by_the_cards_name_finds_the_masked_card(self):
        mine = masked("c7", look="Serra Angel", controller=0)
        cards = {"c7": mine, "c2": card("c2", "Hill Giant", controller=1)}
        slot = {"label": "target creature", "min": 1, "max": 1, "targets": [
            {"id": "t0", "label": "Serra Angel (face down) — yours"},
            {"id": "t1", "label": "Hill Giant — opponent's"}]}
        refs = {"t0": "c7", "t1": "c2"}
        self.assertEqual(mcp.resolve_target("Serra Angel", slot, refs, cards, 0), "t0")
        self.assertEqual(mcp.resolve_target("c7", slot, refs, cards, 0), "t0")
        # A referee that sends no handle beside its tokens: the label alone.
        self.assertEqual(mcp.resolve_target("Serra Angel", slot, {}, cards, 0), "t0")
        self.assertEqual(mcp.resolve_target("c7", slot, {}, cards, 0), "t0")
        self.assertEqual(mcp._expected_label(mine, 0), "Serra Angel (face down) — yours")
        self.assertEqual(mcp._expected_label(masked("c9", controller=1), 0), "Face-down creature — opponent's")


if __name__ == "__main__":
    unittest.main()
