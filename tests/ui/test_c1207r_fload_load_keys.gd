extends GutTest
## THE LOAD SCREEN'S KEYS (the robustness campaign of 2026-12-07, robshell
## RS-2, RS-3, RS-4): the screen opens with the keys on the list (a save
## highlighted) or on Back, so the arrows and a pad's D-pad work at once;
## "Delete save?" and "Replace saves?" take the keys as the Hall does — the
## arrows go round their own choices, Enter answers them (the safe one lit
## first), the list beneath takes no click and no adventure is taken up
## under them, and the keys go back where they were as they close; the Hall
## and the Fallen, longer than the screen, scroll with Up, Down, Page Up,
## Page Down, Home and End while their buttons hold the keys.

const FOLDER := "user://adventure_tests_c1207r_fload_keys"
const HALL := "user://adventure_tests_c1207r_fload_keys_hall"
const OUT := "user://adventure_tests_c1207r_fload_keys_out"

var viewport: SubViewport


func before_each() -> void:
	AdventurePlayer.saves_folder = FOLDER
	DirAccess.make_dir_recursive_absolute(HALL)
	DirAccess.make_dir_recursive_absolute(OUT)
	HallOfFame.file = HALL + "/hall_of_fame.json"
	AdventurePlayer.forget_saves()
	viewport = SubViewport.new()
	viewport.size = Vector2i(1280, 800)
	viewport.gui_disable_input = false
	add_child_autofree(viewport)


func after_each() -> void:
	AdventurePlayer.later_forced = -1
	AdventurePlayer.finish_saves()
	for node in get_tree().root.get_children():
		if node is WorldScreen:
			node.queue_free()
	await _frames(2)
	for folder in [FOLDER, HALL, OUT, AdventureTransfer.STAGING]:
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


func _key(code: Key, unicode := 0) -> void:
	var press := InputEventKey.new()
	press.keycode = code
	press.physical_keycode = code
	press.unicode = unicode
	press.pressed = true
	viewport.push_input(press)
	var release := press.duplicate() as InputEventKey
	release.pressed = false
	viewport.push_input(release)


## A real left click (a double click when [param twice]) at [param at].
func _click(at: Vector2, twice := false) -> void:
	var motion := InputEventMouseMotion.new()
	motion.position = at
	motion.global_position = at
	viewport.push_input(motion, true)
	for pressed in [true, false]:
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = pressed
		click.double_click = twice and pressed
		click.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed else 0
		click.position = at
		click.global_position = at
		viewport.push_input(click, true)
	await _frames(2)


func _focus() -> Control:
	return viewport.gui_get_focus_owner()


func _focus_name() -> String:
	var owner := _focus()
	return "<nothing>" if owner == null else String(owner.name)


func _in(node: Node, ancestor: Node) -> bool:
	return node != null and ancestor != null and (node == ancestor or ancestor.is_ancestor_of(node))


func _screen() -> LoadAdventureScreen:
	var screen: LoadAdventureScreen = load("res://game/adventure/load_adventure_screen.tscn").instantiate()
	viewport.add_child(screen)
	await _frames(3)
	return screen


func _list(screen: LoadAdventureScreen) -> ItemList:
	return screen.find_child("Saves", true, false) as ItemList


func _taken_up() -> bool:
	for node in get_tree().root.get_children():
		if node is WorldScreen and not node.is_queued_for_deletion():
			return true
	return false


# -------------------------------------------------- RS-3: the first focus --

func test_the_list_has_the_keys_as_it_opens() -> void:
	for i in 3:
		_hero(i).autosave()
	AdventurePlayer.finish_saves()
	var screen := await _screen()
	var list := _list(screen)
	assert_eq(_focus(), list, "the list holds the keys as the screen opens")
	var picked := list.get_selected_items()
	assert_eq(picked.size(), 1, "control: a save highlighted")
	_action("ui_down")
	await _frames(1)
	assert_ne(list.get_selected_items(), picked, "the arrows walk the list at once")
	assert_false(screen._leaving)
	screen.queue_free()
	await _frames(1)


