extends GutTest
## THE GAMES THAT HIT ENGINE ERRORS (campaign 2026-12-20, the owner on "The
## Deck Lab bundle has no filter for games that hit engine errors during the
## run itself": "yes we should have this!"). `--record errors` keeps the log
## of every game whose play raised an engine error (a SCRIPT ERROR, a
## push_error, a failed assertion — what the bundle's ErrorWatch counts) ON
## WHICHEVER WORKER THREAD PLAYED IT; results.json and the report name them;
## `--bundle` with it bundles them and the bundle's second play says whether
## the error came back.
##
## Godot's Logger is process-wide and is called on the thread that raised the
## error. In this process an error the engine PRINTS fails the suite
## (run_tests.sh reads every `ERROR:` line), and with
## `Engine.print_error_messages` off no Logger hears it at all (measured on
## Godot 4.7.2). So a game here "raises" its error by calling the run's
## Logger exactly as Godot does — `_log_error`, on the thread playing the
## game — from the Lab's test hook (`game_hook`, called on that thread once
## the game is dealt). tests/tools/test_c1220_flab_errors_child.gd plays real
## push_error / assert failures in a child process, whose printed errors are
## its own output.

const LabBundle := preload("res://DeckLab/lab_bundle.gd")

const DUEL := ["--deck-a", "big_green.deck", "--deck-b", "white_knights.deck"]
const QUIET := ["--procs", "1", "--quiet", "--no-elo", "--no-svg"]

var _made: Array[String] = []


func after_each() -> void:
	for path in _made:
		_remove_tree(ProjectSettings.globalize_path(path))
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
	var path := "user://c1220_flab_%s_%d_%d" % [kind, Time.get_ticks_usec(), _made.size()]
	_made.append(path)
	return path


func _json(path: String) -> Dictionary:
	assert_true(FileAccess.file_exists(path), "expected " + path)
	if not FileAccess.file_exists(path):
		return {}
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(path))
	assert_true(parsed is Dictionary, "a JSON object in " + path)
	return parsed if parsed is Dictionary else {}


func _logs_in(out: String, ending := ".log") -> PackedStringArray:
	var names := PackedStringArray()
	var dir := DirAccess.open(out.path_join("records"))
	if dir == null:
		return names
	for file_name in dir.get_files():
		if file_name.ends_with(ending):
			names.append(file_name)
	names.sort()
	return names


## The header of a game log as `{key: value}`.
func _header(path: String) -> Dictionary:
	return LabBundle.log_parts(FileAccess.get_file_as_string(path)).header


## What Godot does when the engine reports an error on this thread: call
## each Logger's `_log_error`, here the run's.
static func _raise(errors: Logger, text: String) -> void:
	var none: Array[ScriptBacktrace] = []
	errors._log_error("_c1220_hook", "res://tests/tools/test_c1220_flab_errors.gd", 1, "",
		text, false, Logger.ERROR_TYPE_ERROR, none)


## A hook for [param lab]: game seed S raises `errors_of.call(S)` errors, each
## naming its seed, with a pause between them so the pool's threads overlap.
## [param seen] gets, per seed, the thread that played the game and whether
## the run had its error watch on.
static func _hook(lab: Object, errors_of: Callable, seen: Dictionary, lock: Mutex) -> Callable:
	return func(_game: MtgGame, context: Dictionary) -> void:
		var seed := int(context.get("seed", 0))
		var duel := int(context.get("duel", 0))
		var errors: Logger = lab.get("_game_errors")
		lock.lock()
		seen["%d/%d" % [seed, duel]] = {"thread": OS.get_thread_caller_id(), "watched": errors != null}
		lock.unlock()
		var count: int = errors_of.call(seed, duel)
		for i in count:
			if errors != null:
				_raise(errors, "c1220 flab: seed %d error %d" % [seed, i + 1])
			OS.delay_msec(3)


# ---------------------------------------------------------- the switch --

