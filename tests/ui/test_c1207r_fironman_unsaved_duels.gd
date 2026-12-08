extends GutTest
## THE ROBUSTNESS CAMPAIGN OF 2026-12-07 (fironman), on a real Ironman world
## screen whose save file refuses writes (read-only: a full disk, a file
## another program holds):
##  - R1: AN IRONMAN DUEL WHOSE MARK COULD NOT BE WRITTEN IS NOT DEALT — a
##    meeting's (its save at once and on the worker), a riddle's answer, a
##    lair's, a ruled town's and a dungeon room's: no card played, the mark
##    cleared in memory, the player back at the choices the duel came from,
##    and "The adventure could not be saved." said there. Written again, the
##    duel is dealt as ever. (It was dealt all the same, the words on the
##    hidden panel, and its loss undone by the next start.)
##  - R6: the Load screen's Ironman save says it could not be written, over
##    the Load screen, as every other world save says it.

const SAVES := "user://adventure_tests_c1207r_fironman_unsaved"
## The Hall of Fame in a folder of its own, cleared whole: its `.bak` too.
const HALL := "user://adventure_tests_c1207r_fironman_unsaved_hall"
const READ_ONLY := 292   # 0444
const WRITABLE := 420    # 0644

var viewport: SubViewport
var screen: WorldScreen


func before_each() -> void:
	AdventurePlayer.saves_folder = SAVES
	RuledTowns.forget()
	_clear()
	HallOfFame.file = HALL + "/hall_of_fame.json"
	var setup := AdventureSetup.new()
	setup.player_name = "Iron Unsaved"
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
	# The adventure's save there to be locked (the Embark writes it first).
	assert_ne(screen.autosave(), "", "control: the adventure saved")
	AdventurePlayer.finish_saves()


func after_each() -> void:
	_lock(false)
	await _frames(2)
	AdventurePlayer.finish_saves()
	AdventurePlayer.later_forced = -1
	_clear()
	DirAccess.remove_absolute(SAVES)
	DirAccess.remove_absolute(HALL)
	AdventurePlayer.saves_folder = AdventurePlayer.SAVES_FOLDER
	HallOfFame.file = HallOfFame.FILE
	RuledTowns.forget()
	Ironman.duel_held = false
	DungeonView.frame_seconds = DungeonView.FRAME_SECONDS
	TileReveal.forced = -1


func _clear() -> void:
	for folder in [SAVES, HALL]:
		var dir := DirAccess.open(folder)
		if dir != null:
			for file_name in dir.get_files():
				FileAccess.set_unix_permissions(ProjectSettings.globalize_path(folder.path_join(file_name)), WRITABLE)
				dir.remove(file_name)


func _frames(count := 2) -> void:
	for i in count:
		await get_tree().process_frame


## The world's save made read-only ([param locked]) or writable again.
func _lock(locked := true) -> void:
	if screen == null or not is_instance_valid(screen) or screen.player == null:
		return
	var path := screen.player.save_path(AdventurePlayer.AUTOSAVE)
	if locked:
		assert_true(FileAccess.file_exists(path), "control: the save there to lock")
	if FileAccess.file_exists(path):
		FileAccess.set_unix_permissions(ProjectSettings.globalize_path(path), READ_ONLY if locked else WRITABLE)


func _mark_on_disk() -> Dictionary:
	AdventurePlayer.forget_saves()
	var read := AdventurePlayer.load_from(screen.player.save_path(AdventurePlayer.AUTOSAVE))
	return read.duel_under_way if read != null else {}


## The world held by no duel, and no mark: what a duel not dealt leaves.
func _no_duel(what: String) -> void:
	assert_null(screen.get_node_or_null("WorldDuel"), "%s: no duel dealt" % what)
	assert_eq(screen.player.duel_under_way, {}, "%s: the mark cleared in memory" % what)
	assert_false(Ironman.duel_held, "%s: no duel held" % what)
	assert_eq(_mark_on_disk(), {}, "%s: none on disk" % what)


## A creature that gives spoils, beside the hero, in roaming slot [param slot].
func _creature(slot: int, seed_value: int) -> void:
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


## The meeting's Duel taken (its Fight after the special words).
func _deal(pane: EncounterPane) -> void:
	if pane.step == "special":
		pane.choose("fight")
	else:
		pane.choose("duel")
		if pane.duel_host() == null and pane.step == "special":
			pane.choose("fight")
	await _frames(2)


# ------------------------------------------------------------- a meeting --

