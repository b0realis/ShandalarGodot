extends GutTest
## SHOWCASE ON HOVER — the hover pause (campaign 2026-12-15, X2;
## docs/duel-todo.md §2.14).
##
## `Duel.hlp`, topic **Showcase**: *"Whenever the mouse cursor PAUSES LONG
## ENOUGH over a card in play, in a visible hand, or even in a graveyard,
## that card is displayed here."* The 1997 program waits half a second after
## the pointer last moved (`Magic.exe`: 500 at 0x478050, a one-shot timer
## restarted on every mouse movement). Ours showed the card at once, and
## still does by default: the owner's pick is a row in Duel Screen Options,
## `Showcase on hover:` — `At once` / `After a short pause` (0.2 s) / `After
## half a second (1997)`.
##
## The wait is read on a clock the test turns by hand ([member
## CardPreview.hover_clock]): nothing here depends on how long a frame
## takes.

var screen: DuelScreen
var _now := 0
var _saved: Variant = null
var _had := false


func before_each() -> void:
	_had = Settings.has_value(DuelScreenOptions.HOVER_PAUSE_KEY)
	_saved = Settings.get_value(DuelScreenOptions.HOVER_PAUSE_KEY, null) if _had else null
	Settings.clear_value(DuelScreenOptions.HOVER_PAUSE_KEY)
	_now = 10_000


func after_each() -> void:
	if _had:
		Settings.set_value(DuelScreenOptions.HOVER_PAUSE_KEY, _saved)
	else:
		Settings.clear_value(DuelScreenOptions.HOVER_PAUSE_KEY)
	await get_tree().process_frame


func _open(pause := -1) -> void:
	if pause >= 0:
		DuelScreenOptions.set_hover_pause_ms(pause)
	screen = load("res://game/duel/duel_screen.tscn").instantiate()
	add_child_autofree(screen)
	await get_tree().process_frame
	screen._card_preview.hover_clock = func() -> int: return _now


func _put(pid: int, card_name: String) -> CardInstance:
	var g: MtgGame = screen.game
	var inst := CardInstance.new(CardRegistry.get_card(card_name),
		g._next_instance_id, pid)
	g._next_instance_id += 1
	g._instances[inst.id] = inst
	g._put_on_battlefield(inst, pid)
	return inst


## A table card of [param inst], as the board builds it, in the tree.
func _card(inst: CardInstance) -> MiniCard:
	screen.game.recalculate()
	var card := screen._make_card(inst)
	add_child_autofree(card)
	return card


func _shown() -> String:
	return screen._card_preview._name_label.text


## Turn the clock on by [param ms] and let the Showcase look at it.
func _wait(ms: int) -> void:
	_now += ms
	screen._card_preview._process(0.0)


func _right(pressed: bool) -> InputEventMouseButton:
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_RIGHT
	ev.pressed = pressed
	return ev


# ---------------------------------------------------------------- the switch --

func test_the_default_is_at_once() -> void:
	assert_eq(DuelScreenOptions.HOVER_PAUSE_DEFAULT, 0)
	assert_eq(DuelScreenOptions.hover_pause_ms(), 0, "a fresh profile: the game as it was")


func test_the_three_choices_and_their_words() -> void:
	assert_eq(DuelScreenOptions.HOVER_PAUSES, [0, 200, 500] as Array[int])
	assert_eq(DuelScreenOptions.HOVER_PAUSE_LABEL, "Showcase on hover")
	assert_eq(DuelScreenOptions.HOVER_PAUSE_WORDS,
		["At once", "After a short pause", "After half a second (1997)"] as Array[String])
	assert_eq(DuelScreenOptions.HOVER_PAUSE_TIP,
		"When the pointer comes onto a card, the Showcase shows it at once, or only when the pointer has rested there. A click, a right-click look and the keys show a card at once either way.")


func test_only_an_offered_wait_is_kept() -> void:
	DuelScreenOptions.set_hover_pause_ms(500)
	assert_eq(DuelScreenOptions.hover_pause_ms(), 500)
	DuelScreenOptions.set_hover_pause_ms(123)
	assert_eq(DuelScreenOptions.hover_pause_ms(), 0, "a length nobody offered is the default")
	Settings.set_value(DuelScreenOptions.HOVER_PAUSE_KEY, "soon")
	assert_eq(DuelScreenOptions.hover_pause_ms(), 0, "a hand-edited file reads as the default")
	Settings.set_value(DuelScreenOptions.HOVER_PAUSE_KEY, 200.0)
	assert_eq(DuelScreenOptions.hover_pause_ms(), 200, "a number read back as a float")


