extends GameTest
## Campaign 2026-12-15 (pblock B1) — THE WHOLE-LINEUP QUESTION the duel
## screen's Done and the network referee ask before a block declaration is
## sent: [method CombatDeclaration.block_needs] (the count the plates and
## the Situation Bar show), [method CombatDeclaration.short_block_error]
## and [method CombatDeclaration.whole_block_refusal].
##
## Until this campaign every one of these rules reached a player only as
## `MtgGame.declare_blockers`' refusal after Done. The question must say
## the SAME sentence the declaration says, for each of them, and must ask
## nothing and declare nothing:
##  * "can't be blocked except by N or more creatures" — Goblin War Drums
##    (Pack 2), Gorilla Berserkers' three (Pack 5);
##  * Okk's companion and Mogg Flunkies' "can't block alone" (Packs 10, 9);
##  * "can't be blocked by more than one creature" — Stalking Tiger (Pack 6);
##  * Caverns of Despair's cap on blocking creatures;
##  * Lure, and a blocker under orders — Watchdog (Pack 9).

const CombatDeclaration := preload("res://engine/core/combat_declaration.gd")
const PACKS: Array[String] = ["pack-2", "pack-5", "pack-6", "pack-9", "pack-10"]
const G := Mtg.ManaColor.G


func before_all() -> void:
	for id in CardPacks.available_ids(): CardPacks.set_enabled(id, false)
	CardPacks.set_enabled_many(PACKS, true)


func after_all() -> void:
	for id in CardPacks.available_ids(): CardPacks.set_enabled(id, false)


func after_each() -> void:
	g = null


## Seat 0 attacks with [param attackers]; seat 1 is asked for its blocks.
func _attack(attackers: Array) -> void:
	var ids: Array = []
	for card: CardInstance in attackers: ids.append(card.id)
	advance_to_step(Mtg.Step.DECLARE_ATTACKERS)
	assert_ok(g.declare_attackers(0, ids))
	resolve_stack()
	advance_to_step(Mtg.Step.DECLARE_BLOCKERS)
	assert_true(g.awaiting_blockers, "control: seat 1 declares blockers")


## The question's answer for [param blocks] — and the declaration's own,
## which must be the same sentence and leave the declaration open.
func _both(blocks: Dictionary) -> String:
	var asked: String = CombatDeclaration.whole_block_refusal(g, 1, blocks)
	assert_true(g.awaiting_blockers, "the question declares nothing")
	assert_true(g.combat.blocks.is_empty(), "and writes no block")
	assert_null(g.awaiting_choice, "and asks nothing")
	if asked != "":
		assert_eq(g.declare_blockers(1, blocks), asked, "the declaration's own words")
		assert_true(g.awaiting_blockers, "a refusal changes nothing")
	return asked


# ============================================== the count (menace's rule) ==

func test_the_rows_count_each_attacker_that_needs_more_than_one() -> void:
	put_battlefield(0, "Goblin War Drums")
	var bear := put_battlefield(0, "Grizzly Bears")
	var ogre := put_battlefield(0, "Gray Ogre")
	var one := put_battlefield(1, "Hill Giant")
	var two := put_battlefield(1, "Craw Wurm")
	_attack([bear, ogre])
	assert_eq(CombatDeclaration.block_needs(g, {}), [[bear.id, 0, 2], [ogre.id, 0, 2]])
	assert_eq(CombatDeclaration.block_needs(g, {one.id: [bear.id]}),
		[[bear.id, 1, 2], [ogre.id, 0, 2]])
	# The single-id form every older caller writes counts too.
	assert_eq(CombatDeclaration.block_needs(g, {one.id: bear.id, two.id: [bear.id]}),
		[[bear.id, 2, 2], [ogre.id, 0, 2]])


func test_an_attacker_that_needs_one_has_no_row() -> void:
	var bear := put_battlefield(0, "Grizzly Bears")
	var one := put_battlefield(1, "Hill Giant")
	_attack([bear])
	assert_eq(CombatDeclaration.block_needs(g, {one.id: [bear.id]}), [])
	assert_eq(CombatDeclaration.short_block_error(g, {one.id: [bear.id]}), "")


func test_gorilla_berserkers_need_three() -> void:
	var apes := put_battlefield(0, "Gorilla Berserkers")
	var one := put_battlefield(1, "Hill Giant")
	var two := put_battlefield(1, "Craw Wurm")
	var three := put_battlefield(1, "Gray Ogre")
	_attack([apes])
	assert_eq(CombatDeclaration.block_needs(g, {one.id: [apes.id], two.id: [apes.id]}),
		[[apes.id, 2, 3]])
	assert_eq(_both({one.id: [apes.id], two.id: [apes.id]}),
		"Gorilla Berserkers must be blocked by at least 3 creatures")
	assert_eq(_both({one.id: [apes.id], two.id: [apes.id], three.id: [apes.id]}), "")


func test_a_short_block_is_refused_and_an_unblocked_attacker_is_not() -> void:
	put_battlefield(0, "Goblin War Drums")
	var bear := put_battlefield(0, "Grizzly Bears")
	var one := put_battlefield(1, "Hill Giant")
	var two := put_battlefield(1, "Craw Wurm")
	_attack([bear])
	assert_eq(_both({}), "", "leaving it unblocked is legal")
	assert_eq(_both({one.id: [bear.id]}), "Grizzly Bears must be blocked by at least 2 creatures")
	assert_eq(_both({one.id: [bear.id], two.id: [bear.id]}), "")
	assert_ok(g.declare_blockers(1, {one.id: [bear.id], two.id: [bear.id]}))
	assert_false(g.awaiting_blockers, "and two blockers are declared")


