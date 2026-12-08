extends GutTest
## THE PAUSE WINDOW AT A LAN TABLE: THREE ENTRIES (the owner, 2026-12-08;
## [SgDuelView], [DuelPause]).
##
## A LAN table's `Exit duel`, `Return to main menu` and `Exit game` all
## opened the same "Leave SGManalink?" window, whose Confirm close leaves the
## lobby for the title. Now the table shows `Return to game`, `Concede
## duel` and ONE leave — `Quit to main menu`, that window and its Confirm
## close, as before (a tournament duel's own window, as before). No `Exit
## game`: *"3 is enough"*. The quit door it opened stays for a caller that
## sends `QUIT`: the same question, whose yes is `Exit game` and ends the
## game. No socket: the referee's views are handed to the table as the LAN
## tests do.

const THREE: Array[String] = ["Return to game", "Concede duel", "Quit to main menu"]

var _had := false
var _saved: Variant = null
var _policy := true


class LanView:
	extends SgDuelView
	var exits := 0
	var ends := 0
	var sent: Array = []

	func shuffle_fan_wanted() -> bool:
		return false

	func _play_sfx(_key: String) -> void:
		pass

	func _stop_sfx(_key: String) -> void:
		pass

	## The end of the process, counted rather than done.
	func _end_process() -> void:
		ends += 1


func before_each() -> void:
	_had = Settings.has_value(DuelOptions.SHUFFLE_ANIMATION_KEY)
	_saved = Settings.get_value(DuelOptions.SHUFFLE_ANIMATION_KEY, null)
	_policy = get_tree().auto_accept_quit


func after_each() -> void:
	if _had:
		Settings.set_value(DuelOptions.SHUFFLE_ANIMATION_KEY, _saved, false)
	else:
		Settings.clear_value(DuelOptions.SHUFFLE_ANIMATION_KEY)
	await _frames(2)
	get_tree().auto_accept_quit = _policy


func _frames(count := 2) -> void:
	for i in count:
		await get_tree().process_frame


func _room(referee: SgPracticeMatch, revision: int, tournament := false) -> Dictionary:
	var room := {"id": "r1", "name": "Table", "seat": 0, "names": ["Azure Fox", "Amber Owl"],
		"revision": revision, "ready": [true, true], "connected": [true, true], "game": referee.view(0),
		"deck_names": referee.deck_names.duplicate(), "deck": {}}
	if tournament:
		room["tournament"] = {"id": "a".repeat(64), "name": "Spring Cup", "round": 1, "pair": 1, "game": 1,
			"wins": [0, 0], "target": 2, "hold": ""}
	return room


## A LAN table on [param referee]'s match, past its splash.
func _lan(referee: SgPracticeMatch, tournament := false) -> LanView:
	var viewport := SubViewport.new()
	viewport.size = Vector2i(1280, 720)
	viewport.gui_disable_input = false
	add_child_autofree(viewport)
	var view := LanView.new()
	view.stops.from_masks(PackedInt32Array([255, 255, 255, 255]))
	view.exit_requested.connect(func() -> void: view.exits += 1)
	view.action_requested.connect(func(action: Dictionary) -> void: view.sent.append(String(action.get("op", ""))))
	viewport.add_child(view)
	view.present(_room(referee, 1, tournament), true, false)
	await _frames(2)
	if is_instance_valid(view._intro_overlay):
		view._intro_overlay.go_pressed.emit()
		await _frames(3)
	return view


func _key(view: Control, keycode: Key, shift := false) -> void:
	for pressed in [true, false]:
		var key := InputEventKey.new()
		key.keycode = keycode
		key.physical_keycode = keycode
		key.shift_pressed = shift
		key.pressed = pressed
		view.get_viewport().push_input(key)
	await _frames(2)
	await get_tree().create_timer(DuelScreen.DOUBLED_MS / 1000.0 + 0.02).timeout


func _focused(view: Control) -> String:
	var owner := view.get_viewport().gui_get_focus_owner()
	return (owner as Button).text if owner is Button else str(owner)


func _window_title(view: LanView) -> String:
	if not is_instance_valid(view._network_dialog) or view._network_dialog.is_queued_for_deletion():
		return ""
	for label in view._network_dialog.find_children("*", "Label", true, false):
		return (label as Label).text
	return "?"


func _foot(view: LanView) -> Array[String]:
	var out: Array[String] = []
	if is_instance_valid(view._network_dialog):
		for button in view._network_dialog.foot_buttons():
			out.append((button as Button).text)
	return out


func _open(view: LanView) -> Array[Button]:
	view._open_pause()
	await _frames(1)
	var out: Array[Button] = []
	if view.is_paused():
		for child in view._pause_menu._board.get_children():
			if child is Button:
				out.append(child as Button)
	return out


