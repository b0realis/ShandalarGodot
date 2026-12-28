#!/usr/bin/env python3
"""Package a verified Godot export, with and without an original skin.

No export, signing, installation, card-art generation or upload is performed.
Only platform payloads and explicitly selected player documents are included.

    package_release.py --guard PATH...   read files (and folders, and the
        members of .apk/.aab/.jar/.zip archives) for the builder's home
        folder: exit 0 clean, 1 a home path, 2 a file that could not be read.
    package_release.py --adventure-plugins DIR   write the shipped adventure
        plugins' zips (Fallen_Empires_Refuge_prototype.zip, Old_Adventurers_Hut.zip
        and Conjuration_Wizard_Guild.zip, as the desktop packages carry them)
        into DIR, release assets of their own for the builds that carry none
        (Quest, Android): exit 0 written, 1 refused.
"""
from __future__ import annotations

import argparse
import hashlib
import io
import os
from pathlib import Path, PurePosixPath
import re
import shutil
import sys
import stat
import zipfile
import zlib

import tool_banner
import import_manalink
import pack_1_dotp_complete as pack_one
import adventure_plugin

ROOT = Path(__file__).resolve().parents[1]
PLATFORMS = ("linux64", "windows64", "macos", "macos-arm64", "macos-intel",
             "raspberry-pi5-arm64", "steam-deck", "arkos-rk3326-experimental", "web",
             "meta-quest", "web-threaded", "android-arm64-experimental")
WEB_PLATFORMS = ("web", "web-threaded")
MAC_PLATFORMS = ("macos", "macos-arm64", "macos-intel")
LINUX_BINARIES = {"linux64": "Shandalar.x86_64", "raspberry-pi5-arm64": "Shandalar.arm64",
                  "steam-deck": "Shandalar.x86_64",
                  "arkos-rk3326-experimental": "Shandalar.arm64"}
# THE PORTABLE GAME (0.70.1, the owner 2026-11-17: "all data for game
# working are in the game folder itself ... in portable folder under main
# game folder"): a game folder holding portable/ runs with the engine's
# data folder pointed into it. Godot builds user:// from APPDATA on
# Windows, XDG_DATA_HOME on Linux and HOME on macOS (game/portable_mode.gd,
# PortableMode.env_for, which a start without a launcher uses and which
# tools/test_package_release.py holds these to); the system's own values
# are kept as SHANDALAR_SYSTEM_<NAME>. Each launcher runs them after its
# cd into the game folder; pwd -P names it as the engine will.
PORTABLE_SH_LINUX = (
    'if [ -d portable ] && [ -z "${SHANDALAR_PORTABLE:-}" ]; then\n'
    '\tSHANDALAR_SYSTEM_XDG_DATA_HOME="${XDG_DATA_HOME:-}"\n'
    '\tSHANDALAR_SYSTEM_XDG_CACHE_HOME="${XDG_CACHE_HOME:-}"\n'
    '\tSHANDALAR_PORTABLE="$(pwd -P)/portable"\n'
    '\tXDG_DATA_HOME="$SHANDALAR_PORTABLE"\n'
    '\tXDG_CACHE_HOME="$SHANDALAR_PORTABLE/cache"\n'
    '\texport SHANDALAR_SYSTEM_XDG_DATA_HOME SHANDALAR_SYSTEM_XDG_CACHE_HOME SHANDALAR_PORTABLE XDG_DATA_HOME XDG_CACHE_HOME\n'
    'fi\n')
PORTABLE_SH_MACOS = (
    'if [ -d portable ] && [ -z "${SHANDALAR_PORTABLE:-}" ]; then\n'
    '\tSHANDALAR_SYSTEM_HOME="${HOME:-}"\n'
    '\tSHANDALAR_PORTABLE="$(pwd -P)/portable"\n'
    '\tHOME="$SHANDALAR_PORTABLE"\n'
    '\texport SHANDALAR_SYSTEM_HOME SHANDALAR_PORTABLE HOME\n'
    'fi\n')
# Labels and goto, not a parenthesised block: a folder such as
# "Program Files (x86)" would end a block at its first ")".
PORTABLE_BAT = (
    'if not exist "%~dp0portable\\" goto :shandalar_start\r\n'
    'if defined SHANDALAR_PORTABLE goto :shandalar_start\r\n'
    'set "SHANDALAR_SYSTEM_APPDATA=%APPDATA%"\r\n'
    'set "SHANDALAR_SYSTEM_LOCALAPPDATA=%LOCALAPPDATA%"\r\n'
    'set "SHANDALAR_PORTABLE=%~dp0portable"\r\n'
    'set "APPDATA=%~dp0portable"\r\n'
    'set "LOCALAPPDATA=%~dp0portable"\r\n'
    ':shandalar_start\r\n')
PORTABLE_LINE = ("Portable: Options > Portable game keeps everything the game keeps (settings,\n"
                 "decks, adventures, added skins and card packs) in a portable folder inside\n"
                 "this one, to copy anywhere; a folder named portable made here does the same.")

PORTABLE_PLATFORMS = ("linux64", "windows64", "raspberry-pi5-arm64", "steam-deck") + MAC_PLATFORMS
HANDHELD_FILES = {
    "android-arm64-experimental": {
        "ANDROID.md": "docs/android-experimental.md",
        "android-export-preset.cfg": "packaging/android/export-preset.cfg"},
    # The controller layout for Steam's templates and the script that puts it
    # there (2026-12-23), beside the launcher.
    "steam-deck": {"run.sh": "packaging/handhelds/steam-deck.sh",
                   "HANDHELD.md": "docs/handhelds.md",
                   "steam-controller-layout.sh": "packaging/handhelds/steam-controller-layout.sh",
                   "controller_neptune_shandalar.vdf": "packaging/handhelds/controller_neptune_shandalar.vdf"},
    "arkos-rk3326-experimental": {
        "shandalar.gptk": "packaging/handhelds/shandalar.gptk",
        "HANDHELD.md": "docs/handhelds.md"},
    # One signed APK, the instructions, and the two adb scripts that put it
    # and its zips on the headset (2026-10-11: through the Download folder,
    # since a direct adb push into the game's folder is refused).
    "meta-quest": {"HANDHELD.md": "docs/handhelds.md",
                   "push_to_quest.sh": "packaging/handhelds/push_to_quest.sh",
                   "quest_fresh_install.sh": "packaging/handhelds/quest_fresh_install.sh"},
}
QUEST_PACKAGE = "com.b0realis.shandalar"
QUEST_FILES = f"/sdcard/Android/data/{QUEST_PACKAGE}/files"
ARKOS_LAUNCHER = "packaging/handhelds/arkos.sh"
PACK_BUILDERS = ("pack_1_dotp_complete", "pack_2_fallen_empires", "pack_3_ice_age",
                 "pack_4_homelands", "pack_5_alliances", "pack_6_portal", "pack_7_fifth_edition",
                 "pack_8_mirage_block", "pack_9_tempest_block", "pack_10_urza_block")
