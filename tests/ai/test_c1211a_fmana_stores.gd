extends GameTest
## THE COMPUTER'S OWN MANA TOOLS (AI campaign 2026-12-11, fmana;
## engine/ai/mana_stores.gd, [member AiProfile.banks_mana] and
## [member AiProfile.activates_north_star]).
##
## M1, the stores. A mana battery ("{2},{T}: put a charge counter";
## "{T}, remove any number of charge counters: add one, and one more per
## counter") was never charged by the computer, and a charged one was tapped
## as a plain {1} that spent every counter. A storage land (Fallen Empires)
## banked two counters on the engine's hint, untapped and sat. Now: a battery
## is charged with mana that would be lost at the opponent's end step (in the
## second main phase by a pilot that never acts there); a spell's plan counts
## its counters and every payment spends the fewest that let the rest pay; a
## storage land banks unless its stock casts a card of our hand this turn,
## and one left standing at their end step is tapped for nothing.
##
## M2, North Star ("{4},{T}: for one spell this turn, you may spend mana as
## though it were mana of any type"): activated for a card of our hand only
## the charge pays, worth the four mana.
##
## Every behavior has its null arm (the switch off: the pilot as before), and
## the decisions read our own hand and board only (docs/fair-play.md): the
## opponent's hand changed, the same decision.


func before_each() -> void:
	CardPacks.set_enabled("pack-2", true)   # the storage lands (Fallen Empires)
	super()
	advance_to_step(Mtg.Step.MAIN1)


func after_each() -> void:
	g = null
	for id in CardPacks.available_ids(): CardPacks.set_enabled(id, false)


func _ai(banks := true, star := true, base: AiProfile = null, seat := 0) -> AiPlayer:
	var p := base if base != null else AiProfile.wizard()
	p.develops_late = false
	p.mistake_chance = 0.0
	p.banks_mana = banks
	p.banks_storage = banks
	p.activates_north_star = star
	var ai := AiPlayer.new(seat, p)
	g.set_agent(seat, ai)
	return ai


func _lands(pid: int, card_name: String, n: int) -> Array[CardInstance]:
	var out: Array[CardInstance] = []
	for _i in n: out.append(put_battlefield(pid, card_name))
	return out


## Act for seat 0 until [param needle] appears in a line or it passes;
## the stack is resolved between actions. The last line.
func _act_until(ai: AiPlayer, needle: String) -> String:
	for _i in 12:
		var line := ai.act(g)
		if line.contains(needle) or line == "pass" or line == "":
			return line
		resolve_stack()
	return ""


## Every line seat 0 says in one priority hold, until it passes (12 at most).
func _lines(ai: AiPlayer) -> Array:
	var out: Array = []
	for _i in 12:
		var line := ai.act(g)
		out.append(line)
		if line == "pass" or line == "":
			break
		resolve_stack()
	return out


## Their end step, seat 0 holding priority, the stack empty.
func _their_end_step() -> void:
	var guard := 0
	while not (g.active_player == 1 and g.current_step() == Mtg.Step.END \
			and g.priority_player == 0 and g.stack.is_empty()) and guard < 400:
		_advance_once()
		guard += 1
	assert_eq(g.current_step(), Mtg.Step.END)
	assert_eq(g.priority_player, 0)


func _tapped(pid: int, card_name: String) -> int:
	var n := 0
	for inst in g.players[pid].battlefield:
		if inst.data.card_name == card_name and inst.tapped:
			n += 1
	return n


func _on_battlefield(pid: int, card_name: String) -> bool:
	for inst in g.players[pid].battlefield:
		if inst.data.card_name == card_name:
			return true
	return false


# ------------------------------------------------------------- the switches --

func test_every_preset_banks_mana_and_reads_north_star_but_not_the_storage_lands() -> void:
	# Measured: batteries and the Star help at the Wizard and the Magician (a
	# wash for batteries at the Apprentice, kept for the card that was never
	# used); the storage lands' refinement measured a wash, so it waits.
	for p in [AiProfile.apprentice(), AiProfile.magician(), AiProfile.sorcerer(), AiProfile.wizard()]:
		assert_true(p.banks_mana, p.profile_name)
		assert_true(p.activates_north_star, p.profile_name)
		assert_false(p.banks_storage, p.profile_name)


