extends GutTest
## IRONMAN ([Ironman], [IronmanDuels]; the owner, 2026-12-05: "Yes build it:
## 1. Delete save 2. Fallen list 3. Allow export for keepsake and guard
## import. 4. Only the hardest difficulty at default. 5. Implement a small
## ironman option toggle button besides the Adventure button"). On by
## default at Wizard only; its final battle One life; each save counted and
## the Hall of Fame's register keeping the last count, so an older copy (a
## `.bak`, a copy put back, an old export) does not open; the fall deletes
## every file of the adventure and puts the hero first in the fallen list,
## once; a duel left unfinished is settled as lost when the save opens; a
## non-Ironman adventure is untouched; the Embark's IM button and the Hall's
## fallen view.

const FOLDER := "user://adventure_tests_ironman"
const HALL := "user://hall_tests_ironman"


class StubWorld:
	extends Node
	var player: AdventurePlayer
	var met: Array = []
	var boards: Array = []
	var saved := 0

	func autosave() -> String:
		saved += 1
		return player.autosave()

	func _after_meeting(result: int, slot: int) -> void:
		met.append([result, slot])

	func _board_done(result: Dictionary, place: Dictionary, index: int) -> void:
		boards.append([result, place, index])


func before_each() -> void:
	AdventurePlayer.saves_folder = FOLDER
	HallOfFame.file = HALL + "/hall_of_fame.json"
	Ironman.duel_held = false
	_clear()


func after_each() -> void:
	_clear()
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
	player.adventure_id = "Iron-Hero-0000aa11"
	player.name = "Iron Hero"
	player.difficulty = 3
	player.position = Vector2i(26 * 32 + 16, 40 * 32 + 16)
	player.ironman = ironman
	if ironman:
		player.life_rule = AdventurePlayer.LIFE_ONE
	for card_name in ["Lightning Bolt", "Grizzly Bears", "Giant Growth"]:
		player.cards.append({"card": card_name, "decks": [0]})
	return player


func _path(player: AdventurePlayer, kind := AdventurePlayer.AUTOSAVE) -> String:
	return player.save_path(kind)


func _bytes(path: String) -> PackedByteArray:
	return FileAccess.get_file_as_bytes(path)


func _put(path: String, bytes: PackedByteArray) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_buffer(bytes)
	file.close()
	AdventurePlayer.forget_saves()


# ------------------------------------------------------------------ setup --

func test_on_by_default_only_at_the_hardest_difficulty() -> void:
	for level in 4:
		assert_eq(AdventureSetup.ironman_default(level), level == AdventureSetup.HARDEST, "level %d" % level)
	assert_eq(AdventureSetup.DIFFICULTIES[AdventureSetup.HARDEST], "Wizard")


func test_a_save_keeps_ironman_and_one_life() -> void:
	var player := _player()
	player.life_rule = AdventurePlayer.LIFE_RELOAD
	assert_ne(player.autosave(), "")
	var read := AdventurePlayer.load_from(_path(player))
	assert_true(read.ironman)
	assert_eq(read.life_rule, AdventurePlayer.LIFE_ONE, "Ironman plays the final battle One life")


# ------------------------------------------------------------- the count --

func test_each_save_is_counted_and_the_hall_keeps_the_last() -> void:
	var player := _player()
	player.autosave()
	player.autosave()
	assert_eq(player.save_count, 2)
	assert_eq(HallOfFame.ironman_count(player.adventure_id), 2)
	player.autosave_later()
	AdventurePlayer.finish_saves()
	assert_eq(HallOfFame.ironman_count(player.adventure_id), 3, "a save off the frame too, once written")
	assert_eq(AdventurePlayer.load_from(_path(player)).save_count, 3)


func test_an_older_copy_does_not_open() -> void:
	var player := _player()
	player.autosave()
	var old := _bytes(_path(player))
	player.autosave()
	_put(_path(player), old)
	var refusal: Array[String] = []
	assert_null(LoadAdventureScreen.open_save(_path(player), refusal))
	assert_eq(refusal, [Ironman.STALE % "Iron Hero"])
	assert_true(FileAccess.file_exists(_path(player)), "an older copy is refused, not deleted")


