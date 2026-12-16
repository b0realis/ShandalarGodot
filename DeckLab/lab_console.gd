class_name LabConsole
extends RefCounted
## THE DECK LAB'S TERMINAL SIDE — the banner, the progress bar, colour,
## and the "did you mean" suggestions behind its error messages. Pure
## static string building, unit-tested in tests/tools/test_deck_lab.gd.
##
## WHY THE DECORATION LIVES ON stderr, AND ONLY ON A TERMINAL
## ----------------------------------------------------------
## The Deck Lab is a MEASURING INSTRUMENT before it is a nice experience:
## `results.json` and `matchups.csv` are read by other tooling, and stdout
## carries the same report text that lands in `report.txt`. So stdout is
## the instrument's channel and stderr is the human's — the banner, the
## progress bar and every hint go to stderr, and only when stderr is a
## TERMINAL.
##
## GDScript cannot ask whether a stream is a tty, so `DeckLab/deck_lab.sh`
## asks (`[ -t 2 ]`) and passes the answer in [constant TTY_ENV], with the
## terminal's width in [constant WIDTH_ENV]. The consequence is the one
## that matters: `deck_lab.sh ... > run.log` keeps the banner on the
## terminal and the log clean, and `deck_lab.sh ... > run.log 2>&1` (what
## a script or an agent writes) gets no decoration at all without anyone
## having to remember a flag.
##
## Colour follows the same switch, plus the `NO_COLOR` convention
## (https://no-color.org) and `--quiet` / `--no-banner` /
## [constant NO_BANNER_ENV] for anyone who runs a hundred sweeps a day and
## has stopped enjoying the artwork. Since 2026-09-11 every command-line
## tool in this repository draws a banner of this shape — the Python side
## is `tools/tool_banner.py`, the shell side `tools/banner.sh` — and they
## share one opt-out, `SHANDALAR_NO_BANNER`, which `DeckLab/deck_lab.sh`
## maps onto [constant NO_BANNER_ENV] so a single export covers the Lab
## as well.

## Set to "1" by deck_lab.sh when stderr is a terminal.
const TTY_ENV := "DECK_LAB_TTY"
## The terminal's width in columns, when there is a terminal.
const WIDTH_ENV := "DECK_LAB_COLUMNS"
## Export this to 1 to never see the banner again (the flag is --no-banner).
const NO_BANNER_ENV := "DECK_LAB_NO_BANNER"
const DEFAULT_WIDTH := 80
## The width the "eta 1m 04s" field is padded to, so the bar beside it
## keeps one length for the whole run.
const ETA_WIDTH := 11

# ANSI SGR codes. Only the basic sixteen: every terminal that has colour
# at all has these, and everything degrades to plain text when `colour`
# is false rather than needing a second code path.
## The escape character itself, so that no other file has to spell it
## (and so a test can look for one without carrying a control character
## in its own source).
const ESC := "\u001b"
const RESET := "\u001b[0m"
const BOLD := "\u001b[1m"
const DIM := "\u001b[2m"
const AMBER := "\u001b[33m"
const GREEN := "\u001b[32m"
const RED := "\u001b[31m"
const CYAN := "\u001b[36m"
## Move the cursor up one line and clear it — how the progress line
## rewrites itself in place. `printerr` always ends its line, so there is
## no other way to stay on one row.
const LINE_UP := "\u001b[1A\u001b[2K"

## The five colours of Magic, in WUBRG order, for the banner's signature
## line. Black is grey because black on black is nothing.
const MANA := [
	["W", "\u001b[97m"], ["U", "\u001b[94m"], ["B", "\u001b[90m"],
	["R", "\u001b[91m"], ["G", "\u001b[92m"],
]

