extends GameTest
## THE COMPUTER READS WHAT THE OTHER SEAT CAN PAY AS ITS PAYMENT MAKES IT
## (campaign 2026-12-16, fopp; [member AiProfile.counts_their_mana]).
##
## The computer guessed the opponent's open mana by adding up the planner's
## rows ([method AiPlayer._their_open_mana]): a charged mana battery was the
## one mana it makes with no counter spent, a dual land two mana, a City of
## Brass five, and Mishra's Workshop's artifact mana paid a tax. A counter's
## tax is paid as the spell resolves ([method EffectBase.unless_paid]) over
## the payment's own rows, a battery with every counter — so Power Sink's X
## was named too low against a charged battery and paid through. Now every
## reading of a payment of theirs asks the engine's own reach of it, read
## through our seat (nothing in their hand), and a soft counter they can pay
## through is kept for a turn they cannot. Each board has the switch off
## beside it (the pilot as it was) and, where it helps, a plain-lands twin.


const URZA_TACTICS := preload("res://engine/ai/urza_tactics.gd")
const MASK_READS := preload("res://engine/ai/mask_reads.gd")
const IDLE_CARDS := preload("res://engine/ai/idle_cards.gd")


func before_each() -> void:
	super()


func after_each() -> void:
	g = null
	for id in CardPacks.available_ids(): CardPacks.set_enabled(id, false)


func _ai(seat: int, reads := true, base: AiProfile = null) -> AiPlayer:
	var p := base if base != null else AiProfile.wizard()
	p.mistake_chance = 0.0
	p.develops_late = false
	p.set("counts_their_mana", reads)
	var ai := AiPlayer.new(seat, p)
	g.set_agent(seat, ai)
	return ai


func _battery(pid: int, card_name: String, counters: int) -> CardInstance:
	var b := put_battlefield(pid, card_name)
	b.counters["charge"] = counters
	return b


## Seat 0 casts [param card_name] in its main phase (its mana added, so its
## board stays open) and passes priority to seat 1.
func _they_cast(card_name: String, color: int, amount: int) -> CardInstance:
	var spell := give_hand(0, card_name)
	advance_to_step(Mtg.Step.MAIN1)
	add_mana(0, color, amount)
	assert_ok(g.cast_spell(0, spell, []))
	assert_ok(g.pass_priority(0))
	return spell


## A static function of an AI module, called by name (the module's
## signature is what this file tests).
func _static(script: Script, method: String, args: Array) -> Variant:
	return script.callv(method, args)


func _open(ai: AiPlayer, cap := -1) -> int:
	return int(ai.call("_their_open_mana", g, 0, cap)) if cap >= 0 \
		else int(ai.call("_their_open_mana", g, 0))


# ------------------------------------------------------------ the switch --

func test_the_switch_is_off_on_a_bare_profile() -> void:
	var p := AiProfile.new()
	assert_true("counts_their_mana" in p, "the switch exists")
	assert_false(p.get("counts_their_mana") == true)


func test_on_at_the_sorcerer_and_the_wizard_only() -> void:
	assert_true(AiProfile.wizard().counts_their_mana, "measured: a win")
	assert_true(AiProfile.sorcerer().counts_their_mana, "measured: a win")
	assert_false(AiProfile.magician().counts_their_mana, "measured: a wash with flips against")
	assert_false(AiProfile.apprentice().counts_their_mana, "holds no instants: nothing changed")


# ------------------------------------------------------------- the read --

func test_their_charged_battery_is_read_with_its_counters() -> void:
	put_battlefield(0, "Plains")
	_battery(0, "White Mana Battery", 3)
	assert_eq(EffectBase.most_payable(g, 0), 5, "the engine: Plains + 1 + 3 counters")
	assert_eq(_open(_ai(1, true)), 5)
	assert_eq(_open(_ai(1, false)), 2, "off: the battery is the one mana it makes alone")


func test_a_battery_alone_is_its_mana_and_its_counters() -> void:
	_battery(0, "Blue Mana Battery", 2)
	assert_eq(_open(_ai(1, true)), 3)
	assert_eq(_open(_ai(1, false)), 1)


func test_a_dual_land_is_one_mana() -> void:
	put_battlefield(0, "Tundra")
	put_battlefield(0, "Tundra")
	assert_eq(_open(_ai(1, true)), 2)
	assert_eq(_open(_ai(1, false)), 4, "off: each Tundra counted once per color")


func test_city_of_brass_and_birds_are_one_mana_each() -> void:
	put_battlefield(0, "City of Brass")
	put_battlefield(0, "Birds of Paradise")
	assert_eq(_open(_ai(1, true)), 2)
	assert_eq(_open(_ai(1, false)), 10)


