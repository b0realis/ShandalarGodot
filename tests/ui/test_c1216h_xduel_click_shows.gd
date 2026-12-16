extends GutTest
## A CLICK SHOWS THE CARD AT ONCE, WHATEVER THE HOVER PAUSE (the bug
## campaign of 2026-12-16, hduel-4; Duel Screen Options' `Showcase on
## hover:`, [member CardPreview.hover_pause_ms]).
##
## The row's hint and the Help say "A click, a right-click look and the keys
## show a card at once either way", but a click showed nothing: only the
## hover put a card in the Showcase, and it waited. Pinned here: a click on
## a table card, on a hand window's row and on a card back ends the wait
## and shows what the hover was waiting to show; a click elsewhere leaves a
## hover waiting on another card alone; with no pause nothing changes.

var screen: DuelScreen
var _now := 0
var _saved: Variant = null
var _had := false


func before_each() -> void:
	_had = Settings.has_value(DuelScreenOptions.HOVER_PAUSE_KEY)
	_saved = Settings.get_value(DuelScreenOptions.HOVER_PAUSE_KEY, null) if _had else null
	_now = 10_000


func after_each() -> void:
	if _had:
		Settings.set_value(DuelScreenOptions.HOVER_PAUSE_KEY, _saved)
	else:
		Settings.clear_value(DuelScreenOptions.HOVER_PAUSE_KEY)
	await get_tree().process_frame


func _open(pause: int) -> void:
	DuelScreenOptions.set_hover_pause_ms(pause)
	screen = load("res://game/duel/duel_screen.tscn").instantiate()
	add_child_autofree(screen)
	await get_tree().process_frame
	screen._card_preview.hover_clock = func() -> int: return _now
	var g := screen.game
	g.active_player = 0
	g._enter_step(Mtg.STEP_ORDER.find(Mtg.Step.MAIN1))
	g.priority_player = 0
	screen.mode = DuelScreen.Mode.NORMAL


func _put(pid: int, card_name: String) -> CardInstance:
	var g: MtgGame = screen.game
	var inst := CardInstance.new(CardRegistry.get_card(card_name), g._next_instance_id, pid)
	g._next_instance_id += 1
	g._instances[inst.id] = inst
	g._put_on_battlefield(inst, pid)
	inst.summoning_sick = false
	return inst


func _give(card_name: String) -> CardInstance:
	var g: MtgGame = screen.game
	var inst := CardInstance.new(CardRegistry.get_card(card_name), g._next_instance_id, 0)
	g._next_instance_id += 1
	g._instances[inst.id] = inst
	inst.zone = Mtg.Zone.HAND
	g.players[0].hand.append(inst)
	return inst


func _shown() -> String:
	return screen._card_preview._name_label.text


func test_a_click_on_a_table_card_shows_it_at_once() -> void:
	await _open(500)
	var knight := _put(0, "White Knight")
	screen._card_preview.show_card(knight)
	var forest := _put(0, "Forest")
	screen.game.recalculate()
	var card := screen._make_card(forest)
	add_child_autofree(card)
	card.mouse_entered.emit()
	assert_true(screen._card_preview.hover_is_waiting(), "control: the hover waits")
	card.pressed.emit()   # the click: the Forest taps
	assert_true(forest.tapped, "control: the click was taken")
	assert_eq(_shown(), "Forest", "the click shows the card at once")
	assert_false(screen._card_preview.hover_is_waiting(), "and ends the wait")
	card.mouse_exited.emit()   # the pointer moves on at once
	_now += 1000
	screen._card_preview._process(0.0)
	assert_eq(_shown(), "Forest", "the clicked card stays in the Showcase")


func test_a_click_on_a_hand_windows_row_shows_it_at_once() -> void:
	await _open(500)
	var knight := _put(0, "White Knight")
	screen._card_preview.show_card(knight)
	var bolt := _give("Lightning Bolt")
	# The hand window's row: its hover is the pile's ([method
	# CardPile._on_card_hover]), its click the screen's.
	screen._card_preview.hover_card(bolt)
	screen._on_card_clicked(bolt)
	assert_eq(_shown(), "Lightning Bolt", "the click shows the row's card at once")


func test_a_click_on_a_card_back_shows_the_back_at_once() -> void:
	await _open(500)
	var knight := _put(0, "White Knight")
	screen._card_preview.show_card(knight)
	var hidden := _put(1, "Grizzly Bears")
	# A pile row drawn as a back hovers as a back ([method
	# CardPile._on_card_hover]): the click shows the back, never the face.
	screen._card_preview.hover_back(hidden)
	screen._on_card_clicked(hidden)
	assert_false(screen._card_preview.hover_is_waiting(), "the click ends the wait")
	assert_true(screen._card_preview._back.visible, "and shows the back it waited to show")
	assert_ne(_shown(), "Grizzly Bears")


func test_a_click_on_another_card_leaves_the_hover_alone() -> void:
	await _open(500)
	var knight := _put(0, "White Knight")
	screen._card_preview.show_card(knight)
	var forest := _put(0, "Forest")
	var bears := _put(0, "Grizzly Bears")
	screen.game.recalculate()
	screen._card_preview.hover_card(bears)
	screen._on_card_clicked(forest)   # a key or the pad's press on another card
	assert_true(screen._card_preview.hover_is_waiting(), "the hover on the other card still waits")
	assert_eq(_shown(), "White Knight")


func test_without_a_pause_a_click_changes_nothing() -> void:
	await _open(0)
	var knight := _put(0, "White Knight")
	screen._card_preview.show_card(knight)
	var forest := _put(0, "Forest")
	screen.game.recalculate()
	screen._on_card_clicked(forest)
	assert_true(forest.tapped, "control: the click was taken")
	assert_eq(_shown(), "White Knight", "no pause: the Showcase is the hover's alone, as before")
