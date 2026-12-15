extends GameTest
## TAKING A MANA TAP BACK — WHO, AND BY WHICH HAND (campaign 1215, U1).
##
##  - a hotseat table: each seat takes back its own taps;
##  - the keys and a pad: the press that taps a land takes the tap back —
##    the pad's pointer and its A, or the focus ring and the accept key;
##  - a LAN table: nothing changes with the switch on — the guest sends
##    the same commands and reads the same refusal;
##  - Options: `Take back mana`, the last row, off unless chosen.

const KEY := Settings.TAKE_BACK_MANA

var screen: DuelScreen
var layer: Node
var _saved: Variant = null
var _saved_pad: Variant = null
# The LAN table's referee and what the guest sent it.
var referee: SgPracticeMatch
var revision := 1
var commands: Array = []


func before_each() -> void:
	super.before_each()
	_saved = Settings.get_value(KEY, null) if Settings.has_value(KEY) else null
	layer = get_tree().root.get_node_or_null("PadControls")
	_saved_pad = Settings.get_value(PadControls.KEY, null) if Settings.has_value(PadControls.KEY) else null
	Settings.set_value(KEY, true)
	get_viewport().gui_release_focus()


func after_each() -> void:
	if layer != null:
		layer.flush()
	get_viewport().gui_release_focus()
	for pair in [[KEY, _saved], [PadControls.KEY, _saved_pad]]:
		if pair[1] == null:
			Settings.clear_value(pair[0])
		else:
			Settings.set_value(pair[0], pair[1])
	if layer != null:
		layer.apply_settings()
	await wait_process_frames(2)


## A hotseat table (two people, one screen) in seat 0's first main phase.
func _hotseat() -> MtgGame:
	var stage := CanvasLayer.new()
	stage.layer = 200
	add_child_autofree(stage)
	screen = load("res://game/duel/duel_screen.tscn").instantiate()
	var config := DuelConfig.hotseat_default()
	config.rng_seed = 93215
	screen.config = config
	stage.add_child(screen)
	screen.set_anchors_preset(Control.PRESET_TOP_LEFT)
	screen.size = Vector2(1280, 800)
	await wait_process_frames(2)
	var game := screen.game
	game.active_player = 0
	game._enter_step(Mtg.STEP_ORDER.find(Mtg.Step.MAIN1))
	game.priority_player = 0
	game.players[0].mana_pool.clear()
	screen.mode = DuelScreen.Mode.NORMAL
	screen._refresh()
	# The hand windows, dragged clear of the lands as a player drags them.
	for row in screen._hand_rows:
		if row is StackHand:
			(row as Control).position = Vector2(520, 600)
	return game


func _on_table(game: MtgGame, pid: int, card_name: String) -> CardInstance:
	var inst := CardInstance.new(CardRegistry.get_card(card_name), game._next_instance_id, pid)
	game._next_instance_id += 1
	game._instances[inst.id] = inst
	game._put_on_battlefield(inst, pid)
	inst.summoning_sick = false
	return inst


## The button on the table whose press is a click on [param inst].
func _widget(inst: CardInstance) -> BaseButton:
	for node in screen.find_children("*", "BaseButton", true, false):
		var button := node as BaseButton
		if not button.is_visible_in_tree():
			continue
		for link in button.pressed.get_connections():
			var call: Callable = link["callable"]
			if call.get_method() == &"_on_card_clicked" and call.get_bound_arguments() == [inst]:
				return button
	return null


# ------------------------------------------------------------- hotseat --

func test_at_a_hotseat_table_each_seat_takes_back_its_own_tap() -> void:
	var game := await _hotseat()
	assert_false(screen.config.is_ai(0) or screen.config.is_ai(1), "control: two people")
	var forest := _on_table(game, 0, "Forest")
	var swamp := _on_table(game, 1, "Swamp")
	game.recalculate()
	screen._refresh()
	# Seat 0's slip and its repair.
	screen._on_card_clicked(forest)
	assert_eq(game.players[0].mana_pool.total(), 1)
	screen._on_card_clicked(forest)
	assert_false(forest.tapped)
	assert_eq(game.players[0].mana_pool.total(), 0)
	assert_eq(screen._prompt_label.text, "Forest untapped. Its mana is taken back.")
	# Seat 1's own land: its tap is seat 1's, in seat 1's pool, and goes
	# back to seat 1.
	screen._on_card_clicked(swamp)
	assert_true(swamp.tapped)
	assert_eq(game.players[1].mana_pool.total(), 1, "control: in seat 1's pool")
	assert_eq(screen._takeback.sources(1), [swamp.id], "noted for seat 1")
	assert_eq(screen._takeback.sources(0), [], "not for seat 0")
	screen._on_card_clicked(swamp)
	assert_false(swamp.tapped)
	assert_eq(game.players[1].mana_pool.total(), 0)
	assert_eq(game.players[0].mana_pool.total(), 0)
	assert_eq(screen._prompt_label.text, "Swamp untapped. Its mana is taken back.")


