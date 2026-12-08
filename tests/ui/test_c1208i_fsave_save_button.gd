extends GutTest
## THE SAVE LIST'S SAVE BUTTON (issue #27, the GitHub issues round of
## 2026-12-08): a name typed into a slot was saved only by Enter — no button
## said so, and Done closed the list with the name unsaved. Now a "Save"
## beside the name box saves as Enter does, and Done saves a name typed and
## not yet saved before it closes ([SaveSlotsPane]). Escape still puts the
## old name back first; a slot picked but not typed into is never saved by
## Done; Ironman's pane has no slots and no Save. Clicks and keys are real
## ones, pushed through a viewport.

const FOLDER := "user://adventure_tests_c1208i_fsave"

var viewport: SubViewport


func before_each() -> void:
	AdventurePlayer.saves_folder = FOLDER
	_clear()
	AdventurePlayer.forget_saves()
	viewport = SubViewport.new()
	viewport.size = Vector2i(1280, 800)
	viewport.gui_disable_input = false
	add_child_autofree(viewport)


func after_each() -> void:
	AdventurePlayer.finish_saves()
	_clear()
	AdventurePlayer.saves_folder = AdventurePlayer.SAVES_FOLDER
	AdventurePlayer.forget_saves()


func _clear() -> void:
	for folder in [FOLDER, FOLDER + "_blocked/adventures"]:
		var dir := DirAccess.open(folder)
		if dir != null:
			for file_name in dir.get_files():
				dir.remove(file_name)
			DirAccess.remove_absolute(folder)
	if FileAccess.file_exists(FOLDER + "_blocked"):
		DirAccess.remove_absolute(FOLDER + "_blocked")


func _frames(count := 2) -> void:
	for i in count:
		await get_tree().process_frame


func _begin(ironman := false) -> AdventurePlayer:
	var setup := AdventureSetup.new()
	setup.player_name = "Probe Hero"
	setup.color = "green"
	setup.difficulty = 1
	setup.walker = "male"
	setup.seed_text = "4242"
	setup.ironman = ironman
	var record := setup.resolve({})
	var player := AdventurePlayer.begin(record, AdventureSetup.make_world(record))
	player.adventure_id = "fsave"
	return player


func _pane(player: AdventurePlayer) -> SaveSlotsPane:
	var pane := SaveSlotsPane.new()
	pane.player = player
	viewport.add_child(pane)
	await _frames()
	return pane


## A real left click on [param node]'s middle, through the viewport.
func _click(node: Control) -> void:
	var at := node.get_global_rect().get_center()
	var motion := InputEventMouseMotion.new()
	motion.position = at
	motion.global_position = at
	viewport.push_input(motion, true)
	for pressed in [true, false]:
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = pressed
		click.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed else 0
		click.position = at
		click.global_position = at
		viewport.push_input(click, true)
	await _frames()


## [param text] typed key by key into what holds the keys.
func _type(text: String) -> void:
	for i in text.length():
		for pressed in [true, false]:
			var key := InputEventKey.new()
			key.pressed = pressed
			key.unicode = text.unicode_at(i)
			viewport.push_input(key)
	await _frames(1)


func _action(action: String) -> void:
	for pressed in [true, false]:
		var event := InputEventAction.new()
		event.action = action
		event.pressed = pressed
		viewport.push_input(event)
	await _frames()


func _button(pane: Node, button_name: String) -> Button:
	return pane.find_child(button_name, true, false) as Button


func _box(pane: Node) -> LineEdit:
	return pane.find_child("SlotName", true, false) as LineEdit


func _slot(player: AdventurePlayer, slot: int) -> Dictionary:
	return SaveSlots.slots_of(player.adventure_id)[slot - 1]


## Pick slot [param slot] with a real click: its name box holds the keys.
func _pick(pane: SaveSlotsPane, slot: int) -> LineEdit:
	await _click(_button(pane, "Pick_%d" % slot))
	await _frames()
	assert_eq(pane.editing, slot, "control: the click picked slot %d" % slot)
	var box := _box(pane)
	assert_not_null(box, "control: its name to type")
	assert_true(box != null and box.has_focus(), "control: the box holds the keys")
	return box


# ------------------------------------------------ the Save beside the box --