func test_errors_is_a_filter_the_parser_help_and_hint_know() -> void:
	var lab = _lab()
	assert_true(lab.RECORD_FILTERS.has("errors"))
	assert_eq(Array(lab.RECORD_FILTERS).slice(0, 3), ["losses", "stalls", "all"], "the old three keep their places")
	var opts: Dictionary = lab._parse_args(PackedStringArray(DUEL + ["--record", "errors"]))
	assert_eq(String(opts.get("record", "")), "errors")
	assert_true(String(lab.FLAG_HINTS["--record"]).contains("errors"), String(lab.FLAG_HINTS["--record"]))
	var help := String(lab.HELP)
	assert_true(help.contains("`errors` for every"), "the help's --record paragraph names it")
	for outcome in ["a_won", "a_lost", "drawn", "stalled"]:
		assert_true(lab.record_admits("errors", outcome, 1), "a game with an error, " + outcome)
		assert_false(lab.record_admits("errors", outcome, 0), "a clean game, " + outcome)
		assert_eq(lab.record_admits("all", outcome), true, "the old filters as they were")
	assert_true(lab.record_admits("losses", "a_lost", 0))
	assert_false(lab.record_admits("losses", "a_won", 3), "an error does not make a win a loss")


# ------------------------------------------------------------- the run --

func test_a_game_that_raises_an_engine_error_is_recorded_and_a_clean_one_is_not() -> void:
	var lab = _lab()
	var out := _scratch("run")
	var seen := {}
	var lock := Mutex.new()
	# Seeds 101 and 104 raise one error each, the other four none.
	lab.game_hook = _hook(lab, func(seed: int, _duel: int) -> int: return 1 if seed % 3 == 2 else 0, seen, lock)
	var code: int = lab._main(PackedStringArray(DUEL + QUIET + ["--jobs", "4", "--games", "6", "--seed", "100",
		"--record", "errors", "--out", out]))
	assert_eq(code, 0, str(lab.last_error))
	assert_eq(seen.size(), 6, "the hook saw every game: " + str(seen))
	for key in seen:
		assert_true(bool(seen[key].watched), "the run watched for errors: " + String(key))
	var logs := _logs_in(out)
	assert_eq(logs.size(), 2, "the two games with an error, no clean one: " + str(logs))
	for i in logs.size():
		assert_true(logs[i].begins_with("pair0_seed%d_" % [101, 104][i]), logs[i])
		var header := _header(out.path_join("records").path_join(logs[i]))
		assert_eq(String(header.get("errors", "")), "1", str(header))
		assert_string_contains(String(header.get("first_error", "")), "c1220 flab: seed %d error 1" % [101, 104][i])
		assert_true(logs[i].ends_with("_%s.log" % String(header.get("outcome", "?"))), "named by its outcome as ever")
	var results := _json(out.path_join("results.json"))
	var records: Dictionary = results.get("records", {})
	assert_eq(String(records.get("filter", "")), "errors")
	assert_eq(int(records.get("written", -1)), 2)
	var errors: Dictionary = records.get("errors", {})
	assert_eq(int(errors.get("games", -1)), 2, "results.json counts the games with errors: " + str(errors))
	var which: Array = errors.get("which", [])
	assert_eq(which.size(), 2)
	if which.size() == 2:
		assert_eq([int(which[0].seed), int(which[1].seed)], [101, 104], "in the run's order")
		assert_eq(int(which[0].pair), 0)
		assert_eq(int(which[0].count), 1)
		assert_eq(String(which[0].deck_a), "Big Green")
		assert_eq(String(which[0].deck_b), "White Knights")
		assert_string_contains(String((which[0].first as Array)[0]), "c1220 flab: seed 101 error 1")
		assert_false(which[0].has("arm"), "no arm outside a sweep")
	var report := FileAccess.get_file_as_string(out.path_join("report.txt"))
	assert_string_contains(report, "engine errors (--record errors): 2 of 6 games raised one")
	assert_string_contains(report, "pair 0, seed 101 (Big Green vs White Knights): 1 error")
	assert_string_contains(report, "pair 0, seed 104 (Big Green vs White Knights): 1 error")
	assert_false(report.contains("seed 102 ("), "a clean game is not named")


func test_a_run_without_errors_says_so_and_records_nothing() -> void:
	var lab = _lab()
	var out := _scratch("clean")
	var code: int = lab._main(PackedStringArray(DUEL + QUIET + ["--jobs", "2", "--games", "2", "--seed", "5",
		"--record", "errors", "--out", out]))
	assert_eq(code, 0, str(lab.last_error))
	assert_eq(_logs_in(out).size(), 0, "no error, no log")
	var records: Dictionary = _json(out.path_join("results.json")).get("records", {})
	assert_eq(int(records.get("written", -1)), 0)
	assert_eq(int(records.get("errors", {}).get("games", -1)), 0)
	assert_eq(Array(records.get("errors", {}).get("which", [1])), [])
	var report := FileAccess.get_file_as_string(out.path_join("report.txt"))
	assert_string_contains(report, "engine errors (--record errors): none of the 2 games raised one.")
	assert_null(lab.get("_game_errors"), "the run's Logger is gone once the games are played")


