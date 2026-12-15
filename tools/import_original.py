#!/usr/bin/env python3
"""Import original MicroProse Magic (1997) art into a local skin.

Faithful-graphics layer 3 (docs/duel-screen-design.md §2): the original's
art is copyrighted and NEVER ships in this repo. Owners of the original
game run this importer against their own copy; the game then picks the
skin up at runtime (game/skin.gd) and the 1997 look appears everywhere the
clean fallback skin would otherwise show.

Accepted --source directories (searched recursively, case-insensitive):
  * a genuine 1997 install, and nothing else. The skin is built off the
    player's own copy of the original CD (the owner, 2026-09-09 and again
    2026-10-15: *"Yes remove manalink fallbacks"*, *"remove any s30
    dependency or s30 fallback"*). Every row names the raw 1997 file and
    nothing besides it — no reimplementation's `*.pic.png` conversion, no
    Manalink 3 font, restyle or remastered sound — and that one install
    reaches every key (164/164, the 70 portraits and the coin toss,
    measured against the owner's own `MagicTG` on 2026-10-15). The body
    font is not a key: every player reads the game's own Spectral.
  * with --manalink, ALSO a later Manalink install, for a player with no
    1997 CD (the owner, 2026-10-17: *"Lets have an option for the tool to
    use later manalink install for all assets if user does not have
    original install of 1997!"*). The 1997 rows run first exactly as
    without it; tools/import_manalink.py then answers what is still
    missing from Manalink's own files, each in a shape the game can use.
    Off by default, and a BACKUP for the player's own folder only (the
    owner, 2026-10-17: *"we will never generate or include manalink only
    skin in releases"*): the folder gets `from_manalink.txt`, which the
    release build refuses.
Multiple --source flags may be given; first match per file wins.

--check lists every asset the game can wear, where each would come from
and what is missing, and writes nothing (THE CHECKLIST, at the end).

Default destination: in a checkout, <project>/assets/original (gitignored —
dev builds load it via res://); beside the packaged game, the player's
SKIN FOLDER in Godot's user dir — on Linux
$HOME/.local/share/godot/app_userdata/Shandalar/original_skin — which is
the place Options > Skin names and the default of its `skin_folder` key
(so a player who moved the folder passes --dest). "Use the skin folder
instead of the zip" on that screen then wears these loose files alone.

The MANIFEST below is the single place that maps skin keys (what the game
asks for) to original filenames (what the importer hunts for). Extending
the skin = adding a row here + using the key in game code.

Two steps are CONVERSIONS rather than copies: the two coin-toss movies are
AVIs, which nothing in Python or Godot can read, so they are transcoded
into sprite sheets with whichever of ffmpeg / gst-launch-1.0 is
installed; and the win's movie (`Mtgend.avi`, Indeo 4.1) is converted
into an Ogg Theora `.ogv`, which Godot plays itself, by whichever of them
can encode Theora. The program is DETECTED, never assumed, and its
absence is reported and skipped rather than fatal; `--no-videos` skips
both. See the VIDEOS block and THE WIN'S MOVIE for the whole argument.

Note on raw .PIC/.SPR decoding: BOTH original formats are decoded here
with nothing but the standard library, and since 2026-09-09 that is how
the whole skin arrives — a genuine 1997 install alone now reaches
EVERY key (the owner's goal: *"all art should be available in original
install"*), where before it reached 68 of 163 and the rest waited on
somebody else's `*.pic.png`.

  * `.SPR` (decode_spr) reads the raw `16faces.spr` and finds FIVE
    player faces the community conversion drops, and `Statbutt.spr`.
  * `.PIC` (decode_pic, ported 2026-09-03) reads the LZW+RLE picture
    format. It is what the FIFTY-FIVE enemy faces of `Faces/*.pic`
    needed, and since 2026-09-09 it serves every texture row of the
    MANIFEST as well — see THE RAW 1997 ART, DECODED IN PLACE.

Both formats are from `mp_pic_tools` (Provenance.md Tier 2,
https://github.com/benprew/mp_pic_tools); the code here is a rewrite for
speed and for the standard library, verified byte for byte against it.
Two things that reference does which this does NOT: its `parse_pic98`
reads a SECOND picture format (a `\x00H8\x00` signature, four LZSS
planes) which no file in a Shandalar install uses, and its `.spr` sheet
tiler drops frames — see SPR_SHEETS.
"""

import argparse
import collections
import contextlib
import csv
import io
import os
import datetime
import json
import math
import shutil
import struct
import subprocess
import sys
import tempfile
import zlib
from pathlib import Path

# The family banner and the one version string (tools/tool_banner.py).
# The insert is what lets this tool find it when a PLAYER runs it from
# the flat folder beside the packaged game rather than from a checkout.
sys.path.insert(0, str(Path(__file__).resolve().parent))
import tool_banner  # noqa: E402
import import_manalink  # noqa: E402

TOOL = "import_original.py"
## The tool's name in the half-height box-drawing face the whole family is
## set in (DeckLab/lab_console.gd's WORDMARK is the same font).
WORDMARK = (
    "┬┌┬┐┌─┐┌─┐┬─┐┌┬┐┌─┐┬─┐",
    "││││├─┘│ │├┬┘ │ ├┤ ├┬┘",
    "┴┴ ┴┴  └─┘┴└─ ┴ └─┘┴└─",
)
CAPTION = ("Shandalar 1997 · your own disc", "raw .PIC/.SPR into a skin")

## THE MINI-HELP under the banner (tools/tool_banner.py). --source is
## REQUIRED, so a bare command line is a refusal, and this is what it
## should have said instead. Quoted by EPILOG below, one source for both.
##
## THE PATH IN FRONT OF THE NAME IS ASKED, NOT ASSUMED (2026-09-11), and
## the examples were wrong without it: this file lives in `tools/` in a
## checkout and in a flat folder beside a packaged game, so `python3
## import_original.py` is "No such file or directory" from the repo root
## — where every other example in the project is typed — and `python3
## tools/import_original.py` is the same thing for a player. See
## tool_banner.here_prefix().
WHERE = tool_banner.here_prefix(__file__)
HINT = (
    "python3 %simport_original.py --source /path/to/the/1997/game" % WHERE,
    "python3 %simport_original.py --source /cdrom --dest ./my_skin" % WHERE,
    "python3 %simport_original.py -h      # every flag, and the caveats" % WHERE,
)

EPILOG = """\
%s
    python3 %simport_original.py --source /cdrom --source ~/old-install

The skin needs ONLY your own copy of the original 1997 game: the CD, or
the folder it was installed to. Nothing from a later re-release or from
another project is read — unless you have no 1997 copy and ask for a
Manalink install with --manalink, a backup that takes its files where
they fit, for your own copy only (the folder gets from_manalink.txt, and
no release carries such a skin). --check lists every asset, and where it
would come from, first.

Every --source is searched recursively and case-insensitively, and the
first source that has a file wins, so the CD and the install folder can
be given together. Nothing here is fatal: a key the sources do not hold
is reported and skipped, and the game draws its own fallback for it.

mtg_assets.py is the friendlier front door — it runs this and zips the
result. Use this one to write LOOSE files into a skin folder.

%s
""" % (tool_banner.examples(HINT), WHERE, tool_banner.BANNER_HELP)

# ======================================================= WHERE A SOUND LIVES ==
#
# A CANDIDATE MAY NAME ITS DIRECTORY, and for audio it always does.
#
# `build_index` keys every file by its bare filename AND by every trailing
# piece of its path, so a candidate written `DuelSounds/Button.wav`
# matches only a `Button.wav` that is actually in a `DuelSounds` folder.
# That is not decoration. A 1997 install has THREE files called
# `Button.wav` — `Duelsounds/Button.wav` and `Sound/Button.wav` (75 270
# bytes, the game's own click) and `autoplay/Button.wav` (1 732 bytes,
# 1996-06-13, the CD's Windows AutoPlay blip) — and a flat filename index
# picks whichever one `Path.rglob` happens to reach first, which is
# directory hash order and therefore differs per machine. On the owner's
# install it picked autoplay's, so every button in the duel played a
# 39-millisecond installer blip. Found 2026-09-03; this is the fix.
#
# THE GAME'S OWN FOLDER, AND ONLY IT. `DuelSounds/` and `Sound/` are the
# directories the 1997 executables read (`windows.c:1228` builds
# `DuelSounds\%s`; `deckdll.cpp:2047` builds `Sound\LocMus%d.wav`), so
# they are what the player's copy actually plays. The `Program/DuelSounds/`
# and `Program/Sound/` copies a Manalink 3 SOURCE tree carries (a
# different mastering — `Provenance.md`, the audio) were the fallback
# until 2026-10-15, when the owner ruled the skin is built off the 1997
# install alone: *"Yes remove manalink fallbacks"*. No row names them, and
# because the index still reaches them by their two-part and bare names,
# `is_manalink_sound_copy` refuses them where a candidate is chosen.


def duel_sound(name: str, bare: bool = True) -> list[str]:
    """`DuelSounds/` — the duel's own folder."""
    out = ["DuelSounds/" + name]
    return out + [name] if bare else out


def shell_sound(name: str, bare: bool = True) -> list[str]:
    """`Sound/` — the adventure shell's folder, where all the music is."""
    out = ["Sound/" + name]
    return out + [name] if bare else out


