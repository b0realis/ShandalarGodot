extends GutTest
## THE SOURCES A RUN PLAYS (campaign 2026-12-16, [LabSources]). The Lab's
## one crash, "while its sources were being edited" (signal 11 on a worker
## thread, 2026-12-15): scripts the engine and the cards reach by a plain
## `load()` inside a function were compiled DURING the games, from the
## files as they were then — and a late compile that trusts an edited
## file's types next to scripts compiled from the old ones can take the
## process down (reproduced with an edited return type: signal 11). Now
## every such script is compiled before the first game, the files a run
## compiled are stamped at the start and checked at the end, a worker
## process refuses sources its parent did not play, and a resume says when
## it finishes a run on other sources.

var _made: Array[String] = []


func after_each() -> void:
	for path in _made:
		var absolute := ProjectSettings.globalize_path(path)
		if DirAccess.dir_exists_absolute(absolute):
			_remove_tree(absolute)
		elif FileAccess.file_exists(path):
			DirAccess.remove_absolute(absolute)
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
	var path := "user://lab_sources_%s_%d_%d" % [kind, Time.get_ticks_usec(), _made.size()]
	_made.append(path)
	return path


func _write(path: String, text: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	assert_not_null(file, "cannot write " + path)
	if file != null:
		file.store_string(text)
		file.close()


func _json(path: String) -> Dictionary:
	assert_true(FileAccess.file_exists(path), "expected " + path)
	if not FileAccess.file_exists(path):
		return {}
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(path))
	return parsed if parsed is Dictionary else {}


const DUEL := ["--deck-a", "big_green.deck", "--deck-b", "white_knights.deck"]
const QUIET := ["--procs", "1", "--jobs", "1", "--quiet", "--no-elo", "--no-svg"]


## Every `load("res://...")` written in the engine and the cards: the
## scripts a duel can reach in the middle of a game.
static func _late_loads() -> Dictionary:
	var found := {}
	var literal := RegEx.create_from_string("[^_a-zA-Z]load\\(\"(res://[^\"]+\\.gd)\"\\)")
	var stack: Array[String] = ["res://engine", "res://cards"]
	while not stack.is_empty():
		var dir: String = stack.pop_back()
		var access := DirAccess.open(dir)
		if access == null:
			continue
		for sub in access.get_directories():
			stack.append(dir.path_join(sub))
		for file in access.get_files():
			if not file.ends_with(".gd"):
				continue
			var path := dir.path_join(file)
			for hit in literal.search_all(FileAccess.get_file_as_string(path)):
				var target := hit.get_string(1)
				if not found.has(target) or ResourceLoader.has_cached(path):
					found[target] = path
	return found


# ------------------------------------------------------------ warm-up --

func test_every_late_load_a_loaded_script_names_is_compiled_by_the_warm_up() -> void:
	# The pool a duel plays from, then the warm-up: after it, no script of
	# the engine or the cards that this process has compiled names a
	# `load("res://...")` target that is not compiled too.
	CardRegistry.ensure_loaded()
	LabSources.warm_up()
	var late := _late_loads()
	assert_true(late.size() > 10, "the scan finds the late loads: " + str(late.size()))
	assert_true(late.has("res://engine/ai/multi_blocks.gd"), "the scan reads the AI's late loads")
	var missing := PackedStringArray()
	for target in late:
		var referrer := String(late[target])
		if ResourceLoader.has_cached(referrer) and not ResourceLoader.has_cached(target):
			missing.append("%s (from %s)" % [target, referrer])
	assert_eq(missing.size(), 0, "late loads still to compile after the warm-up: " + ", ".join(missing))
	assert_true(ResourceLoader.has_cached("res://engine/ai/multi_blocks.gd"))
	assert_eq(LabSources.warm_up(), 0, "a second warm-up compiles nothing")


