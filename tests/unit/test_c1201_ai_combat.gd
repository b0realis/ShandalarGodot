extends GameTest
## CAMPAIGN 2026-12-01, the computer's combat (engine/ai/attack_first.gd,
## engine/ai/combat_reads.gd, engine/ai/ai_player.gd):
##
##  * A BODY THAT ATTACKS THE TURN IT IS CAST, beside a body of ours that
##    leaves when we cast it (Skittering Skirge / Skittering Horror's "When
##    you cast a creature spell, sacrifice this creature", Jackalope Herd's
##    "When you cast a spell, return this creature to its owner's hand"):
##    a Ball Lightning or a Viashino was held in the first main phase ("it
##    would cost our attack") and refused in the second ("it would be gone
##    before it could attack") — never cast. Its own attack now counts.
##  * THE DAMAGE THAT COMES BACK (Flesh Reaver, Jackal Pup): no attack and
##    no block whose own damage comes back lethal to the pilot, unless the
##    attack wins first.
##  * THE PLANNER ON A BIG BOARD: a Wall's own "can't attack" is not the
##    shape that sends attack_first's forecast round, and the cohort's pair
##    table answers as the predicates do.


const COMBAT_READS := preload("res://engine/ai/combat_reads.gd")


func before_all() -> void:
	CardPacks.set_enabled_many(CardPacks.available_ids(), true)


func after_each() -> void:
	g = null


func after_all() -> void:
	CardPacks.set_enabled_many(CardPacks.available_ids(), false)


func _rungs() -> Array:
	var out := [AiProfile.apprentice(), AiProfile.magician(), AiProfile.sorcerer(), AiProfile.wizard()]
	for p in out: p.mistake_chance = 0.0
	return out


func _null(base: AiProfile = null) -> AiProfile:
	var p := base if base != null else AiProfile.wizard()
	p.mistake_chance = 0.0
	p.forecasts_tactics = false
	return p


func _lands(land: String, n: int) -> Array:
	var out: Array = []
	for i in n: out.append(land)
	return out


## The pilot's whole turn from its first main phase (seat 0). [param s]:
## field, hand, theirs (untapped), life, their_life, blocks (the
## defender declares its blocks with this callable, else none). Returns
## attack (sorted names), lines ("step: line"), life (theirs at the end of
## the turn), our_life, hand (ours at the end), over, winner.
func _turn(p: AiProfile, s: Dictionary) -> Dictionary:
	super.before_each()
	advance_to_step(Mtg.Step.MAIN1)
	var ai := AiPlayer.new(0, p)
	g.set_agent(0, ai)
	g.players[0].life = int(s.get("life", 20))
	g.players[1].life = int(s.get("their_life", 20))
	for n in s.get("field", []): put_battlefield(0, n)
	for n in s.get("hand", []): give_hand(0, n)
	for n in s.get("theirs", []): put_battlefield(1, n)
	g.recalculate()
	var out := {"attack": [], "lines": [], "life": 0, "our_life": 0, "hand": [], "over": false, "winner": -1}
	var turn := g.turn_number
	var guard := 0
	while g.turn_number == turn and not g.game_over and guard < 300:
		guard += 1
		if g.awaiting_attackers:
			ai.act(g)
			for id in g.combat.attackers.keys(): out["attack"].append(g.find_instance(id).data.card_name)
			out["attack"].sort()
		elif g.awaiting_blockers:
			g.declare_blockers(1, {})
		elif g.priority_player == 0:
			var at := Mtg.step_name(g.current_step())
			var line := ai.act(g)
			if line == "": g.pass_priority(0)
			elif line != "pass" and line != "played a land": out["lines"].append("%s: %s" % [at, line])
		else:
			g.pass_priority(g.priority_player)
	out["life"] = g.players[1].life
	out["our_life"] = g.players[0].life
	for inst in g.players[0].hand: out["hand"].append(inst.data.card_name)
	out["over"] = g.game_over
	out["winner"] = g.winner
	return out


func _cast_in(r: Dictionary, card_name: String) -> String:
	for line in r["lines"]:
		if String(line).contains("cast " + card_name):
			return String(line).get_slice(":", 0)
	return ""


