extends GutTest
## THE ROBUSTNESS CAMPAIGN OF 2026-12-07 (fironman), the saves' side:
##  - R1: an Ironman duel's mark that could not be written deals no duel —
##    [method Ironman.begin_duel] waits for it and says false, the mark
##    cleared, the duel no longer held; a riddle's is waited for later
##    ([method Ironman.mark_written]). Nothing changes outside Ironman.
##  - R3: the newest Ironman save there but unreadable (what a power cut soon
##    after a save leaves) — its `.bak`, one save behind the Hall's register,
##    opens; anything older is refused with the same words as before.
##  - RS-8: a save's hero name and slot name read through the cleaners the
##    game's own names pass (an outside save named its hero with kilobytes
##    of mixed-script text, and every opening of Save / Load froze on it).
## A write is made to fail by the save file's own mode (read-only), as
## [method Settings.write_atomically] refuses such a file on every system.

const FOLDER := "user://adventure_tests_c1207r_fironman_saves"
const HALL := "user://adventure_tests_c1207r_fironman_saves_hall"
const READ_ONLY := 292   # 0444
const WRITABLE := 420    # 0644


## A world screen's stand-in: its saves at once, or handed to the worker.
class StubWorld:
	extends Node
	var player: AdventurePlayer

	func autosave() -> String:
		return player.autosave()

	func autosave_later() -> void:
		player.autosave_later()


func before_each() -> void:
	AdventurePlayer.saves_folder = FOLDER
	HallOfFame.file = HALL + "/hall_of_fame.json"
	Ironman.duel_held = false
	_clear()


func after_each() -> void:
	AdventurePlayer.finish_saves()
	AdventurePlayer.later_forced = -1
	_clear()
	DirAccess.remove_absolute(FOLDER)
	DirAccess.remove_absolute(HALL)
	AdventurePlayer.saves_folder = AdventurePlayer.SAVES_FOLDER
	HallOfFame.file = HallOfFame.FILE
	AdventurePlayer.forget_saves()
	Ironman.duel_held = false


func _clear() -> void:
	for folder in [FOLDER, HALL]:
		var dir := DirAccess.open(folder)
		if dir == null:
			continue
		for file_name in dir.get_files():
			FileAccess.set_unix_permissions(ProjectSettings.globalize_path(folder.path_join(file_name)), WRITABLE)
			dir.remove(file_name)


## A hero of a small world, Ironman unless said; three cards to stake.
func _player(ironman := true) -> AdventurePlayer:
	var world := ShandalarWorld.new()
	world.page.resize(ShandalarWorld.PAGE_WIDTH * ShandalarWorld.PAGE_HEIGHT)
	for y in ShandalarWorld.TILES:
		for x in ShandalarWorld.TILES:
			world.page[y * ShandalarWorld.PAGE_WIDTH + x] = 6
	for i in 3:
		world.sites.append({"x": 20 + i * 3, "y": 20, "type": ShandalarWorld.TOWN, "trade": 0,
			"status": TownStatus.LINKED})
	for i in 5:
		world.encounters.append({"x": 10 + i * 8, "y": 40, "color": i + 1, "clues": 0, "cards": []})
	world.lair_respawn = [0, 0, 0, 0, 0, 0, 0, 0] as Array[int]
	var player := AdventurePlayer.new()
	player.world = world
	player.adventure_id = "Iron-Keeper-0000bb22"
	player.name = "Iron Keeper"
	player.difficulty = 3
	player.position = Vector2i(26 * 32 + 16, 40 * 32 + 16)
	player.ironman = ironman
	if ironman:
		player.life_rule = AdventurePlayer.LIFE_ONE
	for card_name in ["Lightning Bolt", "Grizzly Bears", "Giant Growth"]:
		player.cards.append({"card": card_name, "decks": [0]})
	return player


func _path(player: AdventurePlayer) -> String:
	return player.save_path(AdventurePlayer.AUTOSAVE)


func _put(path: String, bytes: PackedByteArray) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_buffer(bytes)
	file.close()
	AdventurePlayer.forget_saves()


func _lock(path: String, locked := true) -> void:
	assert_true(FileAccess.file_exists(path), "control: the save is there to lock")
	FileAccess.set_unix_permissions(ProjectSettings.globalize_path(path), READ_ONLY if locked else WRITABLE)


func _stub(player: AdventurePlayer) -> StubWorld:
	var world := StubWorld.new()
	world.player = player
	add_child_autofree(world)
	return world


func _mark_on_disk(player: AdventurePlayer) -> Dictionary:
	var read := AdventurePlayer.load_from(_path(player))
	return read.duel_under_way if read != null else {}


# ------------------------------------------------------- R1: the mark --

func test_r1_a_mark_written_deals_the_duel() -> void:
	var player := _player()
	player.autosave()
	var stub := _stub(player)
	assert_true(Ironman.begin_duel(player, {"kind": IronmanDuels.LAIR, "setup": {"rares": []}}, IronmanDuels.save_of(stub)))
	assert_true(Ironman.duel_held)
	assert_eq(String(_mark_on_disk(player).get("kind", "")), IronmanDuels.LAIR, "the mark on disk")