# THE ONE DOOR of a release (2026-09-27), after the launcher prefix: the
# repo's shandalar.sh with the release's own targets. POSIX sh, like the
# prefix it follows. A verb it does not know is refused the way every
# tool refuses, one JSON line on stdout and exit 2.
DISPATCHER = """verb="${1:-}"
case "$verb" in
	"" | -h | --help)
		printf '%s\\n' \\
			'shandalar.sh lab|autodeck|check|packs|cards|referee|play|mcp ARGS...' \\
			'  lab       the Deck Lab (deck_lab.sh)' \\
			'  autodeck  the AutoDeck CLI (auto_deck.sh)' \\
			'  check     is this deck playable, and why not (lab_query.sh)' \\
			'  packs     every card pack: found, on, why not' \\
			'  cards     a card record' \\
			'  referee   one duel through a pipe, a program in a seat (referee.sh)' \\
			'  play      the game itself (run.sh; play --help lists its switches)' \\
			'  mcp       the tools as an MCP server on stdio (tools/shandalar_mcp.py)' \\
			'VERB --help is that tool manual; -V the version; AGENTS.md is the contract page.'
		exit 0 ;;
	-V | --version) echo "shandalar.sh — Shandalar @VERSION@"; exit 0 ;;
esac
shift
case "$verb" in
	lab) exec ./deck_lab.sh "$@" ;;
	autodeck) exec ./auto_deck.sh "$@" ;;
	check | packs | cards) exec ./lab_query.sh "$verb" "$@" ;;
	query) exec ./lab_query.sh "$@" ;;
	referee) exec ./referee.sh "$@" ;;
	play) exec ./run.sh "$@" ;;
	mcp) exec python3 tools/shandalar_mcp.py "$@" ;;
esac
# Every control byte, DEL, `"` and `\\` out, and every byte past ASCII
# too unless the verb is valid UTF-8 — what is left is a JSON string
# (2026-10-03; the repo door shandalar.sh does the same).
safe="$(printf '%s' "$verb" | LC_ALL=C tr -d '\\000-\\037\\177"\\\\')"
printf '%s' "$safe" | iconv -f UTF-8 -t UTF-8 >/dev/null 2>&1 \\
	|| safe="$(printf '%s' "$safe" | LC_ALL=C tr -d '\\200-\\377')"
printf '{"error":{"tool":"shandalar","exit":2,"kind":"option","message":"unknown verb %s - the verbs are lab, autodeck, check, packs, cards, referee, play, mcp","verb":"%s"}}\\n' \\
	"'$safe'" "$safe"
echo "shandalar.sh: unknown verb '$verb' - try ./shandalar.sh --help" >&2
exit 2
"""

TOOLS = ("mtg_assets.py", "import_original.py", "import_manalink.py",
         "fetch_card_art.py",
         # The 2x skin (2026-10-17): a player's own skin, twice the size.
         "upscale_skin.py",
         "skin_catalogue.py", "tool_banner.py", "fetch_cards.py", "gen_cards.py",
         # The downloads' trust (2026-11-05): fetch_cards and fetch_card_art
         # import it, so every pack builder does.
         "tls_trust.py",
         "shandalar_mcp.py",
         # The decision-model door (2026-10-04): it imports the MCP server's
         # door route and its menus from beside itself.
         "shandalar_decide.py", "decision_menu.py", "serve_web.py",
         # The adventure plugins' authoring tool (2026-11-10): new, validate,
         # export, info, compat, guide — with the schema it reads (below) and
         # the card names it checks against (PLUGIN_CARDS, written here).
         "adventure_plugin.py",
         *(name + ".py" for name in PACK_BUILDERS))
# Explicit metadata allowlist: never recurse into a download/art cache.
PACK_DATA = {
    PACK_BUILDERS[0]: ("README.txt", "manifest.json", "missing_cards.json"),
    PACK_BUILDERS[1]: ("README.txt", "manifest.json", "cards.json", "set.json"),
    **{name: ("README.txt", "manifest.json", "cards.json", "set.json", "reprint_names.json")
       for name in PACK_BUILDERS[2:]},
}
PACK_DATA["pack_6_portal"] += ("cards_p02.json", "set_p02.json")
PACK_DATA["pack_7_fifth_edition"] += ("shared_names.json",)
PACK_DATA["pack_8_mirage_block"] += ("cards_vis.json", "set_vis.json", "cards_wth.json",
                                     "set_wth.json", "shared_names.json")
PACK_DATA["pack_9_tempest_block"] += ("cards_sth.json", "set_sth.json", "cards_exo.json",
                                      "set_exo.json", "shared_names.json")
PACK_DATA["pack_10_urza_block"] += ("cards_ulg.json", "set_ulg.json", "cards_uds.json",
                                    "set_uds.json", "shared_names.json")
BUILDER_DATA = (adventure_plugin.SCHEMA_REL,) + tuple(f"cards/data/{code}.json" for code in pack_one.SET_ORDER) + tuple(
    f"packaging/card_packs/{pack}/{name}" for pack, names in PACK_DATA.items() for name in names)
# ADVENTURE PLUGINS (2026-11-10, the spec's §0.8): the packages a desktop
# runs from get `expanded_adventure/` beside the game — the folder the game
# searches for plugins — holding the prototype plugin's zip (made here by
# `adventure_plugin.py export`, validated), the players' README.txt and the
# authors' guide GUIDE/ (every file it has at packaging time). The Web, the
# Quest and Android get none; `--adventure-plugins DIR` writes the shipped plugins' zips alone.
PLUGIN_PLATFORMS = ("linux64", "windows64", "macos", "macos-arm64", "macos-intel", "raspberry-pi5-arm64",
                    "steam-deck", "arkos-rk3326-experimental")
PLUGIN_FOLDER = adventure_plugin.FOLDER_NAME
PROTOTYPE = PLUGIN_FOLDER + "/Fallen_Empires_Refuge_prototype"
# The places (sites plugins, adventure plugin API 2, the owner's 2026-11-21):
# shipped beside the prototype, each its own zip, each checked as it is.
PLACES = (PLUGIN_FOLDER + "/Old_Adventurers_Hut", PLUGIN_FOLDER + "/Conjuration_Wizard_Guild",
          # The study places of API 3 (0.70.6), each made with the authoring
          # tool's own commands (its README holds them).
          PLUGIN_FOLDER + "/Gamblers_Den", PLUGIN_FOLDER + "/Riddle_Stone",
          PLUGIN_FOLDER + "/Wandering_Collector", PLUGIN_FOLDER + "/Duelists_Ring")