# skin key -> candidate source filenames (checked in order, case-insensitive)
MANIFEST: dict[str, list[str]] = {
    # menus
    "title_background":      ["Title.pic"],
    "menu_background":       ["Menubak.pic"],
    # ------------------------------------------- YOUR TERRITORY BACKGROUND --
    # `@DIALOG_DUELOPTIONS` (UIStrings.txt:598, latin-1 — grep needs -a)
    # ends with `Your &territory background` and NINE choices, which
    # `Duel.hlp`, topic **Dueling Options**, explains are TWO lists:
    # *"The list on the left simply allows you to pick the predominant
    # color of your background. The list on the right includes the
    # different types of background art available for each color. Select
    # one option from each."* Five colours + `Deck color` on the left,
    # `Line drawing` / `Pattern` / `Mana symbols` on the right — and the
    # original stores them as two registry values, `PlayerTerritoryColor`
    # and `PlayerTerritoryType` (both visible in `Program/Magic.exe`'s
    # string table under `Software\MicroProse\Magic: The Gathering\
    # DuelOptions`). So the art is a TRIO per colour, fifteen files, and
    # `Magic.exe` builds their names itself: its string table holds
    # `TERR_BLACK TERR_WHITE TERR_GREEN TERR_BLUE TERR_RED` followed
    # immediately by `pict patt mana` and the format `%s\%s.bmp`
    # (Manalink's patched extension; 1997 shipped `.pic`).
    #
    # ALL FIFTEEN ARE NOW IMPORTED. A CORRECTION, recorded so it is not
    # undone (2026-09-02): the note this file and `docs/ROADMAP.md` used
    # to carry — *"the only copies of the other two in ../shandalar-src
    # are Manalink `.bmp`s"* — was TRUE of `shandalar-src` and IRRELEVANT:
    # all fifteen `Terr_*.pic` are in the 1997 `Duelart/`, and the rows
    # below simply had never been written. (They were first read off s30's
    # conversions; since 2026-09-09 the raw files are decoded, and since
    # 2026-10-15 nothing else is a source.)
    #
    # WHAT EACH OF THE THREE ACTUALLY IS, opened with PIL at 3-8x
    # (2026-09-02) rather than inferred from the `Life_*` trio's comment
    # further down — and two of the three descriptions there do NOT
    # survive at territory size:
    #
    #   `Terr_<c>patt.pic`  A FRAMED PANEL, not a bare wallpaper. Its
    #       field is a seamless damask (white: cherubs and urns; blue: a
    #       violet knot over an orb; black: swans and lyres; red: rosettes;
    #       green: a quilt of leaf tiles), but every one of the five is
    #       ringed by a DECORATIVE BORDER — measured 8px on white, blue,
    #       red and green, and ~20px on black, which carries a corner
    #       ornament (a small square with a star) and a double rule. That
    #       border is why an earlier pass saw "a seam a third of the way
    #       across" when it tiled the file whole: the seam was the frame.
    #       Trim the border and the field tiles perfectly, which is what
    #       `game/duel/territory_ground.gd` does with a NinePatchRect —
    #       border at native size, field tiled inside it.
    #   `Terr_<c>pict.pic`  ONE PICTURE filling the frame, and the
    #       original's word for it is `Line drawing`: white is a frieze of
    #       carved standing angels, blue a winged orb, black a hooded
    #       figure with a lantern meeting a girl on a jetty, green a
    #       sleeping nymph with a bird, and red — the only one in full
    #       colour rather than a monochrome engraving — a dragon breathing
    #       fire over a magenta sea. Never tiled and never stretched out of
    #       shape; it is a picture.
    #   `Terr_<c>mana.pic`  THE MANA SYMBOLS, and it is NOT "a repeat of
    #       that colour's mana symbol" (which is what the `Life_*` comment
    #       below claims for its own trio, and what this one was assumed
    #       to inherit). It is a staggered wallpaper of medallions
    #       carrying ALL FIVE glyphs — sun, dragon, tree, drop, skull —
    #       embossed on speckled stone and tinted to the colour. This is
    #       the grey stone-and-mana-symbol table in the owner's own 1997
    #       screenshot. It carries no decorative border (only the 1px
    #       black edge every converted file has) and tiles as-is.
    #
    # SIZES, measured on the s30 conversions: 381 tall throughout, and
    # either 721 or 888 wide — 888 on Blackpatt, Redpatt, Whitepict,
    # Blackpict and Greenpict, 721 on the other ten. The Manalink `.bmp`
    # restyles are a uniform 735x367 and are not used. Fourteen of the
    # fifteen carry a 1px BLACK edge from the conversion; `Terr_Redpict`
    # is the exception (it is also the only one with a full-colour
    # palette, 92 colours against 7-28 for the rest).
    "duel_pattern_white":    ["Terr_Whitepatt.pic"],
    "duel_pattern_blue":     ["Terr_Bluepatt.pic"],
    "duel_pattern_black":    ["Terr_Blackpatt.pic"],
    "duel_pattern_red":      ["Terr_Redpatt.pic"],
    "duel_pattern_green":    ["Terr_Greenpatt.pic"],
    "duel_picture_white":    ["Terr_Whitepict.pic"],
    "duel_picture_blue":     ["Terr_Bluepict.pic"],
    "duel_picture_black":    ["Terr_Blackpict.pic"],
    "duel_picture_red":      ["Terr_Redpict.pic"],
    "duel_picture_green":    ["Terr_Greenpict.pic"],
    "duel_mana_white":       ["Terr_Whitemana.pic"],
    "duel_mana_blue":        ["Terr_Bluemana.pic"],
    "duel_mana_black":       ["Terr_Blackmana.pic"],
    "duel_mana_red":         ["Terr_Redmana.pic"],
    "duel_mana_green":       ["Terr_Greenmana.pic"],
    # card frames (the in-duel card backgrounds) + the card back
    #
    # THERE IS NO BLANK / PAPER CARD IN THE ORIGINAL'S SET, and the search
    # is finished — recorded here so nobody runs it again (2026-09-01, the
    # proxy pass, which needed one). The whole 1997 card-art set is these
    # 23 `Cardbk_*` frames, the card back, and ten overlays (`Summon`,
    # `Damage`, `Dying`, `WillUntap`, `Target`, `CantTarget`, `Poison`,
    # `Cardcounters`, `Cardsets`, `Manastripes`, `Manasymbols`). Every
    # frame IS a colour — there is no colourless one to stand in for a
    # card we know nothing about. The two near misses, both rejected:
    #   * `Program/CardArt/Blank.png` is a 1x1 TRANSPARENT PIXEL, i.e.
    #     Manalink's "no art here" placeholder — and a `.png` in a
    #     Manalink install is never a 1997 file anyway (Provenance.md).
    #   * `s30/assets/art/blank-card.png` really is a blank paper card
    #     (300x418, tan border, two empty boxes) — but it is s30's OWN
    #     drawing (Tier 3), and it is not among the converted `.pic.png`
    #     files in `s30/assets/art/card/`. That s30 had to draw one is
    #     evidence the original ships none, not permission to use theirs.
    # `game/deck_builder/proxy_face.gd` therefore draws its paper itself,
    # in the era's idiom: the geometry is these frames' own measured
    # regions and the palette is `Cardbk_White`'s pale stone with the
    # colour taken out of it.
    "card_back":             ["Cardback.pic"],
    "card_frame_white":      ["Cardbk_White.pic"],
    "card_frame_blue":       ["Cardbk_Blue.pic"],
    "card_frame_black":      ["Cardbk_Black.pic"],
    "card_frame_red":        ["Cardbk_Red.pic"],
    "card_frame_green":      ["Cardbk_Green.pic"],
    "card_frame_gold":       ["Cardbk_Gold.pic"],
    "card_frame_artifact":   ["Cardbk_Artifact.pic"],
    "card_frame_land_white": ["Cardbk_Whiteland.pic"],
    "card_frame_land_blue":  ["Cardbk_Blueland.pic"],
    "card_frame_land_black": ["Cardbk_Blackland.pic"],
    "card_frame_land_red":   ["Cardbk_Redland.pic"],
    "card_frame_land_green": ["Cardbk_Greenland.pic"],
    # THE SET LAND FRAMES (player report, 2026-11-26: *"Non basic lands
    # like Mishra's Factory, Strip Mine, etc, incorrectly use the Artifact
    # frame"*). The five above are a land by the colour of its mana; these
    # six are a land by the expansion that printed it, for the land that
    # makes colourless mana or none — the key ends in the set's code, which
    # is how `MiniCard.frame_skin_key` asks for it. The 1997 `Info.csv`
    # names each card's set in these files' own words (`Arabian`,
    # `Antiquities`, `Legends`, `Dark`), and colours every land `Grey`.
    # Fallen Empires and Ice Age have a frame and no card in the 1997
    # game; the packs' lands wear them. Not imported, for want of a card
    # to wear it: `Cardbk_Legends.pic`. (`Cardbk_Special.pic` is the
    # effect card's — its own row, below the set land frames.)
    "card_frame_land_arn":   ["Cardbk_Arabiannightsland.pic"],
    "card_frame_land_atq":   ["Cardbk_Antiquitiesland.pic"],
    "card_frame_land_leg":   ["Cardbk_Legendsland.pic"],
    "card_frame_land_drk":   ["Cardbk_Darklandsland.pic"],
    "card_frame_land_fem":   ["Cardbk_Fallenempiresland.pic"],
    "card_frame_land_ice":   ["Cardbk_Iceageland.pic"],
    # THE EFFECT CARD'S FRAME (campaign 2026-12-15, `Show invisible
    # effects`): `Cardbk_Special.pic`, the orange-yellow marble the 1997
    # game drew its effect and damage cards in (`Duel.hlp`: "the temporary
    # yellow cards") — the same 228x325 and the same palette as the frames
    # above. Worn by `EffectCards.FRAME_KEY`; a skin without it draws the
    # effect card in a flat yellow.
    "card_frame_special":    ["Cardbk_Special.pic"],
    # ------------------------------------- THE LIFE REGISTER, BOTH FACES --
    # `Duel.hlp`, topic **Duelist's Face**: *"When the Life Register flips
    # around to show a face, one of two things is the case. Either you have
    # chosen the `Flip to Face` option from the mini-menu, or there is a
    # spell or effect being cast that could target a player."* So the panel
    # has TWO grounds, and the original ships exactly two 120x88 files per
    # colour to be them.
    #
    # WHICH IS WHICH — settled by opening all fifteen `Life_*` files with
    # PIL at 3-4x (2026-09-01), because the earlier reading had both faces
    # of the panel wearing the same picture and the flip would have shown
    # nothing:
    #   `Life_<c>patt.pic`  a seamless REPEAT — the white cherub-and-ruff
    #                       motif, the blue orb, the BLACK SKULL, the red
    #                       rings, the green hedge — i.e. wallpaper, which
    #                       is what a big yellow numeral wants behind it.
    #   `Life_<c>pict.pic`  ONE PICTURE filling the frame: a woman's face
    #                       in cloud (white), a winged merfolk in profile
    #                       (blue), a robed figure with a staff (black), a
    #                       face with flaming hair (red), a green sprout
    #                       (green) — the colour's own duelist, portrait
    #                       -cropped to the register. THE FACE.
    #   `Life_<c>mana.pic`  a repeat of that colour's MANA SYMBOL — black
    #                       is skulls, blue drops, green trees, red
    #                       dragons, white suns, one glyph per file
    #                       (re-checked at 3x, 2026-09-02). The mana
    #                       pool's ground, not the register's. Not
    #                       imported.
    # The `Terr_<c>` trio is the SAME THREE NAMES at territory size and it
    # settles the naming — `patt` is the pattern, `pict` the picture,
    # `mana` the symbols — but it is NOT the same art scaled up, and one
    # of the three differs in kind: `Terr_<c>mana` carries ALL FIVE glyphs
    # in a staggered quilt where `Life_<c>mana` carries only its own. The
    # territory block at the top of this MANIFEST has the full survey.
    #
    # A CORRECTION, recorded so it is not undone: `life_panel_*` used to
    # name `Life_<c>pict`, so the register wore the FACE permanently with
    # the life total written across it. It now names the wallpaper, and the
    # face has its own key below. Swapping these two rows puts the old look
    # back.
    #
    "life_panel_white":      ["Life_Whitepatt.pic"],
    "life_panel_blue":       ["Life_Bluepatt.pic"],
    "life_panel_black":      ["Life_Blackpatt.pic"],
    "life_panel_red":        ["Life_Redpatt.pic"],
    "life_panel_green":      ["Life_Greenpatt.pic"],
    # THE LICH REGISTER (2026-12-15) — `Duel.hlp` has a topic for it: with
    # Lich in play "the Life Register becomes superfluous. In its place, we
    # substitute the Lich Register." `Life_Liched.pic` is its ground, ONE
    # for every colour: 120x88 like the fifteen above, no palette of its
    # own (it takes `DuelPalAll.tr` like them), 68 colours, a rotting skull
    # with lit eyes on black. It has NO one-pixel frame line (the others
    # all carry one in index 0, 412 pixels; this file uses neither index 0
    # nor 255) — the program paints it over the register's own ground,
    # frame and all (`%s\LIFE_liched.pic`, the life window's WM_PAINT in
    # the Magic.exe the Manalink sources patch, 0x49796e). Lich is in the
    # card pool (`cards/sets/2ed/lich.gd`); `game/duel/lich_register.gd`
    # is what wears it. It was surveyed and left out until then, on the
    # stale grounds that the pool had no Lich.
    "life_liched":           ["Life_Liched.pic"],
    # THE DUELIST'S FACE — the register's other side (manual p.119: *"You
    # can right-click on either life register and select Flip to Face if
    # you'd rather see your opponent's face."*).
    #
    # `Program/DuelArt/Face_*.pic` IS NOT THIS ART, and the search for it
    # is finished — do not run it again (surveyed 2026-09-01, twice,
    # independently):
    #
    #  * The five files in the install are **byte-identical to each other**
    #    (one md5, 88f7c83f7dfae9608ea9aa2d8bc43920): a 468x312 RGBA PNG
    #    wearing a `.pic` extension, 83 unique colours and every one of
    #    them achromatic — a flat grey gradient with noise. Manalink's
    #    placeholder, the same restyle-not-original trap the dialog grounds
    #    above warn about. s30 never converted them; there is no
    #    `Face_*.pic.png` anywhere.
    #  * The REAL 1997 `Face_*.pic` does survive, but not as a file: six
    #    240x170 BMPs (White, Blue, Black, Red, Green **and Multi** — the
    #    only Multi duelist in the game, and `Magic.exe`'s own string table
    #    names all six) inside `Mods/Art/Duel_DB Microprose 1997.7z`, which
    #    exists only in `shandalar-src`'s git OBJECT STORE (that checkout is
    #    a `blob:none` partial clone with a sparse working tree). Getting
    #    them out needs `git cat-file` plus a 7z reader, which no tool on a
    #    player's machine is required to have, and four of the six were
    #    colour-reduced to 4bpp by the mod author — `Face_Green` is down to
    #    THREE colours, a flat two-tone dither. Not imported: the route is
    #    fragile and the art that arrives is worse than what is below.
    #  * They are a DIFFERENT asset anyway. 240x170 is not the 120x88 life
    #    register, `Life_*pict` has no Multi, and two 240x170 portraits
    #    side by side is 480px against `Winbk_Versus.pic`'s 500x400 — so
    #    that set is the pre-duel VERSUS portrait pair, not the register's
    #    flip side. If the versus screen ever wants faces, that is the
    #    archive to go back to, and this is the note that says so.
    "duelist_face_white":    ["Life_Whitepict.pic"],
    "duelist_face_blue":     ["Life_Bluepict.pic"],
    "duelist_face_black":    ["Life_Blackpict.pic"],
    "duelist_face_red":      ["Life_Redpict.pic"],
    "duelist_face_green":    ["Life_Greenpict.pic"],
    # Window chrome: the original's beveled sandstone dialog panel (a
    # 9-patch behind every dialog, the duel-opening coin toss included),
    # and the pre-duel Start Duel screen's own backdrop.
    "panel_stone":           ["Winbk_Options.pic"],
    "versus_background":     ["Winbk_Startduel.pic"],
    # The PRE-DUEL SPLASH (500x400): brown marble with two sunken wells at
    # (50, 59) and (281, 59), each 162x192 — measured 2026-09-03, and the
    # numbers `DuelIntro` lays itself out with. s30's own art notes call
    # this file "Player vs opponent splash".
    "versus_splash":         ["Winbk_Versus.pic"],
    # ------------------------------------------------------- 1997 DIALOGS --
    # Every one of these is a DIALOG GROUND with the era's bevel baked
    # into its own edge pixels: a 2-4px highlight along top+left and the
    # same width of shadow along bottom+right, so a 9-patch of that width
    # reproduces the window frame at any size. Measured per file (the
    # numbers live in game/duel/original_dialog.gd PANELS).
    #
    # ALWAYS the 1997 `.pic`. The same-named `.bmp` in a Manalink install
    # is Manalink 3's own flat restyle — WinBk_TellUser.bmp is a plain grey gradient at 900x53
    # where the 1997 .pic is 600x35 of mottled red-brown stone, and
    # WinBk_EndDuel.bmp / WinBk_StartDuelButton*.bmp are likewise flat
    # grey and flat olive. Filename candidates below never name a .bmp —
    # but for `Statwin/`'s own bitmaps, the 1997 wizards' window's (THE
    # WIZARDS' HALL, the one 1997 module that drew from Windows bitmaps).
    #
    # Winbk_Questmana: the mana-question window's DARK GREY STONE, the
    # ground the original puts under a question that must not compete
    # with the card art beside it (our X, library-search and game-over
    # dialogs).
    "panel_dark_stone":      ["Winbk_Questmana.pic"],
    # Winbk_Changetext: the blue celtic-knot ground of the "change word /
    # to" dialog (@DIALOG_CHANGETEXT) — the original's ground for a
    # dialog that asks the player to pick from a LIST.
    "panel_knot":            ["Winbk_Changetext.pic"],
    # Winbk_Endduel: the end-of-duel window's dark blue-and-gold rings.
    # Its bevel is INSET (dark top/left, light bottom/right) — the only
    # sunken window in the set, which is why the duel's last word looks
    # carved rather than raised.
    "panel_end_duel":        ["Winbk_Endduel.pic"],
    # THE 1997 BUTTON, three states (131x36 each). The only generic
    # button art in DuelArt, and the source of the era's button
    # language: a DOUBLE rule — 2px highlight (207,209,209) on top+left
    # and 2px slate shadow (82,111,140) on bottom+right, 3px of speckled
    # face, then the same pair again at 5-6px in, then the face. Normal
    # is raised twice; Depressed inverts BOTH rules; Disabled inverts
    # only the inner one.
    "button_normal":         ["Winbk_Startduelbuttonnormal.pic"],
    "button_pressed":        ["Winbk_Startduelbuttondepressed.pic"],
    "button_disabled":       ["Winbk_Startduelbuttondisabled.pic"],
    # duel chrome: the original's vertical phase bar and graveyard piles
    "phase_bar":             ["Winbk_Phase.pic"],
    # ---------------------------------------------------------- THE COMBAT --
    # Winbk_Phasecombat 164x760 — THE COMBAT BAR (manual p.117, Duel.hlp
    # topic "Combat Bar"): the miniature Phase Bar that REPLACES the Phase
    # Bar for the duration of an attack. Opened with PIL (2026-08-31): it
    # is Winbk_Phase's own 82px [normal | active] pair laid down TWICE —
    # x 0..81 in the opponent's gold, x 82..163 in the player's blue — each
    # column 760 tall so it drops straight into the Phase Bar's slot. Icon
    # cells are 35x40 at x 3 / 44 (+82 for the player) and y 2+41*row.
    # SEVEN icons, at rows 0-5 and row 7 (row 6 is bare stone, the gap
    # before the exit): sword, sword+rays, shield, shield+rays, split
    # shield, sword-through-shield, and the Phase Bar's own mirrored
    # crescent. They line up one-for-one with the last seven
    # @CUECARD_PHASEBAR strings and with Duel.hlp's own list.
    "combat_bar":            ["Winbk_Phasecombat.pic"],
    # Winbk_Attack 888x316 — the COMBAT WINDOW's ground, a field of
    # SKULLS. Like Winbk_Telluser it carries NO bevel of its own (every
    # edge row is plain texture), so the window is RULED by
    # OriginalDialog's own frame routine.
    "attack_panel":          ["Winbk_Attack.pic"],
    # Winbk_Attackmin 39x70 — the MINIMISED Combat window: a dagger on
    # dark green inside a blue rule. 39 wide against a 41-wide Phase Bar
    # column and 70 tall against its ~100px centre band: this is the
    # "window icon in the center area of the Phase Bar" (manual p.126)
    # that restores the window, drawn at 1:1.
    "attack_min":            ["Winbk_Attackmin.pic"],
    # The window's furniture, all IMAGE+MASK pairs (MiniCard.masked_sprite):
    #   Winbk_Attacksword  56x132 -> a 28x132 steel sword, hilt up: the
    #                               ATTACKERS' lane marker
    #   Winbk_Attackshield 44x128 -> a 22x128 green kite shield: the
    #                               BLOCKERS' lane marker
    #   Winbk_Attackbones 777x70  -> a 777x35 strip of bones, split TOP
    #                               image / BOTTOM mask: the window's floor
    "attack_sword":          ["Winbk_Attacksword.pic"],
    "attack_shield":         ["Winbk_Attackshield.pic"],
    "attack_bones":          ["Winbk_Attackbones.pic"],
    # The hand window's title bar, per seat color (s30: drawHandPanel).
    "hand_panel_white":      ["Hand_White.pic"],
    "hand_panel_blue":       ["Hand_Blue.pic"],
    "hand_panel_black":      ["Hand_Black.pic"],
    "hand_panel_red":        ["Hand_Red.pic"],
    "hand_panel_green":      ["Hand_Green.pic"],
    # The sidebar mana-pool panel (s30: drawManaPool).
    "mana_pool_panel":       ["Winbk_Manapool.pic"],
    # Statbutt sprite sheet: 16 x 48px cells. Opened cell by cell
    # (2026-08-31): 0-4 the five mana symbols, then THREE STATES EACH of
    # "WIZ STATS" (5-7), "JOURNAL" (8-10) and "DONE" (11-13), a dark bar
    # (14) and a small square (15). Its neighbours name it: this is the
    # ADVENTURE's button strip, not the duel's, and its DONE is a flat
    # 48x22 grey tile with DARK letters — where the duel's Situation Bar
    # button is bevelled with a pale label. s30 uses cells 11-13 for the
    # duel Done; we use the era's own three-state button art instead
    # (button_normal/pressed/disabled) and keep this sheet for the
    # adventure layer. Its dark-on-light lettering IS our evidence for
    # how the original letters a button face.
    "stat_buttons":          ["Statbutt.spr"],
    # THE ADVENTURE'S WORLD (2026-10-22): every sheet the 1997 world screen
    # draws from — the ground, the coast and edge pieces, the trees and
    # rocks with their ground halves, the roads, the villages, towns and
    # cities, the wizards' domes and castles, the dungeons and lairs, and
    # the hero walking in eight directions with the shadow. The 640 x 480
    # set in `Program/SPR/` (1.3 loads `spr\`, `spr800\` or `spr1024\`
    # by resolution; the larger two are 1.25x and 1.6x). Laid out and
    # painted by SPR_SHEETS / SPR_PALETTES below, each with a `.json`
    # sidecar of its grid and every frame's anchor (WORLD_SHEETS).
    "world_landtile":        ["spr/landtile.spr", "landtile.spr"],
    "world_cstline1":        ["spr/cstline1.spr", "cstline1.spr"],
    "world_land":            ["spr/land.spr", "land.spr"],
    "world_land2":           ["spr/land2.spr", "land2.spr"],
    "world_sland":           ["spr/sland.spr", "sland.spr"],
    "world_sland2":          ["spr/sland2.spr", "sland2.spr"],
    "world_roads":           ["spr/roads.spr", "roads.spr"],
    "world_locatn01":        ["spr/locatn01.spr", "locatn01.spr"],
    "world_locatn02":        ["spr/locatn02.spr", "locatn02.spr"],
    "world_locatn03":        ["spr/locatn03.spr", "locatn03.spr"],
    "world_locatn04":        ["spr/locatn04.spr", "locatn04.spr"],
    "world_locatn05":        ["spr/locatn05.spr", "locatn05.spr"],
    "world_locatn06":        ["spr/locatn06.spr", "locatn06.spr"],
    "world_locatn07":        ["spr/locatn07.spr", "locatn07.spr"],
    "world_castles1":        ["spr/castles1.spr", "castles1.spr"],
    "world_castles2":        ["spr/castles2.spr", "castles2.spr"],
    "world_ego_m":           ["spr/ego_m.spr", "ego_m.spr"],
    "world_ego_f":           ["spr/ego_f.spr", "ego_f.spr"],
    "world_sego_f":          ["spr/sego_f.spr", "sego_f.spr"],
    # (The creatures walking the world, `world_creature_*`, the same grid
    # as the hero's, are added with WORLD_SHEETS below: CREATURE_SHEETS.)
    # THE WORLD SCREEN'S ICONS (2026-10-22, the owner: floating icons
    # "based on old 1997 frame icons"): `Worlds.spr`, which 1.3 loads into
    # its World Magic button bank — twelve icons in four rows (normal, lit,
    # the five active ones pressed, their keys 1-5), then the frame's four
    # menu buttons normal and lit (the deck's spellbook, the map's scroll,
    # the dungeon clues' gate, the hero's faces) and a card, a dagger, an
    # ankh and a skull; and `Amsprite.spr`, the five amulets (white, blue,
    # black, red, green). The frame itself is `world_frame` (PIC_SCREENS).
    "world_magics":          ["worlds.spr"],
    "world_amulets":         ["amsprite.spr"],
    # THE MAP'S AND THE QUEST PANEL'S SHEETS (2026-10-23): `Ttsprite.spr`,
    # the F2 map's terrain diamonds in three looks (frames 0–47: look ·
    # 16 + terrain) and its place icons (48 village, 49 town and city, 50
    # castle; 13 x 20); the quest panel's scroll (`Questnew.spr`), its
    # pendulum clock (`Clocknew.spr`, 8 frames), the sun and the moon
    # (`Sunmoon.spr`, 14) and the days left (`Daysnew.spr`, the numerals
    # 0–5), 67 x 88 each.
    "world_map_tiles":       ["ttsprite.spr"],
    "quest_scroll":          ["questnew.spr"],
    "quest_clock":           ["clocknew.spr"],
    "quest_sunmoon":         ["sunmoon.spr"],
    "quest_days":            ["daysnew.spr"],
    # THE CASTLE AND DUNGEON BOARD'S SHEETS (2026-10-27, part C): what
    # 1.3's board (`DrawCastleDungeonBoard`, dungeonEncounter.c 1149-1401)
    # draws its cells from — in the install's ROOT, not `Spr/`, and with no
    # 800 or 1024 copies. A dungeon wears one of three, drawn at random per
    # entry (`internal_rand(3)`, :176, :264): 1 brown earth, 2 grey
    # cobbles, 3 lava. A castle wears its colour's (the path table from
    # index 2 + colour, :259-261: `Dungeonb/u/g/r/w`), whose frames 48-52
    # are its wizard's five poses (only 49 is ever drawn, :1325).
    # `Dungbutt.spr`: the green-marble frame behind the card in effect
    # (frame 0, :1373-1381; also the adventure duel's card dialog,
    # world_lair_monster_encounter.c:423-443) and the title plaque's left
    # end, repeatable middle and right end (1-3, :271-274, :1180-1200).
    # A tile sheet frame by frame (64 x 64, the floor's diamond in rows
    # 32-63; looked at on all eight sheets): 0-3 the floor with no wall,
    # the +x wall, the -y wall, both (look 0); 4-7, 24-27, 28-31 the same
    # four in looks 1-3 (skeletons, torches, cobwebs); 8 the chest, 9 the
    # scroll, 10 the dice, 11 empty; 12-15 the front walls (none, +y, -x,
    # both) and 16-19 the same for the odd rows — the same pixels in every
    # sheet but the white castle's, whose 16 marks the floor (109 pixels;
    # its 4 and 28 mark the floor too, 139, where every other sheet's
    # floors are one picture: measured 2026-10-27); 20 a solid cell's
    # rock top; 21-23 and 32-47 copies or empty, never drawn;
    # castles only, 48-52 the wizard standing (a baked shadow) and 53-59
    # empty. Laid out by DUNGEON_SHEETS below.
    "dungeon_tiles_1":       ["dungeon1.spr"],
    "dungeon_tiles_2":       ["dungeon2.spr"],
    "dungeon_tiles_3":       ["dungeon3.spr"],
    "dungeon_tiles_black":   ["dungeonb.spr"],
    "dungeon_tiles_blue":    ["dungeonu.spr"],
    "dungeon_tiles_green":   ["dungeong.spr"],
    "dungeon_tiles_red":     ["dungeonr.spr"],
    "dungeon_tiles_white":   ["dungeonw.spr"],
    "dungeon_plaques":       ["dungbutt.spr"],
    # THE ICONS OF THE TOWNS, THE SHOP AND THE ADVENTURE'S OWN SCREENS
    # (2026-12-04, the owner: *"Yes make the skin builder pick up all
    # icons!"*): every sheet and button picture 1.3 loads that no row took
    # before, and the five drafts it never loads. Each is read where 1.3
    # loads it (the 1.3 decompilation, `adventure_main_menu.c`'s
    # `LoadOpeningMenuSpriteResources` unless named), every frame in the
    # file's order, cut by ICON_SHEETS (the sprites) or PIC_CELLS (cells
    # cut out of a picture) below, each beside a `.json` of its grid:
    #   - `Icons.spr` (:216): a town's choices as 24 round pictures of
    #     96 x 72 — 0 the food stall, 1 the forest path (leave), 2 the wise
    #     man's door, 3 the tent (buy cards), 4 the arch of light (edit the
    #     deck); 5-21 scenes 1.3 never draws, 22-23 placeholders;
    #   - `Iconb.spr` (:219-229): the ring each picture stands in and the
    #     word bubble under it, four rows of four — the ring (94 x 56), the
    #     bubble's middle (64 x 20) and its left and right caps (8 x 20) —
    #     in blue, lit, grey and grey lit;
    #   - the card shop (`RunTownBuyCardsScreen`, visitLocation.c
    #     1135-1160):
    #     `Buybuttons.spr`, the card's frame (199 x 273), the title plaque
    #     (132 x 35), the price tag (89 x 35), Done in three states (89 x 35)
    #     and Yes and No in three each (29 x 21); `Smbuybttn.pic`, the shop's
    #     own Done without its word (1997 lettered it, three states at
    #     1 + 90i, 1, 89 x 35, index 0 clear);
    #   - the card lists (`RunCardBrowser`, visitLocation.c 3526-3534):
    #     `Tradbut1.pic`, their Done without its word (three states at
    #     1 + 98i, 1, 97 x 27, index 0 clear); `Buyany.spr`, a Done of the
    #     same size with its word, which no 1.3 code loads;
    #   - the Embark's choices (openingMenu.c): `Menu2-Norm.pic` and
    #     `Menu2-Hi.pic` (:641-647), the four difficulty pictures — the
    #     book, the hat, the crystal ball, the staff — each in its frame of
    #     123 x 93 (at 21, 8 / 108 / 207 / 307 of the 164 x 413 column);
    #     1.3 shows the second, paler, while the pointer is on a
    #     choice (`DrawDifficultyMenuEntry`); and `Menu3-But1.pic` and
    #     `Menu3but.pic` (:835-843), the five colour shields of 70 x 75
    #     (red, white, black, green, blue, top to bottom), the first at
    #     rest, the second pointed at or pressed (`DrawColorMenuEntry`);
    #   - the world screen: `Compnew.spr` (:82), the compass (four frames of
    #     55 x 88); `Asprite.spr` (:105), thirty vignettes of 84 x 68;
    #     `Tsprite2.spr` (:165-175), the 31 x 31 marks of the small map —
    #     six pairs, thirteen more, then six; `Ttsprite.spr` frames 54-74
    #     (:121-136), the map's marks past its tiles (`world_map_tiles`
    #     keeps 0-53): eight of 16 x 16, ten of 23 x 23, then three;
    #   - the stats screen (`RunAdventureStatsMenu`, adventureStats.c
    #     1554-1582): `Statbut1.pic`,
    #     kept WHOLE (640 x 480, index 0 clear), because it holds far more
    #     than 1.3 cuts out of it: 1.3 cut the five colour symbols at
    #     1 + 49i, 76 (48 x 48), the three blank tab plaques in three states
    #     at 1 + 85i, 1 (84 x 24), 1 + 74i, 26 (73 x 24) and 1 + 50i, 51
    #     (49 x 24) — it lettered Wiz Stats, Journal and Done over them —,
    #     the scroll bar at 1, 125 (25 x 161) and its thumb at 27, 125
    #     (15 x 18); the sheet also holds wider plaques, the symbols in grey
    #     and the World Magics' icons in colour and in grey;
    #   - the word boxes: `Dbox.spr` (:207-214, the visits' boxes) and
    #     `Dbox2.spr` (world_lair_monster_encounter.c 1554, the meeting's),
    #     four sets of nine 16 x 16 pieces each;
    #   - the drafts no 1.3 code loads, the quest panel's sheets before
    #     they were redrawn: `Compass.spr` (five of 55 x 87), `Days.spr`
    #     (the numerals 0-5, 15 x 22), `S_Clock.spr` (eight of 67 x 87),
    #     `S_Moon.spr` (sixteen of 67 x 87) and `Scroll.spr` (two of
    #     237 x 116).
    # Not imported: `Gsprite.spr` (:80), one 50 x 38 checker of two colours,
    # a shading pattern, not an icon.
    "town_medallions":       ["Icons.spr"],
    "town_rings":            ["Iconb.spr"],
    "shop_buttons":          ["Buybuttons.spr"],
    "shop_done":             ["Smbuybttn.pic"],
    "list_done":             ["Tradbut1.pic"],
    "shop_any_done":         ["Buyany.spr"],
    "embark_difficulty":     ["Menu2-Norm.pic"],
    "embark_difficulty_lit": ["Menu2-Hi.pic"],
    "embark_shields":        ["Menu3-But1.pic"],
    "embark_shields_pressed": ["Menu3but.pic"],
    "world_compass":         ["Compnew.spr"],
    "world_vignettes":       ["Asprite.spr"],
    "world_minimap_marks":   ["Tsprite2.spr"],
    "world_map_extras":      ["Ttsprite.spr"],
    "hero_stat_plaques":     ["Statbut1.pic"],
    "dialog_box":            ["Dbox.spr"],
    "dialog_box2":           ["Dbox2.spr"],
    "draft_compass":         ["Compass.spr"],
    "draft_days":            ["Days.spr"],
    "draft_clock":           ["S_Clock.spr"],
    "draft_moon":            ["S_Moon.spr"],
    "draft_scroll":          ["Scroll.spr"],
    # THE TITLE MENU'S SPRITE, `Begin.spr` (2026-10-08, the owner: *"Lets
    # import every frame there but we will use only icon for now"*): ALL
    # EIGHTEEN frames, one column of 265x24 cells, top to bottom —
    #    0 Start New Game   1 lit
    #    2 Load Saved Game  3 lit  4 greyed
    #    5 Resume Game      6 lit  7 greyed
    #    8 Set Options      9 lit
    #   10 Exit            11 lit
    #   12 Hall of Fame    13 lit
    #   14-17 the Celtic-knot bullet with its pink gem, at the cell's
    #   left: at rest, hovered (24x24), pressed (22x22 — the 1997 press
    #   sinks it), and dimmed (24x24, the gem dull — a choice that is
    #   not open).
    # Painted with `Menubak.pic`'s palette (SPR_PALETTES), the screen it
    # stands on; `Todpal.tr` turns it to rust. The game reads the bullet
    # (`MenuBullet`, three states: the 22x22 press is kept, not shown);
    # the words are kept for later. No conversion is
    # named: s30's `Begin.spr.png` drops two of the four bullets and
    # paints the rest in the wrong palette.
    "begin_menu":            ["Begin.spr"],
    # The stack window, the message bar, and the enlarged-card window
    # (s30: spellChainBg / messageBg / the examine view).
    "spell_chain_panel":     ["Winbk_Spellchain.pic"],
    "message_panel":         ["Winbk_Telluser.pic"],
    "big_card_panel":        ["Winbk_Bigcard.pic"],
    # The Mana Burn! window's own picture (2026-12-15): a burst of fire,
    # 260x170, the ground dialog 243 of the 1997 game draws its two lines
    # on (game/duel/mana_burn_window.gd). A bare-index file with neither
    # index 0 nor 255 in it, so the duel palette paints every pixel.
    "mana_burn_panel":       ["Winbk_Manaburn.pic"],
    # SURVEYED AND DELIBERATELY NOT IMPORTED (2026-08-31) — opened with
    # PIL, one by one, so the next pass need not guess again:
    #   Winbk_Attackrats.pic      142x210  SIX 71x35 frames (image+mask) of
    #                                      a rat scurrying: the Combat
    #                                      window's live decoration. Pure
    #                                      atmosphere; not built
    #   Winbk_Spellmin.pic         39x70   the MINIMISED spell chain (a
    #                                      wand on green) — the Spell Chain's
    #                                      own window icon. Ours has no
    #                                      minimise yet (duel-todo.md §6.5)
    #   (Winbk_Manaburn.pic, the mana-burn flash, stood here until
    #    2026-12-15: it is `mana_burn_panel` above now.)
    #   Winbk_Questmanaselection   36x57   one grey beveled CELL of the
    #     .pic                             mana-question grid
    #   Winbk_Fireball.pic        545x410  the X-spell dialog's red spiral.
    #                                      Beautiful, but it is a picture
    #                                      the size of a whole window and
    #                                      our X dialog is a two-line
    #                                      question — panel_dark_stone
    #                                      carries it without shouting
    #   Winbk_Phasecombat.pic     164x760  the COMBAT BAR (the phase bar's
    #                                      combat replacement) — a real
    #                                      to-do, docs/duel-todo.md §6.5,
    #                                      but not popup chrome
    # Diagonal mana stripes marking what colours a card can produce,
    # drawn on its hand row (54x126: 6 cells of 54x21, W U B R G C).
    "mana_stripes":          ["Manastripes.pic"],
    # ------------------------------------------- THE SMALL-CARD STATE ART --
    # `@CUECARD_SMALLCARD` (UIStrings.txt:732, latin-1 — grep needs -a)
    # names TEN states a card on the table can be in, and FIVE of them ship
    # as art. All five are IMAGE+MASK pairs in MiniCard.masked_sprite()'s
    # format; every one was opened with PIL before it was wired
    # (thirty-eighth pass) and the sizes/looks are recorded per key.
    #
    # A FOURTH PROVENANCE RULE, and this one bites here specifically:
    # `Program/CardArt/` in a Manalink install is the SAME trap as
    # `Program/DBArt/` — every `*.pic` there is a PNG wearing a `.pic`
    # extension, and it is Manalink's own RESCALE: Summon/Dying are
    # 254x127 where the 1997 file is 194x97, CantTarget/Target 206x103
    # against 130x65 / 122x61, WillUntap 152x76 against 110x59. They are
    # the same drawings, upscaled, and their masks are two-tone
    # silhouettes rather than real alpha. No row names them, and [main]
    # refuses a PNG under a 1997 name, so the rows below take the 1997
    # `Cardart/*.pic` alone (decoded, see THE RAW 1997 ART).
    #
    # The SUMMONING-SICKNESS spiral drawn over a creature's art. 194x97:
    # left half the image, right half its mask (black = opaque). A grey
    # spiral. Cue card: "Summoning sickness".
    "summon_sick":           ["Summon.pic"],
    # Dying 194x97 -> a 97x97 field of SILVER CRACKS spreading across the
    # card, the original's "this dies at the next check" mark. Cue card:
    # "Dying".
    "state_dying":           ["Dying.pic"],
    # CantTarget 130x65 -> a 65x65 ORANGE CIRCLE-SLASH (a no-entry sign).
    # Cue card: "Can't target this".
    "state_cant_target":     ["CantTarget.pic"],
    # WillUntap 110x59 -> a 55x59 BLUE CURVED ARROW (the untap symbol's
    # ancestor). Note the halves are NOT square. Cue card: "This card
    # will untap".
    "state_will_untap":      ["WillUntap.pic"],
    # SURVEYED AND DELIBERATELY NOT IMPORTED — Poison.pic. Reason (1) below
    # was CORRECTED on 2026-09-01 and the pairing with "Damage to player"
    # with it: that cue is @CUECARD_SMALLCARD's, and @CUECARD_LIFE
    # (UIStrings.txt:678) declares eight entries without it, so it is the
    # DAMAGE MARKER's state (docs/duel-todo.md §2.10, §6.20b) and this file
    # is not the marker's art on any evidence we hold. Reason (2) is
    # unaffected and is on its own sufficient:
    # (1) [WRONG, kept so it is not re-derived] "it is a PLAYER state, not
    # a card state — it belongs to the life register"; (2) s30's conversion
    # is 42x26 with an ALL-BLACK right
    # half (one colour, 546/546 px), i.e. a dead mask that decodes to a
    # fully transparent sprite. Only Manalink's 60x30 rescale has a
    # working mask. Whoever builds the poison counter takes that one.
    # The ORIGINAL's own set symbols (DBArt, 40x40) — drawn on a card's
    # type strip. Unlimited (2ed) and the promos have no symbol, exactly
    # as the printed cards don't.
    #
    # THE RAW 1997 FILE LEADS AGAIN (the owner, 2026-09-10), and the
    # reason is INDEPENDENCE rather than looks. For one day these six rows
    # preferred Manalink's `Program/DBArt/` restyle, because its gold
    # glyph read better than the 1997 medallion in the enlarged card's
    # 14x17px symbol box. That argument is gone: the game now draws its
    # OWN six glyphs for every player and reads neither import
    # (`GameSkin.set_icon`), so preferring a reimplementation's art here
    # bought nothing and left the chain reaching for somebody else's
    # drawing. A player who imports their own disc gets their own disc's
    # medallions in their skin folder, and since 2026-10-15 Manalink's are
    # not a candidate at all. Neither is what a card wears.
    "set_icon_atq":          ["Antiquit.pic"],
    "set_icon_arn":          ["ArabNite.pic"],
    "set_icon_past":         ["Astral.pic"],
    "set_icon_drk":          ["Dark.pic"],
    "set_icon_4ed":          ["Fourth.pic"],
    # THE 1997 EXPANSION-SYMBOL STRIP — the sheet the game stamps on CARDS,
    # as opposed to the `set_icon_*` medallions above, which are the Deck
    # Builder's filter buttons. 330x15 = five 66-wide slots, each an image
    # half and a MASK half of 33x15 (measured 2026-09-02, and the mask is
    # the exact complement of the image's ink). Slot order is The Dark,
    # Legends, Arabian Nights, Antiquities, Astral — matched against the
    # named DBArt glyphs at 8x, not read off the 15px strip.
    #
    # Only five sets have one, and that is the printed truth, not a gap:
    # Unlimited, Fourth Edition and the promos carried no expansion symbol,
    # which is why `SetBadges` letters those three instead.
    "card_set_symbols":      ["Cardsets.pic"],
    "set_icon_leg":          ["Legends.pic"],
    # --------------------------------------------------- THE DECK BUILDER --
    # The 1997 Deck Builder was its own module (Program/Deckdll.dll), so
    # there is no C source for it — but its ART survives, and the manual's
    # ch.10 names every region it dresses: the Deck Header, the Showcase,
    # the Deck area, the four Filter groups and the Inventory.
    #
    # A THIRD PROVENANCE RULE, found the hard way (2026-08-31). The .bmp
    # rule above is not enough here: EVERY file in a Manalink install's
    # `Program/DBArt/` is a PNG WEARING A .pic EXTENSION — Manalink 3's own
    # flat restyle, hiding behind the 1997 name. Opened all 37 with PIL:
    # StatBak1 (800x600), FilterBkg (287x486) and InfoBkg (488x405) are
    # FLAT GREY NOISE; DekBar1, DekTit1 and BtnBkg are FLAT GREY GRADIENTS;
    # Bldr01C-05C render the mana glyphs flat black on flat grey. Check the
    # MAGIC BYTES, not the extension ([main] refuses a PNG under a 1997
    # name). The 1997 `Dbart/*.pic` are the art, and they carry the era's
    # palette — Dekbar1's speckle includes (82,111,140), the same slate as
    # the 1997 button shadow above.
    #
    # THE FILTER STRIP, 360x120: a 9x3 grid of 40x40 bevelled stone tiles,
    # each holding a recessed medallion, in three sheets (normal/hover/
    # pressed). NO FILE IS COPIED FOR IT: the normal sheet is ASSEMBLED
    # from the 27 raw `Dbart/*.pic` cells (PIC_SHEETS) and the other two
    # are DERIVED from it (DERIVED_SHEETS, ours) — which is why the three
    # rows below name nothing. s30's `sprite_sheet*.png` stood here until
    # 2026-10-15. The cell->filter map was DECODED, not
    # guessed: Manalink's DBArt icons are the same glyphs RECOLOURED, so
    # each 35x36 DBArt file was rendered beside each cell and matched by
    # shape. Eighteen match exactly, which fixes the grid as
    #   row 0: Ability(eye) Gold(5-dot palette) Antiquities(anvil)
    #          ArabianNights(scimitar) Artifact(chalice) Other(fan of cards)
    #          Astral(comet) BLUE(drop) CastCost(X)
    #   row 1: [lit-X exemplar] Creature(bat) TheDark(crescent) [spare
    #          crescent] FourthEdition(IV) GREEN(tree) BLACK(skull)
    #          Instant(bolt) Interrupt(open hand)
    #   row 2: Land(mountains) Legends(column) Power(sword) Rarity(gem)
    #          RED(dragon) ?(exclamation mark) Enchantment(rising sun)
    #          Toughness(cross-shield) WHITE(sun)
    # The five COLOUR cells are the only ones drawn as a coloured glyph on
    # a BLACK disc, which is what confirms them. This map CORRECTS s30's
    # (edit_deck_filter_ui.go:73-79), which reads (2,7) as Artifact and
    # (1,3) as Sorcery; DBArt puts the chalice on Artifact and the shield
    # on Toughness, and (1,3) is a second crescent moon — a SET medallion.
    #
    # THE 2026-08-31 AUDIT PASS RE-READ THE TWO UNCERTAIN CELLS by
    # rendering every cell's glyph as a black-on-white silhouette beside
    # every DBArt glyph, and moved Sorcery to (0,5) and Enchantment to
    # (2,6). THE SCREENSHOT PASS (same day, later) OVERTURNS BOTH, and
    # this time from a render of the real program rather than from
    # shape-matching. The owner's 1997 screenshot shows the whole filter
    # strip in the original's own order — six colour medallions, then the
    # SEVEN type buttons the manual lists (Land, Artifacts, Creatures,
    # Enchantments, Instants, Interrupts, Sorceries), then the five Other
    # Filters (Casting Cost, Power, Toughness, Ability, Rarity) — and each
    # of the eighteen was cut out and correlated against all 27 cells:
    #   position  4 (Enchantments) -> (1,3), r=0.57, the ringless crescent
    #   position  7 (Sorceries)    -> (2,6), r=0.60
    # Rendered side by side the match is exact, and the discriminator is
    # THE GOLD RING: every SET medallion wears one and no type button
    # does. (1,2) is a crescent WITH the ring — The Dark. (1,3) is the same
    # crescent WITHOUT it — Enchantments. (2,5)'s exclamation mark has the
    # ring, so the audit was right that it is a set (@RESTRICTED) and wrong
    # that Enchantment was ever near it. (0,5), a dark disc closing on a
    # bright bead, is left unassigned again; (1,0) is a lit exemplar of
    # CastCost's X.
    #
    # THE SAME SCREENSHOT FIXES THE FIVE COLOUR CELLS as buttons in their
    # own right — W (2,8), U (0,7), B (1,6), R (2,4), G (1,5), each a
    # coloured glyph on a black disc — and shows that the Colour Filters
    # are these medallions, NOT the big carved Bldr plaques (see
    # `deck_slot_plaques` above).
    #
    # AND IT FIXES WHICH SHEET IS "ON". Every filter in the screenshot is
    # depressed (a fresh screen shows the whole collection), and the mean
    # luminance of its medallions is 122-128 — the NORMAL sheet's 120-127,
    # not the `_pressed` sheet's 62-66. So the original draws an ON filter
    # from `sprite_sheet` and sinks it into the dark `_pressed` sheet when
    # it goes OFF, which is a clean 2:1 luminance split that needs no tint
    # at all. The warm/cool `ON_TINT`/`OFF_TINT` pair the building pass
    # invented to separate the states is therefore retired.
    # game/deck_builder/filter_bar.gd's TYPE_CELL is the live map.
    "filter_icons":          [],
    "filter_icons_hover":    [],
    "filter_icons_pressed":  [],
    # THE DECK-SLOT PLAQUES, 585x200, ASSEMBLED from the ten raw 1997
    # `Dbart/Bldr0*b/c.pic` (PIC_SHEETS; s30's `Bldr_sheet.png` stood here
    # until 2026-10-15, so the row names nothing): 5 cells of 117 x 2 rows
    # of 100. Top row warm
    # brown-gold sandstone, bottom row cool blue slate, each with a mana
    # glyph carved into it. Column order B W R G U (skull, sun,
    # fire-dragon, tree, drop).
    #
    # WHAT THEY ACTUALLY ARE, settled 2026-08-31 by the owner's 1997
    # screenshot of the in-Shandalar Deck screen (scratchpad deckref.png,
    # 1024x768). The earlier passes called these "the colour filter
    # plaques" and put them on the Colour Filter buttons. They are not
    # buttons at all: they are THE DECK AREA'S EMPTY-SLOT WATERMARKS. The
    # screenshot's deck grid is these five cells laid edge to edge and
    # cycling `index = (row * columns + col) % 5`, which is what produces
    # the diagonal drift of tree / drop / skull / sun / dragon across the
    # grid, and a crop of the screenshot next to `Bldr_sheet`'s BOTTOM row
    # is a pixel-for-pixel match — same carving, same slate, same ring.
    #
    # And the two rows pair with the two DECK TILES: the blue-slate row
    # sits on Dektile4 (the navy weave the screenshot's whole screen is
    # tiled with), the warm brown-gold row on Dektile1 (the olive-brown
    # weave s30 uses). One quilt per ground.
    #
    # The Colour Filter buttons in the same screenshot are plain 40x40
    # `sprite_sheet` medallions like every other filter — see the cell map
    # below.
    "deck_slot_plaques":     [],
    # Dektit1 291x73 — the DECK HEADER's slab, veined blue-grey marble in a
    # 2px pale bevel. The manual: "At the top left corner of the screen is
    # the Deck Header box… the title of your deck is displayed."
    "deck_title_slab":       ["Dektit1.pic"],
    # Dekbar1 1006x198 — the INVENTORY's ground ("Along the bottom of the
    # screen, in the Inventory area, is every card you can put into a
    # deck"). A 14-colour 50/50 dither of dark teal (42,83,92) and slate
    # (82,106,111) with NO bevel and NO frame anywhere on its edges: a
    # field to lay a row of cards on, never a widget. s30 uses the same
    # file behind its 1024x180 collection carousel.
    "deck_bar_ground":       ["Dekbar1.pic"],
    # The seamless 32x32 grounds the screen tiles: Dektile1 olive-brown
    # (s30 tiles it over the whole edit-deck screen) and Dektile4 navy
    # slate (its deck area). Both verified tileable by PIL.
    "deck_tile_olive":       ["Dektile1.pic"],
    "deck_tile_slate":       ["Dektile4.pic"],
    # SURVEYED, NOT IMPORTED (2026-08-31):
    #   Program/seedeck.pic       640x480  THE genuine 1997 full-screen deck
    #                                      screen: an X0 container (magic +
    #                                      u16 len + u16 w + u16 h, payload
    #                                      at 8), never converted by s30.
    #                                      Surveyed as undecodable; decode_pic
    #                                      reads it since the RpBits codec
    #                                      (runs, then LSB-first LZW from 9
    #                                      bits) went in — the same codec as
    #                                      the adventure's magicN.map saves.
    #                                      Still not imported. docs/ROADMAP.md
    #                                      carries it
    #   Program/statbak.pic       640x480  same story, M1 container with a
    #                                      768-byte palette at offset 6
    #   ui/Infobar.pic.png        640x480  the era's SCROLLBAR atlas (track,
    #                                      thumb, 3x4 grid of up/down arrows)
    #                                      — real 1997 art, but slicing it
    #                                      wrongly is worse than Godot's own
    #                                      bar styled by OriginalDialog
    #   ui/Tradscrn.pic.png       640x480  the 1997 two-list + card-preview
    #                                      screen. The closest surviving
    #                                      ground to a deck-builder backdrop,
    #                                      but it is the TRADE screen's, and
    #                                      its panes are sized for 640x480.
    #                                      Imported since 2026-10-27 for a
    #                                      castle won (`card_browser`,
    #                                      DUNGEON_PICTURES), not for this
    #   edit_deck/Dekbtn1-3       78x23    the DECK SLOT buttons, `@DECKNUMBERS`
    #                                      "Deck1/Deck2/Deck3". Re-opened with
    #                                      PIL after an earlier pass filed them
    #                                      as "the adventure's, not ours": a
    #                                      light blue-grey stone tile carrying a
    #                                      fan-of-cards glyph AND the numeral,
    #                                      framed by the era's double rule (2px
    #                                      pale 210,234,242 top+left, dark
    #                                      44,48,110 bottom+right, sunken inner
    #                                      panel from 4px in — the same geometry
    #                                      OriginalDialog 9-patches out of
    #                                      Winbk_Startduelbutton*). STILL not
    #                                      imported, and now for a reason from
    #                                      the screenshot rather than a guess:
    #                                      the 1997 deck screen's own command
    #                                      bar does NOT wear this art. Its three
    #                                      slots are plain LETTERED buttons —
    #                                      `Deck1 | Deck2 | * Deck3 *` — so the
    #                                      glyph belongs to some other deck
    #                                      chooser, and using it in the command
    #                                      bar would be less faithful, not more
    #   edit_deck/Statbak1.pic.png 48x48   flat dark-grey noise; no character
    #   edit_deck/Statbak.pic.png  32x32   the same noise at tile size, and
    #                                      likewise characterless — the deck
    #                                      screen's grounds are Dektile1/4
    #   edit_deck/Bkgrnd2.pic.png  16x16   a fine olive-and-tan weave, seamless
    #                                      but far lighter than anything in the
    #                                      screenshot; it is not the deck
    #                                      screen's ground and nothing else on
    #                                      this screen wants a 16px tile
    #   edit_deck/Winbk_Spellchain 139x200 s30 files a copy of the DUEL's spell
    #     .pic.png                         chain panel in its edit_deck folder;
    #                                      already imported as
    #                                      `spell_chain_panel` from DuelArt
    "grave_panel_white":     ["Grave_White.pic"],
    "grave_panel_blue":      ["Grave_Blue.pic"],
    "grave_panel_black":     ["Grave_Black.pic"],
    "grave_panel_red":       ["Grave_Red.pic"],
    "grave_panel_green":     ["Grave_Green.pic"],
    # NO EXILE PLATE EXISTS — surveyed 2026-08-31, do not hunt again.
    #   The 1997 table drew no "removed from the game" pile: the zone was
    #   reached from the graveyard's own right-click menu, @MENU_GRAVEYARD
    #   (UIStrings.txt:901, latin-1 — grep needs -a), whose four lines are
    #   "View the graveyard / View exiled cards / View both antes /
    #   Help...", and Duel.hlp (the shipped help file, 11 Nov 1997) says as
    #   much in words: "You can also right-click on either graveyard ... to
    #   view cards removed from the game." Filename and string searches for
    #   exile/remov/rfg/banish/void across Program/ (DuelArt, DBArt,
    #   CardArt, Exp1Art), the Manalink src/ tree and s30's whole art tree
    #   return Grave_* and the ante SCREEN art (Winbk_Ante 336x500,
    #   Winbk_Antelabel 149x30, duel_ante/Prd*) and nothing else; s30's Go
    #   source has no exile pile either. Our sidebar exile pile is a
    #   deliberate divergence and its empty plate is DERIVED at runtime
    #   from these five files by game/duel/exile_plate.gd.
    # sheets (mana_symbols layout, decoded from the original sheet itself:
    # 19 cells of 18x18 — X, 0..10, W, R, U, B, G, tap — consumed by
    # game/duel/mana_icons.gd)
    "mana_symbols":          ["Manasymbols.pic"],
    # Abilities.pic 22x396 — ONE COLUMN of 18 cells of 22x22, consumed by
    # MiniCard.badge_from_slot. Every cell is a DISC on an opaque black
    # square, so the cell is masked to its inscribed circle before use
    # (measured: across all 18 cells the furthest non-black pixel sits at
    # r=11.068 and the nearest black one at r=11.34, so a cut at
    # r = cell*0.51 = 11.22 separates icon from backdrop exactly).
    # Cell map, read off the sheet at 4x: 0-4 the mana glyphs (tree /
    # dragon / drop / skull / sun), 5-9 the colour PROTECTION shields
    # (green red blue black white), 10 a BROWN shield = protection from
    # ARTIFACTS, 11 a wing = flying, 12 a red foot = trample, 13 a blue
    # cross = banding, 14 sword-and-shield = first strike, 15 a GREEN
    # TRIDENT = regeneration, 16 a pale star = reach.
    # **CELL 17 IS SOLID BLACK** — 484/484 px of (0,0,0,255), one unique
    # colour. s30 maps Menace there (duel.go:1047-1121); the 1997 game had
    # no menace keyword and no icon for it, so that mapping would blit a
    # black square. Do not "complete" the map.
    "ability_icons":         ["Abilities.pic"],
    # Cue card: "Damage: %d". The 1997 `Damage.pic` decodes to 94x20 — a
    # long, needle-thin, dark blood-red blade lying almost flat, which at
    # a 132px card reads as a SCRATCH. Manalink's `Program/CardArt/
    # Damage.pic` (a PNG wearing a `.pic` extension) led this row from
    # 2026-09-09 for legibility; on 2026-10-15 the owner ruled the skin
    # is the 1997 install alone and the game draws ITS OWN dagger for
    # every player (*"we build our own damage dagger just to be
    # independent"*, `MiniCard.ALWAYS_OURS`). So NOTHING READS THIS KEY;
    # the row stays, like the set symbols', so the disc's own file is in
    # the player's skin folder.
    "damage_marker":         ["Damage.pic"],
    # THE COUNTER STONES, Cardcounters.pic — 24x750, ONE COLUMN of 25
    # cells at a 30 px pitch (Magic.exe 0x4d3d20 divides the bitmap's
    # height by 25): rows 0-23 the oval "stone" a permanent's counters
    # wear on the duel table (the oval 22x28 at (1,1) in its cell; index
    # 254 the backdrop around it, 255 the glyph's black ink inside), and
    # ROW 24 the one MASK they all share (254 inside the oval, 255
    # outside). So NOT the side-by-side image+mask pair of the other
    # sprites: CounterMarks.tile() cuts a row and masks it with row 24.
    # Which stone a card gets is the executable's own switch on the csv
    # id (Magic.exe 0x4d4ca0, 27 cards -> 22 stones; the five "standard"
    # counters other cards put down use fixed rows, 0x4d3cc0) — the table
    # is transcribed in game/duel/counter_marks.gd. Raw 1997 file:
    # MagicTG/Cardart/Cardcounters.pic, an X0 container of 1997-07-22,
    # decoded under Duelpalall.tr with 255 transparent, so the mask row's
    # outside loads transparent and the decode measures its own polarity
    # off the corner (the ink is forced back to opaque black in code).
    # The row names the `Cardart/` copy first, path-qualified, and the
    # bare name second. (s30's two `.pic.png` conversions of it were
    # candidates until 2026-10-15.)
    # `Program/CardArt/CardCounters.bmp` is MANALINK's own strip
    # (Provenance.md: a .bmp in the install is never 1997) — not a
    # candidate. Cue cards: "@CUECARD_COUNTERS_<Card>", UIStrings.txt:
    # 745-840, one line per card ("Carrion counters: %d"). Added
    # 2026-09-08 [1997].
    "card_counters":         ["Cardart/Cardcounters.pic", "Cardcounters.pic"],
    # Target.pic 122x61 -> a 61x61 RED CROSSHAIR. ONE FILE, TWO USES: the
    # duel screen's targeting CURSOR (DuelScreen._set_target_cursor takes
    # the image half raw) and the small card's "Is a target" STAMP
    # (MiniCard.STATE_OVERLAYS, via masked_sprite). Imported once under
    # this key — a second key would be a second copy of the same bytes.
    "target_cursor":         ["Target.pic"],
    # ------------------------------------------------- THE 1997 TYPEFACES --
    # BOTH FONTS ARE ON THE 1997 DISC, under the 8.3 names the installer
    # gave them, and until 2026-09-09 this importer asked only for the
    # Manalink-era filenames — so a player whose one source was their own
    # CD got no fonts at all. `Magic.exe`'s string table names EIGHT and
    # they are all in the install: `Magim___.TTF` `Magis___.TTF`
    # `Tt0085m_.TTF` `Tt0127m_.TTF` `Tt0298m_.TTF` `Tt0299m_.TTF`
    # `Tt0300m_.TTF` `Tt0530m_.TTF`.
    #
    # WHICH IS WHICH, read out of each file's own `name` table:
    #   Magim___  MagicMedieval    — BYTE-IDENTICAL to the
    #                                `MagicMedieval.ttf` a Manalink tree
    #                                ships (md5 6d2dac9052); the disc's
    #                                name is the only candidate.
    #   Magis___  MagicSymbols     — the 1997 mana-symbol face. No key
    #                                reads it: our symbols come from
    #                                `Manasymbols.pic`. Left for whoever
    #                                wants type instead of a sheet.
    #   Tt0085m_  CentSchbook BT   (Century Schoolbook Bold)
    #   Tt0127m_  Benguiat Bk BT
    #   Tt0298m_  MPZurich Cn BT   (roman condensed — MicroProse's own
    #   Tt0299m_  MPZurich Cn BT    licensed Zurich, hence the MP)
    #   Tt0300m_  MPZurich Cn BT    (bold condensed)
    #   Tt0530m_  Benguiat BkCn BT
    #
    # AND WHICH THE GAME PUT WHERE, from the original's own font table —
    # `Duelart/Duel.dat`, section `[fonts]`, the file `drawcardlib`'s
    # `cfg_font()` reads (`shandalar-src/src/drawcardlib/config.c:392`,
    # which registers TT0530/TT0127/TT0085/TT0298/TT0299/TT0300 by name):
    #   `fontBigCardText`/`Text2`, `fontSmallCardTitle`, `fontTellUser`,
    #   `fontShellPackLabel` = **MPZurich Cn BT** — the RULES TEXT, the
    #       table card's name and the message strip: the body face.
    #   `fontBigCardTitle`/`Subtitle`, `fontFace`, `fontChat` = Benguiat.
    #   `fontBigCardPT`, `fontDamage`, `fontLife`, `fontShellText` =
    #       CentSchbook BT — the NUMBERS.
    # So the 1997 body face is `Tt0298m_.ttf`. THE TITLE FACE IS THE ONE
    # FONT IMPORTED, by the disc's own name alone (2026-10-15, the owner:
    # *"Yes remove manalink fallbacks"*): the Manalink-era
    # `MagicMedieval.ttf` and `GoudyMedieval-Pre8th.ttf` are not
    # candidates.
    "font_title.ttf":        ["Magim___.ttf"],
    # THERE IS NO `font_body.ttf` ROW, ON PURPOSE. The body face — card
    # text, the log, every dialog — is the project's own SPECTRAL, an open
    # font shipped in the game (`game/art/fonts/`, OFL-1.1), the same for
    # every player whatever skin they import (the owner, 2026-10-15: *"It
    # is an open source font. Thats is very important."*). Neither 1997
    # candidate is imported: `MPZurich Cn BT` (`Tt0298m_.ttf`, the face
    # `Duel.dat` names) is a narrow grey sans the card's auto-fit lands at
    # 15pt, and `MPlantin` — which led this row from 2026-09-09, chosen by
    # looking — was never on the disc, only in a Manalink tree.
    # sounds (the original's Duelsounds/ and Sound/ folders). Keys are
    # what GameSkin.sound() serves; game/duel/duel_audio.gd maps game
    # events to them and game/music_player.gd plays the tunes.
    #
    # ================== THE WHOLE 1997 AUDIO INVENTORY ==================
    # Surveyed 2026-09-02 by walking the enum against the shipped folders
    # AND against the executables' own string tables, so that nobody has
    # to search for these files again.
    #
    # `Duelsounds/` — THE DUEL. `strings Magic.exe` names exactly 69 .wav
    # files, which is WAV_ARTIFACT=0 .. WAV_EXP1_BACKINPACK=68, i.e. the
    # enum up to its own `WAV_HIGHEST_EXE` marker. That is the 1997 duel
    # vocabulary, entire. Everything ABOVE 68 in defs.h (Bloodthirst,
    # Devour, Monstrosity, Evolve, Plus_Counter, Minus_Counter, Mill,
    # Raise_Dead, Bushido, Equip, LifeGain, Transform) is MANALINK's, and
    # `Duelsounds/sounds.txt` credits every one of them to freesound.org
    # or to a re-edit of an adventure sound. `sfx_life_gain` was imported
    # here until 2026-09-02 on that mistake: `WAV_LIFEGAIN = 79` sits
    # ABOVE `WAV_HIGHEST_EXE = 68`, sounds.txt credits it to a freesound
    # choir chord, and nothing ever played it. Do not put it back.
    # `ManaBall.wav`, `Deep.wav` and `Counter.ogg` are in the folder but
    # not in Magic.exe's list either.
    #
    # `Sound/` — THE ADVENTURE SHELL. `strings Shandalar.exe` carries a
    # resource list (`x:sound\...`) naming 60-odd files, and it is where
    # ALL the music lives:
    #   Dueltune.wav          the duel's bed — the ONE tune a duel has,
    #                         and it is TEN SECONDS long (22 050 Hz
    #                         16-bit STEREO: 10.08 s, not the 20 a mono
    #                         reading of the byte count gives)
    #   LocMus0..LocMus19     twenty location tracks, 25-39 s each. The
    #                         deck builder picks one at random and loops
    #                         it (deckdll.cpp:2047, RANDRANGE(1,19) — so
    #                         LocMus0 is the adventure's, not the deck
    #                         builder's). Imported as music_location_N,
    #                         zero included since 2026-09-03.
    #   Tmplmus1.wav          the Temple — terrain slot 19 in that same
    #                         table                      music_temple
    #   B/G/R/U/Wcastle.wav   near a castle, by colour, looped
    #                                                music_castle_<colour>
    #   Dngnduel.wav          NOT dungeon-duel music: a ONE-SHOT stinger
    #                         on the "Exploring the Dungeon...you
    #                         encounter" text (1.3 `dungeonEncounter.c`
    #                         :809)                    sfx_dungeon_duel
    #   Wingame.wav           winning the whole game: LOOPED by 1997 from
    #                         the win's picture through its stats menu
    #                         (`PlayCastleMusic(6)`, dungeonEncounter.c
    #                         1077, 1811-1843, `LoadLoopingSound`) — a bed,
    #                         not the fanfare this note once called it; the
    #                         owner rules it plays ONCE in ours (part C,
    #                         2026-10-27, the end's screens). Out of the
    #                         playlist all the same     music_win_game
    #   Winduel.wav /         the ADVENTURE's beds after a duel won or
    #   Loseduel.wav          lost: 1.3 `PlayDuelMusic` (visitLocation.c
    #                         :2635) LOOPS one of Dueltune, Winduel and
    #                         Loseduel, 1 beside `winbak01.pic`, 2 beside
    #                         `losedul2.pic`. music_win_duel and
    #                         music_lose_duel (2026-10-23, part B), and
    #                         the fallback of the DUEL's own stings, the
    #                         Duelsounds/Shell_* pair, first below. Same
    #                         length, DIFFERENT audio (md5 + cmp).
    #
    # WHAT DATE THESE FILES CARRY, and why the importer says so out loud.
    # The owner's own 1997 install (`../shandalar-xp/MagicTG/`, surveyed
    # 2026-09-03) has NOT ONE audio file dated 1997 in either folder:
    # every `Duelsounds/*.wav` and `Sound/*.wav` in it is dated
    # 2009-03-03, the Manalink patch that overwrote them. The only
    # 1996-97 audio anywhere in that tree is the CD AutoPlay shell's
    # three wavs and the PCM tracks inside `Cointoss_*.avi`,
    # `Mtgend.avi` and `WinSealedTournament.avi`.
    #
    # That does NOT make the sounds fake — 71 of the 91 files in `Sound/`
    # are byte-identical to an independently distributed Manalink 3 tree,
    # `Dueltune.wav` among them — but it does mean the importer must not
    # claim a date it cannot support. `report_audio_dates` below prints
    # the source path and mtime of every sound it took, and names the
    # ones that are later than 1997. See Provenance.md, "The audio".
    #
    # The DECOMPILATION (Tier 2) is where the WHEN of that table comes
    # from, and it is cited by entry address because its function names
    # are machine guesses: `MAGIC.EXE` picks the location track by terrain
    # index (`index % 20`, wrapping to LocMus0) and loops it (entry
    # `004e7f51`); Dueltune / Winduel / Loseduel are one three-entry
    # pointer table behind a single function (entry `004ebfef`) called
    # with 0 on entering a duel, 1 beside `winbak01.pic` and 2 beside
    # `losedul2.pic`; Wingame is case 6 of the castle-victory switch
    # (entry `004ebeeb`). NOTE the decomp has NO `WAV_*` enum at all —
    # every sound call site there passes a bare integer — so defs.h below
    # remains the only NAMED table anyone has.
    #
    # and the adventure's effects: the five World Magic stings a click on
    # a World Magic's icon plays (*wm), the colours' bird and land CALLS
    # (*land*, *bird* — one-shots, not loops), the footsteps
    # (*walkl/*walkr), the click (Button2), the mana link and reward
    # stings (`Manalink.wav` IS 1997: both decompilations play it when a
    # letter quest makes a mana link) and Treasure — imported below as the
    # world's sounds (2026-10-23) — the creatures' cries (Malewiz, Fewiz,
    # Knight, Lord, Djinn, Troll, Wyrm, Dragon, Flying, Archmage),
    # Dsummon and Newsflash, imported with part B (2026-10-23) — the
    # dungeons' Dambloop, Damb1-5, Dice, Scroll and Findcard, imported with
    # part C (2026-10-27) — and, for later, Death, Horse, Wolf and Manaball.
    #
    # `Statscrn.wav` (in the install's root, not `Sound/`) is the wizards'
    # window's sound, played by `Statwin.dll` as the window opens and
    # stopped as it closes (`show_status_window`, statwin main.cpp 1858):
    # sfx_wizards, imported with the window's stills (2026-10-27).
    #
    # THE KEYS ARE THE ORIGINAL'S OWN EVENTS, not our guesses at them.
    # `shandalar-src/src/defs.h:2179-2265` is the 1997 sound enum, with a
    # header saying the constants are "Named identically to their filenames
    # in DuelSounds/", and the call sites in src/functions/ say which event
    # each one belongs to. Two of them are labelled in the source itself
    # and both labels contradicted what we had assumed:
    #   WAV_COUNTER  = 37  // "a counter has been added to a card", not
    #                      // "a spell has been countered"
    #   WAV_DESTROY  = 23  // "This is the rfg sound effect, despite its
    #                      // name" (deck.c:1158)
    # And the five COLOUR files are LAND sounds (the enum groups them under
    # "// Land sounds."), chosen by `play_land_sound_effect`
    # (functions.c:14382-14453) when a land RESOLVES. They were imported
    # here as `sfx_cast_<colour>` until 2026-09-01 and played on every
    # spell cast, which is why casting a Mountain and casting Lightning
    # Bolt used to sound identical. A spell's sound is by card TYPE
    # (engine.c:1784-1802). See duel-todo.md §3.8.
    "sfx_toss.wav":          duel_sound("Toss.wav"),
    # NO BARE FALLBACK — see the note above MANIFEST. An unqualified
    # `Button.wav` in a 1997 tree finds `autoplay/Button.wav`, the CD
    # AutoPlay shell's 39 ms blip, and that is what the duel's buttons
    # played until 2026-09-03.
    "sfx_button.wav":        (duel_sound("Button.wav", bare=False)
                              + shell_sound("Button.wav", bare=False)),
    "sfx_tap.wav":           duel_sound("Tap.wav"),
    "sfx_untap.wav":         duel_sound("Untap.wav"),
    "sfx_summon.wav":        duel_sound("Summon.wav"),
    "sfx_attack.wav":        duel_sound("Attack2.wav"),
    "sfx_block.wav":         duel_sound("Block2.wav"),
    "sfx_damage.wav":        duel_sound("Damage.wav"),
    "sfx_buried.wav":        duel_sound("Buried.wav"),
    # The 1997 death sounds split (the polish pass, 2026-10-28): the 1.3
    # build's `process_killed_card` (SHANDALAR 0x0046dbed) plays WAV_KILL
    # for a creature card, WAV_BURIED for any other permanent, and a
    # sacrifice sounds WAV_SACRFICE where the body is given up
    # (`choose_creature_to_sacrifice`, 0x0049fb64). `DuelAudio.FALLBACK`
    # plays Buried.wav for both where a skin predates these two rows.
    "sfx_kill.wav":          duel_sound("Kill.wav"),
    "sfx_sacrifice.wav":     duel_sound("Sacrfice.wav"),
    "sfx_counter.wav":       duel_sound("Counter.wav"),
    "sfx_draw.wav":          duel_sound("Draw.wav"),
    "sfx_shuffle.wav":       duel_sound("Shuffle.wav"),
    "sfx_discard.wav":       duel_sound("Discard.wav"),
    "sfx_end_turn.wav":      duel_sound("EndTurn.wav"),
    "sfx_life_loss.wav":     duel_sound("LifeLoss.wav"),
    # The dedicated burn cue, not LifeLoss.wav. WAV_MANABURN = 42
    # (defs.h:2230; produce_mana.c:1463-1474). Keep the same installed
    # folder-first policy as the other cues; no original bytes in source.
    "sfx_mana_burn.wav":     duel_sound("ManaBurn.wav"),
    # SIX MORE OF THE PROGRAM'S OWN CUES (2026-12-15), each named for the
    # event its call sites in the Magic.exe the Manalink sources patch say
    # it belongs to (`play_sound_effect` at 0x435f50; `game/duel/
    # duel_audio.gd` has every address). With `sfx_counter` and
    # `sfx_shuffle` above, which were imported and waited for an event:
    #   WAV_REGEN   = 26  a creature is actually regenerated
    #   WAV_CONTROL = 41  control of a permanent is taken
    #   WAV_FASTFX  = 38  every activated ability that is not a mana tap
    #   WAV_DESTROY = 23  a creature card is removed from the game — the
    #                     rfg sound "despite its name" (above); and
    #                     Tormod's Crypt emptying a graveyard
    #   WAV_CHANGEC = 39  a colour is changed (the Laces)
    #   WAV_CHANGET = 40  a text is changed (Magical Hack, Sleight of Mind)
    # A skin made before these rows is silent at those moments, except
    # that a tapping ability keeps the tap sound it had
    # (`DuelAudio.FALLBACK`).
    "sfx_regen.wav":         duel_sound("Regen.wav"),
    "sfx_control.wav":       duel_sound("Control.wav"),
    "sfx_fast_effect.wav":   duel_sound("FastFX.wav"),
    "sfx_exile.wav":         duel_sound("Destroy.wav"),
    "sfx_color_change.wav":  duel_sound("ChangeC.wav"),
    "sfx_text_change.wav":   duel_sound("ChangeT.wav"),
    # `EndPhase.wav` IS DELIBERATELY NOT IMPORTED, and this note is here so
    # that nobody adds it back on the strength of the enum.
    #
    # It is genuine: `WAV_ENDPHASE = 4` (`defs.h:2186`) is the fifth entry
    # of the 1997 duel enum and one of the sixty-nine `.wav` names
    # `Magic.exe` carries, so it is the EXE's own and not Manalink's. A
    # `sfx_phase` key over it existed here for part of 2026-09-03. The
    # owner then settled what a phase should sound like:
    #
    #   "The changing phases or combat phases have no sound by
    #    themselves. Card action and other actions that happen in phases
    #    have sound effects."
    #
    # So every sound this game plays must be traceable to an ACTION, never
    # to the clock, and there is nothing for this file to be played BY.
    # Importing it would only tempt a future pass into wiring it to a step
    # boundary. See `game/audio.gd`, "NOT A PHASE CUE".
    # The DUEL's own win/lose stings are WAV_SHELL_WINDUEL = 45 and
    # WAV_SHELL_LOSEDUEL = 44, i.e. DuelSounds/Shell_WinDuel.wav and
    # Shell_LoseDuel.wav (windows.c:1228-1229 lists the filenames in enum
    # order). Sound/Winduel.wav and Sound/Loseduel.wav are the ADVENTURE
    # shell's copies: the same length and format but genuinely different
    # audio (`cmp` reports ~964k differing bytes), so they are the
    # fallback rather than the first choice.
    "sfx_win.wav":           (duel_sound("Shell_WinDuel.wav", bare=False)
                              + shell_sound("Winduel.wav")),
    "sfx_lose.wav":          (duel_sound("Shell_LoseDuel.wav", bare=False)
                              + shell_sound("Loseduel.wav")),
    # A SPELL sounds like its card TYPE (engine.c:1784-1802, in the
    # resolve path: WAV_SUMMON / WAV_ARTIFACT / WAV_ENCHANT / WAV_INSTANT /
    # WAV_INTERUPT / WAV_SORCERY). Creatures reuse sfx_summon above.
    "sfx_cast_artifact.wav":    duel_sound("Artifact.wav"),
    "sfx_cast_enchantment.wav": duel_sound("Enchant.wav"),
    "sfx_cast_instant.wav":     duel_sound("Instant.wav"),
    "sfx_cast_sorcery.wav":     duel_sound("Sorcery.wav"),
    # 1997 had INTERRUPT as a card type (Counterspell, Power Sink, the
    # Elemental Blasts). We type them all as instants per the modern
    # oracle, so this plays for a spell that COUNTERS — see
    # DuelScreen._cast_sound_key.
    "sfx_cast_interrupt.wav":   duel_sound("Interupt.wav"),
    # A LAND sounds like the COLOURS IT MAKES (play_land_sound_effect,
    # functions.c:14387-14453): colourless -> Grey, one colour -> that
    # colour, two -> the pair's own file. A five-colour land (City of
    # Brass) is SILENT in the original — the Manalink comment at :14446
    # says so while choosing GemBazar for itself, and we keep the 1997
    # silence. Three- and four-colour lands do not exist in this pool.
    #
    # `Grey.wav` IS THE FILE THAT PROVED THE DIRECTORY RULE WAS NEEDED:
    # three copies across the local trees, all 144 464 bytes, all
    # 22 050 Hz mono 16-bit, and THREE different md5s. They are one
    # recording at three gain stagings (Provenance.md, "Three masterings,
    # no original"), and a flat index picked between them at random.
    "sfx_land_grey.wav":        duel_sound("Grey.wav"),
    "sfx_land_white.wav":       duel_sound("White.wav"),
    "sfx_land_blue.wav":        duel_sound("Blue.wav"),
    "sfx_land_black.wav":       duel_sound("Black.wav"),
    "sfx_land_red.wav":         duel_sound("Red.wav"),
    "sfx_land_green.wav":       duel_sound("Green.wav"),
    "sfx_land_white_blue.wav":  duel_sound("WhiteBlue.wav"),
    "sfx_land_blue_black.wav":  duel_sound("BlueBlack.wav"),
    "sfx_land_black_red.wav":   duel_sound("BlackRed.wav"),
    "sfx_land_red_green.wav":   duel_sound("GreenRed.wav"),
    "sfx_land_green_white.wav": duel_sound("WhiteGreen.wav"),
    "sfx_land_white_black.wav": duel_sound("BlackWhite.wav"),
    "sfx_land_black_green.wav": duel_sound("GreenBlack.wav"),
    "sfx_land_green_blue.wav":  duel_sound("GreenBlue.wav"),
    "sfx_land_blue_red.wav":    duel_sound("RedBlue.wav"),
    "sfx_land_red_white.wav":   duel_sound("Whitered.wav"),
    # ============================== MUSIC ==============================
    # TWENTY-SEVEN TRACKS, and until 2026-09-03 this list took twenty.
    #
    # The owner's verdict on what that bought: *"Music in the duel is
    # wrong — now it is repeating a short sample — unacceptable. Check
    # music songs available."* `Dueltune.wav` is TEN SECONDS. Looping it
    # is what the 1997 duel did, and in a ten-minute duel that is sixty
    # repeats of the same bar, with a click on every wrap.
    #
    # So every LOOPABLE BED in `Sound/` is imported now, and
    # [MusicLibrary] plays them as a playlist. The one-shots are still
    # left out of it, because a stinger in a shuffle is a jump-scare:
    # `Dngnduel.wav` (the "you encounter" text, sfx_dungeon_duel). So are
    # the beds that belong to one screen alone — an adventure duel's end,
    # `Winduel.wav`/`Loseduel.wav` (music_win_duel, music_lose_duel), and
    # the whole adventure won, `Wingame.wav` (music_win_game, part C):
    # [MusicLibrary]'s list names its tracks one by one, so a key it does
    # not name stays out.
    #
    # WHAT EACH BED IS, from `MAGIC.EXE` (Tier 2, cited by entry address
    # because the decompilation's function names are machine guesses; the
    # world's choice of tune read again in 1.3 `adventure_input.c` 660–832,
    # 2026-10-23: a village plays LocMus0, a town or city LocMus(k + 1) for
    # its site slot k = slot % 20, k 19 Tmplmus1 — not a temple, the
    # twentieth town tune — and a castle its colour's):
    #   Dueltune       the duel bed; one of a three-entry pointer table
    #                  with Winduel and Loseduel behind entry `004ebfef`,
    #                  called with 0 on entering a duel.
    #   LocMus0..19    the location tracks, picked by terrain index
    #                  (`index % 20`) and looped, at entry `004e7f51`.
    #                  The deck builder takes 1..19 only
    #                  (`deckdll.cpp:2047`, `RANDRANGE(1, 19)`), which is
    #                  why LocMus0 was left out until now; it is a track
    #                  like the others and belongs in a playlist.
    #   Tmplmus1       the Temple — terrain slot 19 of that same table.
    #   [BGRUW]castle  near a castle, by the castle's colour, looped.
    "music_duel.wav":        shell_sound("Dueltune.wav"),
    "music_location_0.wav":  shell_sound("LocMus0.wav"),
    "music_location_1.wav":  shell_sound("LocMus1.wav"),
    "music_location_2.wav":  shell_sound("LocMus2.wav"),
    "music_location_3.wav":  shell_sound("LocMus3.wav"),
    "music_location_4.wav":  shell_sound("LocMus4.wav"),
    "music_location_5.wav":  shell_sound("LocMus5.wav"),
    "music_location_6.wav":  shell_sound("LocMus6.wav"),
    "music_location_7.wav":  shell_sound("LocMus7.wav"),
    "music_location_8.wav":  shell_sound("LocMus8.wav"),
    "music_location_9.wav":  shell_sound("LocMus9.wav"),
    "music_location_10.wav": shell_sound("LocMus10.wav"),
    "music_location_11.wav": shell_sound("LocMus11.wav"),
    "music_location_12.wav": shell_sound("LocMus12.wav"),
    "music_location_13.wav": shell_sound("LocMus13.wav"),
    "music_location_14.wav": shell_sound("LocMus14.wav"),
    "music_location_15.wav": shell_sound("LocMus15.wav"),
    "music_location_16.wav": shell_sound("LocMus16.wav"),
    "music_location_17.wav": shell_sound("LocMus17.wav"),
    "music_location_18.wav": shell_sound("LocMus18.wav"),
    "music_location_19.wav": shell_sound("LocMus19.wav"),
    "music_temple.wav":         shell_sound("TmplMus1.wav"),
    "music_castle_white.wav":   shell_sound("WCastle.wav"),
    "music_castle_blue.wav":    shell_sound("UCastle.wav"),
    "music_castle_black.wav":   shell_sound("BCastle.wav"),
    "music_castle_red.wav":     shell_sound("RCastle.wav"),
    "music_castle_green.wav":   shell_sound("GCastle.wav"),
    # THE WORLD'S SOUNDS (2026-10-23, the owner: *"Soundscape + title
    # music"*), read in 1.3 `adventure_input.c` and `adventure_sound.c`
    # (the soundscape, [WorldSoundscape]): each colour's footsteps, left
    # and right (k black, b blue, g green, r red, w white); each colour's
    # calls — a bird and one or two land calls; the click of the panel's
    # buttons; the five World Magic stings a click on a World Magic's icon
    # plays; the mana link and reward stings of a letter quest; the
    # treasure's.
    "sfx_step_black_left.wav":   shell_sound("Kwalkl.wav"),
    "sfx_step_black_right.wav":  shell_sound("Kwalkr.wav"),
    "sfx_step_blue_left.wav":    shell_sound("Bwalkl.wav"),
    "sfx_step_blue_right.wav":   shell_sound("Bwalkr.wav"),
    "sfx_step_green_left.wav":   shell_sound("Gwalkl.wav"),
    "sfx_step_green_right.wav":  shell_sound("Gwalkr.wav"),
    "sfx_step_red_left.wav":     shell_sound("Rwalkl.wav"),
    "sfx_step_red_right.wav":    shell_sound("Rwalkr.wav"),
    "sfx_step_white_left.wav":   shell_sound("Wwalkl.wav"),
    "sfx_step_white_right.wav":  shell_sound("Wwalkr.wav"),
    "sfx_call_black_bird.wav":   shell_sound("Kbird1.wav"),
    "sfx_call_black_land_1.wav": shell_sound("Kland1.wav"),
    "sfx_call_black_land_2.wav": shell_sound("Kland2.wav"),
    "sfx_call_blue_bird.wav":    shell_sound("Bbird1.wav"),
    "sfx_call_blue_land_1.wav":  shell_sound("Bland1.wav"),
    "sfx_call_blue_land_2.wav":  shell_sound("Bland2.wav"),
    "sfx_call_green_bird.wav":   shell_sound("Gbird1.wav"),
    "sfx_call_green_land_1.wav": shell_sound("Gland1.wav"),
    "sfx_call_red_bird.wav":     shell_sound("Rbird1.wav"),
    "sfx_call_red_land_1.wav":   shell_sound("Rland1.wav"),
    "sfx_call_white_bird.wav":   shell_sound("Wbird1.wav"),
    "sfx_call_white_land_1.wav": shell_sound("Wland1.wav"),
    "sfx_click.wav":             shell_sound("Button2.wav"),
    "sfx_world_magic_black.wav": shell_sound("Blackwm.wav"),
    "sfx_world_magic_blue.wav":  shell_sound("Bluewm.wav"),
    "sfx_world_magic_green.wav": shell_sound("Greenwm.wav"),
    "sfx_world_magic_red.wav":   shell_sound("Redwm.wav"),
    "sfx_world_magic_white.wav": shell_sound("Whitewm.wav"),
    "sfx_mana_link.wav":         shell_sound("Manalink.wav"),
    "sfx_reward.wav":            shell_sound("Reward.wav"),
    "sfx_treasure.wav":          shell_sound("Treasure.wav"),
    # THE CREATURES' CRIES (2026-10-23, part B): 1.3
    # `PlayCreatureEncounterSound` (world_lair_monster_slots.c:281-325)
    # loads one file by the creature's kind (the table's `encounter_type`):
    # 1 Malewiz, 2 Fewiz, 3 Knight, 4 Lord, 5 Djinn, 6 Troll, 7 Wyrm,
    # 8 Dragon, 9 the flyers, 10 Archmage; 11 (the henchmen) is silent. The
    # key is `sfx_cry_` + the file's own name in lower case.
    # [ours: 1997 slip — kind 9 asks for `flyer.wav`, which no install
    # here carries, so the flyers (Nether Fiend, Winged Stallion) were
    # silent; the shipped `Flying.wav` is plainly the one meant.]
    "sfx_cry_malewiz.wav":       shell_sound("Malewiz.wav"),
    "sfx_cry_fewiz.wav":         shell_sound("Fewiz.wav"),
    "sfx_cry_knight.wav":        shell_sound("Knight.wav"),
    "sfx_cry_lord.wav":          shell_sound("Lord.wav"),
    "sfx_cry_djinn.wav":         shell_sound("Djinn.wav"),
    "sfx_cry_troll.wav":         shell_sound("Troll.wav"),
    "sfx_cry_wyrm.wav":          shell_sound("Wyrm.wav"),
    "sfx_cry_dragon.wav":        shell_sound("Dragon.wav"),
    "sfx_cry_flying.wav":        shell_sound("Flying.wav"),
    "sfx_cry_archmage.wav":      shell_sound("Archmage.wav"),
    # THE MEETINGS' AND THE ADVENTURE DUELS' SOUNDS (2026-10-23, part B),
    # each where 1.3 plays it:
    #   Dsummon    a "special" meeting, the one in three whose pre-duel
    #              powers may fire (world_lair_monster_encounter.c:2148),
    #              and two of the dungeon's events (dungeonEncounter.c
    #              :542, :710);
    #   Newsflash  every news flash: a siege begins, a town falls
    #              (world_lair_monster_slots.c:1105, :1171;
    #              visitLocation.c:634);
    #   Aswanjag   the four lair duels (world_lair_monster_encounter.c
    #              :1131-1184) — the DUEL's own folder, `x:Duelsounds\`,
    #              the Aswan Jaguar's sound (WAV_ASWANJAG = 46);
    #   Dngnduel   a dungeon's "you encounter" (dungeonEncounter.c:809);
    #   Winduel /  the beds of an adventure duel won or lost, LOOPED by
    #   Loseduel   `PlayDuelMusic` (visitLocation.c:2635) beside
    #              `winbak01.pic` and `losedul2.pic` — see the music note.
    "sfx_dsummon.wav":           shell_sound("Dsummon.wav"),
    "sfx_newsflash.wav":         shell_sound("Newsflash.wav"),
    "sfx_lair_duel.wav":         duel_sound("Aswanjag.wav"),
    "sfx_dungeon_duel.wav":      shell_sound("Dngnduel.wav"),
    "music_win_duel.wav":        shell_sound("Winduel.wav"),
    "music_lose_duel.wav":       shell_sound("Loseduel.wav"),
    # The wizards' window (F6): the install's root, beside the program
    # that loads `Statwin.dll` (`.\statscrn.wav`).
    "sfx_wizards.wav":           ["Statscrn.wav"],
    # THE DUNGEONS' AND THE END'S SOUNDS (2026-10-27, part C), each where
    # 1.3 plays it (`dungeonEncounter.c`):
    #   Dambloop   the board's bed, LOOPED on channel 100 at volume 80 as
    #              the board opens (:266-268) and again after every duel
    #              that comes back to it (:908-912);
    #   Damb1-5    the cave's noises over the bed, at random waits, never
    #              the same one twice running, Damb5 in bursts of 2-4
    #              (:416-447);
    #   Dice       a dice room entered (:507);
    #   Scroll     a scroll room entered, before its riddle (:539);
    #   Findcard   a dead end that still holds a card (:589) — gold plays
    #              `Treasure.wav` (sfx_treasure) and a wrong riddle
    #              `Dsummon.wav` (sfx_dsummon), both already here;
    #   Wingame    the whole adventure won (see the music note above:
    #              looped by 1997, once in ours).
    # `Statscrn.wav`, the stats screen's loop, is sfx_wizards just above.
    "sfx_dungeon_loop.wav":       shell_sound("Dambloop.wav"),
    "sfx_dungeon_ambience_1.wav": shell_sound("Damb1.wav"),
    "sfx_dungeon_ambience_2.wav": shell_sound("Damb2.wav"),
    "sfx_dungeon_ambience_3.wav": shell_sound("Damb3.wav"),
    "sfx_dungeon_ambience_4.wav": shell_sound("Damb4.wav"),
    "sfx_dungeon_ambience_5.wav": shell_sound("Damb5.wav"),
    "sfx_dice.wav":               shell_sound("Dice.wav"),
    "sfx_scroll.wav":             shell_sound("Scroll.wav"),
    "sfx_find_card.wav":          shell_sound("Findcard.wav"),
    "music_win_game.wav":         shell_sound("Wingame.wav"),
}


