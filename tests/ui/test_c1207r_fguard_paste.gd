extends GutTest
## NO PASTE OF MANY EMOJI REACHES THE ENGINE'S TEXT BOXES (the robustness
## campaign of 2026-12-07). Godot 4.7.2 stops the whole game when a LineEdit
## or a TextEdit holds many emoji between letters — 49 emoji each followed by
## a letter was the fewest measured; a chat line pasted into a deck's name
## did it. The `PasteGuard` autoload meets every box's Ctrl+V, Shift+Insert,
## middle-click and menu Paste before the box: a paste that would leave more
## than [constant TextGuard.EMOJI_MOST] emoji goes in without them; every
## other paste is the box's own. A typed emoji is dropped once the box holds
## that many. The challenge code's box keeps its own check.
##
## The pastes here hold 30 emoji between letters: more than the guard lets
## in, and far fewer than the engine needs to stop (measured safe in every
## box, width and font), so a broken guard fails these tests and never stops
## the run.

const GRIN := 0x1F600

var _clip := ""
var _primary := ""
## What a handler connected after the guard saw: was the event taken?
var _taken: Array[bool] = []


func before_each() -> void:
	_clip = ""
	_primary = ""
	_taken.clear()
	PasteGuard.clipboard_reader = func() -> String: return _clip
	PasteGuard.primary_reader = func() -> String: return _primary


func after_each() -> void:
	PasteGuard.clipboard_reader = Callable()
	PasteGuard.primary_reader = Callable()


## [param pairs] emoji, each followed by a letter.
func _mixed(pairs: int) -> String:
	return (String.chr(GRIN) + "a").repeat(pairs)


func _letters_of(text: String) -> String:
	return TextGuard.without_emoji(text)


## A box in the tree, focused and editing, with a handler after the
## guard's that notes whether the guard took the event — and takes it
## itself when the guard did not, so the box's own paste (which reads the
## headless clipboard, and fails) never runs here.
func _box(box: Control, width := 560.0) -> Control:
	box.custom_minimum_size = Vector2(width, 30 if box is LineEdit else 120)
	add_child_autofree(box)
	box.gui_input.connect(func(event: InputEvent) -> void:
		var key := event as InputEventKey
		var click := event as InputEventMouseButton
		var paste := key != null and key.pressed and key.is_action("ui_paste", true)
		var middle := click != null and click.pressed and click.button_index == MOUSE_BUTTON_MIDDLE
		if paste or middle:
			_taken.append(box.get_viewport().is_input_handled())
			box.accept_event())
	box.grab_focus()
	if box.has_method("edit"):
		box.call("edit")
	return box


func _key(code: Key, ctrl := false, shift := false, unicode := 0) -> void:
	for pressed in [true, false]:
		var key := InputEventKey.new()
		key.keycode = code
		key.physical_keycode = code
		key.ctrl_pressed = ctrl
		key.shift_pressed = shift
		key.unicode = unicode
		key.pressed = pressed
		get_viewport().push_input(key, true)


func _click(at: Vector2, button: MouseButton) -> void:
	for pressed in [true, false]:
		var press := InputEventMouseButton.new()
		press.button_index = button
		press.pressed = pressed
		press.position = at
		press.global_position = at
		get_viewport().push_input(press, true)


func test_ctrl_v_and_shift_insert_leave_the_emoji_out() -> void:
	var box := _box(LineEdit.new()) as LineEdit
	var said: Array[String] = []
	box.text_changed.connect(func(text: String) -> void: said.append(text))
	box.text = "deck "
	box.caret_column = box.text.length()
	_clip = _mixed(30)
	_key(KEY_V, true)
	assert_eq(box.text, "deck " + "a".repeat(30), "the letters go in, the emoji do not")
	assert_eq(box.caret_column, box.text.length(), "the caret after the paste")
	assert_eq(_taken, [true] as Array[bool], "the guard took the paste")
	await get_tree().process_frame
	assert_eq(said, ["deck " + "a".repeat(30)] as Array[String], "text_changed, once, as the box says it")
	# Shift+Insert, over a selection.
	box.select(0, 4)
	_clip = "\tAB" + _mixed(30) + "\n"
	_key(KEY_INSERT, false, true)
	assert_eq(box.text, "AB" + "a".repeat(30) + " " + "a".repeat(30),
		"the selection replaced, control characters left out")
	# Cut to the box's room, as the box cuts a paste.
	box.text = ""
	box.max_length = 70
	_clip = _mixed(30) + "Q".repeat(50)
	_key(KEY_V, true)
	assert_eq(box.text, "a".repeat(30) + "Q".repeat(40))
	assert_eq(_taken, [true, true, true] as Array[bool])


