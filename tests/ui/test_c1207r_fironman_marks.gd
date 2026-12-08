extends GutTest
## THE ROBUSTNESS CAMPAIGN OF 2026-12-07 (fironman), R4: an Ironman save whose
## duel mark (`hero.duel_under_way`) was edited by hand or garbled into other
## types — a kind that is a number, a stake that is a word, a slot that is a
## list, a mark nested hundreds deep — is taken up as Continue takes it
## ([method LoadAdventureScreen.open_save], the world opened): the mark is
## read with its types checked and settles as far as it can, never with a
## script error or an engine error line (9 of 28 such marks stopped the
## settling with one, the duel neither settled nor said). The engine's and
## the scripts' error lines are counted by a Logger.

const SAVES := "user://adventure_tests_c1207r_fironman_marks"
## The Hall of Fame in a folder of its own, cleared whole: its `.bak` too.
const HALL := "user://adventure_tests_c1207r_fironman_marks_hall"


class Catch extends Logger:
	var lines: Array[String] = []
	var lock := Mutex.new()

	func _log_error(function: String, file: String, line: int, code: String, rationale: String,
			_editor_notify: bool, error_type: int, _script_backtraces: Array[ScriptBacktrace]) -> void:
		# Warnings (a save's own push_warning) are not errors.
		if error_type == ERROR_TYPE_WARNING:
			return
		lock.lock()
		lines.append("%d %s:%d %s() %s %s" % [error_type, file.get_file(), line, function, code, rationale])
		lock.unlock()

	func _log_message(_message: String, _error: bool) -> void:
		pass

	func taken() -> Array[String]:
		lock.lock()
		var out := lines.duplicate()
		lines.clear()
		lock.unlock()
		return out


var catch := Catch.new()
var record := {}
var made: ShandalarWorld


func before_all() -> void:
	AdventurePlayer.saves_folder = SAVES
	_clear_hall()
	HallOfFame.file = HALL + "/hall_of_fame.json"
	DirAccess.make_dir_recursive_absolute(SAVES)
	var setup := AdventureSetup.new()
	setup.player_name = "Mark Keeper"
	setup.color = "white"
	setup.difficulty = 3
	setup.walker = "female"
	setup.seed_text = "12345"
	setup.ironman = true
	record = setup.resolve({})
	made = AdventureSetup.make_world(record)


func after_all() -> void:
	AdventurePlayer.finish_saves()
	var dir := DirAccess.open(SAVES)
	if dir != null:
		for file_name in dir.get_files():
			dir.remove(file_name)
	DirAccess.remove_absolute(SAVES)
	_clear_hall()
	AdventurePlayer.saves_folder = AdventurePlayer.SAVES_FOLDER
	HallOfFame.file = HallOfFame.FILE
	Ironman.duel_held = false


func _clear_hall() -> void:
	var dir := DirAccess.open(HALL)
	if dir != null:
		for file_name in dir.get_files():
			dir.remove(file_name)
	DirAccess.remove_absolute(HALL)


func _frames(count := 2) -> void:
	for i in count:
		await get_tree().process_frame


func _decided() -> Dictionary:
	return {"finished": true, "winner": 0, "turns": 3, "lives_start": [20, 20], "lives_end": [20, 0],
		"poison": [0, 0], "ante": [[], []], "stakes": [[], []], "dealt": [[], []]}


func _deep(n: int) -> Variant:
	var at: Variant = "x"
	for i in n:
		at = [at]
	return at


