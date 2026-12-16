extends GutTest
## THE DECK LAB'S COMMAND LINE, campaign 2026-12-16 (flab): what the
## robustness, smoothness and optimization passes changed beside the
## sources a run plays (tests/tools/test_lab_sources_2026_12_16.gd).
##  - a run too big for the machine's memory is refused before anything is
##    built (`--games 99999999999`, one 9 too many, took the memory);
##  - an unwritable Elo ledger is refused before the games, not found
##    after the last one;
##  - `--help` names `-V`/`--version` and the family's environment;
##  - the plan's clock guess is the rate measured now, and counts the
##    processes and their start;
##  - the default process count fits the memory the machine has free;
##  - the setup screen is loaded by path, only for a `random` run.

var _made: Array[String] = []


func after_each() -> void:
	for path in _made:
		var absolute := ProjectSettings.globalize_path(path)
		if DirAccess.dir_exists_absolute(absolute):
			_remove_tree(absolute)
	_made.clear()


static func _remove_tree(absolute: String) -> void:
	var dir := DirAccess.open(absolute)
	if dir == null:
		return
	dir.include_hidden = true
	for sub in dir.get_directories():
		_remove_tree(absolute.path_join(sub))
	for file_name in dir.get_files():
		dir.remove(file_name)
	DirAccess.remove_absolute(absolute)


func _lab():
	return autofree(load("res://DeckLab/simulate.gd").new())


func _scratch(kind: String) -> String:
	var path := "user://c1216_flab_%s_%d_%d" % [kind, Time.get_ticks_usec(), _made.size()]
	_made.append(path)
	return path


const DUEL := ["--deck-a", "big_green.deck", "--deck-b", "white_knights.deck"]
const QUIET := ["--procs", "1", "--jobs", "1", "--quiet", "--no-elo", "--no-svg"]


# ----------------------------------------------------------- robustness --

func test_a_run_too_big_for_the_memory_is_refused_before_anything_is_built() -> void:
	# `--games 99999999999`, one 9 too many: the work list alone would be
	# some 200 TB. Refused at once, a plan included, exit 2 on --games.
	var lab = _lab()
	var code: int = lab._main(PackedStringArray(DUEL + QUIET + ["--games", "99999999999", "--dry-run"]))
	assert_eq(code, 2, "refused, not planned")
	assert_eq(String(lab.last_error.get("flag", "")), "--games", str(lab.last_error))
	assert_true(String(lab.last_error.get("message", "")).contains("smaller runs"), str(lab.last_error))
	assert_true(lab.last_plan.is_empty(), "no plan")
	# The arithmetic: half of what is free, a sweep counted arm by arm.
	assert_eq(lab.memory_refusal(1000.0, 8_000_000_000), "", "a thousand games fit anywhere")
	assert_eq(lab.memory_refusal(1.0e9, -1), "", "a machine that cannot say is not refused")
	assert_ne(lab.memory_refusal(4.0e6, 8_000_000_000), "", "8.4 GB of bookkeeping in 8 GB free")
	assert_eq(lab.memory_refusal(1.9e6, 8_000_000_000), "", "4 GB in 8 GB free: half, it fits")
	assert_eq(lab.games_held({"games": 10}, 3), 30.0)
	assert_eq(lab.games_held({"games": 10, "sweep": {"values": PackedStringArray(["on"])}}, 3), 80.0,
		"two arms on three pairs and the control")


func test_an_unwritable_ledger_is_refused_before_the_games() -> void:
	var lab = _lab()
	var out := _scratch("ledger")
	var started := Time.get_ticks_msec()
	var code: int = lab._main(PackedStringArray(DUEL + ["--procs", "1", "--jobs", "1", "--quiet",
		"--no-svg", "--games", "1", "--elo-file", "/proc/ratings.txt", "--out", out]))
	assert_eq(code, 1)
	assert_eq(String(lab.last_error.get("flag", "")), "--elo-file", str(lab.last_error))
	assert_eq(lab._games_done, 0, "no game was played")
	assert_false(FileAccess.file_exists(out.path_join("run.json")), "and no run was started")
	assert_lt(Time.get_ticks_msec() - started, 5000, "at once")


# ------------------------------------------------------------ smoothness --

func test_the_help_names_the_version_switch_and_the_family_s_environment() -> void:
	var help: String = _lab().HELP
	assert_true(help.contains("-V, --version"), "the switch deck_lab.sh answers")
	assert_true(help.contains("SHANDALAR_NO_BANNER"), "the family's banner switch")
	assert_true(help.contains("SHANDALAR_LOG_FILE"), "where the engine's log goes")


