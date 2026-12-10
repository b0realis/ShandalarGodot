extends GameTest
## Rules campaign 2026-12-09 (fcards, R2 g) — HALL OF GEMSTONE AND
## CONTAMINATION ARE ORDERED BY THE LAND'S CONTROLLER (CR 616.1). Both
## replace the mana a land is tapped for: Contamination "produces {B} instead
## of any other type and amount", Hall of Gemstone "mana of the chosen color
## instead of any other color". In one order the land makes {B}, in the other
## one mana of Hall's colour — so the land offers both, one mana ability each,
## as it already did for Deep Water and Contamination, and the planner picks
## the one a bill needs: nobody is asked at a land tap. Contamination used to
## overwrite Hall's colour every time. A land that makes only colourless mana
## cannot have Hall apply first (CR 616.1f: it is not applicable to colourless
## mana), so under both it makes Hall's colour only. Deep Water and Hall are
## ordered the same way.

class ColorSeat extends DecisionAgent:
	var color := Mtg.ManaColor.G

	func answer_color(_game: MtgGame, _pid: int, _prompt: String, _hint: int) -> int:
		return color


func before_each() -> void:
	CardPacks.set_enabled("pack-8", true)
	CardPacks.set_enabled("pack-10", true)
	CardRegistry.ensure_loaded()
	super()
	g.set_agent(0, ColorSeat.new())
	g.set_agent(1, ColorSeat.new())
	put_battlefield(0, "Hall of Gemstone")
	advance_to_next_turn()   # seat 1's upkeep: green chosen, until end of turn
	assert_eq(g.active_player, 1)


func after_each() -> void:
	g = null
	for id in CardPacks.available_ids(): CardPacks.set_enabled(id, false)


static func _wastes() -> CardData:
	return CardData.new("Test Wastes", "", Mtg.CardType.LAND) \
		.mana(ManaAbility.new(Mtg.ManaColor.C, 1)).oracle("{T}: Add {C}.")


func _made(land: CardInstance) -> Array:
	var out: Array = []
	for ability in land.cur_mana_abilities:
		if not ability.taps_source: continue
		var row: Array = []
		for pair in ability.produces: row.append([int(pair[0]), int(pair[1])])
		out.append(row)
	return out


func test_hall_alone_recolours_as_before() -> void:
	var mountain := put_battlefield(1, "Mountain")
	g.recalculate()
	assert_eq(_made(mountain), [[[Mtg.ManaColor.G, 1]]])
	var wastes := put_synthetic(1, _wastes())
	g.recalculate()
	assert_eq(_made(wastes), [[[Mtg.ManaColor.C, 1]]], "colourless is no colour: left alone")


func test_with_contamination_a_land_offers_black_or_halls_colour() -> void:
	put_battlefield(0, "Contamination")
	var mountain := put_battlefield(1, "Mountain")
	g.recalculate()
	var made := _made(mountain)
	assert_eq(made.size(), 2, "one variant per order: " + str(made))
	assert_true(made.has([[Mtg.ManaColor.B, 1]]), "Hall, then Contamination")
	assert_true(made.has([[Mtg.ManaColor.G, 1]]), "Contamination, then Hall")
	var green := made.find([[Mtg.ManaColor.G, 1]])
	g.priority_player = 1
	assert_ok(g.tap_for_mana(1, mountain, green))
	assert_eq(g.players[1].mana_pool.amount_of(Mtg.ManaColor.G), 1)
	assert_eq(g.players[1].mana_pool.total(), 1, "one mana: Contamination's amount stands")


func test_the_planner_pays_either_colour_without_asking() -> void:
	put_battlefield(0, "Contamination")
	put_battlefield(1, "Forest")
	g.recalculate()
	assert_false(ManaPlanner.plan(g, 1, ManaCost.parse("{G}"), 0).is_empty(), "the green order")
	assert_false(ManaPlanner.plan(g, 1, ManaCost.parse("{B}"), 0).is_empty(), "the black order")
	assert_true(ManaPlanner.plan(g, 1, ManaCost.parse("{R}"), 0).is_empty(), "nothing else")


func test_a_colourless_land_under_both_makes_halls_colour_only() -> void:
	put_battlefield(0, "Contamination")
	var wastes := put_synthetic(1, _wastes())
	g.recalculate()
	assert_eq(_made(wastes), [[[Mtg.ManaColor.G, 1]]],
		"only Contamination applies at first; Hall then recolours its {B} (CR 616.1f)")


func test_a_karoo_under_both_offers_black_or_halls_colour_once() -> void:
	put_battlefield(0, "Contamination")
	var atoll := put_battlefield(1, "Coral Atoll")
	g.recalculate()
	var made := _made(atoll)
	assert_eq(made.size(), 2, str(made))
	assert_true(made.has([[Mtg.ManaColor.B, 1]]))
	assert_true(made.has([[Mtg.ManaColor.G, 1]]), "one mana, not {C}{G}: the amount is fixed")


func test_deep_water_and_hall_are_ordered_too() -> void:
	var island := put_battlefield(1, "Island")
	var deep := put_battlefield(1, "Deep Water")
	add_mana(1, Mtg.ManaColor.U)
	g.priority_player = 1
	assert_ok(g.activate_ability(1, deep, 0, []))
	resolve_stack()
	g.recalculate()
	var made := _made(island)
	assert_eq(made.size(), 2, str(made))
	assert_true(made.has([[Mtg.ManaColor.U, 1]]), "Hall, then Deep Water")
	assert_true(made.has([[Mtg.ManaColor.G, 1]]), "Deep Water, then Hall")
