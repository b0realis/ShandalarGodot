extends GutTest
## IRONMAN'S SAVES OFF THE FRAME (smoothness campaign 2026-12-07, ironsave:
## smoothadv 1, smoothduel 1) on a real world screen, saves on a worker as
## on a desktop: the four Ironman moments of a won meeting (the duel begun,
## decided, its result applied, its question answered) and a riddle asked
## and answered each hand the adventure to the save's worker ([method
## WorldScreen.autosave_later]) — no whole save on the drawing thread (each
## was one: 14–55 ms with a big hero). Ironman's guarantees kept: the duel's
## mark is on disk before the duel's first frame, a riddle's before its
## answer is taken; every read, list, leave, quit, load and close waits for
## the worker first and sees the newest save.

const SAVES := "user://adventure_tests_c1207s_ironsave"
const HALL := "user://adventure_tests_c1207s_ironsave_hall.json"
const ZIP := "user://adventure_tests_c1207s_ironsave.zip"


## The world screen with its saves at once counted (each a whole save on the
## drawing thread), and its end of the process heard instead of quitting.
class Counting extends WorldScreen:
	var at_once := 0
	var process_ends := 0
	var pending_at_end := true

	func _write_autosave() -> String:
		at_once += 1
		return super()

	func _end_process() -> void:
		pending_at_end = AdventurePlayer.saves_pending()
		process_ends += 1


var viewport: SubViewport
var screen: Counting
var other: SubViewport


func before_each() -> void:
	AdventurePlayer.saves_folder = SAVES
	HallOfFame.file = HALL
	_clear()
	AdventurePlayer.later_forced = 1
	var setup := AdventureSetup.new()
	setup.player_name = "Iron Saver"
	setup.color = "white"
	setup.difficulty = 3
	setup.walker = "female"
	setup.seed_text = "12345"
	setup.ironman = true
	viewport = SubViewport.new()
	viewport.size = Vector2i(1280, 800)
	viewport.gui_disable_input = false
	add_child_autofree(viewport)
	screen = Counting.new()
	screen.record = setup.resolve({})
	viewport.add_child(screen)
	await _frames(3)
	screen.set_process(false)
	AdventurePlayer.finish_saves()


func after_each() -> void:
	await _frames(2)
	AdventurePlayer.finish_saves()
	AdventurePlayer.later_forced = -1
	_clear()
	DirAccess.remove_absolute(SAVES)
	DirAccess.remove_absolute(HALL)
	DirAccess.remove_absolute(HALL + HallOfFame.BACKUP_TAIL)
	DirAccess.remove_absolute(ZIP)
	AdventurePlayer.saves_folder = AdventurePlayer.SAVES_FOLDER
	HallOfFame.file = HallOfFame.FILE
	Ironman.duel_held = false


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


## The save's mark as the file on disk holds it now — read without waiting
## for the worker.
func _mark_on_disk() -> Dictionary:
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(
		screen.player.save_path(AdventurePlayer.AUTOSAVE)))
	var hero: Variant = (data as Dictionary).get("hero") if data is Dictionary else null
	var mark: Variant = (hero as Dictionary).get("duel_under_way", {}) if hero is Dictionary else {}
	return mark if mark is Dictionary else {}


func _count_in(bytes: PackedByteArray) -> int:
	var data: Variant = JSON.parse_string(bytes.get_string_from_utf8())
	var hero: Variant = (data as Dictionary).get("hero") if data is Dictionary else null
	return int((hero as Dictionary).get("save_count", -1)) if hero is Dictionary else -1


## The save count of the autosave on disk now — read without waiting.
func _count_on_disk(path := "") -> int:
	if path == "":
		path = screen.player.save_path(AdventurePlayer.AUTOSAVE)
	return _count_in(FileAccess.get_file_as_bytes(path))


## A won question answered on the world at rest: an Ironman moment handed to
## the worker, not written yet.
func _handed_over() -> void:
	var record := {"kind": IronmanDuels.MEETING, "slot": 3, "row": 1, "color": 2, "special": false,
		"strength": 1, "hero_ante": [], "hero_ante_at": [], "outcome": str(EncounterPane.WON)}
	var handed := AdventurePlayer.saves_later
	var counted := screen.at_once
	Ironman.keep_result(screen.player, record, IronmanDuels.save_of(screen))
	assert_eq(screen.at_once, counted, "no save at once")
	assert_eq(AdventurePlayer.saves_later, handed + 1, "handed to the worker")


