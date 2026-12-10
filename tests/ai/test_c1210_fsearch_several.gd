extends GameTest
## THE COMBAT MODEL READS A BODY THAT BLOCKS SEVERAL ATTACKERS (campaign
## 2026-12-10, [member AiProfile.reads_several_blocks]; CR 509.1b, CR 510.1a).
##
## The computer's own block declaration has let a Two-Headed Giant of
## Foriys or a Wall of Glare take on more than one attacker since
## 2026-12-09 (engine/ai/multi_blocks.gd). Every model it reasons with
## before that gave a defending body ONE attacker: the crack-back search's
## two block plies, the combat study, the cohort's pricing and the lethal
## count. So it pushed two 2/2s "for lethal" into a Giant that eats both,
## and held an attacker home because its own Giant at home could, by its
## reading, stop only one of their crack-back attackers. Each board is
## pinned with the switch ON and OFF; OFF is the pilot as it was.

const US := 0
const THEM := 1
const MULTI_BLOCKS := preload("res://engine/ai/multi_blocks.gd")


func after_each() -> void:
	CardPacks.set_enabled("pack-10", false)


func _profile(on: bool, study := true, base: AiProfile = null) -> AiProfile:
	var profile := base if base != null else AiProfile.wizard()
	assert_eq(profile.apply_overrides("reads_several_blocks=%s" % ("on" if on else "off")), "",
		"the switch exists")
	profile.studies_combat = study
	return profile


func _ai(profile: AiProfile) -> AiPlayer:
	var ai := AiPlayer.new(US, profile)
	g.set_agent(US, ai)
	return ai


func _creatures(pid: int) -> Array[CardInstance]:
	var out: Array[CardInstance] = []
	for inst in g.players[pid].battlefield:
		if inst.is_creature():
			out.append(inst)
	return out


func _untapped(pid: int) -> Array[CardInstance]:
	var out: Array[CardInstance] = []
	for inst in _creatures(pid):
		if not inst.tapped:
			out.append(inst)
	return out


## The attackers our AI declares on the board as it stands.
func _attack_ids(ai: AiPlayer) -> Array:
	advance_to_step(Mtg.Step.DECLARE_ATTACKERS)
	ai.act(g)
	assert_false(g.awaiting_attackers, "the AI left the attack step open")
	return g.combat.attackers.keys()


# --------------------------------------------------------- the switch --

func test_the_switch_is_off_on_a_bare_profile() -> void:
	assert_eq(AiProfile.new().get("reads_several_blocks"), false,
		"a capability, off unless a preset turns it on")


func test_off_the_model_gives_every_body_one_block() -> void:
	put_battlefield(US, "Grizzly Bears")
	put_battlefield(THEM, "Two-Headed Giant of Foriys")
	for on in [false, true]:
		var ai := _ai(_profile(on))
		var model := ai._build_combat_model(g, _creatures(US), _creatures(THEM), _creatures(US), THEM)
		var rows: PackedInt32Array = model.get("d_blocks")
		assert_eq(rows.size(), 1, "one row a body")
		assert_eq(rows[0], 2 if on else 1, "the Giant may block two (switch %s)" % on)
		var ours: PackedInt32Array = model.get("a_blocks")
		assert_eq(ours.size(), 1)
		assert_eq(ours[0], 1)


## A grant for this turn only (Mounted Archers' paid extra block) counts
## for a block made this turn: ours ends before their crack-back.
func test_a_grant_for_this_turn_counts_only_this_turn() -> void:
	var ours := put_battlefield(US, "Grizzly Bears")
	var theirs := put_battlefield(THEM, "Grizzly Bears")
	ours.extra_blocks_this_turn = 1
	theirs.extra_blocks_this_turn = 1
	var ai := _ai(_profile(true))
	var model = ai._build_combat_model(g, _creatures(US), _creatures(THEM), _creatures(US), THEM)
	assert_eq(model.a_blocks[0], 1, "ours blocks on their turn, after the grant ends")
	assert_eq(model.d_blocks[0], 2, "theirs blocks our attack this turn")


