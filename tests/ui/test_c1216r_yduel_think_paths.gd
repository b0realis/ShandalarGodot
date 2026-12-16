extends GutTest
## WHILE THE COMPUTER THINKS, AND JUST AFTER (the robustness campaign of
## 2026-12-16; [ThinkGate]).
##  - rthreads-3 / rsave-1: the game record failing during a decision told
##    its failure from the decision's thread (the Situation Bar's label, its
##    ink and its timer touched off the main thread); it is handed to the
##    main thread as the screen's other handlers are, and a failure as the
##    screen closes is told to nobody.
##  - rthreads-4: the fence played again the very event objects Input had
##    parsed, which Godot calls unsafe in the frame it heard them; it plays
##    copies.
##  - rduel's note: a press made while the computer thought, played again
##    after it, sent away at once the Mana Burn! window (or landed the coin
##    of the coin window) that same decision opened; such a press is not
##    the window's.
##  - rthreads-2: the pad pointer slid on the tilt it read before the fence
##    and the right stick's wheel turned on; both stand still while the
##    computer thinks.

var _saved := {}
var _made: Array[InputEvent] = []
var _dirs: Array[String] = []


class SlowAi extends AiPlayer:
	var gate := Semaphore.new()
	func act(game: MtgGame) -> String:
		gate.wait()
		return super.act(game)


## Hears what reaches the tree's `_input` after the fence.
class Ear extends Node:
	var heard: Array[InputEvent] = []
	func _input(event: InputEvent) -> void:
		if event is InputEventKey and (event as InputEventKey).keycode == KEY_F30:
			heard.append(event)
		elif event is InputEventMouseMotion and is_equal_approx((event as InputEventMouseMotion).pressure, 0.375):
			heard.append(event)   # (the viewport hands on a moved copy: known by its pressure)


func before_each() -> void:
	for key in [ThinkGate.SETTING, ManaBurnWindow.STYLE_KEY, CoinFlipShow.STYLE_KEY, PadControls.KEY]:
		_saved[key] = Settings.get_value(key, null) if Settings.has_value(key) else null
	Settings.set_value(ThinkGate.SETTING, true)
	_made.clear()


func after_each() -> void:
	ThinkGate.join()
	ThinkGate.drop()
	for key in _saved:
		if _saved[key] == null:
			Settings.clear_value(key)
		else:
			Settings.set_value(key, _saved[key])
	var pad := get_tree().root.get_node_or_null("PadControls")
	if pad != null:
		if pad.synthesized.is_connected(_on_made):
			pad.synthesized.disconnect(_on_made)
		pad.apply_settings()
	for dir in _dirs:
		for file in DirAccess.get_files_at(dir):
			DirAccess.remove_absolute(dir.path_join(file))
		DirAccess.remove_absolute(dir)
	_dirs.clear()
	await get_tree().process_frame
	await get_tree().process_frame
	await get_tree().process_frame


func _on_made(event: InputEvent) -> void:
	_made.append(event)


## A demo table whose computer to act thinks on its own thread, held open
## by a [SlowAi] until the test lets it go.
func _thinking_table() -> Array:
	var config := DuelConfig.demo_default()
	config.pace = 1000.0
	config.rng_seed = 20261216
	var t: DuelScreen = load("res://game/duel/duel_screen.tscn").instantiate()
	t.config = config
	t.think_on_thread = true
	add_child_autofree(t)
	for i in 3:
		await get_tree().process_frame
	var pid := t._ai_seat_to_act()
	var slow := SlowAi.new(pid, AiProfile.wizard())
	t._ais[pid] = slow
	t.game.set_agent(pid, slow)
	return [t, slow]


## The game record, as a real duel starts it ([method DuelScreen._new_game];
## tests never write the player's archive), told to the screen's handler.
func _record(t: DuelScreen) -> MpnArchive:
	var dir := "user://c1216r-yduel-records-%d" % Time.get_ticks_usec()
	_dirs.append(dir)
	var archive := MpnArchive.new()
	# The screen's own handler (before this campaign: the bar's _report).
	var told: Callable = Callable(t, "_on_record_failed") if t.has_method("_on_record_failed") \
		else Callable(t, "_report")
	archive.failed.connect(told)
	assert_true(archive.start(t.game, MpnArchive.metadata(t.game, "local", "", 1, t.config.player_names), dir),
		"control: the duel is recorded")
	t._public_archive = archive
	return archive


func _key(code: Key, pressed := true) -> InputEventKey:
	var k := InputEventKey.new()
	k.keycode = code
	k.physical_keycode = code
	k.pressed = pressed
	return k


# --------------------------------------------- rthreads-3 / rsave-1 --

func test_the_screen_hands_the_records_failure_to_the_main_thread() -> void:
	var source: String = (load("res://game/duel/duel_screen.gd") as GDScript).source_code
	assert_true(source.contains("_public_archive.failed.connect(_on_record_failed)"),
		"a real duel's record tells its failure to the handler that hands it over")


