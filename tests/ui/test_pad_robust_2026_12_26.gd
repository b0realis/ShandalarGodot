extends GutTest
## A CONTROLLER NEVER LOSES THE POINTER (campaign 2026-12-26; a player: the
## controller *"sometimes fails to recognize where the pointer is, leading to
## soft locks needing to use analog stick"*; the owner: *"We should really
## have a good and robust controller support"*).
##
## The D-pad alone, against every way it was found dead:
##   1. more covered cards ahead than a hop used to try;
##   2. a tooltip over the next button, and one up while the hero should walk;
##   3. a mouse event that moved nothing;
##   4. text fields, lists, tables, tabs, scrolling texts;
##   5. the pointer on nothing, with nothing ahead;
##   6. a file box and a popup that is no menu;
##   7. the Deck Builder's cards;
## and what came with them: a held direction hops on, a window that opens
## takes the pointer, one mark on the screen, two devices telling of one
## stick, another program taking the screen, the rail of phases.

var layer: Node
var _saved: Variant = null
var _stage: CanvasLayer
var _table: Control
var _xform: Transform2D
var _presses := {}


func before_each() -> void:
	layer = get_tree().root.get_node_or_null("PadControls")
	layer._mouse_at = Vector2.INF   # no script before this one has moved the mouse
	_xform = get_tree().root.get_final_transform()
	_saved = Settings.get_value(PadControls.KEY, null) if Settings.has_value(PadControls.KEY) else null
	_presses.clear()
	_stage = CanvasLayer.new()
	_stage.layer = 200
	add_child_autofree(_stage)
	# A ground over the runner's own panel: nothing of it is a target here.
	_table = Control.new()
	_table.size = Vector2(4000, 4000)
	_table.mouse_filter = Control.MOUSE_FILTER_STOP
	_stage.add_child(_table)
	layer.choose(PadControls.ON)


func after_each() -> void:
	for axis in 6:
		_tilt(axis, 0.0, 0)
		_tilt(axis, 0.0, 1)
	Input.flush_buffered_events()
	if _saved == null:
		Settings.clear_value(PadControls.KEY)
	else:
		Settings.set_value(PadControls.KEY, _saved)
	layer.set_active(false)
	layer.apply_settings()
	get_viewport().gui_release_focus()
	await get_tree().process_frame


func _add_button(text: String, at: Vector2, size := Vector2(120, 40), parent: Control = null) -> Button:
	var button := Button.new()
	button.text = text
	button.position = at
	button.size = size
	button.pressed.connect(func() -> void: _presses[text] = int(_presses.get(text, 0)) + 1)
	(_table if parent == null else parent).add_child(button)
	return button


func _cover(rect: Rect2) -> Panel:
	var panel := Panel.new()
	panel.position = rect.position
	panel.size = rect.size
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_table.add_child(panel)
	return panel


func _layer_of_cards() -> Control:
	var cards := Control.new()
	cards.size = Vector2(1280, 800)
	cards.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_table.add_child(cards)
	return cards


func _pad(button: int, pressed: bool, device := 0) -> void:
	var jb := InputEventJoypadButton.new()
	jb.button_index = button as JoyButton
	jb.pressed = pressed
	jb.device = device
	Input.parse_input_event(jb)


func _tilt(axis: int, value: float, device := 0) -> void:
	var jm := InputEventJoypadMotion.new()
	jm.axis = axis as JoyAxis
	jm.axis_value = value
	jm.device = device
	Input.parse_input_event(jm)


func _mouse_to(at: Vector2) -> void:
	var mm := InputEventMouseMotion.new()
	mm.position = _xform * at
	mm.global_position = mm.position
	mm.device = 0
	Input.parse_input_event(mm)


func _settle() -> void:
	await get_tree().process_frame
	await get_tree().process_frame


func _tap(button: int) -> void:
	_pad(button, true)
	await _settle()
	_pad(button, false)
	await _settle()


## The mouse lies at [param at], and the pad's next press wakes there.
func _from(at: Vector2) -> void:
	_mouse_to(at)
	await _settle()


# ------------------------------------------------- 1. covered cards --

func test_a_full_table_under_a_window_does_not_use_up_the_hop() -> void:
	var cards := _layer_of_cards()
	for i in 12:
		_add_button("card", Vector2(700 + i * 20, 380), Vector2(18, 40), cards)
	_cover(Rect2(600, 200, 500, 400))
	var ok := _add_button("OK", Vector2(960, 500))
	await _from(Vector2(640, 400))
	await _tap(JOY_BUTTON_DPAD_RIGHT)
	assert_eq(layer._hovered(), ok, "past twelve covered cards to the window's button")
	await _tap(JOY_BUTTON_A)
	assert_eq(_presses, {"OK": 1})