# ------------------------------------------- the resolver is the engine's --

## [method CombatSearch.resolve_several] restates [method
## MultiBlocks.fight_of] over the model: the same kills, the same death,
## the same damage through, both ways round.
func test_the_model_resolves_one_body_on_several_as_the_declaration_does() -> void:
	var boards := [["Merfolk of the Pearl Trident", "Merfolk of the Pearl Trident"],
		["Grizzly Bears", "Grizzly Bears"],
		["White Knight", "White Knight"],
		["Grizzly Bears", "Two-Headed Giant of Foriys"]]
	for board in boards:
		for ours_attacks in [true, false]:
			before_each()
			var attacking := US if ours_attacks else THEM
			var defending := THEM if ours_attacks else US
			var body := put_battlefield(defending, "Two-Headed Giant of Foriys")
			var targets: Array[CardInstance] = []
			for card_name in board:
				targets.append(put_battlefield(attacking, card_name))
			var ai := _ai(_profile(true))
			var mine := _creatures(US)
			var theirs := _creatures(THEM)
			var candidates: Array[CardInstance] = []
			if ours_attacks:
				candidates = mine
			var model = ai._build_combat_model(g, mine, theirs, candidates, THEM)
			var side := mine if ours_attacks else theirs
			var defenders := theirs if ours_attacks else mine
			var mask := 0
			for t in targets:
				mask |= 1 << side.find(t)
			var got: Array = model.resolve_several(defenders.find(body), mask, ours_attacks)
			var want: Dictionary = MULTI_BLOCKS.fight_of(g, ai, body, targets)
			var want_mask := 0
			for t in want["killed"]:
				want_mask |= 1 << side.find(t)
			var label := "%s, ours attacks %s" % [board, ours_attacks]
			assert_eq(int(got[0]), want_mask, "the same kills: " + label)
			assert_eq(bool(got[1]), bool(want["dies"]), "the same death: " + label)
			assert_eq(int(got[2]), int(want["through"]), "the same damage through: " + label)


# ---------------------------------------------------- the lethal count --

## Two Grizzly Bears against a lone Two-Headed Giant at 2 life: one bear
## blocked and two through was "lethal"; the Giant takes both.
func test_the_lethal_count_sees_the_giant_take_both_bears() -> void:
	for study in [true, false]:
		before_each()
		put_battlefield(US, "Grizzly Bears")
		put_battlefield(US, "Grizzly Bears")
		put_battlefield(THEM, "Two-Headed Giant of Foriys")
		g.players[THEM].life = 2
		for on in [false, true]:
			var ai := _ai(_profile(on, study))
			var through := ai._damage_through_blocks(g, _creatures(US), _untapped(THEM), THEM)
			assert_eq(through, 0 if on else 2, "study %s, switch %s" % [study, on])


## ...and the same count read the other way round: their two bears into
## OUR Giant is nothing through, as our declaration would block it.
func test_the_lethal_count_of_their_attack_reads_our_giant_too() -> void:
	for study in [true, false]:
		before_each()
		put_battlefield(THEM, "Grizzly Bears")
		put_battlefield(THEM, "Grizzly Bears")
		put_battlefield(US, "Two-Headed Giant of Foriys")
		g.players[US].life = 2
		for on in [false, true]:
			var ai := _ai(_profile(on, study))
			var through := ai._damage_through_blocks(g, _creatures(THEM), _untapped(US), US)
			assert_eq(through, 0 if on else 2, "study %s, switch %s" % [study, on])


## Wall of Glare blocks any number: three bears are nothing through.
func test_a_wall_that_blocks_any_number_stops_the_whole_count() -> void:
	CardPacks.set_enabled("pack-10", true)
	for study in [true, false]:
		before_each()
		for _i in 3:
			put_battlefield(US, "Grizzly Bears")
		put_battlefield(THEM, "Wall of Glare")
		g.players[THEM].life = 4
		for on in [false, true]:
			var ai := _ai(_profile(on, study))
			var through := ai._damage_through_blocks(g, _creatures(US), _untapped(THEM), THEM)
			assert_eq(through, 0 if on else 4, "study %s, switch %s" % [study, on])