## Three lines and no more. The Lab is a tool somebody runs a hundred
## times in an afternoon, and a banner that has to be scrolled past is a
## banner that gets switched off.
## EVERY GLYPH KEEPS ITS OWN WIDTH. The first cut squeezed them together
## to save two columns, and the letters lost their edges for it: D ran
## straight into E, and L's closing stem became A's slash, so the word
## read `DECK LAB` only if you already knew it did (2026-09-05). Six
## columns for D/C/K/L, five for E/B, seven for A — the widths the font
## they come from actually uses.
## THREE LINES, DOWN FROM FOUR (2026-09-05). The block letters were
## correct but they were also a third of a short terminal, and the whole
## argument for a banner is that it costs nothing to leave on. This is the
## same word in a half-height face: box-drawing rather than pipes and
## underscores, 23 columns instead of 43, and it still reads as DECK LAB
## at a glance. The mana letters move onto the last line, so the banner is
## exactly as tall as its caption and not a row taller.
const WORDMARK := [
	"┌┬┐┌─┐┌─┐┬┌─  ┬  ┌─┐┌┐ ",
	" ││├┤ │  ├┴┐  │  ├─┤├┴┐",
	"─┴┘└─┘└─┘┴ ┴  ┴─┘┴ ┴└─┘",
]

## The caption beside the wordmark, one entry per wordmark line ("" for
## the rows that stay bare). The last one is filled in with the mana
## letters and the version, which are the only coloured things here.
## SHORT ENOUGH FOR EIGHTY COLUMNS, which is a hard limit and not a
## preference: the two-space indent plus the wordmark's 23 columns plus
## the three-space gap leaves 50 for the caption. (This paragraph still
## said 43 and 32 on 2026-09-11 — the numbers from the four-row face the
## half-height one replaced on 2026-09-05, kept while the conclusion they
## supported stayed true. tests/tools/test_deck_lab.gd measures the real
## lines, which is why it never mattered.)
const CAPTION := [
	"Shandalar 1997 · AI vs AI",
	"headless deck measurement",
	"",
]


## THE PROJECT'S VERSION, from the one place that holds it:
## `project.godot`'s `config/version`, which ProjectSettings hands over
## without anyone parsing a file. The banner signs itself with this, and
## every other tool in the family reads the same line off disk
## (tools/tool_banner.py, tools/banner.sh) — there is no second copy of
## the number anywhere. A project without the setting says so rather than
## guessing, which is what the Python and shell sides do too.
static func version() -> String:
	var found := str(ProjectSettings.get_setting("application/config/version", ""))
	return found if found != "" else "version unknown"


## The checkout's commit for `run.json` (2026-09-27), read from
## `.git/HEAD` as a file — no `git` process is started — or "" outside
## a checkout: a release carries no `.git`. Every read checks the file is
## there first; `get_file_as_string` on a path that is not is an engine
## error.
##
## A LINKED WORKTREE IS FOLLOWED (2026-12-15). There `.git` is a FILE
## holding `gitdir: <the worktree's own folder under the main checkout's
## .git/worktrees/>`. HEAD is in that folder; a branch and `packed-refs`
## are in the main `.git`, which the folder's `commondir` file names
## (relative to the folder). Until this, a run from a worktree wrote
## `"git": ""`. [param root] is the checkout to read, for the tests.
static func git_sha(root := "res://") -> String:
	var git := root.path_join(".git")
	var common := git
	if FileAccess.file_exists(git):
		var pointer := _text_of(git)
		if not pointer.begins_with("gitdir:"):
			return ""
		git = pointer.trim_prefix("gitdir:").strip_edges()
		if git.is_relative_path():
			git = root.path_join(git).simplify_path()
		common = git
		var shared := _text_of(git.path_join("commondir"))
		if shared != "":
			common = shared if shared.is_absolute_path() else git.path_join(shared).simplify_path()
	var head := _text_of(git.path_join("HEAD"))
	if head == "":
		return ""
	if not head.begins_with("ref: "):
		return head
	var ref := head.trim_prefix("ref: ").strip_edges()
	for folder in [git, common]:
		var direct := _text_of(String(folder).path_join(ref))
		if direct != "":
			return direct
	for line in _text_of(common.path_join("packed-refs")).split("\n"):
		if line.ends_with(" " + ref):
			return line.get_slice(" ", 0)
	return ""


