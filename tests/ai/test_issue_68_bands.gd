extends GameTest
## Issue #68 (2027-01-01): "AI should use banding at his advantage". It
## attacked with Savannah Lions, Timber Wolves and a Colossus of Sardia
## separately, and three blockers traded with the Colossus the Wolves could
## have walked beside (engine/ai/band_attacks.gd, [member
## AiProfile.bands_to_shield]).

const BAND_ATTACKS := preload("res://engine/ai/band_attacks.gd")


func _pilot(seat: int, on := true) -> AiPlayer:
	var profile := AiProfile.wizard()
	profile.bands_to_shield = on
	var ai := AiPlayer.new(seat, profile)
	g.agents[seat] = ai
	return ai


func _bands(ai: AiPlayer, attackers: Array) -> Array:
	var ids: Array = []
	for body in attackers:
		ids.append(body.id)
	return BAND_ATTACKS.bands(g, ai, ids, 1)


## The report's board, in cards of the base set: nine points of blockers.
func _report() -> Dictionary:
	return {
		"lions": put_battlefield(0, "Savannah Lions"),
		"wolves": put_battlefield(0, "Timber Wolves"),
		"colossus": put_battlefield(0, "Colossus of Sardia"),
		"wurm": put_battlefield(1, "Craw Wurm"),
		"bears": put_battlefield(1, "Grizzly Bears"),
		"elves": put_battlefield(1, "Llanowar Elves"),
	}


func test_the_switch_is_on_where_bands_were_drawn_before() -> void:
	assert_false(AiProfile.new().bands_to_shield)
	assert_false(AiProfile.apprentice().bands_to_shield)
	for profile in [AiProfile.magician(), AiProfile.sorcerer(), AiProfile.wizard()]:
		assert_true(profile.bands_to_shield, profile.profile_name)


func test_the_wolves_walk_with_the_colossus_and_take_the_damage() -> void:
	var b := _report()
	var ai := _pilot(0)
	advance_to_step(Mtg.Step.DECLARE_ATTACKERS)
	var found := _bands(ai, [b.lions, b.wolves, b.colossus])
	assert_eq(found, [[b.colossus.id, b.wolves.id]])
	assert_ok(g.declare_attackers(0, [b.lions.id, b.wolves.id, b.colossus.id], found))
	advance_to_step(Mtg.Step.DECLARE_BLOCKERS)
	assert_ok(g.declare_blockers(1, {b.wurm.id: b.colossus.id, b.bears.id: b.colossus.id, b.elves.id: b.colossus.id}))
	assert_false(ai._dies_in_combat(g, b.colossus), "the forecast reads our own division")
	assert_true(ai._dies_in_combat(g, b.wolves))
	advance_to_step(Mtg.Step.COMBAT_END)
	assert_eq(b.colossus.zone, Mtg.Zone.BATTLEFIELD, "the Colossus lives")
	assert_eq(b.colossus.damage, 0)
	assert_eq(b.wolves.zone, Mtg.Zone.GRAVEYARD)
	assert_eq(b.wurm.zone, Mtg.Zone.GRAVEYARD)


func test_the_computer_declares_it() -> void:
	var b := _report()
	var ai := _pilot(0)
	advance_to_step(Mtg.Step.DECLARE_ATTACKERS)
	ai.act(g)
	assert_true(g.combat.attackers.has(b.colossus.id))
	if g.combat.attackers.has(b.wolves.id):
		assert_has(g.combat.band_of(b.colossus.id), b.wolves.id)


func test_off_draws_no_band_from_one_creature_with_banding() -> void:
	var b := _report()
	var ai := _pilot(0, false)
	advance_to_step(Mtg.Step.DECLARE_ATTACKERS)
	ai.act(g)
	assert_eq(g.combat.bands, [])


func test_no_band_where_no_block_could_kill() -> void:
	var b := _report()
	b.wurm.tapped = true
	g.recalculate()
	var ai := _pilot(0)
	advance_to_step(Mtg.Step.DECLARE_ATTACKERS)
	assert_eq(_bands(ai, [b.wolves, b.colossus]), [], "a Bears and an Elves cannot")


