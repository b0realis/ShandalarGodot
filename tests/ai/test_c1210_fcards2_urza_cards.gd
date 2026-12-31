extends GameTest
## THE URZA BLOCK'S CARDS THE COMPUTER PLAYED POORLY (AI campaign
## 2026-12-10, fcards2; engine/ai/urza_cards.gd). Seat 0 is the computer.
##  * Fend Off (and Warning, the same shape): a combat trick once blocks
##    are declared, on the creature whose combat damage costs us the most —
##    [member AiProfile.fends_combat_damage].
##  * Okk ("can't block unless a creature with greater power also
##    blocks"): the block plan gives it its companion, or is made without
##    it; it never leaves an attacker unblocked that the plan without Okk
##    would have blocked — [member AiProfile.blocks_with_companions].
##  * Serra's Hymn: the X divided between several of our creatures that a
##    sweep or a combat kills at once — [member AiProfile.splits_prevention].
##  * Hymn to Tourach: never cast into an empty hand — [member
##    AiProfile.holds_empty_discards].
##  * Donate: both sides of the gift — a toll that kills them (or us) at
##    the next upkeep, the escape they can pay, the body they get —
##    [member AiProfile.weighs_gifts].
## Each has its off arm (the pilot as before), and the decisions a hidden
## zone could sway replay with the opponent's hand and both libraries
## changed (docs/fair-play.md).

const UC := preload("res://engine/ai/urza_cards.gd")


## Fallen Empires (Hymn to Tourach), Ice Age (Warning), the Urza block.
const PACKS := ["pack-2", "pack-3", "pack-10"]


func before_each() -> void:
	for id in PACKS: CardPacks.set_enabled(id, true)
	super()
	g.rules.set_edition("modern")


func after_each() -> void:
	g = null
	for id in PACKS: CardPacks.set_enabled(id, false)


func _pilot(profile: AiProfile, on := true) -> AiPlayer:
	profile.mistake_chance = 0.0
	profile.develops_late = false
	profile.fends_combat_damage = on
	profile.blocks_with_companions = on
	profile.splits_prevention = on
	profile.holds_empty_discards = on
	profile.weighs_gifts = on
	var ai := AiPlayer.new(0, profile)
	g.set_agent(0, ai)
	return ai


func _lands(pid: int, land: String, n: int) -> void:
	for _i in n:
		put_battlefield(pid, land)


## Seat 1 attacks with [param attackers] on its first turn; [param ai]
## (seat 0) responds and blocks — or [param blocks] is declared for it.
## Runs to the end of combat; returns the blocks declared and the lines.
func _defend(ai: AiPlayer, attackers: Array, blocks: Variant = null) -> Dictionary:
	var guard := 0
	while not (g.active_player == 1 and g.awaiting_attackers) and guard < 400:
		_advance_once()
		guard += 1
	assert_ok(g.declare_attackers(1, attackers))
	var declared := {}
	var lines: Array = []
	guard = 0
	while not g.game_over and guard < 300:
		guard += 1
		if g.current_step() >= Mtg.Step.COMBAT_END and g.stack.is_empty() \
				and not g.awaiting_blockers:
			break
		if g.awaiting_blockers and g.block_chooser() == 0:
			if blocks is Dictionary:
				assert_ok(g.declare_blockers(0, blocks))
			else:
				lines.append(ai.act(g))
			declared = g.combat.blocks.duplicate()
			continue
		if g.priority_player == 0:
			var line := ai.act(g)
			lines.append(line)
			if line == "":
				g.pass_priority(0)
			continue
		assert_ok(g.pass_priority(g.priority_player))
	return {"blocks": declared, "lines": lines}


## Seat 0 attacks with [param attackers] (its first turn), seat 1 blocks
## with [param blocks]; the computer acts whenever it holds priority.
func _attack(ai: AiPlayer, attackers: Array, blocks: Dictionary) -> Array:
	advance_to_step(Mtg.Step.DECLARE_ATTACKERS)
	assert_ok(g.declare_attackers(0, attackers))
	var lines: Array = []
	var guard := 0
	while not g.game_over and guard < 300:
		guard += 1
		if g.current_step() >= Mtg.Step.COMBAT_END and g.stack.is_empty() \
				and not g.awaiting_blockers:
			break
		if g.awaiting_blockers:
			assert_ok(g.declare_blockers(1, blocks))
			continue
		if g.priority_player == 0:
			var line := ai.act(g)
			lines.append(line)
			if line == "":
				g.pass_priority(0)
			continue
		assert_ok(g.pass_priority(g.priority_player))
	return lines