func test_a_late_load_is_read_from_the_text_and_a_preload_is_not() -> void:
	var text := "const A := preload(\"res://a.gd\")\nfunc f():\n\tload(\"res://b.gd\").g()\n" \
		+ "\tvar x = load(\"res://c.gd\")\n\t# load(\"res://d.txt\")\n\tfoo_load(\"res://e.gd\")\n" \
		+ "\tload(\"res://b.gd\")\n"
	assert_eq(Array(LabSources.late_loads_in(text)), ["res://b.gd", "res://c.gd"],
		"b and c, once each; not the preload, not a .txt, not another function's name")
	assert_eq(LabSources.late_loads_in("").size(), 0)
	assert_eq(LabSources.late_loads_in("load(\"res://unclosed.gd").size(), 0)


func test_a_run_compiles_the_late_scripts_before_its_first_game() -> void:
	var lab = _lab()
	var out := _scratch("run")
	var code: int = lab._main(PackedStringArray(DUEL + QUIET + ["--games", "1", "--out", out]))
	assert_eq(code, 0, str(lab.last_error))
	var stamp: Dictionary = lab._sources_stamp
	assert_true(stamp.has("res://engine/ai/multi_blocks.gd"),
		"the multi-block reading is among what the run compiled before its first game")
	assert_true(stamp.has("res://cards/sets/fem/_rules.gd"), "and the card sets' helpers")
	assert_true(stamp.has("res://DeckLab/simulate.gd"), "and the Lab itself")
	var run := _json(out.path_join(lab.RUN_JSON))
	assert_eq(String(run.get("sources", "")), LabSources.digest(stamp), "run.json keeps the digest")
	assert_false(run.has("sources_changed"), "nothing changed under this run")
	var report := FileAccess.get_file_as_string(out.path_join("report.txt"))
	assert_false(report.contains("changed while"), "and its report says nothing about it")


func test_a_dry_run_compiles_and_stamps_nothing() -> void:
	var lab = _lab()
	var code: int = lab._main(PackedStringArray(DUEL + QUIET + ["--games", "1", "--dry-run"]))
	assert_eq(code, 0, str(lab.last_error))
	assert_true(lab._sources_stamp.is_empty(), "a plan plays nothing, so it stamps nothing")


# -------------------------------------------------------------- stamp --

func test_a_stamp_names_the_files_that_changed_and_the_ones_that_went() -> void:
	var dir := _scratch("stamp")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir))
	var kept := dir.path_join("kept.gd")
	var edited := dir.path_join("edited.gd")
	var gone := dir.path_join("gone.gd")
	for path in [kept, edited, gone]:
		_write(path, "extends RefCounted\n")
	var before := {}
	for path in [kept, edited, gone]:
		before[path] = LabSources.file_stamp(path)
	assert_eq(LabSources.changed(before).size(), 0, "nothing changed yet")
	_write(edited, "extends RefCounted\nconst X := 1\n")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(gone))
	var expected := [edited, gone]
	expected.sort()
	assert_eq(Array(LabSources.changed(before)), expected, "the edited and the removed file, sorted")
	# The same bytes written again are the same source.
	_write(edited, "extends RefCounted\n")
	assert_eq(LabSources.changed(before), PackedStringArray([gone]), "content, not the clock")


func test_the_stamp_of_this_process_covers_the_engine_it_runs() -> void:
	LabSources.warm_up()
	var stamp := LabSources.stamp()
	assert_true(stamp.has("res://engine/mtg_game.gd"), "the engine")
	assert_true(stamp.has("res://engine/ai/ai_player.gd"), "the computer")
	assert_eq(LabSources.changed(stamp).size(), 0, "a stamp checked at once has moved nowhere")
	assert_eq(LabSources.digest(stamp), LabSources.digest(stamp.duplicate()), "a digest is the stamp's")
	assert_eq(LabSources.named(PackedStringArray(["res://a.gd", "res://b.gd", "res://c.gd",
		"res://d.gd", "res://e.gd", "res://f.gd"])), "a.gd, b.gd, c.gd, d.gd and 2 more")


# --------------------------------------------- a run whose sources moved --

