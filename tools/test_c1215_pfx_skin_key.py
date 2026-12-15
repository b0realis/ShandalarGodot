#!/usr/bin/env python3
"""The effect card's frame, a skin key of the duel-screen campaign of 2026-12-15.

`Show invisible effects` draws the 1997 effect cards, and the 1997 game
drew them in a frame of their own:

  card_frame_special    Cardart/Cardbk_Special.pic    the yellow frame

Pinned here: the row, the import itself from a 1997 tree made for the
test (no art needed on the machine), and the three tables that must know
the picture — the in-game skin builder's recipes, the game's size table
and the catalogue's notes. A skin without the picture is still a skin:
the game draws the effect card in a flat yellow.
"""

import io
import re
import sys
import tempfile
import unittest
from contextlib import redirect_stdout
from pathlib import Path

HERE = Path(__file__).resolve().parent
ROOT = HERE.parent
sys.path.insert(0, str(HERE))
import import_original as imp  # noqa: E402
import skin_catalogue  # noqa: E402
from test_import_original import (  # noqa: E402
    make_pic, ramp_palette, read_png, tr_palette)

KEY = "card_frame_special"
FILE = "Cardbk_Special.pic"
SIZE = (228, 325)


class TestTheRow(unittest.TestCase):
    def test_the_effect_cards_frame_is_the_1997_picture(self):
        self.assertEqual(imp.MANIFEST.get(KEY), [FILE])

    def test_it_stands_after_the_other_card_frames(self):
        keys = list(imp.MANIFEST)
        self.assertEqual(keys.index(KEY), keys.index("card_frame_land_ice") + 1)

    def test_it_is_decoded_as_the_other_frames_are(self):
        # No palette family, no cutter and no cell table of its own: the
        # generic path the frames beside it go down.
        for table in (imp.PIC_PALETTES, imp.PIC_CELLS, imp.SPR_SHEETS):
            self.assertNotIn(KEY, table)
        self.assertNotIn(KEY, imp.PIC_OPAQUE)
        self.assertNotIn(KEY, imp.PIC_CUT)

    def test_the_stale_note_that_nothing_wears_it_is_gone(self):
        source = (HERE / "import_original.py").read_text(encoding="utf-8")
        self.assertNotIn("`Cardbk_Special.pic` and `Cardbk_Legends.pic`", source)


class TestTheImport(unittest.TestCase):
    """The importer's own main over a 1997 tree made here."""

    def _run(self, root: Path, dest: Path) -> str:
        argv = sys.argv
        sys.argv = ["import_original.py", "--source", str(root),
                    "--dest", str(dest), "--no-videos"]
        log = io.StringIO()
        try:
            with redirect_stdout(log):
                self.assertEqual(imp.main(), 0)
        finally:
            sys.argv = argv
        return log.getvalue()

    def test_the_frame_is_decoded_in_the_duel_palette(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp) / "MagicTG"
            (root / "Cardart").mkdir(parents=True)
            # As the real file: 228x325 and no palette of its own.
            indices = bytes(bytearray(1 + (x * 3 + y) % 235
                                      for y in range(SIZE[1]) for x in range(SIZE[0])))
            (root / "Cardart" / FILE).write_bytes(make_pic(SIZE[0], SIZE[1], indices))
            (root / "Duelpalall.tr").write_text(tr_palette(ramp_palette()))
            dest = Path(tmp) / "skin"
            log = self._run(root, dest)
            width, height, channels, pixels = read_png((dest / (KEY + ".png")).read_bytes())
            self.assertEqual((width, height, channels), (SIZE[0], SIZE[1], 4))
            palette = ramp_palette()
            for i in range(0, len(indices), 997):
                value = indices[i]
                self.assertEqual(pixels[i * 4:i * 4 + 3], palette[value * 3:value * 3 + 3])
                self.assertEqual(pixels[i * 4 + 3], 255)
            self.assertNotIn("  - " + KEY, log)

    def test_a_1997_tree_without_it_still_imports(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp) / "MagicTG"
            root.mkdir()
            (root / "Duelpalall.tr").write_text(tr_palette(ramp_palette()))
            dest = Path(tmp) / "skin"
            self._run(root, dest)
            self.assertFalse((dest / (KEY + ".png")).exists())


class TestTheTables(unittest.TestCase):
    def test_the_skin_builder_knows_the_row(self):
        text = (ROOT / "game" / "skin_builder" / "skin_recipes.gd").read_text(encoding="utf-8")
        self.assertIn('"%s": ["%s"]' % (KEY, FILE), text)

    def test_the_game_knows_its_1997_size(self):
        text = (ROOT / "game" / "skin.gd").read_text(encoding="utf-8")
        found = re.search(r'"%s": Vector2i\((\d+), (\d+)\)' % KEY, text)
        self.assertIsNotNone(found, "game/skin.gd's SIZES names no %s" % KEY)
        self.assertEqual((int(found.group(1)), int(found.group(2))), SIZE)

    def test_the_game_asks_for_it_under_this_name(self):
        text = (ROOT / "game" / "duel" / "effect_cards.gd").read_text(encoding="utf-8")
        self.assertIn('const FRAME_KEY := "%s"' % KEY, text)

    def test_the_catalogue_has_a_note_of_its_own(self):
        section, note = skin_catalogue.note_for(KEY)
        self.assertEqual(section, "Cards")
        self.assertIn("effect card", note)
        self.assertIn("flat yellow", note)
        other = skin_catalogue.note_for("card_frame_red")
        self.assertNotEqual(note, other[1], "the other frames keep their own note")

    def test_the_upscaler_doubles_it_like_any_picture(self):
        import upscale_skin as up
        self.assertFalse(any(KEY.startswith(name) for name in up.LEFT_ALONE))
        self.assertNotIn(KEY, up.DOUBLED)
        self.assertIsNone(up.exactness(KEY), "no keyed cutter reads it")


if __name__ == "__main__":
    unittest.main()