func _cast_line(lines: Array, card_name: String) -> String:
	for line in lines:
		if String(line).contains(card_name):
			return line
	return ""


# ------------------------------------------------------------- the knobs --

func test_the_presets_carry_what_measured_well() -> void:
	for p in [AiProfile.apprentice(), AiProfile.magician(), AiProfile.sorcerer(), AiProfile.wizard()]:
		for knob in ["fends_combat_damage", "blocks_with_companions", "splits_prevention", "weighs_gifts"]:
			assert_true(bool(p.get(knob)), "%s %s" % [p.profile_name, knob])
		# A wash at the Magician (14 games won, 12 lost of those it changed).
		assert_false(p.holds_empty_discards, p.profile_name)


func test_a_bare_profile_keeps_every_new_reading_off() -> void:
	var bare := AiProfile.new()
	for knob in ["fends_combat_damage", "blocks_with_companions", "splits_prevention",
			"holds_empty_discards", "weighs_gifts"]:
		assert_false(bool(bare.get(knob)), knob)


# --------------------------------------------------------------- Fend Off --

func _fend_board(life: int, attacker := "Craw Wurm") -> CardInstance:
	advance_to_step(Mtg.Step.MAIN1)
	_lands(0, "Plains", 2)
	give_hand(0, "Fend Off")
	var wurm := put_battlefield(1, attacker)
	g.players[0].life = life
	return wurm


func test_fend_off_stops_a_lethal_attacker() -> void:
	for profile in [AiProfile.magician(), AiProfile.sorcerer(), AiProfile.wizard()]:
		before_each()
		var ai := _pilot(profile)
		var wurm := _fend_board(5)
		var run := _defend(ai, [wurm.id], {})
		var who: String = (profile as AiProfile).profile_name
		assert_ne(_cast_line(run["lines"], "Fend Off"), "", who + ": " + str(run["lines"]))
		assert_false(g.game_over, who)
		assert_eq(g.players[0].life, 5, who + ": the Wurm's damage is prevented")


func test_off_arm_takes_the_lethal_hit() -> void:
	var ai := _pilot(AiProfile.wizard(), false)
	var wurm := _fend_board(5)
	var run := _defend(ai, [wurm.id], {})
	assert_eq(_cast_line(run["lines"], "Fend Off"), "", "the pilot as before: no reading")
	assert_true(g.game_over)


func test_fend_off_saves_our_blocker() -> void:
	var ai := _pilot(AiProfile.wizard())
	advance_to_step(Mtg.Step.MAIN1)
	_lands(0, "Plains", 2)
	var fend := give_hand(0, "Fend Off")
	var giant := put_battlefield(1, "Hill Giant")
	var knight := put_battlefield(0, "White Knight")
	_defend(ai, [giant.id], {knight.id: giant.id})
	assert_eq(fend.zone, Mtg.Zone.GRAVEYARD, "cast")
	assert_eq(knight.zone, Mtg.Zone.BATTLEFIELD, "the Giant's damage is prevented")


func test_fend_off_saves_our_attacker_from_their_blocker() -> void:
	var ai := _pilot(AiProfile.wizard())
	advance_to_step(Mtg.Step.MAIN1)
	_lands(0, "Plains", 2)
	var fend := give_hand(0, "Fend Off")
	var giant := put_battlefield(0, "Hill Giant")
	var angel := put_battlefield(1, "Serra Angel")
	var lines := _attack(ai, [giant.id], {angel.id: giant.id})
	assert_ne(_cast_line(lines, "Fend Off"), "", str(lines))
	assert_eq(fend.zone, Mtg.Zone.GRAVEYARD)
	assert_eq(giant.zone, Mtg.Zone.BATTLEFIELD, "their blocker deals nothing")
	assert_eq(angel.zone, Mtg.Zone.BATTLEFIELD, "the Giant's three do not kill the Angel")


func test_fend_off_waits_for_a_swing_worth_the_card() -> void:
	var ai := _pilot(AiProfile.wizard())
	var bears := _fend_board(20, "Grizzly Bears")
	var run := _defend(ai, [bears.id], {})
	assert_eq(_cast_line(run["lines"], "Fend Off"), "", "two points at twenty: cycle it instead")
	assert_eq(g.players[0].life, 18)


