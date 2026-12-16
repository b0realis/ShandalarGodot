extends GutTest
## THE SAVED ADVENTURES' LIST ON A RUN'S FIRST LOOK (smoothness campaign of
## 2026-12-01, sa-5): the lines of the list are kept from one run to the
## next ([constant AdventurePlayer.LIST_CACHE]), so the first Load of a run
## parses no save whose bytes are unchanged — it parsed every one whole,
## 0.2 s for ten long adventures. A save changed since, a kept-lines file
## of another form or saves' format or odd in any way, and a test's
## forgetting all fall back to parsing, as before (from another version of
## the game the lines are used since 2026-12-16, sadv-1). The save files and
## their format are untouched.

const FOLDER := "user://adventure_tests_c1201_sadv_list"


func before_each() -> void:
	AdventurePlayer.saves_folder = FOLDER
	_clear()
	AdventurePlayer.forget_saves()


func after_each() -> void:
	_clear()
	AdventurePlayer.saves_folder = AdventurePlayer.SAVES_FOLDER
	AdventurePlayer.forget_saves()


func _clear() -> void:
	var dir := DirAccess.open(FOLDER)
	if dir == null:
		return
	for file_name in dir.get_files():
		dir.remove(file_name)


func _begin(id := "base") -> AdventurePlayer:
	var setup := AdventureSetup.new()
	setup.player_name = "Probe Hero"
	setup.color = "green"
	setup.difficulty = 1
	setup.walker = "male"
	setup.seed_text = "4242"
	var record := setup.resolve({})
	var player := AdventurePlayer.begin(record, AdventureSetup.make_world(record))
	player.adventure_id = id
	return player


## A new run of the game: nothing known in memory; the kept lines are read
## again on the first look.
func _new_run() -> void:
	AdventurePlayer._read.clear()
	AdventurePlayer._list_cache_read = false


## How many save files [param look] parsed; what it gave in [member got].
var got: Variant = null


func _parsed(look: Callable) -> int:
	var before := AdventurePlayer.files_parsed
	got = look.call()
	return AdventurePlayer.files_parsed - before


## The saves the last [method _parsed] listed.
func _listed() -> Array[Dictionary]:
	return got as Array[Dictionary]


func _three_saves() -> AdventurePlayer:
	var player := _begin()
	player.gold = 321
	player.autosave()
	SaveSlots.save_into(player, 1, "One")
	SaveSlots.save_into(player, 2, "Two")
	return player


func test_the_next_run_lists_the_saves_without_parsing_them() -> void:
	_three_saves()
	var first := AdventurePlayer.list_saves()
	assert_eq(first.size(), 3)
	_new_run()
	assert_eq(_parsed(func() -> Variant: return AdventurePlayer.list_saves()), 0,
		"the next run's first look parses no unchanged save")
	var again := _listed()
	assert_eq(again, first, "and lists them exactly as parsed: every field, of its kind")
	for save in again:
		assert_true(save["days"] is int and save["gold"] is int and save["difficulty"] is int and save["score"] is int,
			"the numbers are whole numbers, as a parsed line has them")
		assert_true(save["at_door"] is bool)
	# The slots' pane reads the same lines.
	_new_run()
	assert_eq(_parsed(func() -> Variant: return SaveSlots.slots_of("base")), 0)


func test_a_save_changed_since_is_parsed_again() -> void:
	var player := _three_saves()
	AdventurePlayer.list_saves()
	_new_run()
	# Changed behind the game's back between two runs, same length.
	var path := player.save_path()
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	data["carried"]["gold"] = 123
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(JSON.stringify(data, "\t"))
	file.close()
	assert_eq(_parsed(func() -> Variant: return AdventurePlayer.list_saves()), 1, "only the changed one")
	var saves := _listed()
	assert_eq(int(saves.filter(func(s: Dictionary) -> bool: return s["slot"] == 0)[0]["gold"]), 123)


func test_a_save_written_this_run_is_kept_for_the_next() -> void:
	var player := _three_saves()
	AdventurePlayer.list_saves()
	player.gold = 777
	player.autosave()
	AdventurePlayer.list_saves()
	_new_run()
	assert_eq(_parsed(func() -> Variant: return AdventurePlayer.list_saves()), 0)
	var saves := _listed()
	assert_eq(int(saves.filter(func(s: Dictionary) -> bool: return s["slot"] == 0)[0]["gold"]), 777)


func test_a_deleted_save_leaves_the_kept_lines() -> void:
	var player := _three_saves()
	AdventurePlayer.list_saves()
	DirAccess.remove_absolute(SaveSlots.path_of("base", 2, FOLDER))
	assert_eq(AdventurePlayer.list_saves().size(), 2)
	# The next time the lines are written (a save made), the file gone is left out.
	player.autosave()
	AdventurePlayer.list_saves()
	var kept: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(AdventurePlayer.LIST_CACHE))
	assert_false((kept["lines"] as Dictionary).has(SaveSlots.path_of("base", 2, FOLDER)), "a file gone is not kept")
	assert_true((kept["lines"] as Dictionary).has(player.save_path()))


