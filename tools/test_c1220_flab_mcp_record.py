"""The MCP server's `lab` tool and the Deck Lab's `--record errors` (campaign
2026-12-20): `record` is an enum, the Lab's own filters in the Lab's order
(`DeckLab/simulate.gd` `RECORD_FILTERS`), so `errors` — the games whose play
raised an engine error — is a word the server passes and one it does not
know is refused before a Godot starts, with the word it was near.

Run: python3 -m unittest discover -s tools -p 'test_c1220_flab_mcp_record.py'
"""

import re
import sys
import tempfile
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import shandalar_mcp as mcp  # noqa: E402

SIMULATE = Path(__file__).resolve().parent.parent / "DeckLab" / "simulate.gd"


def lab_filters() -> list[str]:
    """`RECORD_FILTERS` as the Lab declares it."""
    found = re.search(r"^const RECORD_FILTERS := \[(.*?)\]", SIMULATE.read_text(encoding="utf-8"), re.M)
    assert found, "simulate.gd declares RECORD_FILTERS"
    return re.findall(r'"([a-z]+)"', found.group(1))


class RecordEnumTest(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory(prefix="shandalar-mcp-record-")
        self.addCleanup(self.tmp.cleanup)
        home = Path(self.tmp.name).resolve()
        door = home / "shandalar.sh"
        door.write_text("#!/bin/sh\nexit 0\n", encoding="utf-8")
        door.chmod(0o755)
        workspace = home / "ws"
        workspace.mkdir()
        self.server = mcp.Server(door, workspace)
        self.addCleanup(self.server.shutdown)
        lab = next(tool for tool in self.server._catalogue() if tool["name"] == "lab")
        self.record = lab["inputSchema"]["properties"]["record"]

    def test_the_enum_is_the_lab_s_own_filters(self):
        self.assertEqual(self.record["type"], "string")
        self.assertEqual(self.record["enum"], lab_filters())
        self.assertEqual(self.record["enum"], ["losses", "stalls", "all", "errors"])

    def test_the_description_says_what_errors_keeps(self):
        self.assertIn("`errors`", self.record["description"])
        self.assertIn("engine error", self.record["description"])

    def test_errors_passes_and_a_word_the_lab_does_not_know_is_refused(self):
        for word in lab_filters():
            mcp.validate_argument(word, self.record, "lab", "record")
        with self.assertRaises(mcp.ToolError) as caught:
            mcp.validate_argument("error", self.record, "lab", "record")
        envelope = caught.exception.envelope
        self.assertEqual(envelope["kind"], "option", envelope)
        self.assertEqual(envelope["flag"], "record", envelope)
        self.assertIn("errors", envelope.get("suggestions", []), envelope)

    def test_the_line_carries_record_errors_and_bundle(self):
        argv, _ = self.server.lab_argv({"deck_a": "big_green.deck", "deck_b": "white_knights.deck",
                                        "record": "errors", "bundle": True})
        self.assertEqual(argv[argv.index("--record") + 1], "errors", argv)
        self.assertIn("--bundle", argv)


if __name__ == "__main__":
    unittest.main()
