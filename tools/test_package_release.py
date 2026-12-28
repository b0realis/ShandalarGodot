"""Offline regression tests for the public release package boundary."""
import hashlib
import json
from pathlib import Path
import shutil
import stat
import subprocess
import os
import re
import sys
import tempfile
import unittest
import zipfile

import package_release as pack

# The places shipped beside the prototype, each as its own zip: the two of
# 0.70.4 and the four studies of 0.70.6 (package_release.PLACES).
PLACE_ZIPS = ["expanded_adventure/" + place.split("/")[-1] + ".zip" for place in pack.PLACES]


class PackageReleaseTest(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name) / "source"
        self.folder = Path(self.temp.name) / "export"
        self.out = Path(self.temp.name) / "packages"
        self.folder.mkdir()
        self.skin = Path(self.temp.name) / "original_skin.zip"
        with zipfile.ZipFile(self.skin, "w") as archive:
            archive.writestr("skin/frame.png", b"frame")
        for name in (*("tools/" + n for n in pack.TOOLS), "LICENSE",
                     "docs/setup.txt", "docs/skin-catalogue.txt", "docs/skin-catalogue.csv",
                     "docs/releases/1.2.3.md", "DeckLab/README.md", "AGENTS.md", "game/icon.png",
                     "docs/setup-web.txt", "docs/card-art-and-packs.md", "tools/agentic-playgude-mtg.md"):
            path = self.root / name
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_bytes(b"fixture")
        (self.root / "project.godot").write_text('config/version="1.2.3"\n')
        (self.root / "packaging").mkdir(exist_ok=True)
        (self.root / pack.DECK_MANIFEST).write_text("decks/test.deck\n", encoding="utf-8")
        (self.root / "decks").mkdir()
        (self.root / "decks/test.deck").write_text("name: Bundled Test\n40 Island\n", encoding="utf-8")
        (self.root / "decks/private.deck").write_text("not for release\n", encoding="utf-8")
        for name in (*("tools/" + n for n in pack.TOOLS), *pack.BUILDER_DATA):
            dest = self.root / name
            dest.parent.mkdir(parents=True, exist_ok=True)
            shutil.copyfile(pack.ROOT / name, dest)
        (self.root / pack.BASE_ASSIGNMENTS).write_text(
            json.dumps(sorted(pack.pack_one.assigned_pairs())), encoding='utf-8')
        shutil.copyfile(pack.ROOT / 'docs/card-art-and-packs.md',
                        self.root / 'docs/card-art-and-packs.md')
        # The adventure plugins' folder (2026-11-10): the corpus's minimal
        # plugin stands in for the prototype, and a small guide for P6's.
        shutil.copytree(pack.ROOT / "tools/plugin_fixtures/good_minimal", self.root / pack.PROTOTYPE)
        # The places (2026-11-21): the corpus's sites skeleton stands in for each.
        for place in pack.PLACES:
            shutil.copytree(pack.ROOT / "tools/plugin_fixtures/good_sites", self.root / place)
        (self.root / pack.PLUGIN_README).write_text("Adventure plugins go here.\n", encoding="utf-8")
        guide = self.root / pack.PLUGIN_GUIDE
        (guide / "img").mkdir(parents=True)
        (guide / "index.html").write_text("<!DOCTYPE html><title>Start here</title>\n", encoding="utf-8")
        (guide / "guide.css").write_text("body { margin: 0; }\n", encoding="utf-8")
        (guide / "img" / "map.svg").write_text("<svg xmlns='http://www.w3.org/2000/svg'/>\n", encoding="utf-8")
        (guide / ".DS_Store").write_bytes(b"\x00\x01")
        handheld_sources = {pack.ARKOS_LAUNCHER}
        for files in pack.HANDHELD_FILES.values():
            handheld_sources.update(files.values())
        for name in handheld_sources:
            dest = self.root / name
            dest.parent.mkdir(parents=True, exist_ok=True)
            shutil.copyfile(pack.ROOT / name, dest)

    def make_export(self, platform):
        family = "macos" if platform in pack.MAC_PLATFORMS else platform
        if platform in pack.WEB_PLATFORMS:
            family = "web"
        family = {"steam-deck": "linux64", "arkos-rk3326-experimental":
                  "raspberry-pi5-arm64"}.get(family, family)
        names = {
            "android-arm64-experimental": ("Shandalar.apk",),
            "meta-quest": ("Shandalar.apk",),
            "linux64": ("Shandalar.x86_64", "Shandalar.pck"),
            "raspberry-pi5-arm64": ("Shandalar.arm64", "Shandalar.pck"),
            "windows64": ("Shandalar.exe", "Shandalar.console.exe", "Shandalar.pck"),
            "web": ("index.html", "index.js", "index.wasm", "index.pck", "index.audio.worklet.js", "index.worker.js"),
            "macos": ("Shandalar.app/Contents/MacOS/Shandalar",
                      "Shandalar.app/Contents/Resources/Shandalar.pck",
                      "Shandalar.app/Contents/Info.plist",
                      "Shandalar.app/Contents/_CodeSignature/CodeResources"),
        }[family]
        for name in names:
            path = self.folder / name
            path.parent.mkdir(parents=True, exist_ok=True)
            if name.endswith(".apk"):
                # An APK is a zip; the home guard reads its members.
                with zipfile.ZipFile(path, "w", compression=zipfile.ZIP_DEFLATED) as archive:
                    archive.writestr("AndroidManifest.xml", b"export bytes")
            else:
                path.write_bytes(b"export bytes")
        (self.folder / "cardart.zip").write_bytes(b"private card pictures")
        (self.folder / "smoke.log").write_text("diagnostic log")
        return names

    def build(self, platform):
        return pack.package(self.folder, self.out, platform, self.skin,
                            "a" * 40, self.root)

    def test_a_skin_zip_naming_the_home_is_refused(self):
        # The skin zip rides in the -with-skin package; its members are
        # deflated, so they are read one by one (review of 0.50.9).
        self.make_export("linux64")
        with zipfile.ZipFile(self.skin, "w", compression=zipfile.ZIP_DEFLATED) as archive:
            archive.writestr("skin/SKIN.txt", ("made in %s/skins\n" % Path.home()).encode() * 40)
        with self.assertRaises(ValueError) as caught:
            self.build("linux64")
        self.assertIn("original_skin.zip", str(caught.exception))

    def test_all_platforms_two_packages_checksums_and_metadata(self):
        for platform in pack.PLATFORMS:
            with self.subTest(platform=platform):
                names = self.make_export(platform)
                for output, included in zip(self.build(platform), (False, True)):
                    with zipfile.ZipFile(output) as archive:
                        prefix = f"Shandalar-1.2.3-{platform}/"
                        outer = prefix
                        if platform == "arkos-rk3326-experimental":
                            prefix += "shandalar/"
                            self.assertEqual(archive.getinfo(outer + "Shandalar.sh").external_attr >> 16 & 0o777, 0o755)
                        entries = archive.namelist()
                        self.assertIn(prefix + "tools/agentic-playgude-mtg.md", entries)
                        self.assertEqual(archive.read(prefix + "tools/agentic-playgude-mtg.md"), b"fixture")
                        self.assertEqual(archive.read(prefix + "VERSION.txt"), b"1.2.3\n")
                        self.assertEqual(archive.read(prefix + "decks/test.deck"), b"name: Bundled Test\n40 Island\n")
                        self.assertNotIn(prefix + "decks/private.deck", entries)
                        for name in names:
                            self.assertIn(prefix + name, entries)
                        for name in (*pack.BUILDER_DATA, pack.BASE_ASSIGNMENTS):
                            self.assertIn(prefix + name, entries)
                        self.assertEqual(prefix + "skin/original_skin.zip" in entries, included)
                        self.assertFalse(any("cardart.zip" in name or ".log" in name for name in entries))
                        for entry in archive.infolist():
                            self.assertEqual(entry.extra, b"")
                            self.assertFalse(stat.S_ISLNK(entry.external_attr >> 16))
                        for line in archive.read(outer + "SHA256SUMS").decode().splitlines():
                            checksum, name = line.split("  ", 1)
                            self.assertEqual(hashlib.sha256(archive.read(outer + name)).hexdigest(), checksum)
                        readme = archive.read(prefix + "README.txt").decode()
                        self.assertIn('tools/fetch_card_art.py --out cache/cardart', readme)
                        self.assertIn('build cardpacks/Pack-5-Alliances.zip', readme)
                        self.assertIn('build cardpacks/Pack-6-Portal.zip', readme)
                        self.assertIn('build cardpacks/Pack-7-Fifth-Edition.zip', readme)
                        self.assertIn('build cardpacks/Pack-8-Mirage-Block.zip', readme)
                        self.assertIn('build cardpacks/Pack-9-Tempest-Block.zip', readme)
                        self.assertIn('build cardpacks/Pack-10-Urza-Block.zip', readme)
                        self.assertIn('browser import/auto-fetch path', readme)
                        if platform not in pack.WEB_PLATFORMS:
                            self.assertIn("LAN SGManalink are included", readme)
                        self.assertNotIn("Manalink multiplayer are future features", readme)
                        if platform in pack.LINUX_BINARIES or platform in pack.MAC_PLATFORMS:
                            self.assertEqual(archive.getinfo(prefix + "run.sh").external_attr >> 16 & 0o777, 0o755)
                        if platform in pack.LINUX_BINARIES:
                            binary = pack.LINUX_BINARIES[platform]
                            self.assertEqual(archive.getinfo(prefix + binary).external_attr >> 16 & 0o777, 0o755)
                            if platform == "arkos-rk3326-experimental":
                                self.assertIn('../Shandalar.sh', archive.read(prefix + "run.sh").decode())
                            else:
                                self.assertIn(binary, archive.read(prefix + "run.sh").decode())
                                # A bare --help reaches the game's own list (0.60.16).
                                self.assertIn(f'-h | --help) exec "./{binary}" --headless --no-header -- --help ;;'
                                              if platform != "steam-deck" else
                                              '-h | --help) exec ./Shandalar.x86_64 --headless --no-header -- --help ;;',
                                              archive.read(prefix + "run.sh").decode())
                            self.assertIn(binary, archive.read(prefix + "deck_lab.sh").decode())
                            self.assertIn("-- --auto-deck", archive.read(prefix + "auto_deck.sh").decode())
                            self.assertEqual(archive.getinfo(prefix + "auto_deck.sh").external_attr >> 16 & 0o777, 0o755)
                            self.assertIn("-- --lab-query", archive.read(prefix + "lab_query.sh").decode())
                            self.assertIn("-- --referee", archive.read(prefix + "referee.sh").decode())
                            self.assertEqual(archive.getinfo(prefix + "referee.sh").external_attr >> 16 & 0o777, 0o755)
                            door = archive.read(prefix + "shandalar.sh").decode()
                            self.assertIn('-V | --version) echo "shandalar.sh — Shandalar 1.2.3"; exit 0 ;;', door)
                            self.assertNotIn("@VERSION@", door)
                            self.assertTrue(door.startswith("#!/bin/sh\nset -eu\n"))
                            for target in ("./deck_lab.sh", "./auto_deck.sh", "./lab_query.sh", "./referee.sh", "./run.sh"):
                                self.assertIn(f"exec {target} ", door)
                            self.assertEqual(archive.getinfo(prefix + "shandalar.sh").external_attr >> 16 & 0o777, 0o755)
                            self.assertIn(prefix + "AGENTS.md", entries)
                        if platform in pack.MAC_PLATFORMS:
                            self.assertIn("-- --lab-query", archive.read(prefix + "lab_query.sh").decode())
                            self.assertIn("-- --referee", archive.read(prefix + "referee.sh").decode())
                            self.assertIn("exec ./lab_query.sh ", archive.read(prefix + "shandalar.sh").decode())
                            self.assertIn("exec ./referee.sh ", archive.read(prefix + "shandalar.sh").decode())
                        if platform == "windows64":
                            self.assertIn("Bash is not required", readme)
                            self.assertIn("-- --auto-deck %*", archive.read(prefix + "auto_deck.bat").decode())
                            self.assertIn("-- --lab-query %*", archive.read(prefix + "lab_query.bat").decode())
                            self.assertIn("-- --referee %*", archive.read(prefix + "referee.bat").decode())
                            # The portable start (issue #5; the portable folder since
                            # 0.70.1): makes portable\, an old userdata\ becoming it,
                            # and starts the game with user:// inside it.
                            portable = archive.read(prefix + "Shandalar-portable.bat").decode()
                            self.assertNotIn("\n", portable.replace("\r\n", ""))
                            self.assertIn('if not exist "%~dp0portable\\" mkdir "%~dp0portable"\r\n', portable)
                            self.assertIn('move "%~dp0userdata" "%~dp0portable" >nul\r\n', portable)
                            self.assertIn(pack.PORTABLE_BAT, portable)
                            self.assertLess(portable.index("mkdir"), portable.index(pack.PORTABLE_BAT))
                            self.assertNotIn('set "APPDATA=%~dp0userdata"', portable)
                            self.assertTrue(portable.endswith('start "" "%~dp0Shandalar.exe" %*\r\n'))
                            self.assertIn("Shandalar-portable.bat", readme)
                            # Every batch door runs portable too, after its cd.
                            for door in ("deck_lab.bat", "auto_deck.bat", "lab_query.bat", "referee.bat"):
                                text = archive.read(prefix + door).decode()
                                self.assertIn('cd /d "%~dp0"\r\n' + pack.PORTABLE_BAT, text, door)
                        else:
                            self.assertNotIn(prefix + "Shandalar-portable.bat", entries)
                        # The portable game (0.70.1): every shell door carries
                        # the system's lines right after its cd; the README
                        # says so on a desktop and nowhere else.
                        if platform in pack.LINUX_BINARIES or platform in pack.MAC_PLATFORMS:
                            lines = pack.PORTABLE_SH_MACOS if platform in pack.MAC_PLATFORMS else pack.PORTABLE_SH_LINUX
                            for door in ("run.sh", "deck_lab.sh", "auto_deck.sh", "lab_query.sh",
                                         "referee.sh", "shandalar.sh"):
                                if platform == "arkos-rk3326-experimental" and door == "run.sh":
                                    continue
                                text = archive.read(prefix + door).decode()
                                if platform == "steam-deck" and door == "run.sh":
                                    self.assertIn(lines, text, "the Steam Deck's own launcher")
                                    self.assertLess(text.index(lines), text.index("exec ./Shandalar.x86_64"))
                                    continue
                                self.assertIn('cd -- "$(dirname -- "$0")"\n' + lines, text, door)
                        if platform in pack.PORTABLE_PLATFORMS:
                            self.assertIn(pack.PORTABLE_LINE, readme)
                        else:
                            self.assertNotIn("Portable: Options > Portable game", readme)
                        if platform in pack.MAC_PLATFORMS:
                            entry = archive.getinfo(prefix + "Shandalar.app/Contents/MacOS/Shandalar")
                            self.assertEqual(entry.external_attr >> 16 & 0o777, 0o755)
                        if platform in pack.WEB_PLATFORMS and included:
                            self.assertIn("fetches it into browser storage", readme)
                        if platform == "web-threaded":
                            self.assertIn("Cross-Origin-Opener-Policy: same-origin", readme)
                            self.assertIn("Cross-Origin-Embedder-Policy: require-corp", readme)
                            self.assertIn("HTTPS", readme)
                            self.assertIn("tools/serve_web.py", readme)
                            self.assertNotIn("No COOP/COEP headers are required", readme)
                        if platform == "raspberry-pi5-arm64":
                            launcher = archive.read(prefix + "run.sh").decode()
                            self.assertIn("--rendering-driver opengl3_es", launcher)
                            self.assertIn("--max-fps 60", launcher)
                        if platform in pack.HANDHELD_FILES:
                            guide = "ANDROID.md" if platform == "android-arm64-experimental" else "HANDHELD.md"
                            self.assertIn(prefix + guide, entries)
                            self.assertTrue("hardware" in readme or "Physical-device" in readme)
                        if platform == "android-arm64-experimental":
                            self.assertIn("EXPERIMENTAL Android ARM64", readme)
                            self.assertIn("APK alone does not install", readme)
                            self.assertIn(prefix + "android-export-preset.cfg", entries)
                            self.assertNotIn(prefix + "push_to_quest.sh", entries)
                            self.assertNotIn(prefix + "run.sh", entries)
                        if platform == "steam-deck":
                            launcher = archive.read(prefix + "run.sh").decode()
                            self.assertIn("--resolution 1280x800", launcher)
                            self.assertIn("./steam-controller-layout.sh", readme)
                            self.assertIn(prefix + "controller_neptune_shandalar.vdf", entries)
                            self.assertEqual(archive.getinfo(prefix + "steam-controller-layout.sh")
                                             .external_attr >> 16 & 0o777, 0o755)
                            self.assertIn("--max-fps 60", launcher)
                        if platform == "meta-quest":
                            # A headset installs one signed APK over adb and
                            # nothing runs beside it: no launcher, no headless
                            # doors, and the files folder the README names is
                            # the app's own shared-storage corner.
                            self.assertIn("./push_to_quest.sh", readme)
                            self.assertIn(pack.QUEST_FILES + "/skin/", readme)
                            self.assertIn(pack.QUEST_FILES + "/cardpacks/", readme)
                            self.assertIn("Never make those folders with adb shell mkdir", readme)
                            self.assertIn("Unknown Sources", readme)
                            self.assertIn(
                                "  adb pull /sdcard/Android/data/com.b0realis.shandalar"
                                "/files/start_report.txt\n", readme)
                            for door in ("run.sh", "shandalar.sh", "deck_lab.sh", "referee.sh"):
                                self.assertNotIn(prefix + door, entries)
                            # The push script: install, start once so the
                            # game makes its own folders (a folder made
                            # from the shell is the shell's), then copy
                            # into them THROUGH THE DOWNLOAD FOLDER — a
                            # direct adb push into the game's folder is
                            # refused on the headset (2026-10-11) — and it
                            # is executable. Its behaviour against a fake
                            # adb is tools/test_quest_scripts.py.
                            script = archive.read(prefix + "push_to_quest.sh").decode()
                            self.assertEqual(script, (pack.ROOT / "packaging/handhelds/push_to_quest.sh").read_text())
                            self.assertTrue(script.startswith("#!/usr/bin/env bash\n"))
                            self.assertIn("adb install -r Shandalar.apk", script)
                            self.assertIn("monkey -p \"$P\" -c android.intent.category.LAUNCHER 1", script)
                            self.assertIn("am force-stop", script)
                            self.assertIn("chmod 775", script)
                            self.assertIn("T=/sdcard/Download/shandalar-push\n", script)
                            self.assertIn('adb push "$f" "$T/$name"', script)
                            self.assertIn("cp '$T/$name' '$dest/$name.part'", script)
                            self.assertIn("mv -f '$dest/$name.part' '$dest/$name'", script)
                            for line in script.splitlines():
                                if "adb push" in line and not line.lstrip().startswith("#"):
                                    self.assertNotIn("$F", line, "never a push into the game's folder")
                                if "mkdir" in line and not line.lstrip().startswith("#"):
                                    self.assertNotIn("$F", line, "never a folder the game did not make")
                            self.assertIn("P=" + pack.QUEST_PACKAGE + "\n", script)
                            self.assertIn("F=/sdcard/Android/data/$P/files\n", script)
                            self.assertEqual(pack.QUEST_FILES, "/sdcard/Android/data/" + pack.QUEST_PACKAGE + "/files")
                            # The commands' order, not the header comment's words.
                            self.assertLess(script.index("adb install -r"), script.index("adb shell monkey"))
                            self.assertLess(script.index("adb shell monkey"), script.index('adb push "$f"'))
                            mode = archive.getinfo(prefix + "push_to_quest.sh").external_attr >> 16
                            self.assertTrue(mode & 0o111, "executable")
                            fresh = archive.read(prefix + "quest_fresh_install.sh").decode()
                            self.assertEqual(fresh, (pack.ROOT / "packaging/handhelds/quest_fresh_install.sh").read_text())
                            self.assertIn("./quest_fresh_install.sh", readme)
                            self.assertTrue(archive.getinfo(prefix + "quest_fresh_install.sh").external_attr >> 16 & 0o111)
                            self.assertIn("  push_to_quest.sh\n",
                                          archive.read(outer + "SHA256SUMS").decode())

    def test_desktop_packages_carry_the_adventure_plugins_folder(self):
        import adventure_plugin
        for platform in pack.PLATFORMS:
            with self.subTest(platform=platform):
                self.make_export(platform)
                for output in self.build(platform):
                    with zipfile.ZipFile(output) as archive:
                        prefix = f"Shandalar-1.2.3-{platform}/"
                        if platform == "arkos-rk3326-experimental":
                            prefix += "shandalar/"
                        entries = archive.namelist()
                        self.assertIn(prefix + "tools/adventure_plugin.py", entries)
                        self.assertIn(prefix + adventure_plugin.SCHEMA_REL, entries)
                        cards = json.loads(archive.read(prefix + pack.PLUGIN_CARDS))
                        self.assertEqual(cards["version"], "1.2.3")
                        self.assertIn("pack-2", cards["packs"])
                        plugin = prefix + "expanded_adventure/Fallen_Empires_Refuge_prototype.zip"
                        mine = [e for e in entries if e.startswith(prefix + "expanded_adventure/")]
                        if platform not in pack.PLUGIN_PLATFORMS:
                            self.assertEqual(mine, [], "the Web, the Quest and Android carry no plugins folder")
                            continue
                        self.assertEqual(sorted(mine), sorted(prefix + name for name in (
                            "expanded_adventure/Fallen_Empires_Refuge_prototype.zip",
                            *PLACE_ZIPS,
                            "expanded_adventure/README.txt",
                            "expanded_adventure/GUIDE/index.html", "expanded_adventure/GUIDE/guide.css",
                            "expanded_adventure/GUIDE/img/map.svg")), "the guide as it is, its litter left out")
                        for shipped in (plugin, *(prefix + name for name in PLACE_ZIPS)):
                            self.assertEqual(archive.getinfo(shipped).compress_type, zipfile.ZIP_STORED)
                            with tempfile.TemporaryDirectory() as work:
                                target = Path(work) / shipped.split("/")[-1]
                                target.write_bytes(archive.read(shipped))
                                judged = adventure_plugin.judge(str(target), adventure_plugin.find_game())
                                self.assertTrue(judged["valid"], judged["problems"])
                                self.assertEqual(len(judged["manifest"]["files"]), len(judged["files"]) - 1, "exported: hashed")

    def test_the_prototype_zip_is_one_build_and_a_release_asset_of_its_own(self):
        name, data = pack.prototype_zip(self.root)
        self.assertEqual(name, "Fallen_Empires_Refuge_prototype.zip")
        self.assertEqual(pack.prototype_zip(self.root)[1], data, "deterministic")
        targets = pack.write_adventure_plugins(self.out, self.root)
        self.assertEqual([t.name for t in targets], ["Fallen_Empires_Refuge_prototype.zip"]
                         + [name.split("/")[-1] for name in PLACE_ZIPS] + ["Shandalar-1.2.3-adventure-plugins.zip"])
        with zipfile.ZipFile(targets[-1]) as bundle:
            held = bundle.namelist()
            self.assertEqual(held[:len(targets) - 1], ["expanded_adventure/" + t.name for t in targets[:-1]])
            self.assertIn("expanded_adventure/README.txt", held)
            self.assertIn("expanded_adventure/GUIDE/index.html", held)
            for t in targets[:-1]:
                self.assertEqual(bundle.read("expanded_adventure/" + t.name), t.read_bytes(), "the very zips")
        target = targets[0]
        self.assertEqual(target.read_bytes(), data)
        self.assertEqual(pack.write_adventure_plugins(self.out, self.root), targets, "the same bytes again are fine")
        target.write_bytes(b"other")
        with self.assertRaisesRegex(ValueError, "Refusing to overwrite"):
            pack.write_adventure_plugins(self.out, self.root)
        (self.root / pack.PROTOTYPE / "foes.json").unlink()
        with self.assertRaisesRegex(ValueError, "The prototype plugin is refused: foes.json is missing."):
            pack.prototype_zip(self.root)

    def test_the_real_prototype_and_guide_are_ready_to_ship(self):
        zips = pack.shipped_zips()
        for _name, data in zips:
            self.assertLess(len(data), 32 * 1024 * 1024)
        files = pack.plugin_files()
        self.assertIn("expanded_adventure/GUIDE/index.html", files)
        self.assertIn("expanded_adventure/GUIDE/reference.html", files)
        self.assertIn("expanded_adventure/README.txt", files)
        result = subprocess.run([sys.executable, str(pack.ROOT / "tools/package_release.py"), "--adventure-plugins",
                                 self.temp.name], capture_output=True, text=True, timeout=300)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(result.stdout.strip().splitlines(),
                         [f"{hashlib.sha256(data).hexdigest()}  {name}" for name, data in zips + [pack.plugin_bundle(zips)]])

    def test_a_guide_or_prototype_problem_refuses_the_package(self):
        self.make_export("linux64")
        (self.root / pack.PLUGIN_GUIDE / "index.html").unlink()
        with self.assertRaisesRegex(ValueError, "guide is missing"):
            self.build("linux64")
        self.assertFalse(self.out.exists())
        (self.root / pack.PLUGIN_GUIDE / "index.html").write_text("back", encoding="utf-8")
        (self.root / pack.PLUGIN_GUIDE / "link.html").symlink_to(self.root / pack.PLUGIN_GUIDE / "index.html")
        with self.assertRaisesRegex(ValueError, "A link in the authors' guide"):
            self.build("linux64")
        (self.root / pack.PLUGIN_GUIDE / "link.html").unlink()
        (self.root / pack.PROTOTYPE / "evil.gd").write_text("extends Node", encoding="utf-8")
        with self.assertRaisesRegex(ValueError, "evil.gd: this kind of file is not allowed"):
            self.build("linux64")
        self.assertFalse(self.out.exists())
        self.make_export("web")
        self.build("web")

    def test_the_tool_in_an_extracted_release_checks_card_names(self):
        sets = self.root / "cards" / "sets" / "2ed"
        sets.mkdir(parents=True)
        foes = json.loads((self.root / pack.PROTOTYPE / "foes.json").read_text(encoding="utf-8"))
        for foe in foes["foes"].values():
            for card in foe["deck"]:
                (sets / (card.replace(" ", "_").replace("'", "") + ".gd")).write_text(
                    'func build() -> CardData:\n\treturn CardData.new(%s, "", 0)\n' % json.dumps(card), encoding="utf-8")
        self.make_export("linux64")
        output = self.build("linux64")[0]
        release = Path(self.temp.name) / "extracted"
        with zipfile.ZipFile(output) as archive:
            archive.extractall(release)
        game = release / "Shandalar-1.2.3-linux64"
        tool = ["python3", "-I", "tools/adventure_plugin.py"]
        valid = subprocess.run(tool + ["validate", "expanded_adventure/Fallen_Empires_Refuge_prototype.zip"], cwd=game,
                               capture_output=True, text=True, timeout=120)
        self.assertEqual(valid.returncode, 0, valid.stdout + valid.stderr)
        self.assertNotIn("not checked", valid.stderr)
        version = subprocess.run(tool + ["--version"], cwd=game, capture_output=True, text=True, timeout=60)
        self.assertIn("Shandalar 1.2.3", version.stdout)
        made = subprocess.run(tool + ["new", "my_isle", "--id", "my_isle", "--name", "My Isle"], cwd=game,
                              capture_output=True, text=True, timeout=60)
        self.assertEqual(made.returncode, 0, made.stdout + made.stderr)

    def test_extracted_windows_mcp_discovers_the_console_and_game_version(self):
        self.make_export("windows64")
        output = self.build("windows64")[0]
        extracted = Path(self.temp.name) / "extracted & space"
        with zipfile.ZipFile(output) as archive:
            archive.extractall(extracted)
        script = extracted / "Shandalar-1.2.3-windows64/tools/shandalar_mcp.py"
        catalogue = subprocess.run([sys.executable, str(script), "--catalogue"],
                                   cwd=self.temp.name, capture_output=True, text=True, timeout=20)
        self.assertEqual(catalogue.returncode, 0, catalogue.stderr)
        self.assertIn("referee_start", [t["name"] for t in json.loads(catalogue.stdout)["tools"]])
        version = subprocess.run([sys.executable, str(script), "--version"],
                                 cwd=self.temp.name, capture_output=True, text=True,
                                 encoding="utf-8", timeout=20)
        self.assertEqual(version.returncode, 0, version.stderr)
        self.assertIn("Shandalar 1.2.3", version.stdout)
        requests = [
            {"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "list_decks", "arguments": {}}},
            {"jsonrpc": "2.0", "id": 2, "method": "tools/call", "params": {"name": "read_deck", "arguments": {"deck": "decks/test.deck"}}},
        ]
        browse = subprocess.run([sys.executable, str(script)], cwd=self.temp.name,
                                input="".join(json.dumps(r) + "\n" for r in requests),
                                capture_output=True, text=True, encoding="utf-8", timeout=20)
        self.assertEqual(browse.returncode, 0, browse.stderr)
        listed, read = [json.loads(line)["result"]["structuredContent"] for line in browse.stdout.splitlines()]
        self.assertEqual(listed["count"], 1)
        self.assertEqual(listed["decks"][0]["file"], "decks/test.deck")
        self.assertEqual(read["cards"], 40)

    def test_bundled_deck_allowlist_is_the_tracked_public_library(self):
        tracked = subprocess.run(["git", "ls-files", "decks"], cwd=pack.ROOT,
                                 capture_output=True, text=True, timeout=20)
        if tracked.returncode:
            self.skipTest("not a source checkout")
        expected = {name for name in tracked.stdout.splitlines() if name.endswith((".deck", ".dec", ".dck"))}
        self.assertEqual(set(pack.bundled_deck_files(pack.ROOT)), expected)

    def test_deck_allowlist_rejects_unsafe_or_missing_paths(self):
        for name in ("../private.deck", "/tmp/private.deck", "decks/../private.deck",
                     "decks/.hidden.deck", "decks/ratings.txt", "decks/missing.deck",
                     "decks\\private.deck", "decks/test.deck\ndecks/test.deck"):
            with self.subTest(name=name):
                (self.root / pack.DECK_MANIFEST).write_text(name + "\n", encoding="utf-8")
                with self.assertRaises(ValueError):
                    pack.bundled_deck_files(self.root)

    def test_deck_allowlist_rejects_symlinks(self):
        link = self.root / "decks/link.deck"
        try:
            link.symlink_to(self.root / "decks/private.deck")
        except OSError:
            self.skipTest("symlinks unavailable")
        (self.root / pack.DECK_MANIFEST).write_text("decks/link.deck\n", encoding="utf-8")
        with self.assertRaises(ValueError):
            pack.bundled_deck_files(self.root)

    def test_the_web_readmes_say_the_browser_has_no_lan_play(self):
        # Review of 2026-10-21 (nettools-2): every README said "LAN SGManalink
        # are included" and "Use matching builds and enabled packs for LAN
        # play", the two Web ones too -- where Start local service, Host on
        # LAN and Find LAN games are disabled: a browser opens no LAN socket.
        for platform in (*pack.WEB_PLATFORMS, "linux64"):
            with self.subTest(platform=platform):
                self.make_export(platform)
                plain, _ = self.build(platform)
                with zipfile.ZipFile(plain) as archive:
                    readme = archive.read(f"Shandalar-1.2.3-{platform}/README.txt").decode()
                head = readme.split("\n\n# ", 1)[0]      # before the embedded asset guide
                if platform in pack.WEB_PLATFORMS:
                    self.assertNotIn("LAN SGManalink are included", head)
                    self.assertNotIn("for LAN play", head)
                    self.assertIn("no LAN play", head)
                    self.assertIn("The Shandalar adventure, duels, Deck Builder and Booster Draft are", head)
                else:
                    self.assertIn("LAN SGManalink are included", head)
                    self.assertIn("Use matching builds and enabled packs for LAN play", head)
                    self.assertNotIn("no LAN play", head)

    def test_architecture_specific_launch_instructions(self):
        self.assertIn("arm64", pack.START["macos-arm64"])
        self.assertIn("x86-64", pack.START["macos-intel"])
        self.assertNotIn("Universal:", pack.START["macos-intel"])
        self.assertIn("64-bit desktop OS", pack.START["raspberry-pi5-arm64"])

    def test_all_numbered_builders_are_bundled(self):
        self.make_export('linux64')
        ignored = self.root / 'packaging/card_packs/pack_1_dotp_complete'
        (ignored / 'download-cache.jpg').write_bytes(b'private art')
        (ignored / pack.LOCAL_PACK).write_bytes(b'local only')
        with zipfile.ZipFile(self.build('linux64')[0]) as archive:
            prefix = 'Shandalar-1.2.3-linux64/tools/'
            for name in ('pack_1_dotp_complete.py', 'pack_2_fallen_empires.py',
                         'pack_3_ice_age.py', 'pack_4_homelands.py',
                         'pack_5_alliances.py', 'fetch_cards.py', 'gen_cards.py'):
                self.assertIn(prefix + name, archive.namelist())
            self.assertFalse(any(name.endswith(('.jpg', pack.LOCAL_PACK))
                                 for name in archive.namelist()))

    def test_extracted_builders_work_without_source_checkout(self):
        self.make_export('linux64')
        extracted = Path(self.temp.name) / 'unpacked'
        with zipfile.ZipFile(self.build('linux64')[0]) as archive:
            archive.extractall(extracted)
        standalone = extracted / 'Shandalar-1.2.3-linux64'
        self.assertFalse((standalone / 'cards/sets').exists())
        self.assertFalse((standalone / 'project.godot').exists())
        for builder in pack.PACK_BUILDERS:
            script = standalone / 'tools' / (builder + '.py')
            for args in (['--help'], ['--version']):
                result = subprocess.run([sys.executable, '-I', str(script), *args],
                                        cwd=standalone, capture_output=True, text=True, timeout=20)
                self.assertEqual(result.returncode, 0, result.stderr)
        # Build/verify fixture-only metadata ZIPs offline, exercising all source
        # dependencies; real-art rebuilds are also run when refreshing releases.
        for builder, filename in zip(pack.PACK_BUILDERS, (
                'Pack-1-DotP-complete.zip', 'Pack-2-Fallen-Empires.zip',
                'Pack-3-Ice_Age.zip', 'Pack-4-Homelands.zip', 'Pack-5-Alliances.zip',
                'Pack-6-Portal.zip', 'Pack-7-Fifth-Edition.zip', 'Pack-8-Mirage-Block.zip',
                'Pack-9-Tempest-Block.zip', 'Pack-10-Urza-Block.zip')):
            for command in ('build', 'verify'):
                result = subprocess.run([
                    sys.executable, '-I', str(standalone / 'tools' / (builder + '.py')),
                    command, str(standalone / 'cardpacks' / filename), '--metadata-only'],
                    cwd=standalone, capture_output=True, text=True, timeout=20)
                self.assertEqual(result.returncode, 0, result.stderr)

    def test_missing_builder_metadata_refuses_before_output(self):
        self.make_export('linux64')
        (self.root / pack.BUILDER_DATA[-1]).unlink()
        with self.assertRaises(OSError):
            self.build('linux64')
        self.assertFalse(self.out.exists())

    def test_legacy_staging_uses_same_bundle_and_is_safe_to_repeat(self):
        pack.stage_player_tools(self.folder, self.root)
        for name in (*pack.player_tool_files(self.root), pack.BASE_ASSIGNMENTS):
            self.assertTrue((self.folder / name).is_file(), name)
        before = (self.folder / 'README.txt').read_bytes()
        pack.stage_player_tools(self.folder, self.root)
        self.assertEqual((self.folder / 'README.txt').read_bytes(), before)
        changed = self.folder / 'tools/fetch_cards.py'
        changed.write_text('player change', encoding='utf-8')
        with self.assertRaisesRegex(ValueError, 'Refusing to overwrite'):
            pack.stage_player_tools(self.folder, self.root)
        self.assertEqual(changed.read_text(), 'player change')
        source = (pack.ROOT / 'build_release.sh').read_text(encoding='utf-8')
        self.assertEqual(source.count('stage_player_tools(Path(sys.argv[1]))'), 2)

    def test_the_local_build_ships_both_headless_launchers(self):
        # build_release.sh writes the Linux launchers by hand (the CI path
        # is build_release() above); the two doors must match.
        source = (pack.ROOT / 'build_release.sh').read_text(encoding='utf-8')
        for launcher, flag in (("deck_lab.sh", "--deck-lab"), ("auto_deck.sh", "--auto-deck"),
                               ("lab_query.sh", "--lab-query"), ("referee.sh", "--referee")):
            with self.subTest(launcher=launcher):
                self.assertIn(f'cat > "$STAGE/{launcher}"', source)
                self.assertIn('exec ./Shandalar.x86_64 --headless --no-header '
                              '${SHANDALAR_LOG_FILE:+--log-file "$SHANDALAR_LOG_FILE"} '
                              f'-- {flag} "$@"', source)
                self.assertIn(f'chmod +x "$STAGE/{launcher}"', source)

    def test_the_one_door_dispatches_the_same_verbs_in_both_builds(self):
        # The local build writes shandalar.sh by hand, the CI package from
        # DISPATCHER; both must know the same verbs and refuse an unknown
        # one as one JSON line, exit 2 — the contract AGENTS.md promises.
        source = (pack.ROOT / 'build_release.sh').read_text(encoding='utf-8')
        self.assertIn('cat > "$STAGE/shandalar.sh"', source)
        self.assertIn('chmod +x "$STAGE/shandalar.sh"', source)
        self.assertIn('cp -p AGENTS.md "$STAGE/AGENTS.md"', source)
        for script in (source, pack.DISPATCHER):
            for verb, target in (("lab", "./deck_lab.sh"), ("autodeck", "./auto_deck.sh"),
                                 ("check | packs | cards", './lab_query.sh "$verb"'),
                                 ("referee", "./referee.sh"), ("play", "./run.sh"),
                                 ("mcp", "python3 tools/shandalar_mcp.py")):
                self.assertIn(f'{verb}) exec {target} "$@" ;;', script)
            self.assertIn('{"error":{"tool":"shandalar","exit":2,"kind":"option"', script)
            # -V is answered by the door itself, from the version stamped
            # at packaging time — a release has no tools/banner.sh.
            self.assertIn('-V | --version) echo "shandalar.sh — Shandalar @VERSION@"; exit 0 ;;', script)
        self.assertIn('sed -i "s/@VERSION@/$VERSION/" "$STAGE/shandalar.sh"', source)
        repo_door = (pack.ROOT / 'shandalar.sh').read_text(encoding='utf-8')
        for verb, target in (("lab", "DeckLab/deck_lab.sh"), ("autodeck", "DeckLab/auto_deck_cli.sh"),
                             ("check | packs | cards", 'DeckLab/lab_query.sh "$verb"'),
                             ("referee", "DeckLab/referee.sh"), ("convert", "./tools/deck_convert.sh"),
                             ("mcp", "python3 tools/shandalar_mcp.py")):
            self.assertIn(f'{verb}) exec {target} "$@" ;;', repo_door)
        self.assertIn('{"error":{"tool":"shandalar","exit":2,"kind":"option"', repo_door)

    def test_card_pack_and_traversal_are_refused(self):
        for name in ("skin/cardart/island.jpg", "skin/../secret", "/skin/frame.png", "skin\\frame.png"):
            with self.subTest(name=name):
                with zipfile.ZipFile(self.skin, "w") as archive:
                    archive.writestr(name, b"payload")
                with self.assertRaises(ValueError):
                    pack.check_skin(self.skin)

    def test_a_skin_the_manalink_door_filled_is_refused(self):
        # The owner, 2026-10-17: a release never carries a Manalink skin.
        with zipfile.ZipFile(self.skin, "w") as archive:
            archive.writestr("skin/card_back.png", b"payload")
            archive.writestr("skin/from_manalink.txt", b"card_back\n")
        with self.assertRaisesRegex(ValueError, "Manalink"):
            pack.check_skin(self.skin)

    def test_missing_payload_refuses_before_output(self):
        with self.assertRaises(ValueError):
            self.build("linux64")
        self.assertFalse(self.out.exists())

    def test_overwrite_is_refused(self):
        self.make_export("linux64")
        outputs = self.build("linux64")
        before = [pack.digest(p) for p in outputs]
        with self.assertRaises(ValueError):
            self.build("linux64")
        self.assertEqual(before, [pack.digest(p) for p in outputs])

    def test_override_inside_mac_app_is_refused(self):
        self.make_export("macos")
        (self.folder / "Shandalar.app/Contents/Resources/override.cfg").write_text("test profile")
        with self.assertRaises(ValueError):
            self.build("macos")

    def test_local_pack_inside_mac_app_is_refused(self):
        self.make_export("macos")
        path = self.folder / "Shandalar.app/Contents/Resources" / pack.LOCAL_PACK
        path.write_bytes(b"must remain a local construction artifact")
        with self.assertRaisesRegex(ValueError, "must not be released"):
            self.build("macos")

    def test_fallen_empires_pack_inside_mac_app_is_refused(self):
        self.make_export("macos")
        path = self.folder / "Shandalar.app/Contents/Resources/Pack-2-Fallen-Empires.zip"
        path.write_bytes(b"local only")
        with self.assertRaisesRegex(ValueError, "must not be released"):
            self.build("macos")

    def test_card_art_inside_mac_app_is_refused(self):
        # The macOS payload is the only one gathered by rglob, so a ZIP
        # dropped where the README says not to ("Keep skin/ BESIDE
        # Shandalar.app") rode into both release ZIPs and their
        # SHA256SUMS. The card art is the one file this project never
        # publishes (licence), so it must stop the package.
        for name in ("cardart.zip", "original_skin.zip", "my_pictures.zip"):
            with self.subTest(name=name):
                self.make_export("macos")
                path = self.folder / "Shandalar.app/Contents/Resources" / name
                path.write_bytes(b"pictures that are not ours to publish")
                with self.assertRaisesRegex(ValueError, "must not be released"):
                    self.build("macos")
                self.assertFalse(self.out.exists())
                path.unlink()

    def test_home_path_in_binary_is_refused(self):
        # A path INTO the home, which is what a leak is. (It wrote the bare
        # home until 2026-10-03; since the guard matches on a path boundary
        # a bare one-component home — HOME=/root — is no longer a hit by
        # itself, and this test should not depend on the runner's home.)
        self.make_export("linux64")
        (self.folder / "Shandalar.x86_64").write_bytes(
            (str(Path.home()) + "/PROJECTS/shandalar/game/main.gd").encode())
        with self.assertRaises(ValueError):
            self.build("linux64")

    def test_symlink_payload_is_refused(self):
        self.make_export("linux64")
        binary = self.folder / "Shandalar.x86_64"
        binary.unlink()
        binary.symlink_to(self.root / "LICENSE")
        with self.assertRaises(ValueError):
            self.build("linux64")


class GuardPrivateTest(unittest.TestCase):
    """THE HOME-PATH GUARD MATCHES A PATH, NOT A SUBSTRING (bug pass
    2026-10-03).

    `guard_private` looked for `$HOME` as bare bytes: HOME=/root (a Docker
    build) refused the stock Godot template, whose scene tree root is
    "/root", HOME=/ refused every file there is, and a home spelt the way
    a Windows binary or a JSON file spells it — UTF-16, backslashes,
    escaped slashes — went through.
    """

    def _refused(self, payload: bytes, home: str) -> bool:
        with tempfile.TemporaryDirectory() as tmp:
            path = Path(tmp) / "payload.bin"
            path.write_bytes(payload)
            try:
                pack.guard_private([path], home=home)
            except ValueError:
                return True
            return False

    def test_an_apk_cannot_hide_the_home_in_a_deflated_member(self):
        # 4,866 of the Quest APK's 4,940 entries are deflated: the raw bytes
        # of the package never show a path inside one (2026-10-03).
        with tempfile.TemporaryDirectory() as tmp:
            apk = Path(tmp) / "Shandalar.apk"
            with zipfile.ZipFile(apk, "w", compression=zipfile.ZIP_DEFLATED) as archive:
                archive.writestr("assets/decks/mined.deck", b"// next: /home/builder/run\n" * 50)
            self.assertNotIn(b"/home/builder", apk.read_bytes(), "the fixture really hides it")
            with self.assertRaises(ValueError) as caught:
                pack.guard_private([apk], home="/home/builder")
            self.assertIn("mined.deck", str(caught.exception))
            clean = Path(tmp) / "Clean.apk"
            with zipfile.ZipFile(clean, "w", compression=zipfile.ZIP_DEFLATED) as archive:
                archive.writestr("assets/decks/big_green.deck", b"4 Llanowar Elves\n" * 50)
            pack.guard_private([clean], home="/home/builder")
            broken = Path(tmp) / "Broken.apk"
            broken.write_bytes(b"not a zip at all")
            with self.assertRaises(ValueError) as caught:
                pack.guard_private([broken], home="/home/builder")
            self.assertIn("not an APK", str(caught.exception))

    def test_a_name_cut_by_a_read_block_is_judged_whole(self):
        # The guard reads 1 MiB at a time; "/home/ann" ending right on the
        # block's edge is "/home/anna" once the next block is read — a
        # LONGER name, not the home (review of 0.50.9).
        edge = 1024 * 1024
        longer = b"x" * (edge - len(b"/home/ann")) + b"/home/ann" + b"a/notes\n"
        self.assertFalse(self._refused(longer, "/home/ann"), "a longer name is not the home")
        inside = b"x" * (edge - len(b"/home/ann")) + b"/home/ann" + b"/notes\n"
        self.assertTrue(self._refused(inside, "/home/ann"), "a path into the home is")
        at_end = b"x" * 100 + b"/home/ann"
        self.assertTrue(self._refused(at_end, "/home/ann"), "the home as the file's last bytes")

    def test_any_zip_payload_is_read_member_by_member(self):
        with tempfile.TemporaryDirectory() as tmp:
            for name in ("skin.zip", "Shandalar.aab", "Shandalar.apk"):
                archive_path = Path(tmp) / name
                with zipfile.ZipFile(archive_path, "w", compression=zipfile.ZIP_DEFLATED) as archive:
                    archive.writestr("notes.txt", b"see /home/builder/x\n" * 40)
                with self.subTest(name=name), self.assertRaises(ValueError):
                    pack.guard_private([archive_path], home="/home/builder")

    def test_an_unreadable_member_is_unreadable_not_a_home_path(self):
        with tempfile.TemporaryDirectory() as tmp:
            apk = Path(tmp) / "Shandalar.apk"
            with zipfile.ZipFile(apk, "w", compression=zipfile.ZIP_DEFLATED) as archive:
                archive.writestr("classes.dex", b"dex bytes " * 400)
            data = bytearray(apk.read_bytes())
            data[60] ^= 0xFF          # inside the deflated member
            apk.write_bytes(bytes(data))
            with self.assertRaises(pack.UnreadablePayload) as caught:
                pack.guard_private([apk], home="/home/builder")
            self.assertIn("cannot read", str(caught.exception))

    def test_the_guard_command_line_names_what_it_found(self):
        with tempfile.TemporaryDirectory() as tmp:
            stage = Path(tmp) / "stage"
            (stage / "sub").mkdir(parents=True)
            (stage / "clean.txt").write_text("nothing here\n")
            env = dict(os.environ, HOME="/home/builder", SHANDALAR_NO_BANNER="1")
            run = lambda *paths: subprocess.run(
                [sys.executable, str(pack.ROOT / "tools" / "package_release.py"), "--guard", *map(str, paths)],
                capture_output=True, text=True, env=env, timeout=60)
            done = run(stage)
            self.assertEqual(done.returncode, 0, done.stderr)
            (stage / "sub" / "report.txt").write_text("next: /home/builder/decks/x.deck\n".encode("utf-16-le").decode("latin-1"),
                                                      encoding="latin-1")
            done = run(stage)
            self.assertEqual(done.returncode, 1, done.stderr)
            self.assertIn("report.txt", done.stderr)
            broken = Path(tmp) / "Broken.apk"
            broken.write_bytes(b"not a zip")
            done = run(broken)
            self.assertEqual(done.returncode, 2, done.stderr)
            self.assertIn("Broken.apk", done.stderr)

    def test_the_home_is_caught_in_every_form_a_file_carries_it(self):
        cases = {
            "utf-8": b"x /home/builder/src/a.gd y",
            "the bare home": b'"/home/builder"',
            "utf-16-le": "/home/builder/src".encode("utf-16-le"),
            "utf-16-be": "/home/builder/src".encode("utf-16-be"),
            "json-escaped": b'{"p": "\\/home\\/builder\\/src"}',
            "windows backslashes": b"C:\\Users\\builder\\Desktop",
            "utf-16 backslashes": "C:\\Users\\builder\\x".encode("utf-16-le"),
            "across a block": b"x" * (1024 * 1024 - 5) + b"/home/builder/x",
        }
        for label, payload in cases.items():
            with self.subTest(label):
                self.assertTrue(self._refused(payload, "/home/builder"), label)

    def test_a_json_escaped_windows_home_is_caught(self):
        # HUNT 2026-10-21: a JSON string spells "C:\Users\builder" with
        # every backslash doubled, and only "/", "\" and "\/" were looked
        # for — tools/test_tracked_tree.py already refused it in the tree,
        # the release guard let it into a staged package.
        for home in ("/home/builder", "C:\\Users\\builder"):
            for payload in (b'{"p": "C:\\\\Users\\\\builder\\\\x"}',
                            '"C:\\\\Users\\\\builder"'.encode("utf-16-le")):
                with self.subTest(home=home, payload=payload):
                    self.assertTrue(self._refused(payload, home))
        self.assertFalse(self._refused(b'"C:\\\\Users\\\\builders\\\\x"', "/home/builder"),
                         "a longer name is still not the home")

    def test_a_longer_name_is_not_the_home(self):
        self.assertFalse(self._refused(
            b"/home/builders/x and /home/builder_old/y", "/home/builder"))
        self.assertFalse(self._refused(
            "/home/buildery".encode("utf-16-le"), "/home/builder"))

    def test_a_root_build_passes_godots_root_node_and_catches_its_files(self):
        self.assertFalse(self._refused(
            b"get_node('/root') /root\x00_msg /root_node_layout /rootorg", "/root"))
        self.assertTrue(self._refused(b"/root/PROJECTS/shandalar/x", "/root"))
        self.assertTrue(self._refused("/root/x".encode("utf-16-le"), "/root"))

    def test_an_empty_or_slash_home_refuses_nothing_by_itself(self):
        for home in ("", "/"):
            with self.subTest(home=home):
                self.assertFalse(self._refused(b"/usr/lib/x /etc /home/", home))


class DispatcherRefusalTest(unittest.TestCase):
    """THE PACKAGED DOOR'S REFUSAL IS ONE JSON LINE WHATEVER THE VERB HELD
    (bug pass 2026-10-03) — the same fix as shandalar.sh's own door
    (tools/test_shandalar_sh.py): only `"`, `\\` and three controls were
    removed, so an ESC or a Latin-1 byte made the line invalid JSON."""

    def test_an_unknown_verb_is_valid_json_whatever_bytes_it_held(self):
        with tempfile.TemporaryDirectory() as tmp:
            door = Path(tmp) / "shandalar.sh"
            door.write_text(pack.DISPATCHER, encoding="utf-8")
            for verb in (b"bad\x1bverb", b"bell\x07\x7f", b"caf\xe9", b"\xff\xfe", "caf\u00e9".encode()):
                with self.subTest(verb=verb):
                    done = subprocess.run([b"bash", str(door).encode(), verb], cwd=tmp,
                                          capture_output=True, timeout=60,
                                          stdin=subprocess.DEVNULL)
                    self.assertEqual(done.returncode, 2, done.stderr)
                    lines = done.stdout.splitlines()
                    self.assertEqual(len(lines), 1, done.stdout)
                    error = json.loads(lines[0])["error"]
                    self.assertEqual(error["kind"], "option")
                    if verb == "caf\u00e9".encode():
                        self.assertEqual(error["verb"], "caf\u00e9", "valid UTF-8 is kept")



class PortableLinesTest(unittest.TestCase):
    """THE PORTABLE GAME (0.70.1): the launchers point the engine at
    portable/ with the same variables the game sets when it starts itself
    there (game/portable_mode.gd, PortableMode.OVERRIDDEN and env_for)."""

    def test_the_launchers_set_what_the_game_sets(self):
        source = (pack.ROOT / "game" / "portable_mode.gd").read_text(encoding="utf-8")
        block = re.search(r"const OVERRIDDEN := \{(.*?)\n\}", source, re.S).group(1)
        systems = dict(re.findall(r'"(\w+)": \[([^\]]*)\]', block))
        self.assertEqual(set(systems), {"windows", "linux", "macos"})
        self.assertIn('const ENV_PORTABLE := "SHANDALAR_PORTABLE"', source)
        self.assertIn('const SYSTEM_PREFIX := "SHANDALAR_SYSTEM_"', source)
        lines = {"windows": pack.PORTABLE_BAT, "linux": pack.PORTABLE_SH_LINUX,
                 "macos": pack.PORTABLE_SH_MACOS}
        for system, names in systems.items():
            for name in re.findall(r'"(\w+)"', names):
                self.assertIn(name + "=", lines[system], (system, name))
                self.assertIn("SHANDALAR_SYSTEM_" + name + "=", lines[system], (system, name))
            self.assertIn("SHANDALAR_PORTABLE=", lines[system])
        # Linux's cache folder is the game's too: env_for joins "cache".
        self.assertIn('XDG_CACHE_HOME="$SHANDALAR_PORTABLE/cache"', pack.PORTABLE_SH_LINUX)
        self.assertIn('out["XDG_CACHE_HOME"] = native.path_join("cache")', source)

    def test_the_lines_parse_and_the_steam_deck_carries_them(self):
        deck = (pack.ROOT / "packaging" / "handhelds" / "steam-deck.sh").read_text(encoding="utf-8")
        self.assertIn(pack.PORTABLE_SH_LINUX, deck)
        for lines in (pack.PORTABLE_SH_LINUX, pack.PORTABLE_SH_MACOS):
            checked = subprocess.run(["sh", "-n"], input="set -eu\n" + lines, text=True,
                                     capture_output=True)
            self.assertEqual(checked.returncode, 0, checked.stderr)
        # A folder such as "Program Files (x86)" must not end a block.
        self.assertNotIn("(", pack.PORTABLE_BAT)
        self.assertTrue(pack.PORTABLE_BAT.endswith(":shandalar_start\r\n"))
        self.assertNotIn("\n", pack.PORTABLE_BAT.replace("\r\n", ""))

    def test_a_portable_game_in_a_folder_runs_inside_it(self):
        # The Linux lines, run for real: a game folder with portable/ gets
        # XDG_DATA_HOME inside it and keeps the system's own value; one
        # without is left alone.
        with tempfile.TemporaryDirectory() as tmp:
            game = Path(tmp) / "Shandalar 0.70.1"
            game.mkdir()
            script = ('cd -- "$1"\n' + pack.PORTABLE_SH_LINUX
                      + 'printf "%s|%s|%s" "${XDG_DATA_HOME:-}" "${SHANDALAR_SYSTEM_XDG_DATA_HOME:-}" '
                      + '"${SHANDALAR_PORTABLE:-}"\n')
            env = {k: v for k, v in os.environ.items() if not k.startswith("SHANDALAR_")}
            env["XDG_DATA_HOME"] = "/home/you/.local/share"
            plain = subprocess.run(["sh", "-c", script, "sh", str(game)], env=env,
                                   capture_output=True, text=True, check=True).stdout
            self.assertEqual(plain, "/home/you/.local/share||")
            (game / "portable").mkdir()
            inside = subprocess.run(["sh", "-c", script, "sh", str(game)], env=env,
                                    capture_output=True, text=True, check=True).stdout
            real = str((game / "portable").resolve())
            self.assertEqual(inside, f"{real}|/home/you/.local/share|{real}")

if __name__ == "__main__":
    unittest.main()
