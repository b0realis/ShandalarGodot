extends GameTest
## ONE BODY ON TWO ATTACKERS (campaign 2026-12-09, A4, [member
## AiProfile.blocks_several], engine/ai/multi_blocks.gd).
##
## The engine lets a creature block several attackers where an effect
## allows it (CR 509.1b — Two-Headed Giant of Foriys prints one more); the
## computer never chose to, and a body that blocked two divided its damage
## lethal-first in declaration order whatever the attackers were worth.
## Every board here is pinned with the switch ON and OFF; OFF is the pilot
## as it was.

const THEM := 0
const US := 1


func after_each() -> void:
	CardPacks.set_enabled("pack-10", false)


func _profile(on: bool, study := true) -> AiProfile:
	var profile := AiProfile.wizard()
	assert_eq(profile.apply_overrides("blocks_several=%s" % ("on" if on else "off")), "",
		"the switch exists")
	profile.studies_combat = study
	return profile


func _ai(profile: AiProfile) -> AiPlayer:
	var ai := AiPlayer.new(US, profile)
	g.set_agent(US, ai)
	return ai


## Seat 0 attacks with [param attackers]; our AI declares its blocks.
func _blocks_of(ai: AiPlayer, attackers: Array, body: CardInstance) -> Array[int]:
	var ids: Array = []
	for a in attackers:
		ids.append(a.id)
	advance_to_step(Mtg.Step.DECLARE_ATTACKERS)
	assert_ok(g.declare_attackers(THEM, ids))
	var guard := 0
	while not g.awaiting_blockers and guard < 20:
		assert_ok(g.pass_priority(g.priority_player))
		guard += 1
	assert_true(g.awaiting_blockers)
	ai.act(g)
	assert_false(g.awaiting_blockers, "the declaration was accepted")
	return g.combat.attackers_blocked_by(body.id)


# ------------------------------------------------------ the free double --

func test_the_giant_eats_two_small_attackers_and_lives() -> void:
	# 1 + 1 against a 4/4: both die to its divided four, it takes two.
	for study in [true, false]:
		before_each()
		var giant := put_battlefield(US, "Two-Headed Giant of Foriys")
		var a := put_battlefield(THEM, "Merfolk of the Pearl Trident")   # 1/1
		var b := put_battlefield(THEM, "Merfolk of the Pearl Trident")
		var ai := _ai(_profile(true, study))
		var blocked := _blocks_of(ai, [a, b], giant)
		assert_eq(blocked.size(), 2, "one body on both attackers (study %s)" % study)
		advance_to_step(Mtg.Step.COMBAT_END)
		assert_eq(a.zone, Mtg.Zone.GRAVEYARD)
		assert_eq(b.zone, Mtg.Zone.GRAVEYARD)
		assert_eq(giant.zone, Mtg.Zone.BATTLEFIELD)
		assert_eq(g.players[US].life, 20, "nothing got through")


func test_off_the_giant_blocks_one_as_before() -> void:
	for study in [true, false]:
		before_each()
		var giant := put_battlefield(US, "Two-Headed Giant of Foriys")
		var a := put_battlefield(THEM, "Merfolk of the Pearl Trident")
		var b := put_battlefield(THEM, "Merfolk of the Pearl Trident")
		var ai := _ai(_profile(false, study))
		assert_eq(_blocks_of(ai, [a, b], giant).size(), 1, "study %s" % study)


func test_a_body_that_dies_anyway_soaks_the_second_attacker() -> void:
	# The Giant trades with a Craw Wurm (6/4) on the ladder's value rung;
	# the Bears beside it would get two in. Dying anyway, the Giant takes
	# them too and still puts its four on the Wurm.
	var giant := put_battlefield(US, "Two-Headed Giant of Foriys")
	var wurm := put_battlefield(THEM, "Craw Wurm")
	var bears := put_battlefield(THEM, "Grizzly Bears")
	var ai := _ai(_profile(true, false))
	var blocked := _blocks_of(ai, [wurm, bears], giant)
	assert_true(blocked.has(wurm.id), "the trade the ladder chose stands")
	assert_true(blocked.has(bears.id), "and the Bears are soaked for nothing")
	advance_to_step(Mtg.Step.COMBAT_END)
	assert_eq(wurm.zone, Mtg.Zone.GRAVEYARD, "the four went on the Wurm")
	assert_eq(g.players[US].life, 20)


func test_no_double_that_spends_the_body_for_less() -> void:
	# A 4/4 on a 2/2 kills it and lives. Taking the second 2/2 too kills
	# both but the Giant takes four and dies: two bears for a 4/4 trampler
	# and two life is not a bargain at 20 life.
	var giant := put_battlefield(US, "Two-Headed Giant of Foriys")
	var a := put_battlefield(THEM, "Grizzly Bears")
	var b := put_battlefield(THEM, "Grizzly Bears")
	var ai := _ai(_profile(true, false))
	assert_eq(_blocks_of(ai, [a, b], giant).size(), 1)