func test_a_save_button_beside_the_name_box_saves_as_enter_does() -> void:
	var player := _begin()
	var pane := await _pane(player)
	assert_null(_button(pane, "SaveName"), "no Save while no name is being typed")
	var box := await _pick(pane, 3)
	var save := _button(pane, "SaveName")
	assert_not_null(save, "a Save beside the name box")
	if save == null:
		return
	assert_eq(save.text, "Save")
	assert_false(save.disabled)
	assert_eq(save.get_parent(), box.get_parent(), "in the slot's own row")
	assert_eq(save.get_index(), box.get_index() + 1, "right after the box")
	assert_true(save.is_visible_in_tree())
	assert_true(pane.get_global_rect().encloses(save.get_global_rect()), "inside the pane")
	await _type("Near Kraag Temple")
	assert_eq(box.text, "Near Kraag Temple", "control: the keys typed the name")
	watch_signals(pane)
	await _click(save)
	assert_signal_emitted(pane, "saved")
	assert_eq(pane.note(), "Saved to slot 3: Near Kraag Temple.", "Enter's own words")
	assert_eq(String(_slot(player, 3)["name"]), "Near Kraag Temple")
	assert_eq(pane.editing, 0, "the name taken, as after Enter")
	assert_null(_button(pane, "SaveName"), "and the Save goes with the box")
	assert_signal_not_emitted(pane, "done", "Save keeps the list open")


func test_save_with_a_blank_name_saves_the_day_and_the_place_as_enter_does() -> void:
	var player := _begin()
	var pane := await _pane(player)
	await _pick(pane, 2)
	await _click(_button(pane, "SaveName"))
	assert_string_contains(pane.note(), "Saved to slot 2: Day ")
	assert_eq(String(_slot(player, 2)["name"]), SaveSlots.default_name(player))


func test_tab_goes_from_the_box_to_save_and_back_and_enter_there_saves() -> void:
	var player := _begin()
	var pane := await _pane(player)
	var box := await _pick(pane, 4)
	await _type("Keys")
	await _action("ui_focus_next")
	var save := _button(pane, "SaveName")
	assert_true(save != null and save.has_focus(), "Tab: the Save takes the keys")
	await _action("ui_focus_next")
	assert_true(box.has_focus(), "Tab again: back to the box, the keys kept in the row")
	await _action("ui_focus_prev")
	assert_true(save.has_focus(), "Shift+Tab: the Save")
	await _action("ui_accept")
	assert_eq(pane.note(), "Saved to slot 4: Keys.")
	assert_eq(String(_slot(player, 4)["name"]), "Keys")


func test_escape_on_the_save_button_puts_the_old_name_back() -> void:
	var player := _begin()
	SaveSlots.save_into(player, 1, "Old name")
	var pane := await _pane(player)
	await _pick(pane, 1)
	await _type(" changed")
	await _action("ui_focus_next")
	await _action("ui_cancel")
	assert_eq(pane.editing, 0, "Escape: the name typed dropped")
	assert_eq(String((_button(pane, "Pick_1")).text), "Old name", "the old name back")
	assert_true(pane.is_inside_tree(), "the list still open")


# ------------------------------------------- Done saves a name typed first --

func test_done_with_a_name_typed_saves_it_then_closes() -> void:
	var player := _begin()
	var pane := await _pane(player)
	await _pick(pane, 5)
	await _type("Before the Witch")
	watch_signals(pane)
	await _click(_button(pane, "SaveDone"))
	assert_signal_emitted(pane, "saved", "the name typed is saved")
	assert_signal_emitted(pane, "done", "and the list closes")
	assert_eq(String(_slot(player, 5)["name"]), "Before the Witch")
	assert_eq(pane.note(), "Saved to slot 5: Before the Witch.", "Enter's own words")


func test_done_over_a_slot_s_old_name_typed_anew_saves_into_it_as_enter_would() -> void:
	var player := _begin()
	SaveSlots.save_into(player, 2, "Old name")
	SaveSlots.save_into(player, 3, "Taken")
	player.gold = 777
	var pane := await _pane(player)
	await _pick(pane, 2)
	await _type(" again")
	watch_signals(pane)
	await _click(_button(pane, "SaveDone"))
	assert_signal_emitted(pane, "done")
	assert_eq(String(_slot(player, 2)["name"]), "Old name again", "the slot picked saved over, as Enter does")
	assert_eq(String(_slot(player, 3)["name"]), "Taken", "no other slot touched")
	var loaded := AdventurePlayer.load_from(String(_slot(player, 2)["path"]))
	assert_eq(loaded.gold if loaded != null else -1, 777, "the adventure as it stands now")


