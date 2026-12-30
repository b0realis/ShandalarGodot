extends GutTest
## THE POINTER GOES WHERE THE QUESTION IS (campaign 2026-12-30), the pad
## layer's own rules on a plain stage ([PadControls]; the duel's side is
## `test_pad_duel_2026_12_30.gd`). Two players: *"prevent cursor going through
## all possible options using cross if you are expected to select a specific
## type of tile / card"*, *"improve auto-focus tied to pop-up events"*,
## *"improve the behavior of scrolling bars with a controller"*.

## A screen that asks: its answers by name.
class Asker extends Control:
	var question := ""
	var only := true
	var answers: Array = []
	var taken: Array = []
	var beside: Array = []

	func _init() -> void:
		add_to_group(PadControls.ASK_GROUP)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func pad_question() -> String:
		return question

	func pad_only() -> bool:
		return only

	func pad_ask(control: Control) -> int:
		if control in answers: return PadControls.Ask.ANSWER
		if control in taken: return PadControls.Ask.TAKEN
		return PadControls.Ask.BESIDE if control in beside else PadControls.Ask.NO

	func pad_order(list: Array, _from: Vector2) -> Array:
		return answers.filter(func(control: Control) -> bool: return control in list)


const LONG := 0.4   # past the double-click

var layer: Node
var _stage: CanvasLayer
var _table: Control
var _asker: Asker
var _saved := {}
var _presses := {}
var _xform: Transform2D


func before_each() -> void:
	layer = get_tree().root.get_node_or_null("PadControls")
	layer._mouse_at = Vector2.INF
	_xform = get_tree().root.get_final_transform()
	for key in [PadControls.KEY, PadControls.JUMP_KEY]:
		_saved[key] = Settings.get_value(key, null) if Settings.has_value(key) else null
	Settings.clear_value(PadControls.JUMP_KEY)
	_presses.clear()
	_stage = CanvasLayer.new()
	_stage.layer = 200
	add_child_autofree(_stage)
	_table = Control.new()
	_table.size = Vector2(4000, 4000)
	_table.mouse_filter = Control.MOUSE_FILTER_STOP
	_stage.add_child(_table)
	_asker = Asker.new()
	_stage.add_child(_asker)
	layer.choose(PadControls.ON)


func after_each() -> void:
	for axis in 6:
		_tilt(axis, 0.0)
	Input.flush_buffered_events()
	for key: String in _saved:
		if _saved[key] == null:
			Settings.clear_value(key)
		else:
			Settings.set_value(key, _saved[key])
	layer.set_active(false)
	layer.apply_settings()
	get_viewport().gui_release_focus()
	await get_tree().process_frame


func _button(text: String, at: Vector2, parent: Control = null, size := Vector2(120, 40)) -> Button:
	var button := Button.new()
	button.text = text
	button.position = at
	button.size = size
	button.pressed.connect(func() -> void: _presses[text] = int(_presses.get(text, 0)) + 1)
	(_table if parent == null else parent).add_child(button)
	return button


func _pad(button: int, pressed: bool) -> void:
	var jb := InputEventJoypadButton.new()
	jb.button_index = button as JoyButton
	jb.pressed = pressed
	Input.parse_input_event(jb)


func _tilt(axis: int, value: float) -> void:
	var jm := InputEventJoypadMotion.new()
	jm.axis = axis as JoyAxis
	jm.axis_value = value
	Input.parse_input_event(jm)


func _settle() -> void:
	await get_tree().process_frame
	await get_tree().process_frame


func _tap(button: int) -> void:
	_pad(button, true)
	await _settle()
	_pad(button, false)
	await _settle()


func _from(at: Vector2) -> void:
	var mm := InputEventMouseMotion.new()
	mm.position = _xform * at
	mm.global_position = mm.position
	Input.parse_input_event(mm)
	await _settle()


## The pad awake, its pointer on [param target].
func _on(target: Control) -> void:
	assert_true(layer.point_at(target))
	await _settle()
	assert_true(layer.is_on(target), "control: the pointer is there")


