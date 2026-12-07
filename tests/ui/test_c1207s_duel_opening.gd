extends GutTest
## THE OPENING, SMOOTHER (smoothness campaign 2026-12-07, duel fixer).
##
##  * duel 2 — a held duel's question asked over the opening (Ironman's
##    `Exit game`, `Return to main menu`, `Exit duel` from the Pause window)
##    did not hold it: the row ran out, the coin played and the opening
##    window came up UNDER the question and took the focus, so a reflex
##    Return meant for `Cancel` chose `Play first`; a click on the question
##    during the coin's movie skipped the movie. The question over the Quit
##    door was titled `Concede`. Now the question holds the opening as the
##    Pause window does, and the Quit door's question has its own title.
##  * duel 4 — during the opening Esc and the pad's B did nothing, and after
##    the Pause window (or the question) closed over the splash or the
##    opening window no button held the focus: Return and Space were dead.
##    Now Esc opens the Pause window there as over the table, and the focus
##    goes back to what had it.
##  * duel 5 — the shuffle's row was the only wait of the opening no press
##    shortened. Now one press ends the row (the coin still plays); a player
##    who presses nothing sees the row as it was.
##
## Nothing here quits: the screen's quit is counted instead.

var _had := false
var _saved: Variant = null


## A duel screen that shows the shuffle (headless never does), counts its
## sounds, the sounds stopped and its quits.
class OpeningScreen:
	extends DuelScreen
	var wanted := true
	var sounds: Array[String] = []
	var stopped: Array[String] = []
	var quits := 0

	func shuffle_fan_wanted() -> bool:
		return wanted

	func _play_sfx(key: String) -> void:
		sounds.append(key)

	func _stop_sfx(key: String) -> void:
		stopped.append(key)

	func _quit_game() -> void:
		quits += 1


func before_each() -> void:
	_had = Settings.has_value(DuelOptions.SHUFFLE_ANIMATION_KEY)
	_saved = Settings.get_value(DuelOptions.SHUFFLE_ANIMATION_KEY, null)


func after_each() -> void:
	Ironman.duel_held = false
	if _had:
		Settings.set_value(DuelOptions.SHUFFLE_ANIMATION_KEY, _saved, false)
	else:
		Settings.clear_value(DuelOptions.SHUFFLE_ANIMATION_KEY)
	get_viewport().gui_release_focus()
	await get_tree().process_frame


## A duel against the computer, the whole window, its own timer never
## firing in a test; [param held] an Ironman duel's holder's words.
func _screen(held := false, wanted := true) -> OpeningScreen:
	var config := DuelConfig.hotseat_default()
	config.pilots = [null, AiProfile.wizard()]
	config.pace = 1000.0
	config.rng_seed = 93100
	var screen := OpeningScreen.new()
	screen.wanted = wanted
	screen.config = config
	if held:
		screen.leave_title = WorldDuels.LEAVE_TITLE
		screen.leave_question = "Concede the duel to the Test Beast? It counts as a loss: your ante is lost."
		screen.menu_question = WorldDuels.MENU_IRONMAN
		screen.quit_question = WorldDuels.quit_words(WorldDuels.MENU_IRONMAN)
		screen.leave_label = WorldDuels.LEAVE_LABEL
	screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child_autofree(screen)
	await get_tree().process_frame
	await get_tree().process_frame
	if held:
		Ironman.duel_held = true
	return screen


