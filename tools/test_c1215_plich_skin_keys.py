#!/usr/bin/env python3
"""The skin keys of the duel-screen campaign of 2026-12-15.

One picture and six sounds joined the importer that day, each the 1997
program's own file for a moment the game now shows or sounds:

  life_liched           Duelart/Life_Liched.pic   the Lich Register's ground
  sfx_regen.wav         DuelSounds/Regen.wav      a creature is regenerated
  sfx_control.wav       DuelSounds/Control.wav    control of a permanent is taken
  sfx_fast_effect.wav   DuelSounds/FastFX.wav     an ability that is no mana tap
  sfx_exile.wav         DuelSounds/Destroy.wav    removed from the game
  sfx_color_change.wav  DuelSounds/ChangeC.wav    a colour is changed
  sfx_text_change.wav   DuelSounds/ChangeT.wav    a text is changed

Pinned here: the rows, the import itself from a 1997 tree made for the
test (no art needed on the machine), and the three tables that must know
the picture — the in-game skin builder's recipes, the game's size table
and the catalogue's notes.
"""

import io
import re
import sys
import tempfile
import unittest
import wave
from contextlib import redirect_stdout
from pathlib import Path

HERE = Path(__file__).resolve().parent
ROOT = HERE.parent
sys.path.insert(0, str(HERE))
import import_original as imp  # noqa: E402
import skin_catalogue  # noqa: E402
from test_import_original import (  # noqa: E402
    make_pic, ramp_palette, read_png, tr_palette)

SOUNDS = {
    "sfx_regen.wav": "Regen.wav",
    "sfx_control.wav": "Control.wav",
    "sfx_fast_effect.wav": "FastFX.wav",
    "sfx_exile.wav": "Destroy.wav",
    "sfx_color_change.wav": "ChangeC.wav",
    "sfx_text_change.wav": "ChangeT.wav",
}


def a_wav(seconds: float = 0.1) -> bytes:
    """A short silent WAV in the 1997 duel sounds' own format."""
    out = io.BytesIO()
    with wave.open(out, "wb") as file:
        file.setnchannels(1)
        file.setsampwidth(2)
        file.setframerate(22050)
        file.writeframes(b"\x00\x00" * int(22050 * seconds))
    return out.getvalue()


class TestTheRows(unittest.TestCase):
    def test_the_lich_register_is_the_1997_picture(self):
        self.assertEqual(imp.MANIFEST.get("life_liched"), ["Life_Liched.pic"])

    def test_it_stands_with_the_other_register_grounds(self):
        keys = list(imp.MANIFEST)
        self.assertEqual(keys.index("life_liched"),
                         keys.index("life_panel_green") + 1)

    def test_each_sound_names_the_duels_own_folder_first(self):
        for key, name in SOUNDS.items():
            self.assertEqual(imp.MANIFEST.get(key),
                             ["DuelSounds/" + name, name], key)

    def test_the_two_that_waited_for_an_event_are_still_imported(self):
        self.assertEqual(imp.MANIFEST.get("sfx_counter.wav"),
                         ["DuelSounds/Counter.wav", "Counter.wav"])
        self.assertEqual(imp.MANIFEST.get("sfx_shuffle.wav"),
                         ["DuelSounds/Shuffle.wav", "Shuffle.wav"])

    def test_the_astral_cards_own_sounds_are_not_imported(self):
        # The owner's pick, 2026-12-15: not these. `Aswanjag.wav` stays the
        # lair's sound, which it was before.
        taken = {c.lower() for row in imp.MANIFEST.values() for c in row}
        for name in ("Callgrav", "Faerdrag", "Gembazar", "Necrazar", "Polkamix",
                     "Pandora", "Prsmdrag", "Pwrstrgl", "Orcart", "Catatap",
                     "Whimsy", "Rainbowk"):
            self.assertNotIn("duelsounds/%s.wav" % name.lower(), taken, name)
            self.assertNotIn("%s.wav" % name.lower(), taken, name)

    def test_the_stale_note_about_lich_is_gone(self):
        source = (HERE / "import_original.py").read_text(encoding="utf-8")
        self.assertNotIn("Lich is not in our card pool", source)