func test_a_run_whose_sources_moved_says_so_in_its_report_and_run_json() -> void:
	var lab = _lab()
	var out := _scratch("moved")
	var absolute := ProjectSettings.globalize_path(out)
	DirAccess.make_dir_recursive_absolute(absolute)
	var edited := out.path_join("edited.gd")
	_write(edited, "extends RefCounted\n")
	lab._sources_stamp = {edited: LabSources.file_stamp(edited)}
	_write(edited, "extends RefCounted\nconst X := 2\n")
	lab._check_sources()
	assert_eq(lab._sources_moved, PackedStringArray([edited]))
	var lines: PackedStringArray = lab._sources_report()
	assert_eq(lines.size(), 2, str(lines))
	assert_true(lines[1].contains("1 source file changed while the run played"), lines[1])
	assert_true(lines[1].contains("edited.gd"), "it names the file")
	assert_true(lines[1].contains("as they were when the run started"), lines[1])
	assert_true(lab._run_json(out, 0, {"mode": "duel", "seed": 1, "elapsed_seconds": 1.0,
		"files": [], "next": null}))
	var run := _json(out.path_join(lab.RUN_JSON))
	assert_eq(Array(run.get("sources_changed", [])), [edited.trim_prefix("res://")])


func test_no_worker_process_is_started_again_once_the_sources_moved() -> void:
	var lab = _lab()
	var out := _scratch("relaunch")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out))
	var edited := out.path_join("edited.gd")
	_write(edited, "extends RefCounted\n")
	lab._sources_stamp = {edited: LabSources.file_stamp(edited)}
	assert_eq(lab._relaunch_refusal(), "", "unchanged: a dead slice is played again")
	_write(edited, "extends RefCounted\nconst X := 3\n")
	var refusal: String = lab._relaunch_refusal()
	assert_true(refusal.contains("changed since the run started"), refusal)
	assert_true(refusal.contains("edited.gd"), refusal)


func test_a_worker_refuses_sources_its_parent_did_not_play() -> void:
	var lab = _lab()
	var dir := _scratch("worker")
	var absolute := ProjectSettings.globalize_path(dir)
	DirAccess.make_dir_recursive_absolute(absolute)
	var deck: Array = DeckList.load_file("res://decks/big_green.deck").cards
	var other: Array = DeckList.load_file("res://decks/white_knights.deck").cards
	var payload := {"offset": 0, "duel": {"mulligan": true}, "tasks": [{"pair": 0, "seed": "3",
		"a_on_play": true, "deck_a": deck, "deck_b": other, "sb_a": [], "sb_b": [],
		"dealt": "", "profile_a": "wizard", "profile_b": "wizard"}],
		"sources": {"res://engine/mtg_game.gd": "not-the-file-on-disk"}}
	_write(dir.path_join("in.json"), JSON.stringify(payload))
	var code: int = lab._run_worker(absolute.path_join("in.json"), absolute.path_join("out.json"))
	assert_eq(code, 1, "a worker on other sources plays nothing")
	assert_false(FileAccess.file_exists(absolute.path_join("out.json")), "and writes no answer")
	assert_true(lab._tasks.is_empty() or lab._results.all(func(r: Variant) -> bool: return r == null),
		"no game was played")


# ------------------------------------------------------- the resume --

func _finished_then_interrupted(out: String, games: int) -> Dictionary:
	var lab = _lab()
	var code: int = lab._main(PackedStringArray(DUEL + QUIET + ["--games", str(games),
		"--seed", "5", "--out", out]))
	assert_eq(code, 0, str(lab.last_error))
	var run := _json(out.path_join(lab.RUN_JSON))
	run["exit"] = null
	run["files"] = []
	run["elapsed_seconds"] = null
	run["next"] = null
	for name in ["results.json", "report.txt", "matchups.csv"]:
		if FileAccess.file_exists(out.path_join(name)):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(out.path_join(name)))
	return run