func _here() -> Control:
	return layer._listener(layer._hovered())


## `A . b . C . d`, answers in capitals, in one row.
func _row() -> Array[Button]:
	var out: Array[Button] = []
	for i in 5:
		out.append(_button("ABCDE"[i], Vector2(100 + i * 150, 300)))
	return out


# ------------------------------------------------------ the question --

func test_the_d_pad_stops_at_the_answers_only() -> void:
	var row := _row()
	await _on(row[0])
	await _tap(JOY_BUTTON_DPAD_RIGHT)
	assert_eq(_here(), row[1], "control: nothing asked, the next one")
	_asker.answers = [row[0], row[4]]
	_asker.question = "aim"
	await _on(row[0])
	await _tap(JOY_BUTTON_DPAD_RIGHT)
	assert_eq(_here(), row[4], "past three that are no answer")
	await _tap(JOY_BUTTON_DPAD_RIGHT)
	assert_eq(_here(), row[4], "and it stays on the last")
	await _tap(JOY_BUTTON_DPAD_LEFT)
	assert_eq(_here(), row[0])


func test_any_way_leads_to_an_answer_from_what_is_none() -> void:
	var row := _row()
	_asker.answers = [row[0]]
	_asker.question = "aim"
	await _on(row[3])
	await _tap(JOY_BUTTON_DPAD_DOWN)
	assert_eq(_here(), row[0])


func test_answers_far_across_are_still_reached() -> void:
	var here := _button("here", Vector2(100, 300))
	var far := _button("far", Vector2(1000, 420))
	_asker.answers = [here, far]
	_asker.question = "aim"
	await _on(here)
	await _tap(JOY_BUTTON_DPAD_DOWN)
	assert_eq(_here(), far, "nine times as far across as down")


func test_the_buttons_beside_the_question_and_what_is_picked_are_stops_too() -> void:
	var row := _row()
	var done := _button("Done", Vector2(100, 500))
	_asker.answers = [row[0]]
	_asker.taken = [row[2]]
	_asker.beside = [done]
	_asker.question = "aim"
	await _on(row[0])
	await _tap(JOY_BUTTON_DPAD_RIGHT)
	assert_eq(_here(), row[2], "a picked one, to take it back")
	await _tap(JOY_BUTTON_DPAD_LEFT)
	await _tap(JOY_BUTTON_DPAD_DOWN)
	assert_eq(_here(), done)
	await _tap(JOY_BUTTON_DPAD_UP)
	assert_eq(_here(), row[0])


func test_where_the_table_may_be_looked_at_the_answers_come_first() -> void:
	var row := _row()
	var below := _button("below", Vector2(100, 500))
	_asker.only = false
	_asker.answers = [row[0], row[2]]
	_asker.question = "attack"
	await _on(row[0])
	await _tap(JOY_BUTTON_DPAD_RIGHT)
	assert_eq(_here(), row[2], "the next answer")
	await _tap(JOY_BUTTON_DPAD_RIGHT)
	assert_eq(_here(), row[3], "no answer that way: the plain hop")
	await _on(row[0])
	await _tap(JOY_BUTTON_DPAD_DOWN)
	assert_eq(_here(), below)


func test_a_question_with_no_answer_in_sight_is_no_dead_end() -> void:
	var row := _row()
	_asker.question = "aim"
	await _on(row[0])
	await _tap(JOY_BUTTON_DPAD_RIGHT)
	assert_eq(_here(), row[1])


func test_a_new_question_takes_the_pointer_and_gives_it_back() -> void:
	var row := _row()
	var hand := _button("hand", Vector2(400, 600))
	await _on(hand)
	_asker.answers = [row[4], row[0]]
	_asker.question = "aim"
	layer.asked(_asker)
	await _settle()
	await _settle()
	assert_eq(_here(), row[4], "the best answer, as the screen orders them")
	_asker.question = ""
	layer.answered(_asker)
	await _settle()
	await _settle()
	assert_eq(_here(), hand, "back where it was")


