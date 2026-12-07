#!/usr/bin/env bash
# Deck Lab — headless AI-vs-AI deck testing. All arguments are forwarded
# to DeckLab/simulate.gd; run `DeckLab/deck_lab.sh --help` for the full manual,
# `-V`/`--version` for the project's version, and see DeckLab/README.md
# for the long-form documentation.
#
# Uses the project-pinned Godot (../tools/godot), falling back to PATH.
#
# Exit codes (the Lab's own; this wrapper adds only 3):
#   0 a finished run, every output file written
#   1 the run broke   2 the command line was wrong   3 no Godot to run
#   4 a --sweep finished, but its control pair did not replay the null
set -euo pipefail

# THE LAB LIVES IN ITS OWN FOLDER (2026-09-05), so the Godot project root
# is one level UP from this script. Resolved from the script's own path
# and applied exactly once — the line this replaced did `cd "$(dirname
# "$0")"`, which was right while the script sat at the root and put the
# shell inside DeckLab/ afterwards. Both `DeckLab/deck_lab.sh` from the
# root and `./deck_lab.sh` from inside the folder now land in the same
# place.
cd "$(cd "$(dirname "$0")/.." && pwd)"

# THE FAMILY JOINS THE LAB, rather than the other way round. The Lab drew
# the first banner here and owns the rules the rest copied; all this adds
# is the two things the family has that the Lab did not:
#   * `-V` / `--version`, answered HERE so that a version question never
#     has to start an engine, and
#   * SHANDALAR_NO_BANNER, mapped onto the Lab's own older
#     DECK_LAB_NO_BANNER so that one export silences all twelve tools.
# The banner itself is still simulate.gd's, drawn through LabConsole.
# AND NO BANNER_HINT HERE (2026-09-11), where the other four shell tools
# gained one: the Lab has answered a bare command line with two copyable
# invocations and a pointer to --help since it was written
# (simulate.gd, `_usage_hint`), and that is the thing the family copied.
# It says it once, and deliberately without the wordmark — the Lab's own
# rule is no artwork on a refusal.
. tools/banner.sh
for arg in "$@"; do
	case "$arg" in
		-V | --version) shandalar_version_line "deck_lab.sh" .; exit 0 ;;
	esac
done
case "${SHANDALAR_NO_BANNER:-}" in
	"" | 0) ;;
	*) export DECK_LAB_NO_BANNER=1 ;;
esac

. tools/runtime.sh
shandalar_find_godot
shandalar_find_timeout

# THE ENGINE'S LOG WHERE THE CALLER SAYS (2026-12-07): SHANDALAR_LOG_FILE,
# when set, is Godot's `--log-file` — the MCP server points it into its
# workspace, so a tool call no longer writes the player's own
# user://logs/godot.log and rotates their game's log away. Unset, Godot
# logs where it always did. (`${a[@]+...}`: bash 3.2 calls an empty
# array unbound under `set -u`.)
log_file=()
if [ -n "${SHANDALAR_LOG_FILE:-}" ]; then
	log_file=(--log-file "$SHANDALAR_LOG_FILE")
fi

# WHETHER THERE IS A HUMAN LOOKING, which GDScript cannot ask on its own.
# stderr is the channel the banner and the progress bar use, so stderr is
# the stream to test: `deck_lab.sh ... > run.log` keeps the artwork on
# screen and the log clean, while `... > run.log 2>&1` — what a script or
# an agent writes — gets no decoration at all. `tput` needs a terminal
# itself, hence the fallback; DeckLab/lab_console.gd clamps the width.
if [ -t 2 ]; then
	export DECK_LAB_TTY=1
	export DECK_LAB_COLUMNS="${COLUMNS:-$(tput cols 2>/dev/null || echo 80)}"
else
	export DECK_LAB_TTY=0
fi

# THE IMPORT WARM-UP, ONLY WHEN IT IS NEEDED. It costs ~2.6 s, and it ran
# on every invocation — a fifth of a 20-game smoke. What it is actually
# for is Godot's global script-class cache (`class_name` lookups) and the
# import of any new resource, so it runs when that cache is missing or
# older than a script. Rebuilding it is otherwise the editor's job.
CACHE=.godot/global_script_class_cache.cfg
if [ ! -f "$CACHE" ] \
	|| [ -n "$(find . -name '*.gd' -newer "$CACHE" -not -path './.godot/*' -print -quit 2>/dev/null)" ]; then
	if [ -t 2 ]; then
		echo "deck_lab: importing project resources (first run after an edit)..." >&2
	fi
	"$SHANDALAR_TIMEOUT" -k 5 600 "$GODOT" --headless ${log_file[@]+"${log_file[@]}"} --import . >/dev/null 2>&1 </dev/null || true
fi

# `--no-header` keeps Godot's own version line out of the report: stdout
# belongs to the tool, and a machine reading this run should not have to
# skip two lines of engine banner first.
exec "$GODOT" --headless --no-header ${log_file[@]+"${log_file[@]}"} --path . \
	--script res://DeckLab/simulate.gd -- "$@"
