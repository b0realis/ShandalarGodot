extends GameTest
## THE EXTRA TURN PRICED BELOW THE WIZARD (AI campaign 2026-12-11, fread R3;
## [member AiProfile.prices_extra_turns]).
##
## An extra-turn SPELL was priced as the turn it buys only under
## [member AiProfile.runs_loops] (the Wizard): a Magician or a Sorcerer cast
## Time Walk for its printed 3.00 whatever stood on the table. The new switch
## gives the turn's own price ([method AiPlayer._extra_turn_value]: the draw,
## the land drop, the attack again) to any rung, without the loop's other two
## readings (the wheel's swing and the returner's premium), which stay
## [member AiProfile.runs_loops]'.
##
## And the extra-turn arm aimed nothing: Time Warp's "target player takes an
## extra turn" came out of it with no target, the engine refused the cast,
## and the Wizard never cast a Time Warp at all. The arm now aims a targeted
## extra turn at its own seat.


func before_each() -> void:
	CardPacks.set_enabled("pack-8", true)   # Final Fortune
	CardPacks.set_enabled("pack-9", true)   # Time Warp
	super()


func after_each() -> void:
	g = null
	CardPacks.set_enabled("pack-8", false)
	CardPacks.set_enabled("pack-9", false)


func _ai(profile: AiProfile, seat := 0) -> AiPlayer:
	var ai := AiPlayer.new(seat, profile)
	g.set_agent(seat, ai)
	return ai


func _rung(profile: AiProfile, on: bool) -> AiProfile:
	profile.prices_extra_turns = on
	return profile


func _worth(ai: AiPlayer, inst: CardInstance) -> float:
	var intent := EffectIntent.read(inst.data.spell_effects, inst.data.card_name)
	var sized := ai._size_and_aim(g, inst, intent, 0, 0)
	return -1.0 if sized.is_empty() else float(sized["value"])


func _serra_board() -> void:
	for i in 4:
		put_battlefield(0, "Island")
	for i in 3:
		put_battlefield(0, "Serra Angel")


# ------------------------------------------------------- the price of a turn --

func test_a_magician_prices_the_walk_as_the_turn_it_buys() -> void:
	_serra_board()
	var walk := give_hand(0, "Time Walk")
	var ai := _ai(_rung(AiProfile.magician(), true))
	assert_false(ai.profile.runs_loops, "the Magician runs no loops")
	# a draw step (w_hand 1.5) plus twelve unblocked damage at twenty life
	# (_face_damage_value: 12 * (1 + 12/20) = 19.2) — the Wizard's number.
	assert_almost_eq(_worth(ai, walk), 20.7, 0.001)


func test_off_a_magician_casts_the_walk_for_its_printed_worth() -> void:
	_serra_board()
	var walk := give_hand(0, "Time Walk")
	var ai := _ai(_rung(AiProfile.magician(), false))
	assert_almost_eq(_worth(ai, walk), 3.0, 0.001, "the flat 3.0, as before")


func test_a_sorcerer_prices_the_walk_as_the_turn_it_buys() -> void:
	_serra_board()
	var walk := give_hand(0, "Time Walk")
	var ai := _ai(_rung(AiProfile.sorcerer(), true))
	assert_false(ai.profile.runs_loops)
	assert_almost_eq(_worth(ai, walk), 20.7, 0.001)


func test_the_pace_still_refuses_a_walk_the_library_cannot_spare() -> void:
	_serra_board()
	var walk := give_hand(0, "Time Walk")
	var ai := _ai(_rung(AiProfile.sorcerer(), true))
	g.players[0].library.resize(11)
	g.players[1].library.resize(10)
	assert_eq(ai._library_slack(g), 0)
	assert_eq(_worth(ai, walk), -1.0, "paces_draws' guard runs first, as at the Wizard")


func test_the_returners_premium_stays_the_loops() -> void:
	# The Regrowth beside the Walk is the loop's ORDER (runs_loops), not the
	# price of a turn: a Sorcerer with the switch on and no loops reads the
	# turn alone.
	_serra_board()
	var walk := give_hand(0, "Time Walk")
	give_hand(0, "Regrowth")
	var ai := _ai(_rung(AiProfile.sorcerer(), true))
	assert_almost_eq(_worth(ai, walk), 20.7, 0.001, "no premium for the card that comes back")
	var wizard := _ai(AiProfile.wizard())
	assert_almost_eq(_worth(wizard, walk), 22.2, 0.001, "the Wizard's loop keeps it")