func test_a_pointer_on_an_answer_is_left_there() -> void:
	var row := _row()
	await _on(row[0])
	_asker.answers = [row[4], row[0]]
	_asker.question = "aim"
	layer.asked(_asker)
	await wait_seconds(0.1)
	assert_eq(_here(), row[0])
	_asker.question = ""
	layer.answered(_asker)
	await wait_seconds(0.1)
	assert_eq(_here(), row[0])


func test_never_inside_the_double_click_that_asked() -> void:
	var row := _row()
	var hand := _button("hand", Vector2(400, 600))
	hand.pressed.connect(func() -> void:
		_asker.answers = [row[0]]
		_asker.question = "aim"
		layer.asked(_asker))
	await _on(hand)
	await _tap(JOY_BUTTON_A)
	await _tap(JOY_BUTTON_A)
	assert_eq(_presses, {"hand": 2}, "a second quick A is not the answer")
	await wait_seconds(LONG)
	assert_eq(_here(), row[0])


func test_steering_before_the_jump_keeps_the_pointer_and_the_way_back() -> void:
	var row := _row()
	var hand := _button("hand", Vector2(400, 600))
	hand.pressed.connect(func() -> void:
		_asker.answers = [row[0], row[1]]
		_asker.question = "aim"
		layer.asked(_asker))
	for steer: Callable in [
			func() -> void:
				_tilt(JOY_AXIS_LEFT_X, 1.0)
				await wait_seconds(0.1)
				_tilt(JOY_AXIS_LEFT_X, 0.0),
			func() -> void: await _tap(JOY_BUTTON_DPAD_UP)]:
		await _on(hand)
		await _tap(JOY_BUTTON_A)
		await steer.call()
		await _settle()
		var there: Vector2 = layer.pointer()
		assert_ne(there, layer._aim(hand), "control: steered")
		await wait_seconds(LONG)
		assert_eq(layer.pointer(), there, "not snatched back")
		_asker.question = ""
		layer.answered(_asker)
		await wait_seconds(0.1)
		assert_eq(_here(), hand, "and the question over, the hand again")


func test_a_stick_held_as_the_window_opened_only_makes_it_wait() -> void:
	await _on(_button("here", Vector2(100, 600)))
	_tilt(JOY_AXIS_LEFT_X, 0.4)
	await wait_seconds(0.1)
	var window := _window()
	PadFocus.opened(window)
	await wait_seconds(0.1)
	assert_ne(_here(), window.get_child(0), "not under the moving stick")
	_tilt(JOY_AXIS_LEFT_X, 0.0)
	await wait_seconds(0.1)
	assert_eq(_here(), window.get_child(0))


func test_a_place_the_player_went_to_is_not_taken_from_him() -> void:
	var row := _row()
	var hand := _button("hand", Vector2(400, 600))
	await _on(hand)
	_asker.answers = [row[0]]
	_asker.question = "aim"
	layer.asked(_asker)
	await wait_seconds(0.1)
	_asker.question = ""
	layer.answered(_asker)
	layer._hover(Vector2(460, 320))
	await wait_seconds(0.1)
	assert_eq(_here(), row[2], "moved since: it stays")


func test_the_mouse_is_never_led() -> void:
	var row := _row()
	await _from(Vector2(460, 620))
	_asker.answers = [row[0]]
	_asker.question = "aim"
	layer.asked(_asker)
	var window := _window()
	PadFocus.opened(window)
	await wait_seconds(0.1)
	assert_false(layer.is_awake())
	assert_eq(layer.pointer().round(), Vector2(460, 620))


