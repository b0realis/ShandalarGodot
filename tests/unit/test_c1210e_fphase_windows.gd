extends GameTest
## THE 1997 TIMING WINDOWS THE ENGINE ALREADY HAS (rules-engine campaign
## 2026-12-10, fphase T1 and T3) — pinned here under every preset, because
## no fork is needed for either: the modern rules give exactly what the
## 1997 text describes.
##
## T1, ENDING A PHASE IS ITSELF RESPONDABLE. Manual p.105: *"When the
## player whose turn it is declares the end of a phase, the other player
## can use fast effects in response to this announcement. Any such response
## cancels the end of the phase, thus giving the active player additional
## opportunities to take actions during that phase."* That is CR 117.4 and
## 117.3b step by step: the active player passing on an empty chain hands
## priority to the other player and does not end the step; a response
## resolves and the ACTIVE player has priority again in the same step; only
## two passes in a row end it. Every 1997 phase boundary
## ([method Mtg.phase_of_1997]) is one of our step boundaries, so every 1997
## end-of-phase window exists. A canceled end empties no pool and burns
## nothing — under the 1997 pool timing as under the every-step clear.
##
## T3, THE UNTAP STEP HAS NO WINDOW. `Duel.hlp`, topic Untap Phase:
## *"There is no opportunity to do anything, not even cast interrupts. In
## some cases, you will have to decide which cards to untap. In the
## computer game, you must make this decision before anything is
## untapped."* — CR 502.4 says the same. A person's untap question holds
## the step, and nothing else may happen while it is open.

const PRESETS := ["fifth", "modern", "modern_mana_burn"]

## The steps a 1997 phase can end in, and the combat steps around them.
const STEPS := [Mtg.Step.UPKEEP, Mtg.Step.DRAW, Mtg.Step.MAIN1,
	Mtg.Step.COMBAT_BEGIN, Mtg.Step.COMBAT_END, Mtg.Step.MAIN2, Mtg.Step.END]


## Stand on [param step] of a turn whose active player draws (turn 1's
## first player skips the draw, CR 103.7a): the second turn.
func _stand(preset: String, step: int) -> void:
	g.rules.set_preset(preset)
	advance_to_next_turn()
	advance_to_step(step)
	assert_eq(g.current_step(), step, "control: standing in %s" % Mtg.step_name(step))
	assert_eq(g.priority_player, g.active_player,
		"control: the active player takes priority first (CR 117.3a)")
	assert_true(g.stack.is_empty(), "control: nothing on the chain")


func test_a_response_to_the_end_of_a_phase_cancels_it(params = use_parameters(_cases())) -> void:
	var preset: String = params[0]
	var step: int = params[1]
	_stand(preset, step)
	var ap := g.active_player
	var nap := g.opponent_of(ap)
	var turn := g.turn_number
	var bear := put_battlefield(nap, "Grizzly Bears")
	var growth := give_hand(nap, "Giant Growth")
	# The active player floats a mana and declares the end of the phase.
	add_mana(ap, Mtg.ManaColor.R)
	var life := g.players[ap].life
	assert_ok(g.pass_priority(ap))
	assert_eq(g.current_step(), step, "the announcement alone does not end the phase")
	assert_eq(g.priority_player, nap, "the other player may answer it")
	# The other player answers it with a fast effect.
	add_mana(nap, Mtg.ManaColor.G)
	assert_ok(g.cast_spell(nap, growth, [TargetRef.card(bear)]))
	resolve_stack()
	assert_eq(bear.cur_power, 5, "control: the response resolved")
	assert_eq(g.turn_number, turn, "same turn")
	assert_eq(g.current_step(), step, "the response CANCELED the end of the phase")
	assert_eq(g.priority_player, ap,
		"the active player has more opportunities in that phase (CR 117.3b)")
	assert_eq(g.players[ap].mana_pool.total(), 1,
		"a canceled end empties no pool")
	assert_eq(g.players[ap].life, life, "and burns nothing")
	# A second announcement is answerable again; two passes end the phase.
	assert_ok(g.pass_priority(ap))
	assert_eq(g.current_step(), step)
	assert_eq(g.priority_player, nap, "the end of the phase is answerable every time")
	assert_ok(g.pass_priority(nap))
	assert_ne(g.current_step(), step, "both passed in succession: the phase ends")


func test_the_pool_empties_when_the_phase_really_ends(preset = use_parameters(PRESETS)) -> void:
	_stand(preset, Mtg.Step.MAIN2)
	var ap := g.active_player
	var nap := g.opponent_of(ap)
	add_mana(ap, Mtg.ManaColor.R)
	var life := g.players[ap].life
	assert_ok(g.pass_priority(ap))
	assert_ok(g.pass_priority(nap))
	assert_eq(g.current_step(), Mtg.Step.END)
	assert_eq(g.players[ap].mana_pool.total(), 0, "the main phase is over: the pool empties")
	var burns := g.rules.mana_burn
	assert_eq(g.players[ap].life, life - (1 if burns else 0),
		"and burns where mana burn is a rule (%s)" % preset)


func _cases() -> Array:
	var cases: Array = []
	for preset in PRESETS:
		for step in STEPS:
			cases.append([preset, step])
	return cases


# ------------------------------------------------------------- T3 untap --

func _human_seat(pid: int) -> void:
	g.agents[pid] = HumanAgent.new()
	g.interactive_choices = true


func test_nothing_can_be_done_while_the_untap_step_asks(preset = use_parameters(PRESETS)) -> void:
	g.rules.set_preset(preset)
	advance_to_step(Mtg.Step.MAIN1)
	# Smoke caps the untap: which creature untaps is the active player's
	# question, asked before anything untaps (CR 502.3; Duel.hlp "you must
	# make this decision before anything is untapped").
	put_battlefield(0, "Smoke")
	var first := put_battlefield(0, "Grizzly Bears")
	var second := put_battlefield(0, "Grizzly Bears")
	first.tapped = true
	second.tapped = true
	var forest := put_battlefield(1, "Forest")
	var bolt := give_hand(1, "Lightning Bolt")
	_human_seat(0)
	var guard := 0
	while g.awaiting_choice == null and not g.game_over and guard < 400:
		if g.turn_number >= 3 and g.current_step() != Mtg.Step.UNTAP:
			break
		_advance_once()
		guard += 1
	assert_not_null(g.awaiting_choice, "control: the untap step holds on its question")
	assert_eq(g.current_step(), Mtg.Step.UNTAP)
	assert_eq(g.active_player, 0)
	assert_true(first.tapped and second.tapped, "nothing has untapped yet")
	add_mana(1, Mtg.ManaColor.R)
	assert_refused(g.cast_spell(1, bolt, [TargetRef.player(0)]))
	assert_refused(g.pass_priority(0))
	assert_refused(g.pass_priority(1))
	assert_refused(g.tap_for_mana(1, forest))
	assert_eq(g.stack.size(), 0, "no opportunity to do anything")
	assert_ok(g.answer_choice("Grizzly Bears"))
	assert_null(g.awaiting_choice)
	assert_eq(g.current_step(), Mtg.Step.UPKEEP, "the turn goes on into the upkeep")
	assert_eq(g.priority_player, 0, "where the active player takes priority first")
	assert_ne(first.tapped, second.tapped, "one creature untapped, all at once")