func test_a_flier_is_not_brought_down_to_the_ground() -> void:
	var angel := put_battlefield(0, "Serra Angel")
	var hero := put_battlefield(0, "Benalish Hero")
	var pegasus := put_battlefield(0, "Mesa Pegasus")
	put_battlefield(1, "Mahamoti Djinn")
	put_battlefield(1, "Wall of Wood")
	var ai := _pilot(0)
	advance_to_step(Mtg.Step.DECLARE_ATTACKERS)
	assert_eq(_bands(ai, [angel, hero]), [], "the Wall would block the Hero, and the Angel with it")
	assert_eq(_bands(ai, [angel, hero, pegasus]), [[angel.id, pegasus.id]], "the Pegasus flies")


func test_no_division_helps_against_a_gaze() -> void:
	var wurm := put_battlefield(0, "Craw Wurm")
	var wolves := put_battlefield(0, "Timber Wolves")
	put_battlefield(1, "Thicket Basilisk")
	put_battlefield(1, "Hill Giant")
	var ai := _pilot(0)
	advance_to_step(Mtg.Step.DECLARE_ATTACKERS)
	assert_eq(_bands(ai, [wurm, wolves]), [])


func test_a_body_worth_little_more_is_not_banded() -> void:
	var lions := put_battlefield(0, "Savannah Lions")
	var wolves := put_battlefield(0, "Timber Wolves")
	put_battlefield(1, "Hill Giant")
	var ai := _pilot(0)
	advance_to_step(Mtg.Step.DECLARE_ATTACKERS)
	assert_eq(_bands(ai, [lions, wolves]), [])


func test_an_attack_that_wins_stays_apart() -> void:
	# One blocker and two attackers: whichever it blocks, the other wins.
	var wurm := put_battlefield(0, "Craw Wurm")
	var wolves := put_battlefield(0, "Timber Wolves")
	put_battlefield(1, "Force of Nature")
	var ai := _pilot(0)
	advance_to_step(Mtg.Step.DECLARE_ATTACKERS)
	assert_eq(_bands(ai, [wurm, wolves]), [[wurm.id, wolves.id]])
	g.players[1].life = 1
	assert_eq(_bands(ai, [wurm, wolves]), [], "the Wolves' one point is the game")


func test_two_in_danger_take_a_shield_each_and_a_third_joins() -> void:
	var colossus := put_battlefield(0, "Colossus of Sardia")
	var wurm := put_battlefield(0, "Craw Wurm")
	var wolves: Array = []
	for i in 3:
		wolves.append(put_battlefield(0, "Timber Wolves"))
	put_battlefield(1, "Force of Nature")
	put_battlefield(1, "Craw Wurm")
	var ai := _pilot(0)
	advance_to_step(Mtg.Step.DECLARE_ATTACKERS)
	var found := _bands(ai, [colossus, wurm] + wolves)
	assert_eq(found.size(), 2)
	assert_eq(found[0][0], colossus.id)
	assert_eq(found[0].size(), 3, "the Wolves left over join it")
	assert_eq(found[1][0], wurm.id)
	var ids: Array = [colossus.id, wurm.id]
	for body in wolves:
		ids.append(body.id)
	assert_ok(g.declare_attackers(0, ids, found))


func test_damage_the_band_can_hold_kills_nobody() -> void:
	var colossus := put_battlefield(0, "Colossus of Sardia")
	var wolves := put_battlefield(0, "Timber Wolves")
	var wurm := put_battlefield(1, "Craw Wurm")
	var bears := put_battlefield(1, "Grizzly Bears")
	_pilot(0)
	advance_to_step(Mtg.Step.DECLARE_ATTACKERS)
	assert_ok(g.declare_attackers(0, [wolves.id, colossus.id], [[wolves.id, colossus.id]]))
	advance_to_step(Mtg.Step.DECLARE_BLOCKERS)
	assert_ok(g.declare_blockers(1, {wurm.id: wolves.id, bears.id: wolves.id}))
	advance_to_step(Mtg.Step.COMBAT_END)
	assert_eq(colossus.zone, Mtg.Zone.BATTLEFIELD)
	assert_eq(wolves.zone, Mtg.Zone.BATTLEFIELD, "eight points fit on the Colossus")
