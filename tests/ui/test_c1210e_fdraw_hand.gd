extends GutTest
## THE 1997 POTENTIAL DRAW ON THE DUEL SCREEN (rules-engine campaign
## 2026-12-10, fdraw). Under `RulesOptions.potential_draws` the draws a
## person's draw step owes wait in the hand window as cards titled
## `Draw a card` (`@CARDTITLES`), wearing the card back; a click draws one
## (`Duel.hlp`, topic **Draw Phase**: *"Clicking on this to draw the card is
## considered a fast effect"*). The opponent's bar-only hand window lists
## them under its bar — they are public — and counts them in its title.
## Without the skin as with it.

var screen: DuelScreen


func before_each() -> void:
	screen = load("res://game/duel/duel_screen.tscn").instantiate()
	add_child_autofree(screen)
	await get_tree().process_frame
	screen._toss_active = false
	# No standing order and no automatic pass while the test looks.
	screen._advancing = true


func after_each() -> void:
	if screen != null:
		screen._advancing = false


## The human's (seat 0's) draw step, turn 3, under [param fifth].
func _draw_step(fifth := true) -> MtgGame:
	var g: MtgGame = screen.game
	g.mulligan_open = false
	g.rules.potential_draws = fifth
	g.active_player = 0
	g.turn_number = 3
	g._enter_step(Mtg.STEP_ORDER.find(Mtg.Step.DRAW))
	screen._refresh()
	return g


func _walk(node: Node) -> Array:
	var out := [node]
	for child in node.get_children():
		out.append_array(_walk(child))
	return out


## The MiniCards a hand window draws for potential draws.
func _drawn_rows(window: Control) -> Array:
	var out: Array = []
	for node in _walk(window):
		if node is MiniCard and PotentialDrawCards.is_potential_draw((node as MiniCard).instance):
			out.append(node)
	return out


func test_the_hand_window_shows_the_waiting_draw() -> void:
	var g := _draw_step()
	assert_eq(g.players[0].potential_draws, 1, "the human seat's draw waits")
	assert_true(g.agents[0].wants_potential_draws(), "the screen's own seat is a person")
	var shown := screen._hand_shown(0)
	assert_eq(shown.size(), g.players[0].hand.size() + 1, "the hand, then the potential draw")
	assert_true(PotentialDrawCards.is_potential_draw(shown.back()))
	await get_tree().process_frame
	var rows := _drawn_rows(screen._hand_rows[1])
	assert_eq(rows.size(), 1, "one row in the player's own hand window")
	if rows.is_empty(): return
	var face: MiniCard = rows[0]
	assert_eq(face.instance.data.card_name, "Draw a card", "the 1997 title")
	assert_string_contains(face._name_label.text, "Draw a card")
	assert_eq(screen._highlight_for(face.instance), MiniCard.Highlight.OPTIONAL,
		"it may be taken now: its name lights")


func test_a_click_draws_one_card() -> void:
	var g := _draw_step()
	var hand := g.players[0].hand.size()
	var row: CardInstance = screen._hand_shown(0).back()
	screen._on_card_clicked(row)
	assert_eq(g.players[0].hand.size(), hand + 1, "drawn")
	assert_eq(g.players[0].potential_draws, 0)
	assert_eq(g.priority_player, 0, "the player keeps priority")
	assert_false(PotentialDrawCards.is_potential_draw(screen._hand_shown(0).back()), "the row is gone")
	await get_tree().process_frame
	assert_eq(_drawn_rows(screen._hand_rows[1]).size(), 0)


func test_its_double_click_and_menu_do_nothing_more() -> void:
	var g := _draw_step()
	var hand := g.players[0].hand.size()
	var row: CardInstance = screen._hand_shown(0).back()
	screen._auto_cast(row)
	assert_eq(g.players[0].hand.size(), hand, "the double-click's second press casts nothing")
	assert_null(screen._pending_card)
	screen._open_card_menu(row, Vector2.ZERO)
	assert_null(screen._card_menu_inst, "no card menu for it")


func test_it_does_not_light_without_priority() -> void:
	var g := _draw_step()
	g.priority_player = 1
	var row: CardInstance = screen._hand_shown(0).back()
	assert_eq(screen._highlight_for(row), MiniCard.Highlight.NONE)
	screen._on_card_clicked(row)
	assert_eq(g.players[0].potential_draws, 1, "refused: the opponent holds priority")


func test_the_opponents_window_lists_them_under_its_bar() -> void:
	var g := _draw_step()
	g.players[1].potential_draws = 2   # as a person's would wait at a LAN table
	screen.hidden_hands.assign([1])
	screen._refresh()
	await get_tree().process_frame
	var window: Control = screen._hand_rows[0]
	assert_true(window is StackHand, "the opponent's bar-only window")
	if not window is StackHand: return
	assert_true(screen.hidden_hands.has(1), "its cards are hidden")
	assert_eq(_drawn_rows(window).size(), 2, "the potential draws are public")
	assert_string_contains((window as StackHand)._title.text,
		"(%d)" % (g.players[1].hand.size() + 2), "and counted on the bar")
	var row: CardInstance = _drawn_rows(window)[0].instance
	screen._on_card_clicked(row)
	assert_eq(g.players[1].potential_draws, 2, "not this screen's to take")


func test_the_modern_answer_shows_none() -> void:
	var g := _draw_step(false)
	assert_eq(g.players[0].potential_draws, 0)
	assert_eq(screen._hand_shown(0).size(), g.players[0].hand.size())
	await get_tree().process_frame
	assert_eq(_drawn_rows(screen._hand_rows[1]).size(), 0)
