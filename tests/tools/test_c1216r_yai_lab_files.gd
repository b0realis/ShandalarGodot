extends GutTest
## THE DECK LAB'S FILES AND ITS TURN SEARCH LINE (robustness campaign
## 2026-12-16; DeckLab/simulate.gd, DeckLab/decision_export.gd):
##  * rsave-2 — a run that played every game but could not write its report
##    ended exit 1 with its checkpoint kept, and `--resume` refused it as
##    "finished": every game had to be played again. It is resumed now, from
##    the games it kept; a failed run that kept none is still refused;
##  * rsave-3 — a decision record (`--export-decisions`) that could not be
##    written was passed over in silence with exit 0 (and a full disk left a
##    torn file standing for the game). Now it is written whole or not at
##    all, the run is not a result (exit 1), and a resume plays that game
##    again and writes its record;
##  * rthreads-1 — the report and run.json say how many decisions the
##    turn search searched and how many searches its work cap cut off.

const DUEL := ["--deck-a", "big_green.deck", "--deck-b", "white_knights.deck"]
const QUIET := ["--procs", "1", "--jobs", "1", "--quiet", "--no-elo", "--no-svg"]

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
	var path := "user://c1216r_yai_%s_%d_%d" % [kind, Time.get_ticks_usec(), _made.size()]
	_made.append(path)
	assert_eq(DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(path)), OK)
	return path


func _json(path: String) -> Dictionary:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	assert_true(parsed is Dictionary, "a JSON object in " + path)
	return parsed if parsed is Dictionary else {}


