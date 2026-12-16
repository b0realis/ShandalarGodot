extends GutTest
## THE NAME TYPED OUTLIVES A LOOK AT THE HALL OF FAME (the bug campaign of
## 2026-12-16, hadv-4): Save, slot 3 picked, "Before the castle" typed, the
## Hall of Fame looked at and closed, Done — the slot stayed (Empty) and
## nothing said so: opening the Hall dropped the name being typed, so Done
## had nothing to save (issue #27's rule: Done saves a name typed and not
## yet saved). Now the slots step aside as they are, and come back with the
## name box, its words and the keys; Done saves it, Enter saves it, Escape
## still puts the old name back. Clicks and keys are real ones, pushed
## through a viewport.

const FOLDER := "user://adventure_tests_c1216h_xadv_hall"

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
	var dir := DirAccess.open(FOLDER)
	if dir != null:
		for file_name in dir.get_files():
			dir.remove(file_name)
		DirAccess.remove_absolute(FOLDER)


func _frames(count := 2) -> void:
	for i in count:
		await get_tree().process_frame


func _begin() -> AdventurePlayer:
	var setup := AdventureSetup.new()
	setup.player_name = "Hall Looker"
	setup.color = "green"
	setup.difficulty = 1
	setup.walker = "male"
	setup.seed_text = "4242"
	var record := setup.resolve({})
	var player := AdventurePlayer.begin(record, AdventureSetup.make_world(record))
	player.adventure_id = "xadvhall"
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


## A real Enter key, to what holds the keys.
func _enter() -> void:
	for pressed in [true, false]:
		var key := InputEventKey.new()
		key.keycode = KEY_ENTER
		key.physical_keycode = KEY_ENTER
		key.pressed = pressed
		viewport.push_input(key)
	await _frames()


func _button(pane: Node, button_name: String) -> Button:
	return pane.find_child(button_name, true, false) as Button


func _box(pane: Node) -> LineEdit:
	return pane.find_child("SlotName", true, false) as LineEdit


func _slot(player: AdventurePlayer, slot: int) -> Dictionary:
	return SaveSlots.slots_of(player.adventure_id)[slot - 1]


## Slot [param slot] picked and [param words] typed, with real clicks and keys.
func _typed_into(pane: SaveSlotsPane, slot: int, words: String) -> LineEdit:
	await _click(_button(pane, "Pick_%d" % slot))
	await _frames()
	var box := _box(pane)
	assert_true(box != null and box.has_focus(), "control: the box holds the keys")
	await _type(words)
	assert_true(box != null and box.text.ends_with(words), "control: the keys typed the name")
	return box


## The Hall opened with its button beside Done and closed with Escape (its
## Done): the slots back.
func _look_at_the_hall(pane: SaveSlotsPane) -> void:
	await _click(_button(pane, "SaveHall"))
	await _frames()
	assert_true(pane.hall_shown(), "the Hall of Fame open")
	assert_false(pane.visible, "the slots stepped aside")
	await _action("ui_cancel")
	await _frames(3)
	assert_false(pane.hall_shown(), "the Hall closed")
	assert_true(pane.visible, "the slots back")


func test_done_saves_the_name_typed_before_the_hall_was_looked_at() -> void:
	var player := _begin()
	var pane := await _pane(player)
	await _typed_into(pane, 3, "Before the castle")
	await _look_at_the_hall(pane)
	assert_eq(pane.editing, 3, "slot 3 still being named")
	var box := _box(pane)
	assert_not_null(box, "its name box back")
	if box == null:
		return
	assert_eq(box.text, "Before the castle", "with the words typed")
	assert_true(pane.typed(), "a name typed and not yet saved")
	assert_true(box.has_focus(), "the keys back in the box")
	watch_signals(pane)
	await _click(_button(pane, "SaveDone"))
	assert_signal_emitted(pane, "saved", "Done saved it")
	assert_signal_emitted(pane, "done", "and closed the list")
	assert_false(bool(_slot(player, 3)["empty"]), "slot 3 written")
	assert_eq(String(_slot(player, 3)["name"]), "Before the castle")


func test_enter_after_the_hall_saves_the_name_typed() -> void:
	var player := _begin()
	var pane := await _pane(player)
	await _typed_into(pane, 5, "Kraag")
	await _look_at_the_hall(pane)
	assert_true(_box(pane) != null and _box(pane).has_focus(), "the keys back in the box")
	await _enter()
	assert_eq(pane.note(), "Saved to slot 5: Kraag.", "Enter in the box saves, as before the Hall")
	assert_eq(String(_slot(player, 5)["name"]), "Kraag")


func test_escape_after_the_hall_still_puts_the_old_name_back() -> void:
	var player := _begin()
	SaveSlots.save_into(player, 1, "Old name")
	var pane := await _pane(player)
	await _typed_into(pane, 1, " changed")
	await _look_at_the_hall(pane)
	assert_eq(_box(pane).text if _box(pane) != null else "", "Old name changed", "the words kept")
	await _action("ui_cancel")
	assert_eq(pane.editing, 0, "Escape: the name typed dropped")
	assert_eq(_button(pane, "Pick_1").text, "Old name", "the old name back")
	assert_true(pane.is_inside_tree(), "the list still open")
	watch_signals(pane)
	await _click(_button(pane, "SaveDone"))
	assert_signal_emitted(pane, "done")
	assert_signal_not_emitted(pane, "saved", "nothing typed left to save")


func test_the_hall_with_no_name_being_typed_is_as_before() -> void:
	var player := _begin()
	var pane := await _pane(player)
	await _look_at_the_hall(pane)
	assert_eq(pane.editing, 0)
	assert_null(_box(pane), "no name box")
	assert_false(pane.typed())
	watch_signals(pane)
	await _click(_button(pane, "SaveDone"))
	assert_signal_emitted(pane, "done")
	assert_signal_not_emitted(pane, "saved", "Done saves nothing unasked")
	assert_true(bool(_slot(player, 3)["empty"]), "slot 3 untouched")