# ============================================================ THE MOVIES ==
#
# THE 1997 COIN TOSS WAS NOT AN ANIMATION. IT WAS A MOVIE, and that is why
# no coin art exists anywhere in the asset set to import.
#
# The evidence, from three sources that agree:
#
#  * The decompilation: the toss opens its own dialog and embeds an AVI in
#    it through Win32's MCIWnd control — `MCIWndCreateA(...)` on
#    `COINTOSS_Heads.AVI` / `COINTOSS_Tails.AVI`, with a 10ms poll timer
#    and a 15-second timeout (`DUEL.EXE`, the dialog proc at entry
#    `004492ad`).
#  * `Program/Magic.exe`'s own string table, which holds the dialog tag
#    and its two movies in three consecutive literals:
#        DIALOG_COINFLIP
#        %s\COINTOSS_Tails.AVI
#        %s\COINTOSS_Heads.AVI
#  * `UIStrings.txt:593-596`, where `@DIALOG_COINFLIP` is exactly two
#    strings — `Coin flip results: Heads` and `Coin flip results: Tails`,
#    one caption per movie.
#
# --------------------------------------------------------------------------
# WHY THIS IS THE IMPORTER'S FIRST TRANSCODING STEP, AND NOT A COPY
# --------------------------------------------------------------------------
#
# **THE CODEC IS NOT ONE CODEC — corrected 2026-09-03.** The claim here
# used to be flatly "the 1997 video codec is Indeo Video 4.1", read out of
# the original's own video DLL (`magvid.dll` imports `AVIFileOpenA`,
# `AVIStreamRead`, `AVIStreamReadFormat`, carries `LoadAVI` / `PlayAVI` /
# `StopAVI` / `UnloadAVI`, and holds the fourcc literals `iv41`, `IV41`,
# `iv41j` beside them) and confirmed across the 69 AVIs of a MANALINK
# install: all IV41, 24-bit, 15fps.
#
# The owner's own 1997 CD says otherwise for the file that matters. In
# `MagicTG/Duelart/` — timestamped 1997-01-28, four months before the
# release — `Cointoss_Heads.avi` and `Cointoss_Tails.avi` declare
# **`CRAM`**, which is Microsoft Video 1: an 8x8 RLE-ish codec from 1992
# that every ffmpeg and GStreamer build decodes. The Manalink survey was
# right about the files it looked at and wrong as a general claim; the
# 69 IV41 movies are the ones a 2001+ patch shipped.
#
# WHAT FOLLOWS FROM IT. The decoder is chosen by the FILE, not by us:
# `decodebin` auto-plugs whatever a given AVI declares, so one pipeline
# reads the 1997 coin (CRAM) and the Manalink animations (IV41) alike.
# Indeo 4 is still a wavelet codec nobody should write a Python decoder
# for, and Godot 4 still plays only Ogg Theora — `VideoStreamPlayer` has
# never heard of AVI — so the movie still cannot be read at run time by
# the game, and this step still produces a SPRITE SHEET.
#
# THE CHOICE: an external decoder, DETECTED and never assumed, producing a
# SPRITE SHEET.
#
#  * A sheet is what every other original asset in this project already is
#    — `Manasymbols.pic`, the badge strips, the filter bar, the set icons
#    — so the game plays the movie with the region walk it already knows
#    ([CoinToss]) instead of gaining a video subsystem it has never had.
#  * It removes Theora from the picture. Transcoding to `.ogv` would need
#    the decoder AND a libtheora-enabled encoder, i.e. two things to
#    detect instead of one; frames are frames.
#  * The decoder only ever has to emit RAW RGB, which both candidates do
#    natively, so nothing here depends on a particular filter graph or
#    muxer being compiled in. The PNG is then written from the standard
#    library (`zlib`), so the importer keeps its "stdlib only" promise —
#    Pillow is NOT required.
#
# TWO CANDIDATES, in preference order. `ffmpeg` first: it is the one a
# player is most likely to have and the one that exists on every platform.
# `gst-launch-1.0` second, with `avdec_indeo4` — the same libav decoder
# wearing a GStreamer name, present on most Linux desktops through
# `gstreamer1.0-libav`. If neither is installed the movies are SKIPPED with
# a message naming both, and the game falls back to our own coin animation
# ([method CoinToss.effective_style]) instead of failing.
#
# **NOTHING HERE SHIPS.** The two AVIs exist only in a genuine 1997
# install — they are in no reference tree, checked 2026-09-02 — and the
# sheets this writes land in the same gitignored skin directory as
# everything else.