func test_covered_cards_in_the_near_cone_leave_the_wide_one() -> void:
	var cards := _layer_of_cards()
	_add_button("card", Vector2(700, 380), Vector2(28, 40), cards)
	_cover(Rect2(600, 60, 500, 700))
	var ok := _add_button("OK", Vector2(660, 640), Vector2(60, 40))
	await _from(Vector2(640, 400))
	# The button: 50 along, 260 across - outside the near cone, inside the wide.
	await _tap(JOY_BUTTON_DPAD_RIGHT)
	assert_eq(layer._hovered(), ok)


# ------------------------------------------------------ 2. tooltips --

func test_a_tooltip_over_the_next_button_is_no_cover() -> void:
	var first := _add_button("first", Vector2(300, 200))
	first.tooltip_text = "A hint of some length\nof three lines\nover what is below"
	var second := _add_button("second", Vector2(300, 245), Vector2(300, 40))
	_add_button("third", Vector2(300, 500), Vector2(300, 40))
	await _from(Vector2(360, 100))
	await _tap(JOY_BUTTON_DPAD_DOWN)
	assert_eq(layer._hovered(), first, "control")
	await wait_seconds(1.0)
	var tips := get_tree().root.get_embedded_subwindows().filter(
		func(w: Window) -> bool: return w.visible and UiChrome.is_tip(w))
	assert_eq(tips.size(), 1, "control: the hint is up")
	assert_true(tips.size() == 1 and Rect2(tips[0].position, tips[0].size).has_point(
		layer._on_screen(second).get_center()), "control: over the next button's middle")
	assert_false(UiChrome.window_open(get_tree().root), "and is no open window")
	await _tap(JOY_BUTTON_DPAD_DOWN)
	assert_eq(layer._hovered(), second, "the next button, not the one after it")


func test_a_menu_is_an_open_window() -> void:
	var menu := PopupMenu.new()
	menu.add_item("one")
	_stage.add_child(menu)
	menu.popup(Rect2i(300, 300, 100, 60))
	await _settle()
	assert_true(UiChrome.window_open(get_tree().root))
	menu.hide()
	assert_false(UiChrome.window_open(get_tree().root))


# --------------------------------------------------- 3. a still mouse --

func test_a_mouse_event_without_a_move_leaves_the_pad_its_pointer() -> void:
	var first := _add_button("first", Vector2(300, 200))
	var second := _add_button("second", Vector2(300, 300))
	await _from(Vector2(360, 100))
	await _tap(JOY_BUTTON_DPAD_DOWN)
	assert_eq(layer._hovered(), first, "control")
	_mouse_to(Vector2(360, 100))
	await _settle()
	assert_true(layer.is_awake(), "the mouse's place told again: the pad keeps the pointer")
	assert_eq(layer._hovered(), first, "and what is under it")
	await _tap(JOY_BUTTON_DPAD_DOWN)
	assert_eq(layer._hovered(), second, "the walk goes on from where it stood")
	# A slow move adds up.
	for i in 4:
		_mouse_to(Vector2(361 + i, 100))
		await _settle()
	assert_true(not layer.is_awake(), "moved: the mouse has it")
	assert_almost_eq(layer.pointer(), Vector2(364, 100), Vector2(0.1, 0.1))


# ------------------------------------- 4. fields, lists, tables, tabs --

func test_a_text_field_is_a_target_and_a_read_only_one_is_not() -> void:
	_add_button("above", Vector2(300, 100))
	var shut := LineEdit.new()
	shut.editable = false
	shut.position = Vector2(300, 160)
	shut.size = Vector2(200, 36)
	_table.add_child(shut)
	var field := LineEdit.new()
	field.position = Vector2(300, 220)
	field.size = Vector2(200, 36)
	_table.add_child(field)
	await _from(Vector2(360, 120))
	await _tap(JOY_BUTTON_DPAD_DOWN)
	assert_eq(layer._hovered(), field)
	await _tap(JOY_BUTTON_A)
	assert_true(field.has_focus(), "A clicks into it")