func test_with_no_save_back_has_the_keys() -> void:
	var screen := await _screen()
	assert_true(screen.saves.is_empty(), "control: nothing saved")
	assert_eq(_focus(), screen.back_button, "Back holds the keys")
	_action("ui_accept")
	await _frames(2)
	assert_true(screen._leaving, "Enter (a pad's A) goes back")
	screen.queue_free()
	await _frames(1)


func test_a_list_read_after_the_worker_s_save_gets_the_keys_too() -> void:
	_hero(1).autosave()
	AdventurePlayer.finish_saves()
	AdventurePlayer.later_forced = 1
	_hero(2).autosave_later()
	assert_true(AdventurePlayer.saves_pending(), "control: a save on the worker")
	var screen: LoadAdventureScreen = load("res://game/adventure/load_adventure_screen.tscn").instantiate()
	viewport.add_child(screen)
	AdventurePlayer.later_forced = -1
	assert_true(screen._list_waits, "control: the list waits for it")
	await _frames(1)
	for i in 20:
		if not screen._list_waits:
			break
		await _frames(1)
	await _frames(1)
	assert_false(screen._list_waits, "control: the list was read")
	assert_eq(_focus(), _list(screen), "the list holds the keys once read")
	screen.queue_free()
	await _frames(1)


func test_the_first_focus_leaves_a_pane_s_keys_alone() -> void:
	for i in 2:
		_hero(i).autosave()
	AdventurePlayer.finish_saves()
	var screen: LoadAdventureScreen = load("res://game/adventure/load_adventure_screen.tscn").instantiate()
	viewport.add_child(screen)
	screen.open_hall()
	await _frames(3)
	assert_eq(_focus_name(), "Choice_done", "the Hall opened at once keeps its Done")
	screen.queue_free()
	await _frames(1)


# --------------------------------------------- RS-2: the asks hold the keys --

func test_the_delete_ask_takes_the_keys_and_enter_keeps() -> void:
	for i in 3:
		_hero(i).autosave()
	AdventurePlayer.finish_saves()
	var screen := await _screen()
	var list := _list(screen)
	list.grab_focus()
	await _frames(1)
	var picked := list.get_selected_items()
	var files := DirAccess.get_files_at(FOLDER).size()
	_key(KEY_DELETE)
	await _frames(2)
	assert_true(screen.delete_shown(), "the Delete key asks")
	var ask := screen._delete_ask
	assert_eq(_focus_name(), "Keep", "Keep, the safe answer, holds the keys")
	for what in ["ui_down", "ui_up", "ui_left", "ui_right", "ui_right", "ui_focus_next", "ui_focus_prev",
			"ui_page_down", "ui_end"]:
		_action(what)
		await _frames(1)
		assert_true(_in(_focus(), ask), "%s stays in the ask: %s" % [what, _focus_name()])
	assert_eq(list.get_selected_items(), picked, "the list beneath did not move")
	(ask.find_child("Keep", true, false) as Button).grab_focus()
	_key(KEY_ENTER)
	await _frames(3)
	assert_false(screen.delete_shown(), "Enter answered the ask")
	assert_false(screen._leaving, "no adventure taken up under it")
	assert_false(_taken_up())
	assert_eq(DirAccess.get_files_at(FOLDER).size(), files, "Keep: nothing deleted")
	assert_eq(_focus(), list, "the keys back on the list")
	screen.queue_free()
	await _frames(1)


func test_d_then_enter_still_deletes_the_save_asked_about() -> void:
	for i in 3:
		_hero(i).autosave()
	AdventurePlayer.finish_saves()
	var screen := await _screen()
	var list := _list(screen)
	list.grab_focus()
	await _frames(1)
	var asked := screen.highlighted()
	_key(KEY_DELETE)
	await _frames(2)
	_key(KEY_D, 100)
	await _frames(1)
	assert_eq(_focus_name(), "DeleteThis", "D lights Delete this save")
	_key(KEY_ENTER)
	await _frames(3)
	assert_false(screen.delete_shown())
	assert_false(FileAccess.file_exists(String(asked["path"])), "the save asked about is gone")
	assert_eq(screen.saves.size(), 2)
	assert_false(screen._leaving)
	assert_false(_taken_up())
	screen.queue_free()
	await _frames(1)


