extends GutTest
## THE OPENING'S TWO WINDOWS KEEP THE KEYS, AND ESC PEELS THE TOP WINDOW
## (robustness campaign 2026-12-07, fixer fduel: RD-3, RD-5).
##
##  * RD-3 — the arrows and Tab walked the keys off the splash (`Go!` and its
##    left button) and off the opening window's answer row onto the table
##    under them — the life total, the Situation Bar's Done — where the table
##    refuses every press: the splash then waited out its clock (or for good,
##    after a question had stopped it) and the opening window, which has no
##    clock, waited. Now both rows are fenced as the questions are: the keys
##    go round the row's own buttons and nowhere else.
##  * RD-5 — with two windows up at once Esc (the pad's B) peeled the one
##    underneath: the End of Duel window's OK under the held duel's question,
##    and the Concede question under the window's close (whose question then
##    gave the keys back to a Cancel already gone). Now the top window goes
##    first, and the keys go back to the one beneath.
##
## Nothing here quits: the screen's quit and its end of the process are
## counted instead.

const LEAVE_WORDS := "Concede the duel to the Test Beast? It counts as a loss: your ante is lost."

var _policy := true


class KeysScreen:
	extends DuelScreen
	var quits := 0
	var ends := 0

	func shuffle_fan_wanted() -> bool:
		return false

	func _play_sfx(_key: String) -> void:
		pass

	func _quit_game() -> void:
		_let_window_close()
		quits += 1

	func _end_process() -> void:
		ends += 1


func before_each() -> void:
	_policy = get_tree().auto_accept_quit
	get_tree().auto_accept_quit = true


func after_each() -> void:
	Ironman.duel_held = false
	get_viewport().gui_release_focus()
	await get_tree().process_frame
	get_tree().auto_accept_quit = _policy


## An Ironman duel against the computer, held as the adventure holds it.
func _screen() -> KeysScreen:
	var config := DuelConfig.hotseat_default()
	config.pilots = [null, AiProfile.wizard()]
	config.pace = 1000.0
	config.rng_seed = 93100
	var screen := KeysScreen.new()
	screen.config = config
	screen.leave_title = WorldDuels.LEAVE_TITLE
	screen.leave_question = LEAVE_WORDS
	screen.menu_question = WorldDuels.MENU_IRONMAN
	screen.quit_question = WorldDuels.quit_words(WorldDuels.MENU_IRONMAN)
	screen.leave_label = WorldDuels.LEAVE_LABEL
	Ironman.duel_held = true
	screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child_autofree(screen)
	await _frames(2)
	return screen


func _frames(count := 2) -> void:
	for i in count:
		await get_tree().process_frame


## A key as the player presses it: down and up, through the window.
func _key(keycode: Key, shift := false) -> void:
	for pressed in [true, false]:
		var key := InputEventKey.new()
		key.keycode = keycode
		key.physical_keycode = keycode
		key.shift_pressed = shift
		key.pressed = pressed
		get_viewport().push_input(key)
	await _frames(2)
	# Never one doubled press with the next (DuelScreen.DOUBLED_MS).
	await get_tree().create_timer(DuelScreen.DOUBLED_MS / 1000.0 + 0.02).timeout


func _pad(button: JoyButton) -> void:
	for pressed in [true, false]:
		var event := InputEventJoypadButton.new()
		event.button_index = button
		event.pressed = pressed
		get_viewport().push_input(event)
	await _frames(2)
	await get_tree().create_timer(DuelScreen.DOUBLED_MS / 1000.0 + 0.02).timeout


func _focus() -> Control:
	return get_viewport().gui_get_focus_owner()


func _focus_text() -> String:
	var owner := _focus()
	if owner is Button and (owner as Button).text != "":
		return (owner as Button).text
	return "<none>" if owner == null else "%s<%s>" % [owner.name, owner.get_class()]


func _opening_window(screen: DuelScreen) -> OpeningWindow:
	for found in screen.find_children("*", "OpeningWindow", true, false):
		if not found.is_queued_for_deletion():
			return found
	return null


func _splash_button(screen: DuelScreen, label: String) -> Button:
	for found in screen._intro_overlay.find_children("*", "Button", true, false):
		if (found as Button).text == label:
			return found
	return null


