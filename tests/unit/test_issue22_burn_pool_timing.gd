extends GameTest
## GITHUB ISSUE #22 (2026-12-03, "Manaburn not working properly"): *"I took
## mana burn between declaring attackers and declaring blockers. I am 95%
## positive that the mana should not burn me until the end of the full
## combat phase."* Right: Magic emptied mana pools only at the end of each
## phase for as long as mana burn was a rule (the two left together in
## 2009), and combat was one phase. The player default, "Modern rules,
## mana burn on", had paired burn with the modern every-step clear.
##
## THE OWNER'S RULING (2026-12-04): that preset plays the 1997 pool timing
## (`pool_empties_on_attack`); plain "Modern rules" keeps the step clear,
## and burn with the step clear is still there as a Custom mix.


func test_the_burn_preset_empties_the_pools_at_phase_ends() -> void:
	var rules := RulesOptions.new()
	rules.set_preset("modern_mana_burn")
	assert_true(rules.mana_burn)
	assert_true(rules.pool_empties_on_attack, "burn comes with the phase timing")
	assert_eq(rules.preset(), "modern_mana_burn")
	rules.set_preset("modern")
	assert_false(rules.mana_burn)
	assert_false(rules.pool_empties_on_attack, "plain modern clears every step")
	rules.set_preset("fifth")
	assert_true(rules.mana_burn and rules.pool_empties_on_attack)
	assert_eq(RulesOptions.DEFAULT_PRESET, "modern_mana_burn", "still the player default")


## Seat 0 attacks with a Grizzly Bears under [param preset] ("" keeps the
## rules the test set) and floats [param mana] red as the attack is
## declared; seat 1 blocks with nothing. Returns at the declare-blockers
## step, the blockers declared.
func _attack_floating(preset: String, mana: int) -> void:
	if preset != "":
		g.rules.set_preset(preset)
	g.players[0].life = 20
	var bears := put_battlefield(0, "Grizzly Bears")
	advance_to_step(Mtg.Step.DECLARE_ATTACKERS)
	assert_ok(g.declare_attackers(0, [bears.id]))
	add_mana(0, Mtg.ManaColor.R, mana)
	advance_to_step(Mtg.Step.DECLARE_BLOCKERS)
	assert_ok(g.declare_blockers(1, {}))


func test_mana_made_while_attacking_lasts_until_combat_is_over() -> void:
	# The report's own moment, under the player default.
	_attack_floating("modern_mana_burn", 2)
	assert_eq(g.players[0].mana_pool.total(), 2, "still floating as blockers are declared")
	assert_eq(g.players[0].life, 20, "and nothing burned between the two")
	advance_to_step(Mtg.Step.MAIN2)
	assert_eq(g.players[0].mana_pool.total(), 0, "combat ended: the pool emptied")
	assert_eq(g.players[0].life, 18, "and burned once, there")


func test_floated_combat_mana_still_pays_for_a_spell_after_blocks() -> void:
	# What the timing is for: the mana made as the attack went in pays for
	# a trick once the blocks are known.
	_attack_floating("modern_mana_burn", 1)
	var bolt := give_hand(0, "Lightning Bolt")
	assert_ok(g.cast_spell(0, bolt, [TargetRef.player(1)]))
	resolve_stack()
	assert_eq(g.players[1].life, 17)
	advance_to_step(Mtg.Step.MAIN2)
	assert_eq(g.players[0].life, 20, "spent, so nothing burned")


func test_plain_modern_still_clears_every_step() -> void:
	_attack_floating("modern", 2)
	assert_eq(g.players[0].mana_pool.total(), 0, "a step ended: the pool emptied")
	assert_eq(g.players[0].life, 20, "no burn under plain modern")


func test_burn_with_the_step_clear_is_a_custom_mix() -> void:
	g.rules.set_preset("modern_mana_burn")
	g.rules.pool_empties_on_attack = false
	assert_eq(g.rules.preset(), "custom")
	_attack_floating("", 2)
	assert_eq(g.players[0].mana_pool.total(), 0)
	assert_eq(g.players[0].life, 18, "the old pairing burns at the step change")

