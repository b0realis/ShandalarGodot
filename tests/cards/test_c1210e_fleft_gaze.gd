extends GameTest
## Rules-engine campaign 2026-12-10 (fleft): Dizzying Gaze's "enchanted
## creature" (cards/sets/exo/_auras.gd, GazeDamage).
##
## "{R}: Enchanted creature deals 1 damage to target creature with flying."
## The creature that deals the damage is read as the ability resolves (CR
## 608.2h): while the Aura is still the one that was activated, the creature
## it enchants NOW; once the Aura has left, the creature it enchanted as it
## last existed — and only while that is still the same object on the
## battlefield (CR 400.7). Until 2026-12-10 the activation's host was kept
## by its id alone: a host that died and came back, or one phased out with
## the Aura, still dealt the damage, and an Aura moved in response left the
## old host dealing it.

func before_each() -> void:
	CardPacks.set_enabled("pack-9", true)
	super()


func after_each() -> void:
	g = null
	CardPacks.set_enabled("pack-9", false)


## P0's Grizzly Bears wear a Dizzying Gaze; P1 has a flier of [param toughness].
## The Gaze's ability is activated at the flier and waits on the stack.
func _activated(toughness := 1) -> Dictionary:
	advance_to_step(Mtg.Step.MAIN1)
	var bear := put_battlefield(0, "Grizzly Bears")
	var gaze := give_hand(0, "Dizzying Gaze")
	add_mana(0, Mtg.ManaColor.R)
	assert_ok(g.cast_spell(0, gaze, [TargetRef.card(bear)]))
	resolve_stack()
	assert_eq(gaze.attached_to, bear.id)
	var bird := put_synthetic(1, CardData.new("Test Bird", "{U}", Mtg.CardType.CREATURE) \
		.pt(1, toughness).with_keywords([Mtg.Keyword.FLYING]))
	add_mana(0, Mtg.ManaColor.R)
	assert_ok(g.activate_ability(0, gaze, 0, [TargetRef.card(bird)]))
	assert_eq(g.stack.size(), 1)
	return {"bear": bear, "gaze": gaze, "bird": bird}


func test_the_enchanted_creature_deals_the_damage() -> void:
	var s := _activated()
	resolve_stack()
	assert_eq(s["bird"].zone, Mtg.Zone.GRAVEYARD)


func test_a_host_that_died_and_came_back_is_a_new_object() -> void:
	var s := _activated()
	var bear: CardInstance = s["bear"]
	g.destroy(bear)
	g.check_state_based_actions()
	assert_eq(s["gaze"].zone, Mtg.Zone.GRAVEYARD, "the Aura went with its host")
	g.reanimate(bear, 0)
	assert_eq(bear.zone, Mtg.Zone.BATTLEFIELD, "the same card, back as a new object")
	resolve_stack()
	assert_eq(s["bird"].zone, Mtg.Zone.BATTLEFIELD,
		"the creature that came back was never enchanted: it deals nothing")
	assert_eq(s["bird"].damage, 0)


func test_a_host_that_left_deals_nothing() -> void:
	var s := _activated()
	g.destroy(s["bear"])
	g.check_state_based_actions()
	resolve_stack()
	assert_eq(s["bird"].zone, Mtg.Zone.BATTLEFIELD,
		"the Aura's host left first, so the Aura enchanted nothing as it went (CR 704.5m)")


func test_a_phased_out_host_deals_nothing() -> void:
	var s := _activated()
	assert_true(g.phase_out(s["bear"]))
	assert_true(s["gaze"].phased_out, "the Aura phased out with it")
	resolve_stack()
	assert_eq(s["bird"].zone, Mtg.Zone.BATTLEFIELD,
		"a phased-out creature is treated as though it doesn't exist (CR 702.26b)")


func test_an_aura_moved_in_response_hands_the_damage_to_its_new_host() -> void:
	var s := _activated(2)
	var ogre := put_battlefield(0, "Gray Ogre")
	g.move_aura(s["gaze"], ogre)
	assert_eq(s["gaze"].attached_to, ogre.id)
	resolve_stack()
	var bird: CardInstance = s["bird"]
	assert_eq(bird.damage, 1)
	assert_true(bird.damaged_by_this_turn.has(ogre.id), "the creature it enchants now deals it")
	assert_false(bird.damaged_by_this_turn.has(s["bear"].id))


func test_the_host_still_deals_it_after_the_aura_alone_has_left() -> void:
	var s := _activated()
	g.destroy(s["gaze"])
	assert_eq(s["gaze"].zone, Mtg.Zone.GRAVEYARD)
	resolve_stack()
	assert_eq(s["bird"].zone, Mtg.Zone.GRAVEYARD,
		"the creature it enchanted as it last existed, still the same object (CR 608.2h)")
