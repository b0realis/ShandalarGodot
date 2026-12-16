extends GutTest
## A SLOT SAVE THAT FAILS KEEPS THE NAME TYPED (robustness campaign
## 2026-12-16, rsave's note). The save list stays open when a save into a
## named slot fails, its note saying so (issue #27's rule) — but
## [method SaveSlotsPane.save_into] closed the name box first, so the name
## the player had typed was gone and had to be typed again once the disk
## was writable. Now the box stays, the name in it, and the keys with it:
## Enter, its Save or Done tries again. A save that works closes it as
## before. Real clicks and keys, pushed through a viewport.

const FOLDER := "user://adventure_tests_c1216r_yshell"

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


func _begin() -> AdventurePlayer:
	var setup := AdventureSetup.new()
	setup.player_name = "Probe Hero"
	setup.color = "green"
	setup.difficulty = 1
	setup.walker = "male"
	setup.seed_text = "4242"
	var record := setup.resolve({})
	var player := AdventurePlayer.begin(record, AdventureSetup.make_world(record))
	player.adventure_id = "yshell"
	return player


func _pane(player: AdventurePlayer) -> SaveSlotsPane:
	var pane := SaveSlotsPane.new()
	pane.player = player
	viewport.add_child(pane)
	await _frames()
	return pane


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


func _type(text: String) -> void:
	for i in text.length():
		for pressed in [true, false]:
			var key := InputEventKey.new()
			key.pressed = pressed
			key.unicode = text.unicode_at(i)
			viewport.push_input(key)
	await _frames(1)


func _enter() -> void:
	for pressed in [true, false]:
		var key := InputEventKey.new()
		key.pressed = pressed
		key.keycode = KEY_ENTER
		viewport.push_input(key)
	await _frames()


func _button(pane: Node, button_name: String) -> Button:
	return pane.find_child(button_name, true, false) as Button


func _box(pane: Node) -> LineEdit:
	return pane.find_child("SlotName", true, false) as LineEdit


func _slot(player: AdventurePlayer, slot: int) -> Dictionary:
	return SaveSlots.slots_of(player.adventure_id)[slot - 1]


## Nothing can be written: a file where the saves' folder should be.
func _block() -> void:
	var file := FileAccess.open(FOLDER + "_blocked", FileAccess.WRITE)
	file.store_string("not a folder")
	file.close()
	AdventurePlayer.saves_folder = FOLDER + "_blocked/adventures"


func _unblock() -> void:
	AdventurePlayer.saves_folder = FOLDER
	AdventurePlayer.forget_saves()


func _pick_and_type(pane: SaveSlotsPane, slot: int, text: String) -> void:
	await _click(_button(pane, "Pick_%d" % slot))
	await _frames()
	assert_eq(pane.editing, slot, "control: slot %d picked" % slot)
	await _type(text)
	assert_eq(_box(pane).text if _box(pane) != null else "", text, "control: typed")


## Slot 2 named, its save failing by [param how] (Enter, its Save or Done):
## the box, the name and the keys stay; the disk writable again, Done saves
## the name kept and closes the list.
func _fails_then_saves(how: String) -> void:
	var player := _begin()
	var pane := await _pane(player)
	await _pick_and_type(pane, 2, "Before the castle")
	_block()
	watch_signals(pane)
	if how == "enter":
		await _enter()
	elif how == "save":
		await _click(_button(pane, "SaveName"))
	else:
		await _click(_button(pane, "SaveDone"))
	await _frames()
	assert_signal_not_emitted(pane, "saved", how)
	assert_signal_not_emitted(pane, "done", "%s: the list stays open" % how)
	assert_eq(pane.note(), "The adventure could not be saved.", how)
	assert_eq(pane.editing, 2, "%s: the slot is still being named" % how)
	var box := _box(pane)
	assert_not_null(box, "%s: its box is still there" % how)
	assert_eq(box.text if box != null else "", "Before the castle", "%s: with the name typed" % how)
	assert_true(box != null and box.has_focus(), "%s: and the keys" % how)
	assert_not_null(_button(pane, "SaveName"), "%s: its Save beside it" % how)
	assert_true(pane.typed(), "%s: a name typed and not yet saved" % how)
	_unblock()
	await _click(_button(pane, "SaveDone"))
	assert_signal_emitted(pane, "saved", "%s: saved at last" % how)
	assert_signal_emitted(pane, "done", how)
	assert_eq(String(_slot(player, 2)["name"]), "Before the castle", "%s: under the name typed" % how)


func test_a_failed_enter_keeps_the_name_and_its_box() -> void:
	await _fails_then_saves("enter")


func test_a_failed_save_button_keeps_the_name_and_its_box() -> void:
	await _fails_then_saves("save")


func test_a_failed_done_keeps_the_name_and_its_box() -> void:
	await _fails_then_saves("done")


func test_a_save_that_works_closes_the_box_as_before() -> void:
	var player := _begin()
	var pane := await _pane(player)
	await _pick_and_type(pane, 4, "Near the coast")
	await _enter()
	assert_eq(pane.editing, 0, "the box closes")
	assert_null(_box(pane))
	assert_eq(pane.note(), "Saved to slot 4: Near the coast.")


func test_a_failed_quickslot_save_opens_no_box() -> void:
	var player := _begin()
	var pane := await _pane(player)
	_block()
	await _click(_button(pane, "Pick_%d" % SaveSlots.QUICK_SLOT))
	assert_eq(pane.note(), "The adventure could not be saved.")
	assert_eq(pane.editing, 0, "nothing was being named")
	assert_null(_box(pane))
