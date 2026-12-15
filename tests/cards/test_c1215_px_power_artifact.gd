extends GameTest
## POWER ARTIFACT AND AN {X} IN THE COST (campaign 2026-12-15).
##
## "Enchanted artifact's activated abilities cost {2} less to activate. This
## effect can't reduce the mana in that cost to less than one mana."
##
## The reduction comes off the TOTAL cost, and an {X} is part of it (CR
## 601.2f, 602.2b): Aladdin's Lamp's "{X}, {T}" for X = 4 costs {2} under the
## Aura. The card rewrote its host's abilities with cheaper copies, which can
## only cheapen the generic mana PRINTED in a cost — "{X}" prints none — so
## an {X} ability paid full price (the X probe: two Islands, every bound said
## X = 2). Such an ability is now left as printed and reduced as it is paid,
## with the X counted and the same floor of one mana.


func _enchant(host: CardInstance) -> CardInstance:
	var aura := give_hand(0, "Power Artifact")
	g.attach_aura_from_anywhere(aura, host, 0)
	g.recalculate()
	return aura


func _owed(source: CardInstance, index: int, x: int) -> int:
	var bill := g.ability_payment(0, source, index, x)
	return (bill["cost"] as ManaCost).mana_value() + int(bill["extra"])


func test_the_reduction_counts_the_x() -> void:
	var lamp := put_battlefield(0, "Aladdin's Lamp")
	_enchant(lamp)
	assert_eq(_owed(lamp, 0, 4), 2, "X = 4 less {2}")
	assert_eq(_owed(lamp, 0, 3), 1, "X = 3 less {2}")
	assert_eq(_owed(lamp, 0, 7), 5)


func test_never_below_one_mana() -> void:
	var lamp := put_battlefield(0, "Aladdin's Lamp")
	_enchant(lamp)
	assert_eq(_owed(lamp, 0, 2), 1, "X = 2 less {2} would be nothing: the floor is one mana")
	assert_eq(_owed(lamp, 0, 1), 1, "X = 1 is already at the floor")


func test_without_the_aura_the_x_is_paid_in_full() -> void:
	var lamp := put_battlefield(0, "Aladdin's Lamp")
	assert_eq(_owed(lamp, 0, 4), 4)


func test_another_artifacts_x_is_untouched() -> void:
	var lamp := put_battlefield(0, "Aladdin's Lamp")
	var other := put_battlefield(0, "Aladdin's Lamp")
	_enchant(lamp)
	assert_eq(_owed(other, 0, 4), 4, "only the enchanted artifact's abilities")


func test_two_islands_really_activate_the_lamp_for_four() -> void:
	var islands: Array = [put_battlefield(0, "Island"), put_battlefield(0, "Island")]
	var lamp := put_battlefield(0, "Aladdin's Lamp")
	_enchant(lamp)
	advance_to_step(Mtg.Step.MAIN1)
	assert_eq(g.max_x(0, lamp, 0), 4, "the X window's bound: two mana pay X = 4")
	for island in islands:
		assert_ok(g.tap_for_mana(0, island))
	assert_ok(g.activate_ability(0, lamp, 0, [], 4))
	assert_eq(g.stack.back().x_value, 4)
	assert_eq(g.players[0].mana_pool.total(), 0, "both Islands' mana was spent")


func test_five_is_one_too_many_for_two_islands() -> void:
	var islands: Array = [put_battlefield(0, "Island"), put_battlefield(0, "Island")]
	var lamp := put_battlefield(0, "Aladdin's Lamp")
	_enchant(lamp)
	advance_to_step(Mtg.Step.MAIN1)
	for island in islands:
		assert_ok(g.tap_for_mana(0, island))
	assert_true(MtgGame.is_unpaid_refusal(g.activate_ability(0, lamp, 0, [], 5)))


func test_candelabra_untaps_four_lands_for_two() -> void:
	# The other {X}, {T} artifact of the 1997 pool.
	var candelabra := put_battlefield(0, "Candelabra of Tawnos")
	_enchant(candelabra)
	assert_eq(_owed(candelabra, 0, 4), 2)
	assert_eq(_owed(candelabra, 0, 1), 1)


func test_a_printed_cost_is_still_rewritten() -> void:
	# What the Aura always did, unchanged: Basalt Monolith's "{3}: Untap" is
	# {1} on the card itself, and is not reduced a second time when paid.
	var monolith := put_battlefield(0, "Basalt Monolith")
	_enchant(monolith)
	assert_eq(monolith.cur_activated_abilities[0].cost.generic, 1, "{3} became {1}")
	assert_eq(_owed(monolith, 0, 0), 1, "and {1} is what is paid")


func test_the_x_ability_keeps_its_printed_cost_on_the_card() -> void:
	var lamp := put_battlefield(0, "Aladdin's Lamp")
	_enchant(lamp)
	assert_true(lamp.cur_activated_abilities[0].cost.has_x, "still {X}, {T}")
	assert_eq(lamp.cur_activated_abilities[0].cost.generic, 0)


func test_the_reduction_leaves_with_the_aura() -> void:
	var lamp := put_battlefield(0, "Aladdin's Lamp")
	var aura := _enchant(lamp)
	assert_eq(_owed(lamp, 0, 4), 2)
	g.destroy(aura)
	g.recalculate()
	assert_eq(_owed(lamp, 0, 4), 4)