func test_the_wheel_stays_the_loops() -> void:
	for i in 5:
		put_battlefield(0, "Mountain")
	var wheel := give_hand(0, "Wheel of Fortune")
	for i in 6:
		give_hand(0, "Forest")
	var ai := _ai(_rung(AiProfile.sorcerer(), true))
	assert_almost_eq(_worth(ai, wheel), 4.0, 0.001,
		"a wheel is priced by its swing under runs_loops only")


func test_a_turn_that_ends_in_our_loss_is_not_priced_as_a_turn() -> void:
	# Final Fortune / Last Chance keep their own role reading (portal_tactics):
	# with no lethal swing in the turn they are not cast.
	_serra_board()
	for i in 2:
		put_battlefield(0, "Mountain")
	put_battlefield(1, "Wall of Stone")
	put_battlefield(1, "Wall of Stone")
	put_battlefield(1, "Wall of Stone")
	var fortune := give_hand(0, "Final Fortune")
	var ai := _ai(_rung(AiProfile.sorcerer(), true))
	assert_lt(_worth(ai, fortune), 3.0, "never the price of a turn")


# ---------------------------------------------- the targeted turn, aimed --

func _warp_board() -> CardInstance:
	for i in 5:
		put_battlefield(0, "Island")
	for i in 2:
		put_battlefield(0, "Serra Angel")
	var warp := give_hand(0, "Time Warp")
	advance_to_step(Mtg.Step.MAIN2)   # after combat: no first-main gate to pass
	return warp


func test_the_wizard_aims_time_warp_at_itself() -> void:
	var warp := _warp_board()
	var ai := _ai(AiProfile.wizard())
	var intent := EffectIntent.read(warp.data.spell_effects, warp.data.card_name)
	var sized := ai._size_and_aim(g, warp, intent, 0, 0)
	assert_false(sized.is_empty(), "the turn is worth its price")
	var targets: Array = sized.get("targets", [])
	assert_eq(targets.size(), 1, "a targeted extra turn names a player")
	if targets.size() == 1:
		assert_true((targets[0] as TargetRef).is_player)
		assert_eq((targets[0] as TargetRef).player_id, 0, "our own turn")
	assert_eq(g.cast_refusal(0, warp, targets, 0, 0), "", "the engine takes the cast")


func test_the_wizard_casts_time_warp() -> void:
	var warp := _warp_board()
	var ai := _ai(AiProfile.wizard())
	assert_string_contains(ai._try_cast_best(g), "Time Warp")
	assert_eq(warp.zone, Mtg.Zone.STACK)
	resolve_stack()
	assert_true(g.extra_turns.has(0), "the turn is ours")


func test_off_the_wizard_never_cast_time_warp() -> void:
	# The malfunction the switch closes, pinned on its null: runs_loops
	# alone sizes the Warp with no target, so the engine refuses the cast
	# and the ranking passes it over.
	var warp := _warp_board()
	var ai := _ai(_rung(AiProfile.wizard(), false))
	var intent := EffectIntent.read(warp.data.spell_effects, warp.data.card_name)
	var sized := ai._size_and_aim(g, warp, intent, 0, 0)
	assert_eq((sized.get("targets", []) as Array).size(), 0)
	assert_ne(g.cast_refusal(0, warp, sized.get("targets", []), 0, 0), "")
	assert_eq(ai._try_cast_best(g), "", "the Warp stays in hand")
	assert_eq(warp.zone, Mtg.Zone.HAND)


func test_off_the_wizard_keeps_its_loop_reading() -> void:
	# runs_loops alone still prices the Walk as a turn: the Wizard's games
	# with the new switch off are the games it always played.
	_serra_board()
	var walk := give_hand(0, "Time Walk")
	var ai := _ai(_rung(AiProfile.wizard(), false))
	assert_almost_eq(_worth(ai, walk), 20.7, 0.001)


func test_the_lab_can_null_it() -> void:
	var profile := AiProfile.sorcerer()
	assert_eq(profile.apply_overrides("prices_extra_turns=off"), "")
	assert_false(profile.prices_extra_turns)
	assert_eq(profile.apply_overrides("prices_extra_turns=on"), "")
	assert_true(profile.prices_extra_turns)
	assert_false(AiProfile.new().prices_extra_turns, "a bare profile is the null")
