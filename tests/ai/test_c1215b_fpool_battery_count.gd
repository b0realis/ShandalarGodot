extends GameTest
## THE COMPUTER COUNTS A CHARGED BATTERY WHEREVER IT JUDGES A SPELL
## (campaign 2026-12-15b, fpool third pass; [member
## AiProfile.counts_stored_mana], engine/ai/mana_stores.gd).
##
## Since 2026-12-11 the computer charges its mana batteries and its cast
## ranking and its payments count the counters ([member
## AiProfile.banks_mana]): a Fireball for seven off four Mountains and a Red
## Mana Battery with three counters, a Shivan Dragon off the same board. The
## readers OUTSIDE the ranking still counted a charged battery as the one mana
## it makes with no counter spent, so on boards a land would have paid the
## computer passed: a Spell Blast sized at X = 1, a Terror at their end step
## or against their attacker read as unpayable. And the ranking read the
## battery's whole store as made when it judged the mana a plan leaves to
## burn, so a lethal Lightning Bolt from the battery alone was refused at
## three life under mana burn, where the payment spends no counter and
## nothing floats.
##
## Each board has its plain-lands twin (the same mana from lands: the
## decision the computer makes there) and the switch off (the pilot as it
## was).


func before_each() -> void:
	super()


func after_each() -> void:
	g = null
	for id in CardPacks.available_ids(): CardPacks.set_enabled(id, false)


func _ai(seat: int, counts := true, base: AiProfile = null) -> AiPlayer:
	var p := base if base != null else AiProfile.wizard()
	p.mistake_chance = 0.0
	p.develops_late = false
	p.banks_mana = true
	p.set("counts_stored_mana", counts)
	var ai := AiPlayer.new(seat, p)
	g.set_agent(seat, ai)
	return ai


func _battery(pid: int, card_name: String, counters: int) -> CardInstance:
	var b := put_battlefield(pid, card_name)
	b.counters["charge"] = counters
	return b


## Seat 0 casts [param card_name] in its main phase (its mana added) and
## passes priority to seat 1.
func _they_cast(card_name: String, color: int, amount: int) -> CardInstance:
	var spell := give_hand(0, card_name)
	advance_to_step(Mtg.Step.MAIN1)
	add_mana(0, color, amount)
	assert_ok(g.cast_spell(0, spell, []))
	assert_ok(g.pass_priority(0))
	return spell


## Priority to seat 1 in the current step.
func _to_seat_one() -> void:
	var guard := 0
	while g.priority_player != 1 and guard < 10:
		g.pass_priority(g.priority_player)
		guard += 1
	assert_eq(g.priority_player, 1)


# ------------------------------------------------------------ the switch --

func test_the_switch_is_off_on_a_bare_profile() -> void:
	assert_false(bool(AiProfile.new().get("counts_stored_mana")))


func test_every_preset_counts_the_store() -> void:
	for p in [AiProfile.apprentice(), AiProfile.magician(), AiProfile.sorcerer(), AiProfile.wizard()]:
		assert_true(bool(p.get("counts_stored_mana")), p.profile_name)
		assert_true(p.banks_mana, p.profile_name)


# ------------------------------------------------- a counter's X (Spell Blast)

func _spell_blast_board(counts: bool, plain_lands: bool) -> AiPlayer:
	var ai := _ai(1, counts)
	if plain_lands:
		for _i in 6: put_battlefield(1, "Island")
	else:
		_battery(1, "Blue Mana Battery", 5)
	give_hand(1, "Spell Blast")
	_they_cast("Serra Angel", Mtg.ManaColor.W, 5)
	return ai


func test_spell_blast_is_sized_from_the_counters() -> void:
	var ai := _spell_blast_board(true, false)
	assert_string_contains(ai.act(g), "responded with Spell Blast",
		"X = 5 is a Blue Mana Battery with five counters: six blue")
	assert_eq(g.stack.back().x_value, 5)
	assert_eq(g.players[1].mana_pool.total(), 0, "nothing left floating")


func test_off_spell_blast_reads_the_battery_as_one_mana() -> void:
	var ai := _spell_blast_board(false, false)
	assert_eq(ai.act(g), "pass")