func test_a_list_is_walked_row_by_row_and_left_at_its_end() -> void:
	var above := _add_button("above", Vector2(300, 100))
	var list := ItemList.new()
	list.position = Vector2(300, 160)
	list.size = Vector2(220, 150)
	for i in 20:
		list.add_item("row %d" % i)
	_table.add_child(list)
	var below := _add_button("below", Vector2(300, 330))
	await _from(Vector2(360, 120))
	await _tap(JOY_BUTTON_DPAD_DOWN)
	for i in 20:
		assert_eq(layer._hovered(), list, "row %d: on the list" % i)
		var at: Vector2 = layer.pointer() - list.get_global_rect().position
		assert_eq(list.get_item_at_position(at, true), i, "row %d under the pointer, in sight" % i)
		if i == 7:
			await _tap(JOY_BUTTON_A)
			assert_eq(Array(list.get_selected_items()), [7], "A chooses it, as a click does")
		await _tap(JOY_BUTTON_DPAD_DOWN)
	assert_eq(layer._hovered(), below, "past the last row, on")
	await _tap(JOY_BUTTON_DPAD_UP)
	assert_eq(layer._hovered(), list, "back up: the row nearest")
	var last: Vector2 = layer.pointer() - list.get_global_rect().position
	assert_eq(list.get_item_at_position(last, true), 19)
	list.get_v_scroll_bar().value = 0
	await _from(Vector2(360, 170))
	await _tap(JOY_BUTTON_DPAD_UP)
	assert_eq(layer._hovered(), above, "and off its top")


func test_a_table_is_walked_row_by_row() -> void:
	_add_button("above", Vector2(300, 100))
	var tree := Tree.new()
	tree.hide_root = true
	tree.position = Vector2(300, 160)
	tree.size = Vector2(220, 150)
	_table.add_child(tree)
	var root := tree.create_item()
	for i in 12:
		tree.create_item(root).set_text(0, "row %d" % i)
	var below := _add_button("below", Vector2(300, 330))
	await _from(Vector2(360, 120))
	await _tap(JOY_BUTTON_DPAD_DOWN)
	for i in 12:
		assert_eq(layer._hovered(), tree, "row %d" % i)
		var at: Vector2 = layer.pointer() - tree.get_global_rect().position
		var item := tree.get_item_at_position(at)
		assert_eq(item.get_text(0) if item != null else "", "row %d" % i)
		await _tap(JOY_BUTTON_DPAD_DOWN)
	assert_eq(layer._hovered(), below)


func test_tabs_are_walked_sideways() -> void:
	_add_button("above", Vector2(300, 100))
	var tabs := TabContainer.new()
	tabs.position = Vector2(300, 160)
	tabs.size = Vector2(500, 200)
	for word in ["one", "two", "three"]:
		var page := Control.new()
		page.name = word
		tabs.add_child(page)
	_table.add_child(tabs)
	await _from(Vector2(320, 120))
	await _tap(JOY_BUTTON_DPAD_DOWN)
	assert_eq(layer._hovered(), tabs.get_tab_bar())
	await _tap(JOY_BUTTON_DPAD_RIGHT)
	await _tap(JOY_BUTTON_DPAD_RIGHT)
	await _tap(JOY_BUTTON_A)
	assert_eq(tabs.current_tab, 2, "the third tab")


func test_a_text_that_scrolls_itself_is_a_page_of_words() -> void:
	_add_button("above", Vector2(300, 100))
	var words := RichTextLabel.new()
	words.position = Vector2(300, 160)
	words.size = Vector2(300, 80)
	words.text = "line\n".repeat(40)
	_table.add_child(words)
	await _settle()
	await _from(Vector2(360, 120))
	await _tap(JOY_BUTTON_DPAD_DOWN)
	assert_eq(layer._hovered(), words)
	await _tap(JOY_BUTTON_DPAD_DOWN)
	assert_gt(words.get_v_scroll_bar().value, 0.0, "down scrolls it")


# --------------------------------------------------- 5. on nothing --

func test_from_nothing_any_way_leads_to_the_nearest() -> void:
	var one := _add_button("one", Vector2(300, 200))
	for button in [JOY_BUTTON_DPAD_DOWN, JOY_BUTTON_DPAD_RIGHT]:
		_mouse_to(Vector2(800, 600))
		await _settle()
		await _tap(button)
		assert_eq(layer._hovered(), one, "nothing that way: the nearest there is")
		var at: Vector2 = layer.pointer()
		await _tap(button)
		assert_eq(layer.pointer(), at, "on a target it stays, with nothing ahead")
		_mouse_to(Vector2(790, 600))
		await _settle()