const WALK := [["Up", KEY_UP, false], ["Down", KEY_DOWN, false], ["Left", KEY_LEFT, false],
	["Right", KEY_RIGHT, false], ["Tab", KEY_TAB, false], ["Shift+Tab", KEY_TAB, true]]


# ========================================== RD-3: the splash keeps the keys ==

func test_the_keys_stay_on_the_splash() -> void:
	var screen := await _screen()
	screen._toss_active = true
	var state := {"gone": false}
	var runner := func() -> void:
		await screen._run_intro()
		state["gone"] = true
	runner.call()
	await _frames(2)
	var go := _splash_button(screen, "Go!")
	assert_not_null(go, "control: the splash's Go!")
	if go == null:
		return
	for step in WALK:
		go.grab_focus()
		await _key(step[1], step[2])
		var owner := _focus()
		assert_true(owner != null and screen._intro_overlay.is_ancestor_of(owner),
			"Go! + %s stays on the splash (at %s)" % [step[0], _focus_text()])
	# Every walk lands on one of its two buttons, and the row goes round.
	go.grab_focus()
	await _key(KEY_RIGHT)
	assert_eq(_focus_text(), WorldDuels.LEAVE_LABEL, "Right from Go! goes round to the left button")
	await _key(KEY_RIGHT)
	assert_eq(_focus_text(), "Go!", "and back")
	await _key(KEY_DOWN)
	await _key(KEY_ENTER)
	assert_true(state["gone"], "Return still presses Go!")
	screen._toss_active = false


# ================================== RD-3: the opening window keeps the keys ==

func test_the_keys_stay_in_the_opening_window_s_row() -> void:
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
	assert_eq(_focus_text(), "Play first", "control: Play first holds the keys")
	for step in WALK:
		window._buttons[-1].grab_focus()
		await _key(step[1], step[2])
		assert_true(window._buttons.has(_focus()) or _focus() == window.deck_button(),
			"Play first + %s stays on the answers (at %s)" % [step[0], _focus_text()])
	window._buttons[-1].grab_focus()
	await _key(KEY_LEFT)
	assert_eq(_focus_text(), "Draw first", "Left walks the row")
	await _key(KEY_LEFT)
	assert_eq(_focus_text(), "Your deck", "to the deck's button, no answer (issue #59)")
	await _key(KEY_LEFT)
	assert_eq(_focus_text(), "Play first", "and round")
	await _key(KEY_DOWN)
	await _key(KEY_ENTER)
	assert_eq(answers, [OpeningWindow.Answer.PLAY_FIRST], "Return answers the window")
	screen._toss_active = false


## The row rebuilt for the next question (the mulligan's) is fenced too, and a
## row a network update keeps is left as it is.
func test_a_new_row_is_fenced_and_a_kept_row_keeps_its_keys() -> void:
	var window := OpeningWindow.new()
	add_child_autofree(window)
	await _frames(1)
	window.set_answers([{"answer": 0, "label": "Play first"}, {"answer": 1, "label": "Draw first"}])
	window.set_answers([{"answer": 0, "label": "Take mulligan", "disabled": true},
		{"answer": 1, "label": "Start the duel"}])
	assert_eq(window.button_labels(), PackedStringArray(["Take mulligan", "Start the duel"]))
	window._buttons[1].grab_focus()
	for step in WALK:
		window._buttons[1].grab_focus()
		await _key(step[1], step[2])
		assert_true(window._buttons.has(_focus()),
			"Start the duel + %s stays on the row (at %s)" % [step[0], _focus_text()])
	window._buttons[1].grab_focus()
	window.set_answers([{"answer": 0, "label": "Take mulligan"}, {"answer": 1, "label": "Start the duel"}])
	assert_eq(_focus(), window._buttons[1], "an update of the same row keeps the keys where they are")
	assert_false(window._buttons[0].disabled, "and only changes what may be pressed")
	assert_true(window.focus_answer(0), "the answer asked for takes the keys")
	assert_eq(_focus(), window._buttons[0])
	window._buttons[0].disabled = true
	assert_true(window.focus_answer(0), "a disabled one gives way to the last one up")
	assert_eq(_focus(), window._buttons[1])


