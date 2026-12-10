extends GameTest
## THE COUNTER BAR PRICES WHAT THE SPELL DOES (campaign 1209r, fai A2,
## duel-036; [member AiProfile.prices_threats], engine/ai/counter_threat.gd).
##
## [method AiPlayer._counter_clears_bar] priced an opposing spell by its
## printed worth ([method Evaluator.card_value]), so a Magician (bar 7.0)
## countered a Wall of Stone (0/8 defender: 7.0) and let a Hypnotic
## Specter (2/2 flier: 5.5) resolve. With the knob on the threat is what the
## spell would do to this seat: a wall can only block, an unanswered flier's
## power is its clock and its discard trigger is a card a turn, a removal
## spell is worth the live permanent it takes, a sweeper our net loss,
## burn at our face our life at its price, a draw the cards it gives.
## Every behaviour is pinned with the knob ON and OFF; OFF is the pilot as
## it shipped.


func _ai(profile: AiProfile, seat := 1) -> AiPlayer:
	var ai := AiPlayer.new(seat, profile)
	g.set_agent(seat, ai)
	return ai


func _magician(on: bool) -> AiProfile:
	var profile := AiProfile.magician()   # bar 7.0, no shape reading
	profile.prices_threats = on
	return profile


func _wizard(on: bool) -> AiProfile:
	var profile := AiProfile.wizard()     # bar 5.0
	profile.prices_threats = on
	return profile


## Seat 1 holds [param islands] Islands and one Counterspell.
func _pilot(islands := 4) -> void:
	for _i in islands:
		put_battlefield(1, "Island")
	give_hand(1, "Counterspell")


## Seat 0 casts [param card_name] for [param x] at [param targets] and
## passes priority to seat 1.
func _they_cast(card_name: String, x := 0, targets: Array = []) -> CardInstance:
	var spell := give_hand(0, card_name)
	advance_to_step(Mtg.Step.MAIN1)
	var cost := spell.data.cost_for(x)
	for colour in cost.colored:
		add_mana(0, int(colour), int(cost.colored[colour]))
	if cost.generic > 0:
		add_mana(0, Mtg.ManaColor.C, cost.generic)
	if x > 0 and spell.data.x_color == 0:
		add_mana(0, Mtg.ManaColor.C, x * maxi(cost.x_count, 1))
	assert_ok(g.cast_spell(0, spell, targets, x))
	assert_ok(g.pass_priority(0))
	return spell


func _price(ai: AiPlayer) -> float:
	return AiPlayer.COUNTER_THREAT.price(g, ai, g.stack.back())


# ------------------------------------------------------ the reproduction --

func test_the_wall_is_no_longer_worth_the_counter() -> void:
	for on in [false, true]:
		before_each()
		var ai := _ai(_magician(on))
		_pilot()
		_they_cast("Wall of Stone")
		if on:
			assert_eq(ai._try_counter(g), "", "a wall can only stand in the way")
			assert_lt(_price(ai), 7.0)
		else:
			assert_string_contains(ai._try_counter(g), "Counterspell",
				"the null: 0/8 prints 7.0, the Magician's bar")


func test_the_specter_is_countered() -> void:
	for on in [false, true]:
		before_each()
		var ai := _ai(_magician(on))
		_pilot()
		_they_cast("Hypnotic Specter")
		if on:
			assert_string_contains(ai._try_counter(g), "Counterspell",
				"an unanswered flier that takes a card a turn")
		else:
			assert_eq(ai._try_counter(g), "", "the null: a 2/2 flier prints 5.5")


func test_a_flier_of_ours_takes_the_clock_off_the_price() -> void:
	var ai := _ai(_magician(true))
	_pilot()
	_they_cast("Hypnotic Specter")
	var alone := _price(ai)
	put_battlefield(1, "Air Elemental")
	assert_lt(_price(ai), alone, "a flier of ours can meet it")
	assert_gte(_price(ai), 7.0, "and its discard trigger still clears the bar")


func test_a_plain_body_into_our_empty_board_is_no_clock() -> void:
	# Only an EVADER's power is priced as its clock: a Grizzly Bears into
	# an empty table is still a 2/2 (4.0, under the Wizard's 5.0), and the
	# Force of Will a Wizard once pitched at one stays in hand (bug pass
	# 2026-10-03).
	var ai := _ai(_wizard(true))
	_pilot()
	_they_cast("Grizzly Bears")
	assert_eq(_price(ai), 4.0)
	assert_eq(ai._try_counter(g), "")


