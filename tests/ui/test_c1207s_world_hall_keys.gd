extends GutTest
## THE HALL OF FAME KEEPS THE KEYS (the smoothness campaign of 2026-12-07,
## smoothshell F6): over the Load list the Hall left the focus on the Hall
## button beneath its veil — the arrows walked the list under it, Enter took
## up an adventure while the Hall was still on screen — and its close left
## nothing focused. Now the Hall's Done takes the focus as it opens, the
## arrows go round the Hall's own buttons, and its close gives the focus
## back where it was ([method HallOfFamePane.fence_keys]); the same over the
## world's save slots ([SaveSlotsPane]).

const FOLDER := "user://adventure_tests_c1207s_world_hall_keys"
const HALL := "user://adventure_tests_c1207s_world_hall_keys_file"

var viewport: SubViewport


func before_each() -> void:
	AdventurePlayer.saves_folder = FOLDER
	DirAccess.make_dir_recursive_absolute(HALL)
	HallOfFame.file = HALL + "/hall_of_fame.json"
	AdventurePlayer.forget_saves()
	viewport = SubViewport.new()
	viewport.size = Vector2i(1280, 800)
	viewport.gui_disable_input = false
	add_child_autofree(viewport)
	_hall_with_the_fallen()


func after_each() -> void:
	AdventurePlayer.finish_saves()
	for folder in [FOLDER, HALL]:
		var dir := DirAccess.open(folder)
		if dir != null:
			for file_name in dir.get_files():
				dir.remove(file_name)
			DirAccess.remove_absolute(folder)
	AdventurePlayer.saves_folder = AdventurePlayer.SAVES_FOLDER
	HallOfFame.file = HallOfFame.FILE
	AdventurePlayer.forget_saves()


func _frames(count := 2) -> void:
	for i in count:
		await get_tree().process_frame


## A Hall with a line and a fallen hero, so it has two buttons.
func _hall_with_the_fallen() -> void:
	var line := {"id": "Old-1", "name": "Old Hero", "portrait": "", "color": "red", "difficulty": 1, "days": 100,
		"wins": 40, "date": "2026-11-02T10:00:00Z", "seed_text": "200001", "score": 900,
		"life_rule": AdventurePlayer.LIFE_RELOAD, "attempts": 1}
	var fell := line.duplicate()
	fell["id"] = "Old-2"
	fell.erase("score")
	fell["cause"] = "no ante"
	var text := JSON.stringify({"format": HallOfFame.FORMAT, "version": HallOfFame.FORMAT_VERSION,
		"about": HallOfFame.ABOUT, "entries": [line], "one_life": {}, "fallen": [fell], "ironman": {}}, "\t")
	var file := FileAccess.open(HallOfFame.file, FileAccess.WRITE)
	file.store_string(text)
	file.close()


func _hero(i: int) -> AdventurePlayer:
	var setup := AdventureSetup.new()
	setup.player_name = "Hero %d" % i
	setup.color = "red"
	setup.difficulty = 1
	setup.walker = "male"
	setup.seed_text = "%d" % (4242 + i)
	var record := setup.resolve({})
	return AdventurePlayer.begin(record, AdventureSetup.make_world(record))


func _action(action: String) -> void:
	var press := InputEventAction.new()
	press.action = action
	press.pressed = true
	viewport.push_input(press)
	var release := InputEventAction.new()
	release.action = action
	release.pressed = false
	viewport.push_input(release)


func _focus() -> Control:
	return viewport.gui_get_focus_owner()


func _focus_name() -> String:
	var owner := _focus()
	return "<nothing>" if owner == null else String(owner.name)


func _in(node: Node, ancestor: Node) -> bool:
	return node != null and ancestor != null and (node == ancestor or ancestor.is_ancestor_of(node))


