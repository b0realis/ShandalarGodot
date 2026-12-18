#!/usr/bin/env bash
# MPN Check — the strict MPN validator and the repair of a recording cut off
# by a crash, on the command line. All arguments are forwarded to
# tools/mpn_check.gd; `./tools/mpn_check.sh --help` for the manual,
# `-V`/`--version` for the project's version; the format is
# docs/mpn-specification.md (§12, §13; §10 for the repair).
#
#   ./tools/mpn_check.sh FILE.mpn [FILE.mpn ...]          # check strictly
#   ./tools/mpn_check.sh --repair FILE.mpn [--out NEW.mpn] # repair a cut one
#
# Uses the project-pinned Godot (../tools/godot), falling back to PATH.
#
# Exit codes (the tool's own; this wrapper adds only 3):
#   0 every file is valid (--repair: the copy was written, or the file is whole)
#   1 a file is not valid (--repair: it cannot be repaired, or the copy
#     could not be written)
#   2 the command line was wrong   3 no Godot to run
set -euo pipefail
cd "$(dirname "$0")/.."

# `-V` / `--version` here, so a version question never starts an engine.
# No banner: stdout is the report, one line a problem, for a program to
# read as it reads a compiler's.
. tools/banner.sh
for arg in "$@"; do
	case "$arg" in
		-V | --version) shandalar_version_line "mpn_check.sh" .; exit 0 ;;
	esac
done

. tools/runtime.sh
shandalar_find_godot
shandalar_find_timeout

# THE ENGINE'S LOG WHERE THE CALLER SAYS: SHANDALAR_LOG_FILE, when set, is
# Godot's `--log-file` (DeckLab/deck_lab.sh's block and its reason).
log_file=()
if [ -n "${SHANDALAR_LOG_FILE:-}" ]; then
	log_file=(--log-file "$SHANDALAR_LOG_FILE")
fi

# THE IMPORT WARM-UP, ONLY WHEN IT IS NEEDED (DeckLab/lab_query.sh's block):
# `class_name` is looked up in the global script-class cache.
CACHE=.godot/global_script_class_cache.cfg
if [ ! -f "$CACHE" ] \
	|| [ -n "$(find . -name '*.gd' -newer "$CACHE" -not -path './.godot/*' -print -quit 2>/dev/null)" ]; then
	"$SHANDALAR_TIMEOUT" -k 5 600 "$GODOT" --headless ${log_file[@]+"${log_file[@]}"} --import . >/dev/null 2>&1 </dev/null || true
fi

# `--no-header` keeps Godot's own version line out of stdout: the report
# and nothing else.
exec "$GODOT" --headless --no-header ${log_file[@]+"${log_file[@]}"} --path . \
	--script res://tools/mpn_check.gd -- "$@"