func test_reach_blocks_a_flier_and_a_swamp_does_not_stop_a_bog_wraith() -> void:
	var ai := _ai(_wizard(true))
	_pilot()
	var wraith := CardRegistry.get_card("Bog Wraith")
	var base := AiPlayer.COUNTER_THREAT.creature_threat(g, ai, wraith)
	put_battlefield(1, "Grizzly Bears")
	assert_lt(AiPlayer.COUNTER_THREAT.creature_threat(g, ai, wraith), base,
		"no Swamp of ours: the Bears can block it")
	put_battlefield(1, "Swamp")
	assert_eq(AiPlayer.COUNTER_THREAT.creature_threat(g, ai, wraith), base,
		"a Swamp of ours: swampwalk, nothing blocks it")


# ------------------------------------------- what the spell does to us --

func test_removal_is_worth_the_live_permanent_it_takes() -> void:
	# Terror at our Grizzly Bears with two +1/+1 counters: a 4/4 on the
	# table (8.0), a 2/2 in print (4.0).
	for on in [false, true]:
		before_each()
		var ai := _ai(_magician(on))
		_pilot()
		var bears := put_battlefield(1, "Grizzly Bears")
		g.add_counters(bears, "+1/+1", 2)
		assert_eq(bears.cur_toughness, 4)
		_they_cast("Terror", 0, [TargetRef.card(bears)])
		if on:
			assert_string_contains(ai._try_counter(g), "Counterspell")
		else:
			assert_eq(ai._try_counter(g), "")


func test_a_sweeper_is_priced_at_our_loss() -> void:
	# The Magician reads no shape: Wrath of God prints 5.0 under its 7.0.
	for on in [false, true]:
		before_each()
		var ai := _ai(_magician(on))
		_pilot()
		put_battlefield(1, "Serra Angel")
		put_battlefield(1, "Serra Angel")
		_they_cast("Wrath of God")
		if on:
			assert_string_contains(ai._try_counter(g), "Counterspell")
		else:
			assert_eq(ai._try_counter(g), "")


func test_burn_at_our_face_is_priced_at_our_life() -> void:
	for on in [false, true]:
		before_each()
		var ai := _ai(_magician(on))
		_pilot()
		g.players[1].life = 6
		_they_cast("Fireball", 5, [TargetRef.player(1)])
		if on:
			assert_string_contains(ai._try_counter(g), "Counterspell",
				"five at six life is the game")
		else:
			assert_eq(ai._try_counter(g), "", "the null: Fireball prints 2.5")


func test_their_big_draw_is_priced_by_its_cards() -> void:
	for on in [false, true]:
		before_each()
		var ai := _ai(_wizard(on))
		_pilot()
		_they_cast("Braingeyser", 4, [TargetRef.player(0)])
		if on:
			assert_string_contains(ai._try_counter(g), "Counterspell",
				"four cards for them")
		else:
			assert_eq(ai._try_counter(g), "", "the null: Braingeyser prints 3.0")


func test_an_ability_engine_adds_to_the_price() -> void:
	var ai := _ai(_wizard(true))
	_pilot()
	var sorcerer := CardRegistry.get_card("Prodigal Sorcerer")
	assert_gt(AiPlayer.COUNTER_THREAT.creature_threat(g, ai, sorcerer),
		Evaluator.card_value(sorcerer), "a ping a turn is more than a 1/1")
	assert_gt(AiPlayer.COUNTER_THREAT._ability_threat(CardRegistry.get_card("Jayemdae Tome")),
		0.0, "a card a turn is an engine")
	# A DEAR engine stays at its print: its six mana already price it, and a
	# Mana Drain never burns six life for it (review 2026-10-21, ai-4).
	_they_cast("Book of Rass")
	assert_eq(_price(ai), Evaluator.card_value(CardRegistry.get_card("Book of Rass")))


func test_a_spell_at_their_own_board_is_never_below_its_print() -> void:
	# A non-creature spell keeps its printed worth as the floor: the bar
	# as it was is never lowered for one.
	var ai := _ai(_wizard(true))
	_pilot()
	var bears := put_battlefield(0, "Grizzly Bears")
	_they_cast("Giant Growth", 0, [TargetRef.card(bears)])
	assert_eq(_price(ai), Evaluator.card_value(CardRegistry.get_card("Giant Growth")))


func test_the_knob_is_off_in_the_bare_profile() -> void:
	assert_false(AiProfile.new().prices_threats)