func test_r1_a_meeting_s_duel_not_saved_is_not_dealt() -> void:
	for on_worker in [false, true]:
		AdventurePlayer.later_forced = 1 if on_worker else 0
		_creature(3, 11)
		var pane := screen.meet_creature(3) as EncounterPane
		assert_not_null(pane, "control: the meeting opened")
		if pane == null:
			return
		await _frames(2)
		AdventurePlayer.finish_saves()
		var cards := screen.player.cards.size()
		_lock()
		await _deal(pane)
		var where := "a meeting (on the worker: %s)" % on_worker
		_no_duel(where)
		assert_null(pane.duel_host())
		assert_true(pane.visible, "%s: the meeting stays" % where)
		assert_true(pane.step in ["meeting", "special"], "%s: at the choices it came from (%s)" % [where, pane.step])
		assert_true(pane.choice_ids().has("duel") or pane.choice_ids().has("fight"), "%s: Duel again" % where)
		assert_eq(pane.note(), WorldScreen.UNSAVED, "%s: said under the choices" % where)
		assert_eq(pane.note(), "The adventure could not be saved.")
		assert_eq(screen.player.cards.size(), cards, "%s: no card lost" % where)
		# Written again: dealt as ever, its mark on disk first.
		_lock(false)
		await _deal(pane)
		var host := pane.duel_host()
		assert_not_null(host, "%s: written, the duel is dealt" % where)
		assert_eq(String(_mark_on_disk().get("kind", "")), IronmanDuels.MEETING)
		if host == null:
			return
		host.concede()
		await _frames(3)
		pane.close_out()
		await _frames(3)


func test_r1_a_riddle_s_answer_is_not_taken_when_its_mark_was_not_saved() -> void:
	for on_worker in [true, false]:
		AdventurePlayer.later_forced = 1 if on_worker else 0
		_creature(3, 31)
		var pane := screen.meet_creature(3) as EncounterPane
		assert_not_null(pane)
		if pane == null:
			return
		await _frames(2)
		AdventurePlayer.finish_saves()
		var cards := screen.player.cards.size()
		_lock()
		pane.choose("riddle")
		assert_eq(pane.step, "riddle", "control: a riddle asked")
		var asked: Dictionary = pane.meeting.get("riddle", {})
		var wrong := -1
		for i in (asked.get("answers", []) as Array).size():
			if not CardRiddle.correct(asked, i):
				wrong = i
				break
		pane.answer(wrong)
		await _frames(2)
		var where := "a riddle (on the worker: %s)" % on_worker
		_no_duel(where)
		assert_eq(pane.step, "meeting", "%s: the meeting's choices again" % where)
		assert_false(pane.meeting.has("riddle"), "%s: the riddle asked goes" % where)
		assert_eq(pane.note(), WorldScreen.UNSAVED, where)
		assert_eq(screen.player.cards.size(), cards, "%s: the answer not taken, the stake kept" % where)
		# Written again: another riddle, its answer taken as ever.
		_lock(false)
		pane.choose("riddle")
		assert_eq(pane.step, "riddle")
		var again: Dictionary = pane.meeting.get("riddle", {})
		var right := 0
		for i in (again.get("answers", []) as Array).size():
			if CardRiddle.correct(again, i):
				right = i
				break
		pane.answer(right)
		assert_eq(pane.step, "verdict", "%s: written, the answer is taken" % where)
		pane.choose("go")
		await _frames(3)
		assert_false(screen.meeting(), "control: the meeting over")


# ---------------------------------------------------------------- a lair --

func _lair() -> LairPane:
	var event := {"slot": 1, "color": 1, "event": LairEvent.SULTAN, "name": LairEvent.NAMES[LairEvent.SULTAN],
		"reward": "", "lair_rare": "", "oasis": -1}
	var pane := LairPane.new()
	pane.player = screen.player
	pane.event = event
	pane.place = LairPane.place_of(event)
	screen._visit = pane
	screen.add_child(pane)
	PaneStyle.centre(pane)
	screen._lair_done = screen._left_lair.bind(1)
	pane.left.connect(screen._lair_done, WorldScreen.CLOSING)
	screen._hold()
	await _frames(2)
	return pane


func test_r1_a_lair_s_duel_not_saved_is_not_dealt() -> void:
	var pane: LairPane = await _lair()
	assert_eq(pane.duel_step, "offer", "control: the duel offered")
	var choices: Array = pane.place.get("actions", []).duplicate(true)
	_lock()
	pane.choose("lair_duel")
	await _frames(3)
	_no_duel("a lair")
	assert_null(pane.duel_host())
	assert_eq(pane.duel_step, "offer", "a lair: Leave quietly or Duel again")
	assert_eq(pane.place.get("actions", []), choices, "a lair: the same choices")
	assert_true(pane.visible)
	assert_eq(pane.note(), WorldScreen.UNSAVED)
	_lock(false)
	pane.choose("lair_duel")
	await _frames(3)
	var host := pane.duel_host()
	assert_not_null(host, "written, the lair's duel is dealt")
	assert_eq(String(_mark_on_disk().get("kind", "")), IronmanDuels.LAIR)
	if host != null:
		host.concede()
		await _frames(3)


# --------------------------------------------------------- a ruled town --