func test_forgetting_parses_again() -> void:
	_three_saves()
	AdventurePlayer.list_saves()
	AdventurePlayer.forget_saves()
	assert_eq(_parsed(func() -> Variant: return AdventurePlayer.list_saves()), 3)


## The kept-lines file is the player's to break: whatever is in it, the
## list is the parsed one.
func _kept_file(text: String) -> void:
	var file := FileAccess.open(AdventurePlayer.LIST_CACHE, FileAccess.WRITE)
	file.store_string(text)
	file.close()


func test_an_odd_kept_lines_file_is_not_used() -> void:
	_three_saves()
	var truth := AdventurePlayer.list_saves()
	var kept: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(AdventurePlayer.LIST_CACHE))
	var path := String(truth[0]["path"])
	var cases := {
		"not JSON": "{ half a file",
		"not an object": "[1, 2, 3]",
		"another form": JSON.stringify({"form": 99, "saves": kept["saves"], "version": kept["version"],
			"lines": kept["lines"]}),
		"another save format": JSON.stringify({"form": kept["form"], "saves": 99, "version": kept["version"],
			"lines": kept["lines"]}),
	}
	for what in cases:
		_kept_file(String(cases[what]))
		_new_run()
		assert_eq(_parsed(func() -> Variant: return AdventurePlayer.list_saves()), 3, what + ": parsed")
		assert_eq(_listed(), truth, what + ": the list as parsed")
	# Another version of the game uses the lines (the smoothness campaign of
	# 2026-12-16, sadv-1: they were all parsed again after every update).
	_kept_file(JSON.stringify({"form": kept["form"], "saves": kept["saves"], "version": "0.0.1",
		"lines": kept["lines"]}))
	_new_run()
	assert_eq(_parsed(func() -> Variant: return AdventurePlayer.list_saves()), 0, "another version: kept")
	assert_eq(_listed(), truth, "another version: the list as parsed")
	# A line missing a field, one with a field of another kind: parsed.
	var lines: Dictionary = (kept["lines"] as Dictionary).duplicate(true)
	(lines[path]["entry"] as Dictionary).erase("gold")
	_kept_file(JSON.stringify({"form": kept["form"], "saves": kept["saves"], "version": kept["version"], "lines": lines}))
	_new_run()
	assert_eq(_parsed(func() -> Variant: return AdventurePlayer.list_saves()), 1, "the line missing a field")
	lines = (kept["lines"] as Dictionary).duplicate(true)
	lines[path]["entry"]["gold"] = "lots"
	lines[path]["entry"]["days"] = -5
	lines[path]["entry"]["at_door"] = "yes"
	lines[path]["stamp"] = ["a", 1]
	_kept_file(JSON.stringify({"form": kept["form"], "saves": kept["saves"], "version": kept["version"], "lines": lines}))
	_new_run()
	assert_eq(_parsed(func() -> Variant: return AdventurePlayer.list_saves()), 1, "the line with an odd stamp")
	assert_eq(_listed(), truth)
	# A line of odd kinds with a good stamp is made whole, never a script error.
	lines[path]["stamp"] = kept["lines"][path]["stamp"]
	_kept_file(JSON.stringify({"form": kept["form"], "saves": kept["saves"], "version": kept["version"], "lines": lines}))
	_new_run()
	assert_eq(_parsed(func() -> Variant: return AdventurePlayer.list_saves()), 0)
	var odd: Dictionary = _listed().filter(func(s: Dictionary) -> bool: return s["path"] == path)[0]
	assert_eq(odd["gold"], 0, "words for gold: none")
	assert_eq(odd["days"], 0, "below none: none")
	assert_eq(odd["at_door"], false)


func test_the_next_runs_first_look_is_quick() -> void:
	var player := _begin()
	# A long campaign's save, ten of them.
	for i in 400:
		player.cards.append({"card": "Forest", "decks": []})
	for i in 600:
		player.log_event("visit", "Visited Some Town Number %d" % (i % 40))
	for slot in range(1, 11):
		SaveSlots.save_into(player, slot, "Slot %d" % slot)
	AdventurePlayer.list_saves()
	AdventurePlayer.forget_saves()
	var t := Time.get_ticks_usec()
	AdventurePlayer.list_saves()
	var parsed_ms := (Time.get_ticks_usec() - t) / 1000.0
	_new_run()
	t = Time.get_ticks_usec()
	assert_eq(_parsed(func() -> Variant: return AdventurePlayer.list_saves()), 0)
	var kept_ms := (Time.get_ticks_usec() - t) / 1000.0
	gut.p("ten saves: parsed %.1f ms, kept %.1f ms" % [parsed_ms, kept_ms])
	assert_lt(kept_ms, maxf(parsed_ms, 20.0), "the kept lines are no slower than parsing")