# ------------------------------------- the body that attacks when it is cast --

## Ball Lightning's six against the Skirge's three: the Ball Lightning is
## cast in the first main phase (the Skirge goes) and attacks.
func test_a_one_turn_haste_body_beside_a_skirge_is_cast_and_attacks() -> void:
	var board := {"field": ["Skittering Skirge"] + _lands("Mountain", 4), "hand": ["Ball Lightning"]}
	for p in _rungs():
		var r := _turn(p, board)
		assert_eq(r["attack"], ["Ball Lightning"], p.profile_name + ": " + str(r["lines"]))
		assert_eq(_cast_in(r, "Ball Lightning"), "First Main", p.profile_name)
		assert_eq(r["life"], 14, p.profile_name)


## The same beside a Skittering Horror (four) and a Jackalope Herd (four).
func test_the_same_beside_a_horror_and_a_herd() -> void:
	for keeper in ["Skittering Horror", "Jackalope Herd"]:
		var board := {"field": [keeper] + _lands("Mountain", 3) + ["Forest"], "hand": ["Ball Lightning"]}
		for p in _rungs():
			var r := _turn(p, board)
			assert_eq(r["attack"], ["Ball Lightning"], "%s %s: %s" % [keeper, p.profile_name, r["lines"]])
			assert_eq(r["life"], 14, keeper + " " + p.profile_name)


## A Viashino that goes back to hand at the end step is the same shape:
## Viashino Cutthroat's five against the Skirge's three.
func test_a_returning_haste_body_that_hits_harder_comes_first() -> void:
	var board := {"field": ["Skittering Skirge"] + _lands("Mountain", 4), "hand": ["Viashino Cutthroat"]}
	for p in _rungs():
		var r := _turn(p, board)
		assert_eq(r["attack"], ["Viashino Cutthroat"], p.profile_name + ": " + str(r["lines"]))
		assert_eq(r["life"], 15, p.profile_name)


## The same damage either way (Viashino Sandstalker's four, the Herd's
## four), or less (Viashino Sandscout's two against the Horror's four):
## the body of ours attacks and the one-turn card stays in hand — cast at
## the price of the Herd it would buy nothing, and after combat it would
## be gone before it could attack.
func test_a_one_turn_body_that_hits_no_harder_stays_in_hand() -> void:
	var boards := [
		[{"field": ["Jackalope Herd"] + _lands("Mountain", 2) + ["Forest"], "hand": ["Viashino Sandstalker"]},
			"Jackalope Herd", "Viashino Sandstalker", 16],
		[{"field": ["Skittering Horror"] + _lands("Mountain", 2), "hand": ["Viashino Sandscout"]},
			"Skittering Horror", "Viashino Sandscout", 16]]
	for row in boards:
		for p in _rungs():
			var r := _turn(p, row[0])
			assert_eq(r["attack"], [row[1]], "%s: %s" % [p.profile_name, r["lines"]])
			assert_true((r["hand"] as Array).has(row[2]), "%s: %s kept" % [p.profile_name, row[2]])
			assert_eq(r["life"], row[3], p.profile_name)


## A haste body that stays (Lightning Elemental's four against the
## Skirge's three) comes first; a smaller one (Raging Goblin's one) waits
## for the second main phase, as every card that costs our attack does.
func test_a_haste_body_that_stays_is_priced_by_its_attack() -> void:
	for p in _rungs():
		var big := _turn(p, {"field": ["Skittering Skirge"] + _lands("Mountain", 4), "hand": ["Lightning Elemental"]})
		assert_eq(big["attack"], ["Lightning Elemental"], p.profile_name + ": " + str(big["lines"]))
		assert_eq(big["life"], 16, p.profile_name)
		var small := _turn(p, {"field": ["Skittering Skirge"] + _lands("Mountain", 1), "hand": ["Raging Goblin"]})
		assert_eq(small["attack"], ["Skittering Skirge"], p.profile_name + ": " + str(small["lines"]))
		assert_eq(_cast_in(small, "Raging Goblin"), "Second Main", p.profile_name + ": " + str(small["lines"]))


# ----------------------------------------------- the damage that comes back --