func test_a_record_failing_while_the_computer_thinks_is_told_on_the_main_thread() -> void:
	if not ThinkGate.available():
		pass_test("no threads here")
		return
	var made := await _thinking_table()
	var t: DuelScreen = made[0]
	var slow: SlowAi = made[1]
	var archive := _record(t)
	var raised: Array = []
	archive.failed.connect(func(_m: String) -> void: raised.append(ThinkGate.on_main()))
	# The next line the record writes fails (the 32 MiB cap stands in for a
	# full disk: both go through MpnArchive._fail).
	archive._bytes = MpnCodec.MAX_BYTES
	for i in 400:
		slow.gate.post()
	var started := false
	var steps := 0
	while raised.is_empty() and steps < 300 and not t.game.game_over:
		steps += 1
		t._ai_step()
		started = started or t.thinking()
		while t.thinking():
			await get_tree().process_frame
		await get_tree().process_frame
	await get_tree().process_frame
	assert_true(started, "control: the computer thought on its own thread")
	assert_eq(raised, [false], "control: the record failed on the decision's thread")
	assert_string_contains(t._prompt_label.text, "Past Games", "the failure is on the bar")
	assert_true(t._prompt_label.has_theme_color_override("font_color"), "in the warning's ink")
	assert_false(t._flash_timer.is_stopped(), "and its timer runs to hand the bar back")


func test_a_record_failing_as_the_screen_closes_is_told_to_nobody() -> void:
	var t: DuelScreen = load("res://game/duel/duel_screen.tscn").instantiate()
	t.config = DuelConfig.demo_default()
	t.config.pace = 1000.0
	add_child(t)
	await get_tree().process_frame
	var archive := _record(t)
	var raised := [0]
	archive.failed.connect(func(_m: String) -> void: raised[0] += 1)
	archive._bytes = MpnCodec.MAX_BYTES   # the closing line will not fit
	remove_child(t)
	t.free()
	assert_eq(raised[0], 1, "control: the record's closing line failed")
	assert_engine_error_count(0, "no screen out of the tree was told (no timer started there)")


# --------------------------------------------------------- rthreads-4 --

func test_the_fence_plays_again_copies_of_what_it_kept() -> void:
	var ear := Ear.new()
	add_child_autofree(ear)
	var fence := ThinkGate.Fence.new()
	get_tree().root.add_child(fence)
	var press := _key(KEY_F30)
	var move := InputEventMouseMotion.new()
	move.position = Vector2(3, 4)
	move.global_position = move.position
	move.pressure = 0.375
	Input.parse_input_event(move)
	Input.parse_input_event(press)
	Input.flush_buffered_events()
	assert_eq(ear.heard.size(), 0, "control: the fence kept them")
	fence.release()
	Input.flush_buffered_events()
	assert_eq(ear.heard.size(), 2, "both played again")
	for event in ear.heard:
		assert_false(is_same(event, press) or is_same(event, move),
			"a new event, not the one Input parsed already")
	var key_heard: InputEventKey = null
	for event in ear.heard:
		if event is InputEventKey:
			key_heard = event
	assert_not_null(key_heard)
	if key_heard != null:
		assert_true(key_heard.pressed and key_heard.keycode == KEY_F30, "the same press")


# ---------------------------------------------- rduel's note: replays --

func _burn_screen() -> DuelScreen:
	ManaBurnWindow.set_style(ManaBurnWindow.STYLE_WINDOW)
	CoinFlipShow.set_stored_style(CoinFlipShow.STYLE_WINDOW)
	var t: DuelScreen = load("res://game/duel/duel_screen.tscn").instantiate()
	t.config = DuelConfig.demo_default()
	t.config.pace = 1000.0
	add_child_autofree(t)
	t.set_anchors_preset(Control.PRESET_TOP_LEFT)
	t.size = Vector2(1280, 800)
	for i in 3:
		await get_tree().process_frame
	return t


func test_a_press_made_while_the_computer_thought_leaves_its_burn_window_up() -> void:
	var t := await _burn_screen()
	var fence := ThinkGate.Fence.new()
	get_tree().root.add_child(fence)
	# The player presses a key while the computer thinks...
	Input.parse_input_event(_key(KEY_F30))
	Input.parse_input_event(_key(KEY_F30, false))
	Input.flush_buffered_events()
	# ...and the decision ends with a burn: its signals handled (the window
	# opens at the end of the frame), then the fence goes.
	t._table_notices.note_burn(0, 2)
	fence.release()
	await get_tree().process_frame
	await get_tree().process_frame
	await get_tree().process_frame
	var burn: ManaBurnWindow = t._table_notices.burn_window
	assert_true(burn != null and is_instance_valid(burn), "control: the window opened")
	if burn == null or not is_instance_valid(burn):
		return
	assert_true(burn.is_holding(), "the press made before it opened does not send it away")
	# A press made now does.
	Input.parse_input_event(_key(KEY_F30))
	Input.parse_input_event(_key(KEY_F30, false))
	Input.flush_buffered_events()
	assert_false(burn.is_holding(), "control: a press made after it opened sends it away")


