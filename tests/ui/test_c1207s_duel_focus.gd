extends GutTest
## THE KEYS STAY IN THE WINDOW (smoothness campaign 2026-12-07, duel 3).
##
## The arrows (and a pad's D-pad, which walks the same focus) and Tab
## walked out of the Pause window and out of the held duel's question onto
## the table under them: the life total, the Situation Bar's Done, the
## cards. Under the Pause window the table refused the press; under the
## question it did not — Return on the bar's Done passed priority while
## the player was being asked whether to quit. Now the focus goes round
## each window's own buttons, and the table refuses its presses while the
## question is up.

const LEAVE_WORDS := "Concede the duel to the Test Beast? It counts as a loss: your ante is lost."

var screen: DuelScreen


func before_each() -> void:
	var config := DuelConfig.hotseat_default()
	config.pilots = [null, AiProfile.wizard()]
	config.pace = 1000.0
	config.rng_seed = 93100
	screen = DuelScreen.held(config, WorldDuels.LEAVE_TITLE, LEAVE_WORDS,
		WorldDuels.MENU_IRONMAN, WorldDuels.LEAVE_LABEL)
	screen.quit_question = WorldDuels.quit_words(WorldDuels.MENU_IRONMAN)
	screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child_autofree(screen)
	await get_tree().process_frame
	await get_tree().process_frame
	Ironman.duel_held = true
	# Our own main phase, our priority, the computer's clock out of it.
	var g := screen.game
	g.active_player = 0
	g._enter_step(Mtg.STEP_ORDER.find(Mtg.Step.MAIN1))
	g.priority_player = 0
	screen._ai_pending = true
	screen.mode = DuelScreen.Mode.NORMAL
	screen._refresh()
	await get_tree().process_frame
	get_viewport().gui_release_focus()


func after_each() -> void:
	Ironman.duel_held = false
	get_viewport().gui_release_focus()
	await get_tree().process_frame


func _key(keycode: Key, shift := false) -> void:
	for pressed in [true, false]:
		var key := InputEventKey.new()
		key.keycode = keycode
		key.physical_keycode = keycode
		key.shift_pressed = shift
		key.pressed = pressed
		get_viewport().push_input(key)
	await get_tree().process_frame
	await get_tree().process_frame


func _focus() -> Control:
	return get_viewport().gui_get_focus_owner()


## Walk [param keys] from where the focus is; every stop must be inside
## [param window]. Returns the labels walked through.
func _walk_inside(window: Control, keys: Array, what: String) -> Array[String]:
	var walked: Array[String] = []
	for key in keys:
		await _key(int(key) as Key)
		var owner := _focus()
		walked.append((owner as Button).text if owner is Button else str(owner))
		assert_true(owner != null and window.is_ancestor_of(owner),
			"%s: %s stays inside the window (at %s)" % [what, OS.get_keycode_string(int(key) as Key), walked.back()])
	return walked


func test_the_pause_window_keeps_the_arrows_and_tab() -> void:
	screen._open_pause()
	await get_tree().process_frame
	var menu: Control = screen._pause_menu
	assert_eq((_focus() as Button).text, "Return to game", "control: the harmless entry first")
	# Three entries since the owner's rulings of 2026-12-08: Return to game
	# alone on top, Concede duel and the leave under it, no Exit game.
	var down := await _walk_inside(menu, [KEY_DOWN, KEY_DOWN, KEY_DOWN, KEY_DOWN, KEY_DOWN], "Down")
	assert_eq(down, ["Concede duel", "Return to game", "Concede duel", "Return to game",
		"Concede duel"] as Array[String], "down the left of the board and round")
	await _walk_inside(menu, [KEY_UP, KEY_UP, KEY_UP, KEY_UP, KEY_RIGHT, KEY_RIGHT, KEY_LEFT,
		KEY_LEFT, KEY_LEFT], "Up/Left/Right")
	var tabs := await _walk_inside(menu, [KEY_TAB, KEY_TAB, KEY_TAB, KEY_TAB, KEY_TAB, KEY_TAB, KEY_TAB], "Tab")
	assert_eq(tabs.size(), 7)
	var reached := {}
	for label in tabs:
		reached[label] = true
	assert_eq(reached.size(), 3, "Tab goes round all three entries")
	assert_false(reached.has("Exit game"), "and none of them quits the game")
	screen._close_pause()


func test_the_quit_question_keeps_the_arrows_and_tab() -> void:
	screen._on_pause_chosen(DuelPause.Action.QUIT)
	await get_tree().process_frame
	assert_true(screen.leave_question_open(), "control: it asks")
	var dialog: Control = screen._leave_dialog
	assert_eq((_focus() as Button).text, "Cancel", "control: Cancel first")
	var walked := await _walk_inside(dialog, [KEY_LEFT, KEY_LEFT, KEY_RIGHT, KEY_RIGHT, KEY_DOWN,
		KEY_DOWN, KEY_UP, KEY_UP, KEY_TAB, KEY_TAB, KEY_TAB], "the question")
	assert_true("Yes, I'm sure" in walked and "Cancel" in walked, "between its two answers")
	screen._cancel_leave()


func test_the_concede_question_keeps_the_arrows_too() -> void:
	screen._on_pause_chosen(DuelPause.Action.CONCEDE)
	await get_tree().process_frame
	var dialog: Control = screen._concede_dialog
	assert_not_null(dialog, "control: Concede asks")
	if dialog == null:
		return
	assert_eq((_focus() as Button).text, "Cancel")
	await _walk_inside(dialog, [KEY_LEFT, KEY_LEFT, KEY_UP, KEY_DOWN, KEY_TAB, KEY_TAB], "Concede")
	screen._cancel_concede()


func test_done_under_the_question_does_not_pass_priority() -> void:
	var g := screen.game
	screen._on_pause_chosen(DuelPause.Action.QUIT)
	await get_tree().process_frame
	assert_true(screen.leave_question_open())
	assert_eq(g.priority_player, 0, "control: ours")
	screen._on_done()
	assert_eq(g.priority_player, 0, "the bar's Done does nothing under the question")
	screen._pass_button.grab_focus()
	await _key(KEY_ENTER)
	assert_eq(g.priority_player, 0, "nor Return on it")
	screen._order_next_phase()
	assert_eq(screen._advance_mode, DuelScreen.Advance.NONE, "nor a phase icon's order")
	var land := CardInstance.new(CardRegistry.get_card("Forest"), g._next_instance_id, 0)
	g._next_instance_id += 1
	g._instances[land.id] = land
	land.zone = Mtg.Zone.HAND
	g.players[0].hand.append(land)
	screen._on_card_clicked(land)
	assert_eq(land.zone, Mtg.Zone.HAND, "nor a card's click")
	assert_true(screen.leave_question_open(), "the question is still asked")
	screen._cancel_leave()
	screen._on_done()
	assert_eq(g.priority_player, 1, "control: with the question answered, Done passes")


func test_done_under_the_concede_question_does_not_pass_either() -> void:
	var g := screen.game
	screen._on_pause_chosen(DuelPause.Action.CONCEDE)
	assert_not_null(screen._concede_dialog, "control")
	screen._on_done()
	assert_eq(g.priority_player, 0, "the duel stands still while it asks")
	screen._cancel_concede()
	await get_tree().process_frame
	screen._on_done()
	assert_eq(g.priority_player, 1, "control")
