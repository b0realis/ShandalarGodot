extends GameTest
## ROUND 6, THE OWNER'S PLAY NOTES OF 2026-11-27, the computer's combat
## (engine/ai/combat_reads.gd):
##  1. "Computer doesn't use Tawnos's Weaponry at all." THE PUMP THAT LASTS
##     WHILE TAPPED ("{2}, {T}: Target creature gets +1/+1 for as long as
##     this artifact remains tapped", "You may choose not to untap …") is
##     taken up at a quiet moment on the creature that carries it best,
##     kept for the blocks when blocks are to come and used there as the
##     trick that turns a fight, and kept tapped at the untap step until a
##     clearly better carrier is there.
##  2. "Computer didn't ping its Fungusaur at all." A REPEATABLE DAMAGE
##     ABILITY with no kill and no life in reach is aimed at our own
##     creature that grows from damage it lives through.
## Each beside the gate's null arm ([member AiProfile.forecasts_tactics]
## off: the pilot as it was).

const COMBAT_READS := preload("res://engine/ai/combat_reads.gd")
const WEAPON := "Tawnos's Weaponry"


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
## on their turn), block (ours name -> theirs name, declared for the
## pilot), life, their_life, marked (name -> damage on ours). The lines
## the pilot spoke ("step: line") and every permanent by its name.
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
	for n in s.get("marked", {}): by_name[n].damage = int(s["marked"][n])
	g.recalculate()
	var out := {"did": [], "at": by_name, "ai": ai}
	var turn := g.turn_number
	var guard := 0
	while g.turn_number == turn and not g.game_over and guard < 300:
		guard += 1
		if g.awaiting_attackers:
			if g.active_player == 0: ai.act(g)
			else: assert_ok(g.declare_attackers(1, ids))
		elif g.awaiting_blockers:
			if g.active_player == 0: g.declare_blockers(1, {})
			elif s.has("block"):
				var plan := {}
				for n in s["block"]: plan[by_name[n].id] = by_name["their " + String(s["block"][n])].id
				assert_ok(g.declare_blockers(0, plan))
			else: ai.act(g)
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


func _counters(inst: CardInstance) -> int:
	return int(inst.counters.get("+1/+1", 0))


# ------------------------------------------------------------ the weapon --

## THE SWEEP: every card of the pool that pumps a creature of our choice
## for as long as it stays tapped, and only helps.
func test_the_pool_has_these_weapons() -> void:
	var found: Array = []
	for card_name in CardRegistry.all_names():
		if COMBAT_READS.is_weapon(CardRegistry.get_card(card_name)): found.append(card_name)
	found.sort()
	assert_eq(found, ["Endoskeleton", "Spirit Shield", "Tawnos's Weaponry", "Zelyon Sword"])
	assert_eq(COMBAT_READS.weapon_line("{2}, {T}: Target creature gets +1/+1 for as long as Tawnos's Weaponry remains tapped."), [1, 1])
	assert_eq(COMBAT_READS.weapon_line("{2}, {T}: Target creature you control gets +2/-2 for as long as Ashnod's Battle Gear remains tapped."), [2, -2])
	assert_eq(COMBAT_READS.weapon_line("{2}, {T}: Target creature gets +1/+1 until end of turn."), [])


## The owner's board: mana to spare, creatures, nothing else to do. The
## weapon is taken up on the flier, on every rung; gate off, never.
func test_the_weapon_is_taken_up_on_the_best_carrier() -> void:
	var board := {"field": [WEAPON, "Grizzly Bears", "Air Elemental", "Island", "Island"]}
	for p in _rungs():
		var r := _turn(p, board)
		assert_eq(_holds(r["at"][WEAPON]), r["at"]["Air Elemental"].id, p.profile_name + ": " + str(r["did"]))
		assert_eq(r["at"]["Air Elemental"].cur_power, 5, p.profile_name)
		assert_eq(g.players[1].life, 20 - 5 - 2, p.profile_name + ": and before the attack, nothing there to block")
	var off := _turn(_null(), board)
	assert_eq(_holds(off["at"][WEAPON]), -1, "gate off: " + str(off["did"]))


## Endoskeleton's +0/+3 has no attack in it: the most valuable body.
func test_a_shield_goes_to_the_most_valuable_body() -> void:
	for p in _rungs():
		var r := _turn(p, {"field": ["Endoskeleton", "Grizzly Bears", "Air Elemental", "Island", "Island"]})
		assert_eq(_holds(r["at"]["Endoskeleton"]), r["at"]["Air Elemental"].id, p.profile_name + ": " + str(r["did"]))