func test_fend_off_is_never_aimed_at_a_creature_of_ours() -> void:
	var ai := _pilot(AiProfile.wizard())
	advance_to_step(Mtg.Step.MAIN1)
	_lands(0, "Plains", 2)
	var fend := give_hand(0, "Fend Off")
	var giant := put_battlefield(0, "Hill Giant")
	var bears := put_battlefield(1, "Grizzly Bears")
	_attack(ai, [giant.id], {bears.id: giant.id})
	assert_eq(fend.zone, Mtg.Zone.HAND, "our Giant kills their Bears and lives: nothing to fend")


func test_warning_is_read_by_its_shape() -> void:
	var ai := _pilot(AiProfile.wizard())
	advance_to_step(Mtg.Step.MAIN1)
	_lands(0, "Plains", 1)
	var warning := give_hand(0, "Warning")
	var wurm := put_battlefield(1, "Craw Wurm")
	g.players[0].life = 6
	_defend(ai, [wurm.id], {})
	assert_eq(warning.zone, Mtg.Zone.GRAVEYARD)
	assert_eq(g.players[0].life, 6)


func test_fend_off_under_the_1997_rules() -> void:
	g.rules.set_edition("fifth")
	var ai := _pilot(AiProfile.wizard())
	var wurm := _fend_board(5)
	_defend(ai, [wurm.id], {})
	assert_false(g.game_over)
	assert_eq(g.players[0].life, 5)


func test_fend_off_ignores_their_hidden_zones() -> void:
	var answers: Array = []
	for variant in 2:
		before_each()
		var ai := _pilot(AiProfile.wizard())
		var wurm := _fend_board(5)
		if variant == 1:
			for card_name in ["Lightning Bolt", "Giant Growth", "Fog"]:
				give_hand(1, card_name)
			g.players[1].library.reverse()
			g.players[0].library.reverse()
		var run := _defend(ai, [wurm.id], {})
		answers.append(_cast_line(run["lines"], "Fend Off"))
		after_each()
	assert_eq(answers[0], answers[1])


# -------------------------------------------------------------------- Okk --

func _okk_defence(theirs: Array, ours: Array, life: int, profile: AiProfile,
		on := true) -> Dictionary:
	var ai := _pilot(profile, on)
	advance_to_step(Mtg.Step.MAIN1)
	var mine: Array = []
	for n in ours: mine.append(put_battlefield(0, n))
	var attackers: Array = []
	for n in theirs: attackers.append(put_battlefield(1, n))
	g.players[0].life = life
	var ids: Array = []
	for a in attackers: ids.append(a.id)
	var run := _defend(ai, ids)
	run["ours"] = mine
	run["theirs"] = attackers
	return run


func test_okk_and_its_companion_meet_the_lone_giant() -> void:
	for profile in [AiProfile.apprentice(), AiProfile.magician(), AiProfile.sorcerer(), AiProfile.wizard()]:
		before_each()
		var run := _okk_defence(["Hill Giant"], ["Okk", "Craw Wurm"], 3, profile)
		var who: String = (profile as AiProfile).profile_name
		assert_false(g.game_over, who + ": " + str(run["blocks"]))
		assert_eq(g.players[0].life, 3, who)
		assert_eq((run["theirs"][0] as CardInstance).zone, Mtg.Zone.GRAVEYARD, who + ": the Giant dies")
		for body in run["ours"]:
			assert_eq((body as CardInstance).zone, Mtg.Zone.BATTLEFIELD, who)


func test_okk_off_arm_leaves_the_giant_unblocked() -> void:
	_okk_defence(["Hill Giant"], ["Okk", "Craw Wurm"], 3, AiProfile.wizard(), false)
	assert_true(g.game_over, "the pilot as before: the plan's Okk is trimmed, nobody blocks")


func test_okk_beside_a_flyer_we_cannot_block() -> void:
	for profile in [AiProfile.magician(), AiProfile.wizard()]:
		before_each()
		var run := _okk_defence(["Hill Giant", "Serra Angel"], ["Okk", "Craw Wurm"], 7, profile)
		var who: String = (profile as AiProfile).profile_name
		assert_false(g.game_over, who + ": " + str(run["blocks"]))
		assert_eq(g.players[0].life, 3, who + ": the Angel's four, not the Giant's three")