SHIPPED_PLUGINS = (PROTOTYPE,) + PLACES
PLUGIN_README = PLUGIN_FOLDER + "/README.txt"
PLUGIN_GUIDE = PLUGIN_FOLDER + "/GUIDE"
# The card names the authoring tool checks a plugin's cards against in a
# release folder, where no card script is readable (names only).
PLUGIN_CARDS = "tools/" + adventure_plugin.CARDS_FILE
BASE_ASSIGNMENTS = "packaging/card_packs/pack_1_dotp_complete/base_assignments.json"
DECK_MANIFEST = "packaging/bundled_decks.txt"
LOCAL_PACK = "Pack-1-DotP-complete.zip"
WORDMARK = ("┌─┐┌─┐┌─┐┬┌─", "├─┘├─┤│  ├┴┐", "┴  ┴ ┴└─┘┴ ┴")
START = {
    "linux64": "Linux x86-64: extract the whole folder and run ./run.sh.\n"
               "If your extractor dropped permissions: chmod +x run.sh Shandalar.x86_64\n"
               "This is not an ARM Linux binary.",
    "windows64": "Windows x86-64: extract the whole folder, then open Shandalar.exe.\n"
                 "Keep Shandalar.pck beside it. The executable is unsigned.\n"
                 "Shandalar.console.exe is the optional terminal launcher.\n"
                 "Shandalar-portable.bat starts it portable, everything kept in portable\\\n"
                 "inside this folder instead of AppData, e.g. on a USB stick.",
    "macos": "macOS: extract the whole folder, then open Shandalar.app.\n"
             "Universal: Apple Silicon and Intel. Ad-hoc signed, not notarized.\n"
             "macOS may require explicit approval to open a downloaded app.\n"
             "Only approve software you trust; do not disable system-wide security.\n"
             "Keep skin/ BESIDE Shandalar.app, never inside its signed Contents.",
    "web": "Web: serve this folder over HTTPS (or localhost), not file://.\n"
           "For a local server on the SAME device:\n"
           "    python3 -m http.server 8000\n"
           "Then open http://localhost:8000/. No COOP/COEP headers are required.\n"
           "Other devices need HTTPS, including over a local network.\n"
           "Browser storage belongs to this site's address. Export important decks\n"
           "before clearing it. The web build has no command-line Deck Lab.",
}
START["macos-arm64"] = START["macos"].replace(
    "Universal: Apple Silicon and Intel.", "Apple Silicon (arm64) only; macOS 13 or newer.")
START["web-threaded"] = (
    "Threaded Web: HTTPS with cross-origin isolation is REQUIRED (localhost is\n"
    "also allowed). Send these HTTP response headers on the page and assets:\n"
    "    Cross-Origin-Opener-Policy: same-origin\n"
    "    Cross-Origin-Embedder-Policy: require-corp\n"
    "Serve assets from the same origin. A plain python -m http.server is NOT\n"
    "enough. For loopback-only local testing, from this extracted folder:\n"
    "    python3 tools/serve_web.py --directory . --port 8000\n"
    "Then open http://localhost:8000/. For a host without these headers, use\n"
    "the ordinary web package instead. Export important decks before clearing\n"
    "browser storage. The web build has no command-line Deck Lab.")
START["macos-intel"] = START["macos"].replace(
    "Universal: Apple Silicon and Intel.",
    "Legacy Intel (x86-64) only; macOS 11 or newer with OpenGL 3.3.\n"
    "Older Intel hardware/OS versions still require on-device testing.")
START["raspberry-pi5-arm64"] = (
    "Raspberry Pi 5 / compatible newer ARM64 Linux: use a 64-bit desktop OS\n"
    "with working OpenGL 3.3 or OpenGL ES 3.0 graphics drivers.\n"
    "Extract the whole folder and run ./run.sh in a graphical desktop session.\n"
    "If needed: chmod +x run.sh Shandalar.arm64\n"
    "Not a 32-bit Raspberry Pi OS binary. Performance needs on-device testing.")
START["steam-deck"] = (
    "Steam Deck / SteamOS: native Linux x86-64, no Proton required.\n"
    "Extract the whole folder in Desktop Mode and add run.sh as a Non-Steam Game.\n"
    "Controller: run ./steam-controller-layout.sh once and choose Shandalar under\n"
    "Templates in the game's controller settings: the right trackpad is the mouse,\n"
    "R2 and its click are the left button, L2 the right one, and the rest is the\n"
    "gamepad. Gamepad with Mouse Trackpad works too. See HANDHELD.md.\n"
    "Local test package, not hardware-validated or Steam Deck Verified.")
START["arkos-rk3326-experimental"] = (
    "EXPERIMENTAL: RK3326 / R36 Ultra with 64-bit ArkOS and current PortMaster.\n"
    "Copy Shandalar.sh and the shandalar folder together into your ports folder.\n"
    "Launch Shandalar from Ports. WestonPack 0.2.6+ is required.\n"
    "See HANDHELD.md for controls, setup, saves and troubleshooting.\n"
    "Not hardware-validated; performance and small-screen readability are unproven.")
START["meta-quest"] = (
    "Meta Quest 3 (also Quest 2 / Pro): a flat panel app for the headset, installed\n"
    "over USB with adb (Linux: apt install adb, or the android-tools package; see\n"
    "HANDHELD.md for the udev rule). Turn on Developer Mode in the Meta Horizon\n"
    "phone app, connect the headset, allow USB debugging on it, put your own\n"
    "cardart.zip in this folder's skin/ (no package carries one), then:\n"
    "  ./push_to_quest.sh\n"
    "It installs or updates the game (its settings and decks are kept), starts it\n"
    "once so the game makes its own folders in its files corner, and copies\n"
    "skin/original_skin.zip, skin/cardart.zip and the card packs in cardpacks/\n"
    "into them through the headset's Download folder (a direct adb push into the\n"
    "game's folder is refused), skipping any zip the headset already holds:\n"
    f"  {QUEST_FILES}/skin/       original_skin.zip, cardart.zip\n"
    f"  {QUEST_FILES}/cardpacks/  Pack-N zips; portraits/ and music/ beside it\n"
    "For a clean install from nothing, step by step: ./quest_fresh_install.sh\n"
    "Never make those folders with adb shell mkdir: a folder made from the shell\n"
    "is the shell's and the game cannot enter it. The game is under Library >\n"
    "Unknown Sources. The first start after a pack is added or changed checks its\n"
    "card pictures once, with a screen that says which pack and how far (minutes\n"
    "on the headset); later starts skip it. The game writes what it saw, the\n"
    "start's length and how the laser reaches it into the corner:\n"
    f"  adb pull {QUEST_FILES}/start_report.txt\n"
    "The controller's pointer is the mouse and the trigger clicks. See HANDHELD.md.\n"
    "Local test package, not hardware-validated or store-reviewed.")