## The hunter's 28 marks (robsave R4), and more of their kind: each scalar the
## settling reads given a word, a list, a record or nothing.
func _cases() -> Array:
	return [
		{"kind": 5},
		{"kind": ["meeting"]},
		{"kind": "meeting", "slot": "x", "row": "y", "hero_ante": "Lightning Bolt", "hero_ante_at": {"a": 1}},
		{"kind": "meeting", "slot": null, "row": 1e300, "color": -5, "special": "yes", "strength": [1]},
		{"kind": "meeting", "outcome": 7},
		{"kind": "meeting", "outcome": "1", "open": {"spoils": "junk"}},
		{"kind": "meeting", "outcome": "1", "open": {"spoils": {"cards": [1, 2, 3], "clue": 5, "pick": "x"}}},
		{"kind": "meeting", "riddle": true, "hero_ante": [1, 2], "hero_ante_at": ["a"]},
		{"kind": "meeting", "decided": _decided(), "row": 99999},
		{"kind": "meeting", "decided": _decided(), "row": 1, "hero_ante": [5], "creature_ante": [null]},
		{"kind": "room", "outcome": "beaten", "setup": {"castle": true, "index": 99, "final": "x"}, "place": {"tile": "junk"}},
		{"kind": "room", "outcome": "beaten", "setup": {"castle": true, "index": 2}, "place": 5},
		{"kind": "room", "setup": {"castle": true, "index": 2, "row": "x"}, "run": {"life_pool": "x"}, "place": {}},
		{"kind": "room", "setup": {"castle": "yes", "index": "two"}, "run": 5, "place": "x"},
		{"kind": "lair", "setup": {"rares": "x", "hoard": 5}},
		{"kind": "lair", "outcome": "settled", "setup": 5},
		{"kind": "lair", "decided": _decided(), "setup": {"rares": [1], "row": "x"}},
		{"kind": "ruled", "met": {"row": "x", "town": "y"}},
		{"kind": "ruled", "outcome": "abc", "met": {}},
		{"kind": "ruled", "decided": _decided(), "met": {"row": 1e20, "slot": "x"}},
		{"kind": "region", "id": 5, "quest": "x"},
		{"kind": "site", "id": ["x"], "site": 5, "action": null, "cost": "x"},
		{"kind": "region", "decided": _decided(), "id": "nope", "quest": 1e20},
		{"kind": "site", "decided": _decided(), "id": "x", "site": "y", "action": "z", "cost": -1e20},
		{"kind": "meeting", "outcome": "1", "open": {"spoils": {}}, "slot": 1e20},
		{"kind": "meeting", "x": _deep(900)},
		{"kind": "room", "outcome": "nope", "setup": {"castle": true, "index": 1, "final": true}, "place": {}},
		{"kind": "ruled", "outcome": str(WorldEncounters.GAME_OVER), "met": {}},
		# More of their kind.
		{"kind": null},
		{"kind": "meeting", "riddle": "yes", "slot": [3], "hero_ante": {"a": "b"}},
		{"kind": "meeting", "special": [true], "strength": {"x": 1}, "row": [1], "color": null, "swap_row": "s"},
		{"kind": "meeting", "outcome": ["1"], "slot": {"a": 1}},
		{"kind": "meeting", "outcome": "1", "slot": "3"},
		{"kind": "room", "setup": {"castle": "yes", "final": 1, "index": [2], "row": {"r": 1}, "color": "c",
			"rules": [], "hero_ante": "Forest", "settled": 5}, "run": {"life_pool": [1], "dice_card": 7}, "place": {}},
		{"kind": "room", "outcome": "beaten", "setup": {"castle": "yes", "index": [2], "final": "no"},
			"place": {"kind": 5, "slot": "x"}},
		{"kind": "room", "outcome": "thrown out", "setup": {"castle": true, "index": 1, "final": false},
			"place": {"kind": ["castle"], "slot": [1]}},
		{"kind": "lair", "setup": {"rares": [1, "Forest", null], "row": [1], "arena": "yes", "color": "x", "kind": "y"}},
		{"kind": "lair", "decided": _decided(), "setup": {"rares": "abc", "row": {"x": 1}, "arena": 1}},
		{"kind": "ruled", "met": {"row": [1], "town": {"t": 1}, "hero_ante": "Forest", "hero_ante_at": "x",
			"creature_ante": "Forest"}},
		{"kind": "ruled", "decided": _decided(), "met": {"creature_ante": 5, "row": "x", "town": null}},
		{"kind": "region", "id": {"x": 1}, "decided": _decided(), "quest": [1]},
		{"kind": "site", "id": "x", "site": ["y"], "action": {"z": 1}, "cost": null},
		{"kind": "site", "decided": _decided(), "id": 1, "site": 2, "action": 3, "cost": [4]},
	]


func test_r4_hostile_marks_settle_without_an_error() -> void:
	OS.add_logger(catch)
	var cases := _cases()
	var by_case: Array = []
	for i in cases.size():
		var mark: Dictionary = cases[i]
		var player := AdventurePlayer.begin(record, made)
		player.adventure_id = "Mark-Keeper-%04d" % i
		player.ironman = true
		player.duel_under_way = mark
		var path := player.save_path(AdventurePlayer.AUTOSAVE)
		assert_ne(player.save(path), "", "control: case %d written" % i)
		catch.taken()
		var refusal: Array[String] = []
		var world := LoadAdventureScreen.open_save(path, refusal)
		assert_not_null(world, "case %d opens: %s" % [i, str(refusal)])
		if world != null:
			var viewport := SubViewport.new()
			viewport.size = Vector2i(1280, 800)
			add_child(viewport)
			viewport.add_child(world)
			await _frames(3)
			world.set_process(false)
			assert_true(world.is_inside_tree(), "case %d: the world stands" % i)
			assert_eq(world.player.duel_under_way, {}, "case %d: the mark settled" % i)
			AdventurePlayer.finish_saves()
			viewport.queue_free()
			await _frames(2)
		var errors := catch.taken()
		assert_eq(errors, [] as Array[String], "case %d %s: no error line" % [i, JSON.stringify(mark).left(80)])
		by_case.append(errors.size())
		Ironman.duel_held = false
		AdventurePlayer.finish_saves()
		Ironman.delete_saves(player.adventure_id)
	OS.remove_logger(catch)
	gut.p("errors by case: %s" % str(by_case))