func test_a_bare_profile_keeps_the_switches_off() -> void:
	assert_false(AiProfile.new().banks_mana)
	assert_false(AiProfile.new().banks_storage)
	assert_false(AiProfile.new().activates_north_star)


# ------------------------------------------------------ charging a battery --

func test_a_battery_is_charged_at_their_end_step_with_idle_mana() -> void:
	var ai := _ai()
	var battery := put_battlefield(0, "Red Mana Battery")
	_lands(0, "Mountain", 2)
	_their_end_step()
	assert_eq(_act_until(ai, "Red Mana Battery"), "activated Red Mana Battery")
	resolve_stack()
	assert_eq(int(battery.counters.get("charge", 0)), 1)
	assert_eq(_tapped(0, "Mountain"), 2, "the {2} came from the idle lands")
	assert_eq(g.players[0].mana_pool.total(), 0, "nothing left floating")


func test_null_arm_a_battery_is_never_charged() -> void:
	var ai := _ai(false)
	var battery := put_battlefield(0, "Red Mana Battery")
	_lands(0, "Mountain", 2)
	_their_end_step()
	assert_ne(_act_until(ai, "Red Mana Battery"), "activated Red Mana Battery")
	assert_eq(int(battery.counters.get("charge", 0)), 0)


func test_one_land_does_not_charge_a_battery() -> void:
	var ai := _ai()
	var battery := put_battlefield(0, "Red Mana Battery")
	put_battlefield(0, "Mountain")
	_their_end_step()
	assert_ne(_act_until(ai, "Red Mana Battery"), "activated Red Mana Battery")
	assert_eq(int(battery.counters.get("charge", 0)), 0)


func test_the_wizard_waits_for_the_sink_not_its_second_main_phase() -> void:
	var ai := _ai()
	var battery := put_battlefield(0, "Red Mana Battery")
	_lands(0, "Mountain", 2)
	advance_to_step(Mtg.Step.MAIN2)
	assert_ne(_act_until(ai, "Red Mana Battery"), "activated Red Mana Battery",
		"charged at their end step, the battery is free again in our untap step")
	assert_false(battery.tapped)


func test_the_apprentice_charges_in_its_second_main_phase() -> void:
	# The Apprentice holds no instants, so it never acts at their end step.
	var ai := _ai(true, true, AiProfile.apprentice())
	var battery := put_battlefield(0, "Red Mana Battery")
	_lands(0, "Mountain", 2)
	advance_to_step(Mtg.Step.MAIN2)
	assert_eq(_act_until(ai, "Red Mana Battery"), "activated Red Mana Battery")
	resolve_stack()
	assert_eq(int(battery.counters.get("charge", 0)), 1)


func test_the_apprentice_keeps_the_mana_for_a_card_it_casts() -> void:
	var ai := _ai(true, true, AiProfile.apprentice())
	var battery := put_battlefield(0, "Red Mana Battery")
	_lands(0, "Mountain", 3)
	give_hand(0, "Gray Ogre")
	advance_to_step(Mtg.Step.MAIN2)
	var lines := _lines(ai)
	assert_true(lines.has("cast Gray Ogre"), str(lines))
	assert_false(lines.has("activated Red Mana Battery"), "one land is left: no {2}")
	assert_eq(int(battery.counters.get("charge", 0)), 0)


func test_charging_reads_no_hidden_card() -> void:
	# The opponent's hand changed: the same charge.
	for their_card in ["Lightning Bolt", "Counterspell"]:
		before_each()
		var ai := _ai()
		var battery := put_battlefield(0, "Red Mana Battery")
		_lands(0, "Mountain", 2)
		give_hand(1, their_card)
		_their_end_step()
		assert_eq(_act_until(ai, "Red Mana Battery"), "activated Red Mana Battery", their_card)
		resolve_stack()
		assert_eq(int(battery.counters.get("charge", 0)), 1, their_card)


