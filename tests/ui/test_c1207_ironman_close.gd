extends GutTest
## IRONMAN ON THE WORLD SCREEN (bug campaign 2026-12-07, ironman 1-4), with a
## real world, meeting, castle board and held duel, each save taken up again
## as Continue takes it ([method LoadAdventureScreen.open_save]):
##  1. the window closed at a won meeting's open question leaves it open: the
##     load asks it again, as after a crash (it answered it: the cards);
##  2. the duel's "Return to main menu" question says the duel left is lost
##     (it promised the save before it);
##  3. a riddle answered wrong is not undone by closing the game, nor one left
##     unanswered; a plain adventure as before;
##  4. a duel won and left on its End of Duel window keeps its win after a
##     crash (it was settled as lost), and is applied once.

const SAVES := "user://adventure_tests_c1207_ironman_close"

var viewport: SubViewport
var screen: WorldScreen
var other: SubViewport


func before_each() -> void:
	AdventurePlayer.saves_folder = SAVES
	_clear()
	var setup := AdventureSetup.new()
	setup.player_name = "Iron Close"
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
	await _frames(2)
	AdventurePlayer.finish_saves()
	_clear()
	DirAccess.remove_absolute(SAVES)
	AdventurePlayer.saves_folder = AdventurePlayer.SAVES_FOLDER
	Ironman.duel_held = false
	DungeonView.frame_seconds = DungeonView.FRAME_SECONDS
	TileReveal.forced = -1


func _clear() -> void:
	var dir := DirAccess.open(SAVES)
	if dir != null:
		for file_name in dir.get_files():
			dir.remove(file_name)


func _frames(count := 2) -> void:
	for i in count:
		await get_tree().process_frame


## A creature that gives spoils, beside the hero, in roaming slot [param slot].
func _creature(slot: int, seed_value: int) -> int:
	var player := screen.player
	var row := 0
	var dice := MsvcRandom.new(seed_value)
	for i in 50:
		row = CreatureBook.pick(dice, 2, 8)
		if CreatureBook.gives_spoils(row):
			break
	var at := player.position + Vector2i(8, 0)
	player.monsters = [{"slot": slot, "kind": "creature", "creature": row, "x": at.x, "y": at.y, "color": 2,
		"heading": 7, "frame": 0}]
	return row


## The meeting's duel dealt over the world, the hero's ante staked.
func _to_duel(slot: int) -> EncounterPane:
	var pane := screen.meet_creature(slot) as EncounterPane
	assert_not_null(pane, "control: the meeting opened")
	if pane == null:
		return null
	await _frames(2)
	pane.choose("duel")
	await _frames(2)
	if pane.step == "special":
		pane.choose("fight")
		await _frames(2)
	return pane


## The duel over — seat [param loser] conceded — with its End of Duel window
## still up: headless the duel closes itself as it ends, so that is unhooked.
func _end_of_duel(host: WorldDuels, loser: int) -> void:
	if host.duel.duel_closed.is_connected(host._closed):
		host.duel.duel_closed.disconnect(host._closed)
	host.duel.game.concede(loser)


## The save at [param path] taken up as Continue does, in a viewport of its own.
func _take_up(path: String) -> WorldScreen:
	var refusal: Array[String] = []
	var world := LoadAdventureScreen.open_save(path, refusal)
	assert_eq(refusal, [] as Array[String], "the save opens")
	if world == null:
		return null
	other = SubViewport.new()
	other.size = Vector2i(1280, 800)
	add_child_autofree(other)
	other.add_child(world)
	await _frames(3)
	world.set_process(false)
	return world


## A copy of the save as it is now: what a crash would leave.
func _crash_image(name: String) -> String:
	AdventurePlayer.finish_saves()
	var path := SAVES.path_join(name)
	var out := FileAccess.open(path, FileAccess.WRITE)
	out.store_buffer(FileAccess.get_file_as_bytes(screen.player.save_path(AdventurePlayer.AUTOSAVE)))
	out.close()
	return path