func test_artifact_only_mana_pays_no_tax() -> void:
	put_battlefield(0, "Mishra's Workshop")
	put_battlefield(0, "Island")
	assert_eq(_open(_ai(1, true)), 1, "the Workshop's three pay artifact spells only")
	assert_eq(_open(_ai(1, false)), 4)


func test_floating_mana_is_read_as_before() -> void:
	add_mana(0, Mtg.ManaColor.U, 2)
	put_battlefield(0, "Island")
	assert_eq(_open(_ai(1, true)), 3)
	assert_eq(_open(_ai(1, false)), 3)


func test_a_storage_land_was_already_read_with_its_counters() -> void:
	CardPacks.set_enabled(FallenEmpiresPack.ID, true)
	var vault := put_battlefield(0, "Bottomless Vault")
	advance_to_step(Mtg.Step.MAIN1)
	g.add_counters(vault, "storage", 3)
	g.untap_permanent(vault)
	put_battlefield(0, "Swamp")
	assert_eq(_open(_ai(1, true)), 4)
	assert_eq(_open(_ai(1, false)), 4)


func test_a_cap_bounds_the_read() -> void:
	put_battlefield(0, "Plains")
	_battery(0, "White Mana Battery", 3)
	assert_eq(_open(_ai(1, true), 2), 2)


func test_a_card_in_their_hand_is_not_read() -> void:
	CardPacks.set_enabled(AlliancesPack.ID, true)
	put_battlefield(0, "Forest")
	var guide := give_hand(0, "Elvish Spirit Guide")
	var ai := _ai(1, true)
	assert_eq(EffectBase.most_payable(g, 0), 2, "the payment itself may exile the Guide")
	assert_eq(_open(ai), 1, "hidden in their hand: not ours to count (rule 8)")
	guide.revealed_in_hand = true
	assert_eq(_open(ai), 2, "revealed, it is public")


# ------------------------------------------------- Power Sink's X, sized

## Seat 1, the computer, on [param islands] Islands with [param hand];
## seat 0 casts Serra Angel with [param their_board] left open.
func _sink_board(reads: bool, their_board: Array, islands := 7,
		hand: Array = ["Power Sink"]) -> AiPlayer:
	var ai := _ai(1, reads)
	for _i in islands:
		put_battlefield(1, "Island")
	for card in their_board:
		if card is Array:
			_battery(0, String(card[0]), int(card[1]))
		else:
			put_battlefield(0, String(card))
	for card_name in hand:
		give_hand(1, String(card_name))
	_they_cast("Serra Angel", Mtg.ManaColor.W, 5)
	return ai


func _angel_zone() -> int:
	for p in g.players:
		for inst in p.battlefield:
			if inst.data.card_name == "Serra Angel":
				return Mtg.Zone.BATTLEFIELD
	return Mtg.Zone.GRAVEYARD


func test_power_sink_is_sized_past_their_charged_battery() -> void:
	var ai := _sink_board(true, ["Plains", ["White Mana Battery", 3]])
	assert_string_contains(ai.act(g), "responded with Power Sink")
	assert_eq(g.stack.back().x_value, 6, "their reach is 5: a Plains and the battery's 1 + 3")
	resolve_stack()
	assert_eq(_angel_zone(), Mtg.Zone.GRAVEYARD, "they could not pay: countered")


func test_off_power_sink_reads_the_battery_as_one_mana_and_is_paid() -> void:
	var ai := _sink_board(false, ["Plains", ["White Mana Battery", 3]])
	assert_string_contains(ai.act(g), "responded with Power Sink")
	assert_eq(g.stack.back().x_value, 3)
	resolve_stack()
	assert_eq(_angel_zone(), Mtg.Zone.BATTLEFIELD, "they paid 3 from the battery")


func test_power_sink_twin_from_five_plains() -> void:
	for reads in [true, false]:
		before_each()
		var ai := _sink_board(reads, ["Plains", "Plains", "Plains", "Plains", "Plains"])
		assert_string_contains(ai.act(g), "responded with Power Sink", "reads=%s" % reads)
		assert_eq(g.stack.back().x_value, 6, "reads=%s" % reads)


func test_power_sink_against_two_tundras_names_three() -> void:
	var ai := _sink_board(true, ["Tundra", "Tundra"])
	assert_string_contains(ai.act(g), "responded with Power Sink")
	assert_eq(g.stack.back().x_value, 3, "two Tundras make two: three is past them")
	resolve_stack()
	assert_eq(_angel_zone(), Mtg.Zone.GRAVEYARD)


