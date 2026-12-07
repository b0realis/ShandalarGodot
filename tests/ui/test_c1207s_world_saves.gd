extends GutTest
## SAVES OFF THE FRAME IN THE WORLD (the smoothness campaign of 2026-12-07):
##  - a task chosen in the quest pane is written by the worker
##    ([method WorldScreen.autosave_later]; smoothadv 4: a whole save on the
##    click, 5-20 ms with a big bag, 55 at the journal's cap);
##  - Load over an Ironman world hands the running save to the worker, and
##    the list is read once it is written (smoothadv 1, the Load screen's
##    part: 22-59 ms on the click with a big hero). The list still shows the
##    hero as they stand now, and Resume reads a finished save.

const SAVES := "user://adventure_tests_c1207s_world_saves"

## A world screen that counts its saves written at once.
class Counting extends WorldScreen:
	var at_once := 0

	func _write_autosave() -> String:
		at_once += 1
		return super()


var viewport: SubViewport
var screen: Counting


func before_each() -> void:
	AdventurePlayer.saves_folder = SAVES
	AdventurePlayer.forget_saves()


func after_each() -> void:
	AdventurePlayer.finish_saves()
	AdventurePlayer.later_forced = -1
	var dir := DirAccess.open(SAVES)
	if dir != null:
		for file_name in dir.get_files():
			dir.remove(file_name)
		DirAccess.remove_absolute(SAVES)
	AdventurePlayer.saves_folder = AdventurePlayer.SAVES_FOLDER
	AdventurePlayer.forget_saves()


func _frames(count := 2) -> void:
	for i in count:
		await get_tree().process_frame


func _world(ironman: bool) -> void:
	var setup := AdventureSetup.new()
	setup.player_name = "Ilse"
	setup.color = "green"
	setup.difficulty = 1
	setup.walker = "female"
	setup.seed_text = "12345"
	setup.ironman = ironman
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
	screen.at_once = 0


func test_a_task_chosen_is_saved_by_the_worker() -> void:
	await _world(false)
	AdventurePlayer.later_forced = 1
	var handed := AdventurePlayer.saves_later
	screen.hud.task_selected.emit()
	assert_eq(screen.at_once, 0, "no whole save on the click")
	assert_eq(AdventurePlayer.saves_later, handed + 1, "handed to the worker")
	AdventurePlayer.finish_saves()
	var saved := AdventurePlayer.load_from(screen.player.save_path(AdventurePlayer.AUTOSAVE))
	assert_not_null(saved, "the autosave written")


func test_a_task_chosen_where_no_worker_writes_is_saved_at_once() -> void:
	await _world(false)
	AdventurePlayer.later_forced = 0
	var gold := screen.player.gold
	screen.player.gold = gold + 7
	screen.hud.task_selected.emit()
	var saved := AdventurePlayer.load_from(screen.player.save_path(AdventurePlayer.AUTOSAVE))
	assert_eq(saved.gold, gold + 7, "written as before")


func test_load_over_an_ironman_world_writes_on_the_worker_and_lists_the_newest() -> void:
	await _world(true)
	assert_true(Ironman.on(screen.player))
	AdventurePlayer.later_forced = 1
	var handed := AdventurePlayer.saves_later
	screen.player.gold += 123
	var gold := screen.player.gold
	var list := screen.open_load()
	assert_not_null(list)
	assert_eq(screen.at_once, 0, "no whole save on the drawing thread as Load opens")
	assert_eq(AdventurePlayer.saves_later, handed + 1, "the running save handed to the worker")
	assert_true(AdventurePlayer.saves_pending(), "control: still the worker's on the click")
	assert_true(list.saves.is_empty(), "nothing read on the click")
	assert_true(list._busy(), "Export, Import and Delete wait for the list")
	for i in 60:
		if not list.saves.is_empty():
			break
		await _frames(1)
	assert_false(AdventurePlayer.saves_pending(), "written")
	assert_eq(list.saves.size(), 1, "the list read once it was written")
	assert_eq(int(list.saves[0]["gold"]), gold, "the hero as they stand now")
	assert_false(list.resume_button.disabled, "the newest autosave highlighted")
	assert_eq(AdventurePlayer.load_from(String(list.saves[0]["path"])).gold, gold, "Resume reads the finished save")
	list.free()


func test_load_taken_at_once_when_a_save_is_still_on_the_worker() -> void:
	await _world(true)
	AdventurePlayer.later_forced = 1
	screen.player.gold += 55
	var gold := screen.player.gold
	var list := screen.open_load()
	# Back at once, before the worker is done: the world as it was, the save
	# written all the same.
	list.leave()
	await _frames(2)
	assert_false(screen.loading())
	AdventurePlayer.finish_saves()
	assert_eq(AdventurePlayer.load_from(screen.player.save_path(AdventurePlayer.AUTOSAVE)).gold, gold)


func test_load_over_a_plain_world_writes_nothing() -> void:
	await _world(false)
	screen.autosave()
	screen.at_once = 0
	AdventurePlayer.later_forced = 1
	var handed := AdventurePlayer.saves_later
	var list := screen.open_load()
	assert_eq(screen.at_once, 0)
	assert_eq(AdventurePlayer.saves_later, handed, "nothing handed over")
	assert_eq(list.saves.size(), 1, "listed at once, as before")
	list.free()


func test_load_over_an_ironman_world_without_a_worker_is_written_at_once() -> void:
	await _world(true)
	AdventurePlayer.later_forced = 0
	screen.player.gold += 9
	var gold := screen.player.gold
	var list := screen.open_load()
	assert_eq(list.saves.size(), 1, "listed at once")
	assert_eq(int(list.saves[0]["gold"]), gold, "the hero as they stand now")
	list.free()