func _mark_in(path: String) -> Dictionary:
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	var hero: Variant = (data as Dictionary).get("hero") if data is Dictionary else null
	var mark: Variant = (hero as Dictionary).get("duel_under_way", {}) if hero is Dictionary else {}
	return mark if mark is Dictionary else {}


func _put_away(world: WorldScreen) -> void:
	if world != null:
		world.queue_free()
	if other != null:
		other.queue_free()
		other = null
	await _frames(2)


# ------------------------------------------------ 1: the question kept open --

## Ironman 1: before, the window's close (or Pause > Quit) took the cards for
## the player and the load asked nothing; a crash at the same moment asked
## again.
func test_the_window_closed_at_an_open_question_leaves_it_to_be_asked_again() -> void:
	var asked := false
	for attempt in 6:
		var slot := 3
		_creature(slot, 11 + attempt)
		var pane: EncounterPane = await _to_duel(slot)
		if pane == null:
			return
		var host := pane.duel_host()
		_end_of_duel(host, 1)
		host.finish_over()
		await _frames(2)
		if not pane.choice_waits():
			pane.close_out()
			await _frames(2)
			continue
		asked = true
		var cards_before := screen.player.cards.size()
		screen.notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
		AdventurePlayer.finish_saves()
		assert_true(screen.meeting(), "the question stays up: nothing chosen for the player")
		assert_eq(screen.player.cards.size(), cards_before, "no card taken by the close")
		var path := screen.player.save_path(AdventurePlayer.AUTOSAVE)
		assert_true(_mark_in(path).get("open") is Dictionary, "the save keeps what waits")
		var taken: WorldScreen = await _take_up(path)
		assert_not_null(taken)
		if taken != null:
			assert_true(taken.meeting(), "the load asks it again")
			assert_true((taken._meeting as EncounterPane).choice_waits(), "at the question")
			assert_eq(taken.player.cards.size(), cards_before, "nothing taken before it is answered")
		await _put_away(taken)
		break
	assert_true(asked, "control: a win with its question open was reached")


# ------------------------------------------------------- 2: the words --

## Ironman 2: the meeting's and the castle room's "Return to main menu"
## question said the duel was not saved and the adventure went back; the
## load settles it as lost.
func test_the_menu_question_under_ironman_says_the_duel_left_is_lost() -> void:
	var slot := 3
	_creature(slot, 21)
	var pane: EncounterPane = await _to_duel(slot)
	if pane == null:
		return
	var host := pane.duel_host()
	assert_eq(host.duel.menu_question, WorldDuels.MENU_IRONMAN)
	assert_eq(host.duel.menu_question,
		"Return to the main menu? Under Ironman, leaving the duel counts as a loss: your ante is lost.")
	assert_eq(host.duel.quit_question,
		"Quit the game? Under Ironman, leaving the duel counts as a loss: your ante is lost.", "Pause > Quit's words")
	assert_eq(WorldDuels.quit_words("Leave? A plugin's own words."), "", "words not opening so are asked as they are")
	host.concede()
	await _frames(2)
	pane.close_out()
	await _frames(2)
	# Not Ironman: the words as before.
	screen.player.ironman = false
	_creature(slot, 21)
	pane = await _to_duel(slot)
	host = pane.duel_host()
	assert_eq(host.duel.menu_question, WorldDuels.MENU % CreatureBook.name_of(int(pane.meeting["row"])),
		"a plain adventure as before")
	host.concede()
	await _frames(2)
	pane.close_out()
	await _frames(2)


func _plant(pane: DungeonPane, event: int) -> int:
	var board := pane.board
	for way in [1, 3, 7, 5]:
		var to: Vector2i = board.hero + DungeonBoard.STEPS[way]
		if board.is_open(to) and to != DungeonBoard.ENTRANCE:
			board.cells[to.x * DungeonBoard.HEIGHT + to.y] = DungeonBoard.OPEN | DungeonBoard.SEEN \
				| (event << DungeonBoard.EVENT_SHIFT)
			return way
	return 0