func test_without_a_surviving_companion_the_plan_is_made_without_okk() -> void:
	for profile in [AiProfile.magician(), AiProfile.wizard()]:
		before_each()
		var run := _okk_defence(["Craw Wurm"], ["Okk", "Shivan Dragon"], 6, profile)
		var who: String = (profile as AiProfile).profile_name
		assert_false(g.game_over, who + ": a lethal Wurm is blocked: " + str(run["blocks"]))
		assert_false((run["blocks"] as Dictionary).is_empty(), who)


func test_okk_still_pairs_with_a_bigger_blocker_elsewhere() -> void:
	var run := _okk_defence(["Hill Giant", "Hill Giant"], ["Okk", "Fire Elemental"], 20,
		AiProfile.wizard())
	assert_eq((run["blocks"] as Dictionary).size(), 2, str(run["blocks"]))
	assert_eq(g.players[0].life, 20)


func test_a_board_without_okk_is_left_exactly_as_planned() -> void:
	var ai := _pilot(AiProfile.wizard())
	advance_to_step(Mtg.Step.MAIN1)
	var wurm := put_battlefield(0, "Craw Wurm")
	var giant := put_battlefield(1, "Hill Giant")
	var plan := {wurm.id: giant.id}
	var free: Array[CardInstance] = [wurm]
	var attackers: Array[CardInstance] = [giant]
	assert_same(UC.settle_companions(g, ai, attackers, free, plan), plan,
		"no companion-bound body: the very same plan back")


func test_okk_attacks_only_beside_a_bigger_attacker() -> void:
	var ai := _pilot(AiProfile.wizard())
	var okk := put_battlefield(0, "Okk")
	var bears := put_battlefield(0, "Grizzly Bears")
	advance_to_step(Mtg.Step.MAIN1)
	var guard := 0
	while not g.awaiting_attackers and guard < 40:
		if g.priority_player == 0:
			var line := ai.act(g)
			if line == "" or line == "pass": g.pass_priority(0)
		else:
			g.pass_priority(1)
		guard += 1
	ai.act(g)
	assert_false(g.combat.attackers.has(okk.id), "no creature with greater power attacks")
	assert_true(g.combat.attackers.has(bears.id))


# ----------------------------------------------------------- Serra's Hymn --

func _their_main() -> void:
	var guard := 0
	while not (g.active_player == 1 and g.current_step() == Mtg.Step.MAIN1) \
			and not g.game_over and guard < 400:
		_advance_once()
		guard += 1


func _quake_at(ai: AiPlayer, x: int) -> Array:
	_their_main()
	var quake := give_hand(1, "Earthquake")
	add_mana(1, Mtg.ManaColor.R, x + 1)
	assert_ok(g.cast_spell(1, quake, [], x))
	assert_ok(g.pass_priority(1))
	var lines: Array = []
	var guard := 0
	while not g.stack.is_empty() and guard < 40:
		if g.priority_player == 0:
			lines.append(ai.act(g))
			if lines.back() == "": g.pass_priority(0)
		else:
			g.pass_priority(1)
		guard += 1
	return lines


func test_the_hymn_splits_between_two_creatures_a_sweep_kills() -> void:
	var ai := _pilot(AiProfile.wizard())
	var hymn := put_battlefield(0, "Serra's Hymn")
	g.add_counters(hymn, "verse", 2)
	var b1 := put_battlefield(0, "Grizzly Bears")
	var b2 := put_battlefield(0, "Grizzly Bears")
	var lines := _quake_at(ai, 2)
	assert_true(lines.has("activated Serra's Hymn"), str(lines))
	assert_eq(b1.zone, Mtg.Zone.BATTLEFIELD, "one point of the two: a 2/2 lives through 1")
	assert_eq(b2.zone, Mtg.Zone.BATTLEFIELD, "and the other point")
	assert_eq(g.players[0].life, 18)


func test_the_points_left_over_go_to_our_life() -> void:
	var ai := _pilot(AiProfile.wizard())
	var hymn := put_battlefield(0, "Serra's Hymn")
	g.add_counters(hymn, "verse", 3)
	var b1 := put_battlefield(0, "Grizzly Bears")
	var b2 := put_battlefield(0, "Grizzly Bears")
	_quake_at(ai, 2)
	assert_eq(b1.zone, Mtg.Zone.BATTLEFIELD)
	assert_eq(b2.zone, Mtg.Zone.BATTLEFIELD)
	assert_eq(g.players[0].life, 19, "the third point shields us")


