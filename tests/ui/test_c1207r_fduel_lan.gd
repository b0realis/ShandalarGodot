extends GutTest
## A LAN TABLE'S OPENING ANSWERS THE KEYS (robustness campaign 2026-12-07,
## fixer fduel: RD-1, RD-2). No socket: the referee's views are handed to
## the table as the LAN tests do.
##
##  * RD-1 — the opening window of the seat that decides (`Play first` /
##    `Draw first`, then `Take mulligan` / `Start the duel`) held no focus:
##    Return, Space and the pad's A answered nothing, and a pad without the
##    pointer could not reach the row. Now the row takes the keys when it is
##    this seat's to answer — `Play first` and `Start the duel`, as the
##    local window — unless a window over it has them; that window's close
##    hands them on.
##  * RD-2 — on the splash, Esc over "Leave SGManalink?" opened a Pause
##    window hidden under it and left the keys on the splash's `Leave duel`,
##    so Return asked again; over the opening window Esc and B did nothing.
##    Now Esc closes the table's own window wherever it is up, the window's
##    harmless `Close` holds the keys (which stay among its buttons and go
##    back as it closes), and Esc over the opening window opens the Pause
##    window as at a local table.

var _had := false
var _saved: Variant = null


class LanView:
	extends SgDuelView
	var exits := 0
	var sent: Array = []

	func shuffle_fan_wanted() -> bool:
		return false

	func _play_sfx(_key: String) -> void:
		pass

	func _stop_sfx(_key: String) -> void:
		pass


func before_each() -> void:
	_had = Settings.has_value(DuelOptions.SHUFFLE_ANIMATION_KEY)
	_saved = Settings.get_value(DuelOptions.SHUFFLE_ANIMATION_KEY, null)


func after_each() -> void:
	if _had:
		Settings.set_value(DuelOptions.SHUFFLE_ANIMATION_KEY, _saved, false)
	else:
		Settings.clear_value(DuelOptions.SHUFFLE_ANIMATION_KEY)
	await _frames(2)


func _frames(count := 2) -> void:
	for i in count:
		await get_tree().process_frame


func _room(referee: SgPracticeMatch, revision: int, connected := [true, true]) -> Dictionary:
	return {"id": "r1", "name": "Table", "seat": 0, "names": ["Azure Fox", "Amber Owl"],
		"revision": revision, "ready": [true, true], "connected": connected, "game": referee.view(0),
		"deck_names": referee.deck_names.duplicate(), "deck": {}}


## A LAN table on [param referee]'s match, its splash up with `Continue`
## holding the keys.
func _lan(referee: SgPracticeMatch) -> LanView:
	var viewport := SubViewport.new()
	viewport.size = Vector2i(1280, 720)
	viewport.gui_disable_input = false
	add_child_autofree(viewport)
	var view := LanView.new()
	view.stops.from_masks(PackedInt32Array([255, 255, 255, 255]))
	view.exit_requested.connect(func() -> void: view.exits += 1)
	view.action_requested.connect(func(action: Dictionary) -> void: view.sent.append(String(action.get("op", ""))))
	viewport.add_child(view)
	view.present(_room(referee, 1), true, false)
	await _frames(2)
	return view


## Past the splash to the opening window (headless plays no coin).
func _continue(view: LanView) -> void:
	view._intro_overlay.go_pressed.emit()
	await _frames(3)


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


func _pad(view: Control, button: JoyButton) -> void:
	for pressed in [true, false]:
		var event := InputEventJoypadButton.new()
		event.button_index = button
		event.pressed = pressed
		view.get_viewport().push_input(event)
	await _frames(2)
	await get_tree().create_timer(DuelScreen.DOUBLED_MS / 1000.0 + 0.02).timeout


func _focus(view: Control) -> Control:
	return view.get_viewport().gui_get_focus_owner()


func _focus_text(view: Control) -> String:
	var owner := _focus(view)
	if owner is Button and (owner as Button).text != "":
		return (owner as Button).text
	return "<none>" if owner == null else String(owner.name)


func _window_title(view: LanView) -> String:
	if not is_instance_valid(view._network_dialog) or view._network_dialog.is_queued_for_deletion():
		return ""
	for label in view._network_dialog.find_children("*", "Label", true, false):
		return (label as Label).text
	return "?"


func _deciding(view: LanView) -> bool:
	return view.projection.local_seat(int(view.projection.view.actor)) == 0


## A match whose coin this seat won, so its opening window is its own to
## answer first; null when none of the seeds tried gives one.
func _deciding_table() -> LanView:
	for seed in range(40, 80):
		var referee := SgPracticeMatch.new(seed)
		if not referee.game.mulligan_open:
			continue
		var view := await _lan(referee)
		await _continue(view)
		if is_instance_valid(view._network_opening) and _deciding(view):
			view.set_meta("referee", referee)
			return view
		view.get_parent().queue_free()
		await _frames(2)
	return null