func test_spell_blast_twin_from_six_islands() -> void:
	for counts in [true, false]:
		before_each()
		var ai := _spell_blast_board(counts, true)
		assert_string_contains(ai.act(g), "responded with Spell Blast", "counts=%s" % counts)


# ----------------------------------------- a held instant at their end step

func _end_step_board(counts: bool, plain_lands: bool) -> AiPlayer:
	var ai := _ai(1, counts)
	if plain_lands:
		put_battlefield(1, "Swamp")
		put_battlefield(1, "Swamp")
	else:
		_battery(1, "Black Mana Battery", 1)
	give_hand(1, "Terror")
	put_battlefield(0, "Serra Angel")
	advance_to_step(Mtg.Step.END)
	_to_seat_one()
	return ai


func test_terror_at_their_end_step_from_the_counters() -> void:
	var ai := _end_step_board(true, false)
	assert_string_contains(ai.act(g), "cast Terror")
	assert_eq(g.players[1].mana_pool.total(), 0)


func test_off_terror_at_their_end_step_is_not_cast() -> void:
	var ai := _end_step_board(false, false)
	assert_eq(ai.act(g), "pass")


func test_terror_at_their_end_step_twin_from_two_swamps() -> void:
	for counts in [true, false]:
		before_each()
		var ai := _end_step_board(counts, true)
		assert_string_contains(ai.act(g), "cast Terror", "counts=%s" % counts)


# --------------------------------------------- an answer to their attacker

func _attack_board(counts: bool, plain_lands: bool) -> AiPlayer:
	var ai := _ai(1, counts)
	if plain_lands:
		put_battlefield(1, "Swamp")
		put_battlefield(1, "Swamp")
	else:
		_battery(1, "Black Mana Battery", 1)
	give_hand(1, "Terror")
	var angel := put_battlefield(0, "Serra Angel")
	advance_to_step(Mtg.Step.DECLARE_ATTACKERS)
	assert_ok(g.declare_attackers(0, [angel.id]))
	_to_seat_one()
	return ai


func test_terror_answers_their_attacker_from_the_counters() -> void:
	var ai := _attack_board(true, false)
	assert_string_contains(ai.act(g), "responded with Terror")


func test_off_terror_does_not_answer_their_attacker() -> void:
	var ai := _attack_board(false, false)
	assert_eq(ai.act(g), "pass")


func test_terror_answers_their_attacker_twin_from_two_swamps() -> void:
	for counts in [true, false]:
		before_each()
		var ai := _attack_board(counts, true)
		assert_string_contains(ai.act(g), "responded with Terror", "counts=%s" % counts)


# ------------------------------ the mana a plan leaves to burn (the ranking)

func _bolt_board(counts: bool) -> AiPlayer:
	g.rules.mana_burn = true
	advance_to_step(Mtg.Step.MAIN1)
	var ai := _ai(0, counts)
	_battery(0, "Red Mana Battery", 3)
	give_hand(0, "Lightning Bolt")
	g.players[0].life = 3
	g.players[1].life = 3
	return ai


func test_a_lethal_bolt_from_the_battery_is_cast_at_three_life_under_mana_burn() -> void:
	var ai := _bolt_board(true)
	assert_string_contains(ai.act(g), "cast Lightning Bolt",
		"the payment spends no counter for a {R}: nothing floats to burn")
	assert_eq(g.players[0].mana_pool.total(), 0)
	var battery: CardInstance = g.players[0].battlefield[0]
	assert_eq(int(battery.counters.get("charge", 0)), 3, "the store kept")
	resolve_stack()
	assert_true(g.game_over)


func test_off_the_bolt_is_refused_as_if_three_mana_would_burn() -> void:
	var ai := _bolt_board(false)
	assert_eq(ai.act(g), "pass")


# ------------------------------------------- the lethal burn spares a fumble

func _fumble_board(counts: bool) -> AiPlayer:
	advance_to_step(Mtg.Step.MAIN1)
	var ai := _ai(0, counts)
	put_battlefield(0, "Mountain")
	_battery(0, "Red Mana Battery", 3)
	give_hand(0, "Fireball")
	g.players[1].life = 4
	return ai