func test_the_window_carries_the_row() -> void:
	var window := DuelScreenOptions.window()
	add_child_autofree(window)
	var pauses := window.find_child("HoverPause", true, false) as OptionButton
	assert_not_null(pauses, "the row is in Duel Screen Options")
	if pauses == null:
		return
	assert_eq(pauses.item_count, 3)
	for i in 3:
		assert_eq(pauses.get_item_text(i), DuelScreenOptions.HOVER_PAUSE_WORDS[i])
	assert_eq(pauses.selected, 0, "At once")
	assert_eq(pauses.tooltip_text, DuelScreenOptions.HOVER_PAUSE_TIP)
	var label := pauses.get_parent().get_child(0) as Label
	assert_not_null(label)
	if label != null:
		assert_eq(label.text, "Showcase on hover:")
	pauses.item_selected.emit(2)
	assert_eq(DuelScreenOptions.hover_pause_ms(), 500, "a choice writes its key at once")
	pauses.item_selected.emit(1)
	assert_eq(DuelScreenOptions.hover_pause_ms(), 200)


func test_the_window_opens_on_the_choice_that_is_set() -> void:
	DuelScreenOptions.set_hover_pause_ms(500)
	var window := DuelScreenOptions.window()
	add_child_autofree(window)
	var pauses := window.find_child("HoverPause", true, false) as OptionButton
	assert_eq(pauses.selected, 2)


func test_a_duel_takes_the_wait_as_it_opens_and_as_the_window_closes() -> void:
	await _open(500)
	assert_eq(screen._card_preview.hover_pause_ms, 500, "read as the screen is built")
	screen._open_screen_options()
	var pauses := screen._screen_options_dialog.find_child("HoverPause", true, false) as OptionButton
	pauses.item_selected.emit(1)
	screen._screen_options_dialog.dismiss()
	await get_tree().process_frame
	assert_eq(screen._card_preview.hover_pause_ms, 200, "and again when the window closes")


# ------------------------------------------------------------------ the wait --

func test_at_once_the_card_is_there_as_the_pointer_arrives() -> void:
	await _open()
	var bears := _card(_put(1, "Grizzly Bears"))
	bears.mouse_entered.emit()
	assert_eq(_shown(), "Grizzly Bears")
	assert_false(screen._card_preview.hover_is_waiting())
	assert_false(screen._card_preview.is_processing(), "and nothing runs each frame")


func test_a_short_pause_waits_a_fifth_of_a_second() -> void:
	await _open(200)
	var knight := _put(0, "White Knight")
	screen._card_preview.show_card(knight)
	var bears := _card(_put(1, "Grizzly Bears"))
	bears.mouse_entered.emit()
	assert_eq(_shown(), "White Knight", "not yet")
	assert_true(screen._card_preview.hover_is_waiting())
	_wait(199)
	assert_eq(_shown(), "White Knight", "199 ms: still the card before")
	_wait(1)
	assert_eq(_shown(), "Grizzly Bears", "200 ms: the card under the pointer")
	assert_false(screen._card_preview.hover_is_waiting())


func test_the_1997_pause_waits_half_a_second() -> void:
	await _open(500)
	var knight := _put(0, "White Knight")
	screen._card_preview.show_card(knight)
	var bears := _card(_put(1, "Grizzly Bears"))
	bears.mouse_entered.emit()
	_wait(499)
	assert_eq(_shown(), "White Knight")
	_wait(1)
	assert_eq(_shown(), "Grizzly Bears")


func test_the_wait_counts_from_the_pointers_last_movement() -> void:
	# The 1997 rule: the timer is started again by every mouse movement, so
	# the pointer must REST on the card.
	await _open(500)
	var knight := _put(0, "White Knight")
	screen._card_preview.show_card(knight)
	var bears := _card(_put(1, "Grizzly Bears"))
	bears.mouse_entered.emit()
	_wait(400)
	screen._card_preview._input(InputEventMouseMotion.new())
	_wait(400)
	assert_eq(_shown(), "White Knight", "800 ms in, but only 400 since the pointer moved")
	_wait(100)
	assert_eq(_shown(), "Grizzly Bears")


func test_a_key_or_a_button_does_not_restart_the_wait() -> void:
	await _open(500)
	var bears := _card(_put(1, "Grizzly Bears"))
	bears.mouse_entered.emit()
	_wait(400)
	screen._card_preview._input(InputEventKey.new())
	_wait(100)
	assert_eq(_shown(), "Grizzly Bears", "only a movement counts")


func test_leaving_the_card_drops_the_wait() -> void:
	await _open(500)
	var knight := _put(0, "White Knight")
	screen._card_preview.show_card(knight)
	var bears := _card(_put(1, "Grizzly Bears"))
	bears.mouse_entered.emit()
	_wait(300)
	bears.mouse_exited.emit()
	assert_false(screen._card_preview.hover_is_waiting())
	_wait(600)
	assert_eq(_shown(), "White Knight", "the Showcase keeps what it had")


func test_crossing_a_row_shows_only_the_card_the_pointer_rests_on() -> void:
	# What the wait is for: the large card no longer runs through every
	# card the pointer crosses.
	await _open(200)
	var knight := _put(0, "White Knight")
	screen._card_preview.show_card(knight)
	var first := _card(_put(1, "Grizzly Bears"))
	var second := _card(_put(1, "Hill Giant"))
	var third := _card(_put(1, "Serra Angel"))
	var faces: Array = []
	screen._card_preview.face_changed.connect(func() -> void: faces.append(_shown()))
	for card: MiniCard in [first, second]:
		card.mouse_entered.emit()
		_wait(50)
		card.mouse_exited.emit()
	third.mouse_entered.emit()
	_wait(200)
	assert_eq(_shown(), "Serra Angel")
	assert_false(faces.has("Grizzly Bears"), "never the cards crossed")
	assert_false(faces.has("Hill Giant"))