func test_the_hymn_splits_between_two_dying_blockers() -> void:
	var ai := _pilot(AiProfile.wizard())
	advance_to_step(Mtg.Step.MAIN1)
	var hymn := put_battlefield(0, "Serra's Hymn")
	g.add_counters(hymn, "verse", 4)
	var b1 := put_battlefield(0, "Grizzly Bears")
	var b2 := put_battlefield(0, "Grizzly Bears")
	var g1 := put_battlefield(1, "Hill Giant")
	var g2 := put_battlefield(1, "Hill Giant")
	_defend(ai, [g1.id, g2.id], {b1.id: g1.id, b2.id: g2.id})
	assert_eq(hymn.zone, Mtg.Zone.GRAVEYARD, "cashed")
	assert_eq(b1.zone, Mtg.Zone.BATTLEFIELD)
	assert_eq(b2.zone, Mtg.Zone.BATTLEFIELD)


func test_the_hymn_off_arm_saves_one_bear() -> void:
	var ai := _pilot(AiProfile.wizard(), false)
	var hymn := put_battlefield(0, "Serra's Hymn")
	g.add_counters(hymn, "verse", 2)
	var b1 := put_battlefield(0, "Grizzly Bears")
	var b2 := put_battlefield(0, "Grizzly Bears")
	_quake_at(ai, 2)
	var alive := 0
	for b in [b1, b2]:
		if b.zone == Mtg.Zone.BATTLEFIELD: alive += 1
	assert_eq(alive, 1, "the pilot as before: the whole X on one target")


func test_one_victim_still_takes_the_whole_x() -> void:
	var ai := _pilot(AiProfile.wizard())
	var hymn := put_battlefield(0, "Serra's Hymn")
	g.add_counters(hymn, "verse", 3)
	var unicorn := put_battlefield(0, "Pearled Unicorn")
	_their_main()
	var bolt := give_hand(1, "Lightning Bolt")
	add_mana(1, Mtg.ManaColor.R)
	assert_ok(g.cast_spell(1, bolt, [TargetRef.card(unicorn)]))
	assert_ok(g.pass_priority(1))
	var cash: Dictionary = preload("res://engine/ai/urza_tactics.gd").option(g, ai, hymn, 0, "RESPONSE")
	assert_eq((cash["targets"] as Array).size(), 1, "a lone target absorbs the total")
	assert_eq((cash["targets"][0] as TargetRef).instance_id, unicorn.id)


# -------------------------------------------------------- Hymn to Tourach --

func _discard_turn(profile: AiProfile, their_hand: int, on := true) -> CardInstance:
	var ai := _pilot(profile, on)
	advance_to_step(Mtg.Step.MAIN1)
	g.players[0].lands_played_this_turn = 99
	_lands(0, "Swamp", 2)
	var hymn := give_hand(0, "Hymn to Tourach")
	for _i in their_hand: give_hand(1, "Lightning Bolt")
	for _i in 3:
		ai.act(g)
		resolve_stack()
		if hymn.zone != Mtg.Zone.HAND: break
	return hymn


func test_hymn_to_tourach_waits_for_a_hand() -> void:
	for profile in [AiProfile.apprentice(), AiProfile.magician(), AiProfile.sorcerer(), AiProfile.wizard()]:
		before_each()
		var hymn := _discard_turn(profile, 0)
		assert_eq(hymn.zone, Mtg.Zone.HAND, (profile as AiProfile).profile_name)


func test_hymn_to_tourach_hits_their_hand() -> void:
	for profile in [AiProfile.apprentice(), AiProfile.magician(), AiProfile.sorcerer(), AiProfile.wizard()]:
		before_each()
		var hymn := _discard_turn(profile, 3)
		var who: String = (profile as AiProfile).profile_name
		assert_eq(hymn.zone, Mtg.Zone.GRAVEYARD, who)
		assert_eq(g.players[1].hand.size(), 1, who + ": aimed at the opponent")


## With this reading off, the general one (issue #42, 2026-12-31:
## spell_timing.gd `_surely_nothing`) keeps the card all the same.
func test_hymn_to_tourach_off_arm_is_held_by_the_general_rule() -> void:
	var hymn := _discard_turn(AiProfile.magician(), 0, false)
	assert_eq(hymn.zone, Mtg.Zone.HAND, "nobody casts it at an empty hand")