func _write(path: String, text: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	assert_not_null(file, "cannot write " + path)
	if file != null:
		file.store_string(text)
		file.close()


# ---------------------------------------------------------- rsave-2 --

func test_a_run_whose_report_could_not_be_written_is_resumed_from_its_games() -> void:
	var out := _scratch("report")
	var absolute := ProjectSettings.globalize_path(out)
	# The report's name taken by a folder: the write fails as on a full disk.
	assert_eq(DirAccess.make_dir_absolute(absolute.path_join("report.txt")), OK)
	var lab = _lab()
	var argv := PackedStringArray(DUEL + QUIET + ["--games", "2", "--seed", "5", "--out", out])
	assert_eq(lab._main(argv), 1, "not every file written: not a result")
	assert_eq(int(_json(out.path_join(lab.RUN_JSON)).get("exit", -1)), 1)
	assert_eq(lab.checkpoint_records(absolute.path_join(lab.CHECKPOINT)).size(), 2,
		"the checkpoint keeps both games")
	DirAccess.remove_absolute(absolute.path_join("report.txt"))
	var again = _lab()
	assert_eq(again._main(PackedStringArray(["--resume", out, "--quiet", "--progress", "off"])), 0,
		str(again.last_error))
	assert_eq(again._resumed, {"reused": 2, "played": 0}, "nothing played again")
	var run := _json(out.path_join(lab.RUN_JSON))
	assert_eq(int(run.get("exit", -1)), 0)
	assert_eq(Array(run.get("argv", [])), Array(argv), "the run's own line")
	assert_true(FileAccess.file_exists(out.path_join("report.txt")), "the report written")
	assert_false(FileAccess.file_exists(absolute.path_join(lab.CHECKPOINT)), "finished: the checkpoint is gone")
	# Finished now: nothing more to resume.
	var third = _lab()
	assert_eq(third._main(PackedStringArray(["--resume", out])), 2)
	assert_true(String(third.last_error.message).contains("finished (exit 0)"), third.last_error.message)


func test_a_failed_run_that_kept_no_game_is_still_refused() -> void:
	var lab = _lab()
	var out := _scratch("nothing_kept")
	_write(out.path_join(lab.RUN_JSON), JSON.stringify({"tool": "deck_lab", "exit": 1, "run_id": "r1",
		"argv": DUEL + ["--games", "2", "--out", out]}))
	assert_eq(lab._main(PackedStringArray(["--resume", out])), 2)
	assert_eq(lab.last_error.kind, "resume", str(lab.last_error))
	assert_true(String(lab.last_error.message).contains("finished (exit 1)"), lab.last_error.message)
	# Another run's lines are not this run's games; a run that ended any
	# other way than exit 1 is not one that failed to write.
	var path := ProjectSettings.globalize_path(out).path_join(lab.CHECKPOINT)
	_write(path, JSON.stringify({"arm": -1, "pair": 0, "seed": 5, "run": "other",
		"record": {"a_won": true, "a_on_play": true, "turns": 9, "stalled": false, "drawn": false}}) + "\n")
	assert_false(lab.resumable_failure({"exit": 1, "run_id": "r1"}, path))
	assert_true(lab.resumable_failure({"exit": 1, "run_id": "other"}, path))
	assert_true(lab.resumable_failure({"exit": 1.0, "run_id": "other"}, path), "as JSON reads it")
	assert_false(lab.resumable_failure({"exit": 0, "run_id": "other"}, path))
	assert_false(lab.resumable_failure({"exit": 2, "run_id": "other"}, path))
	assert_false(lab.resumable_failure({"exit": null, "run_id": "other"}, path), "null is the interrupted run's own door")


# ---------------------------------------------------------- rsave-3 --

func test_a_decision_record_that_cannot_be_written_fails_the_run_and_a_resume_writes_it() -> void:
	var out := _scratch("dx_out")
	var dir := ProjectSettings.globalize_path(_scratch("dx"))
	# The first game's file name taken by a folder: its write fails.
	assert_eq(DirAccess.make_dir_absolute(dir.path_join("pair0_seed5.jsonl")), OK)
	var lab = _lab()
	assert_eq(lab._main(PackedStringArray(DUEL + QUIET + ["--games", "2", "--seed", "5", "--out", out,
		"--export-decisions", dir])), 1, "a record not written: not a result")
	assert_eq(int(_json(out.path_join(lab.RUN_JSON)).get("exit", -1)), 1)
	assert_eq(Array(DirAccess.get_files_at(dir)), ["pair0_seed6.jsonl"],
		"the other game's record, and no torn or half-written file")
	DirAccess.remove_absolute(dir.path_join("pair0_seed5.jsonl"))
	var again = _lab()
	assert_eq(again._main(PackedStringArray(["--resume", out, "--quiet", "--progress", "off"])), 0,
		str(again.last_error))
	assert_eq(again._resumed, {"reused": 1, "played": 1}, "the game without its record played again")
	var files := Array(DirAccess.get_files_at(dir))
	files.sort()
	assert_eq(files, ["pair0_seed5.jsonl", "pair0_seed6.jsonl"])
	assert_eq(int(_json(out.path_join("results.json")).get("decisions", {}).get("files", 0)), 2)


func test_a_record_is_written_whole_or_not_at_all() -> void:
	var dir := ProjectSettings.globalize_path(_scratch("whole"))
	var game := MtgGame.new()
	var exporter := DecisionExport.new(game, {"seed": 3})
	var out := {"winner": 0, "turns": 1, "finished": true, "drawn": false}
	var size := exporter.finish(out, dir, "pair0_seed3")
	assert_gt(size, 0)
	assert_eq(FileAccess.get_file_as_string(dir.path_join("pair0_seed3.jsonl")).to_utf8_buffer().size(), size)
	assert_eq(DirAccess.make_dir_absolute(dir.path_join("pair0_seed4.jsonl")), OK)
	assert_eq(exporter.finish(out, dir, "pair0_seed4"), -1, "refused: said")
	var names := Array(DirAccess.get_files_at(dir))
	assert_eq(names, ["pair0_seed3.jsonl"], "nothing left beside it")


# ------------------------------------------------------- rthreads-1 --

func test_the_report_says_how_many_searches_the_work_cap_cut_off() -> void:
	var out := _scratch("search")
	var lab = _lab()
	assert_eq(lab._main(PackedStringArray(DUEL + QUIET + ["--games", "2", "--seed", "5", "--out", out])), 0,
		str(lab.last_error))
	var report := FileAccess.get_file_as_string(out.path_join("report.txt"))
	assert_true(report.contains("the turn search: "), report)
	assert_true(report.contains("searches cut off by its work cap"), report)
	var search: Dictionary = _json(out.path_join(lab.RUN_JSON)).get("turn_search", {})
	assert_eq(search.keys().size(), 3, str(search))
	assert_gte(int(search.get("searched", -1)), 0)
	assert_eq(int(search.get("cut", -1)), 0, "the starters are never cut")
	assert_eq(int(search.get("blown", -1)), 0)
	# No pilot that searches: no line, no key.
	var plain := _scratch("no_search")
	var other = _lab()
	assert_eq(other._main(PackedStringArray(DUEL + QUIET + ["--games", "2", "--seed", "5", "--out", plain,
		"--profile-a", "sorcerer", "--profile-b", "sorcerer"])), 0, str(other.last_error))
	assert_false(FileAccess.get_file_as_string(plain.path_join("report.txt")).contains("the turn search"))
	assert_false(_json(plain.path_join(other.RUN_JSON)).has("turn_search"))
	assert_false(_json(out.path_join("results.json")).has("turn_search"), "results.json keeps its shape")


func test_a_duel_adds_its_count_and_its_export_word_to_the_record() -> void:
	var lab = _lab()
	var record := {"a_won": true}
	lab.note_duel(record, {"winner": 0})
	assert_eq(record, {"a_won": true}, "nothing to say: the record keeps its shape")
	lab.note_duel(record, {"search": {"searched": 3, "cut": 1, "blown": 0}})
	lab.note_duel(record, {"search": {"searched": 2.0, "cut": 0.0, "blown": 1.0}, "export_failed": true})
	assert_eq(record["search"], {"searched": 5, "cut": 1, "blown": 1}, "a match's duels summed")
	assert_true(lab.export_failed(record))
	assert_false(lab.export_failed({"a_won": false}))
	var searching := AiPlayer.new(0, AiProfile.wizard())
	searching.set_meta(AiPlayer.TURN_SEARCH.STATS, {"searched": 4, "cut": 2, "blown": 0, "asked": 9})
	assert_eq(lab.search_counts([searching, AiPlayer.new(1, AiProfile.sorcerer())]),
		{"searched": 4, "cut": 2, "blown": 0})
	assert_eq(lab.search_counts([AiPlayer.new(0, AiProfile.sorcerer())]), {}, "no seat searched")