func test_a_press_made_while_the_computer_thought_leaves_its_coin_turning() -> void:
	var t := await _burn_screen()
	var fence := ThinkGate.Fence.new()
	get_tree().root.add_child(fence)
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	click.position = Vector2(20, 20)
	click.global_position = click.position
	Input.parse_input_event(click)
	var lift := click.duplicate()
	lift.pressed = false
	Input.parse_input_event(lift)
	Input.flush_buffered_events()
	t._table_notices.note_flip(1, true, "Mana Clash")
	fence.release()
	await get_tree().process_frame
	await get_tree().process_frame
	var coin: CoinFlipShow = t._table_notices.coin_show
	assert_true(coin != null and is_instance_valid(coin), "control: the coin window opened")
	if coin == null or not is_instance_valid(coin):
		return
	assert_eq(coin.phase, CoinFlipShow.Phase.TURNING, "the coin is seen turning")


# --------------------------------------------------------- rthreads-2 --

func _pad_layer() -> Node:
	var pad := get_tree().root.get_node_or_null("PadControls")
	Settings.set_value(PadControls.KEY, PadControls.ON)
	pad.apply_settings()
	pad.synthesized.connect(_on_made)
	return pad


func _tilt(axis: int, value: float) -> void:
	var jm := InputEventJoypadMotion.new()
	jm.device = 0
	jm.axis = axis as JoyAxis
	jm.axis_value = value
	Input.parse_input_event(jm)
	Input.flush_buffered_events()


func _button(button: int, pressed: bool) -> void:
	var jb := InputEventJoypadButton.new()
	jb.device = 0
	jb.button_index = button as JoyButton
	jb.pressed = pressed
	Input.parse_input_event(jb)
	Input.flush_buffered_events()


func test_the_pad_pointer_stands_still_while_the_computer_thinks() -> void:
	var pad := _pad_layer()
	_tilt(JOY_AXIS_LEFT_X, 0.6)
	pad.flush(1.0 / 60.0)
	pad.flush(1.0 / 60.0)
	var aimed: Vector2 = pad.pointer()
	var fence := ThinkGate.Fence.new()
	get_tree().root.add_child(fence)
	# Let go where aimed and press A, while the computer thinks 0.4 s.
	_tilt(JOY_AXIS_LEFT_X, 0.0)
	_button(JOY_BUTTON_A, true)
	_button(JOY_BUTTON_A, false)
	for i in 24:
		pad.flush(1.0 / 60.0)
	var after_thought: Vector2 = pad.pointer()
	_made.clear()
	fence.release()
	Input.flush_buffered_events()
	pad.flush(1.0 / 60.0)
	pad.flush(1.0 / 60.0)
	var click_at := Vector2(-1, -1)
	for e in _made:
		if e is InputEventMouseButton and (e as InputEventMouseButton).pressed:
			click_at = (e as InputEventMouseButton).position
			break
	assert_almost_eq(after_thought.x, aimed.x, 0.5, "the pointer stood where the stick was let go")
	assert_almost_eq(click_at.x, aimed.x, 0.5, "A clicks where the player aimed")
	# Control: with no fence the stick moves the pointer as ever.
	_tilt(JOY_AXIS_LEFT_X, 0.6)
	pad.flush(1.0 / 60.0)
	pad.flush(1.0 / 60.0)
	assert_gt(pad.pointer().x, aimed.x + 1.0, "control: unfenced, the stick moves the pointer")
	_tilt(JOY_AXIS_LEFT_X, 0.0)
	pad.flush(1.0 / 60.0)


func test_the_right_sticks_wheel_does_not_turn_while_the_computer_thinks() -> void:
	var pad := _pad_layer()
	_tilt(JOY_AXIS_RIGHT_Y, 1.0)
	pad.flush(1.0 / 60.0)
	var fence := ThinkGate.Fence.new()
	get_tree().root.add_child(fence)
	_tilt(JOY_AXIS_RIGHT_Y, 0.0)   # let go at once, fenced
	_made.clear()
	for i in 60:   # a one-second decision
		pad.flush(1.0 / 60.0)
	var notches := 0
	for e in _made:
		if e is InputEventMouseButton and (e as InputEventMouseButton).pressed \
				and (e as InputEventMouseButton).button_index == MOUSE_BUTTON_WHEEL_DOWN:
			notches += 1
	fence.release()
	Input.flush_buffered_events()
	pad.flush(1.0 / 60.0)
	assert_eq(notches, 0, "no wheel turns while the computer thinks")