func test_nothing_is_taken_up_under_an_ask() -> void:
	for i in 3:
		_hero(i).autosave()
	AdventurePlayer.finish_saves()
	var screen := await _screen()
	var list := _list(screen)
	var picked := list.get_selected_items()
	assert_not_null(screen.ask_delete())
	await _frames(1)
	assert_false(screen.continue_adventure(picked[0]), "the list's own take-up refused")
	assert_false(screen.resume(), "Resume refused")
	# The list under the ask takes no click: another row is not selected,
	# a double click takes nothing up.
	var other := 1 if picked[0] != 1 else 3
	var at := list.get_global_rect().position + list.get_item_rect(other).get_center()
	await _click(at)
	assert_eq(list.get_selected_items(), picked, "a click on the list beneath changes nothing")
	await _click(at, true)
	assert_false(screen._leaving, "a double click takes nothing up")
	assert_false(_taken_up())
	assert_true(screen.delete_shown(), "the ask still up")
	_action("ui_cancel")
	await _frames(3)
	assert_false(screen.delete_shown(), "Escape keeps")
	assert_null(screen.find_child("AskVeil", true, false), "the veil went with it")
	await _click(at)
	assert_eq(list.get_selected_items(), PackedInt32Array([other]), "the list takes clicks again")
	screen.queue_free()
	await _frames(1)


func test_the_replace_ask_takes_the_keys_and_enter_cancels() -> void:
	var goya := _hero(7)
	goya.autosave()
	AdventurePlayer.finish_saves()
	var screen := await _screen()
	var zip := OUT.path_join("Hero.zip")
	assert_true(screen.export_to(zip), "control: exported")
	var files := DirAccess.get_files_at(FOLDER).size()
	_list(screen).grab_focus()
	await _frames(1)
	assert_false(screen.import_from(zip), "asked first")
	await _frames(1)
	assert_true(screen.replace_shown())
	var ask := screen._replace_ask
	assert_eq(_focus_name(), "Cancel", "Cancel, the safe answer, holds the keys")
	for what in ["ui_down", "ui_up", "ui_left", "ui_right", "ui_focus_next", "ui_focus_prev"]:
		_action(what)
		await _frames(1)
		assert_true(_in(_focus(), ask), "%s stays in the ask: %s" % [what, _focus_name()])
	(ask.find_child("Cancel", true, false) as Button).grab_focus()
	_key(KEY_ENTER)
	await _frames(3)
	assert_false(screen.replace_shown())
	assert_eq((screen.find_child("Note", true, false) as Label).text, "Nothing was imported.")
	assert_eq(DirAccess.get_files_at(FOLDER).size(), files)
	assert_false(screen._leaving)
	assert_false(_taken_up())
	assert_eq(_focus(), _list(screen), "the keys back on the list")
	screen.queue_free()
	await _frames(1)


# --------------------------------------- RS-4: the long Hall by the keys --

func _write_hall(lines: int, fallen: int) -> void:
	var entries: Array = []
	for i in lines:
		entries.append({"id": "Old-%d" % i, "name": "Old Hero %d" % i, "portrait": "", "color": "red",
			"difficulty": 1, "days": 100 + i, "wins": 40, "date": "2026-11-02T10:00:00Z", "seed_text": "200001",
			"score": 900 - i, "life_rule": AdventurePlayer.LIFE_RELOAD, "attempts": 1})
	var fell: Array = []
	for i in fallen:
		fell.append({"id": "Fell-%d" % i, "name": "Fallen Hero %d" % i, "portrait": "", "color": "blue",
			"difficulty": 1, "days": 50 + i, "wins": 10, "date": "2026-11-03T10:00:00Z", "seed_text": "200002",
			"cause": "no ante", "life_rule": AdventurePlayer.LIFE_RELOAD, "attempts": 1, "ironman": true})
	var text := JSON.stringify({"format": HallOfFame.FORMAT, "version": HallOfFame.FORMAT_VERSION,
		"about": HallOfFame.ABOUT, "entries": entries, "one_life": {}, "fallen": fell, "ironman": {}}, "\t")
	var file := FileAccess.open(HallOfFame.file, FileAccess.WRITE)
	file.store_string(text)
	file.close()