# ------------------------------------------------------ spending the store --

func test_a_spell_only_the_counters_pay_is_cast() -> void:
	var ai := _ai()
	var battery := put_battlefield(0, "Red Mana Battery")
	battery.counters["charge"] = 2
	put_battlefield(0, "Mountain")
	var giant := give_hand(0, "Hill Giant")   # {3}{R}: one Mountain and the battery's three
	assert_eq(_act_until(ai, "Hill Giant"), "cast Hill Giant")
	resolve_stack()
	assert_eq(giant.zone, Mtg.Zone.BATTLEFIELD)
	assert_eq(int(battery.counters.get("charge", 0)), 0)
	assert_eq(g.players[0].mana_pool.total(), 0)


func test_null_arm_the_counters_are_not_seen_by_a_cast() -> void:
	var ai := _ai(false)
	var battery := put_battlefield(0, "Red Mana Battery")
	battery.counters["charge"] = 2
	put_battlefield(0, "Mountain")
	var giant := give_hand(0, "Hill Giant")
	assert_ne(_act_until(ai, "Hill Giant"), "cast Hill Giant")
	assert_eq(giant.zone, Mtg.Zone.HAND)
	assert_eq(int(battery.counters.get("charge", 0)), 2)


func test_a_cast_the_lands_nearly_pay_spends_no_counter() -> void:
	# Three Mountains and the battery's own {R} pay {3}{R}: the store stays.
	var ai := _ai()
	var battery := put_battlefield(0, "Red Mana Battery")
	battery.counters["charge"] = 2
	_lands(0, "Mountain", 3)
	give_hand(0, "Hill Giant")
	assert_eq(_act_until(ai, "Hill Giant"), "cast Hill Giant")
	resolve_stack()
	assert_eq(int(battery.counters.get("charge", 0)), 2, "no counter spent")
	assert_eq(g.players[0].mana_pool.total(), 0, "nothing floats")


func test_null_arm_the_plain_tap_spends_every_counter() -> void:
	# As before: the planner taps the battery as a {1}, the tap asks how many
	# counters and the pilot answers the hint, all of them; the rest floats.
	var ai := _ai(false)
	var battery := put_battlefield(0, "Red Mana Battery")
	battery.counters["charge"] = 2
	_lands(0, "Mountain", 3)
	give_hand(0, "Hill Giant")
	assert_eq(_act_until(ai, "Hill Giant"), "cast Hill Giant")
	assert_eq(int(battery.counters.get("charge", 0)), 0)


func test_the_counters_pay_part_of_a_cast_and_the_rest_stays() -> void:
	# Two Mountains, a battery with three: {3}{R} spends one counter.
	var ai := _ai()
	var battery := put_battlefield(0, "Red Mana Battery")
	battery.counters["charge"] = 3
	_lands(0, "Mountain", 2)
	give_hand(0, "Hill Giant")
	assert_eq(_act_until(ai, "Hill Giant"), "cast Hill Giant")
	resolve_stack()
	assert_eq(int(battery.counters.get("charge", 0)), 2)
	assert_eq(_tapped(0, "Mountain"), 2)
	assert_eq(g.players[0].mana_pool.total(), 0)


func test_a_counter_is_spent_for_the_card_after() -> void:
	# Three Mountains and a battery with two: the Giant ({3}{R}) and the
	# Raiders ({R}) both, the battery spending one counter so that a
	# Mountain is left for the Raiders.
	var ai := _ai()
	var battery := put_battlefield(0, "Red Mana Battery")
	battery.counters["charge"] = 2
	_lands(0, "Mountain", 3)
	var giant := give_hand(0, "Hill Giant")
	var raiders := give_hand(0, "Mons's Goblin Raiders")
	var lines := _lines(ai)
	resolve_stack()
	assert_eq(giant.zone, Mtg.Zone.BATTLEFIELD, str(lines))
	assert_eq(raiders.zone, Mtg.Zone.BATTLEFIELD, str(lines))
	assert_eq(int(battery.counters.get("charge", 0)), 1)
	assert_eq(g.players[0].mana_pool.total(), 0)