func test_threads_attribute_each_error_to_the_game_that_raised_it() -> void:
	var lab = _lab()
	var out := _scratch("threads")
	var seen := {}
	var lock := Mutex.new()
	# Seed S raises S % 4 errors: 0, 1, 2 or 3, each naming S.
	lab.game_hook = _hook(lab, func(seed: int, _duel: int) -> int: return seed % 4, seen, lock)
	var code: int = lab._main(PackedStringArray(DUEL + QUIET + ["--jobs", "4", "--games", "16", "--seed", "200",
		"--record", "errors", "--record-max", "0", "--out", out]))
	assert_eq(code, 0, str(lab.last_error))
	var threads := {}
	for key in seen:
		threads[int(seen[key].thread)] = true
	assert_gt(threads.size(), 1, "more than one thread played: " + str(threads.keys()))
	var which: Array = _json(out.path_join("results.json")).get("records", {}).get("errors", {}).get("which", [])
	var expected: Array = []
	for seed in range(200, 216):
		if seed % 4 > 0:
			expected.append(seed)
	assert_eq(which.map(func(game: Dictionary) -> int: return int(game.seed)), expected)
	for game in which:
		var seed := int(game.seed)
		assert_eq(int(game.count), seed % 4, "seed %d: its own errors, no other game's" % seed)
		assert_eq((game.first as Array).size(), seed % 4)
		for line in game.first:
			assert_string_contains(String(line), "c1220 flab: seed %d error" % seed)
	assert_eq(_logs_in(out).size(), expected.size())
	for log_name in _logs_in(out):
		var header := _header(out.path_join("records").path_join(log_name))
		var seed := int(String(header.get("seed", "0")))
		assert_eq(int(String(header.get("errors", "0"))), seed % 4, log_name)


func test_other_filters_and_outputs_are_what_they_were() -> void:
	# The same erring hook under `--record all`: no error watch, no new header
	# line, no new key — the old filters write what they always wrote.
	var lab = _lab()
	var out := _scratch("all")
	var seen := {}
	var lock := Mutex.new()
	lab.game_hook = _hook(lab, func(_seed: int, _duel: int) -> int: return 2, seen, lock)
	var code: int = lab._main(PackedStringArray(DUEL + QUIET + ["--jobs", "2", "--games", "2", "--seed", "5",
		"--record", "all", "--out", out]))
	assert_eq(code, 0, str(lab.last_error))
	for key in seen:
		assert_false(bool(seen[key].watched), "no Logger without --record errors")
	var logs := _logs_in(out)
	assert_eq(logs.size(), 2)
	for log_name in logs:
		var text := FileAccess.get_file_as_string(out.path_join("records").path_join(log_name))
		assert_false(text.contains("# errors:"), "the header as it was")
		assert_eq(text.split("\n")[7].get_slice(":", 0), "# lines", "lines is the eighth line still")
	var records: Dictionary = _json(out.path_join("results.json")).get("records", {})
	assert_eq(records.keys().size(), 4, "filter, max, written, dir: " + str(records.keys()))
	assert_false(FileAccess.get_file_as_string(out.path_join("report.txt")).contains("engine errors"))
	var plain = _lab()
	var plain_out := _scratch("plain")
	plain.game_hook = _hook(plain, func(_seed: int, _duel: int) -> int: return 0, {}, lock)
	assert_eq(plain._main(PackedStringArray(DUEL + QUIET + ["--games", "1", "--seed", "5", "--out", plain_out])), 0)
	assert_false(_json(plain_out.path_join("results.json")).has("records"), "no switch, no key")


# ------------------------------------------------------------- the cap --

