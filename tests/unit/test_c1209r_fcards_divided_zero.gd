extends GameTest
## Rules campaign 2026-12-09 (fcards, R2 c) — "X DAMAGE DIVIDED AS YOU
## CHOOSE AMONG ANY NUMBER OF TARGET ..." AT X = 0. "Any number" includes
## zero (CR 601.2c), and every target of a division must receive at least 1
## of it (CR 601.2d): with nothing to divide no target can be chosen at all,
## and the spell is cast with none. Rock Slide at X = 0 used to be refused
## ("needs 1 target(s)"); with X above 0 a target is still needed.


func before_each() -> void:
	CardPacks.set_enabled("pack-8", true)
	CardPacks.set_enabled("pack-9", true)
	CardRegistry.ensure_loaded()
	super()
	advance_to_step(Mtg.Step.MAIN1)


func after_each() -> void:
	g = null
	for id in CardPacks.available_ids(): CardPacks.set_enabled(id, false)


func _slide_effect() -> EffectBase:
	return CardRegistry.get_card("Rock Slide").spell_effects[0]


func test_the_range_at_x_zero_is_no_target_at_all() -> void:
	var slide := _slide_effect()
	assert_eq(slide.target_range(0), Vector2i(0, 0), "nothing to divide: no target (CR 601.2d)")
	assert_eq(slide.target_range(3), Vector2i(1, -1), "X above 0: one or more, as before")
	var thunder: EffectBase = CardRegistry.get_card("Rolling Thunder").spell_effects[0]
	assert_eq(thunder.target_range(0), Vector2i(0, 0))
	var pyro: EffectBase = CardRegistry.get_card("Pyrotechnics").spell_effects[0]
	assert_eq(pyro.target_range(0), Vector2i(1, -1), "a fixed total is never zero")


func test_rock_slide_for_zero_with_no_target_is_cast_and_resolves() -> void:
	var slide := give_hand(0, "Rock Slide")
	add_mana(0, Mtg.ManaColor.R)
	g.priority_player = 0
	assert_ok(g.cast_spell(0, slide, [], 0))
	assert_eq(g.stack.size(), 1, "on the stack with no target")
	resolve_stack()
	assert_eq(slide.zone, Mtg.Zone.GRAVEYARD, "resolved (no target, nothing to fizzle)")


func test_rock_slide_for_zero_cannot_name_a_target() -> void:
	var bear := put_battlefield(0, "Grizzly Bears")
	advance_to_step(Mtg.Step.DECLARE_ATTACKERS)
	assert_ok(g.declare_attackers(0, [bear.id]))
	resolve_stack()
	var slide := give_hand(0, "Rock Slide")
	add_mana(0, Mtg.ManaColor.R)
	g.priority_player = 0
	assert_refused(g.cast_spell(0, slide, [TargetRef.card(bear)], 0))
	assert_eq(slide.zone, Mtg.Zone.HAND)


func test_rock_slide_above_zero_still_needs_a_target() -> void:
	var slide := give_hand(0, "Rock Slide")
	add_mana(0, Mtg.ManaColor.R)
	add_mana(0, Mtg.ManaColor.C, 2)
	g.priority_player = 0
	assert_refused(g.cast_spell(0, slide, [], 2), "needs 1 target")
	assert_eq(slide.zone, Mtg.Zone.HAND)


func test_rolling_thunder_for_zero_with_no_target_is_cast() -> void:
	var thunder := give_hand(0, "Rolling Thunder")
	add_mana(0, Mtg.ManaColor.R, 2)
	g.priority_player = 0
	assert_ok(g.cast_spell(0, thunder, [], 0))
	resolve_stack()
	assert_eq(thunder.zone, Mtg.Zone.GRAVEYARD)