func test_the_backup_does_not_open_either() -> void:
	var player := _player()
	player.autosave()
	var first := _bytes(_path(player))
	player.autosave()
	# The .bak beside a newest save that reads: the older save.
	var bak := AdventurePlayer.load_from(AdventurePlayer.backup_path(_path(player)))
	assert_not_null(bak)
	assert_eq(Ironman.refusal(bak), Ironman.STALE % "Iron Hero", "the .bak is the older save")
	# The robustness campaign of 2026-12-07, R3: the newest save there but
	# damaged (a power cut soon after it was written), its .bak one behind
	# the register — the save before it — opens.
	_put(_path(player), "not a save".to_utf8_buffer())
	var read := AdventurePlayer.load_from(_path(player))
	assert_not_null(read, "the .bak is read in its place")
	assert_eq(read.save_count, 1)
	assert_eq(Ironman.refusal(read), "", "one behind a damaged newest save: it opens")
	# More than one behind: refused as before.
	player.autosave()
	player.autosave()
	_put(AdventurePlayer.backup_path(_path(player)), first)
	_put(_path(player), "not a save".to_utf8_buffer())
	read = AdventurePlayer.load_from(_path(player))
	assert_not_null(read)
	assert_eq(read.save_count, 1)
	assert_eq(Ironman.refusal(read), Ironman.STALE % "Iron Hero", "but an older one does not")


func test_an_adventure_not_ironman_is_untouched() -> void:
	var player := _player(false)
	player.autosave()
	player.autosave()
	assert_eq(player.save_count, 0)
	assert_eq(HallOfFame.ironman_count(player.adventure_id), 0)
	assert_eq(Ironman.refusal(AdventurePlayer.load_from(_path(player))), "")
	Ironman.fall(player, "no ante")
	assert_true(FileAccess.file_exists(_path(player)), "no fall without Ironman")
	assert_eq(HallOfFame.fallen(), [])


# -------------------------------------------------------------- the fall --

func test_the_fall_deletes_every_file_and_writes_the_fallen_line_once() -> void:
	var player := _player()
	player.autosave()
	player.autosave()
	SaveSlots.save_into(player, 1, "kept aside")
	SaveSlots.save_quick(player)
	var kinds := [AdventurePlayer.AUTOSAVE, SaveSlots.kind(1), SaveSlots.QUICK_KIND]
	for kind in kinds:
		assert_true(FileAccess.file_exists(_path(player, kind)), kind)
	assert_true(FileAccess.file_exists(AdventurePlayer.backup_path(_path(player))))
	Ironman.fall(player, "dominion")
	for kind in kinds:
		assert_false(FileAccess.file_exists(_path(player, kind)), kind + " deleted")
		assert_false(FileAccess.file_exists(AdventurePlayer.backup_path(_path(player, kind))), kind + ".bak deleted")
	var fallen := HallOfFame.fallen()
	assert_eq(fallen.size(), 1)
	assert_eq(fallen[0]["name"], "Iron Hero")
	assert_eq(fallen[0]["cause"], "dominion")
	assert_eq(fallen[0]["difficulty"], 3)
	assert_true(HallOfFame.fallen_id(player.adventure_id))
	Ironman.fall(player, "dominion")
	assert_eq(HallOfFame.fallen().size(), 1, "once")


func test_a_fallen_adventure_does_not_open_and_what_is_left_of_it_goes() -> void:
	var player := _player()
	player.autosave()
	var copy := _bytes(_path(player))
	Ironman.fall(player, "no ante")
	_put(_path(player), copy)
	var refusal: Array[String] = []
	assert_null(LoadAdventureScreen.open_save(_path(player), refusal))
	assert_eq(refusal, [Ironman.FELL % "Iron Hero"])
	assert_false(FileAccess.file_exists(_path(player)), "a copy of a fallen adventure goes")


func test_the_halls_other_writes_keep_the_fallen_and_the_register() -> void:
	var player := _player()
	player.autosave()
	Ironman.fall(player, "final battle")
	HallOfFame.mark_one_life("Someone-else-00000001", HallOfFame.BEGUN)
	HallOfFame.set_ironman_count("Someone-else-00000001", 4)
	assert_eq(HallOfFame.fallen().size(), 1)
	assert_true(HallOfFame.fallen_id(player.adventure_id))
	assert_eq(HallOfFame.ironman_count("Someone-else-00000001"), 4)
	assert_eq(HallOfFame.one_life_state("Someone-else-00000001"), HallOfFame.BEGUN)


# ----------------------------------------------------- export and import --

func _package_files(player: AdventurePlayer) -> Dictionary:
	var name := player.adventure_id + ".autosave.json"
	return {name: _bytes(_path(player))}