func test_the_switch_off_is_the_pad_as_it_was() -> void:
	assert_true(Settings.pad_jumps(), "on as it comes")
	Settings.set_value(PadControls.JUMP_KEY, false)
	var row := _row()
	await _on(row[0])
	_asker.answers = [row[4]]
	_asker.question = "aim"
	layer.asked(_asker)
	PadFocus.opened(_window())
	await wait_seconds(0.1)
	assert_eq(_here(), row[0])
	await _tap(JOY_BUTTON_DPAD_RIGHT)
	assert_eq(_here(), row[1])


# -------------------------------------------------------- the window --

## A window over the table with two buttons, none with the focus.
func _window(at := Rect2(500, 100, 500, 400)) -> Panel:
	var panel := Panel.new()
	panel.position = at.position
	panel.size = at.size
	_stage.add_child(panel)
	_button("yes", Vector2(40, 60), panel)
	_button("no", Vector2(40, 140), panel)
	return panel


func test_a_window_takes_the_pointer_without_the_focus() -> void:
	var here := _button("here", Vector2(100, 600))
	await _on(here)
	var window := _window()
	PadFocus.opened(window)
	await wait_seconds(0.1)
	assert_eq(_here(), window.get_child(0), "off a button of the table")
	assert_null(get_viewport().gui_get_focus_owner(), "Space is still the table's")
	window.queue_free()
	await wait_seconds(0.1)
	assert_eq(_here(), here, "back")


func test_a_window_opening_under_the_pointer_starts_on_its_first_answer() -> void:
	var here := _button("here", Vector2(540, 240))
	await _on(here)
	var window := _window()
	PadFocus.opened(window)
	await wait_seconds(0.1)
	assert_eq(_here(), window.get_child(0), "not on the No that lay under it")


func test_the_window_says_which_is_first() -> void:
	await _on(_button("here", Vector2(100, 600)))
	var window := _window()
	window.set_meta(PadFocus.FIRST, window.get_child(1))
	PadFocus.opened(window)
	await wait_seconds(0.1)
	assert_eq(_here(), window.get_child(1))


func test_a_window_over_a_window_and_back_again() -> void:
	var here := _button("here", Vector2(100, 600))
	await _on(here)
	var first := _window()
	PadFocus.opened(first)
	await wait_seconds(0.1)
	await _tap(JOY_BUTTON_DPAD_DOWN)
	var second := _window(Rect2(480, 80, 540, 440))
	PadFocus.opened(second)
	await wait_seconds(0.1)
	assert_eq(_here(), second.get_child(0))
	second.hide()
	await wait_seconds(0.1)
	assert_eq(_here(), first.get_child(1), "where it was in the first")
	first.hide()
	await wait_seconds(0.1)
	assert_eq(_here(), here)


func test_one_window_after_another_goes_back_to_the_first_place() -> void:
	var here := _button("here", Vector2(100, 600))
	await _on(here)
	var first := _window()
	PadFocus.opened(first)
	await wait_seconds(0.1)
	first.hide()
	var second := _window()
	PadFocus.opened(second)
	await wait_seconds(0.1)
	assert_eq(_here(), second.get_child(0))
	second.queue_free()
	await wait_seconds(0.1)
	assert_eq(_here(), here)


func test_the_same_question_drawn_anew_keeps_the_line() -> void:
	await _on(_button("here", Vector2(100, 600)))
	var first := _window()
	first.set_meta(PadFocus.SAME, 7)
	PadFocus.opened(first)
	await wait_seconds(0.1)
	await _tap(JOY_BUTTON_DPAD_DOWN)
	first.hide()
	var again := _window()
	again.set_meta(PadFocus.SAME, 7)
	PadFocus.opened(again)
	await wait_seconds(0.1)
	assert_eq(_here(), again.get_child(1))
	again.hide()
	var other := _window()
	other.set_meta(PadFocus.SAME, 8)
	PadFocus.opened(other)
	await wait_seconds(0.1)
	assert_eq(_here(), other.get_child(0), "another question starts at its first")


