extends GameTest
## ROUND 7, THE WEAPON'S LEFTOVERS (docs/ROADMAP.md "Version 0.70.17",
## "Left:"), the computer's combat (engine/ai/combat_reads.gd):
##  1. THRAN WEAPONRY, the weapon of ALL creatures ("{2}, {T}: All
##     creatures get +2/+2 for as long as this artifact remains tapped", "You
##     may choose not to untap …"): taken up when our side gains more than
##     theirs, used after the blocks when it turns the fights our way more
##     than theirs (the engine's own combat damage forecast), and the untap
##     step's question answered by the same comparison.
##  2. THE WEAPON TRICK IN GANG FIGHTS: an attacker blocked by several
##     creatures and a blocker of several attackers are judged as the
##     engine deals the damage (lethal first, in order), not one on one.
##  3. THE BLOCK'S PLANNED BREATHS FIRST: an ability of ours in a declared
##     combat no longer spends the mana the block declaration was priced
##     with ([method AiPlayer._combat_planned_pumps]).
## Each beside the gate's null arm ([member AiProfile.forecasts_tactics]
## off: the pilot as it was).

const COMBAT_READS := preload("res://engine/ai/combat_reads.gd")
const THRAN := "Thran Weaponry"
const TAWNOS := "Tawnos's Weaponry"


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


func _holders() -> Array:
	return _rungs().filter(func(p: AiProfile) -> bool: return p.holds_instants)


func _null(base: AiProfile = null) -> AiProfile:
	var p := base if base != null else AiProfile.wizard()
	p.mistake_chance = 0.0
	p.forecasts_tactics = false
	return p


## One turn with the pilot in seat 0 — ours from the first main phase, or
## theirs whole. [param s]: field (ours), theirs, attack (theirs, declared
## on their turn), block (ours name -> theirs name or names, declared for
## the pilot), ours_attack (ours, declared for the pilot on its turn),
## their_block (theirs name -> ours name), life, their_life. The lines the
## pilot spoke ("step: line") and every permanent by its name.
func _turn(p: AiProfile, s: Dictionary, their_turn := false) -> Dictionary:
	before_each()
	var ai := AiPlayer.new(0, p)
	g.set_agent(0, ai)
	advance_to_step(Mtg.Step.MAIN1)
	if their_turn:
		advance_to_next_turn()
	g.players[0].life = int(s.get("life", 20))
	g.players[1].life = int(s.get("their_life", 20))
	var by_name := {}
	for n in s.get("field", []): by_name[n] = put_battlefield(0, n)
	var ids: Array = []
	for n in s.get("theirs", []): by_name["their " + n] = put_battlefield(1, n)
	for n in s.get("attack", []):
		by_name["their " + n] = put_battlefield(1, n)
		ids.append(by_name["their " + n].id)
	g.recalculate()
	var out := {"did": [], "at": by_name, "ai": ai, "blocks": {}}
	var turn := g.turn_number
	var guard := 0
	while g.turn_number == turn and not g.game_over and guard < 300:
		guard += 1
		if g.awaiting_attackers:
			if g.active_player == 1: assert_ok(g.declare_attackers(1, ids))
			elif s.has("ours_attack"):
				var ours: Array = []
				for n in s["ours_attack"]: ours.append(by_name[n].id)
				assert_ok(g.declare_attackers(0, ours))
			else: ai.act(g)
		elif g.awaiting_blockers:
			if g.active_player == 0:
				var plan := {}
				for n in s.get("their_block", {}):
					var target: CardInstance = by_name[String(s["their_block"][n])]
					if g.combat.attackers.has(target.id):   # only an attacker that attacked
						plan[by_name["their " + n].id] = target.id
				assert_ok(g.declare_blockers(1, plan))
			elif s.has("block"):
				var plan := {}
				for n in s["block"]:
					var against: Variant = s["block"][n]
					if against is Array:
						var several: Array = []
						for m in against: several.append(by_name["their " + String(m)].id)
						plan[by_name[n].id] = several
					else:
						plan[by_name[n].id] = by_name["their " + String(against)].id
				assert_ok(g.declare_blockers(0, plan))
			else:
				ai.act(g)
				for id in g.combat.blocks:
					out["blocks"][g.find_instance(int(id)).data.card_name] = \
						g.find_instance(int(g.combat.blocks[id])).data.card_name
		elif g.priority_player == 0:
			var at := Mtg.step_name(g.current_step())
			var line := ai.act(g)
			if line == "": g.pass_priority(0)
			elif line != "pass" and line != "played a land": out["did"].append("%s: %s" % [at, line])
		else:
			g.pass_priority(g.priority_player)
	return out