func test_an_import_is_guarded() -> void:
	var player := _player()
	player.autosave()
	var keepsake := _package_files(player)
	assert_eq(Ironman.newest_count(keepsake), 1)
	assert_eq(Ironman.import_refusal(player.adventure_id, keepsake, "Iron Hero"), "", "the newest save goes in")
	player.autosave()
	assert_eq(Ironman.import_refusal(player.adventure_id, keepsake, "Iron Hero"), Ironman.STALE % "Iron Hero",
		"an older export does not")
	Ironman.fall(player, "no ante")
	assert_eq(Ironman.import_refusal(player.adventure_id, keepsake, "Iron Hero"), Ironman.FELL % "Iron Hero")
	HallOfFame.file = HALL + "/another_computer.json"
	assert_eq(Ironman.import_refusal(player.adventure_id, keepsake, "Iron Hero"), "",
		"a computer that never knew it takes the keepsake")


func test_a_plain_adventure_imports_as_before() -> void:
	var player := _player(false)
	player.autosave()
	assert_eq(Ironman.newest_count(_package_files(player)), 0)
	assert_eq(Ironman.import_refusal(player.adventure_id, _package_files(player)), "")


# ----------------------------------------------------- a duel left behind --

func test_a_duel_begun_is_saved_marked_and_its_result_clears_it() -> void:
	var player := _player()
	var world := StubWorld.new()
	world.player = player
	add_child_autofree(world)
	Ironman.begin_duel(player, {"kind": IronmanDuels.LAIR, "setup": {"rares": []}}, IronmanDuels.save_of(world))
	assert_eq(world.saved, 1, "the save written at once")
	assert_true(Ironman.duel_held)
	assert_eq(String(AdventurePlayer.load_from(_path(player)).duel_under_way.get("kind")), IronmanDuels.LAIR)
	Ironman.end_duel(player)
	assert_eq(player.duel_under_way, {})
	assert_false(Ironman.duel_held)


func test_a_meetings_duel_left_is_lost() -> void:
	var player := _player()
	var world := StubWorld.new()
	world.player = player
	add_child_autofree(world)
	var meeting := {"slot": 2, "row": 1, "color": 2, "hero_ante": ["Lightning Bolt"] as Array[String],
		"hero_ante_at": [0] as Array[int]}
	Ironman.begin_duel(player, IronmanDuels.meeting_record(meeting), IronmanDuels.save_of(world))
	# The game closed during the duel: the save is opened again.
	var read := AdventurePlayer.load_from(_path(player))
	world.player = read
	assert_true(IronmanDuels.settle(world, read))
	assert_eq(read.duel_under_way, {}, "settled once")
	var names: Array = read.cards.map(func(c: Dictionary) -> String: return String(c["card"]))
	assert_false("Lightning Bolt" in names, "the stake is lost")
	assert_eq(world.met, [[WorldCreatures.LOST, 2]], "the slot spent as a loss")
	assert_false(IronmanDuels.settle(world, read), "nothing left to settle")


func test_a_rooms_duel_left_takes_the_hero_out() -> void:
	var player := _player()
	var world := StubWorld.new()
	world.player = player
	add_child_autofree(world)
	var setup := {"index": 6, "castle": false, "final": false, "row": 1, "color": 2, "rules": 0,
		"hero_ante": [] as Array[String], "hero_ante_at": [] as Array[int]}
	Ironman.begin_duel(player, {"kind": IronmanDuels.ROOM, "setup": setup, "run": {"index": 6},
		"place": {"kind": "dungeon", "slot": 6}}, IronmanDuels.save_of(world))
	var read := AdventurePlayer.load_from(_path(player))
	world.player = read
	assert_true(IronmanDuels.settle(world, read))
	assert_eq(world.boards.size(), 1)
	assert_eq(world.boards[0][0], {"beaten": false, "booted": false})
	assert_eq(world.boards[0][2], 6)


# The bug pass of 2026-12-06: a duel decided before the game ended is
# finished with its result, never lost.

func test_a_result_applied_is_saved_at_once_and_finished_on_load() -> void:
	var player := _player()
	var world := StubWorld.new()
	world.player = player
	add_child_autofree(world)
	var meeting := {"slot": 2, "row": 1, "color": 2, "hero_ante": ["Lightning Bolt"] as Array[String],
		"hero_ante_at": [0] as Array[int]}
	Ironman.begin_duel(player, IronmanDuels.meeting_record(meeting), IronmanDuels.save_of(world))
	# The duel won, its spoils applied (a card more), then the result kept.
	player.cards.append({"card": "Serra Angel", "decks": []})
	Ironman.end_duel(player, str(WorldCreatures.WON), IronmanDuels.save_of(world))
	assert_eq(world.saved, 2, "saved at the duel's start and as its result was applied")
	assert_eq(player.duel_under_way, {}, "the mark gone in play")
	# The game ended on the result's pages: the save is opened again.
	var read := AdventurePlayer.load_from(_path(player))
	assert_eq(String(read.duel_under_way.get("outcome")), str(WorldCreatures.WON))
	world.player = read
	assert_true(IronmanDuels.settle(world, read))
	var names: Array = read.cards.map(func(c: Dictionary) -> String: return String(c["card"]))
	assert_true("Lightning Bolt" in names, "nothing lost")
	assert_true("Serra Angel" in names, "the spoils kept")
	assert_eq(world.met, [[WorldCreatures.WON, 2]], "the meeting ended as it went")
	assert_eq(read.duel_record()["lost"], 0, "no loss counted")


