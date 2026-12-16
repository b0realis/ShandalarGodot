extends GutTest
## THE SAVED ADVENTURES' LIST WITHOUT READING EVERY SAVE AGAIN (smoothness
## campaign of 2026-12-16, sadv-1): the list's kept lines ([constant
## AdventurePlayer.LIST_CACHE]) were thrown away whole whenever the game's
## version changed, so the first Load after every update parsed every save
## (0.5–1.5 s frozen on the click with 37–71 long saves); and every Load —
## and the Save pane after each save into a slot — still read and hashed
## every save file whole (16–47 ms). Now the kept lines outlive an update
## (only a file the game could not read is read again: a newer game may
## read it), and a file whose size and time are those it had when its
## bytes were last checked — two seconds old or more then — is not read at
## all. A file written since, by the game or not, is read and checked as
## before: the list never shows a line older than its file.

const FOLDER := "user://adventure_tests_c1216s_zadv_list"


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


func _three_saves() -> AdventurePlayer:
	var player := _begin()
	player.gold = 321
	player.autosave()
	SaveSlots.save_into(player, 1, "One")
	SaveSlots.save_into(player, 2, "Two")
	return player


## A new run of the game: nothing known in memory; the kept lines are read
## again on the first look.
func _new_run() -> void:
	AdventurePlayer._read.clear()
	AdventurePlayer._list_cache_read = false


## How many save files [param look] parsed, and read; what it gave in
## [member got].
var got: Variant = null
var read := 0


func _parsed(look: Callable) -> int:
	var parsed_before := AdventurePlayer.files_parsed
	var read_before := AdventurePlayer.files_read
	got = look.call()
	read = AdventurePlayer.files_read - read_before
	return AdventurePlayer.files_parsed - parsed_before


func _kept() -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(AdventurePlayer.LIST_CACHE))


func _kept_file(kept: Dictionary) -> void:
	var file := FileAccess.open(AdventurePlayer.LIST_CACHE, FileAccess.WRITE)
	file.store_string(JSON.stringify(kept))
	file.close()


## Past the seconds a file must be old before its time is trusted
## ([constant AdventurePlayer.STAMP_MARGIN]), by the clock: a timer counts
## the frame it was made in, which can hold seconds of the tests before.
func _age() -> void:
	var until := Time.get_unix_time_from_system() + AdventurePlayer.STAMP_MARGIN + 0.1
	while Time.get_unix_time_from_system() < until:
		await get_tree().process_frame


func test_an_update_keeps_the_lines_of_the_saves() -> void:
	_three_saves()
	var truth := AdventurePlayer.list_saves()
	var kept := _kept()
	kept["version"] = "0.0.1"
	_kept_file(kept)
	_new_run()
	assert_eq(_parsed(func() -> Variant: return AdventurePlayer.list_saves()), 0,
		"the first look after an update parses no unchanged save")
	assert_eq(got, truth, "and lists them as parsed")


func test_an_update_reads_again_a_save_this_game_could_not_read() -> void:
	var player := _three_saves()
	# A save from a newer game: unreadable here, listed as such.
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(player.save_path()))
	data["version"] = AdventurePlayer.FORMAT_VERSION + 1
	var file := FileAccess.open(SaveSlots.path_of("base", 3, FOLDER), FileAccess.WRITE)
	file.store_string(JSON.stringify(data, "\t"))
	file.close()
	assert_eq(int(AdventurePlayer.scan_saves()["unreadable"]), 1, "control: unreadable here")
	var kept := _kept()
	_new_run()
	assert_eq(_parsed(func() -> Variant: return AdventurePlayer.scan_saves()), 0, "control: the same game reads none")
	kept["version"] = "0.0.1"
	_kept_file(kept)
	_new_run()
	assert_eq(_parsed(func() -> Variant: return AdventurePlayer.scan_saves()), 1,
		"after an update only the file it could not read is read again")
	assert_eq(int(got["unreadable"]), 1)
	assert_eq((got["saves"] as Array).size(), 3)


func test_another_form_or_save_format_is_not_used() -> void:
	_three_saves()
	var truth := AdventurePlayer.list_saves()
	var kept := _kept()
	assert_eq(int(kept["saves"]), AdventurePlayer.FORMAT_VERSION, "the saves' format kept with the lines")
	for what: String in ["form", "saves"]:
		var odd := kept.duplicate(true)
		odd[what] = int(odd[what]) + 1
		_kept_file(odd)
		_new_run()
		assert_eq(_parsed(func() -> Variant: return AdventurePlayer.list_saves()), 3, what + ": parsed")
		assert_eq(got, truth, what + ": the list as parsed")