func test_an_x_spell_takes_the_store() -> void:
	# Fireball: the Mountain's {R} and the battery's three are X = 3.
	var ai := _ai()
	var battery := put_battlefield(0, "Red Mana Battery")
	battery.counters["charge"] = 2
	put_battlefield(0, "Mountain")
	g.players[1].life = 3
	give_hand(0, "Fireball")
	assert_eq(_act_until(ai, "Fireball"), "cast Fireball")
	resolve_stack()
	assert_true(g.game_over, "three to the face")
	assert_eq(int(battery.counters.get("charge", 0)), 0)


# ------------------------------------------------------------ storage lands --

func test_a_storage_land_stays_tapped_to_bank() -> void:
	_ai()
	var hold := put_battlefield(0, "Dwarven Hold")
	hold.counters["storage"] = 2
	_lands(0, "Mountain", 2)
	advance_to_next_turn()   # theirs
	advance_to_next_turn()   # ours: the untap step asks, the upkeep banks
	assert_eq(g.active_player, 0)
	assert_true(hold.tapped, "nothing in hand wants the stock: it banks")
	assert_eq(int(hold.counters.get("storage", 0)), 3)


func test_null_arm_a_storage_land_untaps_at_two_on_the_hint() -> void:
	_ai(false)
	var hold := put_battlefield(0, "Dwarven Hold")
	hold.counters["storage"] = 2
	_lands(0, "Mountain", 2)
	advance_to_next_turn()
	advance_to_next_turn()
	assert_false(hold.tapped, "the engine's hint: untap at two")
	assert_eq(int(hold.counters.get("storage", 0)), 2)


func test_the_storage_switch_alone_keeps_the_hint_and_the_old_payment() -> void:
	# banks_mana on, banks_storage off: the Hold untaps at two on the hint,
	# and a payment through it spends every counter, as before.
	var ai := _ai()
	ai.profile.banks_storage = false
	var hold := put_battlefield(0, "Dwarven Hold")
	hold.counters["storage"] = 2
	_lands(0, "Mountain", 2)
	advance_to_next_turn()
	advance_to_next_turn()
	assert_false(hold.tapped, "the engine's hint: untap at two")
	give_hand(0, "Mons's Goblin Raiders")
	for land in g.players[0].battlefield:
		if land.data.card_name == "Mountain":
			g.tap_permanent(land)   # the Hold alone pays the {R}
	assert_eq(_act_until(ai, "Raiders"), "cast Mons's Goblin Raiders")
	assert_eq(int(hold.counters.get("storage", 0)), 0, "every counter, as before")


func test_a_storage_land_untaps_when_its_stock_casts_a_card() -> void:
	_ai()
	var hold := put_battlefield(0, "Dwarven Hold")
	hold.counters["storage"] = 2
	_lands(0, "Mountain", 2)
	give_hand(0, "Hill Giant")   # four: two Mountains and the stock of two
	advance_to_next_turn()
	advance_to_next_turn()
	assert_eq(g.active_player, 0)
	assert_false(hold.tapped, "the stock casts the Giant this turn")
	assert_eq(int(hold.counters.get("storage", 0)), 2)


func test_a_storage_land_untaps_for_two_cards_the_lands_cannot_both_pay() -> void:
	_ai()
	var hold := put_battlefield(0, "Dwarven Hold")
	hold.counters["storage"] = 2
	_lands(0, "Mountain", 4)
	give_hand(0, "Gray Ogre")
	give_hand(0, "Gray Ogre")   # six: four Mountains and the stock of two
	advance_to_next_turn()
	advance_to_next_turn()
	assert_false(hold.tapped)


func test_a_storage_land_banks_when_the_lands_pay_the_whole_hand() -> void:
	_ai()
	var hold := put_battlefield(0, "Dwarven Hold")
	hold.counters["storage"] = 2
	_lands(0, "Mountain", 4)
	give_hand(0, "Gray Ogre")
	advance_to_next_turn()
	advance_to_next_turn()
	assert_true(hold.tapped, "the Mountains pay the Ogre: the stock waits")
	assert_eq(int(hold.counters.get("storage", 0)), 3)