START["android-arm64-experimental"] = (
    "EXPERIMENTAL Android ARM64: Android 10+ recommended, 64-bit OS, OpenGL ES 3.\n"
    "Extract this ZIP and install Shandalar.apk; open Shandalar (Experimental).\n"
    "Separate from Quest; no Play Store. Physical-device compatibility is unproven.\n"
    "See ANDROID.md for installation, controls, updates and the build recipe.\n"
    "The skin ZIP is imported separately through Options > Skin; installing the\n"
    "APK alone does not install it. Card pictures/packs are not included.\n"
    "Back up decks before updating. Do not uninstall first: that can erase saves.")

# What the package plays, under the start lines. A browser cannot open a
# LAN socket — the Web build's lobby disables Start local service, Host on
# LAN and Find LAN games — so the two Web READMEs say so instead of
# promising LAN play (review of 2026-10-21; until then only the offline
# Web package's README was corrected, by tools/package_web_offline.py).
PLAY = ("The Shandalar adventure, duels, Deck Builder, Booster Draft and\n"
        "LAN SGManalink are included. Public Internet play is not included.\n"
        "Use matching builds and enabled packs for LAN play. See RELEASE_NOTES.md.\n\n")
WEB_PLAY = ("The Shandalar adventure, duels, Deck Builder and Booster Draft are\n"
            "included. The Web build has no LAN play: hosting or joining an\n"
            "SGManalink table needs an installed (non-Web) build. Public Internet\n"
            "play is not included.\n"
            "See RELEASE_NOTES.md.\n\n")


def digest(path: Path) -> str:
    result = hashlib.sha256()
    with path.open("rb") as source:
        for block in iter(lambda: source.read(1024 * 1024), b""):
            result.update(block)
    return result.hexdigest()


def check_skin(path: Path) -> None:
    """Never publish a mislabelled card pack, unsafe paths or corrupt ZIP."""
    with zipfile.ZipFile(path) as archive:
        if not archive.infolist():
            raise ValueError("Empty skin archive")
        for entry in archive.infolist():
            parts = PurePosixPath(entry.filename).parts
            if (not parts or parts[0] != "skin" or ".." in parts
                    or "\\" in entry.filename or "cardart" in entry.filename.lower()
                    or stat.S_ISLNK(entry.external_attr >> 16)):
                raise ValueError("Skin contains unsafe entries or card pictures")
            # The 1997 skin only, never one the Manalink door filled (the
            # owner, 2026-10-17) — tools/import_manalink.py, THE LABEL.
            if parts[-1] == import_manalink.LABEL:
                raise ValueError("Skin holds files from a Manalink install; "
                                 "a release ships the 1997 skin only")
        if archive.testzip() is not None:
            raise ValueError("Corrupt skin archive")


def payload(folder: Path, platform: str) -> dict[str, Path]:
    family = "macos" if platform in MAC_PLATFORMS else platform
    if platform in WEB_PLATFORMS:
        family = "web"
    if platform == "steam-deck":
        family = "linux64"
    elif platform == "arkos-rk3326-experimental":
        family = "raspberry-pi5-arm64"
    required = {
        "android-arm64-experimental": ("Shandalar.apk",),
        "meta-quest": ("Shandalar.apk",),
        "linux64": ("Shandalar.x86_64", "Shandalar.pck"),
        "raspberry-pi5-arm64": ("Shandalar.arm64", "Shandalar.pck"),
        "windows64": ("Shandalar.exe", "Shandalar.console.exe", "Shandalar.pck"),
        "macos": ("Shandalar.app/Contents/MacOS/Shandalar",
                  "Shandalar.app/Contents/Resources/Shandalar.pck",
                  "Shandalar.app/Contents/Info.plist"),
        "web": ("index.html", "index.js", "index.wasm", "index.pck"),
    }[family]
    for name in required:
        if not (folder / name).is_file() or (folder / name).stat().st_size == 0:
            raise ValueError(f"Missing or empty export: {name}")
    if platform in MAC_PLATFORMS:
        files = [p for p in (folder / "Shandalar.app").rglob("*") if not p.is_dir()]
    elif platform in WEB_PLATFORMS:
        files = [p for p in folder.glob("index.*") if p.is_file()]
    else:
        files = [folder / name for name in required]
    result = {}
    for path in files:
        name = path.relative_to(folder).as_posix()
        if re.fullmatch(r"Pack-[0-9]+-.+\.zip", path.name):
            raise ValueError(f"Local card-pack artifact must not be released: {name}")
        if path.suffix == ".zip":
            # NO ARCHIVE RIDES INSIDE A PAYLOAD. An export is an engine, a
            # .pck and the bundle around them; a ZIP among them is art or a
            # skin someone dropped where the README says not to ("Keep skin/
            # BESIDE Shandalar.app"). `cardart.zip` is the one file this
            # project never publishes, and the macOS payload — the only one
            # gathered by rglob — carried it into both release ZIPs and
            # their SHA256SUMS.
            raise ValueError(f"An archive inside the export must not be released: {name}")
        if path.is_symlink() or any(part.startswith(".") for part in Path(name).parts):
            raise ValueError(f"Unexpected link or hidden export file: {name}")
        if path.name == "override.cfg" or path.suffix in (".log", ".pdb"):
            raise ValueError(f"Unexpected diagnostic export file: {name}")
        result[name] = path
    return result


## The bytes a path component is made of. A home followed by one of these
## is a LONGER name ("/home/ann" inside "/home/anna"), not the home.
_NAME_CHARS = b"A-Za-z0-9._-"


