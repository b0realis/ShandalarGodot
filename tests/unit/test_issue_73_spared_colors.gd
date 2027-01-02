extends GameTest
## GITHUB ISSUE #73 (2027-01-01): *"the game used red mana for incolor when I
## had only red cards; and had a lot of green available mana in stock."* Where
## nobody is asked which mana pays a generic cost, the colors the payer's other
## cards need are spared ([method ManaPlanner.wanted_colors]): in the pool
## ([method ManaPool.pay]), and in the lands a person's automatic payment taps
## ([method ManaPlanner.spare_the_hand]).

const R := Mtg.ManaColor.R
const G := Mtg.ManaColor.G
const U := Mtg.ManaColor.U


func before_each() -> void:
	for id in ["pack-9", "pack-10"]:
		CardPacks.set_enabled(id, true)
	super.before_each()
	advance_to_step(Mtg.Step.MAIN1)


func after_each() -> void:
	super.after_each()
	for id in ["pack-9", "pack-10"]:
		CardPacks.set_enabled(id, false)


func _cast(card: CardInstance) -> void:
	assert_ok(g.cast_spell(0, card, []))
	while not g.stack.is_empty() and g.awaiting_choice == null:
		g.pass_priority(g.priority_player)


func _floating(color: int) -> int:
	return g.players[0].mana_pool.amount_of(color)


## Ten red and six green for {1}{R}{R}{R}, {3}{R} and two of {2}{R}{R}: sixteen
## mana, and every green one has to pay something generic.
func test_the_report_all_four_spells_are_cast() -> void:
	var hand: Array[CardInstance] = []
	for card_name in ["Furnace of Rath", "Pandemonium", "Lightning Dragon", "Lightning Dragon"]:
		hand.append(give_hand(0, card_name))
	add_mana(0, R, 10)
	add_mana(0, G, 6)
	_cast(hand[0])
	assert_eq([_floating(R), _floating(G)], [7, 5], "the {1} was green")
	_cast(hand[1])
	assert_eq([_floating(R), _floating(G)], [6, 2])
	assert_ok(g.cast_spell(0, hand[2], []))
	assert_true(g.players[0].mana_pool.can_pay(hand[3].data.cost), "and the last one can be paid: %s" % g.players[0].mana_pool)


func test_what_no_card_needs_pays_first_and_the_rest_by_what_it_can_spare() -> void:
	# No other card: the most plentiful color, as ever.
	assert_eq(ManaPool._spend_first({R: 3, G: 2}, {}), R)
	assert_eq(ManaPool._spend_first({G: 2, R: 3}, {}), R)
	# A color nobody needs, however little of it.
	assert_eq(ManaPool._spend_first({R: 9, G: 1}, {R: 1}), G)
	# Both needed: the one with more to spare.
	assert_eq(ManaPool._spend_first({R: 3, G: 3}, {R: 3, G: 1}), G)
	assert_eq(ManaPool._spend_first({R: 0, G: 0}, {}), -1)
	# One at a time, so neither card is starved.
	var pool := ManaPool.new()
	pool.add(R, 3)
	pool.add(G, 3)
	pool.pay(ManaCost.parse("{4}"), 0, [], [], false,
		func(_avail: Dictionary, left: int) -> Dictionary:
			assert_eq(left, 2)
			return {R: 1, G: 1})
	assert_eq([pool.amount_of(R), pool.amount_of(G)], [1, 1])


func test_a_card_nobody_can_pay_holds_nothing_back() -> void:
	give_hand(0, "Lightning Bolt")
	give_hand(0, "Air Elemental")   # {3}{U}{U}
	var ring := give_hand(0, "Sol Ring")
	add_mana(0, U, 2)
	add_mana(0, R, 1)
	_cast(ring)
	assert_eq([_floating(R), _floating(U)], [1, 1], "the Bolt can still be cast")


func test_an_ability_on_the_table_needs_its_color_too() -> void:
	put_battlefield(0, "Lightning Dragon")
	var ring := give_hand(0, "Sol Ring")
	add_mana(0, R, 2)
	add_mana(0, G, 1)
	_cast(ring)
	assert_eq([_floating(R), _floating(G)], [2, 0])


func test_an_ability_and_a_cards_toll_spare_them_too() -> void:
	give_hand(0, "Lightning Bolt")
	var rod := put_battlefield(0, "Rod of Ruin")
	add_mana(0, R, 3)
	add_mana(0, G, 3)
	assert_ok(g.activate_ability(0, rod, 0, [TargetRef.player(1)]))
	assert_eq([_floating(R), _floating(G)], [3, 0])
	g.players[0].mana_pool.clear()
	add_mana(0, R, 2)
	add_mana(0, G, 1)
	assert_true(g.try_pay(0, ManaCost.parse("{1}")))
	assert_eq([_floating(R), _floating(G)], [2, 0])


# ------------------------------------------- the lands a payment taps --

func _tapped_for(cost: String, paying: CardInstance = null) -> Array:
	var out: Array = []
	var rows := ManaPlanner.spare_the_hand(g, 0, ManaPlanner.sources(g, 0), paying)
	for step in ManaPlanner.plan_from(rows, ManaCost.parse(cost), 0):
		out.append((step[0] as CardInstance).data.card_name)
	return out


func test_a_persons_payment_taps_the_land_the_hand_needs_least() -> void:
	put_battlefield(0, "Mountain")
	put_battlefield(0, "Mountain")
	put_battlefield(0, "Forest")
	var bolt := give_hand(0, "Lightning Bolt")
	assert_eq(_tapped_for("{1}"), ["Mountain"], "control: the computer keeps its measured order")
	g.set_agent(0, HumanAgent.new())
	assert_eq(_tapped_for("{1}"), ["Forest"])
	assert_eq(_tapped_for("{1}", bolt), ["Mountain"], "the spell being paid for is not waiting for it")
	assert_eq(_tapped_for("{R}"), ["Mountain"])
	assert_eq(_tapped_for("{2}").count("Forest"), 1)


func test_a_dual_land_of_other_colors_goes_before_the_hands_basic() -> void:
	g.set_agent(0, HumanAgent.new())
	put_battlefield(0, "Mountain")
	put_battlefield(0, "Tropical Island")
	assert_eq(_tapped_for("{1}"), ["Mountain"], "control: an empty hand, the basic before the dual")
	give_hand(0, "Lightning Bolt")
	assert_eq(_tapped_for("{1}"), ["Tropical Island"])
	give_hand(0, "Counterspell")
	assert_eq(_tapped_for("{1}"), ["Mountain"], "both are needed: the basic again")


func test_every_payment_of_a_persons_reads_it() -> void:
	g.set_agent(0, HumanAgent.new())
	give_hand(0, "Lightning Bolt")
	var mountain := put_battlefield(0, "Mountain")
	var forest := put_battlefield(0, "Forest")
	assert_true(ManaPlanner.plan_and_pay(g, 0, ManaCost.parse("{1}")))
	assert_eq([mountain.tapped, forest.tapped], [false, true])
	forest.tapped = false
	g.players[0].mana_pool.clear()
	assert_true(g.try_pay(0, ManaCost.parse("{1}")), "an upkeep, an echo")
	assert_eq([mountain.tapped, forest.tapped], [false, true])


func test_pain_and_what_stays_tapped_still_come_last() -> void:
	g.set_agent(0, HumanAgent.new())
	give_hand(0, "Lightning Bolt")
	put_battlefield(0, "Mountain")
	put_battlefield(0, "Mana Vault")
	assert_eq(_tapped_for("{1}"), ["Mountain"])