# ---------------------------------------------------------- the cohort --

## Two 1/1s into their Giant: it kills both and lives, so the attack is
## worth two bodies lost, not one lost and a point through.
func test_the_cohort_prices_the_giant_eating_both_attackers() -> void:
	for study in [true, false]:
		before_each()
		put_battlefield(US, "Merfolk of the Pearl Trident")
		put_battlefield(US, "Merfolk of the Pearl Trident")
		put_battlefield(THEM, "Two-Headed Giant of Foriys")
		var values := {}
		for on in [false, true]:
			var ai := _ai(_profile(on, study))
			values[on] = ai._cohort_value(g, _creatures(US), _untapped(THEM), THEM)
		var one := Evaluator.permanent_value(_creatures(US)[0], AiProfile.wizard())
		assert_lt(float(values[true]), float(values[false]), "study %s" % study)
		assert_almost_eq(float(values[true]), -2.0 * one, 0.5,
			"both merfolk lost, nothing through (study %s)" % study)


## Wall of Glare (0/5) in front of three 1/1s: it takes them all and
## nothing dies — the attack is worth nothing, not two points through.
func test_the_cohort_prices_a_wall_that_blocks_any_number() -> void:
	CardPacks.set_enabled("pack-10", true)
	for study in [true, false]:
		before_each()
		for _i in 3:
			put_battlefield(US, "Merfolk of the Pearl Trident")
		put_battlefield(THEM, "Wall of Glare")
		for on in [false, true]:
			var ai := _ai(_profile(on, study))
			var value := ai._cohort_value(g, _creatures(US), _untapped(THEM), THEM)
			if on:
				assert_almost_eq(value, 0.0, 0.01, "the wall soaks all three (study %s)" % study)
			else:
				assert_gt(value, 1.0, "the old reading: two through (study %s)" % study)


# ------------------------------------------- the search's forward ply --

## Ply 2 of the crack-back search: their Giant takes both of our merfolk.
func test_the_search_reads_their_giant_on_both_attackers() -> void:
	put_battlefield(US, "Merfolk of the Pearl Trident")
	put_battlefield(US, "Merfolk of the Pearl Trident")
	put_battlefield(THEM, "Two-Headed Giant of Foriys")
	var values := {}
	for on in [false, true]:
		var ai := _ai(_profile(on, false))
		var mine := _creatures(US)
		var model := ai._build_combat_model(g, mine, _creatures(THEM), mine, THEM)
		model.best_attack(3)   # prepares the walk's tables
		values[on] = model._after_our_attack(3, CombatSearch.DEFAULT_BUDGET)
	assert_lt(float(values[true]), float(values[false]),
		"two merfolk lost reads worse than one lost and a point through")


# -------------------------------------------- the crack-back, our side --

## At 2 life against two untapped Grizzly Bears, our Giant at home blocks
## both of them in their crack-back, so the Craw Wurm may go. The old
## reading (the Giant stops one, two through, dead) held the Wurm home.
func test_our_giant_at_home_holds_both_crack_back_attackers() -> void:
	for study in [true, false]:
		var ids := {}
		for on in [false, true]:
			before_each()
			put_battlefield(US, "Two-Headed Giant of Foriys")
			var wurm := put_battlefield(US, "Craw Wurm")
			for _i in 2:
				put_battlefield(THEM, "Grizzly Bears").tapped = true
			g.players[US].life = 2
			var ai := _ai(_profile(on, study))
			ids[on] = _attack_ids(ai).has(wurm.id)
		assert_false(bool(ids[false]), "off: the Wurm stays home (study %s)" % study)
		assert_true(bool(ids[true]), "on: the Wurm attacks (study %s)" % study)