def private_patterns(home: str | None = None) -> list[tuple[bytes, re.Pattern]]:
    """(literal, pattern) pairs for every spelling of the builder's home.

    A PATH, NOT A SUBSTRING (bug pass 2026-10-03). The needle used to be
    `$HOME` as bare bytes, so HOME=/root (a Docker build) refused the
    stock Godot template — "/root" is its scene tree's root node — and
    HOME=/ refused every file there is; while the same home spelt as a
    Windows binary or a JSON file spells it went through. So: "" and "/"
    are no home at all; a home of one component (/root) counts only with
    a separator after it, where it is a path into that folder; a deeper
    one (/home/ann) counts at any boundary but a longer name. Each is
    looked for with forward slashes, backslashes, JSON's escaped `\\/` and
    a JSON string's doubled backslash (hunt 2026-10-21: "C:\\\\Users\\\\ann"
    went through), in UTF-8 and both UTF-16s. The literal is the cheap test
    a block must pass before the pattern is run on it."""
    home = (str(Path.home()) if home is None else home).rstrip("/\\")
    login = home.replace("\\", "/").rsplit("/", 1)[-1]
    roots = [home] if home else []
    if login and login not in (".", ".."):
        roots += [f"/home/{login}", f"/Users/{login}"]
    follows = {"utf-8": b"[%s]" % _NAME_CHARS,
               "utf-16-le": b"[%s]\x00" % _NAME_CHARS,
               "utf-16-be": b"\x00[%s]" % _NAME_CHARS}
    out = []
    for root in dict.fromkeys(roots):
        deep = root.count("/") >= 2
        for sep in ("/", "\\", "\\/", "\\\\"):
            form = root.replace("/", sep)
            for codec, follow in follows.items():
                if deep:
                    literal = form.encode(codec)
                    pattern = re.escape(literal) + b"(?!" + follow + b")"
                else:
                    literal = (form + sep).encode(codec)
                    pattern = re.escape(literal)
                out.append((literal, re.compile(pattern)))
    return out


class UnreadablePayload(ValueError):
    """A file the home guard could not read through — an archive member
    that will not inflate, a file this user may not open. A refusal like
    the home path itself, but said as what it is (review of 0.50.9: a
    damaged APK was reported as "names this machine's home folder")."""


## Archives whose members the guard reads one by one: their entries are
## deflated, so the raw bytes never show a path written inside one (4,866
## of the Quest APK's 4,940 entries). By NAME, not by sniffing: a large
## binary can carry what looks like a zip's end record.
ARCHIVE_SUFFIXES = (".apk", ".aab", ".jar", ".zip")


def guard_private(paths: list[Path], home: str | None = None) -> None:
    patterns = private_patterns(home)
    for path in paths:
        with path.open("rb") as source:
            _guard_stream(source, path.name, patterns)
        if path.suffix.lower() in ARCHIVE_SUFFIXES:
            _guard_archive(path, patterns)


def _guard_archive(path: Path, patterns) -> None:
    if not zipfile.is_zipfile(path):
        what = "an APK" if path.suffix.lower() == ".apk" else f"a {path.suffix} archive"
        raise UnreadablePayload(f"{path.name} is not {what} (not a zip archive)")
    try:
        with zipfile.ZipFile(path) as archive:
            for info in archive.infolist():
                # A STORED member's bytes are the archive's own: the raw
                # pass above has read them already.
                if info.is_dir() or info.compress_type == zipfile.ZIP_STORED:
                    continue
                label = f"{path.name}:{info.filename}"
                with archive.open(info) as source:
                    _guard_stream(source, label, patterns)
    except UnreadablePayload:
        raise
    except ValueError:
        raise          # a home path, found in a member
    except (zipfile.BadZipFile, zlib.error, EOFError, NotImplementedError, RuntimeError, OSError) as error:
        raise UnreadablePayload(f"cannot read {path.name}: {error}") from error


def _guard_stream(source, label: str, patterns) -> None:
    """Every pattern over one stream, read 1 MiB at a time. A match is
    judged only once the bytes after it are read: its lookahead — a
    LONGER name, "/home/anna" against "/home/ann" — may sit in the next
    block (review of 0.50.9: a name cut by the block's edge was reported
    as the home). So a block's last `hold` bytes are read again with the
    next one, `hold` being the longest spelling plus the lookahead."""
    hold = max((len(literal) for literal, _ in patterns), default=0) + 2
    data = b""
    while True:
        block = source.read(1024 * 1024)
        data += block
        final = not block
        for literal, pattern in patterns:
            if literal not in data:
                continue
            for found in pattern.finditer(data):
                if final or found.end() + 2 <= len(data):
                    raise ValueError(f"Personal home path in {label}")
        if final:
            return
        data = data[-hold:] if hold else b""


def guard_main(paths: list[str]) -> int:
    """`package_release.py --guard PATH...`: every file under each path
    read for the builder's home, the one guard the release script's stages
    and its APK go through (review of 0.50.9 — `guard_stage` grepped for
    the literal $HOME bytes and so let a UTF-16, backslashed or zipped
    home through that a package refuses). 0 clean, 1 a home path, 2 a file
    that could not be read; what was found goes to stderr."""
    files: list[Path] = []
    for typed in paths:
        path = Path(typed)
        if path.is_dir():
            files.extend(sorted(p for p in path.rglob("*") if p.is_file() or p.is_symlink()))
        else:
            files.append(path)
    hits, unreadable = [], []
    for path in files:
        try:
            if path.is_symlink():
                raise UnreadablePayload(f"{path} is a symlink")
            guard_private([path])
        except (UnreadablePayload, OSError) as error:
            unreadable.append(f"{path}: {error}")
        except ValueError as error:
            hits.append(f"{path}: {error}")
    for line in unreadable:
        print(f"unreadable: {line}", file=sys.stderr)
    for line in hits:
        print(f"home path: {line}", file=sys.stderr)
    return 2 if unreadable else (1 if hits else 0)


def member(archive: zipfile.ZipFile, name: str, content: Path | bytes, executable=False):
    # Explicit metadata avoids UID/GID, extended attributes and home paths.
    info = zipfile.ZipInfo(name, (2026, 1, 1, 0, 0, 0))
    info.create_system = 3
    info.external_attr = (stat.S_IFREG | (0o755 if executable else 0o644)) << 16
    info.compress_type = zipfile.ZIP_STORED if name.endswith(".zip") else zipfile.ZIP_DEFLATED
    with archive.open(info, "w") as target:
        if isinstance(content, bytes):
            target.write(content)
        else:
            with content.open("rb") as source:
                shutil.copyfileobj(source, target, 1024 * 1024)


