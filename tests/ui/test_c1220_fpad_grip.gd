extends GutTest
## THE PAD MOVES THE FAN (campaign 2026-12-20, fpad). The grip ([FanHand.
## FanGrip]) is a stop of the pad's D-pad, and the pad picks the fan up the
## pad layer's way — A is the left mouse button, so A on the grip is a click
## on it:
##
##   - A tapped on the grip picks the fan up (the grip lights): the D-pad
##     moves it a step a press ([constant FanHand.PAD_STEP]) with the
##     pointer on the grip, the left stick carries it with the pointer, and
##     A or B puts it down where it stands, remembered as a drag's place is;
##   - A held still on the grip ([constant FanHand.PAD_HOLD_SECONDS]) puts
##     it home, and so do two quick As (the mouse's double-click, which the
##     pad types);
##   - A held on the grip with the stick moving is the drag it always was;
##   - nothing of this ever plays a card: while the fan is carried the pad's
##     A and triggers reach no card, and B no Cancel.
##
## Upright and sideways. A mouse click on the grip picks nothing up.

const Fixture := preload("res://tests/support/c1218o_oport_fixture.gd")
const Walk := preload("res://tests/ui/test_c1220_fpad_walk.gd")
const Sliding := preload("res://tests/ui/test_c1218h_hfan_sliding_row.gd")

const UPRIGHT := Vector2i(720, 1280)

var fx: Fixture
var layer: Node
var _saved_pad: Variant = null
var _kept_big_hand: Variant = null


func before_all() -> void:
	CardRegistry.ensure_loaded()


func before_each() -> void:
	fx = Fixture.new(self)
	fx.save()
	_kept_big_hand = Settings.get_value(FanHand.BIG_HAND_KEY, null) \
		if Settings.has_value(FanHand.BIG_HAND_KEY) else null
	Settings.clear_value(FanHand.BIG_HAND_KEY)
	Settings.set_value("hand_style", "fan")
	for key in [FanHand.POS_KEY, FanHand.POS_KEY_UPRIGHT]:
		Settings.clear_value(key)
	layer = get_tree().root.get_node_or_null("PadControls")
	_saved_pad = Settings.get_value(PadControls.KEY, null) if Settings.has_value(PadControls.KEY) else null
	Settings.set_value(PadControls.KEY, PadControls.ON)
	layer.apply_settings()


func after_each() -> void:
	# Whatever a test left down, let go.
	for b in [JOY_BUTTON_A, JOY_BUTTON_B]:
		pad(b, false)
	tilt(JOY_AXIS_LEFT_X, 0.0)
	tilt(JOY_AXIS_LEFT_Y, 0.0)
	tilt(JOY_AXIS_TRIGGER_RIGHT, 0.0)
	if _saved_pad == null:
		Settings.clear_value(PadControls.KEY)
	else:
		Settings.set_value(PadControls.KEY, _saved_pad)
	layer.apply_settings()
	layer.flush()
	if _kept_big_hand == null:
		Settings.clear_value(FanHand.BIG_HAND_KEY)
	else:
		Settings.set_value(FanHand.BIG_HAND_KEY, _kept_big_hand)
	for key in [FanHand.POS_KEY, FanHand.POS_KEY_UPRIGHT]:
		Settings.clear_value(key)
	get_viewport().gui_release_focus()
	await fx.restore()


# ------------------------------------------------------------- helpers --

func pad(button: int, pressed: bool) -> void:
	var jb := InputEventJoypadButton.new()
	jb.device = 0
	jb.button_index = button
	jb.pressed = pressed
	Input.parse_input_event(jb)
	Input.flush_buffered_events()
	layer.flush()


func tilt(axis: int, value: float) -> void:
	var jm := InputEventJoypadMotion.new()
	jm.device = 0
	jm.axis = axis
	jm.axis_value = value
	Input.parse_input_event(jm)
	Input.flush_buffered_events()
	layer.flush()


func press(button: int) -> void:
	pad(button, true)
	pad(button, false)
	await wait_process_frames(1)