# ----------------------------------------------------------------- Donate --

func _donate(body_name: String, their_life: int, our_life: int, on := true,
		their_lands: Array = []) -> CardInstance:
	var ai := _pilot(AiProfile.wizard(), on)
	_lands(0, "Island", 3)
	var body := put_battlefield(0, body_name)
	for land in their_lands: put_battlefield(1, land)
	g.players[1].life = their_life
	g.players[0].life = our_life
	var donate := give_hand(0, "Donate")
	advance_to_step(Mtg.Step.MAIN1)
	g.players[0].lands_played_this_turn = 99
	for _i in 3:
		if donate.zone != Mtg.Zone.HAND: break
		ai.act(g)
		resolve_stack()
	return body


func test_donate_hands_juzam_to_a_player_it_kills() -> void:
	var djinn := _donate("Juzám Djinn", 1, 20)
	assert_eq(djinn.controller_id, 1, "their upkeep comes before their attack")


func test_donate_hands_away_the_juzam_that_kills_us() -> void:
	put_battlefield(0, "Wall of Stone")   # their 5/5 meets it next turn
	var djinn := _donate("Juzám Djinn", 20, 1)
	assert_eq(djinn.controller_id, 1)


func test_donate_keeps_the_juzam_whose_swing_would_kill_us_first() -> void:
	var djinn := _donate("Juzám Djinn", 20, 1)
	assert_eq(djinn.controller_id, 0, "their attack comes before our upkeep: nothing gained")


func test_donate_keeps_juzam_at_twenty() -> void:
	var djinn := _donate("Juzám Djinn", 20, 20)
	assert_eq(djinn.controller_id, 0, "a 5/5 for a point a turn is their bargain")


func test_donate_off_arm_keeps_juzam_from_a_dying_player() -> void:
	var djinn := _donate("Juzám Djinn", 1, 20, false)
	assert_eq(djinn.controller_id, 0, "the pilot as before")


func test_donate_never_hands_force_of_nature_to_a_green_player() -> void:
	var force := _donate("Force of Nature", 8, 20, true,
		["Forest", "Forest", "Forest", "Forest"])
	assert_eq(force.controller_id, 0, "they pay {G}{G}{G}{G} and keep an 8/8")


func test_donate_force_of_nature_kills_a_player_without_green() -> void:
	var force := _donate("Force of Nature", 8, 20, true, ["Island", "Island", "Island", "Island"])
	assert_eq(force.controller_id, 1)


func test_donate_never_feeds_the_lord_to_a_player_with_creatures() -> void:
	put_battlefield(0, "Grizzly Bears")   # our own fodder: the Lord is no doom to us
	put_battlefield(0, "Grizzly Bears")
	var ai_lord := _donate_lord(20, true)
	assert_eq(ai_lord.controller_id, 0, "they sacrifice their Bears and keep a 7/7 flier")


func test_donate_lord_of_the_pit_kills_a_player_with_no_creature() -> void:
	var ai_lord := _donate_lord(7, false)
	assert_eq(ai_lord.controller_id, 1)


func _donate_lord(their_life: int, fed: bool) -> CardInstance:
	if fed: put_battlefield(1, "Grizzly Bears")
	return _donate("Lord of the Pit", their_life, 20)


func test_donate_still_hands_over_the_agent_that_is_killing_us() -> void:
	var agent := put_battlefield(0, "Sleeper Agent")
	g.change_control(agent, 0)
	var ai := _pilot(AiProfile.wizard())
	_lands(0, "Island", 3)
	g.players[0].life = 5
	var donate := give_hand(0, "Donate")
	advance_to_step(Mtg.Step.MAIN1)
	g.players[0].lands_played_this_turn = 99
	for _i in 3:
		if donate.zone != Mtg.Zone.HAND: break
		ai.act(g)
		resolve_stack()
	assert_eq(agent.controller_id, 1)


func test_donate_ignores_their_hidden_zones() -> void:
	var answers: Array = []
	for variant in 2:
		before_each()
		if variant == 1:
			for card_name in ["Lightning Bolt", "Swords to Plowshares", "Disenchant"]:
				give_hand(1, card_name)
			g.players[1].library.reverse()
			g.players[0].library.reverse()
		var djinn := _donate("Juzám Djinn", 1, 20)
		answers.append(djinn.controller_id)
		after_each()
	assert_eq(answers[0], answers[1])