func test_at_a_hotseat_table_the_other_seats_tap_in_between_is_too_late() -> void:
	var game := await _hotseat()
	var forest := _on_table(game, 0, "Forest")
	var swamp := _on_table(game, 1, "Swamp")
	game.recalculate()
	screen._refresh()
	screen._on_card_clicked(forest)
	screen._on_card_clicked(swamp)
	screen._on_card_clicked(forest)
	assert_true(forest.tapped, "seat 1 tapped since: seat 0's tap stands")
	assert_eq(screen._prompt_label.text, "Too late: the game has moved on.")
	screen._on_card_clicked(swamp)
	assert_false(swamp.tapped, "seat 1's own is still good")


# ------------------------------------------------------ the pad, the keys --

func test_the_pads_pointer_and_its_a_take_the_tap_back() -> void:
	assert_not_null(layer, "control: the pad layer")
	Settings.set_value(PadControls.KEY, PadControls.ON)
	layer.apply_settings()
	var game := await _hotseat()
	var forest := _on_table(game, 0, "Forest")
	game.recalculate()
	screen._refresh()
	await wait_process_frames(3)
	await _pad_a_on(forest)
	assert_true(forest.tapped, "control: the pad's A taps the land under its pointer")
	assert_eq(game.players[0].mana_pool.total(), 1)
	await _pad_a_on(forest)
	assert_false(forest.tapped, "the same press takes the tap back")
	assert_eq(game.players[0].mana_pool.total(), 0)
	assert_eq(screen._prompt_label.text, "Forest untapped. Its mana is taken back.")


## The pad's pointer put on [param inst]'s card and its A pressed.
func _pad_a_on(inst: CardInstance) -> void:
	var widget := _widget(inst)
	assert_not_null(widget, "the card's button on the table")
	if widget == null:
		return
	assert_true(layer.point_at(widget), "control: the pad layer is on")
	layer.flush()
	await wait_process_frames(2)
	assert_true(layer.is_on(widget), "control: the pointer rests on the card (%s is under it)"
		% get_tree().root.gui_get_hovered_control())
	for pressed in [true, false]:
		var jb := InputEventJoypadButton.new()
		jb.device = 0
		jb.button_index = JOY_BUTTON_A
		jb.pressed = pressed
		Input.parse_input_event(jb)
		Input.flush_buffered_events()
		layer.flush()
		Input.flush_buffered_events()
		await wait_process_frames(1)
	await wait_process_frames(2)


func test_the_focus_ring_and_the_accept_key_take_the_tap_back() -> void:
	Settings.set_value(PadControls.KEY, PadControls.OFF)
	if layer != null:
		layer.apply_settings()
	var game := await _hotseat()
	var forest := _on_table(game, 0, "Forest")
	game.recalculate()
	screen._refresh()
	await wait_process_frames(3)
	await _accept_on(forest)
	assert_true(forest.tapped, "control: the accept key taps the focused land")
	await _accept_on(forest)
	assert_false(forest.tapped, "the same key takes the tap back")
	assert_eq(game.players[0].mana_pool.total(), 0)


## The keys' focus put on [param inst]'s card and the accept key pressed (a
## D-pad walks the same ring and a pad's A is the same accept).
func _accept_on(inst: CardInstance) -> void:
	var widget := _widget(inst)
	assert_not_null(widget, "the card's button on the table")
	if widget == null:
		return
	assert_ne(widget.focus_mode, Control.FOCUS_NONE, "the keys reach a card on the table")
	widget.grab_focus()
	await wait_process_frames(1)
	for pressed in [true, false]:
		var ev := InputEventAction.new()
		ev.action = "ui_accept"
		ev.pressed = pressed
		Input.parse_input_event(ev)
		Input.flush_buffered_events()
		await wait_process_frames(1)
	await wait_process_frames(2)


# --------------------------------------------------------- a LAN table --