func test_the_cap_holds() -> void:
	var errors := LabBundle.GameErrors.new()
	var token: int = errors.open()
	var long := "a line\nthat goes on " + "and on ".repeat(2000)
	for i in 1000:
		_raise(errors, long)
	var none: Array[ScriptBacktrace] = []
	errors._log_error("f", "x.gd", 1, "", "only a warning", false, Logger.ERROR_TYPE_WARNING, none)
	var kept: Dictionary = errors.close(token)
	assert_eq(int(kept.count), 1000, "every error counted")
	assert_eq((kept.first as Array).size(), LabBundle.ERRORS_QUOTED, "the first few quoted")
	for line in kept.first:
		assert_lte(String(line).length(), LabBundle.ERROR_TEXT_MAX, "each quote cut to its limit")
		assert_false(String(line).contains("\n"), "one line, for a log's header")
	assert_eq(errors.open_count(), 0, "closed: nothing kept")
	# A thread that never closes (a game cut short by a script error) holds at
	# most OPEN_MAX slots; the oldest go.
	for i in 50:
		errors.open()
	assert_eq(errors.open_count(), LabBundle.GameErrors.OPEN_MAX)
	# An error on a thread playing no game is no game's.
	var idle := LabBundle.GameErrors.new()
	_raise(idle, "between games")
	assert_eq(idle.open_count(), 0)
	var after: int = idle.open()
	assert_eq(int(idle.close(after).count), 0, "an earlier error is not the next game's")
	# results.json lists at most its cap of games, and counts them all.
	var results: Array = []
	var tasks: Array = []
	for i in 7:
		tasks.append({"pair": 0, "seed": 10 + i, "arm": -1, "name_a": "A", "name_b": "B"})
		results.append({"a_won": true, "errors": {"count": i + 1, "first": ["e%d" % i]}} if i != 3 else {"a_won": true})
	var listed: Dictionary = _lab().errors_json(results, tasks, 4)
	assert_eq(int(listed.games), 6)
	assert_eq((listed.which as Array).size(), 4, "the cap")
	assert_eq(int(listed.which[3].seed), 14, "the first four in the run's order, the clean game skipped")


func test_threads_writing_at_once_keep_their_own_slots() -> void:
	var errors := LabBundle.GameErrors.new()
	var kept := {}
	var lock := Mutex.new()
	var task := func(i: int) -> void:
		var token: int = errors.open()
		for k in i % 5:
			_raise(errors, "task %d" % i)
			OS.delay_msec(1)
		var mine: Dictionary = errors.close(token)
		lock.lock()
		kept[i] = mine
		lock.unlock()
	var group := WorkerThreadPool.add_group_task(task, 40, 8, true, "c1220_flab")
	WorkerThreadPool.wait_for_group_task_completion(group)
	assert_eq(kept.size(), 40)
	for i in kept:
		assert_eq(int(kept[i].count), int(i) % 5, "task %d" % int(i))
		for line in kept[i].first:
			assert_string_contains(String(line), "task %d " % int(i))
	assert_eq(errors.open_count(), 0)


# ------------------------------------------- matches, workers, bundles --

func test_a_match_records_the_duel_that_raised_it() -> void:
	var lab = _lab()
	var out := _scratch("match")
	var seen := {}
	var lock := Mutex.new()
	lab.game_hook = _hook(lab, func(_seed: int, duel: int) -> int: return 1 if duel == 2 else 0, seen, lock)
	var code: int = lab._main(PackedStringArray(DUEL + QUIET + ["--jobs", "1", "--games", "1", "--seed", "7",
		"--best-of", "3", "--record", "errors", "--out", out]))
	assert_eq(code, 0, str(lab.last_error))
	var logs := _logs_in(out)
	assert_eq(logs.size(), 1, str(logs))
	if logs.size() == 1:
		assert_true(logs[0].begins_with("pair0_seed7_duel2_"), "the duel that raised it: " + logs[0])
	var which: Array = _json(out.path_join("results.json")).get("records", {}).get("errors", {}).get("which", [])
	assert_eq(which.size(), 1)
	if which.size() == 1:
		assert_eq(Array(which[0].duels).map(func(d: Variant) -> int: return int(d)), [2])
	assert_string_contains(FileAccess.get_file_as_string(out.path_join("report.txt")), "1 of 1 matches raised one")


