extends GutTest
## `--record errors` WITH THE ENGINE'S OWN ERRORS (campaign 2026-12-20): a
## child Godot process plays a Deck Lab run on four worker threads whose games
## of seeds 1 and 3 (mod 4) raise a real push_error and a real failed
## assertion from the Lab's test hook. The child's printed errors are its own
## output (OS.execute reads its stderr), never this suite's log, which
## run_tests.sh holds to no `ERROR:` line. Godot calls the run's Logger on the
## thread that raised each error, and the run ties it to the game that thread
## was playing: those four games are recorded, the four clean ones are not,
## and each bundle's second play says the error came back.
## tests/tools/test_c1220_flab_errors.gd has the rest, in this process.

const LabBundle := preload("res://DeckLab/lab_bundle.gd")

## The child: the Lab itself, with the test hook set before its own start.
const CHILD := """extends "res://DeckLab/simulate.gd"

func _initialize() -> void:
	game_hook = _c1220_raise
	super._initialize()


func _c1220_raise(_game: MtgGame, context: Dictionary) -> void:
	var seed := int(context.get("seed", 0))
	if seed % 4 == 1:
		push_error("c1220 flab child: seed %d" % seed)
	elif seed % 4 == 3:
		assert(false, "c1220 flab child: seed %d asserted" % seed)
"""

var _folder := ""


func after_all() -> void:
	if _folder != "":
		_remove_tree(_folder)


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


func _json(path: String) -> Dictionary:
	assert_true(FileAccess.file_exists(path), "expected " + path)
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(path))
	return parsed if parsed is Dictionary else {}


func test_real_engine_errors_on_worker_threads_are_tied_to_their_games() -> void:
	_folder = ProjectSettings.globalize_path("user://c1220_flab_child_%d" % Time.get_ticks_usec())
	assert_eq(DirAccess.make_dir_recursive_absolute(_folder), OK)
	var child := _folder.path_join("child.gd")
	var file := FileAccess.open(child, FileAccess.WRITE)
	file.store_string(CHILD)
	file.close()
	var out := _folder.path_join("run")
	var output: Array = []
	var status := OS.execute(OS.get_executable_path(), ["--headless", "--no-header",
		"--path", ProjectSettings.globalize_path("res://"),
		"--log-file", _folder.path_join("child.log"),
		"--script", child, "--",
		"--deck-a", "big_green.deck", "--deck-b", "white_knights.deck",
		"--procs", "1", "--jobs", "4", "--games", "8", "--seed", "400",
		"--record", "errors", "--bundle", "--quiet", "--no-elo", "--no-svg", "--out", out], output, true)
	# The child's words on one line when quoted: its `ERROR:` lines must not
	# reach this suite's log at the start of a line.
	var said := "".join(PackedStringArray(output))
	var quoted := said.replace("\n", " | ").right(3000)
	assert_eq(status, 0, quoted)
	assert_true(said.contains("ERROR: c1220 flab child: seed 401"), "the engine printed the child's errors: " + quoted)
	assert_true(said.contains("Assertion failed: c1220 flab child: seed 403 asserted"), "and its failed assertion")
	var errored := [401, 403, 405, 407]
	var records: Dictionary = _json(out.path_join("results.json")).get("records", {})
	var errors: Dictionary = records.get("errors", {})
	assert_eq(int(errors.get("games", -1)), 4, str(errors))
	var which: Array = errors.get("which", [])
	assert_eq(which.map(func(game: Dictionary) -> int: return int(game.seed)), errored)
	for game in which:
		assert_eq(int(game.count), 1, "seed %d: its own error, no other game's" % int(game.seed))
		var first := String((game.first as Array)[0]) if not (game.first as Array).is_empty() else ""
		assert_string_contains(first, "seed %d" % int(game.seed))
		if int(game.seed) % 4 == 3:
			assert_string_contains(first, "Assertion failed", "a failed assertion is an engine error")
	assert_eq(int(records.get("written", -1)), 4, "the four with an error, no clean one")
	var names := PackedStringArray()
	var dir := DirAccess.open(out.path_join("records"))
	if dir != null:
		names = dir.get_files()
	names.sort()
	var logs := Array(names).filter(func(n: String) -> bool: return n.ends_with(".log"))
	var zips := Array(names).filter(func(n: String) -> bool: return n.ends_with(".zip"))
	assert_eq(logs.size(), 4, str(names))
	assert_eq(zips.size(), 4, "each bundled: " + str(names))
	for i in mini(logs.size(), errored.size()):
		assert_true(String(logs[i]).begins_with("pair0_seed%d_" % errored[i]), String(logs[i]))
	for zip_name in zips:
		var read := LabBundle.read(out.path_join("records").path_join(String(zip_name)))
		assert_false(read.has("error"), str(read.get("error", "")))
		var m: Variant = JSON.parse_string(PackedByteArray(read.get("files", {}).get(LabBundle.MANIFEST,
			PackedByteArray())).get_string_from_utf8())
		if not (m is Dictionary):
			fail_test("no bundle.json in " + String(zip_name))
			continue
		assert_eq(int(m.errors.run.count), 1, String(zip_name))
		assert_gte(int(m.errors.count), 1, "played again, the error came back: " + str(m.errors))
		assert_true(bool(m.checked.errors_came_back), String(zip_name))
		assert_true(bool(m.checked.same_log), "and the game went the same way")
		assert_string_contains(String(m.what), "played again, it came back")
	var report := FileAccess.get_file_as_string(out.path_join("report.txt"))
	assert_string_contains(report, "engine errors (--record errors): 4 of 8 games raised one")
	assert_string_contains(report, "pair 0, seed 403 (Big Green vs White Knights): 1 error")