## Wall of Glare (Pack 10) at home blocks any number: at 2 life against
## three tapped 1/1s, the Hill Giant may attack — the wall takes all three.
func test_our_wall_at_home_holds_the_whole_crack_back() -> void:
	CardPacks.set_enabled("pack-10", true)
	for study in [true, false]:
		var ids := {}
		for on in [false, true]:
			before_each()
			put_battlefield(US, "Wall of Glare")
			var giant := put_battlefield(US, "Hill Giant")
			for _i in 3:
				put_battlefield(THEM, "Merfolk of the Pearl Trident").tapped = true
			g.players[US].life = 2
			var ai := _ai(_profile(on, study))
			ids[on] = _attack_ids(ai).has(giant.id)
		assert_false(bool(ids[false]), "off: the Giant stays home (study %s)" % study)
		assert_true(bool(ids[true]), "on: the Giant attacks (study %s)" % study)


# ------------------------------------------------------- what stays put --

## The block declaration is the 2026-12-09 one: its own study is not given
## the reading (MultiBlocks.extend runs after it). Seat 0 attacks a Giant
## of seat 1's AI with a bear and two merfolk.
func test_the_block_declaration_is_unchanged() -> void:
	for study in [true, false]:
		var maps := {}
		for on in [false, true]:
			before_each()
			var giant := put_battlefield(1, "Two-Headed Giant of Foriys")
			var a := put_battlefield(0, "Grizzly Bears")
			var b := put_battlefield(0, "Merfolk of the Pearl Trident")
			var c := put_battlefield(0, "Merfolk of the Pearl Trident")
			g.players[1].life = 6
			var ai := AiPlayer.new(1, _profile(on, study))
			g.set_agent(1, ai)
			advance_to_step(Mtg.Step.DECLARE_ATTACKERS)
			assert_ok(g.declare_attackers(0, [a.id, b.id, c.id]))
			var guard := 0
			while not g.awaiting_blockers and guard < 20:
				assert_ok(g.pass_priority(g.priority_player))
				guard += 1
			assert_true(g.awaiting_blockers)
			ai.act(g)
			assert_false(g.awaiting_blockers, "the declaration was accepted")
			maps[on] = g.combat.attackers_blocked_by(giant.id)
		assert_eq(maps[true], maps[false], "study %s" % study)


## Fair play: their hand is not in the model. Replace it and the
## declaration does not move by a body.
func test_their_hand_moves_nothing() -> void:
	var answers := []
	for hand in ["Giant Growth", "Lightning Bolt"]:
		before_each()
		put_battlefield(US, "Two-Headed Giant of Foriys")
		put_battlefield(US, "Craw Wurm")
		for _i in 2:
			put_battlefield(THEM, "Grizzly Bears").tapped = true
		for _i in 3:
			give_hand(THEM, hand)
		g.players[US].life = 2
		var ai := _ai(_profile(true))
		answers.append(_attack_ids(ai).size())
	assert_eq(answers[0], answers[1])


## The search's node budget still bounds it with multi-blockers on both
## sides: the extra blocks are read at the leaves, never walked, and the
## same board gives the same answer twice.
func test_the_budget_still_bounds_the_search() -> void:
	for _i in 2:
		put_battlefield(US, "Two-Headed Giant of Foriys")
		put_battlefield(THEM, "Two-Headed Giant of Foriys")
	for _i in 3:
		put_battlefield(US, "Grizzly Bears")
		put_battlefield(THEM, "Grizzly Bears")
	g.players[US].life = 4
	var ai := _ai(_profile(true, false))
	var mine := _creatures(US)
	var answers := []
	for _i in 2:
		var model := ai._build_combat_model(g, mine, _creatures(THEM), mine, THEM)
		model.budget = 300
		answers.append(model.best_attack((1 << mine.size()) - 1))
		# 32 candidate attacks (the five-body powerset), each a slice of
		# MIN_SLICE leaves plus the last level's overshoot.
		assert_lte(model.total_nodes, 32 * (CombatSearch.MIN_SLICE + 256))
	assert_eq(answers[0], answers[1])
