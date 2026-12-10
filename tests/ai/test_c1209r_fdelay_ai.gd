extends GameTest
## THE COMPUTER AND A DOOM ON THE STACK (rules and AI campaign 2026-12-09,
## R3). Under the modern answer of RulesOptions.delayed_effects_at_once a
## Cockatrice's "destroy that creature at end of combat" and a Berserk's
## end-step doom are delayed triggers the players may answer. The computer
## answers them as it answers every other delayed trigger: it passes over
## its own and over the opponent's when it has nothing to say, the trigger
## resolves, and the turn goes on — no seat stalls on it.


func before_each() -> void:
	super()
	advance_to_step(Mtg.Step.MAIN1)


func after_each() -> void:
	g = null


func _ai(seat: int) -> AiPlayer:
	var ai := AiPlayer.new(seat, AiProfile.wizard())
	g.set_agent(seat, ai)
	return ai


## Let the two computer seats play until [param stop] begins or the game
## asks for something else; true when it got there.
func _ais_until(ais: Array, stop: int, turn: int) -> bool:
	var guard := 0
	while not g.game_over and guard < 200 \
			and not (g.current_step() == stop and g.turn_number == turn and g.stack.is_empty()):
		var acted := false
		for ai: AiPlayer in ais:
			if ai.act(g) != "":
				acted = true
				break
		if not acted:
			return false
		guard += 1
	return g.current_step() == stop and g.turn_number == turn


func test_two_computer_seats_play_through_the_gaze_trigger() -> void:
	var giant := put_battlefield(0, "Hill Giant")
	var cockatrice := put_battlefield(1, "Cockatrice")
	run_combat([giant.id], {cockatrice.id: giant.id})
	assert_eq(g.current_step(), Mtg.Step.COMBAT_END)
	assert_eq(g.stack.size(), 1, "the gaze waits on the stack")
	var ais := [_ai(0), _ai(1)]
	assert_true(_ais_until(ais, Mtg.Step.MAIN2, 1), "the computer passed it through")
	assert_eq(giant.zone, Mtg.Zone.GRAVEYARD, "and it resolved")


func test_two_computer_seats_play_through_an_end_step_doom() -> void:
	var bears := put_battlefield(0, "Grizzly Bears")
	var berserk := give_hand(0, "Berserk")
	add_mana(0, Mtg.ManaColor.G, 1)
	assert_ok(g.cast_spell(0, berserk, [TargetRef.card(bears)]))
	resolve_stack()
	run_combat([bears.id])
	advance_to_step(Mtg.Step.END)
	assert_eq(g.stack.size(), 1, "Berserk's doom waits on the stack")
	var ais := [_ai(0), _ai(1)]
	assert_true(_ais_until(ais, Mtg.Step.MAIN1, 2), "the turn went on")
	assert_eq(bears.zone, Mtg.Zone.GRAVEYARD)