## Blocks to come: a pilot that holds its tricks waits for them, and then
## the unblocked flier carries it for one more damage.
func test_it_waits_for_the_blocks_when_there_are_blockers() -> void:
	var board := {"field": [WEAPON, "Air Elemental", "Island", "Island"], "theirs": ["Grizzly Bears"]}
	for p in _holders():
		var r := _turn(p, board)
		assert_eq(g.players[1].life, 15, p.profile_name + ": " + str(r["did"]))
		for line in r["did"]:
			assert_false(String(line).contains(WEAPON) \
					and String(line).begins_with(Mtg.step_name(Mtg.Step.MAIN1)),
				p.profile_name + ": not before the blocks — " + String(line))
	var r0 := _turn(_rungs()[0], board)
	assert_true(r0["at"][WEAPON].tapped, "Apprentice holds nothing: before the attack")
	assert_eq(g.players[1].life, 15, "Apprentice: " + str(r0["did"]))


## THE TRICK: their Bears into our blocking Bears is a trade; with the
## weapon ours lives and theirs dies.
func test_the_weapon_turns_a_fight_after_the_blocks() -> void:
	var board := {"field": [WEAPON, "Grizzly Bears", "Island", "Island"], "attack": ["Grizzly Bears"],
		"block": {"Grizzly Bears": "Grizzly Bears"}}
	for p in _holders():
		var r := _turn(p, board, true)
		assert_eq(r["at"]["Grizzly Bears"].zone, Mtg.Zone.BATTLEFIELD, p.profile_name + ": " + str(r["did"]))
		assert_ne(r["at"]["their Grizzly Bears"].zone, Mtg.Zone.BATTLEFIELD, p.profile_name)
		assert_eq(_holds(r["at"][WEAPON]), r["at"]["Grizzly Bears"].id, p.profile_name)
	var off := _turn(_null(), board, true)
	assert_ne(off["at"]["Grizzly Bears"].zone, Mtg.Zone.BATTLEFIELD, "gate off: the trade")


## A fight it does not turn (their Craw Wurm kills the Bears either way,
## and lives): not spent in the combat, taken up at their end step.
func test_a_fight_it_does_not_turn_is_no_trick() -> void:
	var board := {"field": [WEAPON, "Grizzly Bears", "Air Elemental", "Island", "Island"],
		"attack": ["Craw Wurm"], "block": {"Grizzly Bears": "Craw Wurm"}}
	for p in _holders():
		var r := _turn(p, board, true)
		assert_eq(_holds(r["at"][WEAPON]), r["at"]["Air Elemental"].id, p.profile_name + ": " + str(r["did"]))


## THE UNTAP STEP'S QUESTION: kept tapped on the creature it arms; untapped
## when that creature is theirs, or when a clearly better carrier is there
## and the lands pay for the move.
func test_the_untap_question() -> void:
	var options: Array[String] = ["Untap %s." % WEAPON, "Don't untap."]
	var prompt := "Untap %s?" % WEAPON
	for p in _rungs():
		before_each()
		var ai := AiPlayer.new(0, p)
		g.set_agent(0, ai)
		advance_to_step(Mtg.Step.MAIN1)
		var weapon := put_battlefield(0, WEAPON)
		var bears := put_battlefield(0, "Grizzly Bears")
		put_battlefield(0, "Island")
		put_battlefield(0, "Island")
		add_mana(0, Mtg.ManaColor.U, 2)
		assert_ok(g.activate_ability(0, weapon, 0, [TargetRef.card(bears)]))
		resolve_stack()
		assert_eq(bears.cur_power, 3)
		assert_eq(ai.answer_option(g, 0, prompt, options, 1), 1, p.profile_name + ": kept on the Bears")
		put_battlefield(0, "Llanowar Elves")
		assert_eq(ai.answer_option(g, 0, prompt, options, 1), 1, p.profile_name + ": no better carrier")
		put_battlefield(0, "Air Elemental")
		assert_eq(ai.answer_option(g, 0, prompt, options, 1), 0, p.profile_name + ": moved to the flier")
		bears.damage = 2
		assert_eq(ai.answer_option(g, 0, prompt, options, 1), 1, p.profile_name + ": the Bears live by it")
		bears.damage = 0
		# On a creature of theirs it arms the wrong side.
		before_each()
		ai = AiPlayer.new(0, p)
		g.set_agent(0, ai)
		advance_to_step(Mtg.Step.MAIN1)
		weapon = put_battlefield(0, WEAPON)
		var theirs := put_battlefield(1, "Grizzly Bears")
		add_mana(0, Mtg.ManaColor.U, 2)
		assert_ok(g.activate_ability(0, weapon, 0, [TargetRef.card(theirs)]))
		resolve_stack()
		assert_eq(ai.answer_option(g, 0, prompt, options, 1), 0, p.profile_name + ": off their creature")
		var off := AiPlayer.new(0, _null(p))   # last: it switches the rung's own gate off
		assert_eq(off.answer_option(g, 0, prompt, options, 1), 1, p.profile_name + ": gate off, the hint")