## A won meeting's duel up to its End of Duel window (seed [param seed_value]):
## the pane, or null.
func _duel_begun(slot: int, seed_value: int) -> EncounterPane:
	_creature(slot, seed_value)
	var pane := screen.meet_creature(slot) as EncounterPane
	assert_not_null(pane, "control: the meeting opened")
	if pane == null:
		return null
	await _frames(2)
	AdventurePlayer.finish_saves()
	var counted := screen.at_once
	var handed := AdventurePlayer.saves_later
	pane.choose("duel")
	if pane.duel_host() == null and pane.step == "special":
		await _frames(2)
		AdventurePlayer.finish_saves()
		counted = screen.at_once
		handed = AdventurePlayer.saves_later
		pane.choose("fight")
	assert_not_null(pane.duel_host(), "control: the duel up")
	if pane.duel_host() == null:
		return null
	# 1. The duel begun.
	assert_eq(screen.at_once, counted, "begin_duel: no save at once on the drawing thread")
	assert_eq(AdventurePlayer.saves_later, handed + 1, "begin_duel: handed to the worker")
	assert_false(AdventurePlayer.saves_pending(), "the mark written while the duel was built")
	assert_eq(String(_mark_on_disk().get("kind", "")), IronmanDuels.MEETING,
		"the mark on disk before the duel's first frame")
	return pane


## The meeting's pages answered to its end, the saves written.
func _meeting_over(pane: EncounterPane) -> void:
	for i in 16:
		if not screen.meeting() or not is_instance_valid(pane):
			break
		if pane.step == "cards":
			pane.choose("cards")
		elif not pane.close_out():
			pane.choose("go")
		await _frames(1)
	await _frames(2)
	AdventurePlayer.finish_saves()


# ------------------------------------------- the four moments of a meeting --

func test_a_won_meeting_writes_no_ironman_save_on_the_frame() -> void:
	var asked := false
	for attempt in 6:
		var slot := 3
		var pane: EncounterPane = await _duel_begun(slot, 11 + attempt)
		if pane == null:
			return
		var host := pane.duel_host()
		if host.duel.duel_closed.is_connected(host._closed):
			host.duel.duel_closed.disconnect(host._closed)
		# 2. The duel decided: the killing blow, End of Duel up.
		var counted := screen.at_once
		var handed := AdventurePlayer.saves_later
		host.duel.game.concede(1)
		await _frames(2)
		assert_true(host.duel.game.game_over, "control: End of Duel up")
		assert_eq(screen.at_once, counted, "decide: no save at once on the drawing thread")
		assert_eq(AdventurePlayer.saves_later, handed + 1, "decide: handed to the worker")
		AdventurePlayer.finish_saves()
		assert_true(_mark_on_disk().get("decided") is Dictionary, "the decided report written")
		# 3. The window closed: the result applied.
		counted = screen.at_once
		handed = AdventurePlayer.saves_later
		host.finish_over()
		assert_eq(screen.at_once, counted, "end_duel: no save at once on the drawing thread")
		assert_true(AdventurePlayer.saves_later >= handed + 1, "end_duel: handed to the worker")
		AdventurePlayer.finish_saves()
		await _frames(2)
		if not pane.choice_waits():
			await _meeting_over(pane)
			continue
		asked = true
		assert_eq(String(_mark_on_disk().get("outcome", "")), str(EncounterPane.WON), "the outcome written")
		# 4. The question answered.
		counted = screen.at_once
		handed = AdventurePlayer.saves_later
		pane.choose("cards")
		assert_eq(screen.at_once, counted, "keep_result: no save at once on the drawing thread")
		assert_true(AdventurePlayer.saves_later >= handed + 1, "keep_result: handed to the worker")
		AdventurePlayer.finish_saves()
		var taken := AdventurePlayer.load_from(screen.player.save_path(AdventurePlayer.AUTOSAVE))
		assert_eq(taken.save_count, screen.player.save_count, "the newest save is the file")
		break
	assert_true(asked, "control: a win with its question open was reached")


# ------------------------------------------------------------ the riddle --

func test_a_riddle_s_mark_is_on_disk_before_its_answer_is_taken() -> void:
	var slot := 3
	_creature(slot, 31)
	var pane := screen.meet_creature(slot) as EncounterPane
	assert_not_null(pane)
	if pane == null:
		return
	await _frames(2)
	AdventurePlayer.finish_saves()
	var counted := screen.at_once
	pane.choose("riddle")
	assert_eq(pane.step, "riddle", "control: a riddle asked")
	assert_eq(screen.at_once, counted, "the riddle's mark: no save at once on the drawing thread")
	assert_true(AdventurePlayer.saves_pending(), "handed to the worker")
	var begun: Variant = AdventurePlayer._later.back() if AdventurePlayer.saves_pending() else null
	var asked: Dictionary = pane.meeting.get("riddle", {})
	var wrong := -1
	for i in (asked.get("answers", []) as Array).size():
		if not CardRiddle.correct(asked, i):
			wrong = i
			break
	pane.answer(wrong)
	assert_true(begun != null and not begun in AdventurePlayer._later,
		"the riddle's mark written before the answer was taken")
	assert_eq(screen.at_once, counted, "the answer: no save at once on the drawing thread")
	AdventurePlayer.finish_saves()
	var mark := _mark_on_disk()
	assert_true(mark.is_empty() or mark.has("outcome"), "the answer kept: %s" % str(mark))