func test_an_unchanged_file_is_not_read_again() -> void:
	_three_saves()
	await _age()
	AdventurePlayer.list_saves()
	assert_eq(_parsed(func() -> Variant: return AdventurePlayer.list_saves()), 0)
	assert_eq(read, 0, "no save file read: their size and time are as they were")
	assert_eq((got as Array).size(), 3)
	_parsed(func() -> Variant: return SaveSlots.slots_of("base"))
	assert_eq(read, 0, "the Save pane's slots alike")
	assert_eq(String((got as Array)[0]["name"]), "One")
	# The next run too: the time is kept with the line.
	_new_run()
	assert_eq(_parsed(func() -> Variant: return AdventurePlayer.list_saves()), 0)
	assert_eq(read, 0, "the next run reads no file either")


func test_a_file_written_since_is_read() -> void:
	var player := _three_saves()
	await _age()
	AdventurePlayer.list_saves()
	# The game's own save: read again once (it is the save just written).
	player.gold = 777
	player.autosave()
	_parsed(func() -> Variant: return AdventurePlayer.list_saves())
	assert_eq(read, 1, "only the file written since")
	assert_eq(int((got as Array).filter(func(s: Dictionary) -> bool: return s["slot"] == 0)[0]["gold"]), 777)
	# Behind the game's back, the same length.
	var path := SaveSlots.path_of("base", 1, FOLDER)
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	data["carried"]["gold"] = 123
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(JSON.stringify(data, "\t"))
	file.close()
	assert_eq(_parsed(func() -> Variant: return AdventurePlayer.list_saves()), 1, "the changed file parsed")
	assert_eq(int((got as Array).filter(func(s: Dictionary) -> bool: return s["slot"] == 1)[0]["gold"]), 123)


func test_a_file_changed_within_its_second_is_never_shown_stale() -> void:
	# Written, listed and written again at once — the same size, maybe the
	# same second: the list reads it again, never the line it knew.
	var player := _begin()
	for gold in [111, 222, 333, 444]:
		player.gold = gold
		player.autosave()
		var path := player.save_path()
		var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
		data["carried"]["gold"] = gold + 1
		var file := FileAccess.open(path, FileAccess.WRITE)
		file.store_string(JSON.stringify(data, "\t"))
		file.close()
		assert_eq(int(AdventurePlayer.list_saves()[0]["gold"]), gold + 1, "the file as it now is")


func test_an_odd_time_in_the_kept_lines_is_not_trusted() -> void:
	_three_saves()
	await _age()
	var truth := AdventurePlayer.list_saves()
	var kept := _kept()
	var lines: Dictionary = kept["lines"]
	var some := 0
	for path: String in lines:
		if (lines[path] as Dictionary).has("time"):
			some += 1
	assert_eq(some, 3, "control: every line kept with its file's time")
	var odd_times: Array = [["a", 1], [1], "now", [-5, 9000000000], [9000000000, 9000000001], [12345, 99999]]
	for odd: Variant in odd_times:
		for path: String in lines:
			lines[path]["time"] = odd
		_kept_file(kept)
		_new_run()
		assert_eq(_parsed(func() -> Variant: return AdventurePlayer.list_saves()), 0, "%s: the stamp still holds" % [odd])
		assert_eq(read, 3, "%s: every file read and checked" % [odd])
		assert_eq(got, truth)


## THE LINE'S FIELDS PINNED (the rule of [constant AdventurePlayer.LIST_CACHE_FORM]):
## the kept lines now outlive an update, so a change to what a save's line
## says — its fields, or how one is read — must come with a new form, or a
## player's list keeps the old words. Change this line only with the form.
func test_a_saves_line_is_as_its_form_says() -> void:
	assert_eq(AdventurePlayer.LIST_CACHE_FORM, 2, "a new form: update the line below with it")
	var player := _begin("pinned")
	player.gold = 321
	var data := player.to_dict()
	data["adventure"]["saved"] = "2026-12-16T10:00:00Z"
	assert_eq(AdventurePlayer._summary(data), {"slot_name": "", "days": 0, "gold": 321, "id": "pinned",
		"name": "Probe Hero", "color": "green", "difficulty": 1, "saved": "2026-12-16T10:00:00Z",
		"seed_text": "4242", "ended": "", "score": 0, "life_rule": AdventurePlayer.LIFE_RELOAD,
		"at_door": false, "ironman": false})