func test_a_storage_land_with_a_small_stock_keeps_banking_for_a_big_card() -> void:
	_ai()
	var hold := put_battlefield(0, "Dwarven Hold")
	hold.counters["storage"] = 1
	_lands(0, "Mountain", 2)
	give_hand(0, "Shivan Dragon")   # six: two Mountains and one counter are three
	advance_to_next_turn()
	advance_to_next_turn()
	assert_true(hold.tapped)
	assert_eq(int(hold.counters.get("storage", 0)), 2)


func test_a_storage_land_left_standing_is_tapped_for_nothing_at_their_end_step() -> void:
	var ai := _ai()
	var hold := put_battlefield(0, "Dwarven Hold")
	g.untap_permanent(hold)
	hold.counters["storage"] = 1
	_their_end_step()
	var lines := _lines(ai)
	assert_true(lines.has("banks Dwarven Hold"), str(lines))
	assert_true(hold.tapped)
	assert_eq(int(hold.counters.get("storage", 0)), 1, "no counter spent")
	assert_eq(g.players[0].mana_pool.total(), 0, "nothing made")


func test_null_arm_a_standing_storage_land_is_left_alone() -> void:
	var ai := _ai(false)
	var hold := put_battlefield(0, "Dwarven Hold")
	g.untap_permanent(hold)
	hold.counters["storage"] = 1
	_their_end_step()
	_lines(ai)
	assert_false(hold.tapped)


func test_no_banking_while_a_land_tapped_for_mana_hurts() -> void:
	var ai := _ai()
	put_battlefield(1, "Manabarbs")
	var hold := put_battlefield(0, "Dwarven Hold")
	g.untap_permanent(hold)
	hold.counters["storage"] = 1
	_their_end_step()
	var lines := _lines(ai)
	assert_false(lines.has("banks Dwarven Hold"), str(lines))
	assert_false(hold.tapped)
	assert_eq(g.players[0].life, 20)


func test_a_storage_land_spends_the_fewest_counters() -> void:
	# A Mountain and a Hold with three pay {2}{R} with two counters.
	var ai := _ai()
	var hold := put_battlefield(0, "Dwarven Hold")
	g.untap_permanent(hold)
	hold.counters["storage"] = 3
	put_battlefield(0, "Mountain")
	give_hand(0, "Gray Ogre")
	assert_eq(_act_until(ai, "Gray Ogre"), "cast Gray Ogre")
	resolve_stack()
	assert_eq(int(hold.counters.get("storage", 0)), 1)
	assert_eq(_tapped(0, "Mountain"), 1)
	assert_eq(g.players[0].mana_pool.total(), 0)


func test_the_untap_answer_reads_no_hidden_card() -> void:
	for their_card in ["Lightning Bolt", "Shivan Dragon"]:
		before_each()
		_ai()
		var hold := put_battlefield(0, "Dwarven Hold")
		hold.counters["storage"] = 2
		_lands(0, "Mountain", 2)
		give_hand(1, their_card)
		advance_to_next_turn()
		advance_to_next_turn()
		assert_true(hold.tapped, their_card)


# --------------------------------------------------------------- North Star --

func test_north_star_is_activated_for_a_card_only_it_pays() -> void:
	var ai := _ai()
	var star := put_battlefield(0, "North Star")
	_lands(0, "Forest", 8)
	var giant := give_hand(0, "Hill Giant")   # {3}{R}: four for the Star, four for the Giant
	var lines := _lines(ai)
	assert_eq(lines[0], "activated North Star", str(lines))
	assert_true(lines.has("cast Hill Giant"), str(lines))
	resolve_stack()
	assert_true(star.tapped)
	assert_eq(giant.zone, Mtg.Zone.BATTLEFIELD)
	assert_eq(g.players[0].any_color_spells, 0, "the charge was spent on the Giant")