func test_a_castle_room_s_question_under_ironman_says_thrown_out_and_the_siege() -> void:
	var player := screen.player
	assert_eq(player.difficulty, DungeonDoors.RETALIATING, "control: Wizard")
	var site := CastleWin.castle_site(screen.world, 0)
	DungeonView.frame_seconds = 0.0
	TileReveal.forced = 0
	screen._enter_board({"kind": "castle", "slot": site})
	await _frames(3)
	var pane := screen._board as DungeonPane
	assert_not_null(pane)
	if pane == null:
		return
	if pane.step == "first":
		pane.choose("go")
		await _frames()
	pane.move(_plant(pane, 3))
	await _frames(3)
	if pane.over_pane() == null:
		fail_test("no room pane")
		return
	pane.over_pane().emit_signal("chosen", RoomDuelPane.DUEL)
	await _frames(3)
	var host := pane.duel_host()
	assert_not_null(host)
	if host == null:
		return
	var expected := DungeonPane.MENU_IRONMAN % pane.board.title() + " " \
		+ DungeonPane.LEAVE_SIEGE % WorldNames.WIZARDS[clampi(pane.board.index, 0, 4)]
	assert_eq(host.duel.menu_question, expected)
	assert_eq(host.duel.quit_question, "Quit the game?" + expected.trim_prefix("Return to the main menu?"))
	gut.p("castle room, Ironman: %s" % host.duel.menu_question)
	player.ironman = false
	assert_eq(pane.menu_words(), DungeonPane.MENU % pane.board.title(), "a plain adventure as before")
	player.ironman = true
	host.concede()
	await _frames(3)


# ------------------------------------------------------- 3: the riddle --

## A meeting at its riddle (the riddle offered or not, it is asked).
func _at_riddle(slot: int) -> EncounterPane:
	_creature(slot, 31)
	var pane := screen.meet_creature(slot) as EncounterPane
	assert_not_null(pane)
	if pane == null:
		return null
	await _frames(2)
	pane.choose("riddle")
	assert_eq(pane.step, "riddle", "control: a riddle asked")
	return pane


func _wrong(pane: EncounterPane) -> int:
	var asked: Dictionary = pane.meeting.get("riddle", {})
	for i in (asked.get("answers", []) as Array).size():
		if not CardRiddle.correct(asked, i):
			return i
	return -1


## Ironman 3: before, the stake came back with the close and the same riddle
## was asked again, its answer known.
func test_a_riddle_answered_wrong_is_not_undone_by_closing() -> void:
	var slot := 3
	var pane: EncounterPane = await _at_riddle(slot)
	if pane == null:
		return
	var owned := screen.player.cards.size()
	var staked: Array = pane.meeting.get("hero_ante", [])
	pane.answer(_wrong(pane))
	assert_eq(screen.player.cards.size(), owned - staked.size(), "control: the stake lost in play")
	screen.notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	AdventurePlayer.finish_saves()
	var taken: WorldScreen = await _take_up(screen.player.save_path(AdventurePlayer.AUTOSAVE))
	assert_not_null(taken)
	if taken == null:
		return
	assert_eq(taken.player.cards.size(), owned - staked.size(), "the stake stays lost")
	assert_false(WorldCreatures.is_creature(WorldLairs.held_in(taken.player, slot)), "the creature gone")
	assert_eq(taken.player.duel_under_way, {}, "settled once")
	await _put_away(taken)