func test_r1_a_mark_not_written_deals_no_duel_and_is_cleared() -> void:
	for on_worker in [false, true]:
		AdventurePlayer.later_forced = 1 if on_worker else 0
		var player := _player()
		player.autosave()
		AdventurePlayer.finish_saves()
		var stub := _stub(player)
		var failed := AdventurePlayer.saves_failed
		_lock(_path(player))
		var dealt := Ironman.begin_duel(player, {"kind": IronmanDuels.LAIR, "setup": {"rares": []}},
			IronmanDuels.save_of(stub))
		_lock(_path(player), false)
		assert_false(dealt, "not written: no duel (on the worker: %s)" % on_worker)
		assert_gt(AdventurePlayer.saves_failed, failed, "the failure counted")
		assert_eq(player.duel_under_way, {}, "the mark cleared")
		assert_false(Ironman.duel_held, "no duel held")
		assert_false(AdventurePlayer.saves_pending(), "waited for")
		assert_eq(_mark_on_disk(player), {}, "and none on disk")
		Ironman.delete_saves(player.adventure_id)


func test_r1_a_riddle_s_mark_is_known_as_its_answer_is_taken() -> void:
	AdventurePlayer.later_forced = 1
	var player := _player()
	player.autosave()
	AdventurePlayer.finish_saves()
	var stub := _stub(player)
	_lock(_path(player))
	assert_true(Ironman.begin_duel(player, {"kind": IronmanDuels.MEETING, "riddle": true}, IronmanDuels.save_of(stub),
		false), "not waited for as the riddle is asked")
	assert_true(AdventurePlayer.saves_pending(), "the mark on the worker while the riddle is read")
	assert_false(Ironman.mark_written(player), "not written, known as the answer is taken")
	_lock(_path(player), false)
	assert_eq(player.duel_under_way, {})
	assert_false(Ironman.duel_held)
	# Written: as before.
	assert_true(Ironman.begin_duel(player, {"kind": IronmanDuels.MEETING, "riddle": true}, IronmanDuels.save_of(stub),
		false))
	assert_true(Ironman.mark_written(player))
	assert_true(_mark_on_disk(player).get("riddle", false) == true, "the riddle's mark on disk")


func test_r1_nothing_changes_outside_ironman() -> void:
	var player := _player(false)
	player.autosave()
	var stub := _stub(player)
	_lock(_path(player))
	var dealt := Ironman.begin_duel(player, {"kind": IronmanDuels.LAIR}, IronmanDuels.save_of(stub))
	_lock(_path(player), false)
	assert_true(dealt, "a plain adventure's duel as ever")
	assert_eq(player.duel_under_way, {}, "and never marked")
	assert_false(Ironman.duel_held)
	assert_true(Ironman.mark_written(player))


func test_r1_a_failed_save_is_counted_at_once_and_on_the_worker() -> void:
	var player := _player(false)
	player.autosave()
	var failed := AdventurePlayer.saves_failed
	_lock(_path(player))
	assert_eq(player.autosave(), "", "control: the write refused")
	assert_eq(AdventurePlayer.saves_failed, failed + 1)
	AdventurePlayer.later_forced = 1
	var heard: Array = []
	player.autosave_later(func(path: String) -> void: heard.append(path))
	AdventurePlayer.finish_saves()
	_lock(_path(player), false)
	assert_eq(heard, [""])
	assert_eq(AdventurePlayer.saves_failed, failed + 2)
	assert_ne(player.autosave(), "", "control: written again")
	assert_eq(AdventurePlayer.saves_failed, failed + 2, "a save written counts nothing")


# ------------------------------------------- R3: the newest save damaged --

func test_r3_the_newest_save_damaged_opens_its_backup_one_behind() -> void:
	for damage in [PackedByteArray(), "{\"format\": \"shandal".to_utf8_buffer(), _zeros(4096)]:
		var player := _player()
		for i in 3:
			assert_ne(player.autosave(), "")
		assert_eq(HallOfFame.ironman_count(player.adventure_id), 3, "control: the register")
		_put(_path(player), damage)
		var read := AdventurePlayer.load_from(_path(player))
		assert_not_null(read, "the .bak read in its place")
		if read == null:
			return
		assert_eq(read.save_count, 2, "control: one behind")
		assert_true(read.read_past_damage, "read past the damaged file")
		assert_eq(Ironman.refusal(read), "", "the save before the damaged one opens (%d bytes)" % damage.size())
		var refusal: Array[String] = []
		var world := LoadAdventureScreen.open_save(_path(player), refusal)
		assert_not_null(world, "Resume and Continue open it")
		assert_eq(refusal, [] as Array[String])
		if world != null:
			world.free()
		# The next save is the newest again; the good copy stays the .bak.
		assert_ne(read.autosave(), "")
		var again := AdventurePlayer.load_from(_path(player))
		assert_eq(again.save_count, 3)
		assert_false(again.read_past_damage)
		assert_eq(HallOfFame.ironman_count(player.adventure_id), 3)
		Ironman.delete_saves(player.adventure_id)