func _holds(weapon: CardInstance) -> int:
	return int(weapon.memory.get("holding", -1)) if weapon.tapped else -1


## Did the pilot activate [param card_name] in [param step]?
func _did(r: Dictionary, step: int, card_name: String) -> bool:
	for line in r["did"]:
		if String(line) == "%s: activated %s" % [Mtg.step_name(step), card_name]:
			return true
	return false


func _alive(inst: CardInstance) -> bool:
	return inst.zone == Mtg.Zone.BATTLEFIELD


# ------------------------------------------------------ 1. Thran Weaponry --

## THE SWEEP: the one card of the pool that pumps ALL creatures for as long
## as it stays tapped. It is no weapon of one creature.
func test_the_pool_has_one_weapon_of_all_creatures() -> void:
	var found: Array = []
	for card_name in CardRegistry.all_names():
		if COMBAT_READS.is_global_weapon(CardRegistry.get_card(card_name)): found.append(card_name)
	assert_eq(found, [THRAN])
	assert_false(COMBAT_READS.is_weapon(CardRegistry.get_card(THRAN)))
	assert_eq(COMBAT_READS.global_weapon_line("{2}, {T}: All creatures get +2/+2 for as long as this artifact remains tapped."), [2, 2])
	assert_eq(COMBAT_READS.global_weapon_line("{2}, {T}: Target creature gets +1/+1 for as long as Tawnos's Weaponry remains tapped."), [])


## Our side gains more (nothing of theirs at all): taken up before the
## attack, on every rung, and the attack lands +2 a body. Gate off: never.
func test_it_is_taken_up_when_our_side_gains_more() -> void:
	var board := {"field": [THRAN, "Grizzly Bears", "Air Elemental", "Island", "Island"]}
	for p in _rungs():
		var r := _turn(p, board)
		assert_true(r["at"][THRAN].tapped, p.profile_name + ": " + str(r["did"]))
		assert_eq(r["at"]["Air Elemental"].cur_power, 6, p.profile_name)
		assert_eq(g.players[1].life, 20 - 6 - 4, p.profile_name + ": and before the attack")
	var off := _turn(_null(), board)
	assert_false(off["at"][THRAN].tapped, "gate off: " + str(off["did"]))


## Their side gains more: left alone on our turn and on theirs.
func test_it_is_left_alone_when_their_side_gains_more() -> void:
	var board := {"field": [THRAN, "Grizzly Bears", "Island", "Island"],
		"theirs": ["Grizzly Bears", "Air Elemental", "Llanowar Elves"]}
	for p in _rungs():
		for theirs in [false, true]:
			var r := _turn(p, board, theirs)
			assert_false(r["at"][THRAN].tapped, "%s, their turn %s: %s" % [p.profile_name, theirs, str(r["did"])])