static func _text_of(path: String) -> String:
	if not FileAccess.file_exists(path):
		return ""
	return FileAccess.get_file_as_string(path).strip_edges()


## Whether stderr is a terminal, as deck_lab.sh found it. False when the
## Lab is run through Godot directly, which is the honest answer: that
## caller has no terminal we know of.
static func is_terminal() -> bool:
	return OS.get_environment(TTY_ENV) == "1"


## Colour is a terminal thing, and `NO_COLOR` (any value) turns it off —
## the convention every modern CLI honours.
static func use_colour() -> bool:
	return is_terminal() and OS.get_environment("NO_COLOR") == ""


## The terminal's width, clamped to something a progress line can live
## in. Too narrow and the line wraps, which breaks the redraw (the cursor
## can only go up one ROW, and a wrapped line is two).
static func width() -> int:
	var columns := OS.get_environment(WIDTH_ENV).to_int()
	if columns <= 0:
		columns = DEFAULT_WIDTH
	return clampi(columns, 40, 120)


## [param text] wrapped in an SGR code, or untouched when [param colour]
## is false. EVERY colour in this file goes through here, so "degrades to
## plain text" is one line of code rather than a discipline.
static func paint(text: String, code: String, colour: bool) -> String:
	if not colour or code == "":
		return text
	return code + text + RESET


## The banner, as lines. Three rows of wordmark with the caption beside
## it; the mana letters and the version sign the last row.
static func banner_lines(colour: bool) -> PackedStringArray:
	var mana := PackedStringArray()
	for pair in MANA:
		mana.append(paint(String(pair[0]), String(pair[1]), colour))
	var lines := PackedStringArray()
	for i in WORDMARK.size():
		var caption: String = CAPTION[i]
		if i == WORDMARK.size() - 1:
			# THE SIGNATURE LINE: the five pips, then the version. Every
			# tool in this family signs itself the same way (2026-09-11),
			# so a report, a log or a screenshot says which build drew it
			# without anyone having to ask.
			caption = " ".join(mana) + "   " + paint(version(), DIM, colour)
		var line := "  " + paint(WORDMARK[i], AMBER + BOLD, colour)
		if caption != "":
			line += "   " + (caption if i == WORDMARK.size() - 1
				else paint(caption, DIM, colour))
		lines.append(line)
	return lines


static func banner(colour: bool) -> String:
	return "\n".join(banner_lines(colour))


## "1m 04s" / "2h 11m" / "8.4s" — a duration a human reads at a glance.
## Anything under a minute keeps a decimal, because the difference
## between 0.4 s and 9 s per game is the difference between a coffee and
## an afternoon.
static func duration(seconds: float) -> String:
	if seconds < 60.0:
		return "%.1fs" % seconds
	var whole := int(round(seconds))
	if whole < 3600:
		return "%dm %02ds" % [whole / 60, whole % 60]
	return "%dh %02dm" % [whole / 3600, (whole % 3600) / 60]


## 10000 -> "10,000". Six-figure game counts are this tool's daily work
## and an unseparated one is unreadable.
static func commas(value: int) -> String:
	var digits := str(absi(value))
	var out := ""
	while digits.length() > 3:
		out = "," + digits.substr(digits.length() - 3) + out
		digits = digits.substr(0, digits.length() - 3)
	out = digits + out
	return ("-" + out) if value < 0 else out