func test_r1_a_ruled_town_s_duel_not_saved_is_not_dealt() -> void:
	screen.player.monsters = [] as Array
	var town := -1
	for slot in screen.world.sites.size():
		if int(screen.world.sites[slot]["type"]) == ShandalarWorld.TOWN:
			town = slot
			break
	assert_gt(town, -1, "control: a town")
	TownStatus.take(screen.world, town, 4)
	var tile := Quests.site_tile(screen.world, town)
	var pane := screen.visit(tile)
	await _frames(2)
	assert_not_null(pane)
	if pane == null:
		return
	var entry: Dictionary = pane.ruled.duplicate(true)
	assert_gt(int(entry.get("row", 0)), 0, "control: a creature to duel")
	var dice := screen.player.dice
	_lock()
	pane.choose("duel")
	await _frames(4)
	_no_duel("a ruled town")
	assert_false(screen.meeting(), "a ruled town: its duel's pane gone")
	var again := screen._visit
	assert_not_null(again, "a ruled town: the town's pane again")
	if again == null:
		return
	assert_eq(String(again.place.get("kind", "")), "ruled")
	assert_eq(int(again.ruled.get("row", 0)), int(entry["row"]), "the same creature")
	assert_eq(again.ruled.get("creature_ante"), entry.get("creature_ante"), "the same stake")
	assert_eq(screen.player.dice, dice, "the minion's draw undone")
	assert_true(again.place.get("actions", []).any(func(action: Array) -> bool: return action[0] == "duel"),
		"Duel again")
	assert_eq(again.note(), WorldScreen.UNSAVED)
	_lock(false)
	again.choose("duel")
	await _frames(4)
	var duel := screen.find_child("RuledTownPane", true, false) as RuledTownPane
	assert_not_null(duel, "written, the town's duel")
	var host := duel.duel_host() if duel != null else null
	assert_not_null(host, "is dealt")
	assert_eq(String(_mark_on_disk().get("kind", "")), IronmanDuels.RULED)
	if host != null:
		assert_eq(int(duel.meeting.get("row", 0)), int(entry["row"]), "against the same creature")
		host.concede()
		await _frames(3)


# ------------------------------------------------------- a dungeon's room --

func _plant(pane: DungeonPane, event: int) -> int:
	var board := pane.board
	for way in [1, 3, 7, 5]:
		var to: Vector2i = board.hero + DungeonBoard.STEPS[way]
		if board.is_open(to) and to != DungeonBoard.ENTRANCE:
			board.cells[to.x * DungeonBoard.HEIGHT + to.y] = DungeonBoard.OPEN | DungeonBoard.SEEN \
				| (event << DungeonBoard.EVENT_SHIFT)
			return way
	return 0


func test_r1_a_room_s_duel_not_saved_is_not_dealt() -> void:
	DungeonView.frame_seconds = 0.0
	TileReveal.forced = 0
	screen.player.monsters = [] as Array
	screen.world.encounters[8]["clues"] = WorldClues.RULES | WorldClues.CREATURES
	screen._enter_board({"kind": "dungeon", "slot": 8})
	await _frames(3)
	var pane := screen._board as DungeonPane
	assert_not_null(pane, "control: the board")
	if pane == null:
		return
	if pane.step == "first":
		pane.choose("go")
		await _frames()
	AdventurePlayer.finish_saves()
	pane.move(_plant(pane, 3))
	await _frames(3)
	var over := pane.over_pane() as RoomDuelPane
	assert_not_null(over, "control: what is at stake")
	if over == null:
		return
	_lock()
	over.choose(RoomDuelPane.DUEL)
	await _frames(3)
	_no_duel("a room")
	assert_null(pane.duel_host())
	assert_eq(pane.step, "room", "a room: at its stake again")
	var again := pane.over_pane() as RoomDuelPane
	assert_not_null(again, "a room: what is at stake, again")
	if again == null:
		return
	assert_true(again.note().ends_with(WorldScreen.UNSAVED), again.note())
	_lock(false)
	again.choose(RoomDuelPane.DUEL)
	await _frames(3)
	var host := pane.duel_host()
	assert_not_null(host, "written, the room's duel is dealt")
	assert_eq(String(_mark_on_disk().get("kind", "")), IronmanDuels.ROOM)
	if host != null:
		host.concede()
		await _frames(3)


# ---------------------------------------------------------- R6: the Load --

func test_r6_the_load_screen_s_ironman_save_says_it_was_not_written() -> void:
	for on_worker in [false, true]:
		AdventurePlayer.later_forced = 1 if on_worker else 0
		_lock()
		var load_screen := screen.open_load()
		assert_not_null(load_screen, "control: the Load screen")
		await _frames(3)
		AdventurePlayer.finish_saves()
		var notice := screen.find_child("QuickSaveNotice", true, false) as Label
		assert_not_null(notice, "said (on the worker: %s)" % on_worker)
		if notice != null:
			assert_eq(notice.text, WorldScreen.UNSAVED)
			assert_true(notice.is_visible_in_tree(), "over the Load screen")
			notice.hide()
		_lock(false)
		if load_screen != null:
			load_screen.queue_free()
		await _frames(3)
	# Written: nothing said.
	screen.open_load()
	await _frames(3)
	AdventurePlayer.finish_saves()
	var quiet := screen.find_child("QuickSaveNotice", true, false) as Label
	assert_true(quiet == null or not quiet.visible, "a save written says nothing")
