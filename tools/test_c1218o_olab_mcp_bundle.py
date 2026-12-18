"""The Deck Lab's `--replay-bundle PATH` through the MCP server (campaign
2026-12-18, builder-073): the bundle a raw `lab` line names is a file the Lab
reads, so the server fences it like a deck — under the checkout or the
workspace, never a `user://` path or a climb out — and it must be a bundle:
a `.zip`, or the folder one was unzipped to. Before this the switch was not
one the server knew, and a raw line handed any path to the Lab.

Run: python3 -m unittest discover -s tools -p 'test_c1218o_olab_mcp_bundle.py'
"""

import json
import sys
import tempfile
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import shandalar_mcp as mcp  # noqa: E402
from test_shandalar_mcp import Client  # noqa: E402


class ReplayBundleFenceTest(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory(prefix="shandalar-mcp-bundle-")
        self.addCleanup(self.tmp.cleanup)
        self.home = Path(self.tmp.name).resolve()
        self.door = self.home / "shandalar.sh"
        self.door.write_text("#!/bin/sh\nexit 0\n", encoding="utf-8")
        self.door.chmod(0o755)
        self.workspace = self.home / "ws"
        self.workspace.mkdir()
        self.server = mcp.Server(self.door, self.workspace)
        self.addCleanup(self.server.shutdown)

    def refused(self, argv: list[str]) -> dict:
        with self.assertRaises(mcp.ToolError, msg=str(argv)) as caught:
            self.server.fenced_args(argv, "lab")
        return caught.exception.envelope

    def test_the_switch_is_a_fenced_read(self):
        self.assertIn("--replay-bundle", mcp.Server.BUNDLE_SWITCHES)
        self.assertNotIn("--replay-bundle", mcp.Server.WRITE_SWITCHES,
                         "the Lab reads the bundle; it writes only into --out")

    def test_a_bundle_outside_both_homes_is_refused(self):
        with tempfile.TemporaryDirectory(prefix="shandalar-mcp-outside-") as outside:
            secret = Path(outside) / "pair0_seed5_stalled.zip"
            secret.write_bytes(b"PK\x05\x06" + bytes(18))
            climbing = str(Path("..") / ".." / Path(outside).name / secret.name)
            for argv in (["--replay-bundle", str(secret)],
                         ["--replay-bundle=" + str(secret)],
                         ["--replay-bundle", outside],
                         ["--replay-bundle", climbing],
                         ["--replay-bundle", "user://records/pair0_seed5_stalled.zip"],
                         ["--replay-bundle", "/etc/hostname"]):
                with self.subTest(argv=argv):
                    error = self.refused(argv)
                    self.assertEqual(error["kind"], "path", error)
                    self.assertEqual(error["flag"], "--replay-bundle", error)

    def test_a_file_that_is_not_a_bundle_is_refused(self):
        (self.workspace / "notes.json").write_text("{}", encoding="utf-8")
        (self.home / "AGENTS.md").write_text("# contract\n", encoding="utf-8")
        for name in ("notes.json", str(self.home / "AGENTS.md")):
            with self.subTest(name=name):
                error = self.refused(["--replay-bundle", name])
                self.assertEqual(error["kind"], "path", error)
                self.assertIn(".zip", error["message"], error)

    def test_a_bundle_inside_passes_and_a_bare_name_is_the_workspace_s(self):
        runs = self.workspace / "runs" / "lab-1" / "records"
        runs.mkdir(parents=True)
        bundle = runs / "pair0_seed5_stalled.zip"
        bundle.write_bytes(b"PK\x05\x06" + bytes(18))
        (self.workspace / "mine.zip").write_bytes(b"PK\x05\x06" + bytes(18))
        unzipped = self.workspace / "unzipped"
        unzipped.mkdir()
        (unzipped / "bundle.json").write_text("{}", encoding="utf-8")
        checked, out = self.server.fenced_args(["--replay-bundle", str(bundle), "--out", "replay"], "lab")
        self.assertEqual(checked[:2], ["--replay-bundle", str(bundle)])
        self.assertEqual(out, (self.workspace / "replay").resolve())
        checked, _ = self.server.fenced_args(["--replay-bundle", "mine.zip"], "lab")
        self.assertEqual(checked, ["--replay-bundle", str((self.workspace / "mine.zip").resolve())],
                         "a bare name is the workspace's file, handed over whole")
        checked, _ = self.server.fenced_args(["--replay-bundle=unzipped"], "lab")
        self.assertEqual(checked, ["--replay-bundle", str(unzipped.resolve())], "an unzipped bundle's folder")
        # A name nothing answers to goes as typed: the Lab's own refusal says so.
        checked, _ = self.server.fenced_args(["--replay-bundle", "gone.zip"], "lab")
        self.assertEqual(checked, ["--replay-bundle", "gone.zip"])

    def test_a_deck_is_still_a_deck_and_not_a_bundle(self):
        (self.workspace / "mine.zip").write_bytes(b"PK\x05\x06" + bytes(18))
        error = self.refused(["--deck-a", "mine.zip", "--deck-b", "random"])
        self.assertIn("deck file", error["message"], error)



# A door that answers the one line these tests send: `lab --replay-bundle
# PATH ... --out DIR`, as the Lab does — a report on stdout, replay.json,
# game.log and game.mpn in DIR, exit 0 (the same game) or 5 (another way);
# a bundle named `broken` is the Lab's refusal (exit 2, kind `bundle`).
REPLAY_DOOR = r'''#!/usr/bin/env python3
import json, sys
from pathlib import Path
here = Path(__file__).resolve().parent
(here / "calls.log").open("a").write(json.dumps(sys.argv[1:]) + "\n")
args = sys.argv[1:]
verb, rest = (args[0] if args else ""), args[1:]
if verb in ("-V", "--version"):
    print("shandalar.sh - Shandalar 9.9.9"); sys.exit(0)
if verb == "lab" and "--replay-bundle" in rest:
    bundle = rest[rest.index("--replay-bundle") + 1]
    if "broken" in bundle:
        print(json.dumps({"error": {"tool": "deck_lab", "exit": 2, "kind": "bundle", "flag": "--replay-bundle",
                                    "message": "cannot replay: 'broken.zip' is not a whole zip"}}))
        sys.exit(2)
    same = "differs" not in bundle
    out = Path(rest[rest.index("--out") + 1])
    out.mkdir(parents=True, exist_ok=True)
    verdict = {"reproduced": same, "comparable": same,
               "differences": [] if same else ["it was made by Shandalar 0.0.1; this is 9.9.9"],
               "was": {"outcome": "stalled"}, "now": {"outcome": "stalled" if same else "a_won"},
               "first_difference": {} if same else {"line": 3, "bundle": "a", "replay": "b"},
               "bundle": Path(bundle).name, "game": "A (wizard) on the play against B (wizard), seed 5"}
    (out / "replay.json").write_text(json.dumps(verdict))
    (out / "game.log").write_text("line\n")
    (out / "game.mpn").write_text("[Notation \"MPN/0.2\"]\n")
    print("Deck Lab replay: %s" % Path(bundle).name)
    print("REPRODUCED: the same result, and the same log line for line." if same
          else "NOT REPRODUCED: the game went another way.")
    sys.exit(0 if same else 5)
print(json.dumps({"error": {"tool": "deck_lab", "exit": 2, "kind": "option", "message": "fake: not this line"}}))
sys.exit(2)
'''


class ReplayBundleToolTest(unittest.TestCase):
    """The lab tool's `replay_bundle` (2026-12-18): the Lab's `--replay-bundle`
    run, its `replay.json` read into the answer — `verdict`, `replay`, the
    exit code — and a raw `--replay-bundle` line read the same way, never as
    a run (it writes no run.json)."""

    @classmethod
    def setUpClass(cls):
        cls.tmp = tempfile.TemporaryDirectory(prefix="shandalar-mcp-replay-")
        cls.home = Path(cls.tmp.name).resolve()
        cls.door = cls.home / "shandalar.sh"
        cls.door.write_text(REPLAY_DOOR, encoding="utf-8")
        cls.door.chmod(0o755)
        cls.workspace = cls.home / "ws"
        records = cls.workspace / "runs" / "lab-1" / "records"
        records.mkdir(parents=True)
        for name in ("pair0_seed5_stalled.zip", "pair0_seed6_differs.zip", "broken.zip"):
            (records / name).write_bytes(b"PK\x05\x06" + bytes(18))
        cls.records = records
        cls.client = Client(cls.door, cls.workspace)
        cls.client.ask("initialize", {"protocolVersion": "2025-03-26", "capabilities": {},
                                      "clientInfo": {"name": "test", "version": "0"}})
        cls.client.notify("notifications/initialized")

    @classmethod
    def tearDownClass(cls):
        cls.client.close()
        cls.tmp.cleanup()

    def bundle(self, name: str) -> str:
        return str(self.records / name)

    def test_the_lab_tool_describes_replay_bundle_and_bundle(self):
        tools = {t["name"]: t for t in self.client.ask("tools/list")["result"]["tools"]}
        props = tools["lab"]["inputSchema"]["properties"]
        self.assertEqual(props["replay_bundle"]["type"], "string")
        self.assertIn("replay.json", props["replay_bundle"]["description"])
        self.assertEqual(props["bundle"]["type"], "boolean")
        self.assertIn("replay_bundle", tools["lab"]["description"])

    def test_a_typed_replay_reads_replay_json_into_the_answer(self):
        answer = self.client.payload("lab", {"replay_bundle": self.bundle("pair0_seed5_stalled.zip")})
        self.assertEqual(answer["exit"], 0)
        self.assertEqual(answer["verdict"], "REPRODUCED")
        self.assertTrue(answer["replay"]["reproduced"])
        self.assertEqual(answer["replay"]["differences"], [])
        self.assertIn("REPRODUCED", answer["report"])
        self.assertNotIn("run", answer, "a replay is not a run")
        argv = answer["argv"]
        self.assertEqual(argv[:2], ["--replay-bundle", self.bundle("pair0_seed5_stalled.zip")])
        out = Path(argv[argv.index("--out") + 1])
        self.assertTrue(self.workspace.resolve() in out.parents, "the replay's folder is the workspace's")
        self.assertIn("--quiet", argv)
        self.assertEqual(sorted(Path(f).name for f in answer["files"]), ["game.log", "game.mpn", "replay.json"])

    def test_another_way_is_an_answer_with_exit_5_not_an_error(self):
        result = self.client.call("lab", {"replay_bundle": self.bundle("pair0_seed6_differs.zip"), "out": "replay2"})
        self.assertFalse(result.get("isError"), result)
        answer = result["structuredContent"]
        self.assertEqual(answer["exit"], 5)
        self.assertEqual(answer["verdict"], "NOT REPRODUCED")
        self.assertFalse(answer["replay"]["reproduced"])
        self.assertEqual(answer["replay"]["differences"], ["it was made by Shandalar 0.0.1; this is 9.9.9"])
        self.assertEqual(answer["out"], "ws/replay2")

    def test_the_lab_s_refusal_is_the_answer(self):
        result = self.client.call("lab", {"replay_bundle": self.bundle("broken.zip")})
        self.assertTrue(result["isError"], result)
        self.assertEqual(result["structuredContent"]["error"]["kind"], "bundle")

    def test_a_raw_replay_line_is_read_as_a_replay(self):
        answer = self.client.payload("lab", {"argv": ["--replay-bundle=" + self.bundle("pair0_seed6_differs.zip")]})
        self.assertEqual(answer["exit"], 5)
        self.assertEqual(answer["verdict"], "NOT REPRODUCED")
        self.assertIn("replay", answer)
        self.assertNotIn("run", answer)

    def test_replay_bundle_stands_alone(self):
        for extra in ({"deck_a": "a.deck"}, {"games": 3}, {"dry_run": True}, {"argv": ["--games", "3"]},
                      {"extra_args": ["--seed", "4"]}, {"rated": True}):
            with self.subTest(extra=extra):
                result = self.client.call("lab", {"replay_bundle": self.bundle("pair0_seed5_stalled.zip"), **extra})
                self.assertTrue(result["isError"], result)
                error = result["structuredContent"]["error"]
                self.assertEqual(error["kind"], "option", error)
                self.assertIn("replay_bundle", error["message"])

    def test_a_replay_bundle_outside_is_fenced(self):
        result = self.client.call("lab", {"replay_bundle": "/etc/hostname"})
        self.assertTrue(result["isError"], result)
        self.assertEqual(result["structuredContent"]["error"]["kind"], "path")


if __name__ == "__main__":
    unittest.main()
