extends GutTest
## THE COMPUTER THINKS ON A THREAD OF ITS OWN (the owner, 2026-12-09:
## *"Check if we can move the AI thinking to another thread - if available
## of-course - autodetect. -this would make everything smoother!"*):
## [ThinkGate] and [method DuelScreen._think_on_thread].

var _setting_was: Variant


func before_each() -> void:
	_setting_was = Settings.get_value(ThinkGate.SETTING, true)
	Settings.set_value(ThinkGate.SETTING, true)


func after_each() -> void:
	Settings.set_value(ThinkGate.SETTING, _setting_was)
	ThinkGate.join()
	ThinkGate.drop()


func _frames(count: int) -> void:
	for i in count:
		await get_tree().process_frame


# ------------------------------------------------------------- the gate --

func test_it_is_found_by_the_machine_and_switched_off_in_the_options() -> void:
	var can := OS.get_processor_count() >= 2 and not OS.has_feature("nothreads")
	assert_eq(ThinkGate.available(), can, "two cores and threads: %s" % can)
	Settings.set_value(ThinkGate.SETTING, false)
	assert_false(ThinkGate.available(), "switched off, never")


func test_on_the_main_thread_a_handler_runs_at_once() -> void:
	assert_true(ThinkGate.on_main())
	assert_false(ThinkGate.hold(func() -> void: pass), "nothing is kept on the main thread")


func test_a_handler_raised_on_another_thread_waits_for_the_main_one_in_order() -> void:
	var seen: Array[String] = []
	var where: Array[bool] = []
	var raise := func() -> void:
		for i in 3:
			var word := "signal %d" % i
			var handler := func() -> void:
				seen.append(word)
				where.append(ThinkGate.on_main())
			if not ThinkGate.hold(handler):
				handler.call()
	assert_true(ThinkGate.run(raise), "a thread")
	assert_true(ThinkGate.busy())
	while not ThinkGate.done():
		await get_tree().process_frame
	ThinkGate.join()
	assert_true(seen.is_empty(), "nothing handled on the thread")
	ThinkGate.flush()
	assert_eq(seen, ["signal 0", "signal 1", "signal 2"] as Array[String], "in the order raised")
	assert_eq(where, [true, true, true] as Array[bool], "on the main thread")
	assert_false(ThinkGate.busy())


func test_one_decision_at_a_time() -> void:
	var gate := Semaphore.new()
	assert_true(ThinkGate.run(func() -> void: gate.wait()))
	assert_false(ThinkGate.run(func() -> void: pass), "a second is refused")
	gate.post()
	ThinkGate.join()


class Listener extends Node:
	var heard: Array[int] = []
	func _input(event: InputEvent) -> void:
		var key := event as InputEventKey
		if key != null and key.pressed:
			heard.append(key.keycode)


func test_the_fence_holds_the_input_and_plays_it_again() -> void:
	var listener := Listener.new()
	add_child_autofree(listener)
	var fence := ThinkGate.Fence.new()
	get_tree().root.add_child(fence)
	# Pressed and let go: the fence plays both again through Input, and a
	# press with no release would leave A held for every later script (the
	# world's A looks left).
	for code in [KEY_A, KEY_B]:
		for pressed in [true, false]:
			var key := InputEventKey.new()
			key.keycode = code
			key.pressed = pressed
			get_viewport().push_input(key)
	assert_true(listener.heard.is_empty(), "held while the computer thinks")
	fence.release()
	await _frames(2)
	assert_eq(listener.heard, [KEY_A, KEY_B] as Array[int], "played again, in order")


# ------------------------------------------------------------- the duel --

## A computer-against-computer duel driven step by step, its decisions on
## a thread of their own when [param threaded].
func _duel(threaded: bool, steps: int) -> Dictionary:
	var config := DuelConfig.demo_default()
	config.pace = 1000.0     # no dwell fires inside a test
	config.rng_seed = 20261209
	var screen: DuelScreen = load("res://game/duel/duel_screen.tscn").instantiate()
	screen.config = config
	screen.think_on_thread = threaded
	add_child_autofree(screen)
	await _frames(3)
	var threaded_steps := 0
	var fenced := false
	var still_drawn := true
	for i in steps:
		if screen.game.game_over:
			break
		screen._ai_step()
		if screen.thinking():
			threaded_steps += 1
			fenced = fenced or get_tree().root.get_node_or_null(^"ThinkFence") != null
			# The screen's own redraw waits while the computer has the game.
			var dirty_before: bool = screen._state_dirty
			screen._refresh()
			still_drawn = still_drawn and (screen._state_dirty or dirty_before)
			while screen.thinking():
				await get_tree().process_frame
	var lines := screen.game.log_lines.duplicate()
	var shown := screen._log_details.size() if "_log_details" in screen else lines.size()
	return {"screen": screen, "lines": lines, "threaded": threaded_steps, "fenced": fenced,
		"waited": still_drawn, "shown": shown, "over": screen.game.game_over}


func test_a_duel_plays_with_its_decisions_on_their_own_thread() -> void:
	if not ThinkGate.available():
		pass_test("one core or no threads here: the computer thinks on the drawing thread")
		return
	var played := await _duel(true, 160)
	assert_gt(int(played["threaded"]), 20, "the decisions ran on their own thread")
	assert_true(bool(played["fenced"]), "the input fenced while they ran")
	assert_true(bool(played["waited"]), "the screen's redraw waited for them")
	assert_null(get_tree().root.get_node_or_null(^"ThinkFence"), "and the fence lifted after")
	assert_gt((played["lines"] as Array).size(), 20, "the duel went on")
	assert_false(ThinkGate.busy(), "no thread left behind")


func test_a_threaded_duel_is_the_same_duel() -> void:
	if not ThinkGate.available():
		pass_test("one core or no threads here")
		return
	var here := await _duel(false, 120)
	var there := await _duel(true, 120)
	assert_eq(int(here["threaded"]), 0, "control: the first on the drawing thread")
	assert_eq(there["lines"], here["lines"], "the same seed, the same decisions, the same log, line for line")


func test_the_switch_stands_in_the_options() -> void:
	var options: Control = load("res://game/options_screen.tscn").instantiate()
	add_child_autofree(options)
	await get_tree().process_frame
	var check := options.find_child("ComputerThread", true, false) as CheckButton
	assert_not_null(check)
	assert_true(check.button_pressed, "on by default")
	check.button_pressed = false
	assert_false(bool(Settings.get_value(ThinkGate.SETTING, true)), "off remembered")