func test_a_resume_on_other_sources_says_so() -> void:
	var out := _scratch("resume_sources")
	var run := _finished_then_interrupted(out, 2)
	assert_true(String(run.get("sources", "")) != "", "the first run kept its digest")
	run["sources"] = "a digest of other sources"
	_write(out.path_join("run.json"), JSON.stringify(run, "  ") + "\n")
	var again = _lab()
	assert_eq(again._main(PackedStringArray(["--resume", out])), 0, str(again.last_error))
	var after := _json(out.path_join("run.json"))
	assert_true(bool(after.resumed.get("sources_changed", false)), str(after.resumed))
	var same := _scratch("resume_same")
	var kept := _finished_then_interrupted(same, 2)
	_write(same.path_join("run.json"), JSON.stringify(kept, "  ") + "\n")
	var third = _lab()
	assert_eq(third._main(PackedStringArray(["--resume", same])), 0, str(third.last_error))
	assert_false(_json(same.path_join("run.json")).resumed.has("sources_changed"),
		"the same sources: nothing to say")


# --------------------------------------------- the games in play --

func test_a_game_is_marked_in_play_before_it_is_played() -> void:
	var lab = _lab()
	var out := _scratch("start")
	var absolute := ProjectSettings.globalize_path(out)
	DirAccess.make_dir_recursive_absolute(absolute)
	lab._out_absolute = absolute
	lab._run_id = "run-1"
	lab._tasks = [{"pair": 0, "seed": 2}, {"arm": 1, "pair": 1, "seed": 3}]
	lab._results = [{"a_won": true, "a_on_play": true, "turns": 5, "stalled": false, "drawn": false}, null]
	lab._checkpoint_open()
	lab._checkpoint_start(0)
	lab._checkpoint_record(0)
	lab._checkpoint_start(1)
	lab._checkpoint_close()
	var path := out.path_join(lab.CHECKPOINT)
	assert_eq(lab.checkpoint_records(path, "run-1").keys(), ["-1/0/2"], "a start is not a record")
	assert_eq(Array(lab.checkpoint_in_play(path, "run-1")), ["1/1/3"],
		"started and never recorded: the game in play when the run stopped")
	assert_eq(lab.checkpoint_in_play(path, "another run").size(), 0, "another run's lines are not ours")


func test_a_resume_names_the_games_that_were_in_play_and_how_to_replay_one() -> void:
	var out := _scratch("in_play")
	var run := _finished_then_interrupted(out, 4)
	_write(out.path_join("run.json"), JSON.stringify(run, "  ") + "\n")
	var record := {"a_won": true, "a_on_play": true, "turns": 9, "stalled": false, "drawn": false}
	var id := String(run.get("run_id", ""))
	_write(out.path_join("checkpoint.jsonl"),
		JSON.stringify({"arm": -1, "pair": 0, "seed": 5, "run": id, "start": true}) + "\n"
		+ JSON.stringify({"arm": -1, "pair": 0, "seed": 5, "run": id, "record": record}) + "\n"
		+ JSON.stringify({"arm": -1, "pair": 0, "seed": 6, "run": id, "start": true}) + "\n")
	var again = _lab()
	assert_eq(again._main(PackedStringArray(["--resume", out])), 0, str(again.last_error))
	var after := _json(out.path_join("run.json"))
	var in_play: Array = after.resumed.get("in_play", [])
	assert_eq(in_play.size(), 1, str(after.resumed))
	if in_play.size() == 1:
		var game: Dictionary = in_play[0]
		assert_eq(int(game.seed), 6)
		assert_eq(int(game.pair), 0)
		# Seed 6 is the run's second game: deck B on the play, so the
		# replay seats it as deck A — the same seats, the same seed.
		var replay := " ".join(PackedStringArray(game.replay))
		assert_true(replay.begins_with("DeckLab/deck_lab.sh --deck-a "), replay)
		assert_true(replay.contains("white_knights.deck --deck-b ") and replay.contains("big_green.deck"), replay)
		assert_true(replay.contains("--seed 6 --games 1"), replay)
		assert_true(replay.contains("--no-elo"), replay)
		assert_true(String(game.what).contains("White Knights") and String(game.what).contains("Big Green"),
			String(game.what))