## The progress line, sized to fit [param columns] EXACTLY once (see
## [constant LINE_UP]: a wrapped line cannot be redrawn). Plain text; the
## caller paints it.
##
## Reports what a waiting human actually wants: how far along, how fast,
## and how much longer.
##
## THE RATE IS THE CALLER'S TO MEASURE (2026-09-11). Left to itself this
## line quotes the overall average, `done / elapsed`, and extrapolates the
## ETA from it — which is what it did until a proper estimate existed, and
## is still what a caller with nothing better gets. [param per_second]
## hands it a measured rate instead ([LabEta]: the last thirty seconds of
## completions, with the engine boot that finished no games left out), and
## the ETA follows whichever rate is in front of it. So the two fields
## never disagree: the eta printed here is always the games left divided
## by the rate printed beside it, and a reader can check it by eye.
static func progress_line(done: int, total: int, elapsed: float,
		unit: String, columns: int, per_second := -1.0) -> String:
	var fraction := 0.0 if total <= 0 else clampf(float(done) / total, 0.0, 1.0)
	var rate := per_second if per_second >= 0.0 \
		else (0.0 if elapsed <= 0.0 else done / elapsed)
	# EVERY FIELD IS A FIXED WIDTH, so the bar does not change length as
	# the numbers grow and the eta shortens. A bar that breathes in and
	# out while it is redrawn four times a second is unreadable, and it
	# was the first thing wrong with this line.
	var total_text := commas(total)
	var tail := "%s/%s %s" % [commas(done).lpad(total_text.length()),
		total_text, unit]
	var when := ""
	if rate > 0.0:
		when = duration(elapsed) if done >= total \
			else "eta " + duration((total - done) / rate)
	tail += "  %s/s  %s" % [("%.1f" % rate if rate > 0.0 else "--").lpad(5),
		when.rpad(ETA_WIDTH)]
	var head := "  %3d%%  " % int(round(fraction * 100.0))
	# What is left over is the bar. A very narrow terminal gets no bar
	# rather than a broken one.
	var bar_width := columns - head.length() - tail.length() - 3
	if bar_width < 8:
		return (head + tail).substr(0, columns)
	var filled := int(round(fraction * bar_width))
	return "%s[%s%s] %s" % [head, "=".repeat(filled),
		" ".repeat(bar_width - filled), tail]


## The names in [param candidates] most like [param word], best first —
## the "did you mean" behind a bad deck path or a mistyped flag.
## [method String.similarity] is a bigram score, so it forgives a missing
## extension, a swapped pair of letters and a wrong separator, which is
## what people actually type.
## [param spread] keeps the list HONEST: only candidates within that much
## of the best score survive, so a confident match is not diluted by a
## runner-up nobody meant (`--gamez` is 0.83 against `--games` and 0.50
## against `--names`; offering both makes the good answer look like a
## guess). A tie — `--deck_a` scores 0.71 against both `--deck-a` and
## `--deck-b` — still shows both, which is the case where two suggestions
## are the honest answer.
static func closest(word: String, candidates: PackedStringArray,
		limit := 3, floor := 0.45, spread := 1.0) -> PackedStringArray:
	var scored: Array = []
	var needle := word.to_lower()
	for candidate in candidates:
		var score := needle.similarity(String(candidate).to_lower())
		if score >= floor:
			scored.append([score, String(candidate)])
	# Best score first; ties by name, so a suggestion list is stable
	# whatever order the filesystem handed the candidates over in.
	scored.sort_custom(func(a: Array, b: Array) -> bool:
		if a[0] == b[0]:
			return a[1] < b[1]
		return a[0] > b[0])
	var out := PackedStringArray()
	var best := 0.0 if scored.is_empty() else float(scored[0][0])
	for row in scored:
		if out.size() >= limit or best - float(row[0]) > spread:
			break
		out.append(String(row[1]))
	return out


# ------------------------------------------------- the refusal as data --

