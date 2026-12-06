extends GutTest
## IRONMAN'S OPEN WIN REOPENED ON THE WORLD SCREEN (the owner, 2026-12-06:
## "Ironman - yes reopen fix!"): a meeting's win whose question waited opens
## over the world at its question, holds the world like any meeting, and its
## answer ends the meeting as a win — the creature's slot spent, the game
## saved; a castle's wizard beaten offers his three picks over the world,
## which holds it as his board did, and taking them leads out of the
## castle. [WorldScreen.reopen_meeting], [WorldScreen.reopen_castle_win].

const SAVES := "user://adventure_tests_ironman_reopen_ui"

var viewport: SubViewport
var screen: WorldScreen


func before_each() -> void:
	AdventurePlayer.saves_folder = SAVES
	var setup := AdventureSetup.new()
	setup.player_name = "Ilse"
	setup.color = "white"
	setup.difficulty = 3
	setup.walker = "female"
	setup.seed_text = "12345"
	setup.ironman = true
	viewport = SubViewport.new()
	viewport.size = Vector2i(1280, 800)
	viewport.gui_disable_input = false
	add_child_autofree(viewport)
	screen = WorldScreen.new()
	screen.record = setup.resolve({})
	viewport.add_child(screen)
	await _frames(3)
	screen.set_process(false)


func after_each() -> void:
	AdventurePlayer.finish_saves()
	AdventurePlayer.later_forced = -1
	var dir := DirAccess.open(SAVES)
	if dir != null:
		for file_name in dir.get_files():
			dir.remove(file_name)
		DirAccess.remove_absolute(SAVES)
	AdventurePlayer.saves_folder = AdventurePlayer.SAVES_FOLDER


func _frames(count := 2) -> void:
	for i in count:
		await get_tree().process_frame


func _names() -> Array:
	return screen.player.cards.map(func(c: Dictionary) -> String: return String(c["card"]))


func test_a_meeting_s_open_win_reopens_at_its_question_and_ends_as_a_win() -> void:
	var player := screen.player
	assert_true(Ironman.on(player))
	var slot := 3
	var row := CreatureBook.pick(MsvcRandom.new(9), 5, 4)
	var at := player.position + Vector2i(8, 0)
	player.monsters = [{"slot": slot, "kind": "creature", "creature": row, "x": at.x, "y": at.y, "color": 5,
		"heading": 7, "frame": 0}]
	var spoils := {"result": EncounterPane.WON, "row": row, "color": 5, "cards": ["Serra Angel"],
		"rarities": [3], "heights": [4], "picks": [0], "hint": 0,
		"plaque": {"name": "A castle", "cards": "", "clue": "(first clue)"}, "asks": true, "took": "",
		"words": ["Ha!"]}
	var record := {"kind": IronmanDuels.MEETING, "slot": slot, "row": row, "color": 5, "special": false,
		"strength": CreatureBook.strength(row), "hero_ante": [], "hero_ante_at": [],
		"outcome": str(EncounterPane.WON), "open": {"spoils": spoils}}
	assert_true(screen.reopen_meeting(record))
	assert_true(screen.meeting(), "the meeting holds the world")
	assert_true(screen.modal())
	var pane := screen._meeting as EncounterPane
	await _frames(2)
	assert_eq(pane.step, "cards", "at its question")
	pane.choose("cards")
	assert_true("Serra Angel" in _names(), "the card taken")
	for i in 12:
		if not screen.meeting():
			break
		pane.choose("go")
		await _frames(1)
	await _frames(2)
	assert_false(screen.meeting(), "the meeting over")
	var spent := WorldLairs.held_in(player, slot)
	assert_false(WorldCreatures.is_creature(spent), "the creature's slot spent as a win")


func test_a_castle_s_picks_reopen_over_the_world_and_lead_out() -> void:
	var player := screen.player
	var index := 0
	var won := CastleWin.beat(player, index)
	assert_false(bool(won["already"]))
	var place := {"kind": "castle", "slot": -1}
	assert_true(screen.reopen_castle_win(won, {"beaten": true, "booted": false}, place, index))
	assert_true(screen.on_board(), "the picks hold the world as the board did")
	assert_true(screen.modal())
	var pane := screen._board as CastleWinPane
	await _frames(2)
	var heard: Array = []
	pane.finished.connect(func(picked: Array[String]) -> void: heard.append(picked))
	var offered := CastleWin.offered(player, [], 1)
	assert_gt(offered.size(), 3)
	for i in 3:
		CastleWin.take(player, offered[i])
	pane.finished.emit(offered.slice(0, 3) as Array[String])
	await _frames(3)
	assert_false(screen.on_board(), "out of the castle")
	assert_true("black" in player.defeated_wizards)
	for i in 3:
		assert_true(String(offered[i]) in _names(), "the picks kept")
	assert_false(screen.reopen_castle_win(CastleWin.beat(player, index), {"beaten": true}, place, index),
		"a wizard beaten before offers no picks")
