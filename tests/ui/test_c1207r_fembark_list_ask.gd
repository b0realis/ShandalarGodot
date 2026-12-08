extends GutTest
## THE LIST'S QUESTION HOLDS THE MOUSE TOO (the robustness campaign of
## 2026-12-07, RS-5). None, Allow all and a Use that would take the player's
## list away ask "Your list … ?" first; the keys stayed on the question, but
## the window under it still took clicks: Bar cards... opened under it showed
## the cards still ticked after Yes emptied the list, and a second Use was
## dropped without a word while Yes took the first code. A veil that is not
## seen now lies under the question; and the cards' page follows a list
## changed from outside it.


func before_each() -> void:
	CardRegistry.ensure_loaded()
	AdventureSetup.forget()


func after_each() -> void:
	AdventureSetup.forget()


func _window() -> Array:
	var screen: EmbarkScreen = load("res://game/adventure/embark_screen.tscn").instantiate()
	add_child_autofree(screen)
	await get_tree().process_frame
	await get_tree().process_frame
	screen.open_handicaps()
	await get_tree().process_frame
	return [screen, screen._handicaps]


func _click(at: Vector2) -> void:
	for pressed in [true, false]:
		var press := InputEventMouseButton.new()
		press.button_index = MOUSE_BUTTON_LEFT
		press.pressed = pressed
		press.position = at
		press.global_position = at
		get_viewport().push_input(press, true)


func _ticked(window: HandicapWindow) -> Array[String]:
	var out: Array[String] = []
	for item in window._tree.get_root().get_children():
		if item.is_checked(0):
			out.append(item.get_text(0))
	return out


func test_the_question_holds_the_mouse_with_a_veil_not_seen() -> void:
	var made: Array = await _window()
	var screen: EmbarkScreen = made[0]
	var window: HandicapWindow = made[1]
	for card_name in ["Serra Angel", "Shivan Dragon", "Llanowar Elves"]:
		window.bar(card_name)
	var bar_button := window.find_child("Excluded", true, false) as Button
	var use := window.find_child("UseCode", true, false) as Button
	(window.find_child("NoHandicaps", true, false) as Button).pressed.emit()
	await get_tree().process_frame
	var ask := window.find_child("WipeAsk", true, false) as Control
	assert_not_null(ask, "asked")
	var veil := window.find_child("WipeVeil", true, false) as Control
	assert_not_null(veil, "a veil under the question")
	if ask == null or veil == null:
		return
	assert_eq(veil.mouse_filter, Control.MOUSE_FILTER_STOP)
	assert_eq(veil.get_class(), "Control", "nothing drawn: the look unchanged")
	assert_eq(veil.get_parent(), window)
	assert_lt(veil.get_index(), ask.get_index(), "under the question")
	assert_gt(veil.get_index(), window.find_child("HandicapWindow", true, false).get_index(), "over the handicaps")
	assert_true(veil.get_global_rect().encloses(bar_button.get_global_rect()), "Bar cards under it")
	assert_true(veil.get_global_rect().encloses(use.get_global_rect()), "Use under it")
	# A click on Bar cards... under the question does nothing.
	_click(bar_button.get_global_rect().get_center())
	await get_tree().process_frame
	assert_false(window.picking(), "the cards' page not opened under the question")
	assert_true(window._asking_up(), "the question still up")
	# No: the question and its veil go, the window takes clicks again.
	(window.find_child("WipeNo", true, false) as Button).pressed.emit()
	await get_tree().process_frame
	assert_null(window.find_child("WipeVeil", true, false), "the veil gone with the question")
	assert_eq(Handicaps.excluded(screen.setup.handicaps).size(), 3, "No keeps the list")
	_click(bar_button.get_global_rect().get_center())
	await get_tree().process_frame
	assert_true(window.picking(), "a click opens the cards' page again")


func test_yes_takes_the_veil_away_and_escape_does_too() -> void:
	var made: Array = await _window()
	var screen: EmbarkScreen = made[0]
	var window: HandicapWindow = made[1]
	window.bar("Serra Angel")
	(window.find_child("NoHandicaps", true, false) as Button).pressed.emit()
	await get_tree().process_frame
	(window.find_child("WipeYes", true, false) as Button).pressed.emit()
	await get_tree().process_frame
	assert_null(window.find_child("WipeVeil", true, false), "Yes: the veil gone")
	assert_eq(screen.setup.handicaps, {}, "None taken")
	window.bar("Serra Angel")
	(window.find_child("NoHandicaps", true, false) as Button).pressed.emit()
	await get_tree().process_frame
	assert_not_null(window.find_child("WipeVeil", true, false))
	screen.close_handicaps()
	await get_tree().process_frame
	assert_null(window.find_child("WipeVeil", true, false), "Escape (Done): the veil gone with the question")
	assert_true(window.shown(), "the window still up, as before")


func test_the_cards_page_follows_a_list_changed_from_outside_it() -> void:
	var made: Array = await _window()
	var screen: EmbarkScreen = made[0]
	var window: HandicapWindow = made[1]
	for card_name in ["Serra Angel", "Shivan Dragon", "Llanowar Elves"]:
		window.bar(card_name)
	window.open_cards()
	await get_tree().process_frame
	assert_eq(_ticked(window).size(), 3)
	window.clear()
	assert_eq(_ticked(window), [] as Array[String], "None: no card ticked")
	assert_eq(window._count.text, "0 cards barred by you")
	var theirs := ChallengeCode.encode("Hills", "red", 1, false, {Handicaps.EXCLUDED: ["Juggernaut"]})
	assert_true(window.use_code(theirs))
	assert_eq(_ticked(window), ["Juggernaut"] as Array[String], "a code's list: ticked")
	assert_eq(window._count.text, "1 card barred by you")
	assert_eq(screen.setup.seed_text, "Hills")