## skin key -> the original filename, and which caption it belongs to.
VIDEOS: dict[str, list[str]] = {
    "coin_toss_heads": ["COINTOSS_Heads.AVI"],
    "coin_toss_tails": ["COINTOSS_Tails.AVI"],
}

## No sheet may exceed this on either axis. Well inside every renderer's
## texture limit, including the Compatibility one the project targets.
MAX_SHEET = 4096


def read_avi_header(path: Path) -> dict | None:
    """Width, height, frame count, rate and codec fourcc — pure Python.

    Only the RIFF headers are parsed, never the picture data, so this
    answers "what IS this file" even on a machine with no decoder at all.
    `avih` (the main AVI header) carries microseconds-per-frame and the
    total frame count; the video stream's `strf` is a BITMAPINFOHEADER
    whose `biCompression` is the fourcc.
    """
    head = path.read_bytes()[:65536]
    if head[:4] != b"RIFF" or head[8:12] != b"AVI ":
        return None
    main = head.find(b"avih")
    fmt = head.find(b"strf")
    # Both blocks whole, or not a readable AVI: an `avih` tag cut off at
    # the end of the header was a struct.error out of the movie step,
    # which is never fatal (hunt 2026-10-21).
    if main < 0 or fmt < 0 or len(head) < fmt + 48 or len(head) < main + 28:
        return None
    micros, _rate, _pad, _flags, frames = struct.unpack(
        "<IIIII", head[main + 8:main + 28])
    _size, width, height, _planes, bits = struct.unpack(
        "<IiiHH", head[fmt + 8:fmt + 24])
    codec = head[fmt + 24:fmt + 28].decode("latin-1")
    return {
        "width": abs(width), "height": abs(height), "bits": bits,
        "frames": frames, "codec": codec,
        "fps": round(1_000_000 / micros, 4) if micros else 15.0,
    }


def find_decoder() -> tuple[str, str] | None:
    """(program, human name) for the first usable decoder, or None."""
    if shutil.which("ffmpeg"):
        return ("ffmpeg", "ffmpeg")
    gst = shutil.which("gst-launch-1.0")
    if gst:
        try:
            # `decodebin`, not a named decoder: the 1997 files are not all
            # one codec (see the block above — the coin is CRAM and the
            # Manalink-era movies are IV41), and decodebin auto-plugs
            # whichever decoder the file actually needs. Requiring
            # `avdec_indeo4` by name is what made this machine report "no
            # decoder" while holding a perfectly decodable coin toss.
            probe = subprocess.run(["gst-inspect-1.0", "decodebin"],
                                   capture_output=True, timeout=30)
            if probe.returncode == 0:
                return ("gst-launch-1.0", "gst-launch-1.0 (decodebin)")
        except (OSError, subprocess.SubprocessError):
            pass
    return None


