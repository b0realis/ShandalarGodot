extends GutTest
## Bug campaign 2026-12-07 (mcp, finding 7a): a fanned-out Deck Lab run
## killed before its end — the MCP server's cancel or timeout sends SIGKILL
## to the whole process group — left its deck_lab_fan_* folder (eight
## slices of the run) in the player's profile for good, one more each time.
## A run about to fan out now sweeps the folders whose run is gone, and
## nothing else: the exact folder name, only the Lab's own files, every
## slice's recorded parent no longer running, nothing changed lately.

## A pid no process holds (above every pid_max).
const DEAD_PID := 2147480000

var _base := ""


func before_each() -> void:
	_base = ProjectSettings.globalize_path("user://c1207_mcp_fans_%d" % Time.get_ticks_usec())
	DirAccess.make_dir_recursive_absolute(_base)


func after_each() -> void:
	_remove(_base)


func _remove(path: String) -> void:
	var d := DirAccess.open(path)
	if d == null:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)
		return
	d.include_hidden = true
	for sub in d.get_directories():
		_remove(path.path_join(sub))
	for file_name in d.get_files():
		DirAccess.remove_absolute(path.path_join(file_name))
	DirAccess.remove_absolute(path)


func _lab():
	return autofree(load("res://DeckLab/simulate.gd").new())


## A slice exactly as `_fan_out` writes one, with [param parent] as its
## recorded parent.
func _slice(parent: int) -> String:
	var lab = _lab()
	lab._tasks.append({"pair": 0, "seed": 1, "a_on_play": true,
		"deck_a": ["Forest"], "deck_b": ["Island"], "sb_a": [], "sb_b": [],
		"dealt": "", "profile_a": "wizard", "profile_b": "wizard"})
	var payload: Dictionary = lab._worker_payload(0, 1)
	payload["parent"] = parent
	return JSON.stringify(payload)


func _fan(folder: String, files: Dictionary) -> String:
	var path := _base.path_join(folder)
	DirAccess.make_dir_recursive_absolute(path)
	for file_name in files:
		var f := FileAccess.open(path.path_join(file_name), FileAccess.WRITE)
		f.store_string(String(files[file_name]))
		f.close()
	return path


func _sweep(min_age := 0) -> int:
	return load("res://DeckLab/simulate.gd").sweep_stale_fans(_base, min_age)


func test_the_slice_written_names_its_parent_where_the_sweep_reads_it() -> void:
	var lab = _lab()
	lab._tasks.append({"pair": 0, "seed": 1, "a_on_play": true,
		"deck_a": ["Forest"], "deck_b": ["Island"], "sb_a": [], "sb_b": [],
		"dealt": "", "profile_a": "wizard", "profile_b": "wizard"})
	var text := JSON.stringify(lab._worker_payload(0, 1))
	assert_true(text.begins_with("{\"duel\":"), text.left(40))
	var path := _fan("deck_lab_fan_1", {"slice_0.json": text})
	assert_eq(lab._slice_parent(path.path_join("slice_0.json")), OS.get_process_id(),
		"the payload's own `parent`, read from the slice's head")


func test_a_dead_runs_folder_goes_and_nothing_else_does() -> void:
	if OS.get_name() == "Windows":
		pending("a pid is not asked on Windows: nothing is swept there")
		return
	var dead := _slice(DEAD_PID)
	var gone := _fan("deck_lab_fan_101", {"slice_0.json": dead, "slice_1.json": dead,
		"done_0.json": "[]", "done_1.json.part": "[", "beat_0.txt": "3", "beat_1.txt": "2"})
	var kept := {
		"deck_lab_fan_102": {"slice_0.json": _slice(OS.get_process_id())},   # its run is alive
		"deck_lab_fan_103": {"slice_0.json": dead, "notes.txt": "mine"},     # a file not the Lab's
		"deck_lab_fan_104": {"beat_0.txt": "1"},                             # no slice to ask
		"deck_lab_fan_10x": {"slice_0.json": dead},                          # not the Lab's name
		"my_deck_lab_fan_105": {"slice_0.json": dead},
		"deck_lab_fan_106": {"slice_0.json": "{\"tasks\":[],\"parent\":%d}" % DEAD_PID},   # not its shape
		"deck_lab_fan_107": {"slice_0.json": dead, "slice_1.json": _slice(OS.get_process_id())},
	}
	for folder in kept:
		_fan(folder, kept[folder])
	var nested := _fan("deck_lab_fan_108", {"slice_0.json": dead})
	DirAccess.make_dir_recursive_absolute(nested.path_join("inner"))   # a folder inside
	var plain := FileAccess.open(_base.path_join("deck_lab_fan_109"), FileAccess.WRITE)
	plain.store_string("a file, not a folder")
	plain.close()

	assert_eq(_sweep(), 1, "one folder went")
	assert_false(DirAccess.dir_exists_absolute(gone), "the dead run's folder is gone")
	for folder in kept:
		for file_name in kept[folder]:
			assert_true(FileAccess.file_exists(_base.path_join(folder).path_join(file_name)),
				"%s/%s stays" % [folder, file_name])
	assert_true(DirAccess.dir_exists_absolute(nested.path_join("inner")))
	assert_true(FileAccess.file_exists(nested.path_join("slice_0.json")))
	assert_true(FileAccess.file_exists(_base.path_join("deck_lab_fan_109")))


func test_a_folder_changed_lately_waits() -> void:
	if OS.get_name() == "Windows":
		pending("a pid is not asked on Windows: nothing is swept there")
		return
	var path := _fan("deck_lab_fan_201", {"slice_0.json": _slice(DEAD_PID)})
	assert_eq(_sweep(600), 0, "written a moment ago: not yet")
	assert_true(FileAccess.file_exists(path.path_join("slice_0.json")))
	assert_eq(_sweep(0), 1)
	assert_false(DirAccess.dir_exists_absolute(path))


func test_no_folder_is_no_work() -> void:
	assert_eq(load("res://DeckLab/simulate.gd").sweep_stale_fans(_base.path_join("absent")), 0)