func test_r3_anything_older_is_still_refused_with_the_same_words() -> void:
	var player := _player()
	player.autosave()
	var first := FileAccess.get_file_as_bytes(_path(player))
	player.autosave()
	player.autosave()
	# Two behind: the damaged file's .bak an older save than the one before.
	_put(AdventurePlayer.backup_path(_path(player)), first)
	_put(_path(player), PackedByteArray())
	var read := AdventurePlayer.load_from(_path(player))
	assert_eq(read.save_count, 1, "control")
	assert_eq(Ironman.refusal(read), Ironman.STALE % "Iron Keeper", "two behind: refused as before")
	# The newest file gone (not there, so not damaged): its .bak refused.
	player.autosave()
	player.autosave()
	DirAccess.remove_absolute(_path(player))
	AdventurePlayer.forget_saves()
	read = AdventurePlayer.load_from(_path(player))
	assert_not_null(read)
	assert_false(read.read_past_damage, "no file to be damaged")
	assert_eq(Ironman.refusal(read), Ironman.STALE % "Iron Keeper")
	# An older copy put in the newest one's place: refused as ever.
	player.autosave()
	var older := FileAccess.get_file_as_bytes(_path(player))
	player.autosave()
	_put(_path(player), older)
	var refusal: Array[String] = []
	assert_null(LoadAdventureScreen.open_save(_path(player), refusal))
	assert_eq(refusal, [Ironman.STALE % "Iron Keeper"])


func _zeros(count: int) -> PackedByteArray:
	var bytes := PackedByteArray()
	bytes.resize(count)
	bytes.fill(0)
	return bytes


# ------------------------------------------------------ RS-8: the names --

func test_rs8_a_save_s_names_are_read_through_the_cleaners() -> void:
	var player := _player(false)
	var slot_path := player.save_path(SaveSlots.kind(1))
	for named in [(String.chr(0x4E2D) + "a").repeat(1000), (String.chr(0x1F600) + "a").repeat(300),
			"x".repeat(200000), "A" + String.chr(0x202E) + "b" + String.chr(7) + "c   d"]:
		player.name = named
		player.slot_name = named
		assert_ne(player.save(slot_path), "", "control: written")
		AdventurePlayer.forget_saves()
		var line := AdventurePlayer.save_at(slot_path)
		var expected := AdventureSetup.clean_name(named.left(AdventurePlayer.NAME_LOOKED_AT))
		assert_eq(String(line["name"]), expected, "the list's line: the hero's name cleaned")
		assert_true(String(line["name"]).length() <= AdventureSetup.NAME_MAX)
		assert_eq(String(line["slot_name"]), named.left(AdventurePlayer.SLOT_NAME_MOST), "the slot's name within its limit")
		var read := AdventurePlayer.load_from(slot_path)
		assert_eq(read.name, expected, "the adventure taken up: the same name")
		assert_eq(read.slot_name, named.left(AdventurePlayer.SLOT_NAME_MOST))
		# The lines kept from the last run are read the same way.
		var kept: Variant = AdventurePlayer._cached_line(_raw_line(named))
		assert_eq(String((kept as Dictionary)["name"]), expected, "a line kept by the last run")
		assert_eq(String((kept as Dictionary)["slot_name"]), named.left(AdventurePlayer.SLOT_NAME_MOST))
	assert_eq(AdventureSetup.clean_name("A" + String.chr(0x202E) + "b" + String.chr(7) + "c   d"), "Abc d",
		"control: controls and direction marks out")


func test_rs8_names_the_game_writes_are_unchanged() -> void:
	var player := _player(false)
	var slot_path := player.save_path(SaveSlots.kind(2))
	for named in ["Ilse of the Northern Wood", "Iron Keeper", "Zoë", "A"]:
		player.name = named
		player.slot_name = "Before the castle, day 40"
		assert_ne(player.save(slot_path), "")
		AdventurePlayer.forget_saves()
		assert_eq(String(AdventurePlayer.save_at(slot_path)["name"]), named)
		assert_eq(AdventurePlayer.load_from(slot_path).name, named)
		assert_eq(AdventurePlayer.load_from(slot_path).slot_name, "Before the castle, day 40")
	assert_eq(AdventurePlayer.SLOT_NAME_MOST, SaveSlotsPane.LONGEST, "the slot's limit is the Save pane's")


func _raw_line(named: String) -> Dictionary:
	return {"slot_name": named, "days": 1, "gold": 2, "id": "Iron-Keeper-0000bb22", "name": named, "color": "red",
		"difficulty": 1, "saved": "2026-12-07T10:00:00Z", "seed_text": "1", "ended": "", "score": 0,
		"life_rule": AdventurePlayer.LIFE_RELOAD, "at_door": false, "ironman": false}