# ------------------------------------------------------ held, followed --

func test_a_direction_held_hops_on_until_it_is_let_go() -> void:
	var row: Array[Button] = []
	for i in 12:
		row.append(_add_button("b%d" % i, Vector2(100 + i * 90, 300), Vector2(80, 40)))
	await _from(Vector2(60, 320))
	_pad(JOY_BUTTON_DPAD_RIGHT, true)
	await _settle()
	assert_eq(layer._hovered(), row[0], "one press, one hop")
	await wait_seconds(PadControls.REPEAT_AFTER + 3.5 * PadControls.REPEAT_EVERY)
	var on := row.find(layer._hovered())
	assert_between(on, 2, 6, "held: on and on")
	_pad(JOY_BUTTON_DPAD_RIGHT, false)
	await _settle()
	on = row.find(layer._hovered())
	await wait_seconds(0.3)
	assert_eq(row.find(layer._hovered()), on, "let go: it stands")


func test_a_window_that_opens_takes_the_pointer_from_nothing() -> void:
	var open := _add_button("open", Vector2(300, 200))
	var box := _cover(Rect2(250, 150, 600, 400))
	box.hide()
	var yes := _add_button("yes", Vector2(400, 300), Vector2(120, 40), box)
	open.pressed.connect(func() -> void:
		box.show()
		yes.grab_focus())
	await _from(Vector2(360, 100))
	await _tap(JOY_BUTTON_DPAD_DOWN)
	await _tap(JOY_BUTTON_A)
	assert_true(box.visible, "control: open")
	assert_ne(layer._hovered(), yes, "not inside a double-click of the press that opened it")
	await _tap(JOY_BUTTON_A)
	assert_eq(int(_presses.get("yes", 0)), 0, "so a second quick A answers nothing")
	await wait_seconds(0.5)
	assert_eq(layer._hovered(), yes, "then the pointer is on the button it rings")
	await _tap(JOY_BUTTON_A)
	assert_eq(int(_presses.get("yes", 0)), 1)


func test_the_pointer_is_never_taken_off_a_button() -> void:
	var here := _add_button("here", Vector2(300, 200))
	var other := _add_button("other", Vector2(700, 200))
	await _from(Vector2(360, 100))
	await _tap(JOY_BUTTON_DPAD_DOWN)
	other.grab_focus()
	await wait_seconds(0.5)
	assert_eq(layer._hovered(), here)
	assert_false(other.has_focus(true), "and one mark on the screen: the ring there is not drawn")
	assert_true(other.has_focus(), "the button keeps the focus")


# ---------------------------------------------- 6. windows of the engine --

func test_a_file_box_is_walked_and_closed_by_the_pad_alone() -> void:
	DirAccess.make_dir_absolute("user://a_pad_folder")
	var open := _add_button("open", Vector2(300, 60))
	var box := FileDialog.new()
	box.use_native_dialog = false
	box.access = FileDialog.ACCESS_USERDATA
	box.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	_stage.add_child(box)
	# Sized once more after it opens: headless, a window opens at its least.
	var show_box := func() -> void:
		box.popup(Rect2i(200, 150, 800, 500))
		box.size = Vector2i(800, 500)
	open.pressed.connect(show_box)
	await _from(Vector2(360, 20))
	await _tap(JOY_BUTTON_DPAD_DOWN)
	await _tap(JOY_BUTTON_A)
	await wait_seconds(0.6)
	assert_true(box.visible and box.has_focus(), "control: the box has the pad")
	assert_true(Rect2(box.position, box.size).has_point(layer.pointer()), "the pointer started inside it")
	var seen := {}
	for button in [JOY_BUTTON_DPAD_DOWN, JOY_BUTTON_DPAD_RIGHT, JOY_BUTTON_DPAD_UP, JOY_BUTTON_DPAD_LEFT]:
		for i in 14:
			await _tap(button)
			seen[layer._hovered()] = true
	assert_gt(seen.size(), 4, "the D-pad walks its places")
	assert_false(seen.has(open) or seen.has(null), "and stays in it")
	# A folder opens by two quick As on its row, the double-click they are.
	var list: ItemList = null
	for node in box.find_children("*", "ItemList", true, false):
		for i in (node as ItemList).item_count:
			if (node as ItemList).get_item_text(i) == "a_pad_folder" and (node as ItemList).is_visible_in_tree():
				list = node
				PadRows.show_item(list, i)
				await wait_seconds(0.4)
				layer._hover(layer._placed(list) * PadRows._item_rect(list, i).get_center())
	assert_not_null(list, "control: the folder is listed")
	assert_eq(layer._hovered(), list, "control: the pointer is on it")
	_pad(JOY_BUTTON_A, true)
	_pad(JOY_BUTTON_A, false)
	_pad(JOY_BUTTON_A, true)
	_pad(JOY_BUTTON_A, false)
	await wait_seconds(0.4)
	assert_true(box.current_dir.ends_with("a_pad_folder"), "opened: %s" % box.current_dir)
	var cancel: Control = null
	for target: Control in layer._targets(box, layer._frame_of(box)):
		if target == box.get_cancel_button():
			cancel = target
	assert_not_null(cancel, "Cancel is one of them")
	layer._hover(layer._aim(cancel))
	await wait_seconds(0.4)
	await _tap(JOY_BUTTON_A)
	assert_false(box.visible, "A on Cancel closes it")
	show_box.call()
	await wait_seconds(0.4)
	await _tap(JOY_BUTTON_B)
	assert_false(box.visible, "and so does B")
	await _tap(JOY_BUTTON_DPAD_UP)
	assert_eq(layer._hovered(), open, "the game's own buttons again")
	DirAccess.remove_absolute("user://a_pad_folder")