func test_a_face_down_attacker_is_not_named() -> void:
	put_battlefield(0, "Goblin War Drums")
	var bear := put_battlefield(0, "Grizzly Bears")
	var one := put_battlefield(1, "Hill Giant")
	_attack([bear])
	bear.face_down = true
	assert_eq(CombatDeclaration.short_block_error(g, {one.id: [bear.id]}),
		"a face-down creature must be blocked by at least 2 creatures")


# =============================================== the other whole-lineup rules ==

func test_okk_alone_is_answered() -> void:
	var raider := put_battlefield(0, "Hill Giant")
	var other := put_battlefield(0, "Gray Ogre")
	var okk := put_battlefield(1, "Okk")
	var wurm := put_battlefield(1, "Craw Wurm")
	_attack([raider, other])
	assert_eq(_both({okk.id: [raider.id]}),
		"Okk can't block unless a creature with greater power also blocks")
	assert_eq(_both({okk.id: [raider.id], wurm.id: [other.id]}), "")


func test_mogg_flunkies_alone_is_answered() -> void:
	var raider := put_battlefield(0, "Hill Giant")
	var flunkies := put_battlefield(1, "Mogg Flunkies")
	var bear := put_battlefield(1, "Grizzly Bears")
	_attack([raider])
	assert_eq(_both({flunkies.id: [raider.id]}), "Mogg Flunkies needs at least 2 blocking creatures")
	assert_eq(_both({flunkies.id: [raider.id], bear.id: [raider.id]}), "")


func test_no_more_than_one_blocker_is_answered() -> void:
	var tiger := put_battlefield(0, "Stalking Tiger")
	var one := put_battlefield(1, "Hill Giant")
	var two := put_battlefield(1, "Craw Wurm")
	_attack([tiger])
	assert_eq(_both({one.id: [tiger.id], two.id: [tiger.id]}),
		"Stalking Tiger can't be blocked by more than 1 creature(s)")
	assert_eq(_both({one.id: [tiger.id]}), "")


func test_caverns_of_despair_is_answered() -> void:
	put_battlefield(1, "Caverns of Despair")
	var a := put_battlefield(0, "Grizzly Bears")
	var b := put_battlefield(0, "Gray Ogre")
	var one := put_battlefield(1, "Craw Wurm")
	var two := put_battlefield(1, "Hurloon Minotaur")
	var three := put_battlefield(1, "Scryb Sprites")
	_attack([a, b])
	assert_eq(g.max_blockers, 2, "control: the Caverns' cap")
	assert_eq(_both({one.id: [a.id], two.id: [a.id], three.id: [b.id]}),
		"no more than 2 creatures can block each combat")
	assert_eq(_both({one.id: [a.id], two.id: [b.id]}), "")


func test_a_lure_left_unblocked_is_answered() -> void:
	var bear := put_battlefield(0, "Grizzly Bears")
	var giant := put_battlefield(0, "Hill Giant")
	var wurm := put_battlefield(1, "Craw Wurm")
	advance_to_step(Mtg.Step.MAIN1)
	var lure := give_hand(0, "Lure")
	add_mana(0, G, 2)
	add_mana(0, Mtg.ManaColor.C)
	assert_ok(g.cast_spell(0, lure, [TargetRef.card(bear)]))
	resolve_stack()
	assert_true(bear.cur_must_be_blocked, "control: the Lure is on")
	_attack([bear, giant])
	assert_eq(_both({wurm.id: [giant.id]}), "Craw Wurm must block Grizzly Bears if able")
	assert_eq(_both({}), "Craw Wurm must block Grizzly Bears if able", "nor may it stay home")
	assert_eq(_both({wurm.id: [bear.id]}), "")


func test_a_blocker_under_orders_left_home_is_answered() -> void:
	var bear := put_battlefield(0, "Grizzly Bears")
	var dog := put_battlefield(1, "Watchdog")
	_attack([bear])
	assert_eq(_both({}), "Watchdog blocks each combat if able")
	assert_eq(_both({dog.id: [bear.id]}), "")


# ============================================================ what it is not ==

func test_it_leaves_to_the_declaration_what_the_declaration_says_itself() -> void:
	put_battlefield(0, "Goblin War Drums")
	var bear := put_battlefield(0, "Grizzly Bears")
	var one := put_battlefield(1, "Hill Giant")
	var short := {one.id: [bear.id]}
	assert_eq(CombatDeclaration.whole_block_refusal(g, 1, short), "", "not the time")
	_attack([bear])
	assert_eq(CombatDeclaration.whole_block_refusal(g, 0, short), "", "another chooser")
	assert_eq(CombatDeclaration.whole_block_refusal(g, 1, {999999: [bear.id]}), "",
		"a blocker that is not there")
	assert_eq(CombatDeclaration.whole_block_refusal(g, 1, {one.id: [999999]}), "",
		"an attacker that is not there")
	assert_eq(CombatDeclaration.whole_block_refusal(g, 1, {bear.id: [bear.id]}), "",
		"a blocker of the wrong seat")
	g.camouflage_this_turn = true
	assert_eq(CombatDeclaration.whole_block_refusal(g, 1, short), "", "Camouflage deals the piles")
	g.camouflage_this_turn = false
	assert_eq(CombatDeclaration.whole_block_refusal(g, 1, short),
		"Grizzly Bears must be blocked by at least 2 creatures", "control")