func _seconds(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


func _frames(count := 2) -> void:
	for i in count:
		await get_tree().process_frame


func _focus() -> Control:
	return get_viewport().gui_get_focus_owner()


func _focus_text() -> String:
	var owner := _focus()
	if owner is Button:
		return (owner as Button).text
	return "<none>" if owner == null else String(owner.name)


## A key as the player presses it: down and up, through the window.
func _key(keycode: Key) -> void:
	for pressed in [true, false]:
		var key := InputEventKey.new()
		key.keycode = keycode
		key.physical_keycode = keycode
		key.pressed = pressed
		get_viewport().push_input(key)
	await _frames(2)


func _pad(button: JoyButton) -> void:
	for pressed in [true, false]:
		var event := InputEventJoypadButton.new()
		event.button_index = button
		event.pressed = pressed
		get_viewport().push_input(event)
	await _frames(2)


func _click(at := Vector2(40, 40)) -> void:
	for pressed in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = at
		event.global_position = at
		event.pressed = pressed
		get_viewport().push_input(event)
	await _frames(2)


func _texts(node: Node) -> String:
	var out := ""
	for child in node.find_children("*", "Label", true, false):
		out += (child as Label).text + "\n"
	return out


func _opening_window(screen: DuelScreen) -> OpeningWindow:
	var found := screen.find_children("*", "OpeningWindow", true, false)
	return null if found.is_empty() else found[0] as OpeningWindow


## The row, then the opening window, as [method DuelScreen._run_coin_toss]
## runs them (headless has no coin).
func _run_row_then_opening(screen: DuelScreen, state: Dictionary) -> void:
	await screen._shuffle_before_toss()
	state["row"] = true
	if not screen.is_inside_tree():
		return
	await screen._await_unpaused()
	if not screen.is_inside_tree():
		return
	state["opening"] = true
	await screen._run_opening_hand(0)


# ============================== duel 2: the question holds the opening ==

func test_a_question_over_the_row_holds_the_opening_and_keeps_return() -> void:
	var screen := await _screen(true)
	screen._toss_active = true
	var state := {"row": false, "opening": false}
	_run_row_then_opening(screen, state)
	var fan := screen.get_node_or_null("ShuffleFan") as ShuffleFan
	assert_not_null(fan, "control: a row is out")
	if fan == null:
		return
	await _seconds(0.15)
	screen._open_pause()
	screen._on_pause_chosen(DuelPause.Action.QUIT)
	assert_true(screen.leave_question_open(), "control: Ironman's Exit game asks")
	assert_eq(_focus_text(), "Cancel", "control: Cancel holds the focus")
	assert_eq(fan.process_mode, Node.PROCESS_MODE_DISABLED, "the row stands still under the question")
	var clock := fan._clock
	await _seconds(ShuffleFan.length() + 0.4)
	assert_true(is_instance_valid(fan) and not fan.is_done(), "the row is still out")
	assert_eq(fan._clock, clock, "not a step further")
	assert_false(state["row"], "the opening does not go on")
	assert_null(_opening_window(screen), "no opening window comes up under the question")
	assert_eq(_focus_text(), "Cancel", "the question keeps the focus")
	await _key(KEY_ENTER)
	assert_false(screen.leave_question_open(), "Return is the question's Cancel")
	assert_eq(screen.quits, 0)
	assert_eq(fan.process_mode, Node.PROCESS_MODE_INHERIT, "and the row runs on")
	var waited := 0.0
	while _opening_window(screen) == null and waited < 3.0:
		await _seconds(0.05)
		waited += 0.05
	assert_true(state["row"], "the row ends")
	assert_not_null(_opening_window(screen), "then the opening window comes")
	await _frames(2)
	assert_eq(_focus_text(), "Play first", "and holds the keys")
	screen._toss_active = false


func test_the_pause_window_over_the_question_keeps_the_row_held() -> void:
	var screen := await _screen(true)
	screen._toss_active = true
	var state := {"row": false, "opening": false}
	_run_row_then_opening(screen, state)
	var fan := screen.get_node_or_null("ShuffleFan") as ShuffleFan
	assert_not_null(fan)
	if fan == null:
		return
	screen._ask_to_leave(true, true)
	screen._open_pause()   # Start over the question
	screen._close_pause()  # and B again
	assert_true(screen.leave_question_open(), "control: the question is still up")
	assert_eq(fan.process_mode, Node.PROCESS_MODE_DISABLED, "the row stays held under the question")
	screen._cancel_leave()
	assert_eq(fan.process_mode, Node.PROCESS_MODE_INHERIT, "it goes on once nothing is asked")
	screen._toss_active = false


func test_a_click_on_the_question_does_not_skip_the_coin_movie() -> void:
	var screen := await _screen(true)
	screen._toss_active = true
	var toss := CoinToss.new()
	toss.z_index = 250
	screen.add_child(toss)
	screen._toss_overlay = toss
	toss._video_playing = true   # as `_play_video` sets it while the movie runs
	screen._ask_to_leave(true, true)
	await _frames(2)
	assert_eq(toss.process_mode, Node.PROCESS_MODE_DISABLED, "the coin stands still under the question")
	assert_true(toss.is_held(), "and is held")
	await _click(Vector2(640, 400))
	assert_false(toss._video_skip_requested, "a click on the question is not the movie's skip")
	await _key(KEY_SPACE)
	assert_false(toss._video_skip_requested, "nor is a key")
	screen._cancel_leave()
	await _frames(1)
	assert_false(toss.is_held(), "the coin goes on as the question goes")
	assert_true(toss.hurry(), "control: then a press skips the movie")
	toss._video_playing = false
	screen._toss_overlay = null
	toss.queue_free()
	screen._toss_active = false


func test_the_next_stage_waits_for_the_question() -> void:
	var screen := await _screen(true)
	screen._ask_to_leave(true)
	var done := [false]
	var waiter := func() -> void:
		await screen._await_unpaused()
		done[0] = true
	waiter.call()
	await _frames(3)
	assert_false(done[0], "nothing starts while the question is up")
	screen._cancel_leave()
	await _frames(2)
	assert_true(done[0], "and it starts once it is answered")


func test_the_quit_door_s_question_has_its_own_title() -> void:
	var screen := await _screen(true, false)
	screen._on_pause_chosen(DuelPause.Action.QUIT)
	assert_true(screen.leave_question_open(), "control: it asks")
	var texts := _texts(screen._leave_dialog)
	assert_string_contains(texts, DuelPause.ENTRIES[DuelPause.Action.QUIT], "titled by its door")
	assert_false(texts.contains(WorldDuels.LEAVE_TITLE + "\n"), "not the holder's Concede")
	assert_string_contains(texts, "Quit the game?", "the words as before")
	screen._cancel_leave()
	screen._on_pause_chosen(DuelPause.Action.MAIN_MENU)
	assert_string_contains(_texts(screen._leave_dialog), WorldDuels.LEAVE_TITLE,
		"the other doors keep the holder's title")
	screen._cancel_leave()


# ===================================== duel 4: the opening's keys =====

func test_escape_and_b_open_the_pause_window_over_the_splash() -> void:
	var screen := await _screen()
	screen._toss_active = true
	var state := {"gone": false}
	var runner := func() -> void:
		await screen._run_intro()
		state["gone"] = true
	runner.call()
	await _frames(1)
	assert_eq(_focus_text(), "Go!", "control: Go! holds the focus")
	await _key(KEY_ESCAPE)
	assert_true(screen.is_paused(), "Esc opens the Pause window over the splash")
	assert_false(screen._intro_overlay.is_processing(), "which holds its five seconds")
	await _key(KEY_ESCAPE)
	assert_false(screen.is_paused(), "and Esc closes it")
	assert_eq(_focus_text(), "Go!", "the focus is back on Go!")
	await _seconds(DuelScreen.DOUBLED_MS / 1000.0 + 0.05)   # not one doubled press
	await _pad(JOY_BUTTON_B)
	assert_true(screen.is_paused(), "the pad's B opens it too")
	await _pad(JOY_BUTTON_B)
	assert_false(screen.is_paused())
	await _key(KEY_ENTER)
	assert_true(state["gone"], "Return presses Go! after the window")
	screen._toss_active = false


func test_the_opening_window_gets_the_keys_back_after_the_pause() -> void:
	var screen := await _screen()
	screen._toss_active = true
	var answers: Array = []
	var runner := func() -> void:
		await screen._run_opening_hand(0)
	runner.call()
	await _frames(2)
	var window := _opening_window(screen)
	assert_not_null(window, "control: the opening window is up")
	if window == null:
		return
	window.answered.connect(func(answer: int) -> void: answers.append(answer))
	assert_eq(_focus_text(), "Play first", "control: Play first holds the focus")
	await _key(KEY_Q)
	assert_true(screen.is_paused())
	await _key(KEY_Q)
	assert_false(screen.is_paused())
	assert_eq(_focus_text(), "Play first", "back on Play first")
	await _key(KEY_ESCAPE)
	assert_true(screen.is_paused(), "Esc over the opening window opens the Pause window")
	await _key(KEY_ESCAPE)
	assert_eq(_focus_text(), "Play first")
	await _key(KEY_ENTER)
	assert_eq(answers, [OpeningWindow.Answer.PLAY_FIRST], "Return answers the window")
	screen._toss_active = false


func test_the_question_s_cancel_gives_the_keys_back_on_the_splash() -> void:
	var screen := await _screen(true)
	screen._toss_active = true
	var runner := func() -> void:
		await screen._run_intro()
	runner.call()
	await _frames(1)
	assert_eq(_focus_text(), "Go!", "control")
	await _key(KEY_Q)
	screen._on_pause_chosen(DuelPause.Action.QUIT)
	await _frames(1)
	assert_eq(_focus_text(), "Cancel", "the question has the keys")
	await _key(KEY_ESCAPE)
	assert_false(screen.leave_question_open(), "Esc is its Cancel")
	assert_eq(_focus_text(), "Go!", "and the keys go back to Go!")
	await _seconds(DuelScreen.DOUBLED_MS / 1000.0 + 0.05)   # not one doubled press
	await _pad(JOY_BUTTON_B)
	assert_true(screen.is_paused(), "B then opens the Pause window: one layer at a time")
	await _pad(JOY_BUTTON_B)
	if is_instance_valid(screen._intro_overlay):
		screen._intro_overlay.go_pressed.emit()
	await _frames(1)
	screen._toss_active = false


# ====================================== duel 5: a press ends the row ==

func _row(screen: DuelScreen, state: Dictionary) -> ShuffleFan:
	var runner := func() -> void:
		await screen._shuffle_before_toss()
		state["done"] = true
	runner.call()
	return screen.get_node_or_null("ShuffleFan") as ShuffleFan


func test_one_press_ends_the_row_and_only_the_row() -> void:
	var screen := await _screen()
	screen._toss_active = true
	var state := {"done": false}
	var toss := CoinToss.new()
	var runner := func() -> void:
		await screen._shuffle_before_toss()
		state["done"] = true
		# The coin comes next: in the air, a press would end its spin.
		toss._spin_playing = true
		screen.add_child(toss)
		screen._toss_overlay = toss
	runner.call()
	var fan := screen.get_node_or_null("ShuffleFan") as ShuffleFan
	assert_not_null(fan, "control: a row is out")
	if fan == null:
		return
	await _frames(1)
	var started := Time.get_ticks_msec()
	await _key(KEY_SPACE)
	assert_true(state["done"], "Space ends the row")
	assert_lt(Time.get_ticks_msec() - started, 500, "well before its %.2f s" % ShuffleFan.length())
	assert_false(is_instance_valid(fan), "the row is gone")
	assert_eq(screen.stopped, ["sfx_shuffle"] as Array[String], "and its sound with it")
	assert_false(toss._spin_skip_requested, "the same press did not end the coin's spin")
	await _key(KEY_SPACE)
	assert_true(toss._spin_skip_requested, "a second press does: one press, one part")
	screen._toss_overlay = null
	toss.queue_free()
	screen._toss_active = false


func test_return_the_pad_and_a_click_end_the_row_too() -> void:
	var presses := {
		"Return": func() -> void: await _key(KEY_ENTER),
		"pad X": func() -> void: await _pad(JOY_BUTTON_X),
		"pad RB": func() -> void: await _pad(JOY_BUTTON_RIGHT_SHOULDER),
		"a click": func() -> void: await _click(),
	}
	for label in presses:
		var screen := await _screen()
		screen._toss_active = true
		var state := {"done": false}
		var fan := _row(screen, state)
		assert_not_null(fan, "control: a row is out (%s)" % label)
		if fan == null:
			continue
		await _frames(1)
		await (presses[label] as Callable).call()
		await _frames(1)
		assert_true(state["done"], "%s ends the row" % label)
		screen._toss_active = false
		screen.queue_free()
		await _frames(1)


func test_no_press_and_the_row_is_as_it_was() -> void:
	var screen := await _screen()
	screen._toss_active = true
	var state := {"done": false}
	var fan := _row(screen, state)
	assert_not_null(fan)
	if fan == null:
		return
	var started := Time.get_ticks_msec()
	while not state["done"] and Time.get_ticks_msec() - started < 3000:
		await _frames(1)
	assert_true(state["done"])
	assert_gt(Time.get_ticks_msec() - started, int(ShuffleFan.length() * 1000.0) - 100,
		"the whole row, about a second")
	assert_eq(screen.stopped.size(), 0, "its sound untouched")
	screen._toss_active = false


func test_a_press_under_the_pause_window_does_not_end_the_row() -> void:
	var screen := await _screen()
	screen._toss_active = true
	var state := {"done": false}
	var fan := _row(screen, state)
	assert_not_null(fan)
	if fan == null:
		return
	screen._open_pause()
	assert_false(fan.hurry(), "a held row is not hurried")
	await _key(KEY_ENTER)   # presses the Pause window's Return to game
	assert_false(screen.is_paused(), "control: Return was the window's own")
	assert_false(state["done"], "the row was not ended by it")
	assert_true(is_instance_valid(fan) and not fan.is_done())
	screen._toss_active = false


func test_the_fan_alone_hurries_once() -> void:
	var fan := ShuffleFan.new()
	add_child_autofree(fan)
	var piles: Array[Dictionary] = [{"rect": Rect2(100, 100, 60, 84), "count": 40}]
	fan.build(piles, null)
	var heard := {"hurried": 0, "finished": 0}
	fan.hurried.connect(func() -> void: heard["hurried"] += 1)
	fan.finished.connect(func() -> void: heard["finished"] += 1)
	assert_true(fan.hurry(), "a row out is hurried")
	assert_false(fan.hurry(), "once")
	assert_eq(heard["hurried"], 1)
	assert_eq(heard["finished"], 0, "the press is spent: gathered on the next frame")
	await _frames(2)
	assert_eq(heard["finished"], 1, "gathered")