func test_the_hall_over_the_load_list_keeps_the_keys() -> void:
	for i in 3:
		_hero(i).autosave()
	AdventurePlayer.finish_saves()
	var screen: LoadAdventureScreen = load("res://game/adventure/load_adventure_screen.tscn").instantiate()
	viewport.add_child(screen)
	await _frames(3)
	screen.hall_button.grab_focus()
	await _frames(1)
	_action("ui_accept")
	await _frames(3)
	assert_true(screen.hall_shown(), "Enter on the Hall button opens the Hall")
	var hall := screen._hall
	assert_eq(_focus_name(), "Choice_done", "its Done holds the focus")
	var walked: Array[String] = []
	for i in 4:
		_action("ui_right")
		await _frames(1)
		walked.append(_focus_name())
		assert_true(_in(_focus(), hall), "Right %d stays in the Hall: %s" % [i + 1, walked])
	for direction in ["ui_left", "ui_up", "ui_down", "ui_focus_next", "ui_focus_prev"]:
		_action(direction)
		await _frames(1)
		assert_true(_in(_focus(), hall), "%s stays in the Hall: %s" % [direction, _focus_name()])
	# Enter on whatever holds the focus answers the Hall, never the list.
	_action("ui_accept")
	await _frames(3)
	assert_false(screen._leaving, "no adventure taken up under the Hall")
	if screen.hall_shown():
		_action("ui_cancel")
		await _frames(3)
	assert_false(screen.hall_shown())
	assert_eq(_focus_name(), "HallButton", "the focus back on the Hall button")
	# And the arrows walk the list's screen again.
	_action("ui_right")
	await _frames(1)
	assert_eq(_focus_name(), "Export", "the screen's own walk again")
	screen.queue_free()


func test_the_hall_s_letters_and_its_close_by_done() -> void:
	_hero(1).autosave()
	AdventurePlayer.finish_saves()
	var screen: LoadAdventureScreen = load("res://game/adventure/load_adventure_screen.tscn").instantiate()
	viewport.add_child(screen)
	await _frames(3)
	screen.hall_button.grab_focus()
	screen.hall_button.pressed.emit()
	await _frames(2)
	var hall := screen._hall
	var fallen := hall.find_child("Choice_fallen", true, false) as Button
	assert_not_null(fallen, "control: a fallen hero, so the Fallen button")
	_action("ui_left")
	await _frames(1)
	assert_eq(_focus(), fallen, "Left from Done: the Fallen")
	_action("ui_accept")
	await _frames(2)
	assert_true(hall.showing_fallen, "Enter on it shows the fallen")
	assert_eq(_focus(), fallen, "the focus stays on it")
	(hall.find_child("Choice_done", true, false) as Button).pressed.emit()
	await _frames(3)
	assert_false(screen.hall_shown())
	assert_eq(_focus_name(), "HallButton", "Done gives the focus back too")
	screen.queue_free()


func test_a_mouse_opened_hall_gives_the_keys_without_a_ring() -> void:
	_hero(1).autosave()
	AdventurePlayer.finish_saves()
	var screen: LoadAdventureScreen = load("res://game/adventure/load_adventure_screen.tscn").instantiate()
	viewport.add_child(screen)
	await _frames(3)
	viewport.gui_release_focus()
	screen.open_hall()
	await _frames(2)
	assert_eq(_focus_name(), "Choice_done", "the keys work at once")
	_action("ui_cancel")
	await _frames(3)
	assert_false(screen.hall_shown())
	assert_eq(_focus_name(), "HallButton", "back on the button it was opened from")
	screen.queue_free()


func test_the_hall_beside_the_world_s_save_slots_keeps_the_keys() -> void:
	var player := _hero(5)
	var host := Control.new()
	host.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	viewport.add_child(host)
	var slots := SaveSlotsPane.new()
	slots.player = player
	host.add_child(slots)
	await _frames(2)
	# The slots' choices are the panes' own (clicked, or lit by a letter).
	(slots.find_child("SaveHall", true, false) as Button).pressed.emit()
	await _frames(3)
	assert_true(slots.hall_shown())
	var hall := host.find_child("HallOfFame", false, false)
	assert_eq(_focus_name(), "Choice_done", "its Done holds the keys")
	for i in 3:
		_action("ui_right")
		await _frames(1)
		assert_true(_in(_focus(), hall), "Right stays in the Hall: %s" % _focus_name())
	_action("ui_accept")
	await _frames(3)
	assert_true(slots.hall_shown() or slots.visible, "Enter answers the Hall")
	if slots.hall_shown():
		_action("ui_cancel")
		await _frames(3)
	assert_false(slots.hall_shown())
	assert_true(slots.visible, "the slots again")
	assert_null(_focus(), "nothing left holding the keys of a pane gone")
	_action("ui_cancel")
	await _frames(2)
	slots.queue_free()
	await _frames()
	host.queue_free()
