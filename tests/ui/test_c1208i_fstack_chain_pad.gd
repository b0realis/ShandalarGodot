extends GutTest
## THE PAD STILL REACHES EVERY ENTRY OF THE PILE (issue #23, 2026-12-08).
## With the pad pointer on, D-pad Up from the top of the chain lands on
## each covered entry's name bar in turn; with it off, the focus ring walks
## the same way. Before the pile, six Bolts were reached one by one and
## twelve not at all (only the top); the pile must not lose that.

var layer: Node
var _saved_pad: Variant = null
var screen: DuelScreen
var _next_id := 97300


func before_each() -> void:
	layer = get_tree().root.get_node_or_null("PadControls")
	_saved_pad = Settings.get_value(PadControls.KEY, null) if Settings.has_value(PadControls.KEY) else null
	Settings.set_value(PadControls.KEY, PadControls.ON)
	layer.apply_settings()
	get_viewport().gui_release_focus()
	var stage := CanvasLayer.new()
	stage.layer = 200
	add_child_autofree(stage)
	screen = load("res://game/duel/duel_screen.tscn").instantiate()
	stage.add_child(screen)
	screen.set_anchors_preset(Control.PRESET_TOP_LEFT)
	screen.size = Vector2(1280, 800)
	await wait_process_frames(2)


func after_each() -> void:
	layer.flush()
	get_viewport().gui_release_focus()
	if _saved_pad == null:
		Settings.clear_value(PadControls.KEY)
	else:
		Settings.set_value(PadControls.KEY, _saved_pad)
	layer.apply_settings()
	await wait_process_frames(2)


func _chain(count: int) -> Control:
	for i in count:
		var inst := CardInstance.new(CardRegistry.get_card("Lightning Bolt"), _next_id, 0)
		_next_id += 1
		screen.game._instances[inst.id] = inst
		var item := StackItem.new()
		item.kind = Mtg.StackKind.SPELL
		item.card = inst
		item.description = "Bolt %d" % i
		screen.game.stack.append(item)
	screen._refresh()
	await wait_process_frames(3)
	return screen._chain_box.get_child(count - 1).get_child(1)


func _entry_index(node: Node) -> int:
	while node != null:
		if node.get_parent() == screen._chain_box:
			return node.get_index()
		node = node.get_parent()
	return -1


func _press_up() -> void:
	for pressed in [true, false]:
		var jb := InputEventJoypadButton.new()
		jb.device = 0
		jb.button_index = JOY_BUTTON_DPAD_UP
		jb.pressed = pressed
		Input.parse_input_event(jb)
		Input.flush_buffered_events()
		layer.flush()
	await wait_process_frames(2)


func _key_up() -> void:
	for pressed in [true, false]:
		var ev := InputEventAction.new()
		ev.action = "ui_up"
		ev.pressed = pressed
		Input.parse_input_event(ev)
		Input.flush_buffered_events()
		await wait_process_frames(1)
	await wait_process_frames(1)


func test_the_pads_pointer_hops_up_the_pile_one_name_bar_at_a_time() -> void:
	for count in [6, 12]:
		screen.game.stack.clear()
		var top := await _chain(count)
		layer.point_at(top)
		layer.flush()
		await wait_process_frames(2)
		var trail: Array = [_entry_index(get_tree().root.gui_get_hovered_control())]
		for k in mini(count - 1, 7):
			await _press_up()
			trail.append(_entry_index(get_tree().root.gui_get_hovered_control()))
		var want: Array = []
		for k in trail.size():
			want.append(count - 1 - k)
		assert_eq(trail, want, "%d on the chain: up the pile, entry by entry" % count)


func test_the_focus_ring_walks_up_the_pile_one_entry_at_a_time() -> void:
	Settings.set_value(PadControls.KEY, PadControls.OFF)
	layer.apply_settings()
	var top := await _chain(6)
	top.grab_focus()
	await wait_process_frames(1)
	var trail: Array = [_entry_index(get_viewport().gui_get_focus_owner())]
	for k in 5:
		await _key_up()
		trail.append(_entry_index(get_viewport().gui_get_focus_owner()))
	assert_eq(trail, [5, 4, 3, 2, 1, 0], "the keys walk the pile entry by entry")