func _room(seat := 0) -> Dictionary:
	return {"id": "r1", "name": "Friendly duel", "seat": seat,
		"names": ["Azure Fox", "Amber Owl"], "revision": revision,
		"ready": [true, true], "connected": [true, true], "game": referee.view(seat),
		"deck_names": referee.deck_names.duplicate(), "deck": {}}


func _guest() -> SgDuelView:
	var viewport := SubViewport.new()
	viewport.size = Vector2i(960, 600)
	add_child_autofree(viewport)
	var view := SgDuelView.new()
	view.stops.from_masks(PackedInt32Array([255, 255, 255, 255]))
	viewport.add_child(view)
	view.action_requested.connect(_act.bind(view))
	view.present(_room(), true, false)
	return view


func _act(action: Dictionary, view: SgDuelView) -> void:
	commands.append(action.duplicate(true))
	var error := referee.act(0, action)
	if not error.is_empty():
		view.show_notice(error)
	else:
		revision += 1
	view.present.call_deferred(_room(), true, false)


## What a LAN guest sends and reads for two clicks on [param forest].
func _guest_clicks_twice(on: bool, forest: CardInstance) -> Dictionary:
	Settings.set_value(KEY, on)
	referee = SgPracticeMatch.new(42)
	referee.game = g
	revision = 1
	commands.clear()
	g.interactive_choices = true
	g.set_agent(0, HumanAgent.new())
	g.set_agent(1, HumanAgent.new())
	var view := _guest()
	for i in 8:
		await get_tree().process_frame
	var local := view.game.find_instance(view.projection.local_id(referee._handle(0, forest)))
	var said: Array = []
	for click in 2:
		view._on_card_clicked(local)
		for i in 8:
			await get_tree().process_frame
		said.append(view._prompt_label.text)
	var out := {"sent": commands.duplicate(true), "tapped": forest.tapped,
		"pool": g.players[0].mana_pool.total(), "said": said,
		"on": view._takeback_on(), "noted": view._takeback.notes.size()}
	forest.tapped = false
	g.players[0].mana_pool.clear()
	return out


func test_at_a_lan_table_the_switch_changes_nothing() -> void:
	advance_to_step(Mtg.Step.MAIN1)
	var forest := put_battlefield(0, "Forest")
	var off := await _guest_clicks_twice(false, forest)
	var on := await _guest_clicks_twice(true, forest)
	assert_eq((off["sent"] as Array).size(), 1, "control: one tap sent; the second click is refused at the guest's own screen")
	assert_true(bool(off["tapped"]), "control: the referee tapped the Forest")
	assert_eq(int(off["pool"]), 1, "control: one green in the pool")
	assert_false(bool(on["on"]), "the take-back is not on at a LAN table")
	assert_eq(int(on["noted"]), 0, "and notes nothing")
	assert_true(bool(on["tapped"]), "the Forest stays tapped")
	assert_eq(int(on["pool"]), 1, "its mana stays")
	assert_eq(on["sent"], off["sent"], "the guest sends the referee the same commands")
	assert_eq(on["said"], off["said"], "and reads the same words")


# ------------------------------------------------------- the Options row --

func test_the_options_row_is_the_last_and_off_unless_chosen() -> void:
	Settings.clear_value(KEY)
	var options: Node = load("res://game/options_screen.tscn").instantiate()
	add_child_autofree(options)
	await get_tree().process_frame
	var switch := options.find_child("TakeBackMana", true, false) as CheckButton
	assert_not_null(switch, "a switch on the Options screen")
	if switch == null:
		return
	assert_eq(switch.text, "Take back mana")
	assert_false(switch.button_pressed, "off unless chosen")
	assert_false(Settings.take_back_mana())
	var rows := switch.get_parent().get_children()
	assert_eq(rows.find(switch), rows.size() - 2, "the last row: only Back comes after it")
	assert_true(rows.back() is HBoxContainer and (rows.back() as Node).find_children("*", "Button", true, false).size() == 1,
		"control: the row after it is Back's")
	for words in ["untap it", "Cancel", "nothing else has happened", "1997", "LAN"]:
		assert_string_contains(switch.tooltip_text, words)
	assert_false(switch.tooltip_text.contains("\n"), "one paragraph")
	assert_ne(switch.focus_mode, Control.FOCUS_NONE, "the keys and a pad reach it")
	switch.button_pressed = true
	assert_true(Settings.take_back_mana(), "saved")
	Settings.reload_file()
	assert_true(Settings.take_back_mana(), "and read back from the file")
	switch.button_pressed = false
	assert_false(Settings.take_back_mana())