func point(target: Control) -> void:
	assert_true(layer.point_at(target), "control: the pointer can go to %s" % target)
	layer.flush()
	await wait_process_frames(1)


func open(n: int) -> FanHand:
	await fx.open(Sliding.board(n))
	fx.screen.game.players[0].lands_played_this_turn = 1
	fx.screen._refresh()
	await wait_process_frames(3)
	return fx.screen._hand_rows[1] as FanHand


func where(fan: FanHand) -> String:
	return Walk.stop_of(fan, get_tree().root.gui_get_hovered_control())


## Nothing was played: the hand whole, the duel waiting, nothing pending.
func played_nothing(n: int, label: String) -> void:
	var s := fx.screen
	assert_eq(s.game.players[0].hand.size(), n, label + ": the hand whole")
	assert_eq(s.mode, DuelScreen.Mode.NORMAL, label + ": the duel waits")
	assert_null(s._pending_card, label + ": nothing being cast")
	assert_false(s.is_paused(), label + ": no Pause window")


## The fan picked up with the pad: the pointer on the grip, A tapped.
func pick_up(fan: FanHand) -> void:
	await point(fan.grip())
	assert_eq(where(fan), "grip", "control: the pointer on the grip")
	await press(PadControls.CLICK_BUTTON)
	await wait_process_frames(1)


func grip_centre(fan: FanHand) -> Vector2:
	var g := fan.grip()
	return g.get_global_transform_with_canvas() * (g.size / 2.0)


# ------------------------------------------------------- picking it up --

func test_a_on_the_grip_picks_the_fan_up_and_the_dpad_moves_it_a_step_a_press() -> void:
	for upright in [false, true]:
		fx.switch(upright)
		await fx.turn(UPRIGHT if upright else Fixture.SIDEWAYS)
		var n := 9
		var fan := await open(n)
		var label := "upright" if upright else "sideways"
		assert_false(fan.moved(), label + ": control: home")
		await pick_up(fan)
		assert_true(fan.pad_carrying(), label + ": A on the grip picks the fan up")
		assert_false(fan.moved(), label + ": picked up, not moved yet")
		var at := fan.content_rect().position
		await press(JOY_BUTTON_DPAD_UP)
		assert_true(fan.moved(), label + ": the D-pad moves it")
		assert_almost_eq(fan.content_rect().position.y, at.y - FanHand.PAD_STEP, 0.5, label + ": up a step")
		assert_almost_eq(fan.content_rect().position.x, at.x, 0.5, label + ": straight up")
		await press(JOY_BUTTON_DPAD_LEFT)
		await press(JOY_BUTTON_DPAD_LEFT)
		var want := at + Vector2(-2.0 * FanHand.PAD_STEP, -FanHand.PAD_STEP)
		want.x = maxf(want.x, 0.0)
		assert_true(fan.content_rect().position.distance_to(want) < 0.5,
			"%s: two steps left %s (want %s)" % [label, fan.content_rect().position, want])
		layer.flush()
		await wait_process_frames(1)
		assert_true(layer.is_on(fan.grip()), label + ": the pointer goes with the grip")
		assert_true(fan.pad_carrying(), label + ": still carried")
		assert_false(Settings.has_value(fan.pos_key()), label + ": not put down yet")
		# A puts it down where it stands, remembered.
		await press(PadControls.CLICK_BUTTON)
		assert_false(fan.pad_carrying(), label + ": A puts it down")
		assert_true(fan.moved(), label + ": where it stands")
		assert_true(Settings.has_value(fan.pos_key()), label + ": the place remembered")
		var kept: Variant = Settings.get_value(fan.pos_key(), null)
		assert_true(kept is Vector2 and (kept as Vector2).distance_to(fan.content_rect().position) < 0.5,
			label + ": at the place it stands")
		played_nothing(n, label)
		# Put down, the D-pad hops again.
		await press(JOY_BUTTON_DPAD_RIGHT)
		assert_true(fan.content_rect().position.distance_to(want) < 0.5, label + ": the D-pad moves it no more")
		Settings.clear_value(fan.pos_key())
		await _close()