func test_done_with_a_slot_picked_but_nothing_typed_saves_nothing() -> void:
	var player := _begin()
	SaveSlots.save_into(player, 1, "Keep me")
	var kept := _slot(player, 1)
	player.gold = 999
	var pane := await _pane(player)
	await _pick(pane, 1)
	watch_signals(pane)
	await _click(_button(pane, "SaveDone"))
	assert_signal_emitted(pane, "done", "Done closes")
	assert_signal_not_emitted(pane, "saved", "a slot only picked is not saved over")
	assert_eq(_slot(player, 1)["saved"], kept["saved"], "the old save as it was")
	var empty := await _pane(player)
	await _pick(empty, 6)
	watch_signals(empty)
	await _click(_button(empty, "SaveDone"))
	assert_signal_emitted(empty, "done")
	assert_signal_not_emitted(empty, "saved", "nor an empty slot filled unasked")
	assert_true(bool(_slot(player, 6)["empty"]))


func test_done_with_a_name_typed_then_rubbed_out_saves_nothing() -> void:
	var player := _begin()
	var pane := await _pane(player)
	var box := await _pick(pane, 7)
	await _type("x")
	box.clear()
	box.text_changed.emit("")
	watch_signals(pane)
	await _click(_button(pane, "SaveDone"))
	assert_signal_emitted(pane, "done")
	assert_signal_not_emitted(pane, "saved", "a blank box is no name typed")
	assert_true(bool(_slot(player, 7)["empty"]))


func test_escape_then_done_saves_nothing() -> void:
	var player := _begin()
	SaveSlots.save_into(player, 1, "Old name")
	var kept := _slot(player, 1)
	var pane := await _pane(player)
	await _pick(pane, 1)
	await _type(" changed")
	await _action("ui_cancel")
	assert_eq(pane.editing, 0, "Escape puts the old name back first")
	assert_true(pane.is_inside_tree(), "and keeps the list")
	watch_signals(pane)
	await _click(_button(pane, "SaveDone"))
	assert_signal_emitted(pane, "done")
	assert_signal_not_emitted(pane, "saved")
	assert_eq(_slot(player, 1)["saved"], kept["saved"])
	assert_eq(String(_slot(player, 1)["name"]), "Old name")


func test_done_whose_save_fails_keeps_the_list_open_and_says_so() -> void:
	var player := _begin()
	var pane := await _pane(player)
	await _pick(pane, 1)
	await _type("Nowhere")
	# A file where the saves' folder should be: nothing can be written.
	var file := FileAccess.open(FOLDER + "_blocked", FileAccess.WRITE)
	file.store_string("not a folder")
	file.close()
	AdventurePlayer.saves_folder = FOLDER + "_blocked/adventures"
	watch_signals(pane)
	await _click(_button(pane, "SaveDone"))
	assert_signal_not_emitted(pane, "done", "the list stays open")
	assert_eq(pane.note(), "The adventure could not be saved.")


func test_ironman_s_pane_has_no_save_and_done_only_closes() -> void:
	var player := _begin(true)
	assert_true(Ironman.on(player), "control: an Ironman adventure")
	var pane := await _pane(player)
	assert_eq(pane.find_child("Slots", true, false).get_child_count(), 0, "no slots to name")
	pane.edit(1)
	await _frames()
	assert_null(_box(pane))
	assert_null(_button(pane, "SaveName"), "no Save")
	watch_signals(pane)
	await _click(_button(pane, "SaveDone"))
	assert_signal_emitted(pane, "done")
	assert_signal_not_emitted(pane, "saved")
	assert_eq(DirAccess.get_files_at(FOLDER).size() if DirAccess.dir_exists_absolute(FOLDER) else 0, 0,
		"nothing written by the list")


# ----------------------------------------------------- over the world --

func test_done_with_a_name_typed_over_the_world_saves_and_says_saved() -> void:
	var setup := AdventureSetup.new()
	setup.player_name = "Goya"
	setup.color = "red"
	setup.difficulty = 1
	setup.walker = "male"
	setup.seed_text = "12345"
	var screen: WorldScreen = load("res://game/adventure/world/world_screen.tscn").instantiate()
	screen.record = setup.resolve({})
	add_child_autofree(screen)
	await _frames(1)
	var pane := screen.save_now()
	assert_not_null(pane, "control: the save list")
	pane.edit(8)
	await _frames()
	var box := _box(pane)
	box.text = "Set from outside"
	(_button(pane, "SaveDone")).pressed.emit()
	await _frames()
	assert_null(screen.find_child("SaveSlots", true, false), "the list closed")
	assert_eq(String(SaveSlots.slots_of(screen.player.adventure_id)[7]["name"]), "Set from outside")
	assert_eq(screen.hud.notice(), "Saved.", "the world says so")
