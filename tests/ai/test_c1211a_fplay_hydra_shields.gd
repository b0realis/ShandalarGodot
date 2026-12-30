extends GameTest
## ROCK HYDRA'S SHIELD (campaign 2026-12-11, fplay P1;
## [member AiProfile.shields_heads], engine/ai/head_shields.gd). "{R}: Prevent
## the next 1 damage that would be dealt to this creature this turn" was
## never activated (docs/ROADMAP.md, 0.70.18 "Left": "its heads soak the
## damage first in the engine's default order"): the healer reading judged
## it by a forecast that takes the fixed order, counters before the pool, so
## a shield only ever came after the last head was gone. And under the
## modern rules, where the computer orders the effects itself (CR 616.1),
## a tie kept the hint: a Hydra that lived either way shed its heads and
## kept the shields for the cleanup.
##
## Now: (1) the order question, on a tie, keeps the bigger body (the pool
## before the heads); (2) the shield is bought, one {R} at a time, when the
## damage about to land on the Hydra (the declared combat once the blocks
## are known, their damage spell on top of the stack) would take a head or
## the Hydra, and the shields keep it. Under the 1997 fixed order the heads
## always go first, so an unpumped Hydra buys none. Each beside the switch's
## null arm.


func before_each() -> void:
	CardPacks.set_enabled_many(CardPacks.available_ids(), true)
	super()


func after_each() -> void:
	g = null


func after_all() -> void:
	CardPacks.set_enabled_many(CardPacks.available_ids(), false)


func _rungs() -> Array:
	var out := [AiProfile.apprentice(), AiProfile.magician(), AiProfile.sorcerer(), AiProfile.wizard()]
	for p in out: p.mistake_chance = 0.0
	return out


func _null() -> AiProfile:
	var p := AiProfile.wizard()
	p.mistake_chance = 0.0
	p.shields_heads = false
	return p


## Their turn whole, the pilot in seat 0 with a Rock Hydra of [param heads]
## heads and [param mountains] Mountains. [param s]: attack (theirs,
## declared), block (the Hydra blocks this one of theirs), fixed (the 1997
## fixed order), bolt (their Lightning Bolt at the Hydra in their first main
## phase). The lines the pilot spoke, the Hydra and their bodies by name.
func _their_turn(p: AiProfile, heads: int, mountains: int, s: Dictionary) -> Dictionary:
	before_each()
	g.rules.mana_burn = true
	g.rules.damage_effects_fixed_order = bool(s.get("fixed", false))
	g.rules.shields_before_damage_effects = bool(s.get("shields_first", false))
	var ai := AiPlayer.new(0, p)
	g.set_agent(0, ai)
	advance_to_step(Mtg.Step.MAIN1)
	advance_to_next_turn()
	var hydra := put_battlefield(0, "Rock Hydra")
	g.add_counters(hydra, "+1/+1", heads)
	for i in mountains: put_battlefield(0, "Mountain")
	var by_name := {"hydra": hydra}
	var ids: Array = []
	for n in s.get("attack", []):
		by_name[n] = put_battlefield(1, n)
		ids.append(by_name[n].id)
	g.recalculate()
	var out := {"did": [], "at": by_name}
	if s.get("bolt", false):
		var bolt := give_hand(1, "Lightning Bolt")
		add_mana(1, Mtg.ManaColor.R)
		assert_ok(g.cast_spell(1, bolt, [TargetRef.card(hydra)]))
	var turn := g.turn_number
	var guard := 0
	while g.turn_number == turn and not g.game_over and guard < 400:
		guard += 1
		if g.awaiting_attackers:
			assert_ok(g.declare_attackers(1, ids))
		elif g.awaiting_blockers:
			var plan := {}
			if s.has("block"):
				plan[hydra.id] = by_name[String(s["block"])].id
			assert_ok(g.declare_blockers(0, plan))
		elif g.priority_player == 0:
			var at := Mtg.step_name(g.current_step())
			var line := ai.act(g)
			if line == "": g.pass_priority(0)
			elif line != "pass" and line != "played a land": out["did"].append("%s: %s" % [at, line])
		else:
			g.pass_priority(g.priority_player)
	return out


func _heads(inst: CardInstance) -> int:
	return int(inst.counters.get("+1/+1", 0)) if inst.zone == Mtg.Zone.BATTLEFIELD else -1


func _shields(r: Dictionary) -> int:
	var n := 0
	for line in r["did"]:
		if String(line).contains("Rock Hydra"):
			n += 1
	return n


# ------------------------------------------------------------ the block --

## Their Hill Giant into a three-headed Hydra: three damage would take
## every head (a 0/0 dies). Three {R} keep all three and the Giant dies.
func test_three_shields_keep_three_heads_against_a_giant() -> void:
	for p in _rungs():
		var r := _their_turn(p, 3, 3, {"attack": ["Hill Giant"], "block": "Hill Giant"})
		assert_eq(_heads(r["at"]["hydra"]), 3, "%s: %s" % [p.profile_name, r["did"]])
		assert_false(r["at"]["Hill Giant"].zone == Mtg.Zone.BATTLEFIELD, p.profile_name)
		assert_eq(_shields(r), 3, "%s: %s" % [p.profile_name, r["did"]])


## Two Mountains for a two-headed Hydra under three damage: both shields
## first and the third point takes one head — alive at 1/1, where the
## heads first lose it.
func test_two_shields_keep_a_two_headed_hydra_alive() -> void:
	for p in _rungs():
		var r := _their_turn(p, 2, 2, {"attack": ["Hill Giant"], "block": "Hill Giant"})
		assert_eq(_heads(r["at"]["hydra"]), 1, "%s: %s" % [p.profile_name, r["did"]])


