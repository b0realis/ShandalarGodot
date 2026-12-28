extends GameTest
## GITHUB ISSUE #33 — THE QUESTION'S WINDOW NAMES AND SHOWS ITS CARD, and
## the card opens full size. Island Sanctuary asks in the draw step; its
## window said `Draw step` and showed no card, with every other card out of
## reach under it.


func after_each() -> void:
	g = null


func _screen() -> DuelScreen:
	var config := DuelConfig.hotseat_default()
	config.pilots = [null, AiProfile.wizard()]
	config.pace = 0.0
	var screen: DuelScreen = load("res://game/duel/duel_screen.tscn").instantiate()
	screen.config = config
	add_child_autofree(screen)
	return screen


## The screen's own duel held on [param card_name]'s question in seat 0's
## draw step.
func _held(screen: DuelScreen, card_name: String) -> PlayerChoice:
	screen.stops.clear_all()
	var game: MtgGame = screen.game
	game._probing = true
	for p in game.players:
		p.hand.clear()
	g = game
	put_battlefield(0, card_name)
	game.active_player = 0
	game.turn_number = 3
	game._probing = false
	game._enter_step(Mtg.STEP_ORDER.find(Mtg.Step.DRAW))
	assert_not_null(game.awaiting_choice, "held in the draw step")
	return game.awaiting_choice


func _words(root: Node) -> String:
	var out := PackedStringArray()
	for label in root.find_children("*", "Label", true, false):
		out.append((label as Label).text)
	return "\n".join(out)


func _click() -> InputEventMouseButton:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = true
	return event


func test_the_window_names_and_shows_the_card_that_asks() -> void:
	for card_name in ["Island Sanctuary", "Fasting"]:
		var screen := _screen()
		await get_tree().process_frame
		var choice := _held(screen, card_name)
		if choice == null: return
		screen._close_choice_overlay()
		screen._build_choice_overlay(choice)
		var words := _words(screen._choice_overlay)
		assert_string_contains(words, card_name)
		assert_string_contains(words, "Skip ")
		assert_false(words.contains("Draw step"), "the step's name is not the card's")
		var face: CardPreview = screen._choice_overlay.get_meta(DuelScreen.CHOICE_FACE_META)
		assert_true(face.visible)
		assert_eq(face._shown.data.card_name, card_name)
		assert_eq(screen._phase_status_message(), "Process %s" % card_name)
		await get_tree().process_frame


func test_a_click_on_the_card_reads_it_full_size_and_comes_back() -> void:
	var screen := _screen()
	await get_tree().process_frame
	var choice := _held(screen, "Island Sanctuary")
	if choice == null: return
	screen._close_choice_overlay()
	screen._build_choice_overlay(choice)
	var face: CardPreview = screen._choice_overlay.get_meta(DuelScreen.CHOICE_FACE_META)
	assert_eq(face.mouse_filter, Control.MOUSE_FILTER_STOP, "the pointer and a tap reach it")
	var was: Variant = Settings.get_value("fullscreen_cards", true)
	Settings.set_value("fullscreen_cards", false)
	face.gui_input.emit(_click())
	assert_false(screen._fullscreen_card.is_open(), "Options turns the click off here too")
	Settings.set_value("fullscreen_cards", true)
	face.gui_input.emit(_click())
	assert_true(screen._fullscreen_card.is_open())
	assert_eq(screen._fullscreen_card._card._shown.data.card_name, "Island Sanctuary")
	screen._card_preview.show_back()
	assert_true(screen._fullscreen_card.is_open(), "the showcase behind it is not its card")
	screen._fullscreen_card.dismiss()
	assert_eq(screen.game.awaiting_choice, choice, "nothing was answered")
	assert_not_null(screen._choice_overlay, "and the question is still up")
	Settings.set_value("fullscreen_cards", was)
	await get_tree().process_frame
	await get_tree().process_frame


func test_the_read_key_reads_the_questions_card() -> void:
	var screen := _screen()
	await get_tree().process_frame
	var choice := _held(screen, "Island Sanctuary")
	if choice == null: return
	screen._close_choice_overlay()
	screen._build_choice_overlay(choice)
	var key := InputEventKey.new()
	key.keycode = KEY_R
	key.pressed = true
	screen._on_control(key)
	assert_true(screen._fullscreen_card.is_open(), "R, as over the table")
	assert_not_null(screen.game.awaiting_choice)
	assert_false(screen._read_choice_card(), "already open")
	screen._fullscreen_card.dismiss()
	screen._close_choice_overlay()
	assert_false(screen._read_choice_card(), "no question, nothing to read")
	await get_tree().process_frame
	await get_tree().process_frame