## THE REFUSAL AS DATA (2026-09-27). A run that stops before it plays — a
## mistyped flag, a deck that is not there, a pack this build lacks, an
## output folder it cannot write — says why on stderr in prose, as it
## always has, and prints ONE line of JSON on stdout:
##
##   {"error":{"tool":"deck_lab","exit":2,"kind":"option",
##             "message":"unknown option '--gmes' — did you mean --games?",
##             "flag":"--gmes","suggestions":["--games"]}}
##
## stdout is still the instrument: there is no report on a refusal, so
## the line is the whole of what the run says, and a program driving the
## tool reads the exit code and this line instead of the prose. `kind`
## is the thing to branch on — `option` (the command line), `deck` (a
## deck file: not found, unreadable, or refused by a format or a
## proxy), `packs`, `pool` (a field or matrix with nothing in it),
## `sweep`, `out` (the output folder), `list`, `keep`, `vary`, `sets`
## (the AutoDeck CLI's own). `flag` is the switch the message names
## when it names one; `suggestions` the "did you mean"; the rest of
## [param detail] is carried as given (`path`, `tried`, `problems`).
static func error_line(tool: String, exit: int, message: String,
		detail: Dictionary = {}) -> String:
	return JSON.stringify({"error": error_record(tool, exit, message, detail)})


## The record behind [method error_line], for the tool to keep — a test
## reads it back where a shell would read the line.
static func error_record(tool: String, exit: int, message: String,
		detail: Dictionary = {}) -> Dictionary:
	var out := {"tool": tool, "exit": exit,
		"kind": String(detail.get("kind", "option")), "message": message}
	var flag := String(detail.get("flag", flag_named(message)))
	if flag != "":
		out["flag"] = flag
	for key in detail:
		if key != "kind" and key != "flag":
			out[key] = detail[key]
	return out


## The first switch a refusal names — `--top` in "--top only means
## something in tournament mode", `--gmes` in "unknown option '--gmes'
## — did you mean --games?" (the one that was typed, not the one that
## was meant; the suggestions carry that). "" when the message names
## none ("unknown profile 'x'"). A path segment that begins with a hyphen
## (`/tmp/-scratch/x.deck cannot be played`) is a path, not a flag.
static func flag_named(message: String) -> String:
	var found := RegEx.create_from_string("(?:^|[^A-Za-z0-9/-])(--?[a-z][a-z0-9-]*)").search(message)
	return "" if found == null else found.get_string(1)


## THE PLAN AS DATA (`--dry-run`): what the run would do, as one JSON
## document on stdout, and no game played and no folder made. The keys a
## driving program wants before it spends five hours — the mode, the
## decks by name and file, how many matchups and games, the seed, the
## threads and processes, the packs and pilots, where the files would go
## — and an estimate of the clock, labelled as the guess it is.
static func plan_line(plan: Dictionary) -> String:
	var out := {"dry_run": true}
	for key in plan:
		out[key] = plan[key]
	return JSON.stringify(out, "  ")


## A nominal full-duel rate for ONE process at the default four threads
## on a desk-class machine. THE RUN MEASURES ITS OWN over a 30-second window
## (see `LabEta`); this one is for the plan, before anything has been
## measured, and the plan says so beside the number. MEASURED AGAIN
## (campaign 2026-12-16, 387fcfce, the shipped decks, wizard against
## wizard): about 3 games/s a process, where 20 was written in 2026-09 —
## the computer thinks harder now, and a plan promised a seventh of the
## time a run took.
const NOMINAL_GAMES_PER_SECOND := 3.0
## What a process spends before its first game: the engine and the AI
## compiled, the card pool built (about 6 s, measured the same day; 4.4 s
## once the smoothness campaign of the same day cut the duel screen, the
## Help and the adventure out of every start).
const NOMINAL_START_SECONDS := 4.5


## The plan's guess for [param games] games over [param procs] processes
## (the fan-out's, 1 in-process): a start each process pays at once, then
## the games at the nominal rate times the processes.
static func estimate(games: int, procs := 1) -> Dictionary:
	var rate := NOMINAL_GAMES_PER_SECOND * maxi(1, procs)
	return {"games_per_second": snappedf(rate, 0.1),
		"seconds": int(ceil(NOMINAL_START_SECONDS + float(games) / rate)),
		"note": "at a nominal rate; the run measures its own"}