def bundled_deck_files(root: Path = ROOT) -> dict[str, Path]:
    """Public, reviewable allowlist; no workspace decks, ratings or directory crawl.

    Mirror the PCK's deck text for engine-free MCP browsing in extracted releases.
    A tracked manifest also works from git-archive source trees without .git.
    """
    files = {}
    for line in (root / DECK_MANIFEST).read_text(encoding="utf-8").splitlines():
        name = line.strip()
        if not name or name.startswith("#"):
            continue
        path = PurePosixPath(name)
        if (path.is_absolute() or len(path.parts) < 2 or path.parts[0] != "decks"
                or any(p.startswith(".") for p in path.parts) or "\\" in name
                or path.as_posix() != name or path.suffix.lower() not in (".deck", ".dec", ".dck")
                or name in files):
            raise ValueError(f"Invalid bundled deck entry: {name}")
        source = root / name
        if (not source.is_file() or source.is_symlink()
                or any(p.is_symlink() for p in source.parents if p != root and root in p.parents)):
            raise ValueError(f"Missing or linked bundled deck: {name}")
        files[name] = source
    if not files:
        raise ValueError("The bundled deck allowlist is empty")
    return files


def player_tool_files(root: Path = ROOT) -> dict[str, Path]:
    files = {"tools/" + name: root / "tools" / name for name in TOOLS}
    files.update({name: root / name for name in BUILDER_DATA})
    files["CARD-ART-AND-PACKS.md"] = root / "docs/card-art-and-packs.md"
    files["tools/agentic-playgude-mtg.md"] = root / "tools/agentic-playgude-mtg.md"
    files.update(bundled_deck_files(root))
    return files


def prototype_zip(root: Path = ROOT) -> tuple[str, bytes]:
    """The prototype plugin's zip — its name and bytes — as `adventure_plugin.py
    export` writes it, checked by the game's own rules first."""
    return plugin_zip(PROTOTYPE, "The prototype plugin", root)


def plugin_zip(folder: str, what: str, root: Path = ROOT) -> tuple[str, bytes]:
    """Shipped plugin [folder]'s zip, its name and bytes, as `export` writes it."""
    try:
        game = adventure_plugin.find_game(str(root))
        data, top, result = adventure_plugin.export_bytes(str(root / folder), game)
    except adventure_plugin.UsageError as error:
        raise ValueError(f"{what} cannot be checked: {error}") from error
    if not data:
        raise ValueError(f"{what} is refused: %s" % (result["problems"] or ["?"])[0])
    return top + ".zip", data


def shipped_zips(root: Path = ROOT) -> list[tuple[str, bytes]]:
    """Every shipped plugin's zip: the prototype's, then the places'."""
    return [prototype_zip(root)] + [plugin_zip(folder, "The place " + folder.split("/")[-1], root) for folder in PLACES]


def plugin_files(root: Path = ROOT) -> dict[str, Path]:
    """expanded_adventure/README.txt and the guide's files, as they are now."""
    files = {PLUGIN_README: root / PLUGIN_README}
    guide = root / PLUGIN_GUIDE
    if not (guide / "index.html").is_file():
        raise ValueError(f"The authors' guide is missing: {PLUGIN_GUIDE}/index.html")
    for path in sorted(guide.rglob("*")):
        relative = path.relative_to(guide)
        if any(part.startswith(".") for part in relative.parts):
            continue
        if path.is_symlink():
            raise ValueError(f"A link in the authors' guide: {PLUGIN_GUIDE}/{relative.as_posix()}")
        if path.is_file():
            files[f"{PLUGIN_GUIDE}/{relative.as_posix()}"] = path
    for name, path in files.items():
        if not path.is_file():
            raise ValueError(f"Missing adventure plugin file: {name}")
    return files


def prototype_sources(root: Path = ROOT) -> list[Path]:
    """The shipped plugins' own files, for the home guard."""
    return sorted(p for folder in SHIPPED_PLUGINS for p in (root / folder).rglob("*") if p.is_file())


def plugin_bundle(zips: list[tuple[str, bytes]], root: Path = ROOT) -> tuple[str, bytes]:
    """THE RELEASE PAGE'S ONE DOWNLOAD of every shipped plugin, its name and
    bytes: expanded_adventure/ as the desktop packages carry it — [zips], the
    README and the authors' guide. The game's Add plugin... takes it whole (a
    phone, GitHub issue #32); unpacked beside a game it is that folder."""
    version = tool_banner.project_version(root)
    if not version:
        raise ValueError("Invalid project version")
    held = io.BytesIO()
    with zipfile.ZipFile(held, "w", compresslevel=9) as archive:
        for name, data in zips:
            member(archive, f"{PLUGIN_FOLDER}/{name}", data)
        files = plugin_files(root)
        guard_private(sorted(files.values()))
        for name, path in sorted(files.items()):
            member(archive, name, path)
    data = held.getvalue()
    if len(data) > 32 * 1024 * 1024:
        raise ValueError("The plugins' bundle is bigger than the 32 MiB the game reads")
    return f"Shandalar-{version}-adventure-plugins.zip", data


def write_adventure_plugins(out: Path, root: Path = ROOT) -> list[Path]:
    """`--adventure-plugins DIR`: the shipped plugins' zips alone, in [out],
    and the bundle of them all (every one checked before any is written)."""
    guard_private(prototype_sources(root))
    zips = shipped_zips(root)
    zips.append(plugin_bundle(zips, root))
    for name, data in zips:
        target = out / name
        if target.is_symlink() or (target.exists() and target.read_bytes() != data):
            raise ValueError(f"Refusing to overwrite a different {name}")
    out.mkdir(parents=True, exist_ok=True)
    targets = []
    for name, data in zips:
        target = out / name
        if not target.exists():
            temporary = target.with_suffix(".part")
            temporary.write_bytes(data)
            os.rename(temporary, target)
        targets.append(target)
    return targets


def stage_player_tools(folder: Path, root: Path = ROOT) -> None:
    """Also serve build_release.sh's older Linux/web staging path.

    Existing identical tools are harmless; never replace different content.
    The destination is a fresh build staging directory, not a player profile.
    """
    files = player_tool_files(root)
    guard_private(list(files.values()))
    contents = {name: path.read_bytes() for name, path in files.items()}
    contents[BASE_ASSIGNMENTS] = pack_one.json_bytes(sorted(pack_one.assigned_pairs(root)))
    contents[PLUGIN_CARDS] = adventure_plugin.catalogue_bytes(root)
    for name, content in contents.items():
        dest = folder / name
        if dest.is_symlink() or (dest.exists() and dest.read_bytes() != content):
            raise ValueError(f"Refusing to overwrite different staged tool data: {name}")
    for name, content in contents.items():
        dest = folder / name
        if not dest.exists():
            dest.parent.mkdir(parents=True, exist_ok=True)
            dest.write_bytes(content)
    readme = folder / "README.txt"
    previous = readme.read_text(encoding="utf-8") if readme.exists() else ""
    guide = contents["CARD-ART-AND-PACKS.md"].decode("utf-8")
    if guide not in previous:
        readme.write_text(previous + "\n\n" + guide, encoding="utf-8")