func test_a_riddle_left_unanswered_counts_as_answered_wrong() -> void:
	var slot := 3
	var pane: EncounterPane = await _at_riddle(slot)
	if pane == null:
		return
	var owned := screen.player.cards.size()
	var staked: Array = pane.meeting.get("hero_ante", [])
	assert_false(staked.is_empty(), "control: a card staked")
	screen.notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	AdventurePlayer.finish_saves()
	assert_true(_mark_in(screen.player.save_path(AdventurePlayer.AUTOSAVE)).get("riddle", false) == true,
		"the riddle marked in the save as it was asked")
	var taken: WorldScreen = await _take_up(screen.player.save_path(AdventurePlayer.AUTOSAVE))
	if taken == null:
		return
	assert_eq(taken.player.cards.size(), owned - staked.size(), "the stake lost")
	assert_false(taken.meeting(), "nothing asked again")
	assert_false(WorldCreatures.is_creature(WorldLairs.held_in(taken.player, slot)), "the creature gone")
	var said: Array = taken.player.journal.slice(-2).map(func(row: Dictionary) -> String: return String(row["text"]))
	assert_eq(said.size(), 2)
	assert_eq(said.front(), Ironman.RIDDLE_LOST)
	assert_string_starts_with(String(said.back()), "Lost to the ", "and the card (issue #60)")
	assert_string_ends_with(String(said.back()), ", ".join(PackedStringArray(staked)))
	await _put_away(taken)


func test_a_plain_adventure_s_riddle_is_as_before() -> void:
	screen.player.ironman = false
	var slot := 3
	var pane: EncounterPane = await _at_riddle(slot)
	if pane == null:
		return
	var owned := screen.player.cards.size()
	assert_eq(screen.player.duel_under_way, {}, "nothing marked")
	pane.answer(_wrong(pane))
	screen.notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	AdventurePlayer.finish_saves()
	var read := AdventurePlayer.load_from(screen.player.save_path(AdventurePlayer.AUTOSAVE))
	assert_eq(read.cards.size(), owned, "ruling 4: the save before the meeting stands")


# ------------------------------------------- 4: a duel decided, then a crash --

## Ironman 4: before, nothing of the win was written until End of Duel was
## closed, and a crash there settled the won duel as lost.
func test_a_duel_won_on_its_end_of_duel_window_keeps_its_win_after_a_crash() -> void:
	var slot := 3
	_creature(slot, 41)
	var pane: EncounterPane = await _to_duel(slot)
	if pane == null:
		return
	var host := pane.duel_host()
	var owned := screen.player.cards.size()
	var wins := screen.player.journal.filter(func(e: Dictionary) -> bool: return bool(e.get("won", false))).size()
	_end_of_duel(host, 1)
	await _frames(2)
	assert_true(host.duel.game.game_over, "control: End of Duel up")
	assert_eq(host.duel.quit_question, "", "over: Quit asks nothing of a duel decided")
	var crash := _crash_image("crash_eod.json")
	var mark := _mark_in(crash)
	assert_true(mark.get("decided") is Dictionary, "the result kept in the save as the duel ends")
	assert_false(mark.has("outcome"), "nothing of it applied yet")
	assert_eq(screen.player.cards.size(), owned, "nothing applied in play either")
	# The crash image taken up: the win, not a loss.
	var taken: WorldScreen = await _take_up(crash)
	assert_not_null(taken)
	if taken == null:
		return
	var crashed_cards := taken.player.cards.size()
	assert_true(crashed_cards >= owned, "the stake kept: no loss")
	var won_entries := taken.player.journal.filter(func(e: Dictionary) -> bool: return bool(e.get("won", false)))
	assert_eq(won_entries.size(), wins + 1, "the win in the journal, once")
	assert_eq(taken.player.duel_under_way, {}, "the mark gone")
	gut.p("crash on End of Duel: cards %d -> %d, question asked again %s" % [owned, crashed_cards, taken.meeting()])
	if taken.meeting():
		# Its question asked again; answered, the cards taken.
		var again := taken._meeting as EncounterPane
		assert_true(again.choice_waits())
		again.choose("cards")
		crashed_cards = taken.player.cards.size()
	await _put_away(taken)
	# The window closed normally instead: applied once, the same win.
	host.finish_over()
	await _frames(2)
	if pane.choice_waits():
		pane.choose("cards")
	assert_eq(screen.player.cards.size(), crashed_cards, "the same result as the crash's, applied once")
	var saved := _mark_in(screen.player.save_path(AdventurePlayer.AUTOSAVE))
	assert_false(saved.has("decided"), "applied: the decided report gone from the save")