func test_a_room_won_leaves_by_the_door_and_a_wizard_beaten_is_beaten() -> void:
	for outcome in [DungeonDuels.CLEARED, DungeonDuels.THROWN_OUT]:
		var player := _player()
		var world := StubWorld.new()
		world.player = player
		add_child_autofree(world)
		var setup := {"index": 6, "castle": false, "final": false, "row": 1, "color": 2, "rules": 0}
		Ironman.begin_duel(player, {"kind": IronmanDuels.ROOM, "setup": setup, "run": {"index": 6},
			"place": {"kind": "dungeon", "slot": 6}}, IronmanDuels.save_of(world))
		Ironman.end_duel(player, outcome, IronmanDuels.save_of(world))
		var read := AdventurePlayer.load_from(_path(player))
		world.player = read
		assert_true(IronmanDuels.settle(world, read))
		assert_eq(world.boards[0][0], {"beaten": false, "booted": false}, outcome)


func test_a_bad_record_is_the_plain_loss_not_a_crash() -> void:
	var player := _player()
	var world := StubWorld.new()
	world.player = player
	add_child_autofree(world)
	player.duel_under_way = {"kind": IronmanDuels.ROOM, "setup": "junk", "run": 5}
	assert_true(IronmanDuels.settle(world, player))
	assert_eq(player.duel_under_way, {})
	assert_eq(world.boards.size(), 0, "no board settled from a broken record")


func test_a_lost_meeting_is_counted_once() -> void:
	var player := _player()
	var world := StubWorld.new()
	world.player = player
	add_child_autofree(world)
	var meeting := {"slot": 2, "row": 1, "color": 2, "hero_ante": ["Lightning Bolt"] as Array[String],
		"hero_ante_at": [0] as Array[int]}
	Ironman.begin_duel(player, IronmanDuels.meeting_record(meeting), IronmanDuels.save_of(world))
	var read := AdventurePlayer.load_from(_path(player))
	world.player = read
	IronmanDuels.settle(world, read)
	assert_eq(read.duel_record()["lost"], 1, "one duel lost, not two")


func test_a_package_with_only_a_backup_is_measured_by_it() -> void:
	var bak := JSON.stringify({"hero": {"ironman": true, "save_count": 10}}).to_utf8_buffer()
	var main := JSON.stringify({"hero": {"ironman": true, "save_count": 12}}).to_utf8_buffer()
	assert_eq(Ironman.newest_count({"a.autosave.json.bak": bak}), 10, "the backup is what would open")
	assert_eq(Ironman.newest_count({"a.autosave.json": main, "a.autosave.json.bak": bak}), 12)


func test_a_plain_adventures_duel_is_not_marked() -> void:
	var player := _player(false)
	var world := StubWorld.new()
	world.player = player
	add_child_autofree(world)
	Ironman.begin_duel(player, {"kind": IronmanDuels.LAIR}, IronmanDuels.save_of(world))
	assert_eq(world.saved, 0)
	assert_eq(player.duel_under_way, {})
	assert_false(IronmanDuels.settle(world, player))


# ------------------------------------------------------------- the screens --

func test_the_embark_button_follows_the_difficulty_and_locks_one_life() -> void:
	AdventureSetup.forget()
	var screen: EmbarkScreen = load("res://game/adventure/embark_screen.tscn").instantiate()
	add_child_autofree(screen)
	await get_tree().process_frame
	var button := screen.ironman_button
	assert_not_null(button)
	var row := button.get_parent()
	assert_eq(row.get_children().find(button), row.get_children().find(screen.randomize_button) + 1,
		"between Randomize and Adventure")
	assert_eq(row.get_children().find(screen.adventure_button), row.get_children().find(button) + 1)
	screen.choose_difficulty(0)
	assert_false(screen.setup.ironman)
	assert_false(button.button_pressed)
	screen.choose_difficulty(3)
	assert_true(screen.setup.ironman, "on at Wizard")
	assert_true(button.button_pressed)
	assert_true(screen._life_rule.disabled, "the final battle One life, locked")
	button.button_pressed = false
	assert_false(screen.setup.ironman, "the button turns it off")
	assert_false(screen._life_rule.disabled)
	AdventureSetup.forget()