func test_the_arrow_is_drawn_over_windows_and_steps_aside_for_a_menu() -> void:
	assert_gt(layer._layer.layer, 1024, "the engine draws its own windows on 1024")
	var choice := OptionButton.new()
	for word in ["one", "two", "three"]:
		choice.add_item(word)
	choice.position = Vector2(300, 200)
	choice.size = Vector2(160, 40)
	_table.add_child(choice)
	await _from(Vector2(360, 100))
	await _tap(JOY_BUTTON_DPAD_DOWN)
	assert_true(layer._arrow.visible, "control: the arrow is up")
	await _tap(JOY_BUTTON_A)
	assert_true(choice.get_popup().visible, "control: the list is open")
	assert_false(layer._arrow.visible, "the lit row is the pointer there")
	await _tap(JOY_BUTTON_B)
	await wait_seconds(0.3)
	assert_false(choice.get_popup().visible, "control: closed")
	assert_true(layer._arrow.visible, "and the arrow is back")


func test_the_embark_s_colors_are_picked_by_the_pad_alone() -> void:
	var embark: Control = load("res://game/adventure/embark_screen.tscn").instantiate()
	_stage.add_child(embark)
	await wait_process_frames(5)
	var swatch: Button = embark._figure_swatches[0]
	layer._wake()
	layer._hover(layer._aim(swatch))
	await _tap(JOY_BUTTON_A)
	await wait_seconds(0.6)
	var popup: PopupPanel = embark._figure_popup
	assert_true(popup != null and popup.visible, "control: the colors are open")
	assert_true(Rect2(popup.position, popup.size).has_point(layer.pointer()), "the pointer is in them")
	var first: Control = layer._hovered()
	await _tap(JOY_BUTTON_DPAD_RIGHT)
	var second: Control = layer._hovered()
	assert_true(second is Button and second != first, "Right: the next color")
	await _tap(JOY_BUTTON_A)
	assert_false(popup.visible, "A picks it")
	assert_false(embark.setup.figure_colors.is_empty(), "and the figure wears it")


# -------------------------------------------- 7. the Deck Builder's cards --

func test_the_deck_builder_s_strip_is_walked_card_by_card() -> void:
	var names := ["Abu Ja'far", "Air Elemental", "Black Lotus", "Counterspell", "Disenchant", "Earthquake",
		"Fireball", "Giant Growth", "Healing Salve", "Lightning Bolt", "Mox Jet", "Nightmare"]
	var entries := []
	for name: String in names:
		entries.append([CardRegistry.get_card(name), 1])
	var strip := CardArea.new(false)
	strip.position = Vector2(100, 500)
	strip.size = Vector2(620, 130)
	_table.add_child(strip)
	strip.set_entries(entries)
	var above := _add_button("above", Vector2(100, 400), Vector2(620, 40))
	var shown := strip.page_size()
	assert_lt(shown, names.size(), "control: more cards than the strip holds")
	var clicked: Array[String] = []
	strip.card_activated.connect(func(name: String) -> void: clicked.append(name))
	await _from(Vector2(150, 420))
	await _tap(JOY_BUTTON_DPAD_DOWN)
	for i in names.size():
		var node: Node = layer._hovered()
		while node != null and not (node is CardArea.Cell):
			node = node.get_parent()
		assert_eq((node as CardArea.Cell).card_name if node != null else "", names[i], "card %d" % i)
		if i < names.size() - 1:
			await _tap(JOY_BUTTON_DPAD_RIGHT)
	await _tap(JOY_BUTTON_A)
	assert_eq(clicked, ["Nightmare"] as Array[String], "A is the click on it")
	await _tap(JOY_BUTTON_DPAD_UP)
	assert_eq(layer._hovered(), above, "Up leaves the strip")