## Played out: taken up this turn, still on the flier after our next untap.
func test_it_stays_tapped_through_our_untap() -> void:
	for p in _rungs():
		var r := _turn(p, {"field": [WEAPON, "Air Elemental", "Island", "Island"]})
		var weapon: CardInstance = r["at"][WEAPON]
		assert_true(weapon.tapped, p.profile_name)
		advance_to_next_turn()
		assert_true(weapon.tapped, p.profile_name + ": kept tapped")
		assert_eq(r["at"]["Air Elemental"].cur_power, 5, p.profile_name)


# -------------------------------------------------------------- the ping --

## THE SWEEP: the creatures of the pool that grow from damage.
func test_the_pool_has_this_gainer() -> void:
	var found: Array = []
	for card_name in CardRegistry.all_names():
		var data := CardRegistry.get_card(card_name)
		for trigger in data.triggered_abilities:
			if trigger.listens(Mtg.EventType.WAS_DEALT_DAMAGE) \
					and COMBAT_READS._gain_line(String(trigger.text), card_name) and not found.has(card_name):
				found.append(card_name)
	assert_eq(found, ["Fungusaur"])


## The owner's board: a pinger with nothing to shoot and our Fungusaur. At
## their end step (a pilot that holds nothing: after its own combat) the
## ping goes to the Fungusaur. Gate off: at their face, as before.
func test_the_pinger_feeds_our_fungusaur() -> void:
	for pinger in ["Prodigal Sorcerer", "Rod of Ruin"]:
		var board := {"field": [pinger, "Fungusaur", "Island", "Island", "Island"], "theirs": ["Craw Wurm"]}
		for p in _rungs():
			var r := _turn(p, board, p.holds_instants)
			assert_eq(_counters(r["at"]["Fungusaur"]), 1, "%s, %s: %s" % [p.profile_name, pinger, str(r["did"])])
			assert_eq(g.players[1].life, 20, p.profile_name)
			if p.holds_instants:
				assert_true(String(r["did"].back()).begins_with(Mtg.step_name(Mtg.Step.END)), p.profile_name + ": at their end step")
		var off := _turn(_null(), board, true)
		assert_eq(_counters(off["at"]["Fungusaur"]), 0, "gate off")
		assert_eq(g.players[1].life, 19, "gate off: the face")


## A kill is the better shot, and so is a face in burn range.
func test_a_kill_or_a_life_in_reach_comes_first() -> void:
	for p in _holders():
		var r := _turn(p, {"field": ["Prodigal Sorcerer", "Fungusaur"], "theirs": ["Llanowar Elves"]}, true)
		assert_eq(_counters(r["at"]["Fungusaur"]), 0, p.profile_name + ": " + str(r["did"]))
		assert_ne(r["at"]["their Llanowar Elves"].zone, Mtg.Zone.BATTLEFIELD, p.profile_name + ": the Elves")
		r = _turn(p, {"field": ["Prodigal Sorcerer", "Fungusaur"], "their_life": 3}, true)
		assert_eq(_counters(r["at"]["Fungusaur"]), 0, p.profile_name + ": " + str(r["did"]))
		assert_eq(g.players[1].life, 2, p.profile_name + ": the face")


## A Fungusaur the damage would kill is not shot.
func test_a_ping_that_kills_it_is_not_made() -> void:
	for p in _holders():
		var r := _turn(p, {"field": ["Prodigal Sorcerer", "Fungusaur"], "marked": {"Fungusaur": 1}}, true)
		assert_eq(r["at"]["Fungusaur"].zone, Mtg.Zone.BATTLEFIELD, p.profile_name + ": " + str(r["did"]))
		assert_eq(_counters(r["at"]["Fungusaur"]), 0, p.profile_name)