func test_a_question_after_a_window_goes_back_to_the_hand() -> void:
	var row := _row()
	var hand := _button("hand", Vector2(400, 600))
	await _on(hand)
	var window := _window()
	PadFocus.opened(window)
	await wait_seconds(0.1)
	window.hide()
	_asker.answers = [row[0]]
	_asker.question = "aim"
	layer.asked(_asker)
	await wait_seconds(0.1)
	assert_eq(_here(), row[0])
	_asker.question = ""
	layer.answered(_asker)
	await wait_seconds(0.1)
	assert_eq(_here(), hand)


func test_buttons_that_come_later_are_gone_to_then() -> void:
	await _on(_button("here", Vector2(100, 600)))
	var window := Panel.new()
	window.position = Vector2(500, 100)
	window.size = Vector2(500, 400)
	_stage.add_child(window)
	PadFocus.opened(window)
	await wait_seconds(0.1)
	var late := _button("late", Vector2(40, 60), window)
	await wait_seconds(0.5)
	assert_eq(_here(), late)
	# Its next step has other buttons: looked after once more.
	late.pressed.connect(func() -> void:
		late.queue_free()
		_button("next", Vector2(300, 300), window))
	await _tap(JOY_BUTTON_A)
	await wait_seconds(LONG)
	assert_eq((_here() as Button).text, "next")


func test_every_dialog_and_popup_says_it_opened() -> void:
	var here := _button("here", Vector2(100, 600))
	await _on(here)
	var dialog := OriginalDialog.create("Question", Vector2(400, 200))
	var ok := dialog.add_button("OK")
	dialog.add_button("Cancel")
	_stage.add_child(dialog)
	await wait_seconds(0.1)
	assert_eq(_here(), ok)
	dialog.dismiss()
	await wait_seconds(0.1)
	assert_eq(_here(), here)
	var screen := Control.new()
	screen.size = Vector2(1280, 800)
	screen.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stage.add_child(screen)
	var veil := UiChrome.action_popup(screen, "T", "words", [{"label": "Go", "name": "Go"}])
	await wait_seconds(0.1)
	assert_eq(_here().name, &"Go")
	veil.queue_free()
	await wait_seconds(0.1)
	assert_eq(_here(), here)


# --------------------------------------------------------- scrolling --

## A list of [param n] lines, 40 px each, 200 px in sight.
func _list(n: int, parent: Control = null, at := Vector2(300, 100)) -> ScrollContainer:
	var box := ScrollContainer.new()
	box.position = at
	box.size = Vector2(300, 200)
	box.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var lines := VBoxContainer.new()
	lines.add_theme_constant_override("separation", 0)
	box.add_child(lines)
	for i in n:
		var line := Button.new()
		line.text = "line %d" % i
		line.custom_minimum_size = Vector2(260, 40)
		lines.add_child(line)
	(_table if parent == null else parent).add_child(box)
	return box


func test_the_d_pad_walks_a_list_past_what_is_in_sight() -> void:
	var box := _list(12)
	var below := _button("below", Vector2(300, 330))
	await _settle()
	var lines := box.get_child(0).get_children()
	await _on(lines[0])
	for i in range(1, 12):
		await _tap(JOY_BUTTON_DPAD_DOWN)
		assert_eq(_here(), lines[i], "line %d" % i)
	assert_eq(box.scroll_vertical, 280, "at its end")
	await _tap(JOY_BUTTON_DPAD_DOWN)
	assert_eq(_here(), below, "and only then on")
	await _tap(JOY_BUTTON_DPAD_UP)
	for i in range(10, -1, -1):
		await _tap(JOY_BUTTON_DPAD_UP)
	assert_eq(_here(), lines[0])
	assert_eq(box.scroll_vertical, 0)


func test_words_between_two_buttons_are_not_skipped() -> void:
	var box := _list(1)
	var words := Control.new()
	words.custom_minimum_size = Vector2(260, 600)
	box.get_child(0).add_child(words)
	var last := Button.new()
	last.custom_minimum_size = Vector2(260, 40)
	box.get_child(0).add_child(last)
	await _settle()
	await _on(box.get_child(0).get_child(0))
	await _tap(JOY_BUTTON_DPAD_DOWN)
	assert_between(box.scroll_vertical, 60, 160, "part of a page")
	for i in 6:
		await _tap(JOY_BUTTON_DPAD_DOWN)
	assert_eq(_here(), last)


