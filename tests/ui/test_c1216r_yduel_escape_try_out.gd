extends GutTest
## ESCAPE PEELS THE TOP WINDOW, ALSO OVER A TRY OUT WINDOW (the robustness
## campaign of 2026-12-16, rduel-2). The Try out windows' rung stood first
## in [method DuelScreen._on_escape], above the bare windows that open over
## them — the Concede question (Pause › Concede duel, the pad's Start) and
## the duel screen's own options (the strip's button) — so Escape closed
## the Try out window underneath and left the window on top standing. The
## rung now stands under those and over the held question's.

func _test_duel() -> DuelScreen:
	var p := DuelPosition.new()
	p.add(0, DuelPosition.TABLE, "Forest")
	p.add(0, DuelPosition.TABLE, "Grizzly Bears")
	p.add(0, DuelPosition.HAND, "Giant Growth")
	for i in 3:
		p.add(1, DuelPosition.TABLE, "Mountain")
	p.add(1, DuelPosition.HAND, "Hill Giant")
	p.active_player = 0
	p.step = Mtg.Step.MAIN1
	var base := DuelConfig.hotseat_default()
	base.pilots = [null, AiProfile.wizard()]
	base.player_names = ["Marton", "Cromer"]
	base.pace = 1000.0
	base.rng_seed = 4242
	var config := base.for_test(p, 4242)
	config.pace = 1000.0
	var table: DuelScreen = load("res://game/duel/duel_screen.tscn").instantiate()
	table.config = config
	table.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child_autofree(table)
	for i in 3:
		await get_tree().process_frame
	return table


func _escape() -> void:
	var down := InputEventKey.new()
	down.keycode = KEY_ESCAPE
	down.physical_keycode = KEY_ESCAPE
	down.pressed = true
	get_viewport().push_input(down)
	var up := down.duplicate()
	up.pressed = false
	get_viewport().push_input(up)
	await get_tree().process_frame
	await get_tree().process_frame


func _concede_up(t: DuelScreen) -> bool:
	return t._concede_dialog != null and is_instance_valid(t._concede_dialog) \
		and not t._concede_dialog.is_queued_for_deletion()


func _options_up(t: DuelScreen) -> bool:
	return t._screen_options_dialog != null and is_instance_valid(t._screen_options_dialog) \
		and not t._screen_options_dialog.is_queued_for_deletion()


func test_escape_closes_the_concede_question_over_a_try_out_window() -> void:
	var t := await _test_duel()
	t.try_out().open_picker(0, true)
	await get_tree().process_frame
	assert_true(t.try_out_window_open(), "control: the card window is up")
	t._ask_to_concede()   # Pause › Concede duel asks it over the window
	await get_tree().process_frame
	assert_true(_concede_up(t), "control: the question is up")
	await _escape()
	assert_false(_concede_up(t), "Escape answers the question on top")
	assert_true(t.try_out_window_open(), "and leaves the Try out window under it")
	await _escape()
	assert_false(t.try_out_window_open(), "the next Escape closes the Try out window")


func test_escape_closes_the_screen_options_over_a_try_out_window() -> void:
	var t := await _test_duel()
	t.try_out().open_life(0)
	await get_tree().process_frame
	t._open_screen_options()   # the strip's button, not refused under the window
	await get_tree().process_frame
	assert_true(_options_up(t), "control: the options window opened over the Try out window")
	get_viewport().gui_release_focus()
	await _escape()
	assert_false(_options_up(t), "Escape closes the options window on top")
	assert_true(t.try_out_window_open(), "and leaves the Try out window under it")


func test_escape_alone_still_closes_a_try_out_window() -> void:
	var t := await _test_duel()
	t.try_out().open_life(0)
	await get_tree().process_frame
	assert_true(t.try_out_window_open(), "control: the life window is up")
	get_viewport().gui_release_focus()
	t._on_escape()
	await get_tree().process_frame
	assert_false(t.try_out_window_open(), "Escape is its Cancel")