def package(folder: Path, out: Path, platform: str, skin: Path, revision: str,
            root: Path = ROOT) -> list[Path]:
    version = tool_banner.project_version(root)
    if not version or not re.fullmatch(r"[0-9]+\.[0-9]+\.[0-9]+(?:-[A-Za-z0-9.-]+)?", version):
        raise ValueError("Invalid project version")
    if not re.fullmatch(r"[0-9a-f]{40}", revision):
        raise ValueError("A complete source commit hash is required")
    check_skin(skin)
    # The skin zip rides in the -with-skin package: its deflated members
    # are read for the home too (review of 0.50.9).
    guard_private([skin])
    files = payload(folder, platform)
    files.update(player_tool_files(root))
    base_assignments = pack_one.json_bytes(sorted(pack_one.assigned_pairs(root)))
    asset_guide = root / "docs/card-art-and-packs.md"
    files.update({"LICENSE.txt": root / "LICENSE",
                  "setup.txt": root / "docs" / "setup.txt",
                  "skin/SKIN.txt": root / "docs" / "skin-catalogue.txt",
                  "skin/SKIN.csv": root / "docs" / "skin-catalogue.csv",
                  "RELEASE_NOTES.md": root / "docs" / "releases" / f"{version}.md",
                  "DECKLAB.md": root / "DeckLab" / "README.md",
                  "AGENTS.md": root / "AGENTS.md",
                  "CARD-ART-AND-PACKS.md": asset_guide,
                  "icon.png": root / "game" / "icon.png"})
    if platform in WEB_PLATFORMS:
        files["setup-web.txt"] = root / "docs" / "setup-web.txt"
    files.update({name: root / source for name, source in HANDHELD_FILES.get(platform, {}).items()})
    if platform == "arkos-rk3326-experimental":
        guard_private([root / ARKOS_LAUNCHER])
    plugins = {}
    if platform in PLUGIN_PLATFORMS:
        files.update(plugin_files(root))
        guard_private(prototype_sources(root))
        for zip_name, zip_bytes in shipped_zips(root):
            plugins[f"{PLUGIN_FOLDER}/{zip_name}"] = zip_bytes
    cards = adventure_plugin.catalogue_bytes(root)
    guard_private(list(files.values()))
    name = f"Shandalar-{version}-{platform}"
    outputs = [out / f"{name}{suffix}.zip" for suffix in ("", "-with-skin")]
    if any(p.exists() or p.with_suffix(".part").exists() for p in outputs):
        raise ValueError("Refusing to overwrite an existing package or partial file")
    out.mkdir(parents=True, exist_ok=True)
    for output, included in zip(outputs, (False, True)):
        extra = {BASE_ASSIGNMENTS: base_assignments, "VERSION.txt": (version + "\n").encode(),
                 PLUGIN_CARDS: cards, **plugins}
        portable = (PORTABLE_LINE + "\n\n") if platform in PORTABLE_PLATFORMS else ""
        readme = (f"SHANDALAR {version}\nGame source commit: {revision}\n\n{START[platform]}\n\n{portable}"
                  + (WEB_PLAY if platform in WEB_PLATFORMS else PLAY)
                  + ("Original skin included in skin/original_skin.zip. Leave it zipped.\n"
                     if included else "Original skin not included. The fallback appearance is fully playable.\n")
                  + "Card pictures are NOT included. Build them in Options > Get Card Packs... (not in the browser),\n"
                  "or import your own cardart.zip in Options > Skin.\n"
                  "On desktop it can also go in skin/ beside the game.\n"
                  "For a public web server, never include your personal card pack.\n\n"
                  "Four standard difficulties use fair information. The separate,\n"
                  "opt-in Unfair challenge sees the opposing current hand and is unrated.\n\n"
                  f"Source: https://github.com/b0realis/ShandalarGodot/tree/{revision}\n"
                  "Source licence: GPL-3.0 (LICENSE.txt). The original skin is separate.\n"
                  "Godot Engine is MIT-licensed; copyright and third-party notices:\n"
                  "https://godotengine.org/license/\n")
        extra["README.txt"] = readme.encode()
        if platform in WEB_PLATFORMS and included:
            extra["README.txt"] += (
                "\nWeb skin setup: keep skin/original_skin.zip beside index.html.\n"
                "The game fetches it into browser storage on the first load.\n"
                "You can also import the ZIP manually through Options > Skin.\n").encode()
        extra["README.txt"] += ("\n\n" + asset_guide.read_text(encoding="utf-8")).encode()
        if platform in LINUX_BINARIES or platform in MAC_PLATFORMS:
            binary = "./" + LINUX_BINARIES[platform] if platform in LINUX_BINARIES else "./Shandalar.app/Contents/MacOS/Shandalar"
            prefix = '#!/bin/sh\nset -eu\ncd -- "$(dirname -- "$0")"\n' + (
                PORTABLE_SH_MACOS if platform in MAC_PLATFORMS else PORTABLE_SH_LINUX)
            # A bare -h/--help is the engine's own (it prints Godot's options
            # and exits before the game runs): run.sh hands it to the game's
            # own list, `-- --help` (0.60.16, main.gd launch_help).
            game_help = f'case "${{1:-}}" in -h | --help) exec "{binary}" --headless --no-header -- --help ;; esac\n'
            extra["run.sh"] = (prefix + game_help + f'exec "{binary}" "$@"\n').encode()
            # The engine's log where the caller says (campaign 2026-12-07):
            # SHANDALAR_LOG_FILE, when set, becomes Godot's --log-file (the
            # MCP server points it into its workspace, so its tool calls do
            # not rotate the player's own godot.log away); unset, nothing.
            extra["deck_lab.sh"] = (prefix + f'exec "{binary}" --headless --no-header ${{SHANDALAR_LOG_FILE:+--log-file "$SHANDALAR_LOG_FILE"}} -- --deck-lab "$@"\n').encode()
            extra["auto_deck.sh"] = (prefix + f'exec "{binary}" --headless --no-header ${{SHANDALAR_LOG_FILE:+--log-file "$SHANDALAR_LOG_FILE"}} -- --auto-deck "$@"\n').encode()
            extra["lab_query.sh"] = (prefix + f'exec "{binary}" --headless --no-header ${{SHANDALAR_LOG_FILE:+--log-file "$SHANDALAR_LOG_FILE"}} -- --lab-query "$@"\n').encode()
            extra["referee.sh"] = (prefix + f'exec "{binary}" --headless --no-header ${{SHANDALAR_LOG_FILE:+--log-file "$SHANDALAR_LOG_FILE"}} -- --referee "$@"\n').encode()
            extra["shandalar.sh"] = (prefix + DISPATCHER.replace("@VERSION@", version)).encode()
            if platform == "raspberry-pi5-arm64":
                extra["run.sh"] = (prefix + game_help +
                    'exec "./Shandalar.arm64" --rendering-method gl_compatibility '
                    '--rendering-driver opengl3_es --max-fps 60 "$@"\n').encode()
        elif platform == "windows64":
            extra["README.txt"] += (
                "\nAgent play (MCP): install Python 3.10 or newer, then point your MCP client at\n"
                "python tools/shandalar_mcp.py (use the full script path from other folders).\n"
                "The server finds Shandalar.console.exe automatically; Bash is not required.\n"
                "Keep VERSION.txt and the whole extracted release together. See AGENTS.md.\n").encode()
            extra["deck_lab.bat"] = ("@echo off\r\ncd /d \"%~dp0\"\r\n" + PORTABLE_BAT +
                                     "Shandalar.console.exe --headless --no-header -- --deck-lab %*\r\n").encode()
            extra["auto_deck.bat"] = ("@echo off\r\ncd /d \"%~dp0\"\r\n" + PORTABLE_BAT +
                                      "Shandalar.console.exe --headless --no-header -- --auto-deck %*\r\n").encode()
            extra["lab_query.bat"] = ("@echo off\r\ncd /d \"%~dp0\"\r\n" + PORTABLE_BAT +
                                      "Shandalar.console.exe --headless --no-header -- --lab-query %*\r\n").encode()
            extra["referee.bat"] = ("@echo off\r\ncd /d \"%~dp0\"\r\n" + PORTABLE_BAT +
                                    "Shandalar.console.exe --headless --no-header -- --referee %*\r\n").encode()
            # The portable start (issue #5, 0.60.17; the portable folder
            # since 0.70.1): makes portable\ (an old userdata\ becomes it)
            # and starts the game inside it (PORTABLE_BAT).
            extra["Shandalar-portable.bat"] = ("@echo off\r\n"
                                               "rem Starts Shandalar portable: everything it keeps stays in portable\\\r\n"
                                               "rem in this folder. Options > Portable game does the same in the game.\r\n"
                                               "cd /d \"%~dp0\"\r\n"
                                               "if exist \"%~dp0userdata\\\" if not exist \"%~dp0portable\\\" "
                                               "move \"%~dp0userdata\" \"%~dp0portable\" >nul\r\n"
                                               "if not exist \"%~dp0portable\\\" mkdir \"%~dp0portable\"\r\n"
                                               + PORTABLE_BAT +
                                               "start \"\" \"%~dp0Shandalar.exe\" %*\r\n").encode()
        if platform == "steam-deck":
            # Use the reviewed launcher rather than the generic Linux one.
            extra.pop("run.sh")
        elif platform == "arkos-rk3326-experimental":
            extra["run.sh"] = (prefix + 'exec bash ../Shandalar.sh "$@"\n').encode()
        selected = dict(files)
        if included:
            selected["skin/original_skin.zip"] = skin
        if platform == "arkos-rk3326-experimental":
            # PortMaster wants one entry script beside a stable game directory.
            # Keep the outer versioned ZIP folder for safe manual extraction.
            selected = {"shandalar/" + key: value for key, value in selected.items()}
            extra = {"shandalar/" + key: value for key, value in extra.items()}
            selected["Shandalar.sh"] = root / ARKOS_LAUNCHER
        checksums = [f"{digest(path)}  {key}" for key, path in sorted(selected.items())]
        checksums.extend(f"{hashlib.sha256(data).hexdigest()}  {key}" for key, data in sorted(extra.items()))
        extra["SHA256SUMS"] = ("\n".join(checksums) + "\n").encode()
        temporary = output.with_suffix(".part")
        try:
            with zipfile.ZipFile(temporary, "x", compression=zipfile.ZIP_DEFLATED) as archive:
                for key, value in sorted({**selected, **extra}.items()):
                    executable = key.endswith((".sh", ".x86_64", ".arm64")) or "/Contents/MacOS/" in key
                    member(archive, f"{name}/{key}", value, executable)
            with zipfile.ZipFile(temporary) as archive:
                if archive.testzip() is not None:
                    raise ValueError("Package integrity check failed")
            os.rename(temporary, output)
        finally:
            if temporary.exists():
                temporary.unlink()
    return outputs