## A match whose coin the other seat won: this seat's row waits.
func _waiting_table() -> LanView:
	for seed in range(40, 80):
		var referee := SgPracticeMatch.new(seed)
		if not referee.game.mulligan_open:
			continue
		var view := await _lan(referee)
		await _continue(view)
		if is_instance_valid(view._network_opening) and not _deciding(view):
			view.set_meta("referee", referee)
			return view
		view.get_parent().queue_free()
		await _frames(2)
	return null


## The other seat answers until this seat's row is the one asked; the table
## is shown each new view. True when it got there.
func _hand_over_to_this_seat(view: LanView, revision: int) -> bool:
	var referee: SgPracticeMatch = view.get_meta("referee")
	for i in 4:
		if _deciding(view):
			return true
		var op := {"op": "keep"} if view.projection.presentation.order else {"op": "order", "play": true}
		assert_eq(referee.act(1, op), "", "control: the other seat answers %s" % str(op))
		view.present(_room(referee, revision + i), true, false)
		await _frames(2)
	return _deciding(view)


# ======================== RD-1: the deciding seat's row takes the keys ==

func test_the_deciding_seat_s_row_takes_the_keys() -> void:
	var view := await _deciding_table()
	assert_not_null(view, "control: a seed whose coin this seat won")
	if view == null:
		return
	assert_eq(view._network_opening.lead_text(), "You won the coin toss", "control")
	assert_eq(_focus_text(view), "Play first", "Play first holds the keys, as at a local table")
	await _key(view, KEY_DOWN)
	await _key(view, KEY_TAB)
	assert_true(view._network_opening._buttons.has(_focus(view)), "the keys stay on the row")
	view._network_opening._buttons[0].grab_focus()
	await _key(view, KEY_ENTER)
	assert_eq(view.sent, ["order"], "Return answers the window")


func test_the_pad_s_a_answers_the_deciding_seat_s_row() -> void:
	var view := await _deciding_table()
	if view == null:
		fail_test("no seed whose coin this seat won")
		return
	await _pad(view, JOY_BUTTON_A)
	assert_eq(view.sent, ["order"], "the pad's A answers the window")


func test_the_waiting_seat_gets_the_keys_when_its_turn_comes() -> void:
	var view := await _waiting_table()
	assert_not_null(view, "control: a seed whose coin the other seat won")
	if view == null:
		return
	for b in view._network_opening._buttons:
		assert_true((b as Button).disabled, "control: the row waits")
	assert_false(view._network_opening._buttons.has(_focus(view)), "nothing to press holds no keys")
	assert_true(await _hand_over_to_this_seat(view, 2), "control: the row is this seat's now")
	var labels := view._network_opening.button_labels()
	assert_eq(labels, PackedStringArray(["Take mulligan", "Start the duel"]), "control: the mulligan's row")
	assert_eq(_focus_text(view), "Start the duel", "Start the duel holds the keys, as at a local table")
	await _key(view, KEY_SPACE)
	assert_eq(view.sent, ["keep"], "Space answers it")


func test_a_window_over_the_row_keeps_the_keys_and_hands_them_on() -> void:
	var view := await _waiting_table()
	if view == null:
		fail_test("no seed whose coin the other seat won")
		return
	# The Pause window up while the row becomes this seat's.
	view._open_pause()
	await _frames(1)
	assert_eq(_focus_text(view), "Return to game", "control: the Pause window has the keys")
	assert_true(await _hand_over_to_this_seat(view, 2), "control: the row is this seat's")
	assert_eq(_focus_text(view), "Return to game", "a new view does not take them from the Pause window")
	view._close_pause()
	await _frames(1)
	assert_true(view._network_opening._buttons.has(_focus(view)), "the Pause window's close hands them to the row")
	# The table's own window over the row.
	view._show_connection()
	await _frames(1)
	assert_true(OriginalDialog.start_walk(view._network_dialog, true), "control: an arrow walks into it")
	var walked := _focus(view)
	assert_true(view._network_dialog.is_ancestor_of(walked), "control: the window has the keys")
	view.present(_room(view.get_meta("referee"), 10), true, false)
	await _frames(1)
	assert_eq(_focus(view), walked, "a new view does not take them from the table's window either")
	await _key(view, KEY_ESCAPE)
	assert_eq(_window_title(view), "", "Esc closes it")
	assert_true(view._network_opening._buttons.has(_focus(view)), "and the row has the keys back")
	assert_eq(view.sent, [], "nothing answered on the way")


# ========================== RD-2: the table's window on the splash =====