func test_a_worker_process_sends_its_games_errors_home() -> void:
	var dir := _scratch("slice")
	assert_eq(DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir)), OK)
	var absolute := ProjectSettings.globalize_path(dir)
	var parent = _lab()
	var deck := DeckList.load_file("res://decks/mountain_artillery.deck")
	parent._duel_opts = {"best_of": 0, "sideboard": false, "mulligan": true, "record": "errors",
		"record_max": 50, "record_dir": absolute.path_join("records")}
	for i in 3:
		parent._tasks.append({"pair": 0, "seed": 300 + i, "a_on_play": i % 2 == 0,
			"deck_a": deck.cards, "deck_b": deck.cards, "sb_a": deck.sideboard, "sb_b": deck.sideboard,
			"profile_a": "wizard", "profile_b": "wizard", "name_a": "Mountain Artillery", "name_b": "Mountain Artillery"})
	parent._results.resize(3)
	var slice := {"lo": 0, "hi": 3, "in": absolute.path_join("slice_0.json"),
		"out": absolute.path_join("done_0.json"), "landed": false}
	assert_true(parent._write(String(slice["in"]), JSON.stringify(parent._worker_payload(0, 3))))
	var child = _lab()
	var seen := {}
	var lock := Mutex.new()
	child.game_hook = _hook(child, func(seed: int, _duel: int) -> int: return 2 if seed == 301 else 0, seen, lock)
	assert_eq(child._run_worker(String(slice["in"]), String(slice["out"])), 0)
	assert_null(child.get("_game_errors"), "the worker's Logger is gone after its slice")
	assert_true(bool(seen.get("301/0", {}).get("watched", false)), "the worker watched: " + str(seen))
	var sent: Variant = parent.slice_records(String(slice["out"]))
	assert_true(sent is Array and (sent as Array).size() == 3)
	if sent is Array and (sent as Array).size() == 3:
		assert_false(sent[0].has("errors"))
		assert_eq(int(sent[1].get("errors", {}).get("count", 0)), 2, "the errors ride the slice file")
		assert_false(sent[2].has("errors"))
	var logs := PackedStringArray()
	var records := DirAccess.open(absolute.path_join("records"))
	if records != null:
		logs = records.get_files()
	assert_eq(Array(logs).size(), 1, str(logs))
	if logs.size() == 1:
		assert_true(logs[0].begins_with("pair0_seed301_"), logs[0])
	assert_true(parent._take_slice(slice))
	var listed: Dictionary = parent.errors_json(parent._results, parent._tasks)
	assert_eq(int(listed.games), 1)
	assert_eq(int(listed.which[0].seed), 301)


func test_bundle_with_record_errors_bundles_them_and_says_whether_it_came_back() -> void:
	var lab = _lab()
	var out := _scratch("bundle")
	var seen := {}
	var lock := Mutex.new()
	# The run's play raises; the bundle's second play is watched by the
	# bundle's own ErrorWatch, not the run's Logger, so here it does not.
	lab.game_hook = _hook(lab, func(seed: int, _duel: int) -> int: return 1 if seed == 6 else 0, seen, lock)
	var code: int = lab._main(PackedStringArray(DUEL + QUIET + ["--jobs", "2", "--games", "2", "--seed", "5",
		"--record", "errors", "--bundle", "--out", out]))
	assert_eq(code, 0, str(lab.last_error))
	var zips := _logs_in(out, ".zip")
	assert_eq(zips.size(), 1, "the game with the error is bundled: " + str(zips))
	if zips.size() != 1:
		return
	assert_true(zips[0].begins_with("pair0_seed6_"), zips[0])
	var read := LabBundle.read(ProjectSettings.globalize_path(out.path_join("records").path_join(zips[0])))
	assert_false(read.has("error"), str(read.get("error", "")))
	var files: Dictionary = read.get("files", {})
	var m: Variant = JSON.parse_string(PackedByteArray(files.get(LabBundle.MANIFEST, PackedByteArray())).get_string_from_utf8())
	assert_true(m is Dictionary)
	if not (m is Dictionary):
		return
	assert_eq(int(m.errors.run.count), 1, "the run's own errors: " + str(m.errors))
	assert_string_contains(String(m.errors.run.first), "c1220 flab: seed 6 error 1")
	assert_eq(int(m.errors.count), 0, "the second play's")
	assert_false(bool(m.checked.errors_came_back), "it did not come back")
	assert_true(bool(m.checked.same_log), "the game itself replayed")
	assert_string_contains(String(m.what), "The run's play of this game raised 1 engine error")
	assert_string_contains(String(m.what), "played again, no engine error came back")
	assert_eq(int(_json(out.path_join("results.json")).records.bundles), 1)