func test_the_deck_area_is_walked_in_rows() -> void:
	var deck := CardArea.new(true)
	deck.position = Vector2(100, 100)
	deck.size = Vector2(MiniCard.SIZE.x * 3 + 60, MiniCard.SIZE.y * 2 + 30)
	_table.add_child(deck)
	var entries := []
	for name: String in ["Forest", "Island", "Mountain", "Plains", "Swamp", "Fireball", "Air Elemental",
			"Black Lotus", "Counterspell", "Disenchant"]:
		entries.append([CardRegistry.get_card(name), 1])
	deck.set_entries(entries)
	await _settle()
	var across := deck.columns()
	assert_gt(across, 1, "control")
	assert_eq(deck._beside(0, Vector2.LEFT), -1, "its left edge")
	assert_eq(deck._beside(0, Vector2.RIGHT), 1)
	assert_eq(deck._beside(across - 1, Vector2.RIGHT), -1, "a row's end is an edge, no line feed")
	assert_eq(deck._beside(0, Vector2.DOWN), across)
	assert_eq(deck._beside(0, Vector2.UP), -1)
	assert_eq(deck._beside(9, Vector2.DOWN), -1, "below the last row")
	assert_eq(deck._beside(8 if across == 3 else 9 - across, Vector2.DOWN), 9, "a short last row: its last card")


# ------------------------------------------------------- the rail, two pads --

func test_the_rail_of_phases_stops_a_hop_on_its_way_in_only() -> void:
	var side := _add_button("side", Vector2(40, 300))
	var card := _add_button("card", Vector2(500, 300))
	var rail := Control.new()
	rail.position = Vector2(300, 300)
	rail.size = Vector2(40, 40)
	rail.mouse_filter = Control.MOUSE_FILTER_STOP
	rail.set_meta(PadControls.TARGET_META, PadControls.EDGE)
	_table.add_child(rail)
	await _from(Vector2(100, 320))
	await _tap(JOY_BUTTON_DPAD_RIGHT)
	assert_eq(layer._hovered(), rail, "Right from the side: the rail")
	await _tap(JOY_BUTTON_DPAD_RIGHT)
	assert_eq(layer._hovered(), card, "then the table")
	await _tap(JOY_BUTTON_DPAD_LEFT)
	assert_eq(layer._hovered(), side, "Left from the table: past it")


func test_a_second_device_at_rest_does_not_let_the_stick_go() -> void:
	await _from(Vector2(300, 300))
	_tilt(JOY_AXIS_LEFT_X, 0.8, 0)
	_tilt(JOY_AXIS_LEFT_X, 0.8, 1)
	_tilt(JOY_AXIS_LEFT_X, 0.0, 1)
	await wait_seconds(0.2)
	var at: Vector2 = layer.pointer()
	assert_gt(at.x, 310.0, "still held on the one: the pointer moves")
	_tilt(JOY_AXIS_LEFT_X, 0.0, 0)
	await _settle()
	at = layer.pointer()
	await wait_seconds(0.1)
	assert_eq(layer.pointer(), at, "at rest on both: it stands")


func test_another_program_taking_the_screen_lets_everything_go() -> void:
	await _from(Vector2(300, 300))
	_tilt(JOY_AXIS_LEFT_X, 0.8)
	_pad(JOY_BUTTON_A, true)
	await _settle()
	assert_true(layer._left_held, "control: held")
	layer._notification(NOTIFICATION_APPLICATION_FOCUS_OUT)
	assert_false(layer._left_held)
	var at: Vector2 = layer.pointer()
	await wait_seconds(0.1)
	assert_eq(layer.pointer(), at, "nothing drives the pointer on")
	_pad(JOY_BUTTON_A, false)
	await _settle()