func test_the_plan_guesses_the_clock_at_the_rate_measured_now() -> void:
	var lab = _lab()
	assert_eq(lab._main(PackedStringArray(DUEL + ["--games", "300", "--procs", "1",
		"--dry-run", "--no-elo"])), 0, str(lab.last_error))
	var guess: Dictionary = lab.last_plan.get("estimate", {})
	assert_eq(int(guess.get("seconds", 0)), 105, "4.5 s to start (smoothness campaign 2026-12-16), 300 games at 3 a second: " + str(guess))
	lab = _lab()
	assert_eq(lab._main(PackedStringArray(DUEL + ["--games", "300", "--procs", "3",
		"--dry-run", "--no-elo"])), 0, str(lab.last_error))
	guess = lab.last_plan.get("estimate", {})
	assert_eq(int(guess.get("seconds", 0)), 38, "three processes: a third of the games' time: " + str(guess))


# ---------------------------------------------------------- optimization --

func test_the_default_process_count_fits_the_free_memory() -> void:
	var lab = _lab()
	var auto := int(lab.AUTO_PROCS)
	var each := int(lab.BYTES_PER_PROCESS)
	assert_eq(lab.auto_procs(22, -1), auto, "no word on memory: the cores and the ceiling")
	assert_eq(lab.auto_procs(2, -1), 2, "never past the cores")
	assert_eq(lab.auto_procs(22, each * 2 * auto * 4), auto, "plenty free: the ceiling")
	assert_eq(lab.auto_procs(22, each * 2 * 3), 3, "half of what is free holds three")
	assert_eq(lab.auto_procs(22, each), 1, "never fewer than one")
	assert_eq(lab._process_count({"procs": 12}, 10000), 12, "an explicit --procs is taken at its word")
	# What the machine has free is the kernel's MemAvailable where there is
	# one: Godot's own `available` is the free pages alone on Linux.
	var free: int = lab.free_memory()
	assert_gt(free, 0, "the machine says")
	if FileAccess.file_exists("/proc/meminfo"):
		assert_gte(free, int(OS.get_memory_info().get("free", 0)),
			"MemAvailable counts the page cache the kernel gives back, so it is at least the free pages")


func test_the_setup_screen_is_named_by_path_and_its_label_is_its_own() -> void:
	var lab = _lab()
	assert_eq(String(lab.RANDOM_LABEL), String(SetupScreen.RANDOM_DECK),
		"the report's label is the setup screen's own row")
	assert_true(lab.setup_screen().has_method("random_deck_path"), "the pick is still the screen's")
	var source := FileAccess.get_file_as_string("res://DeckLab/simulate.gd")
	var code := PackedStringArray()
	for line in source.split("\n"):
		if not line.strip_edges().begins_with("#"):
			code.append(line)
	assert_false("\n".join(code).contains("SetupScreen"),
		"no line of the Lab's code names the screen's class (it compiled the screen into every run)")


func test_a_resume_takes_procs_and_jobs_beside_it_and_keeps_its_line() -> void:
	# Where a run plays is not which games it plays: a run interrupted on
	# one machine may be finished on a smaller one, or through a wrapper
	# that always passes them.
	var nowhere := _scratch("nowhere")
	var lab = _lab()
	assert_eq(lab._main(PackedStringArray(["--resume", nowhere, "--procs", "2", "--jobs", "1"])), 2)
	assert_eq(String(lab.last_error.get("kind", "")), "resume",
		"refused for the folder, not for the switches: " + str(lab.last_error))
	lab = _lab()
	assert_eq(lab._main(PackedStringArray(["--resume", nowhere, "--games", "3"])), 2)
	assert_eq(String(lab.last_error.get("kind", "")), "option", "a switch that picks games still is refused")
	# A real one: finished, dressed as interrupted, resumed with --jobs 1.
	var out := _scratch("resume_jobs")
	lab = _lab()
	assert_eq(lab._main(PackedStringArray(DUEL + QUIET + ["--games", "2", "--seed", "4", "--out", out])), 0,
		str(lab.last_error))
	var run: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(out.path_join("run.json")))
	var typed: Array = run.argv
	run["exit"] = null
	var f := FileAccess.open(out.path_join("run.json"), FileAccess.WRITE)
	f.store_string(JSON.stringify(run))
	f.close()
	lab = _lab()
	assert_eq(lab._main(PackedStringArray(["--resume", out, "--procs", "1", "--jobs", "2"])), 0, str(lab.last_error))
	var after: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(out.path_join("run.json")))
	assert_eq(Array(after.argv), typed, "the run's own line, without what was typed beside --resume")
	assert_eq(int(after.exit), 0)