func test_null_arm_north_star_is_never_activated() -> void:
	var ai := _ai(true, false)
	var star := put_battlefield(0, "North Star")
	_lands(0, "Forest", 8)
	var giant := give_hand(0, "Hill Giant")
	_lines(ai)
	assert_false(star.tapped)
	assert_eq(giant.zone, Mtg.Zone.HAND)


func test_north_star_waits_when_the_mana_does_not_reach() -> void:
	var ai := _ai()
	var star := put_battlefield(0, "North Star")
	_lands(0, "Forest", 7)
	give_hand(0, "Hill Giant")   # eight wanted
	_lines(ai)
	assert_false(star.tapped)


func test_north_star_is_not_activated_for_a_card_the_lands_pay() -> void:
	var ai := _ai()
	var star := put_battlefield(0, "North Star")
	_lands(0, "Forest", 8)
	give_hand(0, "Grizzly Bears")
	var lines := _lines(ai)
	assert_true(lines.has("cast Grizzly Bears"), str(lines))
	assert_false(star.tapped)


func test_north_star_goes_first_for_the_better_card() -> void:
	# Nine Forests: the Bears and nothing else, or the Star and the Angel.
	var ai := _ai()
	var star := put_battlefield(0, "North Star")
	_lands(0, "Forest", 9)
	var bears := give_hand(0, "Grizzly Bears")
	var angel := give_hand(0, "Serra Angel")
	var lines := _lines(ai)
	assert_eq(lines[0], "activated North Star", str(lines))
	resolve_stack()
	assert_true(star.tapped)
	assert_eq(angel.zone, Mtg.Zone.BATTLEFIELD, str(lines))
	assert_eq(bears.zone, Mtg.Zone.HAND)


func test_north_star_after_the_better_plain_cast_with_the_mana_left() -> void:
	# Eleven Forests: the Wurm first (the lands pay it, and it is worth more
	# than the Raiders), then the Star and the Raiders from the five left.
	var ai := _ai()
	var star := put_battlefield(0, "North Star")
	_lands(0, "Forest", 11)
	var wurm := give_hand(0, "Craw Wurm")
	var raiders := give_hand(0, "Mons's Goblin Raiders")
	var lines := _lines(ai)
	assert_eq(lines[0], "cast Craw Wurm", str(lines))
	resolve_stack()
	assert_true(star.tapped, str(lines))
	assert_eq(wurm.zone, Mtg.Zone.BATTLEFIELD)
	assert_eq(raiders.zone, Mtg.Zone.BATTLEFIELD, str(lines))


func test_north_star_reads_no_hidden_card() -> void:
	for their_card in ["Lightning Bolt", "Counterspell"]:
		before_each()
		var ai := _ai()
		var star := put_battlefield(0, "North Star")
		_lands(0, "Forest", 8)
		var giant := give_hand(0, "Hill Giant")
		give_hand(1, their_card)
		_lines(ai)
		resolve_stack()
		assert_true(star.tapped, their_card)
		assert_eq(giant.zone, Mtg.Zone.BATTLEFIELD, their_card)


func test_a_look_ahead_that_casts_with_the_charge_gives_it_back() -> void:
	# The turn search tries a cast on the journal and undoes it: the charge
	# the cast spent must come back, or the real cast after it cannot pay.
	advance_to_step(Mtg.Step.MAIN1)
	var star := put_battlefield(0, "North Star")
	_lands(0, "Forest", 9)
	var angel := give_hand(0, "Serra Angel")
	add_mana(0, Mtg.ManaColor.C, 4)
	assert_ok(g.activate_ability(0, star, 0, []))
	resolve_stack()
	assert_eq(g.players[0].any_color_spells, 1)
	var mark := g.make_mark()
	ManaPlanner.plan_and_pay(g, 0, angel.data.cost, 0, g.mana_usage_keys(angel.data, angel))
	assert_ok(g.cast_spell(0, angel, []))
	assert_eq(g.players[0].any_color_spells, 0, "the cast spent the charge")
	g.unmake_to(mark)
	g.end_search()
	assert_eq(g.players[0].any_color_spells, 1, "undone, the charge is back")
	assert_eq(angel.zone, Mtg.Zone.HAND)