func test_off_power_sink_against_two_tundras_names_five() -> void:
	var ai := _sink_board(false, ["Tundra", "Tundra"])
	assert_string_contains(ai.act(g), "responded with Power Sink")
	assert_eq(g.stack.back().x_value, 5)


func test_power_sink_reads_no_tax_in_workshop_mana() -> void:
	var ai := _sink_board(true, ["Mishra's Workshop", "Island"])
	assert_string_contains(ai.act(g), "responded with Power Sink")
	assert_eq(g.stack.back().x_value, 2)
	resolve_stack()
	assert_eq(_angel_zone(), Mtg.Zone.GRAVEYARD)


func test_power_sink_against_a_storage_land_both_arms() -> void:
	for reads in [true, false]:
		before_each()
		CardPacks.set_enabled(FallenEmpiresPack.ID, true)
		var ai := _ai(1, reads)
		for _i in 7:
			put_battlefield(1, "Island")
		give_hand(1, "Power Sink")
		var vault := put_battlefield(0, "Bottomless Vault")
		var spell := give_hand(0, "Serra Angel")
		advance_to_step(Mtg.Step.MAIN1)
		g.add_counters(vault, "storage", 3)
		g.untap_permanent(vault)
		add_mana(0, Mtg.ManaColor.W, 5)
		assert_ok(g.cast_spell(0, spell, []))
		assert_ok(g.pass_priority(0))
		assert_string_contains(ai.act(g), "responded with Power Sink", "reads=%s" % reads)
		assert_eq(g.stack.back().x_value, 4, "reads=%s" % reads)


# -------------------------------- a soft counter they can pay through is held

func test_a_power_sink_only_their_counters_pay_is_held() -> void:
	var ai := _sink_board(true, [["Blue Mana Battery", 2]], 3)
	assert_eq(ai.act(g), "pass", "our largest X is 2; their battery pays 3")
	assert_eq(g.players[1].hand.size(), 1, "the Sink kept for a turn they cannot pay")
	resolve_stack()
	assert_eq(_angel_zone(), Mtg.Zone.BATTLEFIELD)


func test_off_the_power_sink_is_cast_and_paid_through() -> void:
	var ai := _sink_board(false, [["Blue Mana Battery", 2]], 3)
	assert_string_contains(ai.act(g), "responded with Power Sink")
	assert_eq(g.stack.back().x_value, 2)
	resolve_stack()
	assert_eq(_angel_zone(), Mtg.Zone.BATTLEFIELD, "they paid 2: the Sink was thrown away")


func test_force_spike_into_an_open_land_is_held() -> void:
	var ai := _sink_board(true, ["Plains"], 1, ["Force Spike"])
	assert_eq(ai.act(g), "pass")


func test_off_force_spike_into_an_open_land_is_cast_and_paid() -> void:
	var ai := _sink_board(false, ["Plains"], 1, ["Force Spike"])
	assert_string_contains(ai.act(g), "responded with Force Spike")
	resolve_stack()
	assert_eq(_angel_zone(), Mtg.Zone.BATTLEFIELD)


func test_force_spike_at_a_tapped_out_caster_counters_both_arms() -> void:
	for reads in [true, false]:
		before_each()
		var ai := _sink_board(reads, [], 1, ["Force Spike"])
		assert_string_contains(ai.act(g), "responded with Force Spike", "reads=%s" % reads)
		resolve_stack()
		assert_eq(_angel_zone(), Mtg.Zone.GRAVEYARD, "reads=%s" % reads)


func test_the_hold_hands_on_to_the_next_answer() -> void:
	var ai := _sink_board(true, ["Plains"], 3, ["Force Spike", "Counterspell"])
	assert_string_contains(ai.act(g), "responded with Counterspell")


func test_a_mana_leak_only_their_counters_pay_is_held() -> void:
	CardPacks.set_enabled(TempestBlockPack.ID, true)
	var ai := _sink_board(true, [["Black Mana Battery", 2]], 2, ["Mana Leak"])
	assert_eq(ai.act(g), "pass", "{3}: their battery makes 1 + 2")


func test_off_mana_leak_is_cast_into_their_counters() -> void:
	CardPacks.set_enabled(TempestBlockPack.ID, true)
	var ai := _sink_board(false, [["Black Mana Battery", 2]], 2, ["Mana Leak"])
	assert_string_contains(ai.act(g), "responded with Mana Leak")
	resolve_stack()
	assert_eq(_angel_zone(), Mtg.Zone.BATTLEFIELD, "they paid {3} with two counters")