func test_a_lethal_fireball_from_the_counters_spares_the_fumble() -> void:
	assert_true(_fumble_board(true)._fumble_spares_lethal(g),
		"a Mountain and four from the battery: Fireball for four, they are on four")


func test_off_the_fireball_reads_one_short_of_lethal() -> void:
	assert_false(_fumble_board(false)._fumble_spares_lethal(g))


# ------------------------- Channel's life on top of the counters (lethal X)

## Channel resolved (one life, one colorless mana), a Red Mana Battery with
## two counters, Fireball, both at ten. The board pays Fireball's {R} and
## X = 2; eight life pays the rest. Counted as one mana the battery pays
## only the {R}, and ten life is more than the nine we may sell.
func _channel_board(counts: bool) -> AiPlayer:
	advance_to_step(Mtg.Step.MAIN1)
	var ai := _ai(0, counts)
	_battery(0, "Red Mana Battery", 2)
	give_hand(0, "Fireball")
	g.players[0].life = 10
	g.players[1].life = 10
	g.players[0].life_for_mana = true
	return ai


func test_channel_fireball_is_lethal_with_the_counters_under_it() -> void:
	var ai := _channel_board(true)
	assert_string_contains(ai.act(g), "Fireball")
	assert_eq(g.players[0].life, 2, "eight life sold, the battery's three mana beside it")
	resolve_stack()
	assert_true(g.game_over)


func test_off_channel_fireball_reads_one_life_short() -> void:
	var ai := _channel_board(false)
	assert_false(ai.act(g).contains("Fireball"))
	assert_eq(g.players[0].life, 10)


# -------------------------------------------- the board without a battery

func test_lands_alone_read_the_same_either_way() -> void:
	for counts in [true, false]:
		before_each()
		advance_to_step(Mtg.Step.MAIN1)
		var ai := _ai(0, counts)
		for _i in 4: put_battlefield(0, "Mountain")
		give_hand(0, "Fireball")
		g.players[1].life = 3
		assert_true(ai._fumble_spares_lethal(g), "counts=%s" % counts)
		g.players[1].life = 4
		assert_false(ai._fumble_spares_lethal(g), "counts=%s" % counts)


# ----------------------- Heartstone: the floored reduction is the engine's

## The last campaign's open line: "the computer's X count is one short
## under a floored reduction (Heartstone)". The count it measured was the
## planner's flat one (the printed cost plus the ability's plain surcharge,
## [method ManaPlanner.max_affordable_x]); no reader of the computer's sizes
## a creature's {X} that way — each asks the engine's bill at every X
## ([method MtgGame.ability_payment], which holds the floor) — so the play
## is right: two lands pay Gorilla Shaman at X = 1 under Heartstone
## ({1}{1}{1} less one), where the flat count says X = 0.
func test_heartstone_the_computer_sizes_a_creature_x_by_the_engine_bill() -> void:
	CardPacks.set_enabled("pack-5", true)
	CardPacks.set_enabled("pack-9", true)
	CardRegistry.ensure_loaded()
	before_each()
	advance_to_step(Mtg.Step.MAIN1)
	var ai := _ai(0)
	var shaman := put_battlefield(0, "Gorilla Shaman")
	put_battlefield(0, "Heartstone")
	put_battlefield(0, "Mountain")
	put_battlefield(0, "Mountain")
	var ring := put_battlefield(1, "Sol Ring")
	var ability: ActivatedAbility = shaman.cur_activated_abilities[0]
	assert_eq(ManaPlanner.max_affordable_x(g, 0, ability.cost, g.ability_surcharge(0, shaman), [], 0,
		g.ability_mana_usage_keys(shaman)), 0, "the flat count: one short")
	assert_eq(g.max_x(0, shaman, 0), 1, "the engine's bound")
	assert_eq(ai._try_activate(g), "activated Gorilla Shaman")
	assert_eq(g.stack.back().x_value, 1)
	resolve_stack()
	assert_eq(ring.zone, Mtg.Zone.GRAVEYARD)