## Flesh Reaver at four life against twenty: the attack would deal four
## back — it stays home. At four against four the attack wins first.
func test_a_reaver_does_not_attack_its_pilot_to_death() -> void:
	for p in _rungs():
		var r := _turn(p, {"field": ["Flesh Reaver"], "life": 4})
		assert_eq(r["attack"], [], p.profile_name)
		assert_eq(r["our_life"], 4, p.profile_name)
		assert_false(r["over"], p.profile_name)
		var win := _turn(p, {"field": ["Flesh Reaver"], "life": 4, "their_life": 4})
		assert_eq(win["attack"], ["Flesh Reaver"], p.profile_name)
		assert_eq(win["winner"], 0, p.profile_name + ": the attack wins first")
		var blocked := _turn(p, {"field": ["Flesh Reaver"], "life": 3, "theirs": ["Grizzly Bears"]})
		assert_eq(blocked["attack"], [], p.profile_name + ": into a blocker at three life")
	var off := _turn(_null(), {"field": ["Flesh Reaver"], "life": 4})
	assert_eq(off["attack"], ["Flesh Reaver"], "gate off: the attack as it was")


## At twenty life the Reaver attacks as it always did.
func test_a_reaver_with_life_to_spare_still_attacks() -> void:
	for p in _rungs():
		var r := _turn(p, {"field": ["Flesh Reaver"]})
		assert_eq(r["attack"], ["Flesh Reaver"], p.profile_name)


## Jackal Pup at two life: an untapped Grizzly Bears could block it and
## send two back — it stays home; with nothing to block it, it attacks.
func test_a_pup_does_not_attack_into_a_blocker_that_kills_its_pilot() -> void:
	for p in _rungs():
		var r := _turn(p, {"field": ["Jackal Pup"], "life": 2, "theirs": ["Grizzly Bears"]})
		assert_eq(r["attack"], [], p.profile_name)
		var open := _turn(p, {"field": ["Jackal Pup"], "life": 2})
		assert_eq(open["attack"], ["Jackal Pup"], p.profile_name)


## Their Grizzly Bears attack our Flesh Reaver's pilot at [param life]: the
## blockers declared and our life at the end of their turn.
func _their_bears(p: AiProfile, life: int, ours: String) -> Array:
	super.before_each()
	advance_to_next_turn()   # seat 1 active
	var ai := AiPlayer.new(0, p)
	g.set_agent(0, ai)
	g.players[0].life = life
	put_battlefield(0, ours)
	var bear := put_battlefield(1, "Grizzly Bears")
	g.recalculate()
	var guard := 0
	while not g.awaiting_attackers and guard < 50:
		guard += 1
		g.pass_priority(g.priority_player)
	g.declare_attackers(1, [bear.id])
	var blocked := -1
	guard = 0
	var turn := g.turn_number
	while g.turn_number == turn and guard < 200 and not g.game_over:
		guard += 1
		if g.awaiting_blockers:
			ai.act(g)
			blocked = g.combat.blockers_of(bear.id).size()
		elif g.priority_player == 0:
			if ai.act(g) == "": g.pass_priority(0)
		else:
			g.pass_priority(g.priority_player)
	return [blocked, g.players[0].life, g.game_over]


## At four life the Reaver's block sends four back where the Bears would
## deal two: no block, and the pilot lives at two. At twenty the block is
## made as before.
func test_a_reaver_does_not_block_its_pilot_to_death() -> void:
	for p in _rungs():
		var r := _their_bears(p, 4, "Flesh Reaver")
		assert_eq(r[0], 0, p.profile_name + ": no block")
		assert_eq(r[1], 2, p.profile_name)
		assert_false(r[2], p.profile_name)
		var easy := _their_bears(p, 20, "Flesh Reaver")
		assert_eq(easy[0], 1, p.profile_name + ": the block at twenty life")


