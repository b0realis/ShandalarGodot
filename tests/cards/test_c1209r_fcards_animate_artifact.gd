extends GameTest
## Rules campaign 2026-12-09 (fcards, R2 b) — ANIMATE ARTIFACT'S SIZE GOES
## WHERE ITS TYPE WENT. "As long as enchanted artifact isn't a creature, it's
## an artifact creature with power and toughness each equal to its mana
## value" is ONE effect in two layers (CR 613.6): the creature type in layer
## 4, the size in 7b, on exactly the objects the layer-4 half applied to. An
## artifact that something ELSE made a creature — however long that lasts —
## gets neither half. The size half used to judge "a creature without this
## Aura" from the artifact's own types and until-end-of-turn animations only,
## so a longer animation (Xenic Poltergeist's "until your next upkeep") was
## overwritten by the Aura's newer 7b size.


func _enchant(pid: int, card_name: String, host: CardInstance) -> CardInstance:
	var aura := _make_instance(pid, card_name)
	g._put_on_battlefield(aura, pid, host)
	g.recalculate()
	return aura


## An animation of the Rod into a 1/5 lasting until [param lasts] — older
## than any Aura attached after it.
func _animate(rod: CardInstance, lasts: int) -> void:
	g.continuous.add_until_eot_animation(rod.id, Mtg.CardType.CREATURE, 1, 5, [],
		false, lasts, 0)
	g.recalculate()


func test_a_plain_artifact_is_animated_at_its_mana_value() -> void:
	var rod := put_battlefield(0, "Rod of Ruin")   # mana value 4
	_enchant(0, "Animate Artifact", rod)
	assert_true(rod.is_creature())
	assert_eq([rod.cur_power, rod.cur_toughness], [4, 4])


func test_an_artifact_animated_until_the_next_upkeep_keeps_its_own_size() -> void:
	var rod := put_battlefield(0, "Rod of Ruin")
	_animate(rod, ContinuousEffects.Duration.UNTIL_UPKEEP_OF)
	assert_eq([rod.cur_power, rod.cur_toughness], [1, 5], "precondition: the animation's 1/5")
	_enchant(0, "Animate Artifact", rod)
	assert_true(rod.is_creature())
	assert_eq([rod.cur_power, rod.cur_toughness], [1, 5],
		"already a creature: the Aura's size half applies to nothing (CR 613.6)")


func test_an_artifact_animated_for_good_keeps_its_own_size() -> void:
	var rod := put_battlefield(0, "Rod of Ruin")
	_animate(rod, ContinuousEffects.Duration.INDEFINITE)
	_enchant(0, "Animate Artifact", rod)
	assert_eq([rod.cur_power, rod.cur_toughness], [1, 5])


func test_an_artifact_animated_until_end_of_turn_keeps_its_own_size() -> void:
	# The case the old reading already had right — a control.
	var rod := put_battlefield(0, "Rod of Ruin")
	_animate(rod, ContinuousEffects.Duration.END_OF_TURN)
	_enchant(0, "Animate Artifact", rod)
	assert_eq([rod.cur_power, rod.cur_toughness], [1, 5])


func test_the_aura_takes_over_when_the_other_animation_ends() -> void:
	var rod := put_battlefield(0, "Rod of Ruin")
	_animate(rod, ContinuousEffects.Duration.END_OF_TURN)
	_enchant(0, "Animate Artifact", rod)
	assert_eq([rod.cur_power, rod.cur_toughness], [1, 5])
	advance_to_next_turn()
	assert_true(rod.is_creature(), "the Aura animates it now")
	assert_eq([rod.cur_power, rod.cur_toughness], [4, 4])


func test_xenic_poltergeist_then_animate_artifact_under_a_humility_between() -> void:
	# Poltergeist (oldest) sets 4/4 by its animation, Humility then 1/1; an
	# Animate Artifact attached last no longer sets the 4/4 again over it.
	CardPacks.set_enabled("pack-9", true)
	CardRegistry.ensure_loaded()
	advance_to_step(Mtg.Step.MAIN1)
	var rod := put_battlefield(0, "Rod of Ruin")
	var ghost := put_battlefield(0, "Xenic Poltergeist")
	g.priority_player = 0
	assert_ok(g.activate_ability(0, ghost, 0, [TargetRef.card(rod)]))
	resolve_stack()
	assert_true(rod.is_creature(), "precondition: the Poltergeist animated it")
	put_battlefield(1, "Humility")
	assert_eq([rod.cur_power, rod.cur_toughness], [1, 1], "precondition: humbled")
	_enchant(0, "Animate Artifact", rod)
	assert_eq([rod.cur_power, rod.cur_toughness], [1, 1],
		"the Aura animated nothing, so it sizes nothing")
	for id in CardPacks.available_ids(): CardPacks.set_enabled(id, false)


func test_both_halves_are_one_keyed_effect() -> void:
	var statics := CardRegistry.get_card("Animate Artifact").static_abilities
	assert_eq(statics.size(), 2)
	assert_ne(statics[0].part_key, &"", "CR 613.6: one effect, two layers")
	assert_eq(statics[0].part_key, statics[1].part_key)