# ------------------------------------------------- what never waits --

func test_a_right_click_look_shows_at_once() -> void:
	await _open(500)
	var bear_inst := _put(1, "Grizzly Bears")
	var bears := _card(bear_inst)
	screen._on_card_look(_right(true), bears, bear_inst)
	assert_eq(_shown(), "Grizzly Bears", "the look is a press, not a hover")


func test_a_look_at_another_card_ends_a_waiting_hover() -> void:
	await _open(500)
	var bears := _card(_put(1, "Grizzly Bears"))
	var giant_inst := _put(1, "Hill Giant")
	var giant := _card(giant_inst)
	bears.mouse_entered.emit()
	_wait(300)
	screen._on_card_look(_right(true), giant, giant_inst)
	assert_eq(_shown(), "Hill Giant")
	_wait(600)
	assert_eq(_shown(), "Hill Giant", "the hover that was waiting did not come back over it")


func test_a_drawn_card_shows_at_once() -> void:
	await _open(500)
	var g: MtgGame = screen.game
	var next: CardInstance = g.players[0].library[-1]
	g.draw_cards(0, 1)
	assert_eq(_shown(), next.data.card_name)


func test_showing_a_card_directly_never_waits() -> void:
	# Every other door — a click's report, the pad's cursor, the top of the
	# Spell Chain — calls show_card.
	await _open(500)
	var bears := _put(1, "Grizzly Bears")
	screen._card_preview.show_card(bears)
	assert_eq(_shown(), "Grizzly Bears")
	assert_false(screen._card_preview.hover_is_waiting())


# ------------------------------------------------------ the other hovers --

func test_a_pile_row_waits_and_leaving_it_drops_the_wait() -> void:
	# The piles and the stacked hand ([CardPile]) feed the same Showcase.
	await _open(200)
	var knight := _put(0, "White Knight")
	screen._card_preview.show_card(knight)
	var bears := _put(1, "Grizzly Bears")
	var pile := CardPile.new()
	add_child_autofree(pile)
	pile.preview = screen._card_preview
	pile._on_card_hover(bears, null)
	assert_eq(_shown(), "White Knight")
	_wait(200)
	assert_eq(_shown(), "Grizzly Bears")
	screen._card_preview.show_card(knight)
	pile._on_card_hover(bears, null)
	pile._on_card_leave(null)
	_wait(300)
	assert_eq(_shown(), "White Knight")


func test_a_face_down_pile_row_shows_the_back_after_the_same_wait() -> void:
	await _open(200)
	var knight := _put(0, "White Knight")
	screen._card_preview.show_card(knight)
	var masked := _put(1, "Grizzly Bears")
	masked.face_down = true
	var pile := CardPile.new()
	add_child_autofree(pile)
	pile.preview = screen._card_preview
	pile._on_card_hover(masked, null)
	assert_false(screen._card_preview._back.visible, "not yet")
	_wait(200)
	assert_true(screen._card_preview._back.visible, "the back, never the face")


func test_a_reminder_ghost_in_a_fan_waits_like_any_card() -> void:
	# The card a shield or a choice stands behind its host as: "hovering its
	# title band docks it in the sidebar like any card".
	await _open(200)
	var knight := _put(0, "White Knight")
	screen._card_preview.show_card(knight)
	var ghost := screen._ghost_card(CardRegistry.get_card("Healing Salve"), knight, "ShieldGhost")
	add_child_autofree(ghost)
	ghost.mouse_entered.emit()
	assert_eq(_shown(), "White Knight")
	_wait(200)
	assert_eq(_shown(), "Healing Salve")
	screen._card_preview.show_card(knight)
	ghost.mouse_entered.emit()
	ghost.mouse_exited.emit()
	_wait(300)
	assert_eq(_shown(), "White Knight", "leaving it drops the wait")


func test_a_hidden_card_starts_no_wait() -> void:
	# The hidden-hand guard is asked before the hover: a card this viewer may
	# not see neither shows nor waits to.
	await _open(500)
	var knight := _put(0, "White Knight")
	screen._card_preview.show_card(knight)
	var secret := _put(1, "Grizzly Bears")
	var card := _card(secret)
	card.face_down = true
	card.mouse_entered.emit()
	assert_false(screen._card_preview.hover_is_waiting())
	_wait(600)
	assert_eq(_shown(), "White Knight")


func test_nothing_runs_each_frame_unless_a_hover_waits() -> void:
	await _open(500)
	assert_false(screen._card_preview.is_processing())
	assert_false(screen._card_preview.is_processing_input())
	var bears := _card(_put(1, "Grizzly Bears"))
	bears.mouse_entered.emit()
	assert_true(screen._card_preview.is_processing())
	assert_true(screen._card_preview.is_processing_input())
	_wait(500)
	assert_false(screen._card_preview.is_processing())
	assert_false(screen._card_preview.is_processing_input())