## The read is a question, never a payment: nothing tapped, no counter
## removed, nothing floating, nothing on the stack, no journal opened.
func test_the_read_writes_nothing() -> void:
	var battery := _battery(0, "Blue Mana Battery", 2)
	var ai := _sink_board(true, [], 3)
	var sink: CardInstance = g.players[1].hand[0]
	var lines: int = g.log_lines.size()
	assert_true(bool(ai.call("_paid_through", g, sink, g.stack.back())))
	assert_eq(_open(ai), 3)
	assert_eq(int(battery.counters.get("charge", 0)), 2)
	assert_false(battery.tapped)
	assert_eq(g.players[0].mana_pool.total(), 0)
	assert_eq(g.stack.size(), 1)
	assert_null(g.undo_log)
	assert_eq(g.log_lines.size(), lines, "nothing logged")


# ----------------------------------------------------- the other readers --

func test_lilting_refrains_open_mana_reads_the_counters() -> void:
	put_battlefield(0, "Plains")
	_battery(0, "White Mana Battery", 3)
	var on := _ai(1, true)
	assert_eq(int(_static(URZA_TACTICS, "open_mana", [g, 0, on])), 5)
	var off := _ai(1, false)
	assert_eq(int(_static(URZA_TACTICS, "open_mana", [g, 0, off])), 2)


func test_the_mask_sees_a_counter_in_a_charged_blue_battery() -> void:
	_battery(0, "Blue Mana Battery", 1)
	assert_true(bool(MASK_READS.counter_shows(g, _ai(1, true))), "{U}{U} from one battery")
	assert_false(bool(MASK_READS.counter_shows(g, _ai(1, false))))


func test_a_tax_reader_reads_the_counters_and_an_ability_keeps_the_plain_rows() -> void:
	_battery(0, "Red Mana Battery", 2)
	var cost := ManaCost.parse("{2}{R}")
	var on := _ai(1, true)
	assert_true(bool(on.call("_their_payable", g, 0, cost, 0, {}, true)), "Heroism's {2}{R}: 1 + 2")
	assert_false(bool(on.call("_their_payable", g, 0, cost)), "an ability's payment keeps the plain rows")
	var off := _ai(1, false)
	assert_false(bool(off.call("_their_payable", g, 0, cost, 0, {}, true)))


func test_fade_away_counts_each_source_once_and_a_battery_once() -> void:
	put_battlefield(0, "Tundra")
	put_battlefield(0, "Tundra")
	_battery(0, "Red Mana Battery", 3)
	assert_eq(int(_ai(1, true).call("_their_separate_mana", g, 0)), 3,
		"three {1} payments: each Tundra once, the battery once (each payment spends the fewest counters)")


func test_energy_vortex_reads_their_stored_counters() -> void:
	CardPacks.set_enabled(FallenEmpiresPack.ID, true)
	_battery(0, "Red Mana Battery", 3)
	var vault := put_battlefield(0, "Bottomless Vault")
	vault.counters["storage"] = 2
	assert_eq(int(_static(IDLE_CARDS, "stored_of", [g, 0])), 5)


# ---------------------------------------- the computer pays a tax itself

## The other side of the same coin: a person's Power Sink at the computer's
## Serra Angel, the computer's only open mana a Blue Mana Battery with three
## counters, mana burn on. Already right since 2026-12-11 (fcpay C1): the
## payment spends the fewest counters that pay {3}, nothing floats.
func test_the_computer_pays_a_power_sink_from_its_own_battery() -> void:
	for reads in [true, false]:
		before_each()
		g.rules.mana_burn = true
		_ai(1, reads)
		advance_to_next_turn()
		assert_eq(g.active_player, 1)
		var battery := _battery(1, "Blue Mana Battery", 3)
		var angel := give_hand(1, "Serra Angel")
		add_mana(1, Mtg.ManaColor.W, 5)
		assert_ok(g.cast_spell(1, angel, []))
		assert_ok(g.pass_priority(1))
		var sink := give_hand(0, "Power Sink")
		add_mana(0, Mtg.ManaColor.U, 4)
		assert_ok(g.cast_spell(0, sink, [TargetRef.card(angel)], 3))
		resolve_stack()
		assert_eq(angel.zone, Mtg.Zone.BATTLEFIELD, "reads=%s" % reads)
		assert_eq(int(battery.counters.get("charge", 0)), 1, "two counters for {3}")
		assert_eq(g.players[1].mana_pool.total(), 0, "nothing floats to burn")
		assert_eq(g.players[1].life, 20)