class TestTheImport(unittest.TestCase):
    """The importer's own main over a 1997 tree made here."""

    def _tree(self, tmp: str) -> tuple[Path, bytes]:
        root = Path(tmp) / "MagicTG"
        (root / "Duelart").mkdir(parents=True)
        (root / "Duelsounds").mkdir()
        # As the real file: 120x88, no palette of its own, and neither
        # index 0 nor index 255 in it.
        indices = bytes(bytearray(1 + (x * 3 + y) % 235
                                  for y in range(88) for x in range(120)))
        (root / "Duelart" / "Life_Liched.pic").write_bytes(
            make_pic(120, 88, indices))
        (root / "Duelpalall.tr").write_text(tr_palette(ramp_palette()))
        for name in SOUNDS.values():
            (root / "Duelsounds" / name).write_bytes(a_wav())
        return root, indices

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

    def test_the_lich_picture_is_decoded_in_the_duel_palette(self):
        with tempfile.TemporaryDirectory() as tmp:
            root, indices = self._tree(tmp)
            dest = Path(tmp) / "skin"
            log = self._run(root, dest)
            width, height, channels, pixels = read_png(
                (dest / "life_liched.png").read_bytes())
            self.assertEqual((width, height, channels), (120, 88, 4))
            palette = ramp_palette()
            for i, value in enumerate(indices):
                self.assertEqual(pixels[i * 4:i * 4 + 3],
                                 palette[value * 3:value * 3 + 3])
                self.assertEqual(pixels[i * 4 + 3], 255, "opaque all over")
            self.assertNotIn("  - life_liched", log)

    def test_the_six_sounds_are_copied_under_their_keys(self):
        with tempfile.TemporaryDirectory() as tmp:
            root, _ = self._tree(tmp)
            dest = Path(tmp) / "skin"
            self._run(root, dest)
            for key in SOUNDS:
                self.assertEqual((dest / key).read_bytes(), a_wav(), key)

    def test_a_1997_tree_without_them_imports_the_rest(self):
        with tempfile.TemporaryDirectory() as tmp:
            root, _ = self._tree(tmp)
            (root / "Duelart" / "Life_Liched.pic").unlink()
            (root / "Duelsounds" / "Regen.wav").unlink()
            dest = Path(tmp) / "skin"
            log = self._run(root, dest)
            self.assertFalse((dest / "life_liched.png").exists())
            self.assertFalse((dest / "sfx_regen.wav").exists())
            self.assertTrue((dest / "sfx_control.wav").exists())
            self.assertIn("  - life_liched", log)

    def test_manalinks_own_copy_of_a_sound_is_not_taken(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp) / "tree"
            (root / "Program" / "DuelSounds").mkdir(parents=True)
            (root / "Program" / "DuelSounds" / "Regen.wav").write_bytes(a_wav())
            dest = Path(tmp) / "skin"
            self._run(root, dest)
            self.assertFalse((dest / "sfx_regen.wav").exists())


class TestTheTablesThatMustKnowThem(unittest.TestCase):
    def test_the_in_game_skin_builder_has_the_same_rows(self):
        recipes = (ROOT / "game" / "skin_builder" / "skin_recipes.gd").read_text(
            encoding="utf-8")
        self.assertIn('"life_liched": ["Life_Liched.pic"],', recipes)
        for key, name in SOUNDS.items():
            self.assertIn('"%s": ["DuelSounds/%s", "%s"],' % (key, name, name),
                          recipes, key)

    def test_the_game_lays_the_picture_out_at_its_1997_size(self):
        # What makes a picture of twice the size (the hi-res skin's) land in
        # the same place: game/skin.gd's SIZES.
        source = (ROOT / "game" / "skin.gd").read_text(encoding="utf-8")
        block = re.search(r"^const SIZES := \{\n(.*?)^\}", source, re.M | re.S)
        self.assertIsNotNone(block)
        self.assertIn('\t"life_liched": Vector2i(120, 88),\n', block.group(1))

    def test_the_catalogue_has_a_note_for_each(self):
        for key in ["life_liched"] + list(SOUNDS):
            self.assertIsNotNone(skin_catalogue.note_for(key), key)
        section, note = skin_catalogue.note_for("life_liched")
        self.assertEqual(section, "The life panels")
        self.assertIn("Lich", note)
        for word in ("sfx_regen", "sfx_control", "sfx_fast_effect", "sfx_exile",
                     "sfx_color_change", "sfx_text_change"):
            self.assertIn(word, skin_catalogue.note_for("sfx_regen.wav")[1], word)

    def test_the_upscaler_treats_the_picture_as_any_other(self):
        # No special handling wanted: it is drawn, never keyed or measured.
        import upscale_skin
        self.assertIsNone(upscale_skin.exactness("life_liched"))
        self.assertNotIn("life_liched", upscale_skin.DOUBLED)
        self.assertNotIn("life_liched", upscale_skin.TILED)
        self.assertFalse(any("life_liched".startswith(p)
                             for p in upscale_skin.LEFT_ALONE))


if __name__ == "__main__":
    unittest.main()