func _hold_right_stick(value: float, seconds: float) -> void:
	_tilt(JOY_AXIS_RIGHT_Y, value)
	await wait_seconds(seconds)
	_tilt(JOY_AXIS_RIGHT_Y, 0.0)
	await _settle()


func test_the_right_stick_turns_the_windows_list_from_anywhere_in_it() -> void:
	var window := _window()
	var box := _list(40, window, Vector2(180, 40))
	await _settle()
	await _on(window.get_child(0))
	var steps := {}
	box.get_v_scroll_bar().value_changed.connect(func(value: float) -> void: steps[value] = true)
	await _hold_right_stick(1.0, 0.5)
	assert_between(box.scroll_vertical, 90, 420, "off the list, on its window's button")
	assert_gt(steps.size(), 6, "smoothly")
	var there := box.scroll_vertical
	await _hold_right_stick(-1.0, 0.2)
	assert_lt(box.scroll_vertical, there)


func test_the_right_stick_does_not_turn_a_slider_it_passes() -> void:
	var box := _list(20)
	var slider := HSlider.new()
	slider.custom_minimum_size = Vector2(260, 40)
	slider.value = 50
	box.get_child(0).add_child(slider)
	box.get_child(0).move_child(slider, 0)
	await _settle()
	await _on(slider)
	await _hold_right_stick(1.0, 0.3)
	assert_eq(slider.value, 50.0)
	assert_gt(box.scroll_vertical, 0)


func test_left_and_right_change_a_slider_and_go_on_at_its_end() -> void:
	var slider := HSlider.new()
	slider.position = Vector2(300, 300)
	slider.size = Vector2(200, 30)
	slider.value = 90
	_table.add_child(slider)
	var beside := _button("beside", Vector2(600, 295))
	watch_signals(slider)
	await _on(slider)
	await _tap(JOY_BUTTON_DPAD_RIGHT)
	assert_eq(slider.value, 95.0)
	assert_signal_emit_count(slider, "drag_ended", 1)
	await _tap(JOY_BUTTON_A)
	assert_almost_eq(slider.value, 95.0, 1.0, "A on its handle leaves it")
	slider.value = 95
	await _tap(JOY_BUTTON_DPAD_RIGHT)
	await _tap(JOY_BUTTON_DPAD_RIGHT)
	assert_eq(slider.value, 100.0)
	assert_eq(_here(), beside, "at its end the hop goes on")
	await _tap(JOY_BUTTON_DPAD_LEFT)
	await _tap(JOY_BUTTON_DPAD_LEFT)
	assert_eq(slider.value, 95.0)


func test_left_and_right_change_a_number() -> void:
	var number := SpinBox.new()
	number.position = Vector2(300, 300)
	number.max_value = 5
	number.value = 4
	_table.add_child(number)
	var below := _button("OK", Vector2(300, 400))
	await _settle()
	await _on(number)
	await _tap(JOY_BUTTON_DPAD_RIGHT)
	assert_eq(number.value, 5.0)
	for i in 3:
		await _tap(JOY_BUTTON_DPAD_LEFT)
	assert_eq(number.value, 2.0)
	await _tap(JOY_BUTTON_DPAD_DOWN)
	assert_eq(_here(), below)


func test_the_options_row_is_the_switch() -> void:
	var screen: Control = preload("res://game/options_screen.gd").new()
	_stage.add_child(screen)
	await _settle()
	var row := screen.find_child("PadJumps", true, false) as CheckButton
	assert_not_null(row)
	assert_true(row.button_pressed)
	row.button_pressed = false
	assert_false(Settings.pad_jumps())
	screen.queue_free()