func test_b_puts_it_down_too_and_opens_no_pause_window() -> void:
	await fx.turn(Fixture.SIDEWAYS)
	var fan := await open(5)
	await pick_up(fan)
	assert_true(fan.pad_carrying(), "control: carried")
	await press(JOY_BUTTON_DPAD_UP)
	await press(JOY_BUTTON_B)
	assert_false(fan.pad_carrying(), "B puts it down")
	assert_true(fan.moved(), "where it stands")
	assert_true(Settings.has_value(fan.pos_key()), "remembered")
	await wait_process_frames(2)
	played_nothing(5, "B")


func test_the_left_stick_carries_the_fan_with_the_pointer() -> void:
	fx.switch(true)
	await fx.turn(UPRIGHT)
	var fan := await open(20)
	await pick_up(fan)
	var at := fan.content_rect().position
	tilt(JOY_AXIS_LEFT_Y, -1.0)
	for i in 4:
		layer.flush(0.05)
	tilt(JOY_AXIS_LEFT_Y, 0.0)
	await wait_process_frames(1)
	assert_lt(fan.content_rect().position.y, at.y - 20.0, "the stick up carries the fan up")
	assert_true(grip_centre(fan).distance_to(layer.pointer()) < 1.0, "the grip under the pointer")
	await press(JOY_BUTTON_B)
	assert_false(fan.pad_carrying(), "put down")
	played_nothing(20, "the stick")


func test_a_held_on_the_grip_with_the_stick_moving_is_still_a_drag() -> void:
	await fx.turn(Fixture.SIDEWAYS)
	var fan := await open(5)
	await point(fan.grip())
	var at := fan.content_rect().position
	pad(PadControls.CLICK_BUTTON, true)
	tilt(JOY_AXIS_LEFT_Y, -1.0)
	for i in 4:
		layer.flush(0.05)
	tilt(JOY_AXIS_LEFT_Y, 0.0)
	pad(PadControls.CLICK_BUTTON, false)
	await wait_process_frames(1)
	assert_lt(fan.content_rect().position.y, at.y - 20.0, "A held and the stick: dragged")
	assert_false(fan.pad_carrying(), "a drag picks nothing up")
	assert_true(Settings.has_value(fan.pos_key()), "a drag's place remembered as ever")
	played_nothing(5, "the drag")


# ------------------------------------------------------------- home --

func test_a_held_still_on_the_grip_puts_the_fan_home() -> void:
	for upright in [false, true]:
		fx.switch(upright)
		await fx.turn(UPRIGHT if upright else Fixture.SIDEWAYS)
		var fan := await open(9)
		var label := "upright" if upright else "sideways"
		await pick_up(fan)
		await press(JOY_BUTTON_DPAD_UP)
		await press(JOY_BUTTON_DPAD_UP)
		await press(JOY_BUTTON_B)
		assert_true(fan.moved(), label + ": control: moved")
		layer.flush()
		await wait_process_frames(1)
		assert_true(layer.is_on(fan.grip()), label + ": control: the pointer on the grip")
		pad(PadControls.CLICK_BUTTON, true)
		await get_tree().create_timer(FanHand.PAD_HOLD_SECONDS * 0.5).timeout
		assert_true(fan.moved(), label + ": not home before the hold is long enough")
		await get_tree().create_timer(FanHand.PAD_HOLD_SECONDS * 0.5 + 0.15).timeout
		assert_false(fan.moved(), label + ": held still: home")
		assert_false(Settings.has_value(fan.pos_key()), label + ": the place forgotten")
		pad(PadControls.CLICK_BUTTON, false)
		await wait_process_frames(2)
		assert_false(fan.pad_carrying(), label + ": the hold's release picks nothing up")
		played_nothing(9, label)
		await _close()


