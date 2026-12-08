extends GameTest
## GITHUB ISSUE #24 — "Cannot manually pay for spells" — the pool's half.
##
## A player who chooses the mana by hand (Options › Choose mana by hand, or
## Shift+click) gives a waiting cast its floating mana one colour at a time.
## The mana not yet given waits SET ASIDE in the pool ([constant
## ManaPool.ASIDE]): no payment can reach it, every total still counts it
## (the readouts, mana burn), the step's end still empties it, and the
## search journal and the pre-flight snapshot carry it, because it lives
## inside the restricted pool they already save.


func _pool() -> ManaPool:
	return g.players[0].mana_pool


func _bill(text: String) -> ManaCost:
	return ManaCost.parse(text)


func test_mana_set_aside_pays_nothing_but_still_counts() -> void:
	var pool := _pool()
	pool.add(Mtg.ManaColor.B, 3)
	pool.set_aside_all()
	assert_false(pool.can_pay(_bill("{B}"), 0, ["spell"]), "aside mana pays nothing")
	assert_eq(pool.amount_of(Mtg.ManaColor.B), 0)
	assert_eq(pool.aside_of(Mtg.ManaColor.B), 3)
	assert_eq(pool.total_of(Mtg.ManaColor.B), 3, "the readout still counts it")
	assert_eq(pool.total(), 3, "and so does mana burn")
	assert_true(pool.has_aside())


func test_take_back_gives_one_mana_of_a_colour() -> void:
	var pool := _pool()
	pool.add(Mtg.ManaColor.B, 3)
	pool.add(Mtg.ManaColor.U, 1)
	pool.set_aside_all()
	assert_true(pool.take_back(Mtg.ManaColor.B, ["spell"]))
	assert_eq(pool.amount_of(Mtg.ManaColor.B), 1)
	assert_eq(pool.aside_of(Mtg.ManaColor.B), 2)
	assert_true(pool.can_pay(_bill("{B}"), 0, ["spell"]))
	assert_false(pool.take_back(Mtg.ManaColor.G, ["spell"]), "no green waits")
	assert_eq(pool.total(), 4, "nothing made, nothing lost")


func test_restricted_mana_waits_under_its_own_key() -> void:
	var pool := _pool()
	pool.add_restricted(Mtg.ManaColor.C, 3, "artifact")
	pool.set_aside_all()
	assert_eq(pool.restricted_total("artifact"), 0)
	assert_false(pool.take_back(Mtg.ManaColor.C, ["spell", "creature"]),
		"artifact mana cannot be given to a creature spell")
	assert_true(pool.take_back(Mtg.ManaColor.C, ["spell", "artifact"]))
	assert_eq(pool.restricted_total("artifact"), 1, "it came back as artifact mana")
	pool.return_aside()
	assert_eq(pool.restricted_total("artifact"), 3)
	assert_false(pool.has_aside())


func test_return_aside_puts_the_pool_back_as_it_was() -> void:
	var pool := _pool()
	pool.add(Mtg.ManaColor.B, 2)
	pool.add(Mtg.ManaColor.R, 1)
	pool.add_restricted(Mtg.ManaColor.C, 2, "artifact")
	pool.set_aside_all()
	pool.take_back(Mtg.ManaColor.R, ["spell"])
	pool.return_aside()
	assert_eq(pool.amount_of(Mtg.ManaColor.B), 2)
	assert_eq(pool.amount_of(Mtg.ManaColor.R), 1)
	assert_eq(pool.restricted_total("artifact"), 2)
	assert_eq(pool.total(), 5)
	assert_false(pool.has_aside())
	for key in pool._restricted:
		assert_false(ManaPool.is_aside_key(String(key)), "no aside bucket left behind")


func test_clear_empties_the_mana_set_aside_too() -> void:
	var pool := _pool()
	pool.add(Mtg.ManaColor.G, 2)
	pool.set_aside_all()
	pool.clear()
	assert_eq(pool.total(), 0)
	assert_eq(pool.aside_of(Mtg.ManaColor.G), 0)


func test_excess_goes_back_aside() -> void:
	# {1}{B}{B} from B, B, U, G: the two black pay the pips and one of the
	# others the generic; the fourth mana is no part of the payment.
	var pool := _pool()
	pool.add(Mtg.ManaColor.B, 2)
	pool.add(Mtg.ManaColor.U, 1)
	pool.add(Mtg.ManaColor.G, 1)
	pool.set_aside_excess(_bill("{1}{B}{B}"), 0, ["spell"])
	assert_eq(pool.amount_of(Mtg.ManaColor.B), 2)
	assert_eq(pool.amount_of(Mtg.ManaColor.U) + pool.amount_of(Mtg.ManaColor.G), 1)
	assert_eq(pool.aside_of(Mtg.ManaColor.U) + pool.aside_of(Mtg.ManaColor.G), 1)
	assert_true(pool.can_pay(_bill("{1}{B}{B}"), 0, ["spell"]))


func test_mana_the_bill_cannot_use_goes_aside() -> void:
	var pool := _pool()
	pool.add(Mtg.ManaColor.U, 1)
	pool.add_restricted(Mtg.ManaColor.C, 2, "artifact")
	pool.set_aside_excess(_bill("{B}"), 0, ["spell", "creature"])
	assert_eq(pool.amount_of(Mtg.ManaColor.U), 0, "blue pays no black pip")
	assert_eq(pool.aside_of(Mtg.ManaColor.U), 1)
	assert_eq(pool.restricted_total("artifact"), 0, "artifact mana pays no creature")
	assert_eq(pool.aside_of(Mtg.ManaColor.C), 2)


func test_a_spending_rule_leaves_the_pool_alone() -> void:
	# Celestial Dawn and its kind decide what pays what; the excess check
	# does not second-guess them.
	var pool := _pool()
	pool.add(Mtg.ManaColor.W, 2)
	pool.spend_as_any = Mtg.ManaColor.W
	pool.set_aside_excess(_bill("{B}"), 0, ["spell"])
	assert_eq(pool.amount_of(Mtg.ManaColor.W), 2)
	assert_false(pool.has_aside())


func test_the_planner_and_the_engine_never_spend_aside_mana() -> void:
	var specter := give_hand(0, "Hypnotic Specter")
	advance_to_step(Mtg.Step.MAIN1)
	add_mana(0, Mtg.ManaColor.B, 3)
	_pool().set_aside_all()
	for row in ManaPlanner.sources(g, 0):
		assert_false(row[0] == null and ManaPlanner.source_usable(row, ["spell"]),
			"no floating row the planner may spend")
	var err := g.cast_spell(0, specter)
	assert_true(MtgGame.is_unpaid_refusal(err), "refused as unpaid: %s" % err)
	_pool().take_back(Mtg.ManaColor.B, ["spell"])
	_pool().take_back(Mtg.ManaColor.B, ["spell"])
	_pool().take_back(Mtg.ManaColor.B, ["spell"])
	assert_ok(g.cast_spell(0, specter))


func test_a_search_rewinds_the_mana_set_aside() -> void:
	add_mana(0, Mtg.ManaColor.B, 2)
	_pool().set_aside_all()
	var mark := g.make_mark()
	_pool().clear()
	g.unmake_to(mark)
	g.end_search()
	assert_eq(_pool().aside_of(Mtg.ManaColor.B), 2, "the journal carried it")