## The printed lines read, and what is not one of them.
func test_the_reflections_read_off_the_printed_lines() -> void:
	super.before_each()
	var reaver := COMBAT_READS.reflect_of(put_battlefield(0, "Flesh Reaver"))
	assert_true(reaver["dealt"] and reaver["creature"] and reaver["player"], str(reaver))
	var pup := COMBAT_READS.reflect_of(put_battlefield(0, "Jackal Pup"))
	assert_true(pup["taken"], str(pup))
	var fiend := COMBAT_READS.reflect_of(put_battlefield(0, "Bellowing Fiend"))
	assert_eq(fiend["fixed"], 3, str(fiend))
	assert_false(fiend["player"], str(fiend))
	var caliph := COMBAT_READS.reflect_of(put_battlefield(0, "Emberwilde Caliph"))
	assert_true(caliph["dealt"] and caliph["player"], str(caliph))
	assert_eq(COMBAT_READS.reflect_of(put_battlefield(0, "Grizzly Bears")), {})
	assert_eq(COMBAT_READS.reflect_of(put_battlefield(0, "Hypnotic Specter")), {})


# ------------------------------------------------ the planner on a big board --

## A "can't attack" that is the card's own (a Wall's Defender reminder,
## "This creature can't attack unless ...", the card's name) or about
## attacks on us does not touch our attackers; Moat, Glacial Chasm, Evil
## Eye of Orms-by-Gore and Thundermare do.
func test_the_shape_reads_whose_attack_it_stops() -> void:
	var af := preload("res://engine/ai/attack_first.gd")
	for n in ["Wall of Stone", "Sea Serpent", "Veiled Serpent", "Propaganda"]:
		assert_false(af._arrival_shaped(CardRegistry.get_card(n)), n)
	for n in ["Moat", "Glacial Chasm", "Evil Eye of Orms-by-Gore", "Thundermare"]:
		assert_true(af._arrival_shaped(CardRegistry.get_card(n)), n)


## The attack we would declare is asked once per position for every
## shaped card in hand, not once per card.
func test_the_attack_is_asked_once_per_position() -> void:
	super.before_each()
	advance_to_step(Mtg.Step.MAIN1)
	var ai := AiPlayer.new(0, AiProfile.wizard())
	g.set_agent(0, ai)
	for n in ["Grizzly Bears", "Grizzly Bears", "Hill Giant"] + _lands("Mountain", 6) + _lands("Plains", 4):
		put_battlefield(0, n)
	var mare := give_hand(0, "Thundermare")
	var moat := give_hand(0, "Moat")
	g.recalculate()
	assert_ne(ai._cast_gate(g, mare), "", "the Thundermare waits")
	assert_ne(ai._cast_gate(g, moat), "", "the Moat waits")
	var asked := 0
	for key in (ai._cast_after["memo"] as Dictionary):
		if String(key).begins_with("attack|"):
			asked += 1
	assert_eq(asked, 1, "one attack for one position")


## The cohort's pair table gives the predicates' own answers: every risk
## and every group value on a mixed board, with the table and without.
func test_the_pair_table_answers_as_the_predicates() -> void:
	super.before_each()
	advance_to_step(Mtg.Step.MAIN1)
	var ai := AiPlayer.new(0, AiProfile.apprentice())
	g.set_agent(0, ai)
	var mine: Array[CardInstance] = []
	for n in ["Grizzly Bears", "Hill Giant", "Serra Angel", "Craw Wurm", "Llanowar Elves", "Drudge Skeletons"]:
		mine.append(put_battlefield(0, n))
	for n in ["Wall of Stone", "Frozen Shade", "Hill Giant", "Grizzly Bears", "White Knight"]:
		put_battlefield(1, n)
	for n in _lands("Swamp", 4): put_battlefield(1, n)
	g.recalculate()
	var blockers: Array[CardInstance] = ai._untapped_creatures(g, 1)
	var memo := {"dies": {}, "reach": {}}
	for inst in mine:
		assert_eq(ai._attack_risk(g, inst, blockers, 1, Vector2i.ZERO, memo),
			ai._attack_risk(g, inst, blockers, 1), inst.data.card_name)
	var group: Array[CardInstance] = []
	for inst in mine:
		group.append(inst)
		assert_almost_eq(ai._cohort_value(g, group, blockers, 1, memo),
			ai._cohort_value(g, group, blockers, 1), 0.0001, str(group.size()))