## THE TRICK, a gang: their Craw Wurm into our Elves and Lions lives (3 of
## its 4) and kills both. With +2/+2 for all the two deal 7 and the Wurm
## dies; it still kills both, and nothing else changes.
func test_it_turns_a_gang_fight_after_the_blocks() -> void:
	var board := {"field": [THRAN, "Llanowar Elves", "Savannah Lions", "Island", "Island"],
		"attack": ["Craw Wurm"], "block": {"Llanowar Elves": "Craw Wurm", "Savannah Lions": "Craw Wurm"}}
	for p in _holders():
		var r := _turn(p, board, true)
		assert_false(_alive(r["at"]["their Craw Wurm"]), p.profile_name + ": " + str(r["did"]))
		assert_true(_did(r, Mtg.Step.DECLARE_BLOCKERS, THRAN), p.profile_name + ": the trick")
	var off := _turn(_null(), board, true)
	assert_true(_alive(off["at"]["their Craw Wurm"]), "gate off: " + str(off["did"]))


## A trick that helps them more: our Hill Giant kills their Bears either
## way, and their unblocked Lions would hit for two more. Not in the
## combat; and at their end step the bodies left are even (the Giant and
## the Lions): not then either.
func test_it_is_no_trick_when_it_helps_them_more() -> void:
	var board := {"field": [THRAN, "Hill Giant", "Island", "Island"],
		"attack": ["Grizzly Bears", "Savannah Lions"], "block": {"Hill Giant": "Grizzly Bears"}}
	for p in _holders():
		var r := _turn(p, board, true)
		assert_false(r["at"][THRAN].tapped, p.profile_name + ": " + str(r["did"]))
		assert_eq(g.players[0].life, 18, p.profile_name)


## THE UNTAP STEP'S QUESTION, by the same comparison of the bodies that
## hold the bonus: kept while ours gain more, untapped once theirs do.
func test_the_untap_question() -> void:
	var options: Array[String] = ["Untap %s." % THRAN, "Don't untap."]
	var prompt := "Untap %s?" % THRAN
	for p in _rungs():
		before_each()
		var ai := AiPlayer.new(0, p)
		g.set_agent(0, ai)
		advance_to_step(Mtg.Step.MAIN1)
		var weapon := put_battlefield(0, THRAN)
		var bears := put_battlefield(0, "Grizzly Bears")
		var flier := put_battlefield(0, "Air Elemental")
		var elves := put_battlefield(1, "Llanowar Elves")
		add_mana(0, Mtg.ManaColor.U, 2)
		assert_ok(g.activate_ability(0, weapon, 0, []))
		resolve_stack()
		assert_eq(bears.cur_power, 4)
		assert_eq(elves.cur_power, 3)
		assert_eq(ai.answer_option(g, 0, prompt, options, 1), 1, p.profile_name + ": ours gain more")
		# A body of theirs arriving now gets nothing: still ours.
		var wurm := put_battlefield(1, "Craw Wurm")
		g.recalculate()
		assert_eq(wurm.cur_power, 6)
		assert_eq(ai.answer_option(g, 0, prompt, options, 1), 1, p.profile_name + ": the Wurm has none of it")
		# Ours gone: the bonus now lifts only theirs.
		g.destroy(flier)
		g.destroy(bears)
		g.recalculate()
		assert_eq(ai.answer_option(g, 0, prompt, options, 1), 0, p.profile_name + ": theirs alone")
		var off := AiPlayer.new(0, _null(p))   # last: it switches the rung's own gate off
		assert_eq(off.answer_option(g, 0, prompt, options, 1), 1, p.profile_name + ": gate off, the hint")


# ------------------------------------------ 2. the weapon trick in gangs --

## Their Craw Wurm into our Bears and Elves: three of its four. The +1/+1
## on either blocker is the fourth point, and the Wurm dies.
func test_the_weapon_turns_a_gang_block() -> void:
	var board := {"field": [TAWNOS, "Grizzly Bears", "Llanowar Elves", "Island", "Island"],
		"attack": ["Craw Wurm"], "block": {"Grizzly Bears": "Craw Wurm", "Llanowar Elves": "Craw Wurm"}}
	for p in _holders():
		var r := _turn(p, board, true)
		assert_false(_alive(r["at"]["their Craw Wurm"]), p.profile_name + ": " + str(r["did"]))
		assert_true(_did(r, Mtg.Step.DECLARE_BLOCKERS, TAWNOS), p.profile_name + ": the trick")
	var off := _turn(_null(), board, true)
	assert_true(_alive(off["at"]["their Craw Wurm"]), "gate off")