# ========================= RD-5: Esc over the verdict's question is its Cancel ==

func test_esc_and_b_over_the_verdict_s_question_cancel_the_question() -> void:
	var screen := await _screen()
	screen._toss_active = false
	screen._refresh()
	screen.game.concede(1)
	await _frames(1)
	screen._show_result_window("You won!")
	await _frames(2)
	assert_true(screen.result_window_up(), "control: the End of Duel window")
	assert_eq(_focus_text(), "OK", "control: its OK holds the keys")
	for way in ["Esc", "B"]:
		screen._open_pause()
		screen._on_pause_chosen(DuelPause.Action.MAIN_MENU)
		await _frames(1)
		assert_true(screen.leave_question_open(), "control: the held duel's question over the verdict")
		assert_eq(_focus_text(), "Cancel", "control: its Cancel holds the keys")
		if way == "Esc":
			await _key(KEY_ESCAPE)
		else:
			await _pad(JOY_BUTTON_B)
		assert_false(screen.leave_question_open(), "%s is the question's Cancel" % way)
		assert_true(screen.result_window_up(), "%s leaves the verdict up" % way)
		assert_eq(_focus_text(), "OK", "and the keys go back to its OK")
	# Under the question with the keys elsewhere, Space and Return do not
	# answer the verdict beneath either: the question's buttons answer it.
	screen._open_pause()
	screen._on_pause_chosen(DuelPause.Action.MAIN_MENU)
	await _frames(1)
	get_viewport().gui_release_focus()
	await _key(KEY_SPACE)
	await _key(KEY_ENTER)
	assert_true(screen.result_window_up(), "Space and Return leave the verdict to the question")
	assert_true(screen.leave_question_open())
	screen._cancel_leave()
	await _frames(1)
	# With nothing over it, Esc is the verdict's OK, as before.
	await _key(KEY_ESCAPE)
	assert_false(screen.result_window_up(), "Esc alone answers the verdict")
	assert_eq(screen.quits, 0)


# ========================== RD-5: the close's question over the Concede one ==

func _dialog_titles(screen: DuelScreen) -> PackedStringArray:
	var out: PackedStringArray = []
	for child in screen.get_children():
		if child is OriginalDialog and not child.is_queued_for_deletion():
			var labels := child.find_children("*", "Label", true, false)
			out.append((labels[0] as Label).text if not labels.is_empty() else "?")
	return out


func test_esc_peels_the_close_s_question_before_the_concede_question() -> void:
	var screen := await _screen()
	screen._toss_active = false
	screen._refresh()
	assert_false(get_tree().auto_accept_quit, "control: the Ironman duel holds the window's close")
	screen._ask_to_concede()
	await _frames(1)
	assert_not_null(screen._concede_dialog, "control: the Concede question")
	var concede_cancel := _focus()
	assert_eq(_focus_text(), "Cancel", "control: its Cancel")
	screen.notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	await _frames(1)
	assert_true(screen.leave_question_open(), "control: the close asks over it")
	assert_eq(screen._leave_dialog.z_index, DuelScreen.LEAVE_Z, "control: drawn over the Concede question")
	await _key(KEY_ESCAPE)
	assert_false(screen.leave_question_open(), "Esc closes the question on top")
	assert_not_null(screen._concede_dialog, "the Concede question beneath stays")
	assert_eq(_focus(), concede_cancel, "and its Cancel has the keys back")
	await _key(KEY_ENTER)
	assert_null(screen._concede_dialog, "Return there is its Cancel")
	assert_false(screen.game.game_over, "nothing conceded")
	# And by Esc, the same two layers one at a time.
	screen._ask_to_concede()
	screen.notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	await _frames(1)
	await _key(KEY_ESCAPE)
	assert_false(screen.leave_question_open())
	await _key(KEY_ESCAPE)
	assert_null(screen._concede_dialog, "the second Esc closes the Concede question")
	assert_eq(_dialog_titles(screen).size(), 0, "no window left")
	assert_false(screen.is_paused(), "and no Pause window opened")
	assert_eq(screen.quits + screen.ends, 0, "nothing quit")
	assert_false(screen.game.game_over)
