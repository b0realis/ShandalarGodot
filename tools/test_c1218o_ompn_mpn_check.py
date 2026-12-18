#!/usr/bin/env python3
"""Self-test for tools/mpn_check.sh — the strict MPN validator's and the
repair's shell wrapper (campaign 2026-12-18). No network and no real
Godot: a stand-in Godot records the command line it was given and exits
with the code it is told to, so the wrapper's own contract is held here
and the tool's behaviour is left to the GUT tests that call
tools/mpn_check.gd's `run` (tests/tools/test_c1218o_ompn_mpn_check.gd).

Run from the repo root:
    python3 -m unittest discover -s tools -p 'test_c1218o_ompn_mpn_check.py'

What it holds:
  * `-V` / `--version` is answered by the shell, without an engine.
  * No Godot is exit 3, the wrapper's own code, with nothing on stdout.
  * The exec line: the project root, the script, `--` before the user's
    arguments (Godot swallows switches that are not behind it), the
    caller's SHANDALAR_LOG_FILE as `--log-file`, and the tool's exit code
    passed through unchanged (0, 1 and 2 mean different things).
  * The script parses, is executable, names its exit codes, and the
    GDScript it starts is there with the switches its help names.
"""

import json
import os
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import tool_banner  # noqa: E402

ROOT = Path(__file__).resolve().parent.parent
SCRIPT = "tools/mpn_check.sh"

## A Godot that is not one: it appends its argv to $STAND_IN_LOG as one
## JSON line and exits with $STAND_IN_EXIT (0 for the import warm-up).
STAND_IN = """#!%s
import json, os, sys
with open(os.environ["STAND_IN_LOG"], "a", encoding="utf-8") as log:
    log.write(json.dumps(sys.argv[1:]) + "\\n")
sys.exit(0 if "--import" in sys.argv else int(os.environ.get("STAND_IN_EXIT", "0")))
"""


def run(argv, **extra_env):
    env = dict(os.environ)
    env.pop(tool_banner.NO_BANNER_ENV, None)
    env.pop("SHANDALAR_LOG_FILE", None)
    env.update(extra_env)
    return subprocess.run(argv, cwd=str(ROOT), capture_output=True, text=True,
                          timeout=120, stdin=subprocess.DEVNULL, env=env)


class VersionTest(unittest.TestCase):

    def test_both_spellings_answer_without_an_engine(self):
        version = tool_banner.project_version(ROOT)
        for flag in ("-V", "--version"):
            done = run(["./" + SCRIPT, flag], GODOT="/nonexistent/godot")
            self.assertEqual(done.returncode, 0, done.stderr)
            self.assertEqual(done.stdout.strip(), "mpn_check.sh — Shandalar %s" % version)


class NoGodotTest(unittest.TestCase):

    def test_no_godot_is_exit_3_and_says_what_to_set(self):
        done = run(["./" + SCRIPT, "game.mpn"], GODOT="/nonexistent/godot")
        self.assertEqual(done.returncode, 3, done.stderr)
        self.assertIn("GODOT=", done.stderr)
        self.assertEqual(done.stdout, "")


class StandInTest(unittest.TestCase):

    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        scratch = Path(self.tmp.name)
        self.godot = scratch / "godot"
        self.godot.write_text(STAND_IN % sys.executable, encoding="utf-8")
        self.godot.chmod(0o755)
        self.log = scratch / "calls.jsonl"

    def tearDown(self):
        self.tmp.cleanup()

    def calls(self):
        return [json.loads(line) for line in self.log.read_text(encoding="utf-8").splitlines()]

    def test_the_users_arguments_reach_the_tool_behind_the_separator(self):
        done = run(["./" + SCRIPT, "--repair", "a game.mpn", "--out", "b.mpn"],
                   GODOT=str(self.godot), STAND_IN_LOG=str(self.log))
        self.assertEqual(done.returncode, 0, done.stderr)
        tool = self.calls()[-1]
        self.assertIn("--headless", tool)
        self.assertIn("--no-header", tool)
        self.assertEqual(tool[tool.index("--path") + 1], ".")
        self.assertEqual(tool[tool.index("--script") + 1], "res://tools/mpn_check.gd")
        self.assertEqual(tool[tool.index("--"):], ["--", "--repair", "a game.mpn", "--out", "b.mpn"])
        self.assertNotIn("--log-file", tool, "no log file unless the caller names one")

    def test_the_tools_exit_code_comes_back_unchanged(self):
        for code in (0, 1, 2):
            done = run(["./" + SCRIPT, "game.mpn"], GODOT=str(self.godot),
                       STAND_IN_LOG=str(self.log), STAND_IN_EXIT=str(code))
            self.assertEqual(done.returncode, code)

    def test_the_callers_log_file_is_the_engines(self):
        log_file = str(Path(self.tmp.name) / "engine.log")
        run(["./" + SCRIPT, "game.mpn"], GODOT=str(self.godot), STAND_IN_LOG=str(self.log),
            SHANDALAR_LOG_FILE=log_file)
        for call in self.calls():
            self.assertEqual(call[call.index("--log-file") + 1], log_file, call)


class ShapeTest(unittest.TestCase):

    @classmethod
    def setUpClass(cls):
        cls.text = (ROOT / SCRIPT).read_text(encoding="utf-8")
        cls.tool = (ROOT / "tools/mpn_check.gd").read_text(encoding="utf-8")

    def test_it_parses_and_is_executable(self):
        done = subprocess.run(["bash", "-n", SCRIPT], cwd=str(ROOT), capture_output=True,
                              text=True, timeout=60)
        self.assertEqual(done.returncode, 0, done.stderr)
        self.assertTrue(os.access(ROOT / SCRIPT, os.X_OK), SCRIPT + " must be executable")

    def test_it_names_its_exit_codes(self):
        header = self.text.split("set -euo pipefail")[0]
        for phrase in ("0 every file is valid", "1 a file is not valid",
                       "2 the command line was wrong", "3 no Godot to run"):
            self.assertIn(phrase, header)

    def test_the_tools_help_names_every_switch_it_takes(self):
        for switch in ("--repair", "--out", "-h | --help", "-V | --version"):
            self.assertIn(switch, self.tool.split('"""')[1], switch)
        for switch in ('"--repair"', '"--out"', '"--help"', '"--version"'):
            self.assertIn(switch, self.tool, "the parser takes " + switch)


if __name__ == "__main__":
    unittest.main()