func test_r4_a_garbled_meeting_mark_still_loses_what_it_can() -> void:
	var player := AdventurePlayer.begin(record, made)
	player.adventure_id = "Mark-Keeper-loss"
	player.ironman = true
	var staked := String((player.cards[0] as Dictionary)["card"])
	player.duel_under_way = {"kind": IronmanDuels.MEETING, "slot": "x", "row": [2], "hero_ante": [5, staked, null],
		"hero_ante_at": ["a", {"b": 1}], "special": "yes", "strength": {"s": 1}}
	var owned := player.cards.size()
	var path := player.save_path(AdventurePlayer.AUTOSAVE)
	assert_ne(player.save(path), "")
	OS.add_logger(catch)
	catch.taken()
	var world := LoadAdventureScreen.open_save(path)
	assert_not_null(world)
	if world == null:
		OS.remove_logger(catch)
		return
	var viewport := SubViewport.new()
	viewport.size = Vector2i(1280, 800)
	add_child(viewport)
	viewport.add_child(world)
	await _frames(3)
	world.set_process(false)
	assert_eq(catch.taken(), [] as Array[String], "no error line")
	OS.remove_logger(catch)
	assert_eq(world.player.cards.size(), owned - 1, "the one card the stake names is lost")
	assert_string_contains(world.hud.notice(), Ironman.DUEL_LOST)
	assert_string_contains(world.hud.notice(), staked)
	AdventurePlayer.finish_saves()
	viewport.queue_free()
	await _frames(2)
	Ironman.duel_held = false
	Ironman.delete_saves(player.adventure_id)


func test_r4_a_mark_the_game_wrote_is_read_as_it_was() -> void:
	var marks: Array = [
		IronmanDuels.meeting_record({"slot": 3, "row": 12, "color": 2, "hero_ante": ["Forest"], "hero_ante_at": [4],
			"special": true, "strength": 5, "creature_ante": ["Lightning Bolt"], "swap_row": 0}),
		{"kind": IronmanDuels.LAIR, "setup": {"kind": 2, "count": 2, "tier": 1, "rares": ["Lightning Bolt"], "row": 7,
			"arena": false, "gift": "", "words": ["w"], "color": 3}},
		{"kind": IronmanDuels.ROOM, "outcome": "beaten", "setup": {"index": 2, "castle": true, "color": 3, "rules": 16,
			"slot": 4, "final": false, "row": 9, "hero_ante": ["Forest"], "hero_ante_at": [1]},
			"run": {"index": 2, "castle": true, "color": 3, "rules": 16, "monsters": [1, 2], "life_pool": 4,
				"dice_card": "", "code": 7, "card_in_effect": -1}, "place": {"kind": "castle", "slot": 12}},
		{"kind": IronmanDuels.SITE, "id": "inn", "site": "inn", "action": "duel", "cost": 100},
		{"kind": IronmanDuels.REGION, "id": "refuge", "quest": -1},
	]
	for mark: Dictionary in marks:
		# As a save gives it back: JSON's numbers.
		var read: Dictionary = JSON.parse_string(JSON.stringify(mark))
		var cleaned := IronmanDuels.cleaned(read)
		# (Whole numbers compared as whole numbers: JSON reads them back as floats.)
		assert_eq(AdventurePlayer._whole(cleaned), AdventurePlayer._whole(read), "kept as written: %s" % mark["kind"])
	var deep := {"kind": "meeting", "x": _deep(900)}
	OS.add_logger(catch)
	catch.taken()
	var bounded := AdventurePlayer._mark_of(deep)
	assert_eq(catch.taken(), [] as Array[String], "no engine line for a mark nested 900 deep")
	OS.remove_logger(catch)
	assert_eq(String(bounded.get("kind", "")), "meeting", "the mark itself read")
	assert_eq(AdventurePlayer._mark_of("a word"), {}, "a mark that is no record: none")