func test_esc_closes_the_leave_window_on_the_splash() -> void:
	var view := await _lan(SgPracticeMatch.new(42))
	assert_eq(_focus_text(view), "Continue", "control: Continue holds the keys")
	await _key(view, KEY_LEFT)
	assert_eq(_focus_text(view), "Leave duel", "control")
	await _key(view, KEY_ENTER)
	assert_eq(_window_title(view), "Leave SGManalink?", "control: Leave duel asks")
	assert_eq(_focus_text(view), "Close", "the window's harmless Close holds the keys")
	for step in [[KEY_LEFT, false], [KEY_RIGHT, false], [KEY_UP, false], [KEY_DOWN, false],
			[KEY_TAB, false], [KEY_TAB, true]]:
		await _key(view, step[0], step[1])
		assert_true(view._network_dialog.is_ancestor_of(_focus(view)),
			"the keys stay among its buttons (at %s)" % _focus_text(view))
	view._network_dialog.foot_buttons()[0].grab_focus()
	await _key(view, KEY_ESCAPE)
	assert_eq(_window_title(view), "", "Esc closes the window")
	assert_false(view.is_paused(), "and opens no Pause window under it")
	assert_eq(_focus_text(view), "Leave duel", "the keys go back to the splash")
	await _key(view, KEY_ENTER)
	assert_eq(_window_title(view), "Leave SGManalink?")
	await _key(view, KEY_ENTER)
	assert_eq(_window_title(view), "", "Return on Close closes it")
	assert_eq(_focus_text(view), "Leave duel")
	assert_eq(view.exits, 0, "nothing left")
	await _pad(view, JOY_BUTTON_A)
	await _pad(view, JOY_BUTTON_B)
	assert_eq(_window_title(view), "", "the pad's B closes it too")
	assert_eq(view.exits, 0)
	assert_true(is_instance_valid(view._intro_overlay), "the splash still waits")


func test_pause_s_exit_on_the_splash_asks_with_the_keys_in_the_window() -> void:
	var view := await _lan(SgPracticeMatch.new(42))
	assert_eq(_focus_text(view), "Continue", "control")
	await _key(view, KEY_Q)
	assert_true(view.is_paused(), "control: Q opens the Pause window")
	view._on_pause_chosen(DuelPause.Action.QUIT)
	await _frames(1)
	assert_eq(_window_title(view), "Leave SGManalink?", "control: Exit game asks")
	assert_eq(_focus_text(view), "Close", "its Close holds the keys")
	await _key(view, KEY_ESCAPE)
	assert_eq(_window_title(view), "")
	assert_false(view.is_paused())
	assert_eq(_focus_text(view), "Continue", "the keys go back to Continue")
	await _key(view, KEY_ENTER)
	assert_false(is_instance_valid(view._intro_overlay), "and Return goes on")


# ================== RD-2: Esc and B over the opening window open Pause ==

func test_esc_and_b_over_the_opening_window_open_the_pause_window() -> void:
	var view := await _lan(SgPracticeMatch.new(42))
	await _continue(view)
	assert_true(is_instance_valid(view._network_opening), "control: the opening window")
	await _key(view, KEY_ESCAPE)
	assert_true(view.is_paused(), "Esc opens the Pause window over it")
	await _key(view, KEY_ESCAPE)
	assert_false(view.is_paused(), "and closes it")
	await _pad(view, JOY_BUTTON_B)
	assert_true(view.is_paused(), "the pad's B opens it too")
	view._on_pause_chosen(DuelPause.Action.EXIT_DUEL)
	await _frames(1)
	assert_eq(_window_title(view), "Leave SGManalink?", "Exit duel asks")
	assert_eq(_focus_text(view), "Close")
	await _key(view, KEY_ESCAPE)
	assert_eq(_window_title(view), "", "Esc closes the question")
	assert_true(is_instance_valid(view._network_opening), "the opening window stays")
	assert_eq(view.sent, [], "nothing answered")


func test_with_the_host_gone_the_keys_still_reach_the_way_out() -> void:
	var referee := SgPracticeMatch.new(43)
	var view := await _lan(referee)
	await _continue(view)
	assert_true(is_instance_valid(view._network_opening), "control: the opening window")
	view.present(_room(referee, 3, [true, false]), false, false, false, "The host closed the table.", true)
	await _frames(2)
	for b in view._network_opening._buttons:
		assert_true((b as Button).disabled, "control: the answers are locked")
	await _key(view, KEY_ESCAPE)
	assert_true(view.is_paused(), "Esc opens the Pause window")
	view._on_pause_chosen(DuelPause.Action.EXIT_DUEL)
	await _frames(1)
	assert_eq(_window_title(view), "Leave SGManalink?")
	var confirm: Button = view._network_dialog.foot_buttons()[-1]
	assert_eq(confirm.text, "Confirm close", "control")
	await _key(view, KEY_RIGHT)
	assert_eq(_focus(view), confirm, "the keys reach Confirm close")
	await _key(view, KEY_ENTER)
	assert_eq(view.exits, 1, "and Return leaves")