# ------------------------------------------------ the readers wait for it --

func test_every_read_list_load_and_leave_sees_the_newest_save() -> void:
	var player := screen.player
	var path := player.save_path(AdventurePlayer.AUTOSAVE)
	var id := player.adventure_id
	# The Load list.
	_handed_over()
	var listed := AdventurePlayer.list_saves(SAVES).filter(func(save: Dictionary) -> bool:
		return String(save.get("id", "")) == id and String(save.get("kind", "")) == AdventurePlayer.AUTOSAVE)
	assert_eq(listed.size(), 1, "the Load list shows the autosave")
	if listed.size() == 1:
		assert_eq(String(listed[0]["saved"]), player.saved, "the Load list: the newest save")
	# Continue / Load: the save taken up.
	_handed_over()
	var refusal: Array[String] = []
	var world := LoadAdventureScreen.open_save(path, refusal)
	assert_eq(refusal, [] as Array[String], "it opens")
	assert_not_null(world)
	if world != null:
		assert_eq(world.player.save_count, player.save_count, "Continue takes up the newest save")
		world.free()
	# The Hall: its register (the Load list's marks, a load's refusal, the
	# Hall's pane) holds the newest count.
	_handed_over()
	assert_eq(HallOfFame.ironman_count(id), player.save_count, "the Hall's register: the newest count")
	_handed_over()
	assert_eq(int((HallOfFame.ironman_marks().get(id, {}) as Dictionary).get("count", 0)), player.save_count,
		"the Load list's register: the newest count")
	# Export, and the import's guard.
	_handed_over()
	var made := AdventureTransfer.packed_bytes(id)
	assert_true(bool(made.get("ok", false)), "exported")
	var zip := FileAccess.open(ZIP, FileAccess.WRITE)
	zip.store_buffer(made.get("bytes", PackedByteArray()))
	zip.close()
	var read := AdventureTransfer.read_package(ZIP)
	assert_true(bool(read.get("ok", false)), "the package reads")
	assert_eq(Ironman.newest_count(read.get("files", {})), player.save_count, "the export holds the newest save")
	_handed_over()
	assert_eq(Ironman.import_refusal(id, read.get("files", {}), player.name), Ironman.STALE % player.name,
		"an import of the copy before the newest save is refused")
	# The at-once save (Quit, the finale): written after the one handed over.
	_handed_over()
	var before := player.save_count
	assert_eq(screen.autosave(), path)
	assert_eq(_count_on_disk(), player.save_count, "the save at once is the file")
	assert_eq(_count_on_disk(AdventurePlayer.backup_path(path)), before, "the one handed over before it is its .bak")
	# Quit (Exit game).
	_handed_over()
	screen.exit_game()
	assert_eq(screen.process_ends, 1, "control: the process would end")
	assert_false(screen.pending_at_end, "Quit: nothing left to the worker as the process ends")
	assert_eq(_count_on_disk(), player.save_count)
	# The window's close.
	_handed_over()
	screen.propagate_notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	assert_false(AdventurePlayer.saves_pending(), "the window's close waits for the worker")
	assert_eq(_count_on_disk(), player.save_count)
	# Return to main menu.
	_handed_over()
	screen._go_to_title()
	assert_false(AdventurePlayer.saves_pending(), "Return to main menu waits for the worker")
	assert_eq(_count_on_disk(), player.save_count)


## The window's close and the app paused over a duel decided, its End of
## Duel window up: the result applied as they finish the duel, and written
## before they are done.
func _closed_over_a_decided_duel(notice: int) -> void:
	var pane: EncounterPane = await _duel_begun(3, 41)
	if pane == null:
		return
	var host := pane.duel_host()
	if host.duel.duel_closed.is_connected(host._closed):
		host.duel.duel_closed.disconnect(host._closed)
	host.duel.game.concede(1)
	await _frames(2)
	assert_true(host.duel.game.game_over, "control: End of Duel up")
	AdventurePlayer.finish_saves()
	assert_true(_mark_on_disk().get("decided") is Dictionary, "control: the decided report written")
	screen.propagate_notification(notice)
	assert_false(AdventurePlayer.saves_pending(), "nothing left to the worker")
	assert_false(_mark_on_disk().has("decided"), "the result applied and written")


func test_the_window_s_close_writes_the_duel_s_result_before_it_is_done() -> void:
	await _closed_over_a_decided_duel(Node.NOTIFICATION_WM_CLOSE_REQUEST)


func test_the_app_paused_writes_the_duel_s_result_before_it_is_done() -> void:
	await _closed_over_a_decided_duel(Node.NOTIFICATION_APPLICATION_PAUSED)