func test_a_paste_that_could_not_stop_the_game_is_the_box_s_own() -> void:
	var box := _box(LineEdit.new()) as LineEdit
	box.text = "x"
	_clip = _mixed(TextGuard.EMOJI_MOST)
	_key(KEY_V, true)
	assert_eq(_taken, [false] as Array[bool], "24 emoji: the guard lets the box paste")
	assert_eq(box.text, "x", "and puts nothing in itself")
	# The box's own count: what it holds, without the selection a paste
	# replaces, and only as much as max_length lets in.
	box.text = _mixed(20)
	assert_false(PasteGuard._would_crash(box, _mixed(4), true))
	assert_true(PasteGuard._would_crash(box, _mixed(5), true))
	box.select(0, 10)
	assert_false(PasteGuard._would_crash(box, _mixed(9), true), "five emoji selected, replaced")
	box.deselect()
	box.max_length = 44
	assert_false(PasteGuard._would_crash(box, _mixed(30), true), "room for four letters: no emoji past 24")
	assert_false(PasteGuard._would_crash(box, "\n\t", true), "nothing to paste")
	# A box not editing takes no paste: the guard stays out too.
	box.max_length = 0
	box.text = ""
	box.unedit()
	_clip = _mixed(30)
	_key(KEY_V, true)
	assert_eq(box.text, "")


func test_a_middle_click_leaves_the_emoji_out() -> void:
	var box := _box(LineEdit.new()) as LineEdit
	box.text = "name"
	box.select(0, 2)
	var at := box.caret_column
	_primary = "  " + _mixed(30)
	_click(box.get_global_rect().get_center(), MOUSE_BUTTON_MIDDLE)
	assert_eq(_taken, [true] as Array[bool])
	assert_eq(box.text, "name".insert(at, "  " + "a".repeat(30)), "the selection dropped, not replaced")
	assert_false(box.has_selection())
	assert_true(box.has_focus())
	# A few emoji: the box's own middle-click (none here, headless).
	box.text = "name"
	_primary = _mixed(3)
	_click(box.get_global_rect().get_center(), MOUSE_BUTTON_MIDDLE)
	assert_eq(_taken, [true, false] as Array[bool])
	assert_eq(box.text, "name")


func test_the_menu_s_paste_leaves_the_emoji_out_and_its_other_items_work() -> void:
	var box := _box(LineEdit.new()) as LineEdit
	box.text = "abc"
	_click(box.get_global_rect().get_center(), MOUSE_BUTTON_RIGHT)
	var menu := box.get_menu()
	menu.hide()
	var links := menu.id_pressed.get_connections()
	assert_eq(links.size(), 1, "one answer to the menu: the guard's, in place of the box's")
	assert_eq((links[0]["callable"] as Callable).get_object(), PasteGuard)
	box.caret_column = 3
	_clip = _mixed(30)
	menu.id_pressed.emit(LineEdit.MENU_PASTE)
	assert_eq(box.text, "abc" + "a".repeat(30))
	menu.id_pressed.emit(LineEdit.MENU_SELECT_ALL)
	assert_eq(box.get_selected_text(), box.text, "Select All, the box's own")
	menu.id_pressed.emit(LineEdit.MENU_CLEAR)
	assert_eq(box.text, "", "Clear, the box's own")
	# A second right-click watches the menu once.
	_click(box.get_global_rect().get_center(), MOUSE_BUTTON_RIGHT)
	box.get_menu().hide()
	assert_eq(menu.id_pressed.get_connections().size(), 1)


func test_a_typed_emoji_is_dropped_once_the_box_holds_the_most() -> void:
	var box := _box(LineEdit.new()) as LineEdit
	box.text = _mixed(TextGuard.EMOJI_MOST - 1)
	box.caret_column = box.text.length()
	_key(KEY_NONE, false, false, GRIN)
	assert_eq(TextGuard.emoji_count(box.text), TextGuard.EMOJI_MOST, "up to the most, typed as ever")
	_key(KEY_NONE, false, false, GRIN)
	assert_eq(TextGuard.emoji_count(box.text), TextGuard.EMOJI_MOST, "past it, dropped")
	_key(KEY_B, false, false, 0x62)
	assert_true(box.text.ends_with("b"), "letters as ever")


