extends GutTest
## THE 1997 POTENTIAL DRAW AT A HOTSEAT TABLE (rules-engine campaign
## 2026-12-10, fdraw). Both seats are people, so under
## `RulesOptions.potential_draws` each seat's draw step leaves its draws in
## its own hand window, and the seat whose draw step it is draws them with a
## click. With the hands private, a closed window's backs count them.

var screen: DuelScreen


func _open(privacy: bool) -> void:
	screen = load("res://game/duel/duel_screen.tscn").instantiate()
	screen.config = DuelConfig.hotseat_default()
	screen.config.hotseat_privacy = privacy
	screen.config.rng_seed = 92000
	add_child_autofree(screen)
	await get_tree().process_frame
	await get_tree().process_frame
	screen._toss_active = false
	screen._advancing = true


func after_each() -> void:
	if screen != null:
		screen._advancing = false


## Seat [param pid]'s draw step, turn 3, under the 1997 answer.
func _draw_step(pid: int) -> MtgGame:
	var g: MtgGame = screen.game
	g.mulligan_open = false
	g.rules.potential_draws = true
	g.active_player = pid
	g.turn_number = 3
	g._enter_step(Mtg.STEP_ORDER.find(Mtg.Step.DRAW))
	screen._refresh()
	return g


func test_either_seat_draws_its_own() -> void:
	await _open(false)
	for pid in 2:
		var g := _draw_step(pid)
		assert_true(g.agents[pid].wants_potential_draws(), "seat %d is a person" % pid)
		assert_eq(g.players[pid].potential_draws, 1, "seat %d's draw waits" % pid)
		var hand := g.players[pid].hand.size()
		var row: CardInstance = screen._hand_shown(pid).back()
		assert_true(PotentialDrawCards.is_potential_draw(row))
		assert_eq(row.owner_id, pid)
		screen._on_card_clicked(row)
		assert_eq(g.players[pid].hand.size(), hand + 1, "seat %d drew it" % pid)
		assert_eq(g.players[pid].potential_draws, 0)


func test_a_private_seat_counts_its_waiting_draws_on_the_closed_window() -> void:
	await _open(true)
	var g := _draw_step(0)
	await get_tree().process_frame
	assert_true(screen.hidden_hands.has(0), "the hand is closed")
	var window: Control = screen._hand_rows[1]
	assert_true(window is HotseatHand)
	if not window is HotseatHand: return
	assert_eq((window as HotseatHand)._count, g.players[0].hand.size() + 1,
		"its backs count the waiting draw")
	var row: CardInstance = screen._hand_shown(0).back()
	screen._on_card_clicked(row)
	assert_eq(g.players[0].potential_draws, 1, "a closed hand is not drawn from")


func test_done_draws_the_waiting_card_before_the_phase_ends() -> void:
	await _open(false)
	var g := _draw_step(0)
	var hand := g.players[0].hand.size()
	screen._advancing = false
	screen._on_pass()   # seat 0's Done: the end of the phase is announced
	assert_eq(g.priority_player, 1, "seat 1 may answer it")
	assert_eq(g.players[0].potential_draws, 1, "the draw still waits")
	screen._on_pass()   # seat 1 lets it go: the waiting card is drawn
	assert_eq(g.current_step(), Mtg.Step.DRAW, "the phase did not end with it waiting")
	assert_eq(g.players[0].hand.size(), hand + 1)
	assert_eq(g.priority_player, 0)
	screen._on_pass()
	screen._on_pass()
	assert_eq(g.current_step(), Mtg.Step.MAIN1, "then the phase ends")
	assert_eq(g.players[0].hand.size(), hand + 1)


func _walk(node: Node) -> Array:
	var out := [node]
	for child in node.get_children():
		out.append_array(_walk(child))
	return out