# The owner, 2026-12-06: "Yes go" — the line under Campaign Settings opens
# with a red "Ironman" while it is chosen, and its tooltip says on or off.
func test_the_line_under_campaign_settings_says_ironman() -> void:
	AdventureSetup.forget()
	var screen: EmbarkScreen = load("res://game/adventure/embark_screen.tscn").instantiate()
	add_child_autofree(screen)
	await get_tree().process_frame
	var tag := screen.find_child("IronmanTag", true, false) as Label
	var line := screen.find_child("CampaignSummary", true, false) as Label
	var row := screen.find_child("CampaignSummaryRow", true, false) as Control
	assert_not_null(tag)
	screen.choose_difficulty(0)
	await get_tree().process_frame
	assert_false(tag.visible, "off: no word")
	assert_eq(line.text, EmbarkScreen.settings_line(screen.setup), "off: the line as before")
	assert_string_contains(line.tooltip_text, "Ironman: off")
	screen.choose_ironman(true)
	await get_tree().process_frame
	assert_true(tag.visible, "on: the word")
	assert_eq(tag.text, EmbarkScreen.IRONMAN_WORD)
	assert_eq(tag.get_theme_color(&"font_color"), EmbarkScreen.IRONMAN_INK, "in red")
	assert_string_contains(line.text, "One life", "the final battle One life")
	assert_string_contains(line.tooltip_text, "Ironman: on")
	assert_eq(tag.tooltip_text, line.tooltip_text, "the word shows the same tooltip")
	assert_true(line.size.x > 0.0, "the line laid out")
	assert_almost_eq(tag.position.x + tag.size.x, line.position.x, 0.5, "the word, then the line")
	assert_almost_eq(tag.position.x, row.size.x - (line.position.x + line.size.x), 1.0, "centred together")
	assert_true(Rect2(Vector2.ZERO, row.size).encloses(Rect2(line.position, line.size)), "the line in its row")
	assert_eq(row.get_combined_minimum_size().x, 0.0, "the line never widens the column")
	screen.ironman_button.button_pressed = false
	await get_tree().process_frame
	assert_false(tag.visible, "the button turns the word off")
	assert_string_contains(line.tooltip_text, "Ironman: off")
	AdventureSetup.forget()


func test_the_hall_shows_the_fallen() -> void:
	var player := _player()
	player.autosave()
	Ironman.fall(player, "no ante")
	var pane := HallOfFamePane.new()
	add_child_autofree(pane)
	await get_tree().process_frame
	var door := pane.find_child("Choice_fallen", true, false) as Button
	assert_not_null(door, "the fallen list's door, while it has a line")
	door.pressed.emit()
	assert_true(pane.showing_fallen)
	var line := pane.find_child("Line_1", true, false)
	assert_not_null(line)
	var words := line.find_children("*", "Label", true, false).map(func(l: Label) -> String: return l.text)
	assert_has(words, "Iron Hero")
	assert_has(words, "No card to stake")
	assert_has(words, "Wizard · Ironman")


# ----------------------------------------- the bug campaign of 2026-12-06 --

func test_an_island_duel_lost_with_its_plugin_gone_is_counted() -> void:
	var player := _player()
	var world := StubWorld.new()
	world.player = player
	add_child_autofree(world)
	Ironman.begin_duel(player, {"kind": IronmanDuels.REGION, "id": "no_such_plugin"}, IronmanDuels.save_of(world))
	var read := AdventurePlayer.load_from(_path(player))
	world.player = read
	IronmanDuels.settle(world, read)
	assert_eq(read.duel_record()["lost"], 1, "counted, its plugin gone")


func test_a_won_adventure_does_not_fall() -> void:
	var player := _player()
	player.autosave()
	player.ended = AdventurePlayer.ENDED_WON
	Ironman.fall(player, "no ante")
	assert_true(FileAccess.file_exists(_path(player)), "the won adventure's save kept")
	assert_eq(HallOfFame.fallen(), [], "its hero not among the Fallen")


func test_a_duel_left_for_the_menu_is_no_longer_held() -> void:
	Ironman.duel_held = true
	var host := WorldDuels.new()
	add_child_autofree(host)
	host._to_menu()
	assert_false(Ironman.duel_held)