def decode_frames(program: str, avi: Path, width: int, height: int) -> bytes:
    """Every frame of `avi` as packed RGB24 at `width` x `height`.

    Raises CalledProcessError / OSError if the decoder fails; the caller
    turns that into a skip rather than a crash.
    """
    if program == "ffmpeg":
        # The `scale` filter runs even at 1:1, so what comes back is
        # always exactly `width` x `height` and the tiler can trust it.
        argv = ["ffmpeg", "-nostdin", "-v", "error", "-i", str(avi),
                "-vf", f"scale={width}:{height}:flags=lanczos",
                "-f", "rawvideo", "-pix_fmt", "rgb24", "-"]
        # `-nostdin` AND a closed stdin: ffmpeg reads the terminal by
        # default, and a decoder that stops to ask a question would wedge
        # the importer — this project has already lost most of a day to a
        # command that could block.
        return subprocess.run(argv, capture_output=True, check=True,
                              timeout=600,
                              stdin=subprocess.DEVNULL).stdout
    # GStreamer will not write raw video to stdout cleanly, so it goes
    # through a temp file. Its raw RGB rows are padded to a multiple of
    # four bytes (`GST_ROUND_UP_4`), which ffmpeg's are not — that padding
    # is stripped below, and getting it wrong is what shears an image.
    with tempfile.TemporaryDirectory() as tmp:
        raw = Path(tmp) / "frames.rgb"
        # EACH ARGV ELEMENT IS ONE TOKEN. `gst_parse_launchv` does not
        # re-split on spaces, so "filesrc location=X" as a single element
        # is a syntax error — the property has to be its own word.
        argv = ["gst-launch-1.0", "-q",
                "filesrc", f"location={avi}", "!", "decodebin", "!",
                "videoconvert", "!", "videoscale", "!",
                f"video/x-raw,format=RGB,width={width},height={height}", "!",
                "filesink", f"location={raw}"]
        subprocess.run(argv, capture_output=True, check=True, timeout=600,
                       stdin=subprocess.DEVNULL)
        padded = raw.read_bytes()
    stride = ((width * 3 + 3) // 4) * 4
    if stride == width * 3:
        return padded
    tight = bytearray()
    for row in range(len(padded) // stride):
        tight += padded[row * stride:row * stride + width * 3]
    return bytes(tight)


def plan_sheet(width: int, height: int, frames: int) -> tuple[int, int, int, int]:
    """cols, rows, frame width, frame height for a sheet inside MAX_SHEET.

    Aims for a roughly SQUARE sheet (cols = sqrt(frames * h / w)), then
    shrinks the frames if that still does not fit. A 1997 AVI is small
    enough that the shrink almost never fires — the surviving ones run
    144x300 to 576x340 — but a 15-second toss at 15fps is 225 frames and
    the arithmetic has to hold anyway.
    """
    for step in range(10):
        scale = 1.0 - step * 0.1
        w = max(1, round(width * scale))
        h = max(1, round(height * scale))
        cols = max(1, min(frames, round(math.sqrt(frames * h / w)) or 1))
        rows = math.ceil(frames / cols)
        if cols * w <= MAX_SHEET and rows * h <= MAX_SHEET:
            return cols, rows, w, h
    raise ValueError("no sheet layout fits %d %dx%d frames"
                     % (frames, width, height))


def write_png(path: Path, width: int, height: int, pixels: bytes,
              alpha: bool = False) -> None:
    """An 8-bit RGB (or, with `alpha`, RGBA) PNG, from the standard
    library and nothing else.

    Filter type 0 on every scanline: the sheets are small, the importer
    runs once, and a filter-free file is one whose correctness can be read
    off this function. `alpha` is what the portraits need — their
    transparency is the sprite's own and has to survive the trip.
    """
    channels = 4 if alpha else 3
    stride = width * channels
    raw = bytearray()
    for y in range(height):
        raw.append(0)
        raw += pixels[y * stride:(y + 1) * stride]

    def chunk(tag: bytes, data: bytes) -> bytes:
        return (struct.pack(">I", len(data)) + tag + data
                + struct.pack(">I", zlib.crc32(tag + data) & 0xFFFFFFFF))

    path.write_bytes(
        b"\x89PNG\r\n\x1a\n"
        + chunk(b"IHDR", struct.pack(">IIBBBBB", width, height, 8,
                                     6 if alpha else 2, 0, 0, 0))
        + chunk(b"IDAT", zlib.compress(bytes(raw), 9))
        + chunk(b"IEND", b""))


def tile_frames(rgb: bytes, cols: int, rows: int, w: int, h: int,
                frames: int) -> bytes:
    """Lay `frames` RGB frames out ROW-MAJOR on one sheet.

    Row-major is the order `CoinToss.video_frame_rect` reads them back in;
    the two must not drift apart.
    """
    sheet = bytearray(cols * w * rows * h * 3)
    sheet_stride = cols * w * 3
    frame_stride = w * 3
    for index in range(frames):
        col, row = index % cols, index // cols
        base = index * frame_stride * h
        for y in range(h):
            dst = (row * h + y) * sheet_stride + col * frame_stride
            src = base + y * frame_stride
            sheet[dst:dst + frame_stride] = rgb[src:src + frame_stride]
    return bytes(sheet)


def _decode_to_fit(program: str, path: Path, w: int,
                   h: int) -> tuple[bytes, int, int, int, int, int]:
    """(rgb, frames, cols, rows, frame width, frame height): `path`
    decoded at a size whose sheet fits MAX_SHEET.

    The decoder is the authority on how many frames there ACTUALLY are;
    an AVI header's count and its stream have been known to disagree, and
    trusting the header would tile garbage. So the grid is re-planned
    against the decoded count — and WHEN THAT RE-PLAN SHRINKS THE FRAMES
    THE MOVIE IS DECODED AGAIN AT THE NEW SIZE (bug pass 2026-10-03). It
    used to tile the RGB decoded at the old size as if it were the new
    one: every frame after the first sheared, and the JSON named a frame
    size the pixels never had. A re-plan only ever shrinks, so this
    settles in a pass or two; ValueError when it does not, or when the
    decoder produced nothing.
    """
    for _attempt in range(4):
        rgb = decode_frames(program, path, w, h)
        frames = len(rgb) // (w * h * 3)
        if frames <= 0:
            raise ValueError("no frames came out")
        cols, rows, fit_w, fit_h = plan_sheet(w, h, frames)
        if (fit_w, fit_h) == (w, h):
            return rgb, frames, cols, rows, w, h
        w, h = fit_w, fit_h
    raise ValueError("the frame size would not settle (last tried %dx%d)"
                     % (w, h))


def import_videos(index: dict[str, Path], dest: Path) -> None:
    """Transcode each original AVI into `<key>.png` + `<key>.json`.

    Never fatal: a missing movie, a missing decoder or a decoder that
    fails all leave the sheets absent, and the game presents the toss with
    its own animation instead.
    """
    wanted = {key: index[name.lower()]
              for key, names in VIDEOS.items()
              for name in names if name.lower() in index}
    if not wanted:
        print("\nno original movies found "
              "(COINTOSS_*.AVI ship only with the 1997 game) — "
              "the coin toss will use our own animation")
        return

    decoder = find_decoder()
    if decoder is None:
        print("\nfound %d original movie(s) but NO DECODER."
              % len(wanted))
        for key, path in sorted(wanted.items()):
            header = read_avi_header(path) or {}
            print("  %-18s %s (%s)" % (key, path.name,
                                       header.get("codec", "unknown codec")))
        # THE CODEC LINE WAS WRONG FOR A YEAR. These were called Indeo
        # 4.1 everywhere, including here, and the advice that followed
        # named `avdec_indeo4` — a decoder that cannot open them. The
        # header says CRAM (Microsoft Video 1); `decodebin` auto-plugs the
        # right one, which is why the pipeline works and the message did
        # not. Corrected 2026-09-04 against the files' own headers.
        print("  These are %s, which neither Python nor Godot can\n"
              "  decode. Install ffmpeg (any platform) or\n"
              "  gstreamer1.0-libav (which brings gst-launch-1.0), then\n"
              "  run this importer again. Until then the coin toss uses\n"
              "  our own animation, which needs nothing."
              % ", ".join(sorted({(read_avi_header(p) or {}).get("codec",
                                  "an unknown codec")
                                  for p in wanted.values()})))
        return

    program, label = decoder
    print("\nmovies (decoding with %s):" % label)
    for key, path in sorted(wanted.items()):
        header = read_avi_header(path)
        if header is None:
            print("  %-18s SKIPPED — not a readable AVI: %s" % (key, path))
            continue
        # A first pass only to settle the DECODE size — the frames may
        # need shrinking to fit a sheet, and the decoder has to be told
        # before it starts. The grid itself is re-planned below, against
        # the frame count the decoder actually produced.
        try:
            # Inside the try: a frame count no sheet can hold is this
            # movie skipped, not the import ended (hunt 2026-10-21).
            _, _, w, h = plan_sheet(header["width"], header["height"],
                                    max(1, header["frames"]))
            rgb, frames, cols, rows, w, h = _decode_to_fit(program, path, w, h)
        except (OSError, subprocess.SubprocessError, ValueError) as err:
            print("  %-18s SKIPPED — %s could not decode %s (%s): %s"
                  % (key, program, path.name, header["codec"], err))
            continue
        sheet = tile_frames(rgb, cols, rows, w, h, frames)
        write_png(dest / (key + ".png"), cols * w, rows * h, sheet)
        (dest / (key + ".json")).write_text(json.dumps({
            "cols": cols, "rows": rows, "frames": frames,
            "frame_width": w, "frame_height": h, "fps": header["fps"],
            "source": path.name, "codec": header["codec"],
            "decoder": label,
        }, indent=1) + "\n", encoding="utf-8")
        print("  %-18s <- %s  (%d frames, %dx%d, %s, %gfps -> %dx%d sheet)"
              % (key, path, frames, w, h, header["codec"], header["fps"],
                 cols * w, rows * h))


# ======================================================= THE WIN'S MOVIE ==
#
# `Mtgend.avi` (1997-02-19, the install's root): the movie 1.3 plays the
# moment Arzakon falls, through `Statwin.dll` (ordinal 2,
# `PlayStatWinMovie`, dungeonEncounter.c 1845-1853, placed at 1064-1069).
# Indeo 4.1 (`IV41`), 576 x 340, 278 frames at 15 fps, with 8-bit stereo
# PCM at 22 050 Hz — 18.53 s, picture and sound alike.
#
# NOT A SHEET, A THEORA FILE (the owner, 2026-10-27, part C: *"Convert
# it"* — skippable by a click, quietly skipped where a device cannot play
# it). The coin toss's way above would have to halve every frame to fit a
# 4096 sheet (a 13 x 22 grid of 288 x 170, some 56 MB of texture) and
# carry its sound apart. Godot plays Ogg Theora itself (`VideoStreamPlayer`
# with a `VideoStreamTheora`), so the movie is CONVERTED, picture and sound
# in one `.ogv`, by the player's own encoder: ffmpeg with `libtheora` (and
# `libvorbis`, or its own `vorbis` encoder) first, `gst-launch-1.0` with
# `theoraenc`, `vorbisenc` and `oggmux` second. Detected, never assumed;
# without one the movie is skipped with a notice, and the win goes on
# without it — as 1997's did without `Statwin.dll` (:1847-1852).
#
# THE SPIKE (2026-10-27, Godot 4.7.2, the Compatibility renderer):
# `ffmpeg -c:v libtheora -q:v 7 -c:a libvorbis -q:a 4` makes 6.4 MB of
# Indeo into 1.07 MB of Theora, 576 x 340, 15 fps, 18.53 s, and a
# `VideoStreamTheora` whose `file` is the path plays it from res://, from
# an absolute path outside the project, from user://, and from a skin zip
# mounted at res://skin/ whether the entry is stored or deflated (as
# tools/mtg_assets.py zips a skin) — headless too, its clock running.
# Still to try on a device: the web build and the Quest.
#
# WHERE THE GAME FINDS IT: `win_movie.ogv` at the top of the skin, beside
# the pictures — `GameSkin.movie("win_movie")` gives a `VideoStreamTheora`
# of it in the skin worn, which the end's screen plays
# (`AdventureFinale`, part C stage C2).
## skin file -> the 1997 movie it is converted from.
THEORA_MOVIES: dict[str, list[str]] = {"win_movie.ogv": ["Mtgend.avi"]}
## ffmpeg's quality steps: Theora 0-10, Vorbis -1-10 (the spike's).
THEORA_QUALITY = 7
VORBIS_QUALITY = 4


def find_theora_encoder() -> tuple[str, str, str] | None:
    """(program, its Vorbis encoder, a human name) for the first encoder
    that can make an `.ogv`, or None. ffmpeg's own `vorbis` encoder is
    marked experimental, so `libvorbis` is preferred and the native one
    is run with `-strict experimental`."""
    if shutil.which("ffmpeg"):
        try:
            listed = subprocess.run(["ffmpeg", "-hide_banner", "-encoders"],
                                    capture_output=True, text=True, timeout=30,
                                    stdin=subprocess.DEVNULL).stdout
        except (OSError, subprocess.SubprocessError):
            listed = ""
        names = {line.split()[1] for line in listed.splitlines()
                 if len(line.split()) > 1 and len(line.split()[0]) == 6}
        if "libtheora" in names:
            for audio in ("libvorbis", "vorbis"):
                if audio in names:
                    return ("ffmpeg", audio, "ffmpeg (libtheora + %s)" % audio)
    if shutil.which("gst-launch-1.0") and shutil.which("gst-inspect-1.0"):
        try:
            found = all(subprocess.run(["gst-inspect-1.0", element],
                                       capture_output=True, timeout=30,
                                       stdin=subprocess.DEVNULL).returncode == 0
                        for element in ("decodebin", "theoraenc", "vorbisenc", "oggmux"))
        except (OSError, subprocess.SubprocessError):
            found = False
        if found:
            return ("gst-launch-1.0", "vorbisenc",
                    "gst-launch-1.0 (theoraenc + vorbisenc)")
    return None


def theora_argv(program: str, audio: str, avi: Path, out: Path) -> list[str]:
    """The command that converts [param avi] into the Ogg file [param out]:
    Theora at THEORA_QUALITY, Vorbis at VORBIS_QUALITY, the frame size and
    rate the AVI has."""
    if program == "ffmpeg":
        argv = ["ffmpeg", "-nostdin", "-v", "error", "-y", "-i", str(avi),
                "-c:v", "libtheora", "-q:v", str(THEORA_QUALITY),
                "-c:a", audio, "-q:a", str(VORBIS_QUALITY)]
        if audio == "vorbis":
            argv += ["-strict", "experimental"]
        # The muxer named: [param out] ends `.part` while it is written.
        return argv + ["-f", "ogg", str(out)]
    # GStreamer's two quality scales are its own: theoraenc 0-63, vorbisenc
    # 0.0-1.0 — the same steps as ffmpeg's above. One argv word a token
    # (see decode_frames).
    return ["gst-launch-1.0", "-q",
            "filesrc", "location=%s" % avi, "!", "decodebin", "name=d",
            "oggmux", "name=m", "!", "filesink", "location=%s" % out,
            "d.", "!", "queue", "!", "videoconvert", "!",
            "theoraenc", "quality=%d" % round(THEORA_QUALITY * 63 / 10), "!", "m.",
            "d.", "!", "queue", "!", "audioconvert", "!", "audioresample", "!",
            "vorbisenc", "quality=%.1f" % (VORBIS_QUALITY / 10), "!", "m."]


def is_theora(head: bytes) -> bool:
    """An Ogg file whose first stream is Theora: `OggS`, then the Theora
    identification header (`\\x80theora`) in its first page."""
    return head[:4] == b"OggS" and b"\x80theora" in head[:512]


def import_theora_movies(index: dict[str, Path], dest: Path) -> list[str]:
    """Convert each of THEORA_MOVIES into `<dest>/<key>`. Returns the files
    written. Never fatal: a missing movie, a missing encoder, or an
    encoder that fails or writes no Theora leaves the file absent (an
    older one is left as it was), and the win plays without its movie."""
    wanted = {key: path for key, names in THEORA_MOVIES.items()
              if (path := _first_of(index, names)) is not None}
    if not wanted:
        print("\nno ending movie found (Mtgend.avi ships only with the 1997 "
              "game) — the win plays without it")
        return []
    encoder = find_theora_encoder()
    if encoder is None:
        print("\nfound the ending movie (%s) but NO THEORA ENCODER. Install"
              % ", ".join(p.name for p in wanted.values()))
        print("  ffmpeg built with libtheora (most are), or gstreamer1.0-plugins-")
        print("  base with gstreamer1.0-libav (theoraenc, vorbisenc, and a")
        print("  decoder for Indeo 4.1), then run this importer again. Until")
        print("  then the win plays without its movie.")
        return []
    program, audio, label = encoder
    written: list[str] = []
    print("\nending movie (converting with %s):" % label)
    for key, path in sorted(wanted.items()):
        header = read_avi_header(path)
        if header is None:
            print("  %-18s SKIPPED — not a readable AVI: %s" % (key, path))
            continue
        target = dest / key
        part = target.with_name(target.name + ".part")
        try:
            subprocess.run(theora_argv(program, audio, path, part), capture_output=True,
                           check=True, timeout=900, stdin=subprocess.DEVNULL)
            with part.open("rb") as handle:
                if not is_theora(handle.read(512)):
                    raise ValueError("what came out is not Ogg Theora")
            part.replace(target)
        except (OSError, subprocess.SubprocessError, ValueError) as err:
            print("  %-18s SKIPPED — %s could not convert %s (%s): %s"
                  % (key, program, path.name, header["codec"], err))
            continue
        finally:
            part.unlink(missing_ok=True)
        written.append(key)
        print("  %-18s <- %s  (%dx%d, %d frames at %gfps, %s -> Theora + Vorbis, %.2f MB)"
              % (key, path, header["width"], header["height"], header["frames"],
                 header["fps"], header["codec"], target.stat().st_size / 1e6))
    return written


# ------------------------------------------------------------ portraits --
#
# THE FACE SHEET HOLDS FOURTEEN FACES, NOT NINE.
#
# `16faces.spr` (1997-01-09) is the pool the 1997 character-select screen
# draws from, and it decodes to **14** frames of 137x169. Three witnesses
# agree on that number and no source anywhere says sixteen — the file name
# is simply wrong, or two faces were cut before release:
#
#   * the file itself — 14 frame headers, then the 0xFFFFFFFF terminator;
#   * the decompilation (Provenance.md Tier 2), `MAGIC.EXE` entry
#     `0047b899`: it calls `Sprite_LoadAll(..., "16faces.spr")`, builds a
#     button table with `FUN_0040b441(&DAT_005263f0, 0xe)` and then draws
#     `for (i = 0; i < 0xe; i++)` — 0xe = 14;
#   * `Advstrings.txt` (1997-05-12, the owner's own install, Tier 1), tag
#     `@PLAYERNAMES`, whose count line reads `14`.
#
# WHY THE CONVERSION IS SHORT. s30's `16faces.spr.png` is 1233x169 = 9
# cells, and its nine are byte-identical (palette indices, cell for cell)
# to frames 0-8 here. The five missing ones are a bug in the converter,
# not a difference in the file: `mp_pic_tools/spr2png.py` tiles frames
# with `modulo = min(1240 // width, len(bitmaps))` and then
# `sheet_height = height * (len(bitmaps) // modulo)` — integer division.
# 1240 // 137 = 9, and 14 // 9 = 1, so it allocates ONE row of nine and
# drops frames 9-13 on the floor. Any 137-wide sheet with 10-17 frames
# loses the tail the same way. (Found 2026-09-03; reported here, not
# fixed — it is someone else's repository.)
#
# EACH FACE HAS A NAME, and it is not ours. Picking face *i* seeds the
# player's name with entry *i* of `@PLAYERNAMES`: the loader at `0047b899`
# does `strcpy(name_buf, *(char **)(DAT_00525f28 * 4 + 0x5268dc))` with
# the same 1-based button id it uses for the sprite,
# `(&DAT_00676d7c)[DAT_00525f28]` — one table, one index, so name *i* goes
# with frame *i*. The decompiled `MAGIC.EXE` carries all fourteen as
# string literals at consecutive addresses (`0x526944` "Melody Whisp" ...
# `0x5269ec` "Keleena") in exactly the order `Advstrings.txt` prints them,
# which is the cross-check. The art agrees too: frame 0 is a woman with a
# FLUTE (Melody Whisp), frame 1 the only armoured knight (Sir Van Popple),
# frame 12 the only East-Asian figure (Wu Wei).
#
# THE PALETTE IS `Pedstls.pic`'s, not a `.tr` file. `0047b899` calls
# `LoadPalNoPic("pedstls.pic")` immediately before loading the sheet.
# That palette equals `DuelPalAll.tr` for every entry the `.tr` defines
# (1-235) but fills the ones it leaves out, and index 255 is WHITE there
# where the `.tr` reader defaults it to black — two pixels in the whole
# sheet, but they are two pixels the original draws white.
#
# WHAT IT IS NOT. The 66 `rogues/*.png` are the ENEMY faces — `Menus.txt`
# `@DECKFACES` names 55 of them and the exe reads `faces\%03d.pic` by deck
# id; the raw set is `Faces/000.pic`..`056.pic` (1996-10-10), 276x170 =
# 138 image + 138 mask, and those decode with `DuelPalAll.tr`.
# `Ego_M/Ego_F.spr` are the overworld WALKING sprites (5x8 frames of
# 248x174). `Faceart/Fb1`..`Fb17` are 664 SPR frames of face PARTS — the
# layer sets for `Facemaker.exe`, the 1997 face builder — and `Face.pic`
# (274x169 = 137 image + 137 mask) is one finished face, the chosen one
# written back out. Neither is a portrait pool this can cut.
PORTRAIT_SHEET_RAW: list[str] = ["16faces.spr", "16faceslow.spr"]
PORTRAIT_CELL = (137, 169)
## The palette the character-select screen loads before the sheet, then
## the plain text palette that covers all but its undefined entries.
PORTRAIT_PALETTE_PIC: list[str] = ["pedstls.pic", "menu4.pic"]
PORTRAIT_PALETTE_TR: list[str] = ["duelpalall.tr"]
## `@PLAYERNAMES` (Advstrings.txt), in frame order — see the block above.
## `dina_bin-barq` -> "Dina Bin Barq" and `ali_of_willoshire` -> "Ali Of
## Willoshire" through PortraitLibrary.title_of, which is as close as a
## file name gets.
PORTRAIT_NAMES: list[str] = [
    "melody_whisp", "sir_van_popple", "muriallisa", "goya",
    "lady_dragetta", "ali_of_willoshire", "snow_blight", "baba_bue",
    "dina_bin-barq", "inniscor", "gauldron", "agnosia", "wu_wei",
    "keleena",
]
## Anything past the named fourteen: `face_15.png` -> "Face 15".
PORTRAIT_PREFIX = "face_"


def portrait_name(index: int) -> str:
    """Frame number (0-based) -> file base name."""
    if index < len(PORTRAIT_NAMES):
        return PORTRAIT_NAMES[index]
    return "%s%d" % (PORTRAIT_PREFIX, index + 1)


# ------------------------------------------------------------- the rogues --
#
# THE 57 ENEMY FACES, AND WHY THERE ARE ONLY 55 OF THEM.
#
# `Faces/000.pic` .. `Faces/056.pic` (1996-10-10, the owner's own install)
# are the enemy portraits — 276x170 apiece, which is a 138-wide picture
# beside a 138-wide MASK, the same pairing `game/set_badges.gd` documents
# for the other 1997 sheets. They carry NO palette block and take
# `DuelPalAll.tr`; `Todpal`, `Advpal` and `Palall9` render garbage.
#
# **THE INDEX IS ONE-BASED, and `000.pic` and `056.pic` are padding.**
# Fifty-seven files, fifty-five pictures: `000.pic` is byte-identical to
# `001.pic` and `056.pic` to `055.pic` (md5, 2026-09-03). Line them up
# one-based and every one of `@DECKFACES`'s 55 names lands on a distinct
# picture — `001.pic` the Witch, `055.pic` the Uber Villain — with a copy
# of each end hanging off it, which is exactly the shape of a table
# written to survive an index of 0 or 56.
#
# THAT ALIGNMENT IS NOT A GUESS. s30 ships all 55 as named PNGs
# (`assets/art/rogues/MPS_*.png`, 138x170 — the picture half of these
# very files, palette-reduced). Hashing each PNG's transparent-pixel set
# against each `.pic`'s matches ALL FIFTY-FIVE, one-based, with no
# collisions and nothing left over: `002.pic` = `MPS_Undead_Knight` =
# `@DECKFACES` #2, ... `054.pic` = `MPS_Kiska-Ra` = #54. Two independent
# tables agreeing on 55 rows is as close to proof as this gets, and the
# art itself is the third witness — #12 Arch Angel is the only winged
# woman with a sword, #36 Tusk Guardian the only elephant.
#
# **THE THREE COUNTS, RECONCILED** — 57 files, 55 names, 66 s30 PNGs:
#
#   57  files in `Faces/`, of which two are the duplicate end-caps above.
#   55  pictures, and 55 `@DECKFACES` names. One-based, exactly.
#   66  `s30/assets/art/rogues/*.png` — and NOT the same 66 as anything
#       in the install; the number is a coincidence, twice over. Of
#       s30's: 55 are `MPS_*` and are the picture half of these very
#       files, palette-reduced; `Face.png` is 137x169 and is `Face.pic`,
#       the player face below, not a rogue; the other TEN (`Chunk`,
#       `Cutiepie`, `Desdemona`, `Greenie`, `Lance`, `Lizzy`, `Lumpy`,
#       `Medusa`, `Ophelia`, `Splinter`) match nothing in a 1997 tree,
#       wear a different and more painterly style, and are named by no
#       1997 table. They are s30's own (Tier 3).
#
#       The larger MicroProse set is `MagicTG/Exp1art/Rogues/`, the
#       *Duels of the Planeswalkers* expansion: `Rogue01.pic`..
#       `Rogue72.pic` with six numbers absent = 66 files (coincidence
#       two). Its dates and its md5s partition it identically, which is
#       the check: 50 files dated 1996-10-10 are byte-identical to
#       `Faces/` (46 at their own slot, 4 moved to new slots 67-70), and
#       16 dated 1997-08/09 are 5 REDRAWN base slots (10, 15, 24, 39,
#       42) plus ELEVEN faces `Faces/` does not have. Those eleven have
#       no name in any 1997 table, so the expansion set is NOT imported
#       here: inventing names is the one thing this project does not do.
#
# THE NAMES ARE `@DECKFACES`, `s30/assets/text/Menus.txt:78` (count line
# `55`) — the genuine 1997 copy; `MagicTG/Menus.txt:88` is the 2009 patch
# and carries the identical block, which is the cross-check. They are
# ROLES, not people: entry 55 reads `Uber Villain`, and everywhere the
# player meets him (`Advstrings.txt:218`, `Advblocks.txt:27`) he is
# **Arzakon**. The table wins — this file names what the table names.
ROGUE_SLOTS = range(57)
ROGUE_CELL = (138, 170)
## The duel screen's palette, which is what these are drawn in. The
## character-select `Pedstls.pic` is the same table for every entry that
## matters (they differ at 191 and 255 only) and stands in for it.
ROGUE_PALETTE_TR: list[str] = ["duelpalall.tr"]
ROGUE_PALETTE_PIC: list[str] = ["pedstls.pic"]
## `@DECKFACES` in order, so `ROGUE_NAMES[0]` is entry 1 = `001.pic`.
ROGUE_NAMES: list[str] = [
    "witch", "undead_knight", "warlock", "vampirelord", "nether_fiend",
    "necromancer", "greater_lich", "cleric", "priestess", "crusader",
    "paladin", "arch_angel", "high_priest", "sainted_one", "seer",
    "merfolk_shaman", "conjurer", "sea_dragon", "shapeshifter",
    "thought_invoker", "astral_visionary", "druid", "elvish_magi",
    "enchantress", "forest_dragon", "beastmaster", "summoner",
    "great_druid", "sorceress", "sorcerer", "troll_shaman", "goblin_lord",
    "hydra", "war_mage", "dragon_lord", "tusk_guardian", "sedge_beast",
    "ape_lord", "centaur_shaman", "winged_stallion", "fungus_master",
    "centaur_warchief", "mind_stealer", "lord_of_fate", "elementalist",
    "aga_galneer", "alt-a-kesh", "queltosh", "saltrem_tor", "mandurang",
    "whim", "prismat", "dracur", "kiska-ra", "uber_villain",
]
## THE PREFIX, and the reason for it. The chooser
## ([method PortraitLibrary.all]) sorts one flat list by DISPLAY name, so
## fifty-five more faces land among the fourteen unless something groups
## them — and half of `@DECKFACES` is a bare job title (`Seer`, `Druid`,
## `Cleric`) that reads oddly beside a person's name. `rogue_witch.png`
## becomes "Rogue Witch" and the 55 sit together.
##
## `Rogue` IS THE ORIGINAL'S OWN WORD for them, not ours: the expansion
## ships this art as `Exp1art/Rogues/Rogue01.pic` and its screen backdrop
## as `Winbk_Rogue.pic`. s30 and mage-go use it too (`assets/art/rogues/`,
## `rogue_dck/`).
##
## The fourteen keep their bare `@PLAYERNAMES` — those ARE names, and a
## saved `portrait` id in `settings.cfg` is a file base name. The cost is
## that the block of 55 lands mid-alphabet and splits the fourteen into
## two runs (Agnosia..Dina, then Gauldron..Wu Wei). Grouping the enemies
## was the half worth having; prefixing a person's own name to fix the
## other half would cost more than it bought.
ROGUE_PREFIX = "rogue_"
## A slot with no `@DECKFACES` name and a picture nothing else has —
## `rogue_face_00.png` -> "Rogue Face 00". Honest, and it says by its
## shape that nobody named it. No 1997 install should ever produce one.
ROGUE_UNNAMED_PREFIX = "rogue_face_"


def rogue_name(slot: int) -> str:
    """`Faces/<slot>.pic` -> file base name. Slots are ONE-BASED."""
    if 1 <= slot <= len(ROGUE_NAMES):
        return ROGUE_PREFIX + ROGUE_NAMES[slot - 1]
    return "%s%02d" % (ROGUE_UNNAMED_PREFIX, slot)


## Every block tag PicV3 defines. `C0`/`E0` are legal and unimplemented —
## no file in a 1997 Magic install uses them, and one that did would be
## reported rather than half-decoded.
PIC_TAGS = (b"C0", b"E0", b"M0", b"M1", b"X0", b"X1")


def iter_pic_blocks(data: bytes):
    """Walk a PicV3 file: yield `(tag, payload)` per block.

    A `.pic` is a chain of `<2-byte tag><uint16 length><data>`. Two
    details are not guessable from that sentence and both come from
    `mp_pic_tools/pic_headers.py` + `pic2png.py` (Provenance.md Tier 2):

      * the IMAGE block (`X0`/`X1`) is always last, and its `length` is
        sometimes an overflowed `uint16` — `0028.pic` in the owner's own
        install is the example the reference names — so the image payload
        is "the rest of the file", never `length` bytes;
      * anything whose tag is not one of the six is not a PicV3 file at
        all, which is how a PNG-wearing-a-`.pic`-name gets caught
        (`Program/DBArt/*.pic`, Provenance.md).

    Raises ValueError on a tag it does not recognise, so every caller can
    tell "not a PicV3 file" from "a PicV3 file I could not read".
    """
    offset = 0
    while offset + 4 <= len(data):
        tag = data[offset:offset + 2]
        length = struct.unpack_from("<H", data, offset + 2)[0]
        if tag not in PIC_TAGS:
            raise ValueError("not a PicV3 block: %r" % (tag,))
        if tag in (b"X0", b"X1"):
            yield tag, data[offset + 4:]
            return
        yield tag, data[offset + 4:offset + 4 + length]
        offset += 4 + length


def read_pic_palette(path: Path) -> bytes | None:
    """The 768-byte RGB palette out of a PicV3 `M0`/`M1` block, or None.

    The palette block is `first, last` then `last - first + 1` RGB
    triples. Only a full 0-255 palette is any use here, so a partial one
    is refused rather than padded. This reads the palette block only and
    never decompresses the image, which is what makes it cheap enough to
    call on a 640x480 screen just for its colours.
    """
    try:
        data = path.read_bytes()
    except OSError:
        return None
    try:
        for tag, payload in iter_pic_blocks(data):
            if tag not in (b"M0", b"M1"):
                continue
            first, last = payload[0], payload[1]
            if first != 0 or last != 255:
                return None
            palette = payload[2:2 + 768]
            return palette if len(palette) == 768 else None
    except (ValueError, IndexError, struct.error):
        return None                        # not a PicV3 file at all
    return None


def read_tr_palette(path: Path) -> bytes | None:
    """A `.tr` text palette -> 768 RGB bytes. `<index> - <r> <g> <b> ...`

    Entries the file never names stay black. `spr2png.py` leaves them
    bright green to make them obvious; here they are simply unused, and
    black is the quieter wrong answer.
    """
    table = bytearray(768)
    try:
        text = path.read_text(encoding="cp1252", errors="replace")
    except OSError:
        return None
    seen = 0
    for line in text.splitlines():
        parts = line.replace("-", " ").split()
        if len(parts) < 4:
            continue
        try:
            values = [int(x) for x in parts[:4]]
        except ValueError:
            continue
        index = values[0]
        if not 0 <= index <= 255 or any(not 0 <= v <= 255 for v in values[1:]):
            continue
        table[index * 3:index * 3 + 3] = bytes(values[1:4])
        seen += 1
    return bytes(table) if seen >= 200 else None


def decode_spr(data: bytes) -> list[tuple[int, int, bytes]]:
    """A MicroProse `.SPR` -> `[(width, height, palette indices), ...]`.

    The algorithm is `parse_spr` in `mp_pic_tools/spr2png.py`
    (Provenance.md Tier 2) minus its sheet-tiling step, which is the step
    that loses frames. Per frame: a 16-byte header (`uint32` byte length
    INCLUDING the header, `uint16` width, height, two unknowns, then the
    count of fully transparent lines at the top and the line at which
    transparency resumes), then one variable-length run per remaining
    line — `0xFF` padding to skip, a count of leading transparent pixels,
    a count of data pixels (`0xFE`/`0xFF` meaning "the count is the next
    byte"), then that many palette indices. Index 0 is transparent and
    everything past the run is too. The list ends at a length of
    `0xFFFFFFFF`.

    Raises ValueError on anything it cannot read, so the caller can fall
    back to the converted sheet.
    """
    frames: list[tuple[int, int, bytes]] = []
    offset = 0
    while offset + 4 <= len(data):
        size = struct.unpack_from("<I", data, offset)[0]
        if size == 0xFFFFFFFF:
            break
        if size < 16 or offset + size > len(data):
            raise ValueError("frame %d: bad length %d" % (len(frames), size))
        width, height = struct.unpack_from("<HH", data, offset + 4)
        empty_lines = struct.unpack_from("<H", data, offset + 12)[0]
        if not 0 < width <= 4096 or not 0 < height <= 4096 \
                or empty_lines > height:
            raise ValueError("frame %d: bad %dx%d"
                             % (len(frames), width, height))
        end = offset + size
        pixels = bytearray(width * empty_lines)
        pos = offset + 16
        for _ in range(empty_lines, height):
            while pos < end and data[pos] == 0xFF:
                pos += 1
            if pos + 1 >= end:
                break
            transparent = data[pos]
            control = data[pos + 1]
            pos += 2
            if control in (0xFE, 0xFF):
                if pos >= end:
                    break
                count = data[pos]
                pos += 1
            else:
                count = control
            # THE FRAME CAN END MID-ROW, and this guard is the reference's
            # own — `spr2png.py` breaks on `tell() - start >=
            # image_data_size` BEFORE it sanity-checks the run, and this
            # decoder did not (found 2026-09-09 by walking all 344 `.spr`
            # files in the owner's install through it). TEN of them are
            # padded with `0xCD` after their last real row — MSVC's
            # uninitialised-heap fill — so a run header of `0xCD 0xCD`
            # was read as a 205-pixel run and the whole file was refused:
            # `Worlds.spr`, `Begin.spr`, `Ttsprite.spr`, `Spr/Locatn02`,
            # `Spr800/Land`, and five more under `Spr1024/`, all
            # ADVENTURE art. With the guard all ten decode and the other
            # 334 come out byte-identical, so nothing that worked moved.
            # (Measured on `Worlds.spr` frame 16: the guard fires with
            # `pos == end` after its 48 real rows of 53.)
            if pos >= end:
                break
            if transparent + count > width:
                raise ValueError("frame %d: run %d+%d over width %d"
                                 % (len(frames), transparent, count, width))
            pixels += bytes(transparent)
            pixels += data[pos:pos + count]
            pixels += bytes(width - transparent - count)
            pos += count
        if len(pixels) < width * height:
            pixels += bytes(width * height - len(pixels))
        frames.append((width, height, bytes(pixels[:width * height])))
        offset = end
    if not frames:
        raise ValueError("no frames")
    return frames


# ------------------------------------------------------------ .PIC images --
#
# THE OTHER HALF OF THE 1997 ART FORMAT, ported 2026-09-03. `.SPR` above
# is the sprite format; `.PIC` is the picture format, and until now this
# importer could only read a `.pic`'s PALETTE. It now decodes the image
# too, which is what the 57 enemy faces in `Faces/*.pic` needed.
#
# THE COMPRESSION IS LZW WRAPPED AROUND RLE, in that order on the way in,
# so LZW comes off first on the way out. Both layers are from JCivED by
# way of `mp_pic_tools/lzw.py` and `rle.py` (Provenance.md Tier 2); this
# is a rewrite for speed and for the standard library, not a copy — the
# reference serialises every dictionary entry to a `str` to key a `dict`,
# which a decoder does not need at all.
#
# THE LZW IS NOT THE TEXTBOOK ONE, and the three ways it differs are the
# whole difficulty:
#
#   1. CODES ARE PACKED LEAST-SIGNIFICANT-BIT FIRST, low byte first.
#   2. THE CODE WIDTH IS ON A FIXED SCHEDULE, not "grow when the table
#      fills". It starts at 9 bits; after 256 codes it becomes 10, after
#      512 more 11, after 1024 more it would be 12 — and 12 is past the
#      file's declared maximum (the `max_bits` byte in the image header,
#      always 11 in Magic's files), so instead the WHOLE THING RESETS:
#      width back to 9, dictionary back to empty. A decoder that grows on
#      table-full instead drifts one code out of step and produces noise.
#   3. THE DICTIONARY STARTS AT 257, NOT 256. Entry 256 exists and is
#      empty. That single off-by-one is the difference between a picture
#      and a smear, and it is why the reference's comment reads
#      "257... For some reason...".
#
# The two schedules are designed to coincide: 256 + 512 + 1024 = 1792
# codes per group, and a dictionary that starts at 257 fills at 2048
# after exactly 1791 additions — one per code after the first. So the
# width reset and the dictionary reset happen on the same code, and
# neither side has to tell the other.
#
# THE RLE IS TRIVIAL BY COMPARISON: `0x90` is the repeat marker, the byte
# after it is the run length INCLUDING the byte already emitted, and
# `0x90 0x00` is a literal `0x90`.
#
# VERIFIED AGAINST THE REFERENCE, byte for byte: all 57 `Faces/*.pic`,
# `Advfac64.pic`, `Face.pic` and `Pedstls.pic` decode to exactly the
# pixels `mp_pic_tools/pic2png.py` produces (2026-09-03), and the faces
# were then LOOKED AT on a contact sheet, which is the check no test
# replaces — a decoder one code out of step passes every assertion you
# would think to write and draws static.

## The LZW dictionary is empty below this and the code stream restarts.
LZW_FIRST_CODE = 0x0101
## PicV3's RLE repeat marker.
RLE_MARKER = 0x90


def _lzw_codes(data: bytes, max_bits: int) -> list[int]:
    """Packed bits -> LZW codes, on PicV3's fixed width schedule.

    See schedule note 2 in the block above: 9 bits for 256 codes, 10 for
    the next 512, 11 for the next 1024, then back to 9.
    """
    codes: list[int] = []
    bits = 0
    held = 0
    width = 9
    threshold = 0x100
    counter = 0
    for byte in data:
        bits |= byte << held
        held += 8
        while held >= width:
            codes.append(bits & ((1 << width) - 1))
            bits >>= width
            held -= width
            counter += 1
            if counter == threshold:
                counter = 0
                width += 1
                threshold <<= 1
                if width > max_bits:
                    width = 9
                    threshold = 0x100
    return codes


def _lzw_expand(codes: list[int], max_bits: int) -> bytes:
    """LZW codes -> bytes. The dictionary restarts with the code width."""
    limit = 1 << max_bits
    literals = [bytes([value]) for value in range(256)]
    out = bytearray()
    position = 0
    total = len(codes)
    while position < total:
        first = codes[position]
        if first > 255:
            raise ValueError("code %d starts a group but is not a literal"
                             % first)
        # Entry 256 exists and is empty; the next free slot is 257.
        table = literals + [b""]
        cursor = LZW_FIRST_CODE
        previous = literals[first]
        out += previous
        while cursor < limit and position < total - 1:
            position += 1
            code = codes[position]
            if code < cursor:
                entry = table[code]
            elif code == cursor:
                entry = previous + previous[:1]
            else:
                raise ValueError("code %d ahead of dictionary (%d)"
                                 % (code, cursor))
            out += entry
            table.append(previous + entry[:1])
            cursor += 1
            previous = entry
        position += 1
    return bytes(out)


def _rle_decode(data: bytes) -> bytes:
    """PicV3's RLE: `0x90 <count>` repeats, `0x90 0x00` is a literal."""
    if not data:
        return b""
    out = bytearray(data[:1])
    index = 1
    total = len(data)
    while index < total:
        byte = data[index]
        if byte != RLE_MARKER or index + 1 >= total:
            out.append(byte)
        elif data[index + 1] == 0:
            out.append(RLE_MARKER)
            index += 1
        else:
            count = data[index + 1]
            index += 1
            if count > 1:                  # the count includes out[-1]
                out += bytes([out[-1]]) * (count - 1)
        index += 1
    return bytes(out)


## Nothing the original shipped is anywhere near this on either axis; a
## header claiming more is a corrupt or misidentified file.
PIC_MAX_SIDE = 8192


def decode_pic(data: bytes) -> tuple[int, int, bytes, bytes | None]:
    """A PicV3 `.pic` -> `(width, height, palette indices, palette)`.

    The palette is 768 RGB bytes when the file carries an `M0`/`M1`
    block and None when it does not — the enemy faces do not, and take
    `DuelPalAll.tr` instead (see the ROGUES block).

    Short images are padded with index 255, which is what the reference
    does and what three files in a 1997 install need (`Cstline1.pic`,
    `Dungeon.pic`, `Magic.pic`). Raises ValueError on anything it cannot
    read, so every caller can report and carry on.
    """
    palette = None
    for tag, payload in iter_pic_blocks(data):
        if tag in (b"M0", b"M1"):
            if len(payload) < 2:
                raise ValueError("palette block cut short")
            first, last = payload[0], payload[1]
            table = bytearray(768)
            count = (last - first + 1) * 3
            # A block holding less than its range declares SHRANK the
            # table (a short slice assignment), and the short palette was
            # an IndexError where every caller expects a ValueError
            # (hunt 2026-10-21).
            if last < first or len(payload) < 2 + count:
                raise ValueError("palette block cut short (%d-%d in %d bytes)"
                                 % (first, last, len(payload) - 2))
            table[first * 3:first * 3 + count] = payload[2:2 + count]
            palette = bytes(table)
        elif tag in (b"X0", b"X1"):
            width, height, max_bits = struct.unpack_from("<HHB", payload)
            max_bits = abs(max_bits)
            if not 0 < width <= PIC_MAX_SIDE or not 0 < height <= PIC_MAX_SIDE:
                raise ValueError("bad image size %dx%d" % (width, height))
            if not 9 <= max_bits <= 12:
                raise ValueError("bad LZW code width %d" % max_bits)
            pixels = _rle_decode(_lzw_expand(
                _lzw_codes(payload[5:], max_bits), max_bits))
            wanted = width * height
            if len(pixels) < wanted:
                pixels += bytes([255]) * (wanted - len(pixels))
            return width, height, pixels[:wanted], palette
        else:
            raise ValueError("PicV3 block %s is not implemented"
                             % tag.decode("ascii"))
    raise ValueError("no image block")


def split_image_mask(width: int, height: int,
                     indices: bytes) -> tuple[int, bytes, bytes]:
    """A `<image><mask>` picture -> `(half width, indices, alpha)`.

    The 1997 sheets that need transparency store it as a second image of
    the same size beside the first — `game/set_badges.gd` documents the
    same pairing for the badge strips. The mask half is binary, and its
    two values are 0 and 255.

    **THE POLARITY IS NOT A CONSTANT, so it is MEASURED.** Provenance.md
    says flatly that image/mask pairs disagree about which value means
    transparent, and these files prove it: every `Faces/*.pic` uses
    **255 = transparent**, while `Face.pic` in the same install uses
    **0 = transparent**. Hard-coding either one silently inverts half the
    art. What is true of both, and of any portrait, is that the OUTER
    EDGE of the picture is transparent — so whichever value holds the
    majority of the one-pixel border is the transparent one. A mask with
    only one value is taken as fully opaque.

    Raises ValueError if the halves are not a picture and a binary mask.
    """
    if width % 2:
        raise ValueError("odd width %d cannot split into image and mask"
                         % width)
    half = width // 2
    image = bytearray()
    mask = bytearray()
    for y in range(height):
        row = indices[y * width:(y + 1) * width]
        image += row[:half]
        mask += row[half:]
    values = set(mask)
    if len(values) > 2:
        raise ValueError("mask half has %d values, not a binary mask"
                         % len(values))
    if len(values) < 2:
        return half, bytes(image), bytes([255]) * len(image)
    border: dict[int, int] = {}
    for x in range(half):
        for y in (0, height - 1):
            value = mask[y * half + x]
            border[value] = border.get(value, 0) + 1
    for y in range(height):
        for x in (0, half - 1):
            value = mask[y * half + x]
            border[value] = border.get(value, 0) + 1
    clear = max(border, key=lambda value: border[value])
    alpha = bytes(0 if value == clear else 255 for value in mask)
    return half, bytes(image), alpha


def paint(indices: bytes, palette: bytes, alpha: bytes | None = None) -> bytes:
    """Palette indices -> RGBA.

    Without `alpha`, index 0 is the transparency — the `.SPR` convention.
    With it, the picture's own mask half decides and index 0 is a real
    colour, which it sometimes is: 020.pic has 55 opaque black pixels and
    054.pic has 219, and dropping them notches the outline.
    """
    out = bytearray(len(indices) * 4)
    for i, index in enumerate(indices):
        base = index * 3
        out[i * 4:i * 4 + 3] = palette[base:base + 3]
        out[i * 4 + 3] = (0 if index == 0 else 255) if alpha is None \
            else alpha[i]
    return bytes(out)


def _first_of(index: dict[str, Path], names: list[str]) -> Path | None:
    for name in names:
        path = index.get(name.lower())
        if path:
            return path
    return None


def _portraits_from_raw(index: dict[str, Path], out_dir: Path) -> int:
    """Cut the RAW `16faces.spr`. Returns how many faces were written.

    Zero means "could not"; every reason is printed and none of them is
    fatal, because a player whose install is missing the palette still
    has the converted sheet path below.
    """
    source = _first_of(index, PORTRAIT_SHEET_RAW)
    if source is None:
        return 0
    palette, origin = _resolve_palette(
        index, PORTRAIT_PALETTE_PIC + PORTRAIT_PALETTE_TR)
    if palette is None:
        print("\nportraits: found %s but no palette beside it (looked for"
              " %s); falling back to a converted sheet"
              % (source.name, origin))
        return 0
    try:
        frames = decode_spr(source.read_bytes())
    except (ValueError, OSError, struct.error) as err:
        print("\nportraits: %s is not a sprite file this can read (%s);"
              " falling back to a converted sheet" % (source, err))
        return 0

    out_dir.mkdir(parents=True, exist_ok=True)
    written = 0
    for i, (width, height, indices) in enumerate(frames):
        if (width, height) != PORTRAIT_CELL:
            continue                       # not a face; leave it alone
        write_png(out_dir / (portrait_name(i) + ".png"), width, height,
                  paint(indices, palette), alpha=True)
        written += 1
    if written == 0:
        print("\nportraits: %s decoded but holds no %dx%d frames"
              % (source.name, PORTRAIT_CELL[0], PORTRAIT_CELL[1]))
        return 0
    print("\nportraits: %d faces <- %s (palette: %s) -> %s"
          % (written, source, origin, out_dir))
    return written


def _resolve_palette(index: dict[str, Path],
                     names: list[str]) -> tuple[bytes | None, str]:
    """First readable palette in `names`, and where it came from.

    The reader is chosen by extension, so a caller states its preference
    once, in order, and mixes the two kinds freely.
    """
    for name in names:
        path = index.get(name.lower())
        if path is None:
            continue
        palette = read_tr_palette(path) if name.lower().endswith(".tr") \
            else read_pic_palette(path)
        if palette is not None:
            return palette, path.name
    return None, ", ".join(names)


def _cut_masked_pic(path: Path, palette: bytes,
                    cell: tuple[int, int]) -> bytes | None:
    """One `<image><mask>` `.pic` -> RGBA, or None with a reason printed.

    NEVER RAISES. A player's install can hold a file this cannot read —
    a truncated copy, a later patch's replacement, or something that only
    shares the name — and one of those must not end the import. That
    guard is the same one the `.spr` path has carried since a real CD was
    first handed to this importer (2026-09-03).
    """
    try:
        width, height, indices, own = decode_pic(path.read_bytes())
        half, image, alpha = split_image_mask(width, height, indices)
    except (ValueError, IndexError, OSError, struct.error) as err:
        print("  skipped %s (%s)" % (path.name, err))
        return None
    if (half, height) != cell:
        print("  skipped %s (%dx%d, not %dx%d)"
              % (path.name, half, height, cell[0], cell[1]))
        return None
    return paint(image, own or palette, alpha)


def _rogues_from_raw(index: dict[str, Path], out_dir: Path) -> int:
    """Cut `Faces/000.pic`..`056.pic`. Returns how many were written.

    Slots 1-55 are written under their `@DECKFACES` names; the duplicate
    end-caps 0 and 56 are dropped, but only after being compared with
    what has already been written — see the ROGUES block. A slot that is
    NOT a duplicate is written under an index name rather than dropped,
    so an install that disagrees with this one loses nothing quietly.
    """
    found = {slot: index.get("%03d.pic" % slot) for slot in ROGUE_SLOTS}
    found = {slot: path for slot, path in found.items() if path}
    if not found:
        return 0
    palette, origin = _resolve_palette(index,
                                       ROGUE_PALETTE_TR + ROGUE_PALETTE_PIC)
    if palette is None:
        print("\nrogues: found %d enemy faces but no palette beside them"
              " (looked for %s); skipped" % (len(found), origin))
        return 0

    out_dir.mkdir(parents=True, exist_ok=True)
    written = 0
    seen: set[bytes] = set()
    # Named slots first, so an unnamed one can recognise itself as a copy
    # of a face that already has a name.
    order = sorted(found, key=lambda slot: (not 1 <= slot <= len(ROGUE_NAMES),
                                            slot))
    for slot in order:
        pixels = _cut_masked_pic(found[slot], palette, ROGUE_CELL)
        if pixels is None:
            continue
        named = 1 <= slot <= len(ROGUE_NAMES)
        if not named and pixels in seen:
            continue                       # the 000/056 end-caps
        seen.add(pixels)
        write_png(out_dir / (rogue_name(slot) + ".png"),
                  ROGUE_CELL[0], ROGUE_CELL[1], pixels, alpha=True)
        written += 1
        if not named:
            print("  %s has no @DECKFACES name; written by index as %s"
                  % (found[slot].name, rogue_name(slot) + ".png"))
    if written == 0:
        print("\nrogues: found %d enemy faces but none decoded" % len(found))
        return 0
    print("\nrogues: %d enemy faces <- %s (palette: %s) -> %s"
          % (written, found[order[0]].parent, origin, out_dir))
    return written


## THE FIFTEENTH PLAYER FACE. `Face.pic` (274x169 = 137 picture + 137
## mask, 1996-10-18) is what `Facemaker.exe` writes: the face the player
## is currently wearing, composed from the part layers in
## `Faceart/Fb1..Fb17.spr`. This install's copy is the one MicroProse
## shipped, and it is NOT any of the fourteen — it shares frame 7's body
## (Baba Bue's collar and jewels) under a different head, and differs
## from the closest sheet frame in 5 972 of 23 153 pixels. So it is a
## real face nobody has, and on a player's own install it is THEIR face.
## It is also the one file here whose mask reads 0 = transparent, which
## is why `split_image_mask` measures polarity instead of assuming it.
PLAYER_FACE_PIC: list[str] = ["face.pic"]
PLAYER_FACE_NAME = "facemaker_face"


def _player_face_from_pic(index: dict[str, Path], out_dir: Path) -> int:
    """Cut `Face.pic`, the Facemaker face. Returns 1 or 0."""
    source = _first_of(index, PLAYER_FACE_PIC)
    if source is None:
        return 0
    palette, origin = _resolve_palette(
        index, PORTRAIT_PALETTE_PIC + PORTRAIT_PALETTE_TR)
    if palette is None:
        return 0
    pixels = _cut_masked_pic(source, palette, PORTRAIT_CELL)
    if pixels is None:
        return 0
    out_dir.mkdir(parents=True, exist_ok=True)
    write_png(out_dir / (PLAYER_FACE_NAME + ".png"),
              PORTRAIT_CELL[0], PORTRAIT_CELL[1], pixels, alpha=True)
    print("\nportraits: 1 Facemaker face <- %s (palette: %s) -> %s"
          % (source, origin, out_dir))
    return 1


def import_portraits(index: dict[str, Path], dest: Path) -> None:
    """Write `<dest>/portraits/<name>.png`, one per face.

    THREE POOLS, and every one of them optional:

      * the fourteen PLAYER faces of `16faces.spr` (`@PLAYERNAMES`);
      * the fifty-five ROGUES of `Faces/*.pic` (`@DECKFACES`);
      * `Face.pic`, the Facemaker face — one more, and on a player's own
        install it is the one they made.

    THE RAW FILES ONLY. They are readable with nothing but the standard
    library, they carry five faces a converted sheet lost, and they are
    the player's own copy rather than a third party's rendering of it.
    The cut of s30's converted `16faces.spr.png` that stood behind
    `--allow-conversions` is gone with that flag (2026-10-15, the owner:
    *"remove any s30 dependency or s30 fallback"*). No path can fail the
    import: each reports and returns.
    """
    out_dir = dest / "portraits"
    written = _portraits_from_raw(index, out_dir)
    written += _player_face_from_pic(index, out_dir)
    written += _rogues_from_raw(index, out_dir)
    if written == 0:
        print("\nportraits: no face art found (skipped)")
        return
    print("\nportraits: %d in total -> %s" % (written, out_dir))


# --------------------------------------------------------- .pic screens --
#
# FULL-SCREEN 1997 PICTURES THIS CAN NOW DECODE, and one of them.
#
# The MANIFEST above COPIES files, so every one of its rows needs a PNG
# that somebody else already converted — which is why a run against a
# real 1997 install reports a dozen keys "skipped — these are RAW 1997
# files". With `decode_pic` in the file that stops being a hard limit.
# This table is the first row of the other kind: a raw `.pic` DECODED
# into the skin.
#
# `Advfac64.pic` (640x480, 1996-10-21) is, despite the key it was given
# here, NOT the character screen: it is the ADVENTURE'S WORLD-MAP FRAME —
# the gargoyle, the book, the map scroll, the door and the crystal ball
# down the left edge, gold, food, the ankh and the deck along the bottom,
# a framed MAGIC: The Gathering panel where the map goes (1.3 loads it
# under every overworld screen, `RunAdventureSession`). It carries its own
# `M0` palette. The key keeps its name because skins already carry it;
# **nothing reads it**: the overworld is built and draws the world full
# screen with its own floating panel instead of this frame.
#
# `Menu4.pic` (640x480) IS the character screen's ground: the dark
# scratched field with dark red veins that the fourteen faces of
# `16faces.spr` stood on (`Pedstls.pic` is the same field with the
# pedestals drawn in, and 1.3's name window `Namepick.pic` sits over it).
# Its own `M0` palette. The Embark screen wears it
# (`game/adventure/embark_screen.gd`).
PIC_SCREENS: dict[str, list[str]] = {
    "character_select_background": ["Advfac64.pic"],
    "adventure_hero_background": ["Menu4.pic"],
    # The adventure screen's frame at 1024 x 768 (`Advinter1024.pic`, every
    # install has it): its painted gold, food, ankh and book, cut by the
    # world screen's floating icons ([WorldHud]).
    "world_frame": ["Advinter1024.pic"],
}

# THE PLACES' PICTURES (2026-10-23, the owner: *"upon visiting that
# location an original graphic is displayed in a central pane"*): what the
# 1.3 game showed in its map window as the hero arrived (512 x 280, no
# palette of their own — the world frame's, `Advfac64.pic`), read in
# `visitLocation.c` and `world_lair_monster_encounter.c`:
#   - a village (`GET_TOWN_PIC`: `Village.pic`), a town or a city
#     (`City.pic`), the wise man (`Wiseman3.pic`);
#   - a wizard's castle by its colour, black, blue, green, red, white
#     (`0246`, `0364`, `0335`, `0737`, `0028` — card illustrations);
#   - a lair by its colour (`lair_backdrop_paths`: `0333`, `0873` — the
#     sunken ship —, `0281`, `0329`, `0569`);
#   - the siege's news flash (`Newsback.pic`), the card shop's ground
#     (`Buycards.pic`, its own palette);
# and the dungeon board's ground (`CaveBkgd.pic`, 640 x 480, its own
# palette), which 1997 opened straight onto. The visit pane wears them
# ([VisitPane]).
VISIT_PICTURES: dict[str, list[str]] = {
    "visit_village": ["Village.pic"],
    "visit_city": ["City.pic"],
    "visit_wiseman": ["Wiseman3.pic"],
    "visit_castle_black": ["0246.pic"],
    "visit_castle_blue": ["0364.pic"],
    "visit_castle_green": ["0335.pic"],
    "visit_castle_red": ["0737.pic"],
    "visit_castle_white": ["0028.pic"],
    "visit_lair_black": ["0333.pic"],
    "visit_lair_blue": ["0873.pic"],
    "visit_lair_green": ["0281.pic"],
    "visit_lair_red": ["0329.pic"],
    "visit_lair_white": ["0569.pic"],
    "visit_news": ["Newsback.pic"],
    "visit_buycards": ["Buycards.pic"],
    "visit_dungeon": ["CaveBkgd.pic"],
}
PIC_SCREENS.update(VISIT_PICTURES)
# THE WORLD'S OWN SCREENS (2026-10-23), 640 x 480 or button sheets, with the
# world frame's palette: the F2 map's stone ground (`Mapback.pic`) and its
# buttons, amulet panel and ornament (`Mapbttns.pic`); the F3 city list's
# ground (`Cityinfo.pic`) and its Done and arrow buttons (`Infobar.pic`);
# the World Magic seller's skull, candle and crystal ball (`Worlbak1.pic`).
# And (2026-10-27) the city list's ROW PANEL, `Cinfopce.pic` (562 x 68: the
# headings' strip, then the empty row 26 down, 561 x 42), which 1.3 drew
# under every row and slid with it (`ShowCityInfoScreen`, cityInfoScreen.c
# 357-372, 526-556).
WORLD_SCREENS: dict[str, list[str]] = {
    "map_ground": ["Mapback.pic"],
    "map_buttons": ["Mapbttns.pic"],
    "city_list": ["Cityinfo.pic"],
    "city_list_buttons": ["Infobar.pic"],
    "city_list_row": ["Cinfopce.pic"],
    "world_magic_seller": ["Worlbak1.pic"],
}
PIC_SCREENS.update(WORLD_SCREENS)
# THE MEETINGS' AND THE ADVENTURE DUELS' PICTURES (2026-10-23, part B),
# 640 x 480 unless said, each read where 1.3 loads it (cited by file:line
# of the 1.3 decompilation, `world_lair_monster_encounter.c` unless named):
#   - the meeting's ground by the creature's colour (`Prdblk`, `Prdblu`,
#     `Prdgrn`, `Prdrd`, `Prdwt.pic`, :1613-1621), each its own palette;
#   - the meeting's parts, which 1.3 cuts out as sprites
#     (`EncodeSpriteFromPage`, which leaves index 0 out — so do these
#     three, RGBA with index 0 clear), painted in the ground's palette;
#     the five grounds agree on every index the three sheets use:
#       `Prdfrma.pic` (:1625): the gold panel (x 1, y 1, 104 x 44), the
#         food's (1, 46, 103 x 49), the ankh's (1, 96, 102 x 44), the
#         book's (1, 141, 121 x 44) and the quest scroll (1, 186,
#         145 x 114);
#       `Prdfrmb.pic` (:1686, and `DrawCreaturePortrait`, visitLocation.c
#         :2553): the creature's plaque (1, 382, 152 x 35), the wizard's
#         (1, 418, 128 x 35), the banner under a portrait (1, 346,
#         179 x 35) and the portrait frame (1, 165, 180 x 180) — that one
#         copied whole, not cut, so its index 0 is drawn black: lay it on
#         black;
#       `Prdfrmc.pic`: the same pieces in their ruled-town tint, with no
#         palette of their own — 1.3 reads them in `Prdblk.pic`'s
#         (`ApplyPortraitPaletteMap`, openingMenu.c:1120);
#   - the spoils: the cards won (`Winbak01.pic`, :2297, its own palette);
#     an amulet or a reward (`Winbak02.pic`, :2429, :2458) and the dungeon
#     clue's plaque under the cards (`Endplak.pic`, 296 x 54, :2312), both
#     with none of their own and drawn under the one `Winbak01.pic` set
#     (it differs from the world frame's by 3 steps at most on their
#     indices); a card lost (`Losedul2.pic`, :2055, visitLocation.c
#     :4347, its own);
#   - a ruled town freed (`Celeb.pic`, visitLocation.c:4328); the game
#     lost, to Dominion or with no card left to ante (`Uth-Arz.pic`,
#     world_lair_monster_slots.c:1231, visitLocation.c:2270);
#   - the stats screen's creature record pictures (`Creatures640.pic`,
#     adventureStats.c:1593, drawn by `RenderStatsCreatureGridPage`,
#     731-824 — the hero pane's creature page): 8 x 7 cells of 80 x 64 (a
#     1-pixel line at each cell's left and top), the cell the creature's
#     table row - 1 (Witch ... Arzakon), in the world frame's palette.
# All looked at, rendered, 2026-10-23.
ENCOUNTER_PICTURES: dict[str, list[str]] = {
    "preduel_black": ["Prdblk.pic"],
    "preduel_blue": ["Prdblu.pic"],
    "preduel_green": ["Prdgrn.pic"],
    "preduel_red": ["Prdrd.pic"],
    "preduel_white": ["Prdwt.pic"],
    "preduel_panels": ["Prdfrma.pic"],
    "preduel_frame": ["Prdfrmb.pic"],
    "preduel_frame_tinted": ["Prdfrmc.pic"],
    "win_back_cards": ["Winbak01.pic"],
    "win_back_reward": ["Winbak02.pic"],
    "end_plaque": ["Endplak.pic"],
    "lose_card": ["Losedul2.pic"],
    "town_freed": ["Celeb.pic"],
    "game_over": ["Uth-Arz.pic"],
    "creature_thumbs": ["Creatures640.pic"],
}
PIC_SCREENS.update(ENCOUNTER_PICTURES)
## The meeting's parts: sprites, index 0 clear (see above).
PIC_CUT: set[str] = {"preduel_panels", "preduel_frame", "preduel_frame_tinted"}
## The palette a bare picture is painted with, by key, where it is not the
## duel's ([constant PIC_PALETTE]): the places' pictures take the world
## frame's, and are drawn whole — index 255 is a colour in them, not the
## clear of a face.
PIC_PALETTES: dict[str, list[str]] = {key: ["Advfac64.pic", "Advinter.pic"]
                                      for key in list(VISIT_PICTURES) + list(WORLD_SCREENS)}
# Part B's: the meeting's grounds and parts carry the meeting's palette
# (the tinted sheet has none of its own and takes it); the spoils' bare
# pictures the cards-won screen's; the creature pictures the world
# frame's.
PIC_PALETTES.update({key: ["Prdblk.pic", "Prdfrmb.pic", "Prdfrma.pic"]
                     for key in ENCOUNTER_PICTURES if key.startswith("preduel_")})
PIC_PALETTES.update({key: ["Winbak01.pic", "Advfac64.pic", "Advinter.pic"]
                     for key in ("win_back_cards", "win_back_reward", "end_plaque",
                                 "lose_card", "town_freed", "game_over")})
PIC_PALETTES["creature_thumbs"] = ["Advfac64.pic", "Advinter.pic"]
PIC_OPAQUE: set[str] = (set(VISIT_PICTURES) | set(WORLD_SCREENS)
                        | (set(ENCOUNTER_PICTURES) - PIC_CUT))

# THE DUNGEONS', THE CASTLES' AND THE END'S PICTURES (2026-10-27, part C),
# each read where 1.3 loads it (`dungeonEncounter.c` unless named; the
# clue screens `dungeonCluesScreen.c`), 640 x 480 unless said:
#   - the clue list (F4): its ground, two columns of six framed rows and a
#     Done frame (`Dung_Bd.pic`, its own palette, :681, :740, :786), and
#     its button atlas (`Dun_Bar.pic`, no palette: cut with index 0 clear
#     in `Dung_Bd.pic`'s, the screen it stands on, which paints index 251
#     — the gutters between its cells, never cut — magenta where the world
#     frame's is grey; :646-665): the Done button's frames at
#     (16 + 60i, 1) 59 x 26 (1997 lettered `Done` over them itself), the
#     up arrows' four states at (16 + 32i, 28) and the down arrows' at
#     (144 + 32i, 28), 31 x 36; a scroll strip at (2, 1) 13 x 112 and a
#     second row of double arrows are there and never drawn;
#   - a clue's detail: its misty cave (`Clueback.pic`, its own, :1044) and
#     its Done button (`Cluebutn.pic`, 300 x 100, no palette: cut in
#     `Clueback.pic`'s; frames at (1 + 90i, 1) 89 x 35, :1022-1029; three
#     20 x 36 icons at (1 + 21i, 37) are cut and never drawn);
#   - a dungeon's card found: the cave with the open book (`Staceybk.pic`,
#     no palette: the board's, `CaveBkgd.pic`'s, :590, :1513-1527);
#   - a castle won: the ground of its words and of its three picks
#     (`Tradscrn.pic`, the card browser's, no palette: the world frame's,
#     :938-941);
#   - the banner behind a card's caption, "Lost this card" in a dungeon
#     (`Endtop.pic`, 152 x 19, no palette, cut: 1997 cut 149 x 19 at 0, 0
#     and leaves index 0 out; loaded with the adventure,
#     adventure_main_menu.c:77-78, in the world frame's palette — the
#     lost card's own ground, `Losedul2.pic`, differs by 3 steps at most
#     on its nine indices);
#   - the fifth wizard beaten: Arzakon's horned face in a fiery hall
#     (`5thwiz.pic`, its own, :1034-1036);
#   - the adventure won: the far white castle (`Wingame.pic`, its own,
#     :1079-1092).
# Every palette measured against the others on the indices each picture
# uses (2026-10-27); a picture with its own palette that came without one
# is skipped, never painted in another's. Not imported: `Dungeon.pic` and
# `Scroll.spr`, which no 1.3 or retail code loads (a designer's mock-up of
# the tiles; a scroll unlike the quest panel's).
DUNGEON_PICTURES: dict[str, list[str]] = {
    "clues_list": ["Dung_Bd.pic"],
    "clues_list_buttons": ["Dun_Bar.pic"],
    "clue_detail": ["Clueback.pic"],
    "clue_detail_buttons": ["Cluebutn.pic"],
    "dungeon_treasure": ["Staceybk.pic"],
    "card_browser": ["Tradscrn.pic"],
    "card_banner": ["Endtop.pic"],
    "fifth_wizard": ["5thwiz.pic"],
    "win_game": ["Wingame.pic"],
}
PIC_SCREENS.update(DUNGEON_PICTURES)
PIC_CUT |= {"clues_list_buttons", "clue_detail_buttons", "card_banner"}
PIC_PALETTES.update({
    "clues_list": ["Dung_Bd.pic"],
    "clues_list_buttons": ["Dung_Bd.pic", "Clueback.pic", "Advfac64.pic", "Advinter.pic"],
    "clue_detail": ["Clueback.pic"],
    "clue_detail_buttons": ["Clueback.pic", "Dung_Bd.pic", "Advfac64.pic", "Advinter.pic"],
    "dungeon_treasure": ["Cavebkgd.pic", "Advfac64.pic", "Advinter.pic"],
    "card_browser": ["Advfac64.pic", "Advinter.pic"],
    "card_banner": ["Advfac64.pic", "Advinter.pic"],
    "fifth_wizard": ["5thwiz.pic"],
    "win_game": ["Wingame.pic"],
})
PIC_OPAQUE |= set(DUNGEON_PICTURES) - PIC_CUT


# ====================================================== THE WIZARDS' HALL ==
#
# THE WIZARDS' WINDOW'S STILLS (2026-10-27, the owner: *"With 1997 stills"*
# — NO movies). 1997's F6 window was a DLL of its own, `Statwin.dll`
# (1 May 1997; its 1.3 source is `statwin/src/main.cpp`), and its pictures
# are the only art of the whole install that is not `.pic` or `.spr`:
# plain WINDOWS BITMAPS, 24 bits a pixel, in `Statwin/` (dated 1996), which
# the DLL loads by name (`g_statwin_asset_dir`, "statwin\\") and blits
# with a colour of its own made clear (`set_transparent_color`):
#   - the hall (`Wizbg.bmp`, 640 x 480): opaque;
#   - each wizard's figure (`Blu/Grn/Wht/Red/Blk-Sprt.bmp`): pure green
#     0x00FF00 clear (`set_transparent_color(0xff00)`, main.cpp 2364);
#   - his staff, lit and drained (`S-*wizy.bmp`, `S-*wizr.bmp`): black
#     clear (`set_transparent_color(0)`, 2398, 2408);
#   - his gem cluster (`W/R/U/G/B-Mana.bmp`, 48 x 48): opaque, its pieces
#     cut at fixed places (`g_town_mana_source_rects`; [WizardsPicture]);
#   - the skulls of the hero's wins (`1/2/3/4/5/8/12skulls.bmp`, 640 x
#     240): black clear (2643);
#   - a beaten wizard's own room (`Room-Wht/Red/Blu/Grn/Blk.bmp`, 640 x
#     480): opaque (`show_color_missing_message`, 2072).
# They are made RGBA here, the clear colour's pixels — EXACTLY that colour,
# as the DLL's blit tested it — given alpha 0, so the game draws them as
# they are. Left out: the movies (100 MB of Indeo 4, the owner's ruling),
# the erasing patches (`*-Mask.bmp`: the hall's own ground again, 59 pixels
# apart; the game draws the hall afresh instead), the monster's room and
# `Mana.bmp` (never shown — docs/adventure-unused-1997-features.md).
# Read by [WizardsPicture], the hero pane's Wizards tab.
## key -> the 1997 file, under its folder (Manalink 3 trees keep the same
## bitmaps in `Program/statwin/`, byte for byte; the two-part name reaches
## either).
STATWIN_PICTURES: dict[str, list[str]] = {"wizards_ground": ["Statwin/Wizbg.bmp"]}
## Our colour words to Statwin's file-name stems: figure, staff, cluster,
## room.
STATWIN_STEMS: dict[str, tuple[str, str, str, str]] = {
    "black": ("Blk", "Bk", "B", "Blk"),
    "blue": ("Blu", "Bu", "U", "Blu"),
    "green": ("Grn", "G", "G", "Grn"),
    "red": ("Red", "R", "R", "Red"),
    "white": ("Wht", "W", "W", "Wht"),
}
for _color, (_figure, _staff, _cluster, _room) in STATWIN_STEMS.items():
    STATWIN_PICTURES["wizards_figure_" + _color] = ["Statwin/%s-Sprt.bmp" % _figure]
    STATWIN_PICTURES["wizards_staff_lit_" + _color] = ["Statwin/S-%swizy.bmp" % _staff]
    STATWIN_PICTURES["wizards_staff_drained_" + _color] = ["Statwin/S-%swizr.bmp" % _staff]
    STATWIN_PICTURES["wizards_gems_" + _color] = ["Statwin/%s-Mana.bmp" % _cluster]
    STATWIN_PICTURES["wizards_room_" + _color] = ["Statwin/Room-%s.bmp" % _room]
## The skull pictures by the least wins each stands for
## (`duel_wins_to_skull_index`, main.cpp 2720).
STATWIN_SKULLS: tuple[int, ...] = (1, 2, 3, 4, 5, 8, 12)
for _step in STATWIN_SKULLS:
    STATWIN_PICTURES["wizards_skulls_%d" % _step] = ["Statwin/%dskulls.bmp" % _step]
## The colour each still is drawn with made clear, by key; absent: opaque.
GREEN_CLEAR = (0, 255, 0)
BLACK_CLEAR = (0, 0, 0)
STATWIN_CLEAR: dict[str, tuple[int, int, int]] = {}
for _key in STATWIN_PICTURES:
    if _key.startswith("wizards_figure_"):
        STATWIN_CLEAR[_key] = GREEN_CLEAR
    elif _key.startswith(("wizards_staff_", "wizards_skulls_")):
        STATWIN_CLEAR[_key] = BLACK_CLEAR
PIC_SCREENS.update(STATWIN_PICTURES)


def read_bmp(data: bytes) -> tuple[int, int, bytes]:
    """A Windows bitmap -> `(width, height, rgb)`, rows top to bottom.

    Only what `Statwin/` holds and the DLL read (`DibState::load_bitmap`,
    main.cpp 892): a `BITMAPINFOHEADER` (or larger), 24 bits a pixel,
    uncompressed (`BI_RGB`), stored bottom-up — or top-down when its height
    is negative — each row padded to four bytes, blue-green-red. Raises
    ValueError on anything else."""
    if len(data) < 54 or data[:2] != b"BM":
        raise ValueError("not a Windows bitmap")
    offset = struct.unpack_from("<I", data, 10)[0]
    header = struct.unpack_from("<I", data, 14)[0]
    if header < 40:
        raise ValueError("an OS/2 bitmap header (%d bytes)" % header)
    width, height = struct.unpack_from("<ii", data, 18)
    bits, compression = struct.unpack_from("<HI", data, 28)
    if bits != 24 or compression != 0:
        raise ValueError("%d bits a pixel, compression %d (only 24-bit BI_RGB)"
                         % (bits, compression))
    top_down = height < 0
    height = abs(height)
    if width <= 0 or height == 0 or width > PIC_MAX_SIDE or height > PIC_MAX_SIDE:
        raise ValueError("a %d x %d bitmap" % (width, height))
    stride = (width * 3 + 3) & ~3
    if offset + stride * height > len(data):
        raise ValueError("cut short: %d bytes of pixels, %d wanted"
                         % (len(data) - offset, stride * height))
    rgb = bytearray(width * height * 3)
    for y in range(height):
        row = offset + stride * (y if top_down else height - 1 - y)
        line = data[row:row + width * 3]
        out = y * width * 3
        rgb[out + 0:out + width * 3:3] = line[2::3]
        rgb[out + 1:out + width * 3:3] = line[1::3]
        rgb[out + 2:out + width * 3:3] = line[0::3]
    return width, height, bytes(rgb)


def clear_colour(rgb: bytes, colour: tuple[int, int, int]) -> bytes:
    """RGB -> RGBA, every pixel of exactly [param colour] clear (alpha 0,
    its colour kept), every other one opaque — the DLL's blit, which skips
    the pixels equal to its transparent colour."""
    key = bytes(colour)
    rgba = bytearray(len(rgb) // 3 * 4)
    rgba[0::4] = rgb[0::3]
    rgba[1::4] = rgb[1::3]
    rgba[2::4] = rgb[2::3]
    alpha = bytearray(b"\xff" * (len(rgb) // 3))
    for i in range(len(rgb) // 3):
        if rgb[i * 3:i * 3 + 3] == key:
            alpha[i] = 0
    rgba[3::4] = alpha
    return bytes(rgba)


def _raw_bmp_rgba(key: str, path: Path) -> tuple[int, int, bytes, bool] | None:
    """One Statwin bitmap -> `(width, height, pixels, alpha)`, its clear
    colour applied ([constant STATWIN_CLEAR]), or None. Never raises."""
    try:
        width, height, rgb = read_bmp(path.read_bytes())
    except (ValueError, OSError, struct.error) as err:
        print("  %-24s SKIPPED %s (%s)" % (key, path.name, err))
        return None
    colour = STATWIN_CLEAR.get(key)
    if colour is None:
        return width, height, rgb, False
    return width, height, clear_colour(rgb, colour), True


# THE ADVENTURE'S CARD VALUES (2026-10-23, the owner: *"study how, which
# cards are available where and how the price of the cards is determined"*).
# The 1997 town shop prices a card with `CalculateCardShopPrice` (1.3
# 004f1cce) from the program's own card table — its type, colour, cost,
# power and toughness, keyword and ability bits, a hand-tuned value
# (`ai_base_value`, -2 to 3) and a hand-picked list of staples
# (`extra_ability` 0x200, priced double) — and offers only cards of the base
# set (`expansion`) not barred (0x900, 0x180). Those numbers live nowhere
# but in the program, so they are read out of the player's own
# `Shandalar.exe` (or `Magic.exe`): the table is found by its first five
# rows, the basic lands, 72 bytes apart, in whichever build the player has;
# each row's full name is `Info.csv`'s for its card id, and its shop rarity
# `Concise.csv`'s (`LoadCardRaritiesAndCsvOffsets`). Written beside the
# skin's pictures as `adventure_cards.json`; [CardValue] prices with it, and
# from the card's own stats without it.
CARD_TABLE_PROGRAMS = ["Shandalar.exe", "Magic.exe"]
CARD_ROW = 72
CARD_VALUES_KEY = "adventure_cards"


def find_card_table(data: bytes) -> int:
    """The offset of the 1997 card table in a program, or -1: the row whose
    name is Swamp with Island, Forest, Mountain and Plains following."""
    names = [b"Swamp\0", b"Island\0", b"Forest\0", b"Mountain\0", b"Plains\0"]
    at = data.find(names[0])
    while at >= 1:
        row = at - 1
        if all(data[row + CARD_ROW * i + 1:row + CARD_ROW * i + 1 + len(n)] == n
               for i, n in enumerate(names)):
            return row
        at = data.find(names[0], at + 1)
    return -1


def read_card_table(data: bytes, row: int) -> list[dict]:
    """The table's rows from [param row] until one has no name: the fields
    the shop's price and offer read (`card_data_t`, 72 bytes)."""
    rows = []
    while row + CARD_ROW <= len(data):
        record = data[row:row + CARD_ROW]
        name = record[1:20].split(b"\0")[0]
        if not name or not all(32 <= ch < 127 for ch in name):
            break
        cc0, cc1 = struct.unpack_from("<bb", record, 0x2b)
        power, tough = struct.unpack_from("<hh", record, 0x2e)
        code, static, extra = struct.unpack_from("<III", record, 0x34)
        rows.append({"short": name.decode("latin-1"),
                     "id": struct.unpack_from("<H", record, 0x24)[0],
                     "type": record[0x28], "color": struct.unpack_from("<b", record, 0x2a)[0],
                     "cc0": cc0, "cc1": cc1, "power": power, "tough": tough,
                     "code": code, "static": static, "extra": extra,
                     "rarity": record[0x40], "exp": record[0x42],
                     "ai": struct.unpack_from("<i", record, 0x44)[0]})
        row += CARD_ROW
    return rows


def _csv_by_id(path: Path, column: int) -> dict[int, str]:
    out: dict[int, str] = {}
    try:
        for fields in csv.reader(path.read_text(encoding="latin-1").splitlines()):
            if len(fields) > column and fields[0].strip().isdigit():
                out[int(fields[0])] = fields[column].strip()
    except OSError:
        pass
    return out


## `Info.csv`'s "Occuran." words as the shop's rarity (`GetCardRarity`).
OCCURRENCE = {"common": 1, "uncommon": 2, "rare": 3, "special": 3}


def card_values(rows: list[dict], names: dict[int, str],
                rarities: dict[int, int], occurrences: dict[int, str] | None = None
                ) -> dict[str, dict]:
    """The table keyed by each card's full name: `vanilla` where its code
    is the plain creature's (`card_dummy`, the pointer most rows share),
    `rarity` the shop's (`Concise.csv`, else `Info.csv`'s "Occuran.")."""
    occurrences = occurrences or {}
    common = collections.Counter(r["code"] for r in rows).most_common(1)
    dummy = common[0][0] if common else 0
    out: dict[str, dict] = {}
    for r in rows:
        name = names.get(r["id"], "")
        if not name or name in out:
            continue
        entry = {k: r[k] for k in ("id", "type", "color", "cc0", "cc1", "power",
                                   "tough", "static", "extra", "exp", "ai")}
        entry["vanilla"] = r["code"] == dummy
        entry["rarity"] = rarities.get(r["id"], OCCURRENCE.get(
            occurrences.get(r["id"], "").strip().lower(), 1))
        out[name] = entry
    return out


def import_card_values(index: dict[str, Path], dest: Path) -> bool:
    """Write `<dest>/adventure_cards.json` from the player's program and
    its card lists; True when it was written. Reports and returns."""
    program = _first_of(index, CARD_TABLE_PROGRAMS)
    if program is None:
        return False
    try:
        data = program.read_bytes()
    except OSError as err:
        print("  %-24s SKIPPED %s (%s)" % (CARD_VALUES_KEY, program.name, err))
        return False
    row = find_card_table(data)
    if row < 0:
        print("  %-24s SKIPPED %s (no card table in it)" % (CARD_VALUES_KEY, program.name))
        return False
    rows = read_card_table(data, row)
    info = index.get("info.csv")
    names = _csv_by_id(info, 1) if info is not None else {}
    occurrences = _csv_by_id(info, 8) if info is not None else {}
    rarities: dict[int, int] = {}
    concise = index.get("concise.csv")
    if concise is not None:
        try:
            for line in concise.read_text(encoding="latin-1").splitlines():
                bits = line.split()
                if len(bits) == 3 and bits[0].isdigit() and bits[1].isdigit():
                    rarities[int(bits[0])] = int(bits[1])
        except OSError:
            pass
    values = card_values(rows, names, rarities, occurrences)
    if not values:
        print("  %-24s SKIPPED %s (no card named in Info.csv)" % (CARD_VALUES_KEY, program.name))
        return False
    (dest / (CARD_VALUES_KEY + ".json")).write_text(json.dumps(
        {"source": program.name, "cards": values}, sort_keys=True) + "\n",
        encoding="utf-8")
    print("  %-24s <- %s (%d cards)" % (CARD_VALUES_KEY, program.name, len(values)))
    return True


# THE CARD SELLER'S HINTS (2026-10-23, the owner: *"Build all trade
# features"*). The 1997 town shop's seller suggests what a card on offer
# does with one the hero owns (`LoadTownHintMetadata`, 1.3 004184d2): the
# player's `Hints.txt` holds 245 of them — a line `.<id> <id or -1>
# <difficulty letters A-D> (comment)`, then one line of what the two do.
# Read with the cards named by `Info.csv`, as `adventure_hints.json`.
HINTS_KEY = "adventure_hints"
HINT_LEVELS = {"A": 1, "B": 2, "C": 4, "D": 8}


def card_hints(text: str, names: dict[int, str]) -> list[dict]:
    """The hints of a `Hints.txt`: `{first, second, levels, text}`, the
    cards by name (`second` "" for a single card), `levels` a bit for each
    difficulty letter. An entry whose card is not named is left out."""
    out: list[dict] = []
    head: list[str] | None = None
    for raw in text.splitlines():
        line = raw.strip()
        if line.startswith("."):
            head = line[1:].split()
            continue
        if not line or head is None:
            continue
        bits, head = head, None
        if len(bits) < 3 or not bits[0].lstrip("-").isdigit() or not bits[1].lstrip("-").isdigit():
            continue
        first = names.get(int(bits[0]), "")
        second = names.get(int(bits[1]), "") if int(bits[1]) >= 0 else ""
        if not first or (int(bits[1]) >= 0 and not second):
            continue
        levels = 0
        for letter in bits[2]:
            levels |= HINT_LEVELS.get(letter.upper(), 0)
        out.append({"first": first, "second": second, "levels": levels, "text": line[:256]})
    return out


def import_card_hints(index: dict[str, Path], dest: Path) -> bool:
    """Write `<dest>/adventure_hints.json` from the player's `Hints.txt`;
    True when it was written. Reports and returns."""
    source = index.get("hints.txt")
    info = index.get("info.csv")
    if source is None or info is None:
        return False
    try:
        text = source.read_text(encoding="cp1252", errors="replace")
    except OSError as err:
        print("  %-24s SKIPPED %s (%s)" % (HINTS_KEY, source.name, err))
        return False
    hints = card_hints(text, _csv_by_id(info, 1))
    if not hints:
        print("  %-24s SKIPPED %s (no hint read)" % (HINTS_KEY, source.name))
        return False
    (dest / (HINTS_KEY + ".json")).write_text(json.dumps(
        {"source": source.name, "hints": hints}, sort_keys=True) + "\n",
        encoding="utf-8")
    print("  %-24s <- %s (%d hints)" % (HINTS_KEY, source.name, len(hints)))
    return True


# THE WISE MAN'S WORDS (2026-10-23). `Advblocks.txt` holds sixteen blocks
# between `STARTBLOCK` and `ENDBLOCK` lines (comments between them): four
# "city blocks" — the news of a wizard (a male one's, then the linked
# towns', then a World Magic's, then a female wizard's) — and twelve tales
# of long ago, each in pages parted by three blank lines (1.3
# `RunWisemanAdviceSequence`). Read as `adventure_wise_words.json`:
# `{city: [4 texts], tales: [12 lists of pages]}`; [WiseMan] speaks them.
WISE_WORDS_KEY = "adventure_wise_words"


def wise_words(text: str) -> dict:
    """The blocks of an `Advblocks.txt`: `{city, tales}` (see above), the
    pages without their trailing line breaks."""
    blocks: list[list[str]] = []
    plain = text.replace("\r", "")
    at = 0
    while True:
        start = plain.find("STARTBLOCK\n", at)
        if start < 0:
            break
        end = plain.find("ENDBLOCK", start)
        if end < 0:
            break
        body = plain[start + len("STARTBLOCK\n"):end]
        pages = body.split("\n\n\n\n")[:-1] if "\n\n\n\n" in body else [body]
        blocks.append([page.rstrip("\n") for page in pages if page.strip()])
        at = end + len("ENDBLOCK")
    city = ["\n\n".join(block) for block in blocks[:4]]
    return {"city": city, "tales": blocks[4:]}


def import_wise_words(index: dict[str, Path], dest: Path) -> bool:
    """Write `<dest>/adventure_wise_words.json` from the player's
    `Advblocks.txt`; True when it was written."""
    source = index.get("advblocks.txt")
    if source is None:
        return False
    try:
        words = wise_words(source.read_text(encoding="cp1252", errors="replace"))
    except OSError as err:
        print("  %-24s SKIPPED %s (%s)" % (WISE_WORDS_KEY, source.name, err))
        return False
    if len(words["city"]) < 4 or not words["tales"]:
        print("  %-24s SKIPPED %s (no blocks read)" % (WISE_WORDS_KEY, source.name))
        return False
    (dest / (WISE_WORDS_KEY + ".json")).write_text(json.dumps(words, sort_keys=True) + "\n",
                                                encoding="utf-8")
    print("  %-24s <- %s (%d tales)" % (WISE_WORDS_KEY, source.name, len(words["tales"])))
    return True


def import_pic_screens(index: dict[str, Path], dest: Path) -> None:
    """Decode each raw `.pic` screen into `<dest>/<key>.png`.

    Down the SAME path as every MANIFEST row that names a raw file
    ([import_raw_texture]) — these keys are simply not in the MANIFEST,
    because nothing asks for them yet. Like every other optional step, it
    reports and returns rather than raising.
    """
    for key, candidates in PIC_SCREENS.items():
        source = _first_of(index, candidates)
        if source is None:
            continue
        import_raw_texture(key, source, index, dest)


# ==================================== THE RAW 1997 ART, DECODED IN PLACE ==
#
# ALL THE ART, OUT OF THE PLAYER'S OWN DISC. The owner, 2026-09-09:
# *"all art should be available in original install! (If we added
# something new ourselves, we can supply it no problem, like stone
# grinding sound...)"* — and, the same day, *"check this repo for art
# extraction tools for original shandalar and use it to reach all art!"*
#
# WHAT WAS ACTUALLY MISSING, and it was not a decoder. `decode_pic` and
# `decode_spr` have read both 1997 formats since 2026-09-03. What the
# MANIFEST held was ninety rows that named ONLY somebody else's
# `*.pic.png` CONVERSION, so with the conversion door shut (the ruling of
# 2026-09-09) a 1997 disc reached 68 of 163 keys while the files it needed
# sat unread in `Duelart/`, `Cardart/` and `Dbart/`. Every one of those
# rows now names the RAW 1997 file — and since 2026-10-15 nothing else
# (the conversions and the conversion door are gone) — and the loop in
# [main] DECODES every texture instead of copying it.
# One path, not ninety special cases: the row says which file, this
# section says how to turn one into a PNG.
#
# ------------------------------------------------------- THE PALETTE --
#
# A `.pic` carries its own colours only when it is a full screen (an
# `M0`/`M1` block: `Title.pic`, `Menubak.pic`, `Advfac64.pic`). Every
# other one — all of `Duelart/`, `Cardart/` and `Dbart/` — is bare
# indices and takes `Duelpalall.tr`, the duel palette the enemy faces
# already use (ROGUE_PALETTE_TR).
#
# THAT CHOICE IS MEASURED, not assumed (2026-09-09, against the owner's
# install with the s30 checkout beside it as the oracle). For all 84
# texture keys that have both a raw 1997 file and an s30 conversion, the
# DECODED INDEX BUFFER is byte-identical to the indices in the
# conversion — 84 of 84, which is the decoder proving itself again — and
# `Duelpalall.tr` agrees with the conversion's own PLTE on every index
# those pictures use, with exactly two families of exception, both of
# which are the CONVERTER'S DEFAULT COLOUR showing through rather than
# art:
#
#   * INDEX 0 is not defined by `Duelpalall.tr` at all (the file names
#     236 of 256 slots; 0 and 236-254 are absent). s30's tree renders it
#     WHITE in one run of the converter (`Winbk_Phasecombat`,
#     `Grave_*`, `Winbk_Attacksword`) and BLACK in another
#     (`Winbk_Phase`, `Terr_Blackpict`, `Damage`) — and `Winbk_Phase`
#     and `Winbk_Phasecombat` are the SAME icon strip laid out twice, so
#     s30's own tree contradicts itself and neither reading can be the
#     art. All five `.pic` files in the install that carry a palette of
#     their own put (0,0,0) at index 0, so BLACK it is, which is also
#     what `read_tr_palette` already leaves an unnamed slot.
#   * INDEX 191 is `255 255 255` on the LAST line of `Duelpalall.tr`,
#     and `Duelpal.tr` says the same. The half of s30's conversions that
#     defaulted to black render it black, and `Damage.pic` is the proof
#     that they are wrong: its mask half is `{0, 2, 190, 191}`, i.e. two
#     dark tones and two light ones, and only with 191 WHITE does that
#     mask read as a silhouette on a pale ground rather than as noise.
#
# So the palette here is the 1997 file's, and where it and a conversion
# disagree the conversion is the one that lost a line.
#
# ---------------------------------------------------- THE TRANSPARENCY --
#
# `mp_pic_tools/pic2png.py` hangs PNG `tRNS` on index 255 unconditionally
# (`image.info["transparency"] = 255`), and for the bare-index files that
# is right: 255 is the border value of every mask half in the set
# (measured: `Winbk_Attacksword` 320/320 border pixels, `Summon` 388/388,
# `Winbk_Attackbones` 1587 of 1624), so it is the 1997 format's
# transparent index and `MiniCard.masked_sprite` reads it back as one.
#
# IT IS NOT RIGHT FOR A FILE WITH ITS OWN PALETTE, and `Title.pic` is the
# counter-example: 174 of its pixels are index 255, its own `M0` block
# says that colour is white, and they are part of the picture. A backdrop
# that carries its colours also owns index 255, so those come out OPAQUE
# — which is what `import_pic_screens` has always done and what makes
# `title_background` match s30's conversion pixel for pixel.
#
# THE RULE, then: own palette -> opaque RGB; no palette -> RGBA with
# index 255 clear. Under it, 68 of the 84 keys come out RGBA-IDENTICAL to
# the s30 conversion the game used to be handed, and the other 16 differ
# only where s30's converter default was showing (the two indices above).

## The palette a bare-index `.pic` takes: the duel palette, then the two
## `.pic` files whose own `M0` block stands in for it if the `.tr` is
## missing from a player's copy. They differ from the `.tr` only at
## indices 191 (254,254,254 against 255,255,255) and 255 (which is
## written clear anyway), so a fallback changes nothing that shows.
PIC_PALETTE: list[str] = ROGUE_PALETTE_TR + ROGUE_PALETTE_PIC
## `Statbutt.spr` and the other adventure sprites take `Todpal.tr` —
## `spr2png.py`'s own default, and the one that puts a white sun, a blue
## drop, a green tree, a red dragon and a black skull in the sheet's
## first five cells (looked at, 2026-09-09). The duel palette renders the
## same file in mud.
SPR_PALETTE: list[str] = ["Todpal.tr"]
## The 1997 picture format's transparent index — see THE TRANSPARENCY.
PIC_CLEAR = 255


PicRgba = tuple[int, int, bytes, bool]


def _raw_pic_rgba(key: str, path: Path, palette: bytes | None,
                  opaque: bool = False, cut: bool = False) -> PicRgba | None:
    """One raw `.pic` -> `(width, height, pixels, alpha)`, or None.

    `alpha` says whether `pixels` is RGBA (bare-index file, 255 clear) or
    RGB (the file brought its own palette, or [param opaque] asks for the
    whole picture in the palette given). [param cut] is a sheet the 1997
    game cut sprites out of: RGBA with index 0 clear, the sprite's own
    transparency, in the file's palette, else the one given. NEVER
    RAISES: a player's copy can hold a file this cannot read and one of
    those must not end the import — the same guard `_cut_masked_pic` has
    carried since a real CD was first handed to this importer.
    """
    try:
        width, height, indices, own = decode_pic(path.read_bytes())
    except (ValueError, IndexError, OSError, struct.error) as err:
        print("  %-24s SKIPPED %s (%s)" % (key, path.name, err))
        return None
    if cut and (own is not None or palette is not None):
        return width, height, paint(indices, own if own is not None else palette), True
    if own is not None:
        rgb = bytearray(len(indices) * 3)
        for i, value in enumerate(indices):
            rgb[i * 3:i * 3 + 3] = own[value * 3:value * 3 + 3]
        return width, height, bytes(rgb), False
    if palette is None:
        print("  %-24s SKIPPED %s (no palette in it and none beside it)"
              % (key, path.name))
        return None
    if opaque:
        rgb = bytearray(len(indices) * 3)
        for i, value in enumerate(indices):
            rgb[i * 3:i * 3 + 3] = palette[value * 3:value * 3 + 3]
        return width, height, bytes(rgb), False
    alpha = bytes(0 if value == PIC_CLEAR else 255 for value in indices)
    return width, height, paint(indices, palette, alpha), True


# ------------------------------------------------------- THE .SPR SHEETS --
#
# `Statbutt.spr` is the one MANIFEST row whose 1997 file is a SPRITE, and
# it needs the step `.pic` does not: sixteen frames laid out on one sheet.
#
# THE FRAMES ARE NOT ALL THE SAME SIZE — 5 of 48x48, 3 of 84x24, 3 of
# 73x24, 3 of 49x24, one 25x161 and one 15x18 — and the sheet is a grid of
# 48x48 cells, so a frame WIDER than its cell is CLIPPED to it. That is
# not a licence taken here: laying the sixteen out at a 48 px pitch and
# clipping reproduces s30's own `Statbutt.spr.png` byte for byte on all
# 36 864 indices (2026-09-09), because their tiler pastes at the same
# pitch and each frame's overflow is overwritten by the next one. Ours
# clips instead of smearing, which is the same picture and a kinder file.
#
# Do NOT copy `spr2png.py`'s tiler itself: `modulo = min(1240 // width,
# len(bitmaps))` DROPS THE TAIL of a sheet whose frames are wider than
# 1240/count, which is why s30's `16faces.spr.png` carries nine of the
# fourteen portraits (Provenance.md, the `mp_pic_tools` row).
## key -> (candidate names, cells, cell width, cell height).
SPR_SHEETS: dict[str, tuple[list[str], int, int, int]] = {
    "stat_buttons": (["Statbutt.spr"], 16, 48, 48),
    "begin_menu": (["Begin.spr"], 18, 265, 24),
}
## THE WORLD'S SHEETS: frames (each file's last 3 x 1 frame is the format's
## end marker and is left out), the one frame size each file has, and how
## many to a row. CSTLINE1's seven to a row and LAND's five are the
## original's own rows (an edge row per quarter; a colour per column).
WORLD_SHEETS: dict[str, tuple[int, int, int, int]] = {
    "world_landtile": (6, 128, 64, 6),
    "world_cstline1": (84, 64, 32, 7),
    "world_land": (55, 128, 83, 5),
    "world_land2": (55, 128, 83, 5),
    "world_sland": (55, 128, 83, 5),
    "world_sland2": (55, 128, 83, 5),
    "world_roads": (12, 128, 64, 6),
    "world_locatn01": (24, 128, 128, 6),
    "world_locatn02": (12, 192, 192, 6),
    "world_locatn03": (24, 128, 128, 6),
    "world_locatn04": (12, 192, 192, 6),
    "world_locatn05": (24, 128, 128, 6),
    "world_locatn06": (12, 192, 192, 6),
    "world_locatn07": (24, 128, 128, 6),
    "world_castles1": (12, 192, 192, 6),
    "world_castles2": (12, 192, 192, 6),
    "world_ego_m": (40, 154, 108, 5),
    "world_ego_f": (40, 154, 108, 5),
    "world_sego_f": (40, 154, 108, 5),
    "world_magics": (60, 52, 54, 12),
    "world_amulets": (5, 12, 17, 5),
    "world_map_tiles": (54, 13, 20, 16),
    "quest_scroll": (2, 237, 115, 2),
    "quest_clock": (8, 67, 88, 8),
    "quest_sunmoon": (14, 67, 88, 14),
    "quest_days": (6, 67, 88, 6),
}
## THE CREATURES WALKING THE WORLD (2026-10-23, part B): the sheets 1.3
## `LoadCreatureEncounterSprites` (world_lair_monster_slots.c:38-279)
## loads for the creatures' table, a BODY and a SHADOW per creature, by
## the table's row (the part B creature spec, §9). Every one is the hero's
## grid exactly — 40 frames of 154 x 108, five to a row (eight headings
## of five steps; frame ((heading + 2) & 7) * 5 + step), then the format's
## 3 x 1 end marker, left out — and every frame but the first carries -1
## as its top clip: the first's (60-73) is the sheet's anchor, the
## height above the creature's feet its frame's top stands (the shadow
## is drawn at its body's). In the install's `Spr/` (a source tree's
## `Program/SPR/`; the 640 x 480 set, the Spr800/Spr1024 copies being
## 1.25x and 1.6x), painted with the world frame's palette like the hero. The key is `world_creature_` + the
## file's name in lower case, bodies and shadows alike (`BK_FWZ.SPR` ->
## world_creature_bk_fwz, `SFWZ.SPR` -> world_creature_sfwz). The lair,
## four of the five castle wizards (rows 7, 14, 21, 28) and Arzakon have
## none; the fifth, the Dragon Lord, wears the War Mage's R_AMG; the
## dungeons reuse these (dungeonEncounter.c:337).
CREATURE_BODIES: tuple[str, ...] = (
    "BK_FWZ", "BK_KHT", "BK_MWZ", "BK_LRD", "BK_WG", "BK_AMG",
    "W_MWZ", "W_FWZ", "W_KHT", "W_LRD", "W_WG", "W_AMG",
    "BU_FWZ", "BU_LRD", "BU_MWZ", "BU_WRM", "B_SFR", "BU_AMG",
    "G_MWZ", "G_KHT", "G_FWZ", "G_WRM", "G_LRD", "G_AMG",
    "R_FWZ", "R_MWZ", "TROLL", "R_LRD", "R_WRM", "R_AMG",
    "M_TSK", "M_TRL", "M_APE", "M_CEN2", "M_WG", "M_FNG", "M_CEN", "M_LRD", "M_KHT",
    "M_FWZ",
    "BK_DJN", "G_DJN", "R_DJN", "BU_DJN",
    "DG_BRU", "DG_UWB", "DG_GWR", "DG_RBG", "DG_WUG",
)
CREATURE_SHADOWS: tuple[str, ...] = (
    "SFWZ", "SB_KHT", "SMWZ", "SB_LRD", "SBK_WG", "SB_AMG",
    "SW_MWZ", "SKHT", "SW_LRD", "SW_WG", "SW_AMG",
    "SU_LRD", "SWRM", "SB_SFT", "SU_AMG",
    "SG_LRD", "SG_AMG",
    "SR_FWZ", "STRL", "SR_LRD", "SR_WRM", "SR_AMG",
    "SM_TSK", "SM_TRL", "SM_APE", "SM_CEN", "SM_WG", "SM_FNG", "SM_CEN2", "SM_LRD",
    "SDJN", "S_DG",
)
CREATURE_PREFIX = "world_creature_"


def creature_sheet_key(stem: str) -> str:
    """A creature sheet's skin key: `BK_FWZ` -> `world_creature_bk_fwz`."""
    return CREATURE_PREFIX + stem.lower()


## key -> its `.SPR` file, bodies then shadows.
CREATURE_SHEETS: dict[str, str] = {creature_sheet_key(stem): stem + ".SPR"
                                   for stem in CREATURE_BODIES + CREATURE_SHADOWS}
for _key, _file in CREATURE_SHEETS.items():
    MANIFEST[_key] = ["spr/" + _file.lower(), _file.lower()]
    WORLD_SHEETS[_key] = (40, 154, 108, 5)
## THE CASTLE AND DUNGEON BOARD'S SHEETS (2026-10-27, part C; their
## MANIFEST rows say what each frame is): the eight tile sheets are 64 x 64
## frames twelve to a row, keeping the files' groups of twelve in rows —
## 48 frames for a dungeon's (768 x 256), 60 for a castle's (768 x 320,
## the wizard's poses on the fifth row) — each file's 3 x 1 end marker
## left out. `Dungbutt.spr` has no end marker and four frames of four
## sizes (201 x 281, 40 x 62, 24 x 62, 39 x 62): each stands at its
## 201 x 281 cell's top left (804 x 281), and its sidecar's `sizes` says
## each frame's own. Painted with the world's palette like the world's
## sheets: the board's own ground, `CaveBkgd.pic`, differs from it only at
## indices 251-254, which no board sheet uses, and by 3 steps of 255 at
## most elsewhere — the same colours at the VGA's 6 bits a channel
## (measured 2026-10-27). Kept apart from WORLD_SHEETS because
## WorldArt.LAYOUT mirrors that table row for row (a test holds it); the
## board's screen (stage C2) adds these rows there.
DUNGEON_SHEETS: dict[str, tuple[int, int, int, int]] = {
    "dungeon_tiles_1": (48, 64, 64, 12),
    "dungeon_tiles_2": (48, 64, 64, 12),
    "dungeon_tiles_3": (48, 64, 64, 12),
    "dungeon_tiles_black": (60, 64, 64, 12),
    "dungeon_tiles_blue": (60, 64, 64, 12),
    "dungeon_tiles_green": (60, 64, 64, 12),
    "dungeon_tiles_red": (60, 64, 64, 12),
    "dungeon_tiles_white": (60, 64, 64, 12),
    "dungeon_plaques": (4, 201, 281, 4),
}
## THE ICONS' SHEETS (2026-12-04; their MANIFEST rows say what each frame
## is and where 1.3 loads it): every frame of the file in its order, the
## format's 3 x 1 end marker left out (`Compnew.spr` and `Days.spr` carry
## one; the rest end without), the cell the largest frame's size, and how
## many to a row — `town_medallions` six, `town_rings` the file's rows of
## four (ring, bubble middle, left cap, right cap), the word boxes their
## sets of nine. A sheet whose frames are of several sizes (`town_rings`,
## `shop_buttons`, `world_map_extras`) stands each frame at its cell's top
## left and says each one's own in its sidecar's `sizes`, as
## `dungeon_plaques` does. Kept apart from WORLD_SHEETS, which
## WorldArt.LAYOUT mirrors row for row (a test holds it).
ICON_SHEETS: dict[str, tuple[int, int, int, int]] = {
    "town_medallions": (24, 96, 72, 6),
    "town_rings": (16, 94, 56, 4),
    "shop_buttons": (12, 199, 273, 6),
    "shop_any_done": (3, 97, 27, 3),
    "world_compass": (4, 55, 88, 4),
    "world_vignettes": (30, 84, 68, 10),
    "world_minimap_marks": (31, 31, 31, 13),
    "world_map_extras": (21, 23, 23, 21),
    "dialog_box": (36, 16, 16, 9),
    "dialog_box2": (36, 16, 16, 9),
    "draft_compass": (5, 55, 87, 5),
    "draft_days": (6, 15, 22, 6),
    "draft_clock": (8, 67, 87, 8),
    "draft_moon": (16, 67, 87, 8),
    "draft_scroll": (2, 237, 116, 2),
}
## The frame of its file a sheet starts at, where that is not the first:
## `world_map_extras` is `Ttsprite.spr` past the frames `world_map_tiles`
## takes (0-53), so neither key's sheet moves.
SPR_FIRST_FRAME: dict[str, int] = {"world_map_extras": WORLD_SHEETS["world_map_tiles"][0]}
## Every sheet cut on a grid and written with a `.json` sidecar of it:
## the world's, the board's and the icons' (and, from PIC_CELLS below, the
## cells cut out of a picture).
SIDECAR_SHEETS: dict[str, tuple[int, int, int, int]] = {
    **WORLD_SHEETS, **DUNGEON_SHEETS, **ICON_SHEETS}
for _key, (_cells, _w, _h, _columns) in SIDECAR_SHEETS.items():
    SPR_SHEETS[_key] = (MANIFEST[_key], _cells, _w, _h)
## How many cells a sheet puts on one row; a sheet not named here is one
## row of every cell. `begin_menu` is one COLUMN, so frame N is row N.
SPR_COLUMNS: dict[str, int] = {"begin_menu": 1}
SPR_COLUMNS.update({key: row[3] for key, row in SIDECAR_SHEETS.items()})
## A sheet whose sprite belongs to a screen with its own palette, not the
## adventure's `Todpal.tr` (SPR_PALETTE): the title menu's `Begin.spr`
## stands on `Menubak.pic` and is painted with that picture's `M0` block
## — gold words and a grey knot with a pink gem, the 1997 title menu.
SPR_PALETTES: dict[str, list[str]] = {"begin_menu": ["Menubak.pic"]}
## THE WORLD'S PALETTE is the one the adventure screen loads,
## `Advfac64.pic`'s `M0` block (`Advinter.pic` carries the same).
## `Todpal.tr` is it within six steps but leaves out indices 250-254, and
## the lairs, towns and castles use 250: painted with it, 133 of their
## pixels came out black (the world-screen survey, 2026-10-22).
SPR_PALETTES.update({key: ["Advfac64.pic", "Advinter.pic"] for key in SIDECAR_SHEETS})
## The icons that stand on a screen of another palette (2026-12-04,
## measured on every index each file uses): the card shop's sprites take
## its ground's, `Buycards.pic` (within 3 steps of 255 of the world's on
## them: the VGA's 6 bits a channel), the world's where it is missing; the
## meeting's word boxes the meeting's, `Prdblk.pic` (the five grounds agree
## on every index `Dbox2.spr` uses; painted with the world's, all 37 of
## them come out wrong).
SPR_PALETTES["shop_buttons"] = ["Buycards.pic", "Advfac64.pic", "Advinter.pic"]
SPR_PALETTES["dialog_box2"] = ["Prdblk.pic", "Prdblu.pic", "Prdgrn.pic", "Prdrd.pic",
                               "Prdwt.pic"]

# --------------------------------------------- CELLS CUT OUT OF A PICTURE --
#
# The button pictures 1.3 cut its sprites out of (`EncodeSpriteFromPage`,
# which leaves index 0 out), and the Embark's difficulty pictures, which
# it blitted whole (2026-12-04; the MANIFEST rows say where each is
# loaded). Each cell is cut where 1.3 cut it — or, for the difficulty
# pictures, where each framed picture lies in its column, the black
# between them left out — and laid on a grid like a sprite sheet's, the
# cell the largest's size, each at its cell's top left, with the same
# `.json` sidecar (no `tops`: a picture's cells have no anchor). Index 0
# is clear unless the key is in PIC_OPAQUE.
## key -> (each cell as [x, y, width, height] in the picture, cells to a
## row).
PIC_CELLS: dict[str, tuple[list[list[int]], int]] = {
    "shop_done": ([[1 + 90 * i, 1, 89, 35] for i in range(3)], 3),
    "list_done": ([[1 + 98 * i, 1, 97, 27] for i in range(3)], 3),
    "embark_difficulty": ([[21, y, 123, 93] for y in (8, 108, 207, 307)], 1),
    "embark_difficulty_lit": ([[21, y, 123, 93] for y in (8, 108, 207, 307)], 1),
    "embark_shields": ([[0, 75 * i, 70, 75] for i in range(5)], 1),
    "embark_shields_pressed": ([[0, 75 * i, 70, 75] for i in range(5)], 1),
}
for _key, (_rects, _columns) in PIC_CELLS.items():
    SIDECAR_SHEETS[_key] = (len(_rects), max(r[2] for r in _rects),
                            max(r[3] for r in _rects), _columns)
## Their palettes, and those of the stats screen's sheet (kept whole,
## index 0 clear: PIC_CUT): none of these pictures has one of its own. The
## shop's Done takes the shop's ground's, as its sprites do; the lists'
## the world frame's (their ground, `Tradscrn.pic`, has none either; the
## shop's differs at index 251, which `Tradbut1.pic` uses); the Embark's
## the screen each stands on, `Menu2.pic` and `Menu3.pic` (the world's
## paints them in noise); the stats sheet the world frame's (`Statbak.pic`,
## the stats screen's ground, agrees with it on all 195 indices it uses).
PIC_PALETTES.update({
    "shop_done": ["Buycards.pic", "Advfac64.pic", "Advinter.pic"],
    "list_done": ["Advfac64.pic", "Advinter.pic"],
    "embark_difficulty": ["Menu2.pic"],
    "embark_difficulty_lit": ["Menu2.pic"],
    "embark_shields": ["Menu3.pic"],
    "embark_shields_pressed": ["Menu3.pic"],
    "hero_stat_plaques": ["Advfac64.pic", "Advinter.pic"],
})
PIC_OPAQUE |= {"embark_difficulty", "embark_difficulty_lit"}
PIC_CUT |= {"hero_stat_plaques"}


def spr_frame_tops(data: bytes) -> list[int]:
    """Every frame's anchor (its header's top clip) in a `.spr` — the
    height above a sprite's foot at which the 1997 world draws it; -1
    where the frame has none, which the game reads as 0."""
    tops: list[int] = []
    offset = 0
    while offset + 12 <= len(data):
        size = struct.unpack_from("<I", data, offset)[0]
        if size == 0xFFFFFFFF or size < 12:
            break
        tops.append(struct.unpack_from("<h", data, offset + 10)[0])
        offset += size
    return tops


def _raw_spr_sheet(key: str, path: Path, palette: bytes | None
                   ) -> tuple[int, int, bytes, list[list[int]]] | None:
    """One `.spr` -> a row of clipped cells as RGBA and every frame's own
    `[width, height]` (the cells' frames only), or None. The cells are the
    file's frames from SPR_FIRST_FRAME's (0 unless named) on."""
    cells, cell_w, cell_h = SPR_SHEETS[key][1:]
    columns = SPR_COLUMNS.get(key, cells)
    first = SPR_FIRST_FRAME.get(key, 0)
    if palette is None:
        print("  %-24s SKIPPED %s (no palette beside it)" % (key, path.name))
        return None
    try:
        frames = decode_spr(path.read_bytes())
    except (ValueError, IndexError, OSError, struct.error) as err:
        print("  %-24s SKIPPED %s (%s)" % (key, path.name, err))
        return None
    if first:
        if len(frames) <= first:
            print("  %-24s SKIPPED %s (no frame past its first %d)"
                  % (key, path.name, first))
            return None
        frames = frames[first:]
    rows = (cells + columns - 1) // columns
    width = cell_w * columns
    height = cell_h * rows
    indices = bytearray(width * height)
    for slot, (frame_w, frame_h, pixels) in enumerate(frames[:cells]):
        left = (slot % columns) * cell_w
        top = (slot // columns) * cell_h
        for y in range(min(frame_h, cell_h)):
            row = pixels[y * frame_w:y * frame_w + min(frame_w, cell_w)]
            start = (top + y) * width + left
            indices[start:start + len(row)] = row
    # Index 0 is the sprite format's transparency (decode_spr's own
    # convention, and `paint` without a mask reads it that way).
    sizes = [[frame_w, frame_h] for frame_w, frame_h, _pixels in frames[:cells]]
    return width, height, paint(bytes(indices), palette), sizes


def _raw_pic_cells(key: str, path: Path, palette: bytes | None
                   ) -> tuple[int, int, bytes, bool, list[list[int]]] | None:
    """One `.pic` -> its PIC_CELLS cells laid on a grid, `(width, height,
    pixels, alpha, sizes)` — RGBA with index 0 clear, or RGB for a key in
    PIC_OPAQUE — or None. In the picture's own palette, else the one
    given. NEVER RAISES, like every raw step."""
    rects, columns = PIC_CELLS[key]
    try:
        width, height, indices, own = decode_pic(path.read_bytes())
    except (ValueError, IndexError, OSError, struct.error) as err:
        print("  %-24s SKIPPED %s (%s)" % (key, path.name, err))
        return None
    table = own if own is not None else palette
    if table is None:
        print("  %-24s SKIPPED %s (no palette in it and none beside it)"
              % (key, path.name))
        return None
    if any(x + w > width or y + h > height for x, y, w, h in rects):
        print("  %-24s SKIPPED %s (%dx%d, too small for its cells)"
              % (key, path.name, width, height))
        return None
    cell_w = max(r[2] for r in rects)
    cell_h = max(r[3] for r in rects)
    rows = (len(rects) + columns - 1) // columns
    sheet_w, sheet_h = cell_w * columns, cell_h * rows
    out = bytearray(sheet_w * sheet_h)
    for slot, (x, y, w, h) in enumerate(rects):
        left = (slot % columns) * cell_w
        top = (slot // columns) * cell_h
        for row in range(h):
            start = (y + row) * width + x
            at = (top + row) * sheet_w + left
            out[at:at + w] = indices[start:start + w]
    sizes = [[w, h] for _x, _y, w, h in rects]
    if key in PIC_OPAQUE:
        rgb = bytearray(len(out) * 3)
        for i, value in enumerate(out):
            rgb[i * 3:i * 3 + 3] = table[value * 3:value * 3 + 3]
        return sheet_w, sheet_h, bytes(rgb), False, sizes
    return sheet_w, sheet_h, paint(bytes(out), table), True, sizes


def write_sidecar(dest: Path, key: str, source: str, sizes: list[list[int]],
                  tops: list[int] | None = None) -> None:
    """`<dest>/<key>.json`, the grid of sheet [param key] (SIDECAR_SHEETS):
    its rows and columns, frames and cell, every frame's anchor for a
    sprite's (`tops`), the file it came from — and, for a sheet whose
    frames are not all its cell's size, each one's own `[width, height]`
    in frame order (`sizes`), so a frame smaller than its cell can be cut
    at its size (part C, for Dungbutt's four; the world's `Worlds.spr` and
    `Ttsprite.spr` carry a few smaller frames too, and say so since)."""
    cells, cell_w, cell_h, columns = SIDECAR_SHEETS[key]
    layout: dict = {"cols": columns, "rows": (cells + columns - 1) // columns,
                    "frames": cells, "frame_width": cell_w, "frame_height": cell_h}
    if tops is not None:
        layout["tops"] = tops
    layout["source"] = source
    if any(size != [cell_w, cell_h] for size in sizes):
        layout["sizes"] = sizes
    (dest / (key + ".json")).write_text(json.dumps(layout) + "\n", encoding="utf-8")


def import_raw_texture(key: str, source: Path, index: dict[str, Path],
                       dest: Path) -> bool:
    """Decode ONE raw 1997 art file into `<dest>/<key>.png`.

    True when the file was written. This is the generic path every
    MANIFEST row that names a `.pic` or a `.spr` goes down; nothing about
    it is per-key except which palette family the file belongs to.
    """
    if key in SPR_SHEETS:
        palette, origin = _resolve_palette(index, SPR_PALETTES.get(key, SPR_PALETTE))
        sheet = _raw_spr_sheet(key, source, palette)
        if sheet is None:
            return False
        width, height, pixels, sizes = sheet
        write_png(dest / (key + ".png"), width, height, pixels, alpha=True)
        if key in SIDECAR_SHEETS:
            first = SPR_FIRST_FRAME.get(key, 0)
            try:
                tops = spr_frame_tops(source.read_bytes())
            except OSError:
                tops = []
            tops = tops[first:first + SIDECAR_SHEETS[key][0]]
            write_sidecar(dest, key, source.name, sizes, tops)
        print("  %-24s <- %s (decoded %dx%d, palette: %s)"
              % (key, source, width, height, origin))
        return True
    if key in PIC_CELLS:
        palette, origin = _resolve_palette(index, PIC_PALETTES.get(key, PIC_PALETTE))
        cut = _raw_pic_cells(key, source, palette)
        if cut is None:
            return False
        width, height, pixels, alpha, sizes = cut
        write_png(dest / (key + ".png"), width, height, pixels, alpha=alpha)
        write_sidecar(dest, key, source.name, sizes)
        print("  %-24s <- %s (%d cells, %dx%d, palette: %s)"
              % (key, source, len(sizes), width, height, origin))
        return True
    if source.suffix.lower() == ".bmp":
        bitmap = _raw_bmp_rgba(key, source)
        if bitmap is None:
            return False
        width, height, pixels, alpha = bitmap
        write_png(dest / (key + ".png"), width, height, pixels, alpha=alpha)
        clear = STATWIN_CLEAR.get(key)
        print("  %-24s <- %s (decoded %dx%d, %s)"
              % (key, source, width, height,
                 "#%02x%02x%02x clear" % clear if clear else "opaque"))
        return True
    palette, origin = _resolve_palette(index, PIC_PALETTES.get(key, PIC_PALETTE))
    decoded = _raw_pic_rgba(key, source, palette, key in PIC_OPAQUE, key in PIC_CUT)
    if decoded is None:
        return False
    width, height, pixels, alpha = decoded
    write_png(dest / (key + ".png"), width, height, pixels, alpha=alpha)
    if key in PIC_CUT or (not alpha and key in PIC_OPAQUE):
        how = "its own, else " + origin
    else:
        how = origin if alpha else "its own"
    print("  %-24s <- %s (decoded %dx%d, palette: %s)"
          % (key, source, width, height, how))
    return True


# ------------------------------------------------ THE SHEETS 1997 NEVER --
#                                                   SHIPPED AS ONE FILE --
#
# Two MANIFEST keys are a GRID of 1997 files rather than one of them, and
# until 2026-09-09 the only way to either was s30's assembled PNG. Both
# assemblies were re-derived here from the raw files and both come out
# PIXEL FOR PIXEL the same picture as s30's sheet (RGB, `Duelpalall.tr`,
# every cell scoring 1.000 against its own file):
#
#   `filter_icons` <- the TWENTY-SEVEN 40x40 medallions in `Dbart/`, nine
#       to a row, in ASCII order of filename: Ability All-Butn Antiquit
#       Arabnite Artifact Artist Astral Blue Castcost / Costcast Creature
#       Dark Enchant Fourth Green Grey Instant Interrupt / Land Legends
#       Power Rarity Red Restrict Sorcery Tough Yellow. That order IS
#       s30's grid — matched cell by cell, not guessed — so
#       `FilterBar.TYPE_CELL` keeps working unchanged, and it settles two
#       cells the shape-matching passes had to argue about: (0,1) is
#       `All-Butn.pic` (the ALL button, read there as "gold, a 5-dot
#       palette") and (0,5) is `Artist.pic` (read as "a fan of cards").
#       `Grey.pic` at (1,6) is the BLACK filter — 1997's own name for it.
#       **`GOLD.pic` is a 28th medallion that this grid does not hold**:
#       s30's sheet has 27 cells and dropped it, and adding it would move
#       every cell after it, so it stays out until somebody moves the
#       game's map with it.
#   `deck_slot_plaques` <- `Bldr01b..05b` over `Bldr01c..05c`, five
#       columns of 117 by two rows of 100. The `b` row is the warm
#       brown-gold sandstone, the `c` row the cool blue slate.
#
# AND TWO KEYS ARE OURS, said plainly because the owner's rule is that
# they may be (*"If we added something new ourselves, we can supply it no
# problem"*). The 1997 install ships ONE state per filter medallion. The
# lit and sunken sheets are a LUMINANCE SCALE of it, and the game already
# describes the split it wants: `FilterBar` reads an ON filter from
# `filter_icons` and an OFF one from `filter_icons_pressed` at "a clean
# 2:1 luminance split", and lifts a hover by its own `HOVER_LIFT = 1.26`
# when no hover sheet exists. So those are exactly the two factors used
# here — 0.5 and 1.26 — and the imported hover sheet is the same picture
# the game would have derived for itself. s30's own two sheets measure
# 0.52-0.59 and 1.26-1.30 against theirs, so this is the same idea
# arrived at twice, not a copy of their pixels.
## key -> (file names in cell order, columns, cell width, cell height).
PIC_SHEETS: dict[str, tuple[list[str], int, int, int]] = {
    "filter_icons": ([
        "Ability.pic", "All-Butn.pic", "Antiquit.pic", "Arabnite.pic",
        "Artifact.pic", "Artist.pic", "Astral.pic", "Blue.pic",
        "Castcost.pic",
        "Costcast.pic", "Creature.pic", "Dark.pic", "Enchant.pic",
        "Fourth.pic", "Green.pic", "Grey.pic", "Instant.pic",
        "Interrupt.pic",
        "Land.pic", "Legends.pic", "Power.pic", "Rarity.pic", "Red.pic",
        "Restrict.pic", "Sorcery.pic", "Tough.pic", "Yellow.pic",
    ], 9, 40, 40),
    "deck_slot_plaques": ([
        "Bldr01b.pic", "Bldr02b.pic", "Bldr03b.pic", "Bldr04b.pic",
        "Bldr05b.pic",
        "Bldr01c.pic", "Bldr02c.pic", "Bldr03c.pic", "Bldr04c.pic",
        "Bldr05c.pic",
    ], 5, 117, 100),
}
## key -> (the sheet it is derived from, the factor on every channel).
## OURS, not 1997 — see the block above.
DERIVED_SHEETS: dict[str, tuple[str, float]] = {
    "filter_icons_pressed": ("filter_icons", 0.5),
    "filter_icons_hover": ("filter_icons", 1.26),
}


def import_pic_sheets(index: dict[str, Path], dest: Path,
                      wanted: list[str]) -> list[str]:
    """Assemble each grid in [constant PIC_SHEETS]. Returns the keys written.

    Opaque RGB: these are stone tiles with no transparency anywhere in
    them (checked: no cell uses index 0 or 255). Like every other raw
    step it reports and returns rather than raising.
    """
    written: list[str] = []
    for key, (names, cols, cell_w, cell_h) in PIC_SHEETS.items():
        if key not in wanted:
            continue
        found = [index.get(name.lower()) for name in names]
        if any(path is None for path in found):
            missing = [n for n, p in zip(names, found) if p is None]
            print("  %-24s SKIPPED (%d of %d files, first missing %s)"
                  % (key, len(names) - len(missing), len(names), missing[0]))
            continue
        palette, origin = _resolve_palette(index, PIC_PALETTE)
        if palette is None:
            print("  %-24s SKIPPED (no palette beside it)" % key)
            continue
        rows = math.ceil(len(names) / cols)
        width, height = cols * cell_w, rows * cell_h
        sheet = bytearray(width * height * 3)
        broken = False
        for slot, path in enumerate(found):
            try:
                cw, ch, indices, own = decode_pic(path.read_bytes())
            except (ValueError, IndexError, OSError, struct.error) as err:
                print("  %-24s SKIPPED %s (%s)" % (key, path.name, err))
                broken = True
                break
            if (cw, ch) != (cell_w, cell_h):
                print("  %-24s SKIPPED %s (%dx%d, not %dx%d)"
                      % (key, path.name, cw, ch, cell_w, cell_h))
                broken = True
                break
            table = own or palette
            ox, oy = (slot % cols) * cell_w, (slot // cols) * cell_h
            for y in range(ch):
                start = ((oy + y) * width + ox) * 3
                for x in range(cw):
                    base = indices[y * cw + x] * 3
                    sheet[start + x * 3:start + x * 3 + 3] = \
                        table[base:base + 3]
        if broken:
            continue
        write_png(dest / (key + ".png"), width, height, bytes(sheet))
        print("  %-24s <- %d files in %s (%dx%d, palette: %s)"
              % (key, len(names), found[0].parent, width, height, origin))
        written.append(key)
    return written


def import_derived_sheets(dest: Path, wanted: list[str]) -> list[str]:
    """Write each of [constant DERIVED_SHEETS]. Returns the keys written.

    OURS, and the summary says so: the 1997 install has one state per
    medallion and these are that state scaled. Needs the sheet it derives
    from to be on disk already, so it runs after [import_pic_sheets].
    """
    written: list[str] = []
    for key, (parent, factor) in DERIVED_SHEETS.items():
        if key not in wanted:
            continue
        source = dest / (parent + ".png")
        if not source.exists():
            continue
        try:
            width, height, channels, pixels = read_png(source.read_bytes())
        except (ValueError, OSError, zlib.error) as err:
            print("  %-24s SKIPPED (%s could not be read back: %s)"
                  % (key, source.name, err))
            continue
        out = bytearray(pixels)
        for i in range(0, len(out), channels):
            for c in range(min(3, channels)):
                out[i + c] = min(255, round(out[i + c] * factor))
        write_png(dest / (key + ".png"), width, height, bytes(out),
                  alpha=channels == 4)
        print("  %-24s <- %s x%.2f  [OURS, not 1997]"
              % (key, parent, factor))
        written.append(key)
    return written


def read_png(data: bytes) -> tuple[int, int, int, bytes]:
    """`(width, height, channels, pixels)` of a PNG this file wrote.

    The mirror of [write_png] and no more: 8-bit RGB or RGBA, filter 0 on
    every row. It exists so [import_derived_sheets] can read a sheet back
    without Pillow, and it refuses anything it did not write rather than
    pretending to be a PNG decoder.
    """
    if data[:8] != b"\x89PNG\r\n\x1a\n":
        raise ValueError("not a PNG")
    width = height = channels = 0
    idat = bytearray()
    offset = 8
    while offset + 8 <= len(data):
        length = struct.unpack_from(">I", data, offset)[0]
        tag = data[offset + 4:offset + 8]
        payload = data[offset + 8:offset + 8 + length]
        if tag == b"IHDR":
            width, height, depth, colour = struct.unpack(">IIBB", payload[:10])
            if depth != 8 or colour not in (2, 6):
                raise ValueError("not an 8-bit RGB/RGBA PNG")
            channels = 3 if colour == 2 else 4
        elif tag == b"IDAT":
            idat += payload
        elif tag == b"IEND":
            break
        offset += 12 + length
    raw = zlib.decompress(bytes(idat))
    stride = width * channels
    pixels = bytearray()
    for y in range(height):
        start = y * (stride + 1)
        if raw[start] != 0:
            raise ValueError("filter %d is not one of ours" % raw[start])
        pixels += raw[start + 1:start + 1 + stride]
    return width, height, channels, bytes(pixels)



def build_index(sources: list[Path]) -> dict[str, Path]:
    """lowercase name -> path, keyed by the filename AND by every trailing
    piece of its directory path.

    `Duelsounds/Button.wav` under the source root is reachable as
    `button.wav`, as `duelsounds/button.wav`, and by its whole relative
    path. A bare name can never contain a `/`, so the key spaces cannot
    collide, and a MANIFEST candidate can therefore say WHICH copy it
    means.

    **SHALLOWEST WINS, AND THE WALK IS SORTED.** Both matter and both are
    bug fixes. `Path.rglob` yields in directory hash order, so which of
    the three `Button.wav` in a 1997 install answered to `button.wav` was
    a property of the machine's filesystem — the duel's click was the CD
    AutoPlay blip here and something else elsewhere. Sorting by DEPTH
    first makes `Duelsounds/Button.wav` beat
    `Program/DuelSounds/Button.wav` for the two-part key, whether the
    player points `--source` at the install or at the folder above it;
    sorting by path second makes the rest reproducible. See the note
    above MANIFEST.
    """
    index: dict[str, Path] = {}
    for source in sources:
        if not source.is_dir():
            print(f"warning: source '{source}' is not a directory, skipping")
            continue
        walk = sorted((p for p in source.rglob("*") if p.is_file()),
                      key=lambda p: (len(p.parts), str(p).lower()))
        for path in walk:
            index.setdefault(path.name.lower(), path)
            parts = path.relative_to(source).parts
            for depth in range(2, len(parts) + 1):
                index.setdefault("/".join(parts[-depth:]).lower(), path)
    return index


## Everything in the original's sound folders that this importer takes is
## a plain PCM `.wav`; nothing else in the MANIFEST is.
def is_sound_key(key: str) -> bool:
    return key.endswith(".wav")


def report_audio_dates(chosen: dict[str, Path]) -> None:
    """Say where each sound came from and WHEN the file is dated.

    THE POINT IS TO MAKE A PATCH VISIBLE. A previous pass imported an
    install's `Duelsounds/` believing it was 1997 material and had to put
    57 files back by hand. The dates were there to be read the whole
    time; nothing printed them. Now every run does, grouped by year, and
    anything later than 1997 is called what it is.

    Never fatal, never a prompt: it is the player's own copy of their own
    game, and an install that a later patch rewrote in place is common
    (the owner's own `MagicTG` is one: its 66 sounds are dated 2009). The
    files read are still the 1997 game's own folders, never a later
    product's copies (`is_manalink_sound_copy`). This tells them what they
    have.
    """
    sounds = {k: v for k, v in chosen.items() if is_sound_key(k)}
    if not sounds:
        return
    by_year: dict[int, list[str]] = {}
    for key, path in sorted(sounds.items()):
        year = datetime.date.fromtimestamp(path.stat().st_mtime).year
        by_year.setdefault(year, []).append(key)
    print("\naudio: %d file(s), by the date on the file" % len(sounds))
    for year in sorted(by_year):
        keys = by_year[year]
        tag = "" if year <= 1997 else "   <- LATER THAN 1997, a patch"
        print("  %d: %3d file(s)%s" % (year, len(keys), tag))
    later = sorted(k for k, v in sounds.items()
                   if datetime.date.fromtimestamp(v.stat().st_mtime).year > 1997)
    if not later:
        return
    print("  Either a later patch rewrote Duelsounds/ and Sound/ in your")
    print("  install, or the files were copied without their dates (a git")
    print("  checkout keeps none). The sounds themselves are almost")
    print("  certainly the originals at a different mastering; see")
    print("  the source audit linked from README.md, \"Provenance\".")
    print("  Imported either way: they are")
    print("  what your installed game plays.")
    print("  Example: %s <- %s" % (later[0], sounds[later[0]]))


def godot_user_dir() -> Path:
    """Godot's `user://` for this game, the way the engine itself finds
    it on each desktop (core/os: XDG on Linux, Application Support on
    macOS, APPDATA on Windows) — the folder Options > Skin shows."""
    app = Path("godot") / "app_userdata" / "Shandalar"
    if sys.platform == "darwin":
        return Path.home() / "Library" / "Application Support" / "Godot" \
            / "app_userdata" / "Shandalar"
    if sys.platform.startswith("win"):
        return Path(os.environ.get("APPDATA", str(Path.home()))) / "Godot" \
            / "app_userdata" / "Shandalar"
    base = os.environ.get("XDG_DATA_HOME") or str(Path.home() / ".local" / "share")
    return Path(base) / app


def default_dest() -> Path:
    """assets/original in a checkout; the player's skin folder beside the
    packaged game (see the docstring)."""
    here = Path(__file__).resolve().parent
    if (here.parent / "project.godot").exists():
        return here.parent / "assets" / "original"
    return godot_user_dir() / "original_skin"


## A PNG's first eight bytes. No 1997 file is a PNG: a texture candidate
## that opens with these is somebody else's file wearing the 1997 name —
## every `*.pic` in a Manalink install's `Program/DBArt/` and
## `Program/CardArt/` is one (Provenance.md) — and is never taken.
PNG_MAGIC = b"\x89PNG\r\n\x1a\n"


## A sound under `Program/DuelSounds/` or `Program/Sound/` is a Manalink 3
## SOURCE tree's copy (a different mastering — `Provenance.md`, the audio):
## the 1997 install keeps both folders at its top and has no `Program/`.
## The index reaches such a copy by its two-part name and by its bare one,
## so it is refused where it is chosen rather than left out of the rows.
def is_manalink_sound_copy(path: Path) -> bool:
    return (path.parent.name.lower() in ("duelsounds", "sound")
            and path.parent.parent.name.lower() == "program")


def main() -> int:
    parser = argparse.ArgumentParser(
        prog=TOOL, description=__doc__.splitlines()[0], epilog=EPILOG,
        formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--source", action="append", required=True,
                        help="directory to search (repeatable)")
    parser.add_argument("--dest", default=str(default_dest()),
                        help="skin output directory (default: %(default)s)")
    parser.add_argument("--no-videos", action="store_true",
                        help="skip the movie steps: the coin toss's sheets "
                             "(see VIDEOS) and the win's .ogv (THE WIN'S MOVIE)")
    parser.add_argument("--check", action="store_true",
                        help="list every asset the game needs, where each "
                             "would come from and what is missing; writes "
                             "nothing (see THE CHECKLIST)")
    parser.add_argument("--manalink", action="store_true",
                        help="no 1997 install? ALSO take a later Manalink "
                             "install's own files for what the 1997 files "
                             "do not supply (tools/import_manalink.py)")
    tool_banner.add_version_flag(parser, TOOL, __file__)
    # THE BANNER IS stderr-AND-A-TERMINAL ONLY (tools/tool_banner.py): the
    # per-key report below is stdout, and mtg_assets.py reads this run's
    # exit code around it.
    #
    # DRAWN BEFORE THE PARSE HERE, AND ONLY HERE IN THE FAMILY, because
    # --source is required: argparse exits INSIDE parse_args() on a bare
    # command line, so a banner after it is a banner the one reader who
    # needs the mini-help never sees. The two calls are exclusive — bare
    # above the parse, anything else below it — so `-h` and `-V` still
    # answer with their own text and nothing else.
    bare = not sys.argv[1:]
    if bare:
        tool_banner.show(WORDMARK, CAPTION, __file__, hint=HINT)
    args = parser.parse_args()
    if not bare:
        tool_banner.show(WORDMARK, CAPTION, __file__)

    index = build_index([Path(s).expanduser() for s in args.source])
    if args.check:
        return check(args, index)
    dest = Path(args.dest).expanduser()
    dest.mkdir(parents=True, exist_ok=True)
    run_import(args, index, dest)
    return 0


def run_import(args: argparse.Namespace, index: dict[str, Path],
               dest: Path) -> tuple[dict[str, str], dict[str, str]]:
    """The import proper, into `dest`. Returns `(origin, notes)`: key ->
    where it came from, and key -> why a file the Manalink door found was
    not used — what THE CHECKLIST prints."""
    origin: dict[str, str] = {}
    notes: dict[str, str] = {}
    found, missing = 0, []
    # Raw 1997 files this could NOT decode, reported at the end so a
    # player pointing this at their own CD is told WHY a key is absent
    # rather than getting a skin of undecodable files. Before 2026-09-09
    # every raw `.pic` landed here; now only a broken one does.
    skipped_raw: list[tuple[str, str]] = []
    # Keys DECODED out of a raw 1997 file rather than copied — the
    # difference the 2026-09-09 pass made, counted separately so the
    # summary can say how much of the skin came off the disc itself.
    decoded = 0
    # key -> the file it actually came from, so the audio step can report
    # dates without hunting for the source a second time.
    chosen: dict[str, Path] = {}
    # Texture candidates that turned out to be PNGs wearing a 1997 name.
    refused_png: list[tuple[str, str]] = []
    # Sound candidates that turned out to be Manalink's `Program/` copies:
    # refused, or with --manalink taken and counted as Manalink's.
    refused_program: list[tuple[str, str]] = []
    program_copies: list[str] = []
    for key, candidates in MANIFEST.items():
        # Texture keys become <key>.png; font/sound keys keep extensions.
        out_name = key if key.endswith((".ttf", ".wav")) else key + ".png"
        texture = not out_name.endswith((".ttf", ".wav"))
        source_path = None
        for name in candidates:
            source_path = index.get(name.lower())
            if source_path is None:
                continue
            # THE 1997 INSTALL AND NOTHING ELSE (the owner, 2026-09-09:
            # *"our original skin/art creation tool should only use
            # original 1997 install and NOT s30 that is reimplementation
            # project itself"*; 2026-10-15: *"Yes remove manalink
            # fallbacks"*, *"remove any s30 dependency or s30
            # fallback"*). No row names a conversion or a Manalink file any
            # more, and a texture that is a PNG under a 1997 name — a
            # Manalink install's `Program/DBArt/*.pic` restyle, reached by
            # its bare name — is refused here rather than copied.
            if texture and source_path.read_bytes()[:8] == PNG_MAGIC:
                refused_png.append((key, str(source_path)))
                source_path = None
                continue
            if is_sound_key(key) and is_manalink_sound_copy(source_path):
                if not args.manalink:
                    refused_program.append((key, str(source_path)))
                    source_path = None
                    continue
                program_copies.append(key)
            break
        if source_path is None:
            missing.append(key)
            continue
        # A TEXTURE KEY MUST BE HANDED A REAL PNG, and a raw 1997 file is
        # not one: copying `Damage.pic` to `damage_marker.png` writes a
        # file the game cannot decode and the skin quietly breaks (a run
        # against a real CD produced twelve of those on 2026-09-03, and
        # the suite found it as "Not a PNG file" rather than as anything
        # about importing). So every texture goes to the DECODER — see
        # THE RAW 1997 ART, DECODED IN PLACE; only fonts and sounds are
        # copied as they are.
        if texture:
            if not import_raw_texture(key, source_path, index, dest):
                skipped_raw.append((key, source_path.name))
                missing.append(key)
                continue
            chosen[key] = source_path
            found += 1
            decoded += 1
            continue
        shutil.copyfile(source_path, dest / out_name)
        print(f"  {key:24s} <- {source_path}")
        chosen[key] = source_path
        found += 1

    # THE ASSEMBLED SHEETS, before the summary rather than after it, so
    # the count and the missing list tell the truth. Two grids of 1997
    # files and the two states that are OURS — see THE SHEETS 1997 NEVER
    # SHIPPED AS ONE FILE.
    for key in import_pic_sheets(index, dest, missing):
        missing.remove(key)
        found += 1
        decoded += 1
        origin[key] = "the 1997 game, assembled from its cells"
    ours = import_derived_sheets(dest, missing)
    for key in ours:
        missing.remove(key)
        found += 1
        origin[key] = "ours, drawn from filter_icons"
    for key, path in chosen.items():
        origin[key] = "%s (under its 1997 name)" % path.name
    for key in program_copies:
        origin[key] = "%s (Manalink's copy under Program/)" % chosen[key].name
    # THE MANALINK DOOR, only when asked for and only for what is still
    # missing — see tools/import_manalink.py.
    from_manalink: list[str] = list(program_copies)
    if args.manalink:
        taken, notes = import_manalink.fill(index, dest, missing, write_png)
        for key, path, how in taken:
            missing.remove(key)
            found += 1
            chosen[key] = path
            origin[key] = "%s (Manalink, %s)" % (path.name, how)
            from_manalink.append(key)
    # Kept true on EVERY import, with or without the door, so a plain 1997
    # run over a folder the door once filled clears what it wrote over.
    import_manalink.write_label(
        dest, from_manalink,
        set(MANIFEST) - set(missing) - set(from_manalink))

    print(f"\nimported {found}/{len(MANIFEST)} skin assets -> {dest}")
    if decoded:
        print(f"  {decoded} of them DECODED from raw 1997 files "
              f"(.pic/.spr), not copied")
    if ours:
        print(f"  {len(ours)} are OURS, not 1997: {', '.join(sorted(ours))}")
    if from_manalink:
        print(f"  {len(from_manalink)} from the Manalink install (--manalink); "
              f"THE CHECKLIST (--check --manalink) says how each was taken")
    if skipped_raw:
        print("skipped — these RAW 1997 files are here but would not")
        print("decode; the reason is printed beside each above:")
        for key, name in skipped_raw:
            print(f"  - {key:22s} ({name})")
    if refused_png:
        only = [(k, n) for k, n in refused_png if k in missing]
        if only:
            print(f"{len(only)} of them are here only as a PNG under a 1997")
            print("name — a later restyle (Manalink's), not the 1997 file —")
            print("which this tool does not import without --manalink:")
            for key, name in only[:8]:
                print(f"  - {key:22s} ({name})")
            if len(only) > 8:
                print(f"  ... and {len(only) - 8} more")
    if refused_program:
        only = [(k, n) for k, n in refused_program if k in missing]
        if only:
            print(f"{len(only)} of them are here only as Manalink's copy under")
            print("Program/, not the 1997 game's own folder, which this tool")
            print("does not import without --manalink:")
            for key, name in only[:8]:
                print(f"  - {key:22s} ({name})")
            if len(only) > 8:
                print(f"  ... and {len(only) - 8} more")
    if missing:
        print("missing (the clean fallback skin covers these):")
        for key in missing:
            print(f"  - {key}")
    report_audio_dates(chosen)

    # The movies come last because they are the only step that can need a
    # program the player does not have — see the VIDEOS block above. It
    # reports and returns; it never fails the import.
    if not args.no_videos:
        import_videos(index, dest)
        # And the win's movie, converted rather than cut (THE WIN'S MOVIE).
        import_theora_movies(index, dest)
    # The portraits are their own step for the same reason: sheets and
    # `.pic`s cut rather than copied, and skippable without failing the
    # import.
    import_portraits(index, dest)
    # Raw `.pic` screens, decoded rather than copied — see PIC_SCREENS.
    import_pic_screens(index, dest)
    # The adventure's card values, read out of the game's own program.
    import_card_values(index, dest)
    # The card seller's hints, from the game's own `Hints.txt`.
    import_card_hints(index, dest)
    # The wise man's tales and news, from the game's own `Advblocks.txt`.
    import_wise_words(index, dest)
    return origin, notes


# ----------------------------------------------------------- THE CHECKLIST --
#
# The owner, 2026-10-17: *"lets have a list of needed assets and check what
# is missing."* `--check` runs the import proper into a scratch folder that
# is thrown away — the same code a real import runs, so the list cannot
# promise what the import would not deliver — and prints one line per
# asset the game can wear: where it comes from, or what is missing.

## Faces a complete 1997 install gives: fourteen players, fifty-five
## rogues and the Facemaker face (import_portraits).
PORTRAITS_WANTED = 70

## MANIFEST keys this writes that the game does NOT read, so a gap there
## costs nothing: the six set symbols and the dagger are always the game's
## own (GameSkin.set_icon, MiniCard.ALWAYS_OURS — 2026-09-10 and
## 2026-10-15), and three grounds no screen draws yet (a read of every
## consumer, 2026-10-17). (The creatures' thumbnails were here until
## 2026-10-27: the hero pane's creature page draws them now; part C's
## board sheets, its sounds and the win's tune until 2026-10-28: the
## board and the end's screens of stage C2 read them.) And the icons of
## 2026-12-04 that no screen wears yet: every one of them but the towns'
## medallions and rings, which a town's choices stand under. Only MANIFEST
## keys: THE CHECKLIST counts the files the game reads as the MANIFEST
## less these.
NOT_READ = {"set_icon_atq", "set_icon_arn", "set_icon_past", "set_icon_drk",
            "set_icon_4ed", "set_icon_leg", "damage_marker",
            "deck_tile_olive", "spell_chain_panel",
            "shop_buttons", "shop_done", "list_done", "shop_any_done",
            "embark_difficulty", "embark_difficulty_lit", "embark_shields",
            "embark_shields_pressed", "world_compass", "world_vignettes",
            "world_minimap_marks", "world_map_extras", "hero_stat_plaques",
            "dialog_box", "dialog_box2", "draft_compass", "draft_days",
            "draft_clock", "draft_moon", "draft_scroll"}
## The same for the other files this writes, the pictures of PIC_SCREENS and
## the movies: the adventure's world-map frame, which waits for the
## overworld (PIC_SCREENS — in NOT_READ until 2026-10-27, which made THE
## CHECKLIST's count one short), and the 1997 clue list's ground and
## buttons — the game draws its own list (the owner, 2026-10-28). Part C's
## other pictures and the win's movie were here until stage C2's screens
## read them (2026-10-28).
SCREENS_NOT_READ = {"character_select_background", "clues_list",
                    "clues_list_buttons"}


def check(args: argparse.Namespace, index: dict[str, Path]) -> int:
    with tempfile.TemporaryDirectory(prefix="shandalar-check-") as tmp:
        dest = Path(tmp)
        args.no_videos = True
        with contextlib.redirect_stdout(io.StringIO()):
            origin, notes = run_import(args, index, dest)
        print_checklist(dest, origin, notes, index, args.manalink)
    return 0


def print_checklist(dest: Path, origin: dict[str, str],
                    notes: dict[str, str], index: dict[str, Path],
                    manalink: bool) -> None:
    print("THE CHECKLIST — every asset the game can wear, and where it "
          "comes from")
    have = 0
    lacking: list[str] = []
    for key, names in MANIFEST.items():
        out_name = key if key.endswith((".ttf", ".wav")) else key + ".png"
        if key in NOT_READ:
            state = "here" if (dest / out_name).exists() else "absent"
            print(f"  unused   {key:28s} ({state}; the game does not read it)")
            continue
        if (dest / out_name).exists():
            have += 1
            print(f"  ok       {key:28s} <- {origin.get(key, 'the 1997 game')}")
            continue
        lacking.append(key)
        if names:
            wants = "the 1997 game's " + " or ".join(names)
        elif key in PIC_SHEETS:
            wants = "the 1997 game's %d cells in %s" % (
                len(PIC_SHEETS[key][0]), "Dbart/")
        else:
            wants = "filter_icons first"
        if key in notes:
            wants += "; Manalink's " + notes[key]
        elif manalink and key in import_manalink.MANALINK:
            wants += "; no Manalink file either"
        print(f"  MISSING  {key:28s} ({wants})")
    for key, names in PIC_SCREENS.items():
        if key in SCREENS_NOT_READ:
            state = "here" if (dest / (key + ".png")).exists() else "absent"
            print(f"  unused   {key:28s} ({state}; the game does not read it)")
            continue
        state = "ok     " if (dest / (key + ".png")).exists() else "MISSING"
        print(f"  {state}  {key:28s} ({' or '.join(names)})")
    faces = len(list((dest / "portraits").glob("*.png"))) \
        if (dest / "portraits").is_dir() else 0
    print(f"  {'ok     ' if faces >= PORTRAITS_WANTED else 'MISSING'}  "
          f"{'portraits/':28s} {faces} of {PORTRAITS_WANTED} faces")
    movies = 0
    decoder = find_decoder()
    for key, names in VIDEOS.items():
        path = next((index[n.lower()] for n in names if n.lower() in index),
                    None)
        if path is None:
            print(f"  MISSING  {key:28s} ({' or '.join(names)}; the game "
                  f"plays its own toss)")
            continue
        movies += 1
        print(f"  ok       {key:28s} <- {path.name} (transcoded at import: "
              f"{decoder[1] if decoder else 'NEEDS ffmpeg or gst-launch-1.0'})")
    encoder = None
    for key, names in THEORA_MOVIES.items():
        path = _first_of(index, names)
        if path is None:
            print(f"  MISSING  {key:28s} ({' or '.join(names)}; the win plays "
                  f"without its movie)")
            continue
        encoder = encoder or find_theora_encoder()
        how = encoder[2] if encoder else "NEEDS ffmpeg with libtheora, or gst-launch-1.0 with theoraenc"
        if key in SCREENS_NOT_READ:
            print(f"  unused   {key:28s} ({path.name} here, converted at import: "
                  f"{how}; the game does not read it)")
            continue
        print(f"  ok       {key:28s} <- {path.name} (converted at import: {how})")
    print(f"\n{have} of the {len(MANIFEST) - len(NOT_READ)} skin files the game "
          f"reads, {faces} of {PORTRAITS_WANTED} portraits, {movies} of "
          f"{len(VIDEOS)} coin-toss movies.")
    if lacking:
        print("Nothing here is fatal: the game draws its own for every "
              "missing file.")


if __name__ == "__main__":
    sys.exit(main())