func test_a_long_hall_scrolls_by_the_keys() -> void:
	_write_hall(40, 30)
	_hero(1).autosave()
	AdventurePlayer.finish_saves()
	var screen := await _screen()
	var hall := screen.open_hall()
	await _frames(3)
	var scroll := hall._scroll
	var bar := scroll.get_v_scroll_bar()
	var most := int(bar.max_value - bar.page)
	assert_gt(most, 200, "control: the Hall is longer than the screen")
	assert_eq(_focus_name(), "Choice_done")
	_action("ui_down")
	await _frames(1)
	var one := scroll.scroll_vertical
	assert_gt(one, 0, "Down scrolls")
	assert_lt(one, int(bar.page), "by a line")
	_action("ui_page_down")
	await _frames(1)
	assert_gt(scroll.scroll_vertical, one + int(bar.page) / 2, "Page Down scrolls a page")
	_action("ui_end")
	await _frames(1)
	assert_eq(scroll.scroll_vertical, most, "End: the last line")
	_action("ui_up")
	await _frames(1)
	assert_lt(scroll.scroll_vertical, most, "Up scrolls back")
	_action("ui_page_up")
	await _frames(1)
	assert_lt(scroll.scroll_vertical, most - int(bar.page) / 2, "Page Up a page back")
	_action("ui_home")
	await _frames(1)
	assert_eq(scroll.scroll_vertical, 0, "Home: the first line")
	_key(KEY_PAGEDOWN)
	await _frames(1)
	assert_gt(scroll.scroll_vertical, 0, "the Page Down key itself")
	assert_eq(_focus_name(), "Choice_done", "the keys stayed on Done")
	# Left and Right still go round the Hall's own buttons.
	_action("ui_left")
	await _frames(1)
	assert_eq(_focus_name(), "Choice_fallen", "Left: the Fallen")
	_action("ui_accept")
	await _frames(3)
	assert_true(hall.showing_fallen, "the Fallen shown")
	var fallen_scroll := hall._scroll
	assert_ne(fallen_scroll, scroll, "control: the Fallen's own list")
	var fallen_bar := fallen_scroll.get_v_scroll_bar()
	assert_gt(int(fallen_bar.max_value - fallen_bar.page), 100, "control: the Fallen longer than the screen")
	_action("ui_end")
	await _frames(1)
	assert_eq(fallen_scroll.scroll_vertical, int(fallen_bar.max_value - fallen_bar.page), "End on the Fallen")
	_action("ui_home")
	await _frames(1)
	assert_eq(fallen_scroll.scroll_vertical, 0, "Home on the Fallen")
	_action("ui_cancel")
	await _frames(3)
	assert_false(screen.hall_shown())
	assert_eq(_focus_name(), "Saves", "the keys back where they were as the Hall opened: the list")
	screen.queue_free()
	await _frames(1)


func test_a_short_hall_keeps_up_and_down_on_its_buttons() -> void:
	_write_hall(2, 0)
	_hero(1).autosave()
	AdventurePlayer.finish_saves()
	var screen := await _screen()
	var hall := screen.open_hall()
	await _frames(3)
	for what in ["ui_down", "ui_up", "ui_page_down", "ui_end", "ui_home"]:
		_action(what)
		await _frames(1)
		assert_eq(_focus_name(), "Choice_done", "%s: the keys stay on Done" % what)
		assert_eq(hall._scroll.scroll_vertical, 0, "%s: nothing to scroll" % what)
	assert_false(screen._leaving)
	screen.queue_free()
	await _frames(1)