## Our Craw Wurm blocked by their Bears and Lions takes four, its last
## toughness; with the +1/+1 it lives, and still kills both.
func test_the_weapon_saves_an_attacker_blocked_by_two() -> void:
	var board := {"field": [TAWNOS, "Craw Wurm", "Island", "Island"],
		"theirs": ["Grizzly Bears", "Savannah Lions"], "ours_attack": ["Craw Wurm"],
		"their_block": {"Grizzly Bears": "Craw Wurm", "Savannah Lions": "Craw Wurm"}}
	for p in _holders():
		var r := _turn(p, board)
		assert_true(_alive(r["at"]["Craw Wurm"]), p.profile_name + ": " + str(r["did"]))
		assert_false(_alive(r["at"]["their Grizzly Bears"]), p.profile_name)
		assert_false(_alive(r["at"]["their Savannah Lions"]), p.profile_name)
		assert_eq(_holds(r["at"][TAWNOS]), r["at"]["Craw Wurm"].id, p.profile_name)
	var off := _turn(_null(), board)
	assert_false(_alive(off["at"]["Craw Wurm"]), "gate off")


## Our Two-Headed Giant blocks their Bears and Lions: four damage, its last
## toughness. With the +1/+1 it lives, and still kills both.
func test_the_weapon_saves_a_blocker_of_two() -> void:
	var board := {"field": [TAWNOS, "Two-Headed Giant of Foriys", "Island", "Island"],
		"attack": ["Grizzly Bears", "Savannah Lions"],
		"block": {"Two-Headed Giant of Foriys": ["Grizzly Bears", "Savannah Lions"]}}
	for p in _holders():
		var r := _turn(p, board, true)
		assert_true(_alive(r["at"]["Two-Headed Giant of Foriys"]), p.profile_name + ": " + str(r["did"]))
		assert_false(_alive(r["at"]["their Grizzly Bears"]), p.profile_name)
		assert_false(_alive(r["at"]["their Savannah Lions"]), p.profile_name)
	var off := _turn(_null(), board, true)
	assert_false(_alive(off["at"]["Two-Headed Giant of Foriys"]), "gate off")


# ------------------------------------- 3. the block's planned breaths first --

## Their Hill Giant and Bears into our Frozen Shade, Bears and Tawnos's
## Weaponry behind three Swamps. The pilot blocks the Giant with the Shade
## on the three breaths that make it a 3/4, and its Bears trades with
## theirs. The weapon's trick on our Bears used to come first: it took two
## of the three Swamps, the Shade died a 0/1 and the Giant lived. The
## breaths the block was declared on are bought first; the weapon then
## has no mana, and the trade stands.
func test_the_planned_breaths_come_before_an_ability() -> void:
	var board := {"field": ["Frozen Shade", "Grizzly Bears", TAWNOS, "Swamp", "Swamp", "Swamp"],
		"attack": ["Hill Giant", "Grizzly Bears"]}
	for p in [AiProfile.sorcerer(), AiProfile.wizard()]:
		p.mistake_chance = 0.0
		var r := _turn(p, board, true)
		var blocks: Dictionary = r["blocks"]
		assert_eq(blocks.get("Frozen Shade", ""), "Hill Giant", p.profile_name + ": the Shade's block " + str(blocks))
		assert_true(_alive(r["at"]["Frozen Shade"]), p.profile_name + ": " + str(r["did"]))
		assert_false(_alive(r["at"]["their Hill Giant"]), p.profile_name)
		assert_false(_did(r, Mtg.Step.DECLARE_BLOCKERS, TAWNOS), p.profile_name + ": no mana left for the weapon")