## THE TIE: a Grizzly Bears into three heads. The Hydra lives either way;
## the two shields keep it a 3/3 instead of a 1/1, and the order question
## puts them first.
func test_the_shields_go_before_the_heads_when_both_keep_it_alive() -> void:
	for p in _rungs():
		var r := _their_turn(p, 3, 2, {"attack": ["Grizzly Bears"], "block": "Grizzly Bears"})
		assert_eq(_heads(r["at"]["hydra"]), 3, "%s: %s" % [p.profile_name, r["did"]])


## The switch off leaves the healer reading alone: since the engine's own
## forecast spends the shields first (GitHub issue #34) it buys the one that
## keeps the Hydra alive, and none for a head.
func test_off_only_the_shield_that_saves_its_life_is_bought() -> void:
	var r := _their_turn(_null(), 3, 3, {"attack": ["Hill Giant"], "block": "Hill Giant"})
	assert_eq(_heads(r["at"]["hydra"]), 1, str(r["did"]))
	assert_eq(_shields(r), 1, str(r["did"]))
	r = _their_turn(_null(), 3, 2, {"attack": ["Grizzly Bears"], "block": "Grizzly Bears"})
	assert_eq(_heads(r["at"]["hydra"]), 1, str(r["did"]))


## Nothing coming at it: no shield, the Mountains stay untapped.
func test_no_shield_for_a_hydra_out_of_the_fight() -> void:
	for p in _rungs():
		var r := _their_turn(p, 3, 3, {"attack": ["Hill Giant"]})
		assert_eq(_shields(r), 0, "%s: %s" % [p.profile_name, r["did"]])
		assert_eq(_heads(r["at"]["hydra"]), 3, p.profile_name)


# ------------------------------------------------------------ the stack --

## Their Lightning Bolt at a three-headed Hydra: the shields in answer, by
## the rungs that answer a spell at all (the Apprentice holds no instant and
## answers nothing on the stack; its shields are the fight's, like its
## breaths).
func test_the_shields_answer_a_bolt() -> void:
	for p in _rungs():
		var r := _their_turn(p, 3, 3, {"bolt": true})
		if not p.holds_instants:
			assert_eq(_shields(r), 0, "%s: %s" % [p.profile_name, r["did"]])
			continue
		assert_eq(_heads(r["at"]["hydra"]), 3, "%s: %s" % [p.profile_name, r["did"]])


func test_off_one_shield_outlives_the_bolt() -> void:
	var r := _their_turn(_null(), 3, 3, {"bolt": true})
	assert_eq(_heads(r["at"]["hydra"]), 1, str(r["did"]))


# ------------------------------------------------------- the 1997 order --

## Where the fixed order keeps the heads first, no shield is bought.
func test_the_fixed_order_buys_no_shield() -> void:
	for p in _rungs():
		var r := _their_turn(p, 3, 3, {"attack": ["Hill Giant"], "block": "Hill Giant", "fixed": true})
		assert_eq(_shields(r), 0, "%s: %s" % [p.profile_name, r["did"]])


## ...and with RulesOptions.shields_before_damage_effects on (every preset)
## the shields come first under the fixed order too, and the pilot buys them
## as it does under the modern rules.
func test_the_fixed_order_with_shields_first_buys_them() -> void:
	for p in _rungs():
		var r := _their_turn(p, 3, 3, {"attack": ["Hill Giant"], "block": "Hill Giant",
			"fixed": true, "shields_first": true})
		assert_eq(_shields(r), 3, "%s: %s" % [p.profile_name, r["did"]])
		assert_eq(_heads(r["at"]["hydra"]), 3, "%s: %s" % [p.profile_name, r["did"]])
		assert_false(r["at"]["Hill Giant"].zone == Mtg.Zone.BATTLEFIELD, p.profile_name)
	var off := _their_turn(_null(), 3, 3, {"attack": ["Hill Giant"], "block": "Hill Giant",
		"fixed": true, "shields_first": true})
	# The pilot's switch off: the healer reading alone (spell_timing.gd
	# `_heal_combat`) reads the engine's forecast, which follows the table's
	# order — one shield keeps the Hydra alive, a 1/1.
	assert_eq(_shields(off), 1, "the healer reading: %s" % [off["did"]])
	assert_eq(_heads(off["at"]["hydra"]), 1)


# ------------------------------------------------------- the order pick --

## The order question itself: three heads, two shields already in the
## pool, two damage. The pilot puts the pool first (a 3/3), by its own
## reading or, with the switch off, by the suggestion.
func test_the_order_question_keeps_the_bigger_body() -> void:
	for on in [true, false]:
		before_each()
		var p := AiProfile.wizard()
		p.mistake_chance = 0.0
		p.shields_heads = on
		g.set_agent(0, AiPlayer.new(0, p))
		var hydra := put_battlefield(0, "Rock Hydra")
		g.add_counters(hydra, "+1/+1", 3)
		g.recalculate()
		advance_to_step(Mtg.Step.MAIN1)
		for i in 2:
			add_mana(0, Mtg.ManaColor.R)
			assert_ok(g.activate_ability(0, hydra, 0))
			resolve_stack()
		assert_eq(hydra.prevention, 2)
		var bear := put_battlefield(1, "Grizzly Bears")
		g.deal_damage(bear, TargetRef.card(hydra), 2)
		assert_eq(_heads(hydra), 3, "switch %s" % on)


func test_the_ladder() -> void:
	for p in _rungs():
		assert_true(p.shields_heads, p.profile_name)
	var profile := AiProfile.wizard()
	assert_eq(profile.apply_overrides("shields_heads=off"), "")
	assert_false(profile.shields_heads)