func _texts(buttons: Array[Button]) -> Array[String]:
	var out: Array[String] = []
	for button in buttons:
		out.append(button.text)
	return out


func _press(buttons: Array[Button], label: String) -> void:
	for button in buttons:
		if button.text == label:
			button.pressed.emit()
			return
	fail_test("no '%s' button" % label)


# ================================================================ tests ==

func test_a_lan_table_shows_three_and_its_leave_is_the_main_menu() -> void:
	var view := await _lan(SgPracticeMatch.new(42))
	assert_eq(view.pause_leave, DuelPause.Action.MAIN_MENU, "a LAN table is left for the title")
	var buttons := await _open(view)
	assert_eq(buttons.size(), 3, "three buttons")
	assert_eq(_texts(buttons), THREE, "the three, in place order")
	assert_false(_texts(buttons).has("Exit game"), "no Exit game (2026-12-08)")
	for i in buttons.size():
		assert_true(buttons[i].get_combined_minimum_size().x <= DuelPause.BUTTON_RECTS[i].size.x,
			"'%s' fits its place" % buttons[i].text)
	# The focus walk: Return to game first, round the board, never off it.
	var menu: Control = view._pause_menu
	assert_eq(_focused(view), "Return to game")
	for step in [[KEY_DOWN, "Concede duel"], [KEY_RIGHT, "Quit to main menu"],
			[KEY_DOWN, "Return to game"], [KEY_UP, "Concede duel"], [KEY_UP, "Return to game"],
			[KEY_DOWN, "Concede duel"], [KEY_LEFT, "Quit to main menu"], [KEY_UP, "Return to game"],
			[KEY_TAB, "Concede duel"], [KEY_TAB, "Quit to main menu"], [KEY_TAB, "Return to game"]]:
		await _key(view, step[0])
		assert_true(menu.is_ancestor_of(view.get_viewport().gui_get_focus_owner()), "the keys stay in the window")
		assert_eq(_focused(view), step[1], "%s" % OS.get_keycode_string(step[0]))
	# Quit to main menu: the window it always opened, and its Confirm close.
	_press(buttons, "Quit to main menu")
	await _frames(1)
	assert_false(view.is_paused())
	assert_eq(_window_title(view), "Leave SGManalink?", "it asks first, as before")
	assert_eq(_foot(view), ["Close", "Confirm close"] as Array[String])
	assert_eq(_focused(view), "Close", "the harmless Close holds the keys")
	(view._network_dialog.foot_buttons()[-1] as Button).pressed.emit()
	assert_eq(view.exits, 1, "Confirm close leaves the lobby for the title")
	assert_eq(view.ends, 0, "and does not end the game")


func test_a_lan_tables_quit_door_asks_then_ends_the_game() -> void:
	var view := await _lan(SgPracticeMatch.new(43))
	var buttons := await _open(view)
	assert_false(_texts(buttons).has("Exit game"), "control: no button quits")
	# No button sends QUIT since 2026-12-08: the action straight to the table.
	view._on_pause_chosen(DuelPause.Action.QUIT)
	await _frames(1)
	assert_false(view.is_paused(), "the window closes to ask")
	assert_eq(_window_title(view), "Leave SGManalink?", "the same question as before")
	assert_eq(_foot(view), ["Close", "Exit game"] as Array[String], "its yes says what it does")
	assert_eq(_focused(view), "Close")
	await _key(view, KEY_ESCAPE)
	assert_eq(_window_title(view), "", "Esc closes it")
	assert_eq([view.exits, view.ends], [0, 0], "nothing left")
	buttons = await _open(view)
	view._on_pause_chosen(DuelPause.Action.QUIT)
	await _frames(1)
	(view._network_dialog.foot_buttons()[-1] as Button).pressed.emit()
	assert_eq(view.ends, 1, "its yes ends the game (counted)")
	assert_eq(view.exits, 0, "not the same as Quit to main menu")


func test_a_tournament_tables_leave_keeps_the_tournaments_window() -> void:
	var view := await _lan(SgPracticeMatch.new(44), true)
	var buttons := await _open(view)
	assert_eq(_texts(buttons), THREE)
	_press(buttons, "Quit to main menu")
	await _frames(1)
	assert_eq(_window_title(view), "Tournament duel", "the tournament's own word, as before")
	assert_true(_foot(view).has("Tournament"))
	await _key(view, KEY_ESCAPE)
	buttons = await _open(view)
	# No button sends QUIT since 2026-12-08: the action straight to the table.
	view._on_pause_chosen(DuelPause.Action.QUIT)
	await _frames(1)
	assert_eq(_window_title(view), "Leave SGManalink?", "the quit door asks before the game ends")
	assert_eq(_foot(view), ["Close", "Exit game"] as Array[String])
	assert_eq(view.sent, [], "nothing sent on the way")
