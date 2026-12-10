extends GameTest
## THE COMPUTER AND THE 1997 POTENTIAL DRAW (rules-engine campaign
## 2026-12-10, fdraw). Under `RulesOptions.potential_draws` the computer
## draws its own draw step's cards at once, exactly as before
## (DecisionAgent.wants_potential_draws is false for it), and it never waits
## on a person's: while the person's draws wait it holds priority as in any
## window, it may answer them, and when it passes with the stack empty the
## next waiting draw is drawn — so a duel against a person who never clicks
## one still plays turn after turn, and so does a duel of two computers.


func before_each() -> void:
	super()
	g.rules.potential_draws = true
	g.interactive_choices = true
	advance_to_step(Mtg.Step.MAIN1)


func after_each() -> void:
	g = null


func _ai(seat: int) -> AiPlayer:
	var ai := AiPlayer.new(seat, AiProfile.wizard())
	g.set_agent(seat, ai)
	return ai


## Play on: the person (seat 0, when it is one) always passes; each computer
## seat acts for itself. Stops at turn [param turn]'s first main phase;
## false if nobody could move (a stall) or the guard ran out.
func _play_until(turn: int, ais: Dictionary) -> bool:
	var guard := 0
	while not g.game_over and guard < 2000 \
			and not (g.turn_number == turn and g.current_step() == Mtg.Step.MAIN1 and g.stack.is_empty()):
		guard += 1
		var moved := false
		for seat: int in ais:
			if (ais[seat] as AiPlayer).act(g) != "":
				moved = true
				break
		if moved:
			continue
		if g.awaiting_attackers and not ais.has(g.active_player):
			assert_ok(g.declare_attackers(g.active_player, []))
		elif g.awaiting_blockers and not ais.has(g.block_chooser()):
			assert_ok(g.declare_blockers(g.block_chooser(), {}))
		elif g.awaiting_choice == null and not ais.has(g.priority_player):
			assert_ok(g.pass_priority(g.priority_player))
		else:
			return false
	return g.turn_number == turn and g.current_step() == Mtg.Step.MAIN1


func test_the_computer_draws_its_own_at_once() -> void:
	var ai := _ai(1)
	put_battlefield(0, "Howling Mine")
	var hand := g.players[1].hand.size()
	assert_true(_play_until(3, {1: ai}), "turn 2 was the computer's, and the duel went on")
	assert_eq(g.players[1].potential_draws, 0)
	assert_gte(g.players[1].hand.size() + g.players[1].battlefield.size() + g.players[1].graveyard.size(),
		hand + 2, "the computer drew both its cards (the normal one and the Mine's)")


func test_the_computer_never_stalls_on_a_persons_waiting_draws() -> void:
	var ai := _ai(1)
	g.set_agent(0, HumanAgent.new())
	put_battlefield(1, "Howling Mine")
	var drawn := g.players[0].drawn_this_turn.size()
	assert_true(_play_until(3, {1: ai}), "the person's turn 3 began")
	assert_true(_play_until(5, {1: ai}), "and the next one: nobody stalled")
	assert_eq(g.players[0].potential_draws, 0, "nothing left waiting")
	assert_gte(g.players[0].drawn_this_turn.size(), drawn)


func test_the_computer_holds_priority_while_a_persons_draw_waits() -> void:
	var ai := _ai(1)
	g.set_agent(0, HumanAgent.new())
	var guard := 0
	while not (g.turn_number == 3 and g.current_step() == Mtg.Step.DRAW) and guard < 400:
		_play_until_step_once(ai)
		guard += 1
	assert_eq(g.players[0].potential_draws, 1)
	assert_ok(g.pass_priority(0))
	assert_eq(g.priority_player, 1, "the computer's window, the person's draw waiting")
	assert_ne(ai.act(g), "", "it moves (passing at the least)")
	assert_eq(g.current_step(), Mtg.Step.DRAW, "the step did not end with the draw waiting")
	assert_eq(g.players[0].potential_draws, 0, "its pass drew the waiting card")
	assert_eq(g.priority_player, 0)


func _play_until_step_once(ai: AiPlayer) -> void:
	if ai.act(g) != "":
		return
	_advance_once()


func test_two_computers_play_as_before() -> void:
	var ais := {0: _ai(0), 1: _ai(1)}
	put_battlefield(0, "Howling Mine")
	assert_true(_play_until(5, ais), "four turns, no stall")
	assert_eq(g.players[0].potential_draws + g.players[1].potential_draws, 0)
