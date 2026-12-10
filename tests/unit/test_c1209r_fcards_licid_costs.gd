extends GameTest
## Rules campaign 2026-12-09 (fcards, R2 a) — EACH LICID EFFECT KEEPS ITS OWN
## END COST (CR 116.2c). "You may pay {end} to end this effect" is part of
## the ability whose resolution made the effect, so two effects on one object
## from two DIFFERENT licid abilities — the licid untapped in response and its
## text changed by a copy between the activations — are ended by two
## different costs. One row per different cost; a row ends an effect of its
## own cost, and a stale row never ends another.


## A 2/2 licid: "{cost}, {T}: become an Aura ... You may pay {end} to end
## this effect." — Enraging Licid's shape, in [param color].
static func _licid(card_name: String, cost: String) -> CardData:
	return CardData.new(card_name, "{1}" + cost, Mtg.CardType.CREATURE).pt(2, 2) \
		.with_subtypes(["licid"]).as_licid(cost, cost)


func _rows(pid: int, licid: CardInstance) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for row in g.special_actions(pid):
		if String(row["kind"]) == "licid_end" and int(row["id"]) == licid.id:
			out.append(row)
	return out


func _costs(pid: int, licid: CardInstance) -> Array:
	var out: Array = []
	for row in _rows(pid, licid):
		out.append(str(row["cost"]))
	out.sort()
	return out


func _row_costing(pid: int, licid: CardInstance, cost: String) -> Dictionary:
	for row in _rows(pid, licid):
		if str(row["cost"]) == cost:
			return row
	return {}


## A red licid activated at [param host], untapped in response, turned into
## a WHITE licid by a copy and activated again: two effects, {W} and {R}.
func _two_effects(host: CardInstance) -> CardInstance:
	advance_to_step(Mtg.Step.MAIN1)
	var licid := put_synthetic(0, _licid("Red Licid", "{R}"))
	add_mana(0, Mtg.ManaColor.R)
	g.priority_player = 0
	assert_ok(g.activate_ability(0, licid, 0, [TargetRef.card(host)]))
	g.untap_permanent(licid)
	g.become_copy(licid, _licid("White Licid", "{W}"))
	assert_eq(licid.data.card_name, "White Licid", "precondition: the copy")
	add_mana(0, Mtg.ManaColor.W)
	g.priority_player = 0
	assert_ok(g.activate_ability(0, licid, 0, [TargetRef.card(host)]))
	resolve_stack()
	assert_true(g.is_licid_aura(licid), "precondition: an Aura")
	assert_eq(int(licid.memory.get("licid_effects", 0)), 2, "precondition: two effects")
	return licid


func test_each_effect_offers_its_own_end_cost() -> void:
	var bear := put_battlefield(0, "Grizzly Bears")
	var licid := _two_effects(bear)
	assert_eq(_costs(0, licid), ["{R}", "{W}"], "one row per effect's cost")
	for row in _rows(0, licid):
		assert_eq(String(row["label"]), "Pay %s: end White Licid's effect" % str(row["cost"]))


func test_the_red_row_is_paid_in_red_and_ends_the_red_effect() -> void:
	var bear := put_battlefield(0, "Grizzly Bears")
	var licid := _two_effects(bear)
	var red := _row_costing(0, licid, "{R}")
	assert_refused(g.special_action_refusal(0, red), "not enough mana")
	add_mana(0, Mtg.ManaColor.W)
	assert_refused(g.take_special_action(0, red), "not enough mana to pay {R}")
	assert_true(g.is_licid_aura(licid), "white mana does not pay the red effect")
	g.players[0].mana_pool.clear()
	add_mana(0, Mtg.ManaColor.R)
	assert_eq(g.special_action_refusal(0, red), "")
	assert_ok(g.take_special_action(0, red))
	assert_true(g.is_licid_aura(licid), "the white effect still applies")
	assert_eq(_costs(0, licid), ["{W}"], "only the white effect is left to end")
	assert_refused(g.take_special_action(0, red), "no longer available")
	add_mana(0, Mtg.ManaColor.W)
	assert_ok(g.take_special_action(0, _row_costing(0, licid, "{W}")))
	assert_true(licid.is_creature(), "both ended: a creature again")
	assert_eq(licid.attached_to, -1)
	assert_true(_rows(0, licid).is_empty())


func test_the_door_without_a_cost_ends_the_first_effect() -> void:
	# MtgGame.end_licid_effect as every caller before this used it (the
	# AI's take_special by kind and id): the first effect's cost.
	var bear := put_battlefield(0, "Grizzly Bears")
	var licid := _two_effects(bear)
	var first: String = str(_rows(0, licid)[0]["cost"])
	add_mana(0, Mtg.ManaColor.R)
	add_mana(0, Mtg.ManaColor.W)
	g.priority_player = 0
	assert_ok(g.end_licid_effect(0, licid))
	assert_eq(_costs(0, licid).size(), 1)
	assert_false(_costs(0, licid).has(first), "the first row's effect ended")


func test_two_effects_of_one_cost_are_one_row() -> void:
	advance_to_step(Mtg.Step.MAIN1)
	var bear := put_battlefield(0, "Grizzly Bears")
	var licid := put_synthetic(0, _licid("Red Licid", "{R}"))
	add_mana(0, Mtg.ManaColor.R, 2)
	g.priority_player = 0
	assert_ok(g.activate_ability(0, licid, 0, [TargetRef.card(bear)]))
	g.untap_permanent(licid)
	assert_ok(g.activate_ability(0, licid, 0, [TargetRef.card(bear)]))
	resolve_stack()
	assert_eq(int(licid.memory.get("licid_effects", 0)), 2)
	assert_eq(_costs(0, licid), ["{R}"], "the same cost: one row")
	add_mana(0, Mtg.ManaColor.R)
	assert_ok(g.take_special_action(0, _rows(0, licid)[0]))
	assert_eq(_costs(0, licid), ["{R}"], "one effect left, still {R}")
	add_mana(0, Mtg.ManaColor.R)
	assert_ok(g.take_special_action(0, _rows(0, licid)[0]))
	assert_true(licid.is_creature())


func test_the_costs_survive_a_search_rewind() -> void:
	var bear := put_battlefield(0, "Grizzly Bears")
	var licid := _two_effects(bear)
	var mark := g.make_mark()
	add_mana(0, Mtg.ManaColor.R)
	assert_ok(g.take_special_action(0, _row_costing(0, licid, "{R}")))
	assert_eq(_costs(0, licid), ["{W}"])
	g.unmake_to(mark)
	g.end_search()
	assert_eq(_costs(0, licid), ["{R}", "{W}"], "the rewind gives both back")