def main() -> None:
    if len(sys.argv) > 1 and sys.argv[1] == "--guard":
        if len(sys.argv) < 3:
            sys.exit("package_release.py --guard PATH...: name the files or folders to read")
        sys.exit(guard_main(sys.argv[2:]))
    if len(sys.argv) > 1 and sys.argv[1] == "--adventure-plugins":
        if len(sys.argv) != 3:
            sys.exit("package_release.py --adventure-plugins DIR: name the folder the zips go in")
        try:
            targets = write_adventure_plugins(Path(sys.argv[2]))
        except (OSError, ValueError, adventure_plugin.UsageError) as error:
            sys.exit(f"Adventure plugin refused: {error}")
        for target in targets:
            print(f"{digest(target)}  {target.name}")
        sys.exit(0)
    parser = argparse.ArgumentParser(description=__doc__, epilog=tool_banner.BANNER_HELP,
                                     formatter_class=argparse.RawDescriptionHelpFormatter)
    tool_banner.add_version_flag(parser, "package_release.py", __file__)
    parser.add_argument("--platform", choices=PLATFORMS, required=True)
    parser.add_argument("--input", type=Path, required=True, help="Verified export folder")
    parser.add_argument("--out", type=Path, required=True, help="New ZIPs are written here")
    parser.add_argument("--skin-zip", type=Path, required=True, help="Original skin only; never a card pack")
    parser.add_argument("--commit", required=True, help="Full source commit hash")
    tool_banner.show(WORDMARK, ("Shandalar · release packages", "standalone + original skin"), __file__)
    args = parser.parse_args()
    try:
        for output in package(args.input, args.out, args.platform, args.skin_zip, args.commit):
            print(f"{digest(output)}  {output.name}")
    except (OSError, ValueError, zipfile.BadZipFile, zlib.error, EOFError) as error:
        parser.exit(1, f"Package refused: {error}\n")


if __name__ == "__main__":
    main()
