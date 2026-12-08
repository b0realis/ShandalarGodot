extends GutTest
## THE GAME CLOSED ON THE EMBARK KEEPS THE HANDICAPS (the robustness campaign
## of 2026-12-07, RS-6 and RS-9). Leave and Escape kept the handicaps, the
## list with them, and the Ironman the player set (the smoothness campaign's
## F9); closing the game there — the window's X, Alt+F4, a handheld's Exit, a
## phone's Home — went past Leave and lost them. Now the close keeps them as
## Leave does. Leave's tooltip says what it keeps.


func before_each() -> void:
	CardRegistry.ensure_loaded()
	AdventureSetup.forget()


func after_each() -> void:
	AdventureSetup.forget()


func _embark() -> EmbarkScreen:
	var screen: EmbarkScreen = load("res://game/adventure/embark_screen.tscn").instantiate()
	add_child(screen)
	await get_tree().process_frame
	await get_tree().process_frame
	return screen


func _set_and_close(what: int) -> Dictionary:
	var screen := await _embark()
	screen.open_handicaps()
	var window := screen._handicaps
	for card_name in ["Serra Angel", "Shivan Dragon", "Llanowar Elves"]:
		window.bar(card_name)
	window.choose(Handicaps.PAUPER, true)
	screen.choose_ironman(true)
	screen.choose_color("red")
	var chosen := screen.setup.handicaps.duplicate(true)
	screen.propagate_notification(what)
	screen.free()
	await get_tree().process_frame
	return chosen


func test_the_window_closed_on_the_embark_keeps_the_handicaps_and_ironman() -> void:
	var chosen: Dictionary = await _set_and_close(NOTIFICATION_WM_CLOSE_REQUEST)
	var back := AdventureSetup.restore([])
	assert_eq(back.handicaps, chosen, "the handicaps and the list kept")
	assert_true(back.ironman, "Ironman kept")
	assert_eq(back.color, "white", "the other choices: remembered as the hero sets out, as before")
	var again := await _embark()
	assert_eq(again.setup.handicaps, chosen)
	assert_true(again.ironman_button.button_pressed, "and shown")
	again.free()


func test_the_app_paused_on_the_embark_keeps_them_too() -> void:
	var chosen: Dictionary = await _set_and_close(NOTIFICATION_APPLICATION_PAUSED)
	var back := AdventureSetup.restore([])
	assert_eq(back.handicaps, chosen)
	assert_true(back.ironman)


func test_a_level_s_own_ironman_is_not_kept_by_a_close() -> void:
	var screen := await _embark()
	screen.choose_difficulty(3)
	assert_true(screen.setup.ironman, "on by default at Wizard")
	screen.propagate_notification(NOTIFICATION_WM_CLOSE_REQUEST)
	screen.free()
	var back := AdventureSetup.restore([])
	assert_false(back.ironman, "a default that came with a level is not kept without the level, as Leave")
	assert_eq(back.difficulty, 0)


func test_leave_s_tooltip_says_what_it_keeps() -> void:
	var screen := await _embark()
	assert_eq(screen.leave_button.tooltip_text,
		"Back to the main menu. Your handicaps and Ironman are kept; your other choices are kept for next time only when you embark.")
	screen.free()