func test_at_two_life_the_double_that_dies_saves_the_game() -> void:
	var giant := put_battlefield(US, "Two-Headed Giant of Foriys")
	var a := put_battlefield(THEM, "Grizzly Bears")
	var b := put_battlefield(THEM, "Grizzly Bears")
	g.players[US].life = 2
	var ai := _ai(_profile(true, false))
	assert_eq(_blocks_of(ai, [a, b], giant).size(), 2)
	advance_to_step(Mtg.Step.COMBAT_END)
	assert_false(g.game_over, "both bears were stopped")
	assert_eq(g.players[US].life, 2)


func test_never_a_double_onto_an_attacker_another_body_blocks() -> void:
	# The Hill Giant already meets the second attacker: the Giant does not
	# join a gang it was not planned into.
	var giant := put_battlefield(US, "Two-Headed Giant of Foriys")
	var wall := put_battlefield(US, "Wall of Stone")      # 0/8
	var a := put_battlefield(THEM, "Merfolk of the Pearl Trident")
	var b := put_battlefield(THEM, "Hill Giant")
	var ai := _ai(_profile(true, false))
	var blocked := _blocks_of(ai, [a, b], giant)
	for id in blocked:
		var others := g.combat.blockers_of_band([id])
		assert_eq(others.size(), 1, "every attacker the Giant takes is its alone")


func test_a_wall_that_blocks_any_number_soaks_the_whole_team() -> void:
	# Wall of Glare (Pack 10, 0/5, "can block any number of creatures"):
	# three 1/1s are three damage, and it lives.
	CardPacks.set_enabled("pack-10", true)
	before_each()
	var wall := put_battlefield(US, "Wall of Glare")
	var team := [put_battlefield(THEM, "Merfolk of the Pearl Trident"),
		put_battlefield(THEM, "Merfolk of the Pearl Trident"),
		put_battlefield(THEM, "Merfolk of the Pearl Trident")]
	var ai := _ai(_profile(true))
	assert_eq(_blocks_of(ai, team, wall).size(), 3)
	advance_to_step(Mtg.Step.COMBAT_END)
	assert_eq(g.players[US].life, 20)
	assert_eq(wall.zone, Mtg.Zone.BATTLEFIELD)


# ------------------------------------------------------------ the split --

func _forced_double(on: bool) -> Array:
	var giant := put_battlefield(US, "Two-Headed Giant of Foriys")
	var bears := put_battlefield(THEM, "Grizzly Bears")   # 2/2, declared first
	var hill := put_battlefield(THEM, "Hill Giant")       # 3/3
	_ai(_profile(on, false))
	advance_to_step(Mtg.Step.DECLARE_ATTACKERS)
	assert_ok(g.declare_attackers(THEM, [bears.id, hill.id]))
	advance_to_step(Mtg.Step.DECLARE_BLOCKERS)
	assert_ok(g.declare_blockers(US, {giant.id: [bears.id, hill.id]}))
	advance_to_step(Mtg.Step.COMBAT_END)
	return [bears, hill]


func test_the_division_kills_the_attacker_worth_more() -> void:
	# Four points: the Hill Giant's three and one on the Bears, not the
	# Bears' two and two on the Hill Giant (which lives).
	var pair := _forced_double(true)
	assert_eq(pair[1].zone, Mtg.Zone.GRAVEYARD, "the Hill Giant died")
	assert_eq(pair[0].zone, Mtg.Zone.BATTLEFIELD)


func test_off_the_division_is_the_engines_lethal_first() -> void:
	var pair := _forced_double(false)
	assert_eq(pair[0].zone, Mtg.Zone.GRAVEYARD, "lethal to the first in order")
	assert_eq(pair[1].zone, Mtg.Zone.BATTLEFIELD)


func test_the_division_kills_both_when_the_points_reach() -> void:
	var giant := put_battlefield(US, "Two-Headed Giant of Foriys")
	var a := put_battlefield(THEM, "Grizzly Bears")
	var b := put_battlefield(THEM, "Grizzly Bears")
	var ai := _ai(_profile(true, false))
	advance_to_step(Mtg.Step.DECLARE_ATTACKERS)
	assert_ok(g.declare_attackers(THEM, [a.id, b.id]))
	advance_to_step(Mtg.Step.DECLARE_BLOCKERS)
	assert_ok(g.declare_blockers(US, {giant.id: [a.id, b.id]}))
	var split: Dictionary = load("res://engine/ai/multi_blocks.gd").split(
		g, ai, giant, [a.id, b.id], 4, {})
	assert_eq(split, {a.id: 2, b.id: 2})
	assert_eq(load("res://engine/ai/multi_blocks.gd").split(
		g, ai, giant, [a.id], 4, {}), {}, "one attacker is not a division of ours")


# ------------------------------------------------------------ fair play --

func test_their_hand_does_not_move_the_declaration() -> void:
	# Rule 8: only the battlefield is read. Two different hands, one answer.
	var answers: Array = []
	for hand in [["Giant Growth", "Lightning Bolt"], ["Forest", "Forest"]]:
		before_each()
		var giant := put_battlefield(US, "Two-Headed Giant of Foriys")
		var a := put_battlefield(THEM, "Merfolk of the Pearl Trident")
		var b := put_battlefield(THEM, "Merfolk of the Pearl Trident")
		for card in hand:
			give_hand(THEM, card)
		var ai := _ai(_profile(true, false))
		answers.append(_blocks_of(ai, [a, b], giant).size())
	assert_eq(answers[0], answers[1])