func test_every_text_box_is_watched_a_spin_box_s_and_a_text_edit() -> void:
	var spin := SpinBox.new()
	spin.custom_minimum_size = Vector2(200, 30)
	add_child_autofree(spin)
	var inner := spin.get_line_edit()
	inner.gui_input.connect(func(event: InputEvent) -> void:
		var key := event as InputEventKey
		if key != null and key.pressed and key.is_action("ui_paste", true):
			_taken.append(inner.get_viewport().is_input_handled())
			inner.accept_event())
	inner.grab_focus()
	inner.edit()
	inner.text = ""
	_clip = ("1" + String.chr(GRIN)).repeat(30)
	_key(KEY_V, true)
	assert_eq(_taken, [true] as Array[bool], "the SpinBox's own box is watched")
	assert_eq(inner.text, "1".repeat(30))
	# A TextEdit: Ctrl+V, the menu, a middle-click where it is clicked.
	_taken.clear()
	var notes := _box(TextEdit.new()) as TextEdit
	var changed: Array[int] = [0]
	notes.text_changed.connect(func() -> void: changed[0] += 1)
	notes.text = "first line\n"
	notes.set_caret_line(1)
	await get_tree().process_frame
	changed[0] = 0
	_clip = "gg\n" + _mixed(30)
	_key(KEY_V, true)
	assert_eq(_taken, [true] as Array[bool])
	assert_eq(notes.text, "first line\ngg\n" + "a".repeat(30), "new lines kept in a TextEdit")
	await get_tree().process_frame
	assert_gt(changed[0], 0, "the TextEdit says text_changed")
	_click(notes.get_global_rect().get_center(), MOUSE_BUTTON_RIGHT)
	notes.get_menu().hide()
	notes.select_all()
	_clip = "z" + _mixed(30)
	notes.get_menu().id_pressed.emit(TextEdit.MENU_PASTE)
	assert_eq(notes.text, "z" + "a".repeat(30), "the menu's Paste over the selection")
	notes.text = "top\nbottom"
	_primary = _mixed(30)
	_click(notes.get_global_rect().position + Vector2(8, 8), MOUSE_BUTTON_MIDDLE)
	assert_eq(notes.get_line_count(), 2)
	assert_eq(TextGuard.emoji_count(notes.text), 0)
	assert_eq(notes.text.length(), "top\nbottom".length() + 30, "the letters in, where clicked")
	assert_true(notes.get_line(0).contains("a".repeat(30)), "on the line clicked")
	# A TextEdit lays out each line apart: its lines are counted one by one.
	var line := _mixed(20)
	notes.text = "\n".join(PackedStringArray([line, line, line, line, line]))
	notes.set_caret_line(4)
	assert_false(PasteGuard._would_crash(notes, _mixed(4), true), "100 emoji in all, 24 on the line")
	assert_true(PasteGuard._would_crash(notes, _mixed(5), true), "25 on the line the paste lands on")
	assert_false(PasteGuard._would_crash(notes, "x\n" + _mixed(20) + "\ny", true), "20 on a line of its own")
	assert_true(PasteGuard._would_crash(notes, _mixed(10), false, 2), "a middle-click's line")
	notes.text = "\n" + line
	notes.set_caret_line(0)
	notes.set_caret_column(0)
	notes.grab_focus()
	_key(KEY_NONE, false, false, GRIN)
	assert_eq(TextGuard.emoji_count(notes.get_line(0)), 1, "a typed emoji on a free line")
	notes.text = _mixed(TextGuard.EMOJI_MOST)
	notes.set_caret_column(notes.get_line(0).length())
	_key(KEY_NONE, false, false, GRIN)
	assert_eq(TextGuard.emoji_count(notes.text), TextGuard.EMOJI_MOST, "dropped on a full one")


func test_a_box_with_its_own_check_is_left_to_it() -> void:
	var box := _box(LineEdit.new()) as LineEdit
	box.set_meta(TextGuard.OWN_PASTE, true)
	box.text = "SHC-"
	_clip = _mixed(30)
	_key(KEY_V, true)
	assert_eq(_taken, [false] as Array[bool], "the guard stays out")
	assert_eq(box.text, "SHC-")
	_click(box.get_global_rect().get_center(), MOUSE_BUTTON_RIGHT)
	box.get_menu().hide()
	var links := box.get_menu().id_pressed.get_connections()
	assert_eq(links.size(), 1)
	assert_eq((links[0]["callable"] as Callable).get_object(), box, "the box's menu is its own")
	# The challenge code's box carries the mark.
	var source := (load("res://game/adventure/handicap_window.gd") as GDScript).source_code
	assert_true(source.contains("_code.set_meta(TextGuard.OWN_PASTE, true)"))


func test_watching_every_node_costs_little() -> void:
	var holder := Control.new()
	add_child_autofree(holder)
	var nodes: Array[Control] = []
	for i in 5000:
		nodes.append(Control.new())
	for node in nodes:
		holder.add_child(node)
	for node in nodes:
		holder.remove_child(node)
	get_tree().node_added.disconnect(PasteGuard._on_node_added)
	var t0 := Time.get_ticks_usec()
	for node in nodes:
		holder.add_child(node)
	var bare := Time.get_ticks_usec() - t0
	get_tree().node_added.connect(PasteGuard._on_node_added)
	for node in nodes:
		holder.remove_child(node)
	t0 = Time.get_ticks_usec()
	for node in nodes:
		holder.add_child(node)
	var watched := Time.get_ticks_usec() - t0
	var each := float(watched - bare) / nodes.size()
	gut.p("5,000 nodes added: %.1f ms watched, %.1f ms bare, %.2f us a node" % [watched / 1000.0, bare / 1000.0, each])
	assert_lt(each, 20.0, "the guard's look at a node that is no text box")