func test_two_quick_as_on_the_grip_put_the_fan_home() -> void:
	await fx.turn(Fixture.SIDEWAYS)
	var fan := await open(9)
	await pick_up(fan)
	await press(JOY_BUTTON_DPAD_UP)
	await press(PadControls.CLICK_BUTTON)
	assert_true(fan.moved(), "control: moved and put down")
	layer.flush()
	await wait_process_frames(1)
	# The double-click the pad types: two As at one place within its time.
	pad(PadControls.CLICK_BUTTON, true)
	pad(PadControls.CLICK_BUTTON, false)
	pad(PadControls.CLICK_BUTTON, true)
	pad(PadControls.CLICK_BUTTON, false)
	await wait_process_frames(2)
	assert_false(fan.moved(), "two quick As: home")
	assert_false(fan.pad_carrying(), "and not carried")
	played_nothing(9, "double A")


# ------------------------------------------------- never plays a card --

func test_while_carried_the_pads_a_and_trigger_reach_no_card() -> void:
	fx.switch(true)
	await fx.turn(UPRIGHT)
	var n := 20
	var fan := await open(n)
	var ape: MiniCard = null
	for c in fan.get_children():
		if c is MiniCard and (c as MiniCard).instance.data.card_name == "Kird Ape":
			ape = c
	assert_true(ape != null and ape.visible and ape.castable, "control: Kird Ape in view and castable")
	await pick_up(fan)
	# The pointer driven onto a card while carried: the fan follows it, and
	# a press there is no press on the card.
	await point(ape)
	pad(PadControls.CLICK_BUTTON, true)
	pad(PadControls.CLICK_BUTTON, false)
	await wait_process_frames(2)
	assert_false(fan.pad_carrying(), "A put it down")
	played_nothing(n, "A while carried")
	await pick_up(fan)
	tilt(JOY_AXIS_TRIGGER_RIGHT, 1.0)
	tilt(JOY_AXIS_TRIGGER_RIGHT, 0.0)
	await wait_process_frames(2)
	assert_false(fan.pad_carrying(), "the trigger (the left button) put it down")
	played_nothing(n, "the trigger while carried")
	# Put down, A on the card plays it, as ever (control).
	await point(ape)
	await press(PadControls.CLICK_BUTTON)
	await wait_process_frames(2)
	var s := fx.screen
	assert_true(s.mode != DuelScreen.Mode.NORMAL or s._pending_card != null \
		or s.game.players[0].hand.size() < n, "control: A on the card plays it once put down")


func test_any_other_button_of_the_duel_puts_it_down_and_does_its_own_work() -> void:
	await fx.turn(Fixture.SIDEWAYS)
	var fan := await open(5)
	var catcher := Walk.Catcher.new()
	add_child_autofree(catcher)
	await pick_up(fan)
	await press(JOY_BUTTON_DPAD_UP)
	assert_true(fan.pad_carrying(), "control: carried")
	await press(JOY_BUTTON_Y)
	assert_false(fan.pad_carrying(), "Y puts it down")
	assert_true(Settings.has_value(fan.pos_key()), "where it stands, remembered")
	assert_true(catcher.caught.has(JOY_BUTTON_Y), "and Y goes on to the duel's own work")
	# Put down, the D-pad hops again.
	var at := fan.content_rect().position
	await press(JOY_BUTTON_DPAD_UP)
	assert_true(fan.content_rect().position.distance_to(at) < 0.5, "the D-pad moves it no more")
	played_nothing(5, "Y")


func test_a_mouse_click_on_the_grip_picks_nothing_up() -> void:
	await fx.turn(Fixture.SIDEWAYS)
	var fan := await open(5)
	await fx.click(grip_centre(fan))
	await wait_process_frames(1)
	assert_false(fan.pad_carrying(), "a mouse click on the grip picks nothing up")
	assert_false(fan.moved(), "and moves nothing")


func _close() -> void:
	if fx.screen != null and is_instance_valid(fx.screen):
		fx.screen.queue_free()
	if fx.stage != null and is_instance_valid(fx.stage):
		fx.stage.queue_free()
	fx.screen = null
	fx.stage = null
	await wait_process_frames(2)
